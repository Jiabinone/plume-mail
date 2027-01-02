import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift engine for Compose inline selection / paragraph span extraction,
/// surgical UTF-16 `NSRange` replacement, context-aware `ai.complete_text_stream`
/// prompt building, resilient streaming output parsing, word-level diffing,
/// fact & glossary preservation checking, and `--demo` bilingual scenarios.
public enum ComposeSelectionRewriteEngine: Sendable {
    public static let rewriteMarker = "<<<REWRITE>>>"
    public static let backTranslationMarker = "<<<BACK_TRANSLATION>>>"
    public static let rationaleMarker = "<<<RATIONALE>>>"

    // MARK: - Span Extraction (UTF-16 Verified)

    /// Segments `editableBody` into non-empty paragraph spans (`¶1..¶N`) with exact UTF-16
    /// `NSRange` offsets and optional live editor selection span prepended first.
    public static func extractSpans(
        from editableBody: String,
        activeSelectionRange: NSRange? = nil
    ) -> [ComposeDraftSpan] {
        let nsBody = editableBody as NSString
        guard nsBody.length > 0 else { return [] }

        let rawParagraphs = segmentParagraphRanges(in: nsBody)
        var paragraphSpans: [ComposeDraftSpan] = []
        paragraphSpans.reserveCapacity(rawParagraphs.count)

        for (idx, range) in rawParagraphs.enumerated() {
            let text = nsBody.substring(with: range)
            let prev = idx > 0 ? truncateContext(nsBody.substring(with: rawParagraphs[idx - 1]), leading: true) : ""
            let next = idx + 1 < rawParagraphs.count
                ? truncateContext(nsBody.substring(with: rawParagraphs[idx + 1]), leading: false)
                : ""
            paragraphSpans.append(
                ComposeDraftSpan(
                    id: "p-\(idx + 1)-\(range.location)",
                    paragraphIndex: idx + 1,
                    text: text,
                    utf16Location: range.location,
                    utf16Length: range.length,
                    isActiveSelection: false,
                    detectedLanguageCode: detectLanguageCode(for: text),
                    precedingContext: prev,
                    followingContext: next
                )
            )
        }

        var result: [ComposeDraftSpan] = []
        if let sel = activeSelectionRange,
           sel.location != NSNotFound,
           sel.location >= 0,
           sel.length > 0,
           sel.location + sel.length <= nsBody.length,
           let trimmedSel = trimOuterWhitespace(in: nsBody, range: sel) {
            let selText = nsBody.substring(with: trimmedSel)
            let enclosingIdx = paragraphSpans.firstIndex { span in
                let spanEnd = span.utf16Location + span.utf16Length
                return trimmedSel.location >= span.utf16Location && trimmedSel.location < spanEnd
            }
            let enclosingParagraph = enclosingIdx.map { paragraphSpans[$0] }
            let paraIndex = enclosingParagraph?.paragraphIndex ?? 1
            let prevCtx = enclosingParagraph?.precedingContext ?? ""
            let nextCtx = enclosingParagraph?.followingContext ?? ""
            result.append(
                ComposeDraftSpan(
                    id: "selection-\(trimmedSel.location)-\(trimmedSel.length)",
                    paragraphIndex: paraIndex,
                    text: selText,
                    utf16Location: trimmedSel.location,
                    utf16Length: trimmedSel.length,
                    isActiveSelection: true,
                    detectedLanguageCode: detectLanguageCode(for: selText),
                    precedingContext: prevCtx,
                    followingContext: nextCtx
                )
            )
        }

        result.append(contentsOf: paragraphSpans)
        return result
    }

