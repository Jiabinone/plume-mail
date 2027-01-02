import Foundation
import NaturalLanguage
import PlumeModels

/// Pure, stateless engine for `/ai <shorthand>` trailing detection, recipient language inference,
/// context-grounded `{{variable}}` extraction, Fact Guard checks, SQLite cache keys, and `--demo` fixtures.
public enum ComposeSlashAiEngine: Sendable {
    public static let maxAiIntentLength = 280

    // MARK: - Trailing /ai Detection & Replacement

    /// Detects a trailing `/ai` or `/ai <intent>` command inside the editable compose region
    /// (above `signatureBlock`), without matching normal `/slug` templates (like `/air`) or URLs.
    public static func detectTrailingAiQuery(
        in body: String,
        signatureBlock: String = ""
    ) -> ComposeSlashAiQuery? {
        guard !body.isEmpty else { return nil }

        let editableEnd = resolveEditableEndIndex(in: body, signatureBlock: signatureBlock)
        guard editableEnd > body.startIndex else { return nil }

        let lineStart: String.Index
        if let lastNewline = body[..<editableEnd].lastIndex(of: "\n") {
            lineStart = body.index(after: lastNewline)
        } else {
            lineStart = body.startIndex
        }

        let trailingLine = body[lineStart..<editableEnd]
        guard let slashIdx = trailingLine.range(of: "/ai", options: [.backwards, .caseInsensitive])?.lowerBound else {
            return nil
        }

        if slashIdx > lineStart {
            let prevChar = body[body.index(before: slashIdx)]
            guard prevChar.isWhitespace else { return nil }
        }

        let afterAi = body.index(slashIdx, offsetBy: 3)
        if afterAi < editableEnd {
            let boundaryChar = body[afterAi]
            guard boundaryChar == " " || boundaryChar == "\t" else { return nil }
        }

        let intentSlice = body[afterAi..<editableEnd]
        guard intentSlice.count <= maxAiIntentLength else { return nil }

        let intent = intentSlice.trimmingCharacters(in: .whitespacesAndNewlines)
        return ComposeSlashAiQuery(
            rawMatchRange: slashIdx..<editableEnd,
            intentText: intent,
            isFreeformAiCommand: true
        )
    }

    /// Replaces the `/ai ...` command cleanly with `expandedText`, or inserts above `signatureBlock`
    /// if the studio was opened from the toolbar/template bar without an active `/ai` token.
    public static func applyAiExpansion(
        in body: String,
        query: ComposeSlashAiQuery?,
        expandedText: String,
        signatureBlock: String = ""
    ) -> String {
        let trimmed = expandedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return body }

        if let query,
           query.rawMatchRange.lowerBound >= body.startIndex,
           query.rawMatchRange.upperBound <= body.endIndex {
            var updated = body
            updated.replaceSubrange(query.rawMatchRange, with: trimmed)
            return updated
        }

