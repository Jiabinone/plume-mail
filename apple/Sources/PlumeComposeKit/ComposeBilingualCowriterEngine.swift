import Foundation
import PlumeModels

/// Pure, deterministic prompt builder, progressive SSE JSON parser, fact/glossary preservation
/// detector, signature-safe body merger, and `--demo` streaming fixture generator.
public enum ComposeBilingualCowriterEngine: Sendable {
    // MARK: - Voice DNA Disk Reader

    private struct DiskVoicePersona: Decodable {
        let id: String
        let language_code: String?
        let preferred_closing: String
        let cultural_rule: String
    }

    private struct DiskVoiceProfile: Decodable {
        let is_enabled: Bool
        let profile_name: String
        let summary: String
        let language_personas: [DiskVoicePersona]?
    }

    /// Reads the persisted Writing Voice DNA summary if enabled on disk (never touches disk in `--demo`).
    public static func loadActiveVoiceContext(
        targetLanguage: TranslationTargetLanguage,
        isDemo: Bool,
        localeCode: String
    ) -> CowriterVoiceContext? {
        if isDemo {
            let isZh = AppLanguage.from(code: localeCode) == .zhHans
            return CowriterVoiceContext(
                profileName: isZh ? "精炼商务高管" : "Crisp Executive",
                summary: isZh
                    ? "结论先行、表达克制得体，精确保留报价金额、税率与时间窗口。"
                    : "Lead with clarity, keep transitions warm yet concise, and preserve figures and dates verbatim.",
                preferredClosing: targetLanguage == .ja ? "何卒よろしくお願い申し上げます。" : nil,
                culturalRule: targetLanguage == .ja
                    ? "Use polite business Keigo (丁寧語/尊敬語) with clear schedule anchors."
                    : nil
            )
        }

        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let url = base
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("writing-voice-dna.json", isDirectory: false)
        guard let data = try? Data(contentsOf: url),
              let profile = try? JSONDecoder().decode(DiskVoiceProfile.self, from: data),
              profile.is_enabled else {
            return nil
        }

        let persona = profile.language_personas?.first {
            TranslationTargetLanguage.from(code: $0.language_code ?? $0.id) == targetLanguage
        }
        return CowriterVoiceContext(
            profileName: profile.profile_name,
            summary: profile.summary,
            preferredClosing: persona?.preferred_closing,
            culturalRule: persona?.cultural_rule
        )
    }

    // MARK: - Language Resolution & Editable Context Isolation