    private static func segmentParagraphRanges(in nsBody: NSString) -> [NSRange] {
        let length = nsBody.length
        guard length > 0 else { return [] }

        var ranges: [NSRange] = []
        var pos = 0
        var blockStart: Int? = nil

        while pos < length {
            let lineRange = nsBody.lineRange(for: NSRange(location: pos, length: 0))
            let lineStr = nsBody.substring(with: lineRange)
            let isBlank = lineStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            if isBlank {
                if let start = blockStart {
                    let rawBlock = NSRange(location: start, length: lineRange.location - start)
                    if let trimmed = trimOuterWhitespace(in: nsBody, range: rawBlock) {
                        ranges.append(trimmed)
                    }
                    blockStart = nil
                }
            } else if blockStart == nil {
                blockStart = lineRange.location
            }
            let nextPos = lineRange.location + lineRange.length
            if nextPos <= pos { break }
            pos = nextPos
        }

        if let start = blockStart {
            let rawBlock = NSRange(location: start, length: length - start)
            if let trimmed = trimOuterWhitespace(in: nsBody, range: rawBlock) {
                ranges.append(trimmed)
            }
        }
        return ranges
    }

    private static func trimOuterWhitespace(in nsBody: NSString, range: NSRange) -> NSRange? {
        guard range.location >= 0, range.length > 0, range.location + range.length <= nsBody.length else {
            return nil
        }
        let ws = CharacterSet.whitespacesAndNewlines
        var start = range.location
        var end = range.location + range.length

        while start < end {
            let ch = nsBody.character(at: start)
            if let scalar = UnicodeScalar(ch), ws.contains(scalar) {
                start += 1
            } else {
                break
            }
        }
        while end > start {
            let ch = nsBody.character(at: end - 1)
            if let scalar = UnicodeScalar(ch), ws.contains(scalar) {
                end -= 1
            } else {
                break
            }
        }
        let len = end - start
        return len > 0 ? NSRange(location: start, length: len) : nil
    }