        let editableEnd = resolveEditableEndIndex(in: body, signatureBlock: signatureBlock)
        let prefix = String(body[..<editableEnd])
        let suffix = String(body[editableEnd...])
        let cleanPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextEditable = cleanPrefix.isEmpty ? trimmed : "\(cleanPrefix)\n\n\(trimmed)"
        return suffix.isEmpty ? nextEditable : ComposeSignatureHelper.rejoin(
            editableBody: nextEditable,
            trailingSignatureBlock: suffix
        )
    }

    // MARK: - Recipient Language Auto-Detection

    /// Infers the most likely target language for a reply using explicit preference hints,
    /// incoming email language (`NLLanguageRecognizer`), and recipient email TLD hints.
    public static func detectRecipientLanguage(
        recipients: [String],
        replySubject: String? = nil,
        replyBody: String? = nil,
        preferredLanguageHint: TranslationTargetLanguage? = nil
    ) -> TranslationTargetLanguage {
        if let preferredLanguageHint {
            return preferredLanguageHint
        }

        let combinedSample = [replySubject ?? "", replyBody ?? ""]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        if !combinedSample.isEmpty,
           let detectedCode = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combinedSample) {
            return TranslationTargetLanguage.from(code: detectedCode)
        }

        for raw in recipients {
            let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard let atIdx = norm.lastIndex(of: "@") else { continue }
            let domain = String(norm[norm.index(after: atIdx)...])
            if domain.hasSuffix(".jp") { return .ja }
            if domain.hasSuffix(".de") || domain.hasSuffix(".at") { return .de }
            if domain.hasSuffix(".fr") { return .fr }
            if domain.hasSuffix(".kr") { return .ko }
            if domain.hasSuffix(".cn") || domain.hasSuffix(".tw") || domain.hasSuffix(".hk") { return .zhHans }
            if domain.hasSuffix(".es") || domain.hasSuffix(".mx") { return .es }
        }

        return .en
    }

    // MARK: - Context-Aware {{Variable}} Extractor

    /// Extracts grounded values for placeholder keys from compose metadata and replied-to thread context.
    public static func suggestVariablesFromContext(
        keys: [String],
        templateContext: ReplyTemplateRenderer.Context,
        subject: String,
        draftBody: String,
        replyBody: String?
    ) -> [ComposeSlashVariableSuggestion] {
        guard !keys.isEmpty else { return [] }
        let searchCorpus = [subject, draftBody, replyBody ?? ""]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n")

        var results: [ComposeSlashVariableSuggestion] = []
        for rawKey in keys {
            let norm = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let suggestion = resolveVariable(
                rawKey: rawKey,
                normKey: norm,
                templateContext: templateContext,
                subject: subject,
                corpus: searchCorpus
            ) {
                results.append(suggestion)
            }
        }
        return results
    }

    private static func resolveVariable(
        rawKey: String,
        normKey: String,
        templateContext: ReplyTemplateRenderer.Context,
        subject: String,
        corpus: String
    ) -> ComposeSlashVariableSuggestion? {
        switch normKey {
        case "recipient_name", "sender_name", "first_name", "name", "client_name", "contact":
            if let name = nonEmpty(templateContext.senderName) {
                return ComposeSlashVariableSuggestion(
                    key: rawKey,
                    suggestedValue: name,
                    sourceExcerpt: "To: \(name)",
                    confidence: .high
                )
            }
            if let email = nonEmpty(templateContext.senderEmail),
               let local = email.split(separator: "@").first {
                let candidate = String(local).replacingOccurrences(of: ".", with: " ").capitalized
                return ComposeSlashVariableSuggestion(
                    key: rawKey,
                    suggestedValue: candidate,
                    sourceExcerpt: email,
                    confidence: .medium
                )
            }
            return nil

        case "sender_email", "email", "recipient_email":
            guard let email = nonEmpty(templateContext.senderEmail) else { return nil }
            return ComposeSlashVariableSuggestion(
                key: rawKey,
                suggestedValue: email,
                sourceExcerpt: "To: \(email)",
                confidence: .high
            )

        case "my_name", "owner", "assignee":
            guard let myName = nonEmpty(templateContext.myName) else { return nil }
            return ComposeSlashVariableSuggestion(
                key: rawKey,
                suggestedValue: myName,
                sourceExcerpt: "From: \(myName)",
                confidence: .high
            )

        case "company", "org", "organization", "account", "client":
            return extractCompanySuggestion(
                rawKey: rawKey,
                senderEmail: templateContext.senderEmail,
                corpus: corpus
            )

        case "subject", "topic", "project", "deliverable":
            return extractTopicSuggestion(rawKey: rawKey, subject: subject, corpus: corpus)

        case "date", "today":
            let formatted = PlumeDateFormatterPool.shared.string(
                from: templateContext.date,
                dateFormat: "yyyy-MM-dd",
                locale: Locale(identifier: "en_US_POSIX"),
                timeZone: .current
            )
            return ComposeSlashVariableSuggestion(
                key: rawKey,
                suggestedValue: formatted,
                sourceExcerpt: "Today",
                confidence: .high
            )

        case "deadline", "due_date", "target_date", "eta", "schedule", "meeting_time":
            return firstRegexSuggestion(
                rawKey: rawKey,
                corpus: corpus,
                patterns: [
                    #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b"#,
                    #"\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2}(?:,\s*20\d{2})?\b"#,
                    #"\d{1,2}月\d{1,2}[日号]"#,
                    #"\b(?:Monday|Tuesday|Wednesday|Thursday|Friday)\s*(?:\d{1,2}:\d{2}\s*(?:AM|PM)?)?"#,
                    #"(?:下?周[一二三四五六日天]|星期[一二三四五六日天])(?:\s*[上下]午\s*\d{1,2}[点:]\d{0,2})?"#,
                ],
                confidence: .high
            )

        case "amount", "price", "total", "budget", "quote", "fee":
            return firstRegexSuggestion(
                rawKey: rawKey,
                corpus: corpus,
                patterns: [
                    #"(?:[$€£¥￥]|USD|EUR|GBP|CNY|RMB|JPY)\s*\d[\d,]*(?:\.\d{1,2})?(?:\s?[kKmM])?"#,
                    #"\d[\d,]*(?:\.\d{1,2})?\s*(?:USD|EUR|GBP|CNY|RMB|JPY|美元|欧元|日元|人民币|元)"#,
                ],
                confidence: .high
            )

        case "invoice_id", "invoice", "order_id", "order", "tracking_number", "ticket_id", "po_number", "reference":
            return firstRegexSuggestion(
                rawKey: rawKey,
                corpus: corpus,
                patterns: [
                    #"\b(?:INV|ORD|PO|TRK|TICKET|REF|CASE)-\d{2,6}(?:-\d{2,6})?\b"#,
                    #"#[A-Z0-9]{4,12}"#,
                ],
                confidence: .high
            )

        default:
            return nil
        }
    }

    private static func extractCompanySuggestion(
        rawKey: String,
        senderEmail: String?,
        corpus: String
    ) -> ComposeSlashVariableSuggestion? {
        let genericDomains: Set<String> = [
            "gmail.com", "outlook.com", "hotmail.com", "icloud.com", "me.com",
            "yahoo.com", "qq.com", "163.com", "126.com", "foxmail.com", "proton.me",
        ]
        if let email = nonEmpty(senderEmail),
           let atIdx = email.lastIndex(of: "@") {
            let domain = String(email[email.index(after: atIdx)...]).lowercased()
            if !genericDomains.contains(domain),
               let brand = domain.split(separator: ".").first,
               brand.count >= 2 {
                return ComposeSlashVariableSuggestion(
                    key: rawKey,
                    suggestedValue: String(brand).capitalized,
                    sourceExcerpt: "@\(domain)",
                    confidence: .medium
                )
            }
        }
        return firstRegexSuggestion(
            rawKey: rawKey,
            corpus: corpus,
            patterns: [#"「([^」]{2,24})」"#, #"\b([A-Z][A-Za-z0-9]+(?:\s+(?:Labs|Inc|Corp|AI|Tech|Studio|GmbH|KK)))\b"#],
            captureGroup: 1,
            confidence: .medium
        )
    }

    private static func extractTopicSuggestion(
        rawKey: String,
        subject: String,
        corpus: String
    ) -> ComposeSlashVariableSuggestion? {
        if let quoted = firstRegexSuggestion(
            rawKey: rawKey,
            corpus: corpus,
            patterns: [#"「([^」]{2,36})」"#, #""([^"]{3,36})""#],
            captureGroup: 1,
            confidence: .medium
        ) {
            return quoted
        }
        var cleaned = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["Re:", "RE:", "Fwd:", "FWD:", "回复：", "回复:", "转发：", "转发:"] {
            if cleaned.hasPrefix(prefix) {
                cleaned = String(cleaned.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        guard !cleaned.isEmpty else { return nil }
        return ComposeSlashVariableSuggestion(
            key: rawKey,
            suggestedValue: cleaned,
            sourceExcerpt: "Subject",
            confidence: .medium
        )
    }

    private static func firstRegexSuggestion(
        rawKey: String,
        corpus: String,
        patterns: [String],
        captureGroup: Int = 0,
        confidence: ComposeSlashVariableConfidence
    ) -> ComposeSlashVariableSuggestion? {
        let nsCorpus = corpus as NSString
        let fullRange = NSRange(location: 0, length: nsCorpus.length)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: corpus, range: fullRange),
                  captureGroup < match.numberOfRanges else {
                continue
            }
            let targetRange = match.range(at: captureGroup)
            guard targetRange.location != NSNotFound, targetRange.length > 0 else { continue }
            let value = nsCorpus.substring(with: targetRange).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            let excerptStart = max(0, targetRange.location - 18)
            let excerptEnd = min(nsCorpus.length, targetRange.location + targetRange.length + 18)
            let excerpt = nsCorpus.substring(with: NSRange(location: excerptStart, length: excerptEnd - excerptStart))
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return ComposeSlashVariableSuggestion(
                key: rawKey,
                suggestedValue: value,
                sourceExcerpt: excerpt,
                confidence: confidence
            )
        }
        return nil
    }

    // MARK: - Fact Guard & Insertion Formatting

    /// Compares numbers, currencies, dates, IDs, emails, and URLs between source texts and output.
    public static func verifyFacts(
        sourceTexts: [String],
        generatedText: String
    ) -> ComposeSlashAiFactGuard {
        let combinedSource = sourceTexts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        guard !combinedSource.isEmpty else {
            return ComposeSlashAiFactGuard(sourceFacts: [], preservedFacts: [], missingFacts: [], isVerified: true)
        }

        let sourceFacts = extractCriticalFacts(from: combinedSource)
        let missing = ComposeCrossLangEngine.verifyFactualPreservation(
            original: combinedSource,
            translated: generatedText
        )
        let lowerGen = generatedText.lowercased()
        var mergedMissing = missing
        for fact in sourceFacts where fact.contains("-") || fact.contains("#") {
            if !lowerGen.contains(fact.lowercased()) && !mergedMissing.contains(fact) {
                mergedMissing.append(fact)
            }
        }
        let missingSet = Set(mergedMissing.map { $0.lowercased() })
        let preserved = sourceFacts.filter { !missingSet.contains($0.lowercased()) }

        return ComposeSlashAiFactGuard(
            sourceFacts: sourceFacts,
            preservedFacts: preserved,
            missingFacts: mergedMissing,
            isVerified: mergedMissing.isEmpty
        )
    }

    private static func extractCriticalFacts(from text: String) -> [String] {
        let patterns = [
            #"\b(?:INV|ORD|PO|TRK|TICKET|REF|CASE)-\d{2,6}(?:-\d{2,6})?\b"#,
            #"(?:[$€£¥￥]|USD|EUR|GBP|CNY|RMB|JPY)\s*\d[\d,.]*(?:\s?[kKmMbB])?"#,
            #"\d{1,4}[-/]\d{1,2}(?:[-/]\d{1,4})?"#,
            #"\d+(?:\.\d+)?%"#,
            #"\b\d{1,3}(?:,\d{3})+(?:\.\d+)?\b"#,
            #"\b\d+(?:\.\d+)?\b"#,
        ]
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        var occupied: [NSRange] = []
        var facts: [String] = []
        var seen = Set<String>()

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: text, range: fullRange) {
                let r = match.range
                if occupied.contains(where: { NSIntersectionRange($0, r).length > 0 }) { continue }
                occupied.append(r)
                let tok = nsText.substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tok.isEmpty && seen.insert(tok.lowercased()).inserted {
                    facts.append(tok)
                }
            }
        }
        return facts
    }

    /// Formats the final text for insertion as either target-only or bilingual stacked reference.
    public static func formatForInsertion(
        mode: ComposeSlashAiInsertMode,
        targetText: String,
        backTranslationText: String,
        localeCode: String
    ) -> String {
        let cleanTarget = targetText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTarget.isEmpty else { return "" }
        switch mode {
        case .targetOnly:
            return cleanTarget
        case .bilingualStacked:
            let cleanBack = backTranslationText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanBack.isEmpty, cleanBack != cleanTarget else {
                return cleanTarget
            }
            let header = ComposeSlashAiL10n.string("compose.slash.ai.bilingual_ref_header", localeCode: localeCode)
            return "\(cleanTarget)\n\n\(header)\n\(cleanBack)"
        }
    }

    // MARK: - SQLite Cache & Live AI Prompt Builders

    public static func cacheKey(
        source: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeSlashAiTone,
        glossaryFingerprint: String,
        uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [normUi, targetLanguage.rawValue, tone.rawValue, glossaryFingerprint, source]
            .joined(separator: "\u{0000}")
        return "compose_slash_ai:v1:\(ComposeQuoteAiEngine.fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ result: ComposeSlashAiExpansionResult) -> String? {
        guard result.usedLiveAi else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(result) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String) -> ComposeSlashAiExpansionResult? {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(ComposeSlashAiExpansionResult.self, from: data) else {
            return nil
        }
        return ComposeSlashAiExpansionResult(
            sourceInput: decoded.sourceInput,
            targetLanguage: decoded.targetLanguage,
            tone: decoded.tone,
            expandedTargetText: decoded.expandedTargetText,
            backTranslationText: decoded.backTranslationText,
            variableSuggestions: decoded.variableSuggestions,
            glossaryAppliedCount: decoded.glossaryAppliedCount,
            factGuard: decoded.factGuard,
            usedLiveAi: decoded.usedLiveAi,
            fromCache: true,
            isDemo: false
        )
    }

    public static func buildExpansionPrompt(
        sourceText: String,
        isFreeformCommand: Bool,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeSlashAiTone,
        replyContext: String?
    ) -> String {
        let modeNote = isFreeformCommand
            ? "Expand the user's brief shorthand intent into a complete, ready-to-send email paragraph (without adding a signature or subject header)."
            : "Adapt and translate the email snippet naturally into \(targetLanguage.nativeName), preserving paragraph structure."
        let contextExcerpt = nonEmpty(replyContext).map { String($0.prefix(600)) }
        var lines = [
            modeNote,
            "Target language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).",
            "Tone: \(tone.promptDirective).",
            "Preserve all numbers, currency amounts, dates, times, URLs, and IDs verbatim. Return only the email body text.",
        ]
        if let contextExcerpt {
            lines.append("Thread context for grounding:\n\(contextExcerpt)")
        }
        lines.append("Input:\n\(sourceText)")
        return lines.joined(separator: "\n\n")
    }

    public static func buildVariableAutofillPrompt(
        keys: [String],
        subject: String,
        draftBody: String,
        replyBody: String?
    ) -> String {
        let keyList = keys.joined(separator: ", ")
        let context = [
            "Extract values ONLY if grounded in the email context below for these keys: \(keyList).",
            "Return valid JSON array of {\"key\": string, \"value\": string, \"excerpt\": string}. Skip keys not present.",
            "Subject: \(subject)",
            "Draft:\n\(String(draftBody.prefix(800)))",
            "Reply context:\n\(String((replyBody ?? "").prefix(1200)))",
        ]
        return context.joined(separator: "\n\n")
    }

    public static func parseVariableAutofillResponse(
        _ rawText: String,
        allowedKeys: [String]
    ) -> [ComposeSlashVariableSuggestion] {
        let cleaned = cleanAiOutput(rawText)
        let allowedLookup = Dictionary(uniqueKeysWithValues: allowedKeys.map { ($0.lowercased(), $0) })

        struct Item: Decodable {
            let key: String
            let value: String
            let excerpt: String?
        }

        if let start = cleaned.firstIndex(of: "["),
           let end = cleaned.lastIndex(of: "]"),
           start <= end,
           let data = String(cleaned[start...end]).data(using: .utf8),
           let items = try? JSONDecoder().decode([Item].self, from: data) {
            return items.compactMap { item in
                guard let matchedKey = allowedLookup[item.key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] else {
                    return nil
                }
                let val = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !val.isEmpty else { return nil }
                return ComposeSlashVariableSuggestion(
                    key: matchedKey,
                    suggestedValue: val,
                    sourceExcerpt: item.excerpt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "AI Context",
                    confidence: .inferred,
                    isFactVerified: true
                )
            }
        }
        return []
    }

    public static func cleanAiOutput(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    // MARK: - Demo Fixtures & Presets

    public static func quickIntents(localeCode: String) -> [ComposeSlashAiQuickIntent] {
        [
            ComposeSlashAiQuickIntent(
                id: "reschedule",
                label: ComposeSlashAiL10n.string("compose.slash.ai.intent.reschedule.label", localeCode: localeCode),
                prompt: ComposeSlashAiL10n.string("compose.slash.ai.intent.reschedule.prompt", localeCode: localeCode),
                sfSymbol: "calendar.badge.clock"
            ),
            ComposeSlashAiQuickIntent(
                id: "quote",
                label: ComposeSlashAiL10n.string("compose.slash.ai.intent.quote.label", localeCode: localeCode),
                prompt: ComposeSlashAiL10n.string("compose.slash.ai.intent.quote.prompt", localeCode: localeCode),
                sfSymbol: "doc.text.fill"
            ),
            ComposeSlashAiQuickIntent(
                id: "followup",
                label: ComposeSlashAiL10n.string("compose.slash.ai.intent.followup.label", localeCode: localeCode),
                prompt: ComposeSlashAiL10n.string("compose.slash.ai.intent.followup.prompt", localeCode: localeCode),
                sfSymbol: "arrow.uturn.forward"
            ),
            ComposeSlashAiQuickIntent(
                id: "handoff",
                label: ComposeSlashAiL10n.string("compose.slash.ai.intent.handoff.label", localeCode: localeCode),
                prompt: ComposeSlashAiL10n.string("compose.slash.ai.intent.handoff.prompt", localeCode: localeCode),
                sfSymbol: "shippingbox"
            ),
        ]
    }

    public static func demoVariableSuggestions(
        for keys: [String],
        localeCode: String
    ) -> [ComposeSlashVariableSuggestion] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let presets: [String: (String, String)] = [
            "company": ("Acme Robotics", isZh ? "演示客户上下文" : "Demo Account"),
            "project": (isZh ? "Q2 多语种上线项目" : "Q2 Localization Rollout", isZh ? "演示项目" : "Demo Project"),
            "deadline": ("2027-01-15", isZh ? "演示排期" : "Demo Schedule"),
            "amount": ("$12,500", isZh ? "演示报价" : "Demo Quote"),
            "price": ("$12,500", isZh ? "演示报价" : "Demo Quote"),
            "invoice_id": ("INV-2027-0418", isZh ? "演示账单号" : "Demo Invoice"),
            "order_id": ("ORD-90421", isZh ? "演示订单号" : "Demo Order"),
            "owner": ("Kenji Sato", isZh ? "演示负责人" : "Demo Lead"),
            "sender_name": ("Kenji Sato", isZh ? "演示收件人" : "Demo Recipient"),
            "recipient_name": ("Kenji Sato", isZh ? "演示收件人" : "Demo Recipient"),
        ]
        return keys.compactMap { key in
            guard let match = presets[key.lowercased()] else { return nil }
            return ComposeSlashVariableSuggestion(
                key: key,
                suggestedValue: match.0,
                sourceExcerpt: match.1,
                confidence: .inferred,
                isFactVerified: true
            )
        }
    }

    public static func demoExpansionResult(
        sourceInput: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeSlashAiTone,
        variableSuggestions: [ComposeSlashVariableSuggestion],
        glossaryAppliedCount: Int,
        uiLocale: String
    ) -> ComposeSlashAiExpansionResult {
        let cleanInput = sourceInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let facts = extractCriticalFacts(from: cleanInput)
        let factSuffix = facts.isEmpty ? "" : " (\(facts.joined(separator: ", ")))"

        let expanded: String = switch targetLanguage {
        case .en:
            demoEnglishExpansion(input: cleanInput, tone: tone, factSuffix: factSuffix)
        case .ja:
            demoJapaneseExpansion(tone: tone, factSuffix: factSuffix)
        case .de:
            "Sehr geehrte Damen und Herren,\n\nvielen Dank für Ihre Nachricht. Gerne bestätigen wir die abgestimmten Details und nächsten Schritte\(factSuffix).\n\nMit freundlichen Grüßen"
        case .fr:
            "Bonjour,\n\nJe vous remercie pour votre retour. Nous vous confirmons bien les modalités convenues ainsi que la prochaine étape\(factSuffix).\n\nBien cordialement,"
        case .ko:
            "안녕하세요.\n\n전달해 주신 일정 및 세부 조건을 확인하였으며, 말씀하신 내용대로 진행하고자 합니다\(factSuffix).\n\n감사합니다."
        case .es:
            "Estimado/a colega:\n\nGracias por su seguimiento. Confirmamos los detalles acordados y el calendario propuesto\(factSuffix).\n\nAtentamente,"
        case .zhHans:
            demoChineseExpansion(tone: tone, factSuffix: factSuffix)
        }

        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let backText: String
        if targetLanguage == TranslationTargetLanguage.from(code: uiLocale) {
            backText = expanded
        } else if isZhUi {
            backText = "【回译核对 · \(tone.localizedTitle(localeCode: uiLocale))】\n感谢您的跟进。我们希望将沟通安排在既定窗口，并确认关键条款与排期保持不变\(factSuffix)。如有任何需要微调的地方，请随时告知。"
        } else {
            backText = "[Back-Translation · \(tone.localizedTitle(localeCode: uiLocale))]\nThank you for your follow-up. We would like to confirm the proposed schedule and keep all agreed terms unchanged\(factSuffix). Please let us know if any adjustments are needed."
        }

        let guardResult = verifyFacts(sourceTexts: [cleanInput], generatedText: expanded)
        return ComposeSlashAiExpansionResult(
            sourceInput: cleanInput,
            targetLanguage: targetLanguage,
            tone: tone,
            expandedTargetText: expanded,
            backTranslationText: backText,
            variableSuggestions: variableSuggestions,
            glossaryAppliedCount: glossaryAppliedCount,
            factGuard: guardResult,
            usedLiveAi: false,
            fromCache: false,
            isDemo: true
        )
    }

    private static func demoEnglishExpansion(
        input: String,
        tone: ComposeSlashAiTone,
        factSuffix: String
    ) -> String {
        let lower = input.lowercased()
        let isReschedule = lower.contains("reschedul") || lower.contains("thursday") || input.contains("推迟") || input.contains("改期")
        if isReschedule {
            return switch tone {
            case .executive:
                "Would Thursday at 3:00 PM work to align on our next milestone? Please note our scope and pricing remain unchanged\(factSuffix)."
            case .warm:
                "Thanks for your flexibility! Could we move our chat to Thursday at 3:00 PM? Everything on our scope and pricing stays exactly the same\(factSuffix)."
            case .formal:
                "We kindly request moving our upcoming review to Thursday at 3:00 PM, while confirming that all commercial terms remain unchanged\(factSuffix)."
            case .concise:
                "Requesting to move our review to Thursday 3:00 PM; terms unchanged\(factSuffix)."
            }
        }
        return switch tone {
        case .executive:
            "Thank you for your follow-up. We are aligned on the proposed deliverables and confirm the agreed terms\(factSuffix). Please share any final sign-off notes at your convenience."
        case .warm:
            "Thanks so much for getting back to us! Everything looks great on our side and we're happy to confirm the details\(factSuffix). Let us know if you need anything else!"
        case .formal:
            "Thank you for your correspondence. We hereby confirm the agreed specifications and delivery schedule\(factSuffix). Please let us know should you require additional documentation."
        case .concise:
            "Confirmed on our end — proceeding with the agreed plan\(factSuffix). Flag any blockers early."
        }
    }

    private static func demoJapaneseExpansion(tone: ComposeSlashAiTone, factSuffix: String) -> String {
        switch tone {
        case .warm:
            "ご連絡ありがとうございます。ご提案いただいた内容で進めたく存じます\(factSuffix)。引き続きよろしくお願いいたします。"
        case .concise:
            "お世話になっております。ご提示の条件にて確定いたします\(factSuffix)。ご確認のほどよろしくお願いいたします。"
        case .executive, .formal:
            "いつも大変お世話になっております。先ほどご連絡いただきました件につきまして、内容および条件を確認のうえ合意いたしました\(factSuffix)。何卒よろしくお願い申し上げます。"
        }
    }

    private static func demoChineseExpansion(tone: ComposeSlashAiTone, factSuffix: String) -> String {
        switch tone {
        case .warm:
            "您好！非常感谢您的跟进，这边已经核对好具体安排，相关报价与时间节点均按既定方案推进\(factSuffix)。如有需要微调的地方随时联系我！"
        case .concise:
            "您好，已确认相关安排与条款\(factSuffix)，请按既定计划推进。"
        case .executive, .formal:
            "您好：感谢您的跟进。经内部复核，我方确认按既定方案推进相关交付节点，所有商务条款保持不变\(factSuffix)。请查收并确认。"
        }
    }

    // MARK: - Private Helpers

    private static func resolveEditableEndIndex(
        in body: String,
        signatureBlock: String
    ) -> String.Index {
        if !signatureBlock.isEmpty, body.hasSuffix(signatureBlock) {
            var end = body.index(body.endIndex, offsetBy: -signatureBlock.count)
            if !signatureBlock.hasPrefix("\n") && !signatureBlock.hasPrefix("\r") {
                while end > body.startIndex {
                    let prev = body.index(before: end)
                    if body[prev] == "\n" || body[prev] == "\r" {
                        end = prev
                    } else {
                        break
                    }
                }
            }
            return end
        }
        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: nil)
        if !split.trailingSignatureBlock.isEmpty {
            return body.index(body.endIndex, offsetBy: -split.trailingSignatureBlock.count)
        }
        return body.endIndex
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