    public static func resolveTargetLanguage(
        suggested: TranslationTargetLanguage?,
        draftSubject: String,
        draftBody: String,
        threadDetail: MessageDetail?,
        localeCode: String
    ) -> TranslationTargetLanguage {
        if let suggested {
            return suggested
        }
        let draftSample = "\(draftSubject)\n\(draftBody)".trimmingCharacters(in: .whitespacesAndNewlines)
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: draftSample) {
            let lang = TranslationTargetLanguage.from(code: detected)
            if lang != .zhHans || AppLanguage.from(code: localeCode) != .zhHans {
                return lang
            }
        }
        if let detail = threadDetail {
            let threadSample = "\(detail.summary.subject)\n\(detail.textBody)"
            if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: threadSample) {
                return TranslationTargetLanguage.from(code: detected)
            }
        }
        return AppLanguage.from(code: localeCode) == .zhHans ? .en : .en
    }

    /// Splits `fullBody` into the user's fresh editable draft and preserved trailing suffix
    /// (signature block + any quoted reply thread) so insertions never touch signatures or quotes.
    public static func extractEditableDraftContext(
        _ fullBody: String,
        activeSignature: String?
    ) -> (editable: String, trailingSuffix: String) {
        let normalized = fullBody
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        let quoteBoundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines)

        if let quoteBoundary, quoteBoundary < lines.count {
            let preQuoteText = lines[0..<quoteBoundary].joined(separator: "\n")
            let quotedTail = lines[quoteBoundary..<lines.count].joined(separator: "\n")
            let sigSplit = ComposeSignatureHelper.splitBodyAndSignature(preQuoteText, signature: activeSignature)
            let sigTail = sigSplit.trailingSignatureBlock
            let combinedSuffix: String
            switch (sigTail.isEmpty, quotedTail.isEmpty) {
            case (true, true): combinedSuffix = ""
            case (false, true): combinedSuffix = sigTail
            case (true, false): combinedSuffix = quotedTail
            case (false, false): combinedSuffix = "\(sigTail)\n\n\(quotedTail)"
            }
            return (sigSplit.editableBody, combinedSuffix)
        }

        let sigSplit = ComposeSignatureHelper.splitBodyAndSignature(normalized, signature: activeSignature)
        return (sigSplit.editableBody, sigSplit.trailingSignatureBlock)
    }

    // MARK: - Prompt Builder

    public static func buildPrompt(
        draftSubject: String,
        draftBody: String,
        activeSignature: String?,
        recipientSummary: String,
        threadDetail: MessageDetail?,
        targetLanguage: TranslationTargetLanguage,
        goal: CowriterContinuationGoal,
        intentHint: String,
        glossaryEntries: [TranslationGlossaryEntry],
        voiceContext: CowriterVoiceContext?,
        uiLocaleCode: String
    ) -> (system: String, prompt: String) {
        let isZhUi = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let glossLang = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let editable = extractEditableDraftContext(draftBody, activeSignature: activeSignature).editable
        let trimmedEditable = editable.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextWindow = trimmedEditable.count > 2400
            ? String(trimmedEditable.suffix(2400))
            : trimmedEditable
        let lastParagraph = splitParagraphs(contextWindow).last ?? ""

        let threadSection: String
        if let detail = threadDetail {
            let sender = detail.summary.from.displayLabel
            let threadBody = detail.textBody
                .replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let excerpt = threadBody.count > 900 ? String(threadBody.prefix(900)) : threadBody
            threadSection = """
            Replied-To Thread Subject: \(detail.summary.subject)
            Replied-To Sender: \(sender) <\(detail.summary.from.address)>
            Replied-To Excerpt:
            \(excerpt.isEmpty ? detail.summary.snippet : excerpt)
            """
        } else {
            threadSection = "None (standalone new compose draft)"
        }

        let enabledGlossary = glossaryEntries
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(20)
        let glossaryLines: String = enabledGlossary.isEmpty
            ? "None"
            : enabledGlossary.map { entry in
                if entry.effectivePreserveOriginal {
                    return "- Keep verbatim: \"\(entry.source)\""
                }
                return "- \"\(entry.source)\" -> \"\(entry.target)\""
            }.joined(separator: "\n")

        let voiceSection: String = if let voice = voiceContext {
            """
            Writing Voice DNA (\(voice.profileName)): \(voice.summary)
            \(voice.culturalRule.map { "Cultural Rule: \($0)" } ?? "")
            \(voice.preferredClosing.map { "Preferred Closing Hint: \($0)" } ?? "")
            """
        } else {
            "Standard polite executive correspondence"
        }

        let system = """
        You are Plume Mail's bilingual email co-writer. Continue the writer's unfinished draft seamlessly in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Return ONLY valid JSON (no markdown fences) matching this exact schema:
        {
          "detected_draft_language": "<short language tag>",
          "context_notes": ["<concise grounding check 1>", "<concise grounding check 2>"],
          "options": [
            {
              "style": "direct",
              "title": "<short title in \(glossLang)>",
              "target_text": "<idiomatic next paragraph(s) in \(targetLanguage.nativeName)>",
              "native_back_gloss": "<faithful nuance translation in \(glossLang)>",
              "rationale": "<1 concise sentence in \(glossLang)>",
              "preserved_terms": ["<glossary or domain term kept>"],
              "preserved_numbers": ["<date/price/ID preserved>"]
            },
            { "style": "action_bridge", ... },
            { "style": "warm_closing", ... }
          ]
        }
        Rules:
        1. Provide exactly 3 distinct options in `options`: `direct` (Smooth Direct Continuation), `action_bridge` (Action & Timeline Bridge), and `warm_closing` (Warm Diplomatic Closing).
        2. Do NOT repeat text already written in the draft tail, and do NOT append an email signature block (the app preserves the user's signature).
        3. Preserve every locked glossary term, SKU, PO number, amount, currency, percentage, and date faithfully.
        4. Keep `native_back_gloss` and `rationale` in \(glossLang) so the user can verify tone and nuance instantly.
        """

        let cleanSubject = draftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRecipient = recipientSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanIntent = intentHint.trimmingCharacters(in: .whitespacesAndNewlines)

        let prompt = """
        TARGET OUTPUT LANGUAGE: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        CONTINUATION GOAL: \(goal.rawValue) — \(goal.promptDirective)
        RECIPIENT(S): \(cleanRecipient.isEmpty ? "(unspecified)" : cleanRecipient)
        DRAFT SUBJECT: \(cleanSubject.isEmpty ? "(no subject yet)" : cleanSubject)
        WRITER'S NATIVE INTENT NUDGE: \(cleanIntent.isEmpty ? "(none — infer naturally from draft tail and thread)" : cleanIntent)

        WRITING VOICE DNA:
        \(voiceSection)

        ACTIVE GLOSSARY RULES:
        \(glossaryLines)

        REPLIED-TO THREAD CONTEXT:
        \(threadSection)

        CURRENT DRAFT TAIL (last paragraph to continue from):
        \(lastParagraph.isEmpty ? "(empty draft — open cleanly and address the goal)" : lastParagraph)

        FULL EDITABLE DRAFT CONTEXT:
        \(contextWindow.isEmpty ? "(empty draft)" : contextWindow)
        """

        return (system, prompt)
    }

    // MARK: - Resilient Progressive JSON & Fallback Parser

    private struct RawCowriterPayload: Decodable {
        let detected_draft_language: String?
        let context_notes: [String]?
        let options: [RawCowriterOption]?
    }

    private struct RawCowriterOption: Decodable {
        let style: String?
        let title: String?
        let target_text: String?
        let native_back_gloss: String?
        let rationale: String?
        let preserved_terms: [String]?
        let preserved_numbers: [String]?
    }

    public static func parseResponse(
        _ raw: String,
        draftContext: String,
        glossarySources: [String],
        localeCode: String
    ) -> CowriterStreamParseResult {
        let cleaned = stripCodeFences(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            return CowriterStreamParseResult(isPartial: true)
        }

        if let jsonSlice = extractBalancedJSONObject(from: cleaned),
           let data = jsonSlice.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawCowriterPayload.self, from: data),
           let rawOptions = decoded.options,
           !rawOptions.isEmpty {
            let options = rawOptions.enumerated().compactMap { idx, item in
                buildOption(
                    from: item,
                    index: idx,
                    draftContext: draftContext,
                    glossarySources: glossarySources,
                    localeCode: localeCode
                )
            }
            if !options.isEmpty {
                return CowriterStreamParseResult(
                    options: options,
                    detectedDraftLanguage: decoded.detected_draft_language ?? "",
                    contextNotes: (decoded.context_notes ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                    isPartial: false
                )
            }
        }

        // Progressive partial JSON extraction while tokens are still streaming.
        let partialObjects = extractCompletedOptionObjects(from: cleaned)
        var options = partialObjects.enumerated().compactMap { idx, objStr -> CowriterContinuationOption? in
            guard let data = objStr.data(using: .utf8),
                  let item = try? JSONDecoder().decode(RawCowriterOption.self, from: data) else {
                return nil
            }
            return buildOption(
                from: item,
                index: idx,
                draftContext: draftContext,
                glossarySources: glossarySources,
                localeCode: localeCode
            )
        }

        // Also preview the active in-flight option's target_text before its closing brace arrives.
        if options.count < 3, let livePreview = extractInProgressOptionPreview(from: cleaned, index: options.count, localeCode: localeCode) {
            options.append(livePreview)
        }

        if !options.isEmpty {
            return CowriterStreamParseResult(
                options: options,
                detectedDraftLanguage: extractPartialStringField(key: "detected_draft_language", from: cleaned) ?? "",
                contextNotes: extractPartialStringArray(key: "context_notes", from: cleaned),
                isPartial: true
            )
        }

        // Fallback plain-text or numbered sections if a model ignored JSON format.
        let fallbackParagraphs = splitParagraphs(cleaned)
        if !cleaned.hasPrefix("{") && !fallbackParagraphs.isEmpty {
            let fallbackOptions = fallbackParagraphs.prefix(3).enumerated().map { idx, text in
                let style = CowriterOptionStyle.from(raw: "", fallbackIndex: idx)
                let facts = detectPreservedNumbers(in: text, referenceContext: draftContext)
                let terms = detectPreservedTerms(in: text, glossarySources: glossarySources)
                return CowriterContinuationOption(
                    id: "cowriter-\(style.rawValue)-\(idx)",
                    style: style,
                    title: style.localizedTitle(localeCode: localeCode),
                    targetText: text,
                    nativeBackGloss: "",
                    rationale: "",
                    preservedTerms: terms,
                    preservedNumbers: facts
                )
            }
            return CowriterStreamParseResult(
                options: fallbackOptions,
                detectedDraftLanguage: "",
                contextNotes: [],
                isPartial: true
            )
        }

        return CowriterStreamParseResult(
            options: [],
            detectedDraftLanguage: extractPartialStringField(key: "detected_draft_language", from: cleaned) ?? "",
            contextNotes: extractPartialStringArray(key: "context_notes", from: cleaned),
            isPartial: true
        )
    }

    private static func buildOption(
        from raw: RawCowriterOption,
        index: Int,
        draftContext: String,
        glossarySources: [String],
        localeCode: String
    ) -> CowriterContinuationOption? {
        let targetText = (raw.target_text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetText.isEmpty else { return nil }
        let style = CowriterOptionStyle.from(raw: raw.style ?? "", fallbackIndex: index)
        let titleCandidate = (raw.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = titleCandidate.isEmpty ? style.localizedTitle(localeCode: localeCode) : titleCandidate
        let backGloss = (raw.native_back_gloss ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rationale = (raw.rationale ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let autoTerms = detectPreservedTerms(in: targetText, glossarySources: glossarySources)
        let autoNumbers = detectPreservedNumbers(in: targetText, referenceContext: draftContext)
        let mergedTerms = mergeUnique(raw.preserved_terms ?? [], with: autoTerms)
        let mergedNumbers = mergeUnique(raw.preserved_numbers ?? [], with: autoNumbers)

        return CowriterContinuationOption(
            id: "cowriter-\(style.rawValue)-\(index)",
            style: style,
            title: title,
            targetText: targetText,
            nativeBackGloss: backGloss,
            rationale: rationale,
            preservedTerms: mergedTerms,
            preservedNumbers: mergedNumbers
        )
    }

    // MARK: - Signature-Safe Insertion & Paragraph Replacement

    /// Merges `continuationText` into `currentFullBody` before any trailing signature block
    /// or quoted reply history, preserving signatures losslessly.
    public static func applyContinuation(
        _ continuationText: String,
        mode: CowriterInsertMode,
        currentFullBody: String,
        activeSignature: String?
    ) -> String {
        let cleanInsert = continuationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanInsert.isEmpty else { return currentFullBody }

        let split = extractEditableDraftContext(currentFullBody, activeSignature: activeSignature)
        let trimmedEditable = trimTrailingWhitespaceAndNewlines(split.editable)

        let newEditable: String
        switch mode {
        case .appendParagraph:
            if trimmedEditable.isEmpty {
                newEditable = cleanInsert
            } else {
                newEditable = trimmedEditable + "\n\n" + cleanInsert
            }
        case .replaceLastParagraph:
            var paragraphs = splitParagraphsPreservingOrder(trimmedEditable)
            if paragraphs.isEmpty {
                newEditable = cleanInsert
            } else {
                paragraphs[paragraphs.count - 1] = cleanInsert
                newEditable = paragraphs.joined(separator: "\n\n")
            }
        }

        return ComposeSignatureHelper.rejoin(
            editableBody: newEditable,
            trailingSignatureBlock: split.trailingSuffix
        )
    }

    // MARK: - Fact & Glossary Preservation Detectors

    public static func detectPreservedTerms(in text: String, glossarySources: [String]) -> [String] {
        guard !text.isEmpty, !glossarySources.isEmpty else { return [] }
        let lowerText = text.lowercased()
        var hits: [String] = []
        for term in glossarySources {
            let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 2 else { continue }
            if lowerText.contains(trimmed.lowercased()) && !hits.contains(trimmed) {
                hits.append(trimmed)
            }
        }
        return Array(hits.prefix(6))
    }

    public static func detectPreservedNumbers(in text: String, referenceContext: String) -> [String] {
        let textTokens = extractFactTokens(from: text)
        guard !textTokens.isEmpty else { return [] }
        let refTokens = Set(extractFactTokens(from: referenceContext).map { $0.lowercased() })
        if refTokens.isEmpty {
            return Array(textTokens.prefix(5))
        }
        let matched = textTokens.filter { refTokens.contains($0.lowercased()) }
        return Array((matched.isEmpty ? textTokens : matched).prefix(5))
    }

    private static func extractFactTokens(from text: String) -> [String] {
        let pattern = #"(?:[$€£¥]\s?\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?%|\b(?:PO|SKU|INV|SO|REQ)-?\d[\w-]*\b|\b\d{1,2}:\d{2}\s?(?:AM|PM|am|pm)?\b|\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(text.startIndex..., in: text)
        var results: [String] = []
        for match in regex.matches(in: text, range: nsRange) {
            if let range = Range(match.range, in: text) {
                let token = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !token.isEmpty && !results.contains(token) {
                    results.append(token)
                }
            }
        }
        return results
    }

    // MARK: - Sample Draft & Progressive Demo Fixtures

    public static func loadSampleDraft(
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (subject: String, body: String, intentHint: String) {
        CowriterDemoFixtures.sampleDraft(targetLanguage: targetLanguage, localeCode: localeCode)
    }

    public static func demoReasoningSteps(
        targetLanguage: TranslationTargetLanguage,
        goal: CowriterContinuationGoal,
        intentHint: String,
        localeCode: String
    ) -> [String] {
        CowriterDemoFixtures.reasoningSteps(
            targetLanguage: targetLanguage,
            goal: goal,
            intentHint: intentHint,
            localeCode: localeCode
        )
    }

    public static func demoResult(
        targetLanguage: TranslationTargetLanguage,
        goal: CowriterContinuationGoal,
        intentHint: String,
        draftContext: String,
        glossarySources: [String],
        localeCode: String
    ) -> CowriterStreamParseResult {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let hasIntent = !intentHint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let seeds = CowriterDemoFixtures.optionSeeds(
            targetLanguage: targetLanguage,
            goal: goal,
            hasIntent: hasIntent
        )
        let options = seeds.enumerated().map { idx, seed in
            let autoTerms = detectPreservedTerms(in: seed.target, glossarySources: glossarySources)
            let autoNums = detectPreservedNumbers(in: seed.target, referenceContext: draftContext)
            return CowriterContinuationOption(
                id: "demo-\(targetLanguage.rawValue)-\(seed.style.rawValue)-\(idx)",
                style: seed.style,
                title: seed.style.localizedTitle(localeCode: localeCode),
                targetText: seed.target,
                nativeBackGloss: isZh ? seed.glossZh : seed.glossEn,
                rationale: isZh ? seed.noteZh : seed.noteEn,
                preservedTerms: mergeUnique(seed.terms, with: autoTerms),
                preservedNumbers: mergeUnique(seed.numbers, with: autoNums)
            )
        }
        let notes: [String] = isZh
            ? [
                "已衔接草稿末段未完句意，避免重复寒暄",
                "已锁定 SLA / Plume Mail 术语及 PO-2026-418 / 周五 10:00 关键事实"
            ]
            : [
                "Anchored to the trailing unfinished paragraph without repeating greetings",
                "Preserved SLA / Plume Mail glossary rules and PO-2026-418 / Fri 10:00 AM anchors"
            ]
        return CowriterStreamParseResult(
            options: options,
            detectedDraftLanguage: targetLanguage.rawValue,
            contextNotes: notes,
            isPartial: false
        )
    }

    // MARK: - String & Partial JSON Utilities

    private static func stripCodeFences(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") { trimmed = String(trimmed[trimmed.index(after: nl)...]) }
            if trimmed.hasSuffix("```") { trimmed = String(trimmed.dropLast(3)) }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func scanJsonObjects(in slice: Substring, stopOnFirst: Bool) -> [String] {
        var results: [String] = []
        var objStart: String.Index? = nil
        var depth = 0
        var inString = false
        var escaped = false
        var idx = slice.startIndex

        while idx < slice.endIndex {
            let ch = slice[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else if ch == "\"" {
                inString = true
            } else if ch == "{" {
                if depth == 0 { objStart = idx }
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0, let start = objStart {
                    results.append(String(slice[start...idx]))
                    objStart = nil
                    if stopOnFirst { return results }
                }
            } else if !stopOnFirst && ch == "]" && depth == 0 {
                break
            }
            idx = slice.index(after: idx)
        }
        return results
    }

    private static func extractBalancedJSONObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        return scanJsonObjects(in: text[start...], stopOnFirst: true).first
    }

    private static func extractCompletedOptionObjects(from text: String) -> [String] {
        guard let keyRange = text.range(of: "\"options\""),
              let arrayStart = text[keyRange.upperBound...].firstIndex(of: "[") else { return [] }
        return scanJsonObjects(in: text[text.index(after: arrayStart)...], stopOnFirst: false)
    }

    private static func extractInProgressOptionPreview(
        from text: String,
        index: Int,
        localeCode: String
    ) -> CowriterContinuationOption? {
        guard let keyRange = text.range(of: "\"options\"") else { return nil }
        guard let arrayStart = text[keyRange.upperBound...].firstIndex(of: "[") else { return nil }
        let slice = String(text[arrayStart...])
        guard let lastOpen = slice.lastIndex(of: "{") else { return nil }
        let tail = String(slice[lastOpen...])
        // Only treat as in-progress if not already closed
        if extractBalancedJSONObject(from: tail) != nil {
            return nil
        }
        guard let partialTarget = extractPartialStringField(key: "target_text", from: tail),
              !partialTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let rawStyle = extractPartialStringField(key: "style", from: tail) ?? ""
        let style = CowriterOptionStyle.from(raw: rawStyle, fallbackIndex: index)
        let title = extractPartialStringField(key: "title", from: tail) ?? style.localizedTitle(localeCode: localeCode)
        let gloss = extractPartialStringField(key: "native_back_gloss", from: tail) ?? ""
        return CowriterContinuationOption(
            id: "cowriter-live-\(style.rawValue)-\(index)",
            style: style,
            title: title,
            targetText: partialTarget,
            nativeBackGloss: gloss,
            rationale: ""
        )
    }

    private static func extractPartialStringField(key: String, from text: String) -> String? {
        let pattern = "\"\(key)\"\\s*:\\s*\""
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else {
            return nil
        }
        var result = ""
        var escaped = false
        var idx = range.upperBound
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped {
                switch ch {
                case "n": result.append("\n")
                case "t": result.append("\t")
                case "r": result.append("\r")
                case "\"": result.append("\"")
                case "\\": result.append("\\")
                default: result.append(ch)
                }
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "\"" {
                break
            } else {
                result.append(ch)
            }
            idx = text.index(after: idx)
        }
        return result.isEmpty ? nil : result
    }

    private static func extractPartialStringArray(key: String, from text: String) -> [String] {
        let pattern = "\"\(key)\"\\s*:\\s*\\[([^\\]]*)\\]?"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: text) else {
            return []
        }
        let body = String(text[range])
        guard let itemRegex = try? NSRegularExpression(pattern: "\"((?:[^\"\\\\]|\\\\.)*)\"") else {
            return []
        }
        let nsRange = NSRange(body.startIndex..., in: body)
        return itemRegex.matches(in: body, range: nsRange).compactMap { m in
            guard m.numberOfRanges >= 2, let r = Range(m.range(at: 1), in: body) else { return nil }
            let val = String(body[r]).replacingOccurrences(of: "\\\"", with: "\"")
            return val.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    private static func splitParagraphs(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func splitParagraphsPreservingOrder(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let doubleSplit = trimmed
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if doubleSplit.count > 1 {
            return doubleSplit
        }
        return [trimmed]
    }

    private static func trimTrailingWhitespaceAndNewlines(_ text: String) -> String {
        var end = text.endIndex
        while end > text.startIndex {
            let prev = text.index(before: end)
            let ch = text[prev]
            if ch == "\n" || ch == "\r" || ch == " " || ch == "\t" {
                end = prev
            } else {
                break
            }
        }
        return String(text[..<end])
    }

    private static func mergeUnique(_ primary: [String], with secondary: [String]) -> [String] {
        var seen = Set<String>()
        var merged: [String] = []
        for item in primary + secondary {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                merged.append(trimmed)
            }
        }
        return merged
    }
}