    private static func truncateContext(_ text: String, leading: Bool) -> String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count > 260 else { return cleaned }
        if leading {
            return "..." + String(cleaned.suffix(257))
        }
        return String(cleaned.prefix(257)) + "..."
    }

    // MARK: - Surgical Range Replacement

    /// Replaces only the exact `span` inside `body`, verifying the substring still matches
    /// at the recorded UTF-16 `NSRange` (or falling back to a unique exact substring match).
    public static func applySurgicalReplacement(
        in body: String,
        span: ComposeDraftSpan,
        replacement: String
    ) -> String? {
        let cleanReplacement = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReplacement.isEmpty else { return nil }

        let nsBody = body as NSString
        if span.utf16Location >= 0,
           span.utf16Length > 0,
           span.utf16Location + span.utf16Length <= nsBody.length {
            let currentSlice = nsBody.substring(with: span.nsRange)
            if currentSlice == span.text {
                return nsBody.replacingCharacters(in: span.nsRange, with: cleanReplacement)
            }
        }

        // Safe fallback: replace only if `span.text` occurs uniquely in `body`.
        guard let first = body.range(of: span.text) else { return nil }
        if body.range(of: span.text, range: first.upperBound..<body.endIndex) != nil {
            return nil
        }
        var updated = body
        updated.replaceSubrange(first, with: cleanReplacement)
        return updated
    }

    // MARK: - Language & Action Defaults

    public static func detectLanguageCode(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage, dominant != .undetermined {
            return dominant.rawValue
        }

        var hasKana = false
        var hasHangul = false
        var hasHan = false
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) { hasKana = true }
            else if (0xAC00...0xD7AF).contains(v) { hasHangul = true }
            else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) { hasHan = true }
        }
        if hasKana { return "ja" }
        if hasHangul { return "ko" }
        if hasHan { return "zh-Hans" }
        return "en"
    }

    public static func resolveDefaultTargetLanguage(
        selectedSpan: ComposeDraftSpan?,
        suggested: TranslationTargetLanguage?,
        uiLocaleCode: String
    ) -> TranslationTargetLanguage {
        if let span = selectedSpan, let code = span.detectedLanguageCode?.lowercased() {
            if code.hasPrefix("zh") {
                if let suggested, suggested != .zhHans { return suggested }
                return .en
            }
            if let suggested {
                return suggested
            }
            return .en
        }
        if let suggested {
            return suggested
        }
        return AppLanguage.from(code: uiLocaleCode) == .zhHans ? .en : .zhHans
    }

    public static func resolveDefaultAction(for span: ComposeDraftSpan?, targetLanguage: TranslationTargetLanguage) -> ComposeSelectionRewriteAction {
        guard let span else { return .translate }
        let detected = span.detectedLanguageCode?.lowercased() ?? ""
        let targetCode = targetLanguage.rawValue.lowercased()
        let sameFamily = (detected.hasPrefix("zh") && targetCode.hasPrefix("zh"))
            || (!detected.isEmpty && targetCode.hasPrefix(String(detected.prefix(2))))
        if sameFamily {
            return .nativePolish
        }
        return .translate
    }

    // MARK: - Prompt Builder (`ai.complete_text_stream`)

    public static func buildStreamPrompts(
        span: ComposeDraftSpan,
        action: ComposeSelectionRewriteAction,
        targetLanguage: TranslationTargetLanguage,
        customInstruction: String,
        uiLocaleCode: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> (system: String, prompt: String, matchedGlossary: [TranslationGlossaryEntry]) {
        let uiMotherTongue = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "Simplified Chinese (简体中文)" : "English"
        let matched = matchingGlossaryEntries(
            for: span.text + "\n" + span.precedingContext + "\n" + span.followingContext,
            entries: glossaryEntries,
            limit: 12
        )

        var glossaryBlock = ""
        if !matched.isEmpty {
            let lines = matched.map { entry -> String in
                if entry.effectivePreserveOriginal {
                    return "- \"\(entry.source)\" -> KEEP VERBATIM (\(entry.note.isEmpty ? "locked term" : entry.note))"
                }
                return "- \"\(entry.source)\" -> \"\(entry.target)\" (\(entry.note.isEmpty ? "locked translation" : entry.note))"
            }.joined(separator: "\n")
            glossaryBlock = "\nLocked Glossary Terms (must obey strictly):\n\(lines)\n"
        }

        let system = """
        You are Plume Mail's precision bilingual span editor.
        Rewrite ONLY the target span according to the requested operation and target language while matching the tone, pronouns, and continuity of the surrounding context.
        Preserve every exact number, currency amount, date, percentage, email address, URL, and locked glossary term.
        Output strictly using these exact three markers in order (no markdown fences, no extra preamble):
        \(rewriteMarker)
        <rewritten target-language span only — ready to drop directly into the email body>
        \(backTranslationMarker)
        <blind back-translation of the rewritten span into \(uiMotherTongue) so the sender can verify exact meaning and tone>
        \(rationaleMarker)
        <1-2 concise sentences in \(uiMotherTongue) explaining the key edits or nuance improvements>
        """

        let trimmedNote = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let customLine = trimmedNote.isEmpty ? "" : "\nCustom User Micro-Instruction: \(trimmedNote)\n"
        let prevLine = span.precedingContext.isEmpty ? "(Start of draft)" : span.precedingContext
        let nextLine = span.followingContext.isEmpty ? "(End of draft)" : span.followingContext

        let prompt = """
        Operation: \(action.localizedTitle(localeCode: "en")) — \(action.promptDirective)
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Back-Translation & Rationale Language: \(uiMotherTongue)
        \(glossaryBlock)\(customLine)
        Surrounding Preceding Context (DO NOT output this):
        \(prevLine)

        TARGET SPAN TO REWRITE (Paragraph \(span.paragraphIndex)):
        \(span.text)

        Surrounding Following Context (DO NOT output this):
        \(nextLine)
        """

        return (system, prompt, matched)
    }

    public static func matchingGlossaryEntries(
        for text: String,
        entries: [TranslationGlossaryEntry],
        limit: Int = 12
    ) -> [TranslationGlossaryEntry] {
        let lower = text.lowercased()
        let hits = entries.filter { entry in
            guard entry.isEnabled else { return false }
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return (!src.isEmpty && lower.contains(src)) || (!tgt.isEmpty && lower.contains(tgt))
        }
        return Array(hits.prefix(limit))
    }

    // MARK: - Streaming Preview & Final Result Parser

    /// Extracts the clean live rewrite preview from partial streamed text so users see
    /// clean target-language prose immediately even before back-translation finishes streaming.
    public static func liveStreamingRewritePreview(from streamedText: String) -> String {
        let trimmed = streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        if let rwRange = trimmed.range(of: rewriteMarker) {
            let afterRw = trimmed[rwRange.upperBound...]
            if let btRange = afterRw.range(of: backTranslationMarker) {
                return String(afterRw[..<btRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let ratRange = afterRw.range(of: rationaleMarker) {
                return String(afterRw[..<ratRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return String(afterRw).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    public static func buildResult(
        from rawOutput: String,
        span: ComposeDraftSpan,
        action: ComposeSelectionRewriteAction,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        glossaryEntries: [TranslationGlossaryEntry],
        isDemo: Bool
    ) -> ComposeSelectionRewriteResult? {
        let cleaned = stripCodeFences(rawOutput)
        guard !cleaned.isEmpty else { return nil }

        let parsed = parseTaggedSections(from: cleaned)
        let rewritten = parsed.rewrite.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rewritten.isEmpty else { return nil }

        let diffSegments = ComposePolishAiEngine.computeDiff(original: span.text, polished: rewritten)
        let diffTokens = diffSegments.enumerated().map { idx, seg -> ComposeSelectionDiffToken in
            switch seg {
            case .unchanged(let text): .unchanged(id: idx, text: text)
            case .removed(let text): .removed(id: idx, text: text)
            case .added(let text): .added(id: idx, text: text)
            }
        }

        let matched = matchingGlossaryEntries(for: span.text, entries: glossaryEntries, limit: 12)
        let guardIssues = buildGuardIssues(
            original: span.text,
            rewritten: rewritten,
            matchedGlossary: matched,
            localeCode: uiLocaleCode
        )
        let wordDelta = ComposePolishAiEngine.wordDeltaPercent(original: span.text, polished: rewritten)

        return ComposeSelectionRewriteResult(
            action: action,
            targetLanguage: targetLanguage,
            originalText: span.text,
            rewrittenText: rewritten,
            backTranslation: parsed.backTranslation.trimmingCharacters(in: .whitespacesAndNewlines),
            rationale: parsed.rationale.trimmingCharacters(in: .whitespacesAndNewlines),
            diffTokens: diffTokens,
            guardIssues: guardIssues,
            matchedGlossaryTerms: matched.map(\.source),
            wordDeltaPercent: wordDelta,
            isDemo: isDemo
        )
    }

    private static func parseTaggedSections(from raw: String) -> (rewrite: String, backTranslation: String, rationale: String) {
        if let rwRange = raw.range(of: rewriteMarker) {
            let afterRw = String(raw[rwRange.upperBound...])
            let btRange = afterRw.range(of: backTranslationMarker)
            let ratRange = afterRw.range(of: rationaleMarker)

            let rewritePart: String
            if let btRange {
                rewritePart = String(afterRw[..<btRange.lowerBound])
            } else if let ratRange {
                rewritePart = String(afterRw[..<ratRange.lowerBound])
            } else {
                rewritePart = afterRw
            }

            var backPart = ""
            if let btRange {
                let afterBt = afterRw[btRange.upperBound...]
                if let rInBt = afterBt.range(of: rationaleMarker) {
                    backPart = String(afterBt[..<rInBt.lowerBound])
                } else {
                    backPart = String(afterBt)
                }
            }

            var ratPart = ""
            if let ratRange {
                ratPart = String(afterRw[ratRange.upperBound...])
            }

            return (rewritePart, backPart, ratPart)
        }

        // JSON fallback if a local LLM returned JSON despite instructions
        if let data = raw.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let rw = (json["rewritten_text"] as? String) ?? (json["rewrite"] as? String) {
            let bt = (json["back_translation"] as? String) ?? ""
            let rat = (json["rationale"] as? String) ?? ""
            return (rw, bt, rat)
        }

        return (raw, "", "")
    }

    private static func buildGuardIssues(
        original: String,
        rewritten: String,
        matchedGlossary: [TranslationGlossaryEntry],
        localeCode: String
    ) -> [ComposeSelectionGuardIssue] {
        let factReport = ComposePolishAiEngine.auditFacts(original: original, polished: rewritten)
        let okText = ComposeSelectionRewriteL10n.string("sel_rw.guard.detail.preserved", localeCode: localeCode)
        let missingText = ComposeSelectionRewriteL10n.string("sel_rw.guard.detail.missing", localeCode: localeCode)

        var issues: [ComposeSelectionGuardIssue] = factReport.items.enumerated().map { idx, item in
            let cat: ComposeSelectionGuardIssue.Category
            switch item.kind {
            case .number: cat = .number
            case .date: cat = .date
            case .currency: cat = .currency
            case .percentage: cat = .percentage
            case .url: cat = .url
            case .email: cat = .email
            }
            return ComposeSelectionGuardIssue(
                id: "fact-\(idx)-\(item.token)",
                category: cat,
                severity: item.isPreserved ? .ok : .warning,
                token: item.token,
                detail: item.isPreserved ? okText : missingText
            )
        }

        let lowerRewritten = rewritten.lowercased()
        for entry in matchedGlossary {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let preserved: Bool
            if entry.effectivePreserveOriginal || tgt.isEmpty {
                preserved = lowerRewritten.contains(src.lowercased())
            } else {
                preserved = lowerRewritten.contains(tgt.lowercased()) || lowerRewritten.contains(src.lowercased())
            }
            issues.append(
                ComposeSelectionGuardIssue(
                    id: "glossary-\(src.lowercased())",
                    category: .glossary,
                    severity: preserved ? .ok : .warning,
                    token: entry.effectivePreserveOriginal ? src : "\(src) → \(tgt)",
                    detail: preserved ? okText : missingText
                )
            )
        }

        return issues
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: nl)...])
            }
            if trimmed.hasSuffix("```") {
                trimmed = String(trimmed.dropLast(3))
            }
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    // MARK: - `--demo` Bilingual Draft Scenarios & Deterministic Streaming

    public static func demoScenarios(localeCode: String) -> [ComposeSelectionDemoScenario] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        return [
            ComposeSelectionDemoScenario(
                id: "mixed-bilingual-uat",
                title: isZh ? "中英混写：UAT 顺延说明" : "Mixed CN/EN: UAT Reschedule",
                to: "kenji.tanaka@apex-logistics.jp",
                subject: "Re: Plume Mail Enterprise Rollout — UAT Schedule & SLA Confirmation",
                body: """
                Hi Kenji,

                Thank you for confirming the initial onboarding checklist for Apex Logistics earlier this week.

                这里请帮我用得体英文委婉说明：因为东京团队下周二休假，原定 1月15日 的 UAT 联调需要顺延到 1月20日，但 $11,500 年度报价和 99.9% SLA 承诺完全不变。

                Please let me know if January 20 at 10:00 JST works for your engineering team so we can lock the calendar invite.
                """,
                suggestedTargetLanguage: .en
            ),
            ComposeSelectionDemoScenario(
                id: "blunt-escalation",
                title: isZh ? "生硬催促句：外交降噪" : "Blunt Sentence: Diplomatic Soften",
                to: "ops-leads@nordic-pay.eu",
                subject: "Webhook Payload Regression & Friday Release Window",
                body: """
                Hi Team,

                We reviewed the latest staging logs from Tuesday afternoon and confirmed the checkout service is healthy on our end.

                We cannot ship v2.4 on Jan 24 because your team changed the webhook payload schema without telling anyone, and this broke 14% of our test events!

                Once we align on the v2.4 field mapping, our SRE group will re-run the full validation suite within 2 hours.
                """,
                suggestedTargetLanguage: .en
            ),
        ]
    }

    public static func demoReasoningSteps(
        span: ComposeDraftSpan,
        action: ComposeSelectionRewriteAction,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> [String] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let snippet = String(span.text.prefix(42))
        if isZh {
            return [
                "1. 识别选中片段语境：前后文均为正式商务往来，目标语种设定为 \(targetLanguage.nativeName)。",
                "2. 执行「\(action.localizedTitle(localeCode: localeCode))」策略，提取数字、日期与术语约束（片段：\(snippet)...）。",
                "3. 生成目标语局部替换文本与母语盲回译，确保原文前后段落人称、时态自然衔接。"
            ]
        }
        return [
            "1. Analysing surrounding email register and pronoun continuity for \(targetLanguage.nativeName) output.",
            "2. Applying '\(action.localizedTitle(localeCode: localeCode))' while locking figures, dates, and glossary terms (\(snippet)...).",
            "3. Synthesizing drop-in span replacement plus blind back-translation for semantic verification."
        ]
    }

    public static func demoStreamOutput(
        span: ComposeDraftSpan,
        action: ComposeSelectionRewriteAction,
        targetLanguage: TranslationTargetLanguage,
        customInstruction: String,
        uiLocaleCode: String
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let lowerSpan = span.text.lowercased()
        let note = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteSuffix = note.isEmpty ? "" : (isZhUi ? "（已融入微调指令：\(note)）" : " (Applied note: \(note))")

        // Scenario-specific realistic bilingual responses when demo spans are active
        if lowerSpan.contains("uat") || span.text.contains("东京") || span.text.contains("1月15日") {
            let rewrite: String
            let back: String
            let rationale: String
            switch targetLanguage {
            case .ja:
                rewrite = "来週火曜日は東京チームの休業日にあたるため、1月15日に予定しておりましたUAT連携テストを1月20日へ調整させていただけますでしょうか。なお、年間お見積り$11,500および99.9%のSLA条件に変更はございません。"
                back = "由于下周二为东京团队假期，能否将原定 1月15日 的 UAT 联调测试调整至 1月20日？此外，$11,500 年度报价及 99.9% SLA 承诺保持不变。"
            case .zhHans:
                rewrite = "由于东京团队下周二休假，原定于 1月15日 进行的 UAT 联调测试拟顺延至 1月20日；同时，$11,500 年度报价与 99.9% SLA 服务承诺均保持不变。"
                back = "Because the Tokyo team is on holiday next Tuesday, the UAT test originally planned for Jan 15 will move to Jan 20, while the $11,500 annual quote and 99.9% SLA commitment remain unchanged."
            default:
                switch action {
                case .tighten:
                    rewrite = "Due to the Tokyo team's holiday next Tuesday, let's move UAT from Jan 15 to Jan 20; the $11,500 annual quote and 99.9% SLA remain unchanged."
                case .soften:
                    rewrite = "With our Tokyo team observing a holiday next Tuesday, we kindly ask to shift the UAT integration window from January 15 to January 20. Please rest assured that our $11,500 annual pricing and 99.9% SLA commitment remain completely unchanged."
                default:
                    rewrite = "Because our Tokyo team is out on holiday next Tuesday, we need to move the UAT integration session originally scheduled for January 15 to January 20. Our $11,500 annual quote and 99.9% SLA commitment remain completely unchanged."
                }
                back = "由于东京团队下周二休假，我们需要将原定 1月15日 的 UAT 联调窗口调整至 1月20日；同时，$11,500 年度报价与 99.9% SLA 承诺完全保持不变。"
            }
            rationale = (isZhUi
                ? "结合前文对 Kenji 的致谢语气，将中文口语便签改写为委婉得体的商务衔接段，并严格保留 1月15日/1月20日、$11,500 与 99.9% SLA。"
                : "Matched the collaborative opening register, kept Jan 15 / Jan 20, $11,500, and 99.9% SLA intact, and smoothed the transition into the closing CTA.") + noteSuffix
            return formatTaggedOutput(rewrite: rewrite, backTranslation: back, rationale: rationale)
        }

        if lowerSpan.contains("webhook") || lowerSpan.contains("v2.4") || lowerSpan.contains("14%") {
            let rewrite: String
            switch action {
            case .tighten:
                rewrite = "We need to pause the v2.4 release on Jan 24 because an unannounced webhook payload schema change affected 14% of our validation events."
            case .nativePolish:
                rewrite = "We are holding the v2.4 release scheduled for Jan 24 after a recent webhook payload schema update caused 14% of our staging test events to fail."
            default:
                rewrite = "To ensure a stable rollout, we will need to hold the v2.4 release planned for Jan 24 while we align on the recent webhook payload schema update, which currently impacts 14% of our test events."
            }
            let back = isZhUi
                ? "为确保上线稳定，我们需要暂缓原定于 1月24日 的 v2.4 发布，以便双方先对齐近期 webhook 载荷结构变更（目前影响了 14% 的测试事件）。"
                : "To ensure a stable release, we need to hold the Jan 24 v2.4 launch while we align on the recent webhook payload schema update affecting 14% of test events."
            let rationale = (isZhUi
                ? "去除了指责性措辞与感叹号，保留了 v2.4、Jan 24 与 14% 关键事实，使语气更适合跨团队协作排障。"
                : "Removed blame-heavy phrasing and exclamation mark while keeping v2.4, Jan 24, and 14% verbatim for constructive cross-team resolution.") + noteSuffix
            return formatTaggedOutput(rewrite: rewrite, backTranslation: back, rationale: rationale)
        }

        // Generic deterministic demo rewrite for any user-written span
        let baseFacts = ComposePolishAiEngine.auditFacts(original: span.text, polished: span.text).items.map(\.token).joined(separator: ", ")
        let factClause = baseFacts.isEmpty ? "" : (targetLanguage == .zhHans ? "（关键信息：\(baseFacts)）" : " (\(baseFacts))")
        let genericRewrite: String
        switch targetLanguage {
        case .zhHans:
            genericRewrite = "为便于双方顺利推进，现就该部分内容同步确认如下：\(span.text)\(note.isEmpty ? "" : " — \(note)")"
        case .ja:
            genericRewrite = "円滑な進行のため、該当箇所につきまして以下の通りご確認をお願いいたします：\(span.text)"
        default:
            switch action {
            case .tighten:
                genericRewrite = "To keep things on track: \(span.text)\(factClause)"
            case .soften:
                genericRewrite = "Whenever convenient, could we align on the following update: \(span.text)\(factClause)"
            case .expand:
                genericRewrite = "Following up on the context above, please note the detailed update below: \(span.text)\(factClause)"
            default:
                genericRewrite = "Please find the refined update for this section: \(span.text)\(factClause)"
            }
        }
        let genericBack = isZhUi
            ? "【盲回译核验】\(span.text)\(baseFacts.isEmpty ? "" : "（完整保留：\(baseFacts)）")"
            : "Back-translation check: \(span.text)\(baseFacts.isEmpty ? "" : " (Preserved: \(baseFacts))")"
        let genericRationale = (isZhUi
            ? "已在演示模式下按「\(action.localizedTitle(localeCode: uiLocaleCode))」完成局部改写，数字与专名均已校验保留。"
            : "Applied '\(action.localizedTitle(localeCode: uiLocaleCode))' in demo mode with all detected figures and glossary terms preserved.") + noteSuffix
        return formatTaggedOutput(rewrite: genericRewrite, backTranslation: genericBack, rationale: genericRationale)
    }

    private static func formatTaggedOutput(rewrite: String, backTranslation: String, rationale: String) -> String {
        """
        \(rewriteMarker)
        \(rewrite)
        \(backTranslationMarker)
        \(backTranslation)
        \(rationaleMarker)
        \(rationale)
        """
    }
}
