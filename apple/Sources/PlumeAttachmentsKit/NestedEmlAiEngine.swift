import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift, `Sendable` engine powering the Nested `.eml` AI Bilingual Forensic Decoder
/// and Cross-Language Escalation Studio: fingerprinting, cache keys, language detection,
/// `[SEG N]` paragraph translation with glossary directives, forensic prompts/parsers,
/// local heuristic fallback, Evidence Fact Guard, Markdown export, and offline `--demo` fixtures.
public enum NestedEmlAiEngine: Sendable {
    public static let defaultMaxParagraphs = 24
    public static let defaultMaxChars = 10_000
    public static let defaultChunkMaxParagraphs = 20
    public static let defaultChunkMaxChars = 8_000

    // MARK: - Fingerprinting & Cache Keys

    public static func contentFingerprint(for inspection: NestedEmlInspection) -> String {
        let msg = inspection.message
        let canonical = [
            inspection.fileName, String(inspection.depth), msg.messageId, msg.subject,
            String(msg.sanitizedPreviewText.prefix(8_000)),
        ].joined(separator: "\u{1F}")
        return String(format: "%016llx", fnv1a64(canonical))
    }

    public static func briefCacheKey(for inspection: NestedEmlInspection, targetLanguage: TranslationTargetLanguage) -> String {
        "nested_eml_ai_brief:\(contentFingerprint(for: inspection)):\(targetLanguage.rawValue)"
    }

    public static func translationCacheKey(
        for inspection: NestedEmlInspection,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String
    ) -> String {
        "nested_eml_ai_tr:\(contentFingerprint(for: inspection)):\(targetLanguage.rawValue):\(glossaryFingerprint)"
    }

    public static func encodeBrief(_ brief: NestedEmlAiForensicBrief) -> String? {
        (try? JSONEncoder().encode(brief)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeBrief(_ json: String) -> NestedEmlAiForensicBrief? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(NestedEmlAiForensicBrief.self, from: $0) }
    }

    public static func encodeTranslation(_ translation: NestedEmlBilingualTranslation) -> String? {
        (try? JSONEncoder().encode(translation)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeTranslation(_ json: String) -> NestedEmlBilingualTranslation? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(NestedEmlBilingualTranslation.self, from: $0) }
    }

    // MARK: - Source Language Detection

    public static func detectSourceLanguage(for inspection: NestedEmlInspection) -> TranslationTargetLanguage {
        let msg = inspection.message
        let sample = "\(msg.subject)\n\(msg.sanitizedPreviewText.prefix(1_800))".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return .en }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese, .traditionalChinese: return .zhHans
            case .english: return .en
            case .japanese: return .ja
            case .korean: return .ko
            case .french: return .fr
            case .german: return .de
            case .spanish: return .es
            default: break
            }
        }

        var cjk = 0, kana = 0, hangul = 0
        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) { kana += 1 }
            else if (0xAC00...0xD7AF).contains(v) { hangul += 1 }
            else if (0x4E00...0x9FFF).contains(v) { cjk += 1 }
        }
        if kana >= 2 { return .ja }
        if hangul >= 2 { return .ko }
        if cjk >= 2 { return .zhHans }
        return .en
    }

    // MARK: - Paragraph Splitting & [SEG N] Glossary Translation

    private static func extractAllParagraphs(from inspection: NestedEmlInspection) -> [String] {
        let rawSource = inspection.message.sanitizedPreviewText.trimmingCharacters(in: .whitespacesAndNewlines)
        let effective = rawSource.isEmpty ? inspection.message.plainBody.trimmingCharacters(in: .whitespacesAndNewlines) : rawSource
        guard !effective.isEmpty else { return [] }

        let normalized = effective.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var candidates = normalized.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if candidates.count == 1, let only = candidates.first, only.contains("\n"), only.count > 120 {
            let lines = only.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if lines.count > 1 { candidates = lines }
        }
        return candidates
    }

    /// Splits a nested `.eml` body into sequential translation chunks without truncating long threads.
    public static func splitParagraphChunks(
        from inspection: NestedEmlInspection,
        maxParagraphsPerChunk: Int = defaultChunkMaxParagraphs,
        maxCharsPerChunk: Int = defaultChunkMaxChars
    ) -> [[String]] {
        let candidates = extractAllParagraphs(from: inspection)
        guard !candidates.isEmpty else { return [] }

        let safeMaxP = max(1, maxParagraphsPerChunk)
        let safeMaxC = max(200, maxCharsPerChunk)
        var chunks: [[String]] = []
        var current: [String] = []
        var currentChars = 0

        for paragraph in candidates {
            if paragraph.count > safeMaxC {
                if !current.isEmpty {
                    chunks.append(current)
                    current = []
                    currentChars = 0
                }
                var cursor = paragraph.startIndex
                while cursor < paragraph.endIndex {
                    let end = paragraph.index(cursor, offsetBy: safeMaxC, limitedBy: paragraph.endIndex) ?? paragraph.endIndex
                    let slice = String(paragraph[cursor..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !slice.isEmpty { chunks.append([slice]) }
                    cursor = end
                }
                continue
            }

            if !current.isEmpty && (current.count >= safeMaxP || currentChars + paragraph.count > safeMaxC) {
                chunks.append(current)
                current = []
                currentChars = 0
            }
            current.append(paragraph)
            currentChars += paragraph.count
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// Alias matching multi-chunk helper naming for callers splitting long `.eml` threads.
    public static func splitParagraphsInChunks(
        from inspection: NestedEmlInspection,
        maxParagraphsPerChunk: Int = defaultChunkMaxParagraphs,
        maxCharsPerChunk: Int = defaultChunkMaxChars
    ) -> [[String]] {
        splitParagraphChunks(
            from: inspection,
            maxParagraphsPerChunk: maxParagraphsPerChunk,
            maxCharsPerChunk: maxCharsPerChunk
        )
    }

    public static func splitParagraphs(
        from inspection: NestedEmlInspection,
        maxParagraphs: Int = defaultMaxParagraphs,
        maxChars: Int = defaultMaxChars
    ) -> (paragraphs: [String], wasTruncated: Bool) {
        let candidates = extractAllParagraphs(from: inspection)
        guard !candidates.isEmpty else { return ([], false) }

        let safeMaxP = max(1, maxParagraphs), safeMaxC = max(200, maxChars)
        var result: [String] = []
        var totalChars = 0, wasTruncated = false
        for p in candidates {
            if result.count >= safeMaxP || totalChars >= safeMaxC { wasTruncated = true; break }
            let remaining = safeMaxC - totalChars
            if p.count > remaining {
                if result.isEmpty { result.append(String(p.prefix(remaining))) }
                wasTruncated = true
                break
            }
            result.append(p)
            totalChars += p.count
        }
        return (result, wasTruncated)
    }

    public static func buildGlossaryDirective(entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !active.isEmpty else { return "" }
        let rules = active.prefix(20).map { entry -> String in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            if entry.effectivePreserveOriginal { return "- Keep \"\(src)\" verbatim." }
            return "- Translate \"\(src)\" as \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\"."
        }.joined(separator: "\n")
        return "[GLOSSARY RULES - DO NOT ECHO THIS HEADER]\n\(rules)\n[END GLOSSARY]\n\n"
    }

    public static func encodeSegmentedBody(paragraphs: [String], glossaryEntries: [TranslationGlossaryEntry] = []) -> String {
        let directive = buildGlossaryDirective(entries: glossaryEntries)
        let segments = paragraphs.enumerated().map { "[SEG \($0.offset)]\n\($0.element)" }.joined(separator: "\n\n")
        return directive + segments
    }

    public static func parseSegmentedTranslation(_ raw: String, originalParagraphs: [String]) -> [NestedEmlBilingualParagraph] {
        guard !originalParagraphs.isEmpty else { return [] }
        let cleaned = stripGlossaryEcho(raw)
        var mapped: [Int: String] = [:]

        if let regex = try? NSRegularExpression(pattern: #"\[SEG\s*(\d+)\]\s*:?"#, options: [.caseInsensitive]) {
            let ns = cleaned as NSString
            let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            for (idx, match) in matches.enumerated() {
                guard match.numberOfRanges >= 2, let segId = Int(ns.substring(with: match.range(at: 1))) else { continue }
                let start = match.range.location + match.range.length
                let end = (idx + 1 < matches.count) ? matches[idx + 1].range.location : ns.length
                guard end >= start else { continue }
                let slice = ns.substring(with: NSRange(location: start, length: end - start)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !slice.isEmpty { mapped[segId] = slice }
            }
        }

        if mapped.isEmpty {
            let parts = cleaned.replacingOccurrences(of: "\r\n", with: "\n")
                .components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            for (idx, part) in parts.enumerated() where idx < originalParagraphs.count { mapped[idx] = part }
        }

        return originalParagraphs.enumerated().map { idx, orig in
            let tr = mapped[idx] ?? (originalParagraphs.count == 1 ? cleaned : orig)
            return NestedEmlBilingualParagraph(id: idx, original: orig, translated: tr.isEmpty ? orig : tr)
        }
    }

    // MARK: - Forensic Brief Prompt, Parser & Local Fallback

    public static func buildForensicPrompt(inspection: NestedEmlInspection, targetLanguage: TranslationTargetLanguage) -> String {
        let msg = inspection.message, sec = inspection.security
        let detected = detectSourceLanguage(for: inspection)
        let attList = msg.attachments.map { "\($0.safeFilename) (\($0.contentType), \($0.sizeBytes) B)" }.joined(separator: "; ")
        return """
        Analyze this nested .eml attachment and return ONLY valid JSON (no markdown fences) in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Metadata: File=\(inspection.fileName) (depth \(inspection.depth)/\(inspection.maxDepth)), DetectedLang=\(detected.rawValue), From=\(msg.from), To=\(msg.to), Cc=\(msg.cc), Date=\(msg.dateRaw), Subject=\(msg.subject), Message-ID=\(msg.messageId), Attachments=\(attList.isEmpty ? "none" : attList)
        Security: replyToMismatch=\(sec.replyToMismatch), replyTo=\(sec.replyToAddress ?? "none"), auth=\(sec.authResultsSnippet ?? "none"), suspiciousHosts=\(sec.suspiciousHostHints.joined(separator: ", ")), blockedImages=\(sec.blockedRemoteImageCount), blockedScripts=\(sec.blockedScriptCount)
        Body:
        \(String(msg.sanitizedPreviewText.prefix(4_500)))
        JSON schema: {"detectedSourceLanguage":"en|zh-Hans|ja|ko|fr|de|es","riskLevel":"safe|caution|highRisk|critical","headline":"1-line verdict","executiveSummary":"2-4 sentence summary","securityPlainExplanation":"plain-language security explanation","facts":[{"category":"amount|deadline|commitment|identity|security|attachment","label":"short label","verbatimValue":"exact verbatim quote","bilingualExplanation":"explanation"}],"recommendedActions":["step 1","step 2"]}
        """
    }

    public static func parseForensicBrief(
        raw: String,
        inspection: NestedEmlInspection,
        targetLanguage: TranslationTargetLanguage
    ) -> NestedEmlAiForensicBrief {
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return buildHeuristicBrief(inspection: inspection, targetLanguage: targetLanguage)
        }

        let detected = firstNonEmpty(obj["detectedSourceLanguage"] as? String, obj["detected_source_language"] as? String)
            ?? detectSourceLanguage(for: inspection).rawValue
        let floorRisk = heuristicRiskLevel(for: inspection.security)
        let parsedRisk = mapRiskLevel(firstNonEmpty(obj["riskLevel"] as? String, obj["risk_level"] as? String) ?? "") ?? floorRisk
        let finalRisk = parsedRisk.sortRank >= floorRisk.sortRank ? parsedRisk : floorRisk

        let headline = firstNonEmpty(obj["headline"] as? String) ?? ""
        let summary = firstNonEmpty(obj["executiveSummary"] as? String, obj["executive_summary"] as? String) ?? ""
        let securityText = firstNonEmpty(obj["securityPlainExplanation"] as? String, obj["security_plain_explanation"] as? String) ?? ""
        guard !headline.isEmpty || !summary.isEmpty else {
            return buildHeuristicBrief(inspection: inspection, targetLanguage: targetLanguage)
        }

        var facts: [NestedEmlAiExtractedFact] = []
        if let rawFacts = obj["facts"] as? [[String: Any]] {
            for (idx, item) in rawFacts.prefix(8).enumerated() {
                let cat = NestedEmlAiFactCategory(rawValue: (item["category"] as? String ?? "commitment").lowercased()) ?? .commitment
                let label = firstNonEmpty(item["label"] as? String) ?? ""
                let verbatim = firstNonEmpty(item["verbatimValue"] as? String, item["verbatim_value"] as? String) ?? ""
                let explain = firstNonEmpty(item["bilingualExplanation"] as? String, item["bilingual_explanation"] as? String) ?? ""
                guard !label.isEmpty || !verbatim.isEmpty else { continue }
                facts.append(NestedEmlAiExtractedFact(
                    id: "ai-fact-\(idx)", category: cat,
                    label: label.isEmpty ? verbatim : label,
                    verbatimValue: verbatim.isEmpty ? label : verbatim,
                    bilingualExplanation: explain
                ))
            }
        }
        let actions = (obj["recommendedActions"] as? [String] ?? obj["recommended_actions"] as? [String] ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        let fallback = buildHeuristicBrief(inspection: inspection, targetLanguage: targetLanguage)
        return NestedEmlAiForensicBrief(
            detectedSourceLanguage: detected,
            targetLanguage: targetLanguage,
            riskLevel: finalRisk,
            headline: headline.isEmpty ? fallback.headline : headline,
            executiveSummary: summary.isEmpty ? fallback.executiveSummary : summary,
            securityPlainExplanation: securityText.isEmpty ? fallback.securityPlainExplanation : securityText,
            facts: facts.isEmpty ? fallback.facts : facts,
            recommendedActions: actions.isEmpty ? fallback.recommendedActions : actions,
            isHeuristicFallback: false
        )
    }

    public static func buildHeuristicBrief(
        inspection: NestedEmlInspection,
        targetLanguage: TranslationTargetLanguage
    ) -> NestedEmlAiForensicBrief {
        let isZh = targetLanguage == .zhHans
        let msg = inspection.message, sec = inspection.security
        let detected = detectSourceLanguage(for: inspection)
        let risk = heuristicRiskLevel(for: sec)
        let subject = msg.displaySubject(localeCode: isZh ? "zh-Hans" : "en")
        let sender = msg.displaySender(localeCode: isZh ? "zh-Hans" : "en")
        let lead = String(msg.sanitizedPreviewText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))

        let headline: String = switch risk {
        case .critical: isZh ? "严重风险：检测到 Reply-To 域名不匹配与可疑 Punycode 域名" : "Critical alert: Reply-To domain mismatch and suspicious Punycode host detected"
        case .highRisk: isZh ? "高风险预警：回复地址或可疑域名与发件人不符" : "High risk: Reply-To address or suspicious host diverges from sender"
        case .caution: isZh ? "需复核：嵌套邮件含追踪元素或鉴权提醒" : "Review needed: tracking elements or authentication caveats found"
        case .safe: isZh ? "本地邮件头校验正常：\(subject)" : "Local header scan clean: \(subject)"
        }
        let summary = isZh
            ? "该嵌套邮件由 \(sender) 发出（主题：\(subject)），含 \(msg.attachments.count) 个内嵌附件。正文摘录：\(lead.isEmpty ? "（无纯文本正文）" : lead)"
            : "Nested email from \(sender) (subject: \"\(subject)\") with \(msg.attachments.count) embedded attachment(s). Excerpt: \(lead.isEmpty ? "(no plain body)" : lead)"

        var secReasons: [String] = []
        if sec.replyToMismatch, let replyTo = sec.replyToAddress {
            secReasons.append(isZh ? "Reply-To（\(replyTo)）与发件域不一致，直接回复可能被劫持。" : "Reply-To (\(replyTo)) differs from the From domain; replying directly risks hijack.")
        }
        if !sec.suspiciousHostHints.isEmpty {
            let hosts = sec.suspiciousHostHints.joined(separator: ", ")
            secReasons.append(isZh ? "检测到可疑 Punycode 域名（\(hosts)）。" : "Detected suspicious Punycode lookalike host(s): \(hosts).")
        }
        if sec.totalBlockedTrackers > 0 {
            secReasons.append(isZh ? "已离线拦截 \(sec.blockedRemoteImageCount) 个远程追踪图与 \(sec.blockedScriptCount) 段脚本。" : "Blocked \(sec.blockedRemoteImageCount) remote image(s) and \(sec.blockedScriptCount) script(s) offline.")
        }
        if let auth = sec.authResultsSnippet, !auth.isEmpty {
            secReasons.append(isZh ? "鉴权记录：\(auth)" : "Auth record: \(auth)")
        }
        if secReasons.isEmpty {
            secReasons.append(isZh ? "未发现 Reply-To 欺骗、可疑 Punycode 域名或被拦截脚本。" : "No Reply-To spoofing, Punycode hosts, or blocked scripts detected.")
        }

        var facts: [NestedEmlAiExtractedFact] = []
        if sec.replyToMismatch, let replyTo = sec.replyToAddress {
            facts.append(.init(id: "local-sec-replyto", category: .security, label: isZh ? "异常 Reply-To" : "Mismatched Reply-To", verbatimValue: replyTo, bilingualExplanation: isZh ? "与发件人主域不符，切勿直接回复。" : "Diverges from From domain; do not reply directly."))
        }
        if let host = sec.suspiciousHostHints.first {
            facts.append(.init(id: "local-sec-punycode", category: .security, label: isZh ? "可疑 Punycode 域名" : "Suspicious Punycode Host", verbatimValue: host, bilingualExplanation: isZh ? "xn-- 编码疑似仿冒域名。" : "xn-- IDN lookalike host indicator."))
        }
        if let amount = firstMatch(in: msg.sanitizedPreviewText, pattern: #"(?:USD|EUR|GBP|JPY|CNY|RMB|\$|€|£|¥)\s?[0-9][0-9,]*(?:\.[0-9]{1,2})?"#) {
            facts.append(.init(id: "local-amount-0", category: .amount, label: isZh ? "正文金额" : "Mentioned Amount", verbatimValue: amount, bilingualExplanation: isZh ? "正文提取的原始金额。" : "Verbatim monetary figure in email body."))
        }
        if !msg.messageId.isEmpty {
            facts.append(.init(id: "local-msgid", category: .identity, label: isZh ? "原始 Message-ID" : "Original Message-ID", verbatimValue: msg.messageId, bilingualExplanation: isZh ? "审计追溯唯一标识。" : "RFC 5322 identifier for audit citations."))
        }
        if let att = msg.attachments.first {
            facts.append(.init(id: "local-att-0", category: .attachment, label: isZh ? "内嵌附件" : "Embedded Attachment", verbatimValue: att.safeFilename, bilingualExplanation: isZh ? "共 \(msg.attachments.count) 个内嵌附件。" : "\(msg.attachments.count) embedded attachment(s)."))
        }

        let actions: [String] = risk.sortRank >= 2
            ? (isZh ? ["切勿回复异常 Reply-To，先通过官方渠道带外核验。", "将原始 Message-ID 与邮件头鉴权记录上报安全/财务团队。", "核验通过前暂停资金放行或账户变更。"]
                    : ["Do not reply to the mismatched Reply-To; verify out-of-band via trusted channels.", "Escalate Message-ID and Authentication-Results to Security/Finance.", "Hold wire transfers or account updates until verification succeeds."])
            : (isZh ? ["核对原始发件人、日期与内嵌附件是否与主邮件一致。", "使用下方工作台起草跨语言回复或内部摘要。"]
                    : ["Verify sender identity, date, and embedded attachments against the parent thread.", "Use the Escalation Studio below to draft a verified bilingual response."])

        return NestedEmlAiForensicBrief(
            detectedSourceLanguage: detected.rawValue, targetLanguage: targetLanguage, riskLevel: risk,
            headline: headline, executiveSummary: summary, securityPlainExplanation: secReasons.joined(separator: " "),
            facts: facts, recommendedActions: actions, isHeuristicFallback: true
        )
    }

    // MARK: - Escalation Prompt, Parser, Recipient & Evidence Fact Guard

    public static func suggestedRecipient(for intent: NestedEmlEscalationIntent, inspection: NestedEmlInspection) -> String {
        switch intent {
        case .replyOriginal, .requestClarification:
            return extractFirstEmail(from: inspection.message.from) ?? ""
        case .internalEscalation:
            return extractFirstEmail(from: inspection.message.cc) ?? extractFirstEmail(from: inspection.message.to) ?? ""
        case .securityReport:
            return "security@plume.local"
        }
    }

    public static func buildEscalationPrompt(
        inspection: NestedEmlInspection,
        brief: NestedEmlAiForensicBrief?,
        selectedFacts: [NestedEmlAiExtractedFact],
        intent: NestedEmlEscalationIntent,
        tone: NestedEmlEscalationTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage
    ) -> String {
        let msg = inspection.message
        let factLines = selectedFacts.map { "- [\($0.category.rawValue)] \($0.label): \($0.verbatimValue)" }.joined(separator: "\n")
        return """
        Draft a professional email from the nested .eml evidence below. Return ONLY valid JSON (no markdown fences).
        Intent=\(intent.rawValue), Tone=\(tone.rawValue), TargetLang=\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)), BackTransLang=\(nativeLanguage.nativeName) (\(nativeLanguage.aiLanguageCode))
        Metadata: File=\(inspection.fileName), From=\(msg.from), To=\(msg.to), Date=\(msg.dateRaw), Subject=\(msg.subject), Message-ID=\(msg.messageId), ReplyToMismatch=\(inspection.security.replyToMismatch) (\(inspection.security.replyToAddress ?? "none"))
        Summary: \(brief?.executiveSummary ?? String(msg.sanitizedPreviewText.prefix(800)))
        Selected Facts (preserve verbatim amounts, dates, emails, and Message-IDs):
        \(factLines.isEmpty ? "- Reference nested email metadata" : factLines)
        JSON: {"subject":"...","body":"...","backTranslationSubject":"...","backTranslationBody":"..."}
        """
    }

    public static func parseEscalationDraft(
        raw: String,
        fallbackSubject: String,
        inspection: NestedEmlInspection,
        selectedFacts: [NestedEmlAiExtractedFact],
        intent: NestedEmlEscalationIntent,
        tone: NestedEmlEscalationTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage
    ) -> NestedEmlEscalationDraft? {
        guard let jsonStr = extractFirstJsonObject(from: raw),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = firstNonEmpty(obj["body"] as? String) else { return nil }

        let subject = firstNonEmpty(obj["subject"] as? String) ?? fallbackSubject
        let backSubj = firstNonEmpty(obj["backTranslationSubject"] as? String, obj["back_translation_subject"] as? String) ?? subject
        let backBody = firstNonEmpty(obj["backTranslationBody"] as? String, obj["back_translation_body"] as? String) ?? body
        let guardResult = verifyEvidenceFacts(draftSubject: subject, draftBody: body, inspection: inspection, selectedFacts: selectedFacts)

        return NestedEmlEscalationDraft(
            intent: intent, tone: tone, recipientSuggestion: suggestedRecipient(for: intent, inspection: inspection),
            subject: subject, body: body, backTranslationSubject: backSubj, backTranslationBody: backBody,
            targetLanguage: targetLanguage, nativeLanguage: nativeLanguage, factGuard: guardResult
        )
    }

    public static func verifyEvidenceFacts(
        draftSubject: String,
        draftBody: String,
        inspection: NestedEmlInspection,
        selectedFacts: [NestedEmlAiExtractedFact]
    ) -> NestedEmlFactGuardResult {
        let haystackLower = "\(draftSubject)\n\(draftBody)".lowercased()
        let haystackCompact = haystackLower.replacingOccurrences(of: ",", with: "")
        var candidates: [(NestedEmlAiFactCategory, String)] = []
        var seen: Set<String> = []

        func appendToken(_ category: NestedEmlAiFactCategory, _ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 3, trimmed.count <= 96 else { return }
            if seen.insert(trimmed.lowercased()).inserted { candidates.append((category, trimmed)) }
        }

        for fact in selectedFacts { appendToken(fact.category, fact.verbatimValue) }
        if let senderEmail = extractFirstEmail(from: inspection.message.from) { appendToken(.identity, senderEmail) }
        let cleanedId = inspection.message.messageId.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
        if !cleanedId.isEmpty { appendToken(.identity, cleanedId) }
        if let amount = firstMatch(in: inspection.message.sanitizedPreviewText, pattern: #"(?:USD|EUR|GBP|JPY|CNY|RMB|\$|€|£|¥)\s?[0-9][0-9,]*(?:\.[0-9]{1,2})?"#) {
            appendToken(.amount, amount)
        }
        if let dateHit = firstMatch(in: inspection.message.dateRaw, pattern: #"\b\d{1,2}\s+[A-Za-z]{3}\s+\d{4}\b"#) {
            appendToken(.deadline, dateHit)
        }

        let items = candidates.prefix(8).enumerated().map { idx, entry -> NestedEmlFactGuardItem in
            let tokenLower = entry.1.lowercased()
            let tokenUnwrapped = tokenLower.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
            let tokenCompact = tokenUnwrapped.replacingOccurrences(of: ",", with: "")
            let preserved = haystackLower.contains(tokenLower)
                || (tokenUnwrapped.count >= 4 && haystackLower.contains(tokenUnwrapped))
                || (tokenCompact.count >= 4 && haystackCompact.contains(tokenCompact))
            return NestedEmlFactGuardItem(id: "fg-\(idx)-\(tokenUnwrapped.prefix(12))", category: entry.0, token: entry.1, isPreserved: preserved)
        }
        return NestedEmlFactGuardResult(items: items)
    }

    // MARK: - Bilingual Markdown Export

    public static func exportBilingualMarkdown(
        inspection: NestedEmlInspection,
        brief: NestedEmlAiForensicBrief?,
        translation: NestedEmlBilingualTranslation?,
        localeCode: String
    ) -> String {
        let l = { (key: String) in NestedEmlAiL10n.string(key, localeCode: localeCode) }
        var lines: [String] = [
            "# \(l("nested_eml_ai.md.title"))", "",
            "- **\(l("nested_eml_ai.md.file"))**: `\(LocalArchiveParser.sanitizeFilename(inspection.fileName))`",
            "- **From**: \(inspection.message.displaySender(localeCode: localeCode))",
            "- **Subject**: \(inspection.message.displaySubject(localeCode: localeCode))",
        ]
        if let brief {
            lines.append("- **\(l("nested_eml_ai.md.risk"))**: \(l(brief.riskLevel.l10nKey)) — \(brief.headline)")
            lines.append(contentsOf: ["", "## \(l("nested_eml_ai.brief.summary_heading"))", "", brief.executiveSummary])
            lines.append(contentsOf: ["", "## \(l("nested_eml_ai.md.security"))", "", brief.securityPlainExplanation])
            if !brief.facts.isEmpty {
                lines.append(contentsOf: ["", "## \(l("nested_eml_ai.md.facts"))", ""])
                lines.append(contentsOf: brief.facts.map { "- **[\(l($0.category.l10nKey))] \($0.label)**: `\($0.verbatimValue)` — \($0.bilingualExplanation)" })
            }
            if !brief.recommendedActions.isEmpty {
                lines.append(contentsOf: ["", "## \(l("nested_eml_ai.md.actions"))", ""])
                lines.append(contentsOf: brief.recommendedActions.map { "- \($0)" })
            }
        }
        if let translation, !translation.paragraphs.isEmpty {
            lines.append(contentsOf: ["", "## \(l("nested_eml_ai.md.bilingual_body")) (\(translation.targetLanguage.nativeName))", ""])
            if !translation.translatedSubject.isEmpty {
                lines.append(contentsOf: ["**\(l("nested_eml_ai.bilingual.subject_label"))**: \(translation.translatedSubject)", ""])
            }
            for p in translation.paragraphs {
                lines.append(contentsOf: ["> \(p.original)", "", p.translated, ""])
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Offline --demo Fixtures

    public static func demoForensicBrief(
        inspection: NestedEmlInspection,
        targetLanguage: TranslationTargetLanguage
    ) -> NestedEmlAiForensicBrief {
        let isZh = targetLanguage == .zhHans
        let sec = inspection.security, msg = inspection.message
        let detected = detectSourceLanguage(for: inspection)

        if sec.replyToMismatch || !sec.suspiciousHostHints.isEmpty {
            let replyTo = sec.replyToAddress ?? "settlement@urgent-wire.xn--pple-43d.example"
            let host = sec.suspiciousHostHints.first ?? "urgent-wire.xn--pple-43d.example"
            let msgId = msg.messageId.isEmpty ? "<nested-demo-20251218@acme-partner.example>" : msg.messageId
            return NestedEmlAiForensicBrief(
                detectedSourceLanguage: detected.rawValue, targetLanguage: targetLanguage, riskLevel: .critical,
                headline: isZh ? "严重欺诈预警：SPF/DKIM 虽通过，但 Reply-To 被篡改为仿冒 Punycode 域名"
                               : "Critical BEC Alert: SPF/DKIM pass on sender, but Reply-To hijacks to a Punycode lookalike host",
                executiveSummary: isZh
                    ? "该嵌套邮件表面来自 Acme Billing Desk（billing@acme-partner.example），要求复核 Q4 对账单并打款，同时内嵌 12 月 18 日法务审批邮件（上限 $15,000 USD）。尽管外层 SPF/DKIM/DMARC 通过，但 Reply-To 指向外部 Punycode 仿冒域名，存在高危商务邮件劫持（BEC）风险。"
                    : "Purports to come from Acme Billing Desk (billing@acme-partner.example) requesting Q4 reconciliation review and payment with an attached Dec 18 legal approval ($15,000 USD cap). Although outer SPF/DKIM/DMARC pass, Reply-To redirects replies to an external Punycode lookalike domain — a classic BEC hijack pattern.",
                securityPlainExplanation: isZh
                    ? "通俗解读：寄信服务器确实属于 acme-partner.example（SPF/DKIM/DMARC 均为 pass），但邮件头插入了异常 Reply-To（\(replyTo)），其中 \(host) 属于 xn-- Punycode 伪装域名；Plume 亦离线拦截了 1 个远程追踪像素。直接回复将把敏感付款信息发给攻击者。"
                    : "Plain-language verdict: SPF, DKIM, and DMARC pass for acme-partner.example, yet Reply-To redirects to \(replyTo) using deceptive xn-- Punycode host \(host). Plume also blocked 1 remote tracking pixel offline. Replying directly risks leaking payment details.",
                facts: [
                    .init(id: "demo-fact-replyto", category: .security, label: isZh ? "异常 Reply-To 劫持地址" : "Hijacked Reply-To Address", verbatimValue: replyTo, bilingualExplanation: isZh ? "与 From 域不一致且含 Punycode 仿冒主机。" : "Diverges from acme-partner.example with a lookalike Punycode host."),
                    .init(id: "demo-fact-amount", category: .amount, label: isZh ? "Q4 对账结算金额" : "Q4 Settlement Amount", verbatimValue: "$14,280.00", bilingualExplanation: isZh ? "reconciliation-q4.csv 载明待复核金额 $14,280.00（低于法务上限 $15,000 USD）。" : "reconciliation-q4.csv lists $14,280.00 pending review (within $15,000 USD legal cap)."),
                    .init(id: "demo-fact-msgid", category: .identity, label: isZh ? "取证 Message-ID" : "Forensic Message-ID", verbatimValue: msgId, bilingualExplanation: isZh ? "可供安全与审计团队定位原始邮件传输日志。" : "Anchor RFC 5322 Message-ID for security and audit log correlation."),
                    .init(id: "demo-fact-att", category: .attachment, label: isZh ? "嵌套审批邮件" : "Nested Approval .eml", verbatimValue: "prior-approval.eml", bilingualExplanation: isZh ? "二级 .eml 明确声明“未授权变更任何银行收款账户”。" : "Embedded depth-1 .eml states no banking coordinate changes were authorized."),
                ],
                recommendedActions: isZh
                    ? ["立即暂停向 Reply-To 或新账户打款，通过既有官方联系人带外核验。", "切勿向 settlement@urgent-wire.xn--pple-43d.example 回复任何对账单。", "将完整邮件头取证包与原始 Message-ID 上报安全与财务团队。"]
                    : ["Freeze wire transfers and verify banking coordinates out-of-band with Acme.", "Never reply to settlement@urgent-wire.xn--pple-43d.example with reconciliation files.", "Escalate full header telemetry and original Message-ID to Security & Finance."],
                isHeuristicFallback: false
            )
        }

        return NestedEmlAiForensicBrief(
            detectedSourceLanguage: detected.rawValue, targetLanguage: targetLanguage, riskLevel: .safe,
            headline: isZh ? "法务审批邮件校验通过：批准上限 $15,000 USD 且禁止变更收款账户"
                           : "Verified Legal Approval: Q4 settlement approved up to $15,000 USD with banking freeze",
            executiveSummary: isZh
                ? "由 Legal Counsel（counsel@acme-partner.example）发出，SPF/DKIM/DMARC 全部通过且无 Reply-To 异常。正文确认依据 MSA-2025 批准 Q4 结算上限 $15,000 USD，并明确未授权变更银行收款账户。"
                : "Sent by Legal Counsel (counsel@acme-partner.example) with clean SPF/DKIM/DMARC pass and no Reply-To anomalies. Confirms Q4 settlement up to $15,000 USD under MSA-2025 and explicitly freezes banking coordinate changes.",
            securityPlainExplanation: isZh
                ? "SPF=pass、DKIM=pass、DMARC=pass 完整一致，无追踪像素、脚本或 Punycode 域名，可作为可信审批证据引用。"
                : "Full SPF/DKIM/DMARC pass with zero remote trackers, scripts, or lookalike hosts. Safe to cite as primary approval proof.",
            facts: [
                .init(id: "demo-inner-cap", category: .amount, label: isZh ? "审批金额上限" : "Approved Settlement Cap", verbatimValue: "$15,000 USD", bilingualExplanation: isZh ? "MSA-2025 框架下最高批准额度。" : "Maximum approved Q4 payout under MSA-2025."),
                .init(id: "demo-inner-policy", category: .commitment, label: isZh ? "收款账户锁定声明" : "No Banking Change Clause", verbatimValue: "No banking coordinate changes were authorized.", bilingualExplanation: isZh ? "直接反驳外层邮件诱导更改收款账户的行为。" : "Directly refutes any attempt to redirect settlement coordinates."),
                .init(id: "demo-inner-ref", category: .identity, label: isZh ? "审批编号" : "Approval Reference", verbatimValue: "#APR-902", bilingualExplanation: isZh ? "18 Dec 2025 签发的法务审批追踪号。" : "Legal approval reference issued 18 Dec 2025."),
            ],
            recommendedActions: isZh
                ? ["在内部财务审核工单中引用 #APR-902 与禁止变更账户声明。", "仅按系统既有归档银行账户执行 $15,000 USD 额度内结算。"]
                : ["Cite #APR-902 and the no-banking-change clause in the internal finance audit ticket.", "Release settlement strictly to pre-verified banking coordinates within $15,000 USD."],
            isHeuristicFallback: false
        )
    }

    public static func demoBilingualTranslation(
        inspection: NestedEmlInspection,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> NestedEmlBilingualTranslation {
        let isZh = targetLanguage == .zhHans
        let allParagraphs = splitParagraphChunks(from: inspection).flatMap { $0 }
        let subject: String = if inspection.message.subject.contains("Q4") {
            isZh ? "回复：Q4 供应商对账单与付款确认（含嵌套审批邮件）" : "Re: Q4 Vendor Reconciliation & Payment Confirmation (with Nested Approval Email)"
        } else if inspection.message.subject.contains("APR-902") {
            isZh ? "前置审批参考编号 #APR-902" : "Prior Approval Reference #APR-902"
        } else { inspection.message.subject }

        let pairs = allParagraphs.enumerated().map { idx, orig -> NestedEmlBilingualParagraph in
            let tr: String
            if orig.contains("对账单") || orig.contains("Reply-To") {
                tr = isZh ? orig : (orig.contains("Reply-To")
                    ? "Note: Please verify that the Reply-To domain matches the original sender before initiating any wire transfer."
                    : "Hello, please review the attached Q4 reconciliation statement and the original legal approval email.")
            } else if orig.contains("MSA-2025") || orig.contains("banking coordinate") {
                tr = isZh ? (orig.contains("banking") ? "已确认：根据 MSA-2025 协议批准 Q4 结算上限 $15,000 USD；未授权任何银行账户坐标变更。" : "已确认：依据 MSA-2025 协议批准 Q4 结算，上限为 $15,000 USD。") : orig
            } else {
                tr = isZh ? "【译文】\(orig)" : "[Translated] \(orig)"
            }
            return NestedEmlBilingualParagraph(id: idx, original: orig, translated: tr)
        }
        return NestedEmlBilingualTranslation(
            targetLanguage: targetLanguage, translatedSubject: subject, paragraphs: pairs,
            wasTruncated: false, glossaryTermCount: glossaryEntries.filter(\.isEnabled).count
        )
    }

    public static func demoEscalationDraft(
        inspection: NestedEmlInspection,
        brief: NestedEmlAiForensicBrief?,
        selectedFacts: [NestedEmlAiExtractedFact],
        intent: NestedEmlEscalationIntent,
        tone: NestedEmlEscalationTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage
    ) -> NestedEmlEscalationDraft {
        let sender = extractFirstEmail(from: inspection.message.from) ?? "billing@acme-partner.example"
        let msgId = inspection.message.messageId.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
        let factBullets = selectedFacts.map { "• \($0.label): \($0.verbatimValue)" }.joined(separator: "\n")
        let evidence = factBullets.isEmpty ? "• Sender: \(sender)\n• Message-ID: \(msgId.isEmpty ? inspection.fileName : msgId)" : factBullets

        let (subjectEn, bodyEn) = buildTemplateDraft(intent: intent, tone: tone, inspection: inspection, sender: sender, msgId: msgId, evidence: evidence, isZh: false)
        let (subjectZh, bodyZh) = buildTemplateDraft(intent: intent, tone: tone, inspection: inspection, sender: sender, msgId: msgId, evidence: evidence, isZh: true)
        let subject = targetLanguage == .zhHans ? subjectZh : subjectEn
        let body = targetLanguage == .zhHans ? bodyZh : bodyEn
        let guardResult = verifyEvidenceFacts(draftSubject: subject, draftBody: body, inspection: inspection, selectedFacts: selectedFacts)

        return NestedEmlEscalationDraft(
            intent: intent, tone: tone, recipientSuggestion: suggestedRecipient(for: intent, inspection: inspection),
            subject: subject, body: body,
            backTranslationSubject: nativeLanguage == .zhHans ? subjectZh : subjectEn,
            backTranslationBody: nativeLanguage == .zhHans ? bodyZh : bodyEn,
            targetLanguage: targetLanguage, nativeLanguage: nativeLanguage, factGuard: guardResult
        )
    }

    // MARK: - Private Helpers

    private static func buildTemplateDraft(
        intent: NestedEmlEscalationIntent,
        tone: NestedEmlEscalationTone,
        inspection: NestedEmlInspection,
        sender: String,
        msgId: String,
        evidence: String,
        isZh: Bool
    ) -> (String, String) {
        let subjBase = inspection.message.subject.isEmpty ? inspection.fileName : inspection.message.subject
        let closing = isZh
            ? (tone == .legalFormal ? "特此正式函告并留存审计记录。" : "期待您的及时确认。")
            : (tone == .legalFormal ? "Please treat this notice as part of our formal compliance audit record." : "Thank you for your prompt confirmation.")
        switch intent {
        case .replyOriginal:
            return isZh
                ? ("回复：\(subjBase)（核验确认）", "您好，\n\n我们已审阅您转发的嵌套邮件（发件人：\(sender)，Message-ID：\(msgId)）。为确保结算安全，请就以下关键证据条目予以确认：\n\(evidence)\n\n在收到带外书面确认前，将暂缓处理任何账户或条款变更。\(closing)")
                : ("Re: \(subjBase) — Verification Required", "Hello,\n\nWe reviewed the forwarded email (From: \(sender), Message-ID: \(msgId)). Before proceeding, please confirm the following evidence items:\n\(evidence)\n\nAll settlement updates remain on hold until out-of-band verification succeeds. \(closing)")
        case .internalEscalation:
            return isZh
                ? ("[内部升级] 嵌套邮件取证复核：\(subjBase)", "各位同事，\n\n请协助复核嵌套邮件（发件人：\(sender)，Message-ID：\(msgId)）。AI 取证解码提取的关键证据如下：\n\(evidence)\n\n建议财务与法务在放行付款前完成二次核验。\(closing)")
                : ("[Internal Escalation] Forensic Review: \(subjBase)", "Team,\n\nEscalating nested email (From: \(sender), Message-ID: \(msgId)) for Finance & Legal review. Key extracted evidence:\n\(evidence)\n\nPlease complete dual verification before authorizing any settlement release. \(closing)")
        case .securityReport:
            return isZh
                ? ("[安全上报] 疑似邮件劫持 / Reply-To 异常：\(subjBase)", "安全与合规团队：\n\n我们在审阅嵌套邮件 \(inspection.fileName)（发件人：\(sender)，Message-ID：\(msgId)）时检测到高危邮件头异常：\n\(evidence)\n\n已暂停直接回复与汇款，请协助排查发件链路并阻断可疑域名。\(closing)")
                : ("[Security Alert] Suspected Reply-To Hijack / Spoofing: \(subjBase)", "Security & Compliance Team,\n\nWe detected high-risk header anomalies while inspecting nested email \(inspection.fileName) (From: \(sender), Message-ID: \(msgId)):\n\(evidence)\n\nDirect replies and wire transfers have been paused pending header investigation. \(closing)")
        case .requestClarification:
            return isZh
                ? ("请求带外核验与补充证明：\(subjBase)", "您好，\n\n针对嵌套邮件（发件人：\(sender)，Message-ID：\(msgId)），请通过既有官方渠道提供以下条目的补充核验凭证：\n\(evidence)\n\n核验完成后我们将第一时间推进后续流程。\(closing)")
                : ("Out-of-Band Verification Request: \(subjBase)", "Hello,\n\nRegarding nested email (From: \(sender), Message-ID: \(msgId)), please provide out-of-band confirmation and supporting proof for:\n\(evidence)\n\nWe will proceed immediately once verification is complete. \(closing)")
        }
    }

    private static func heuristicRiskLevel(for sec: NestedEmlSecuritySummary) -> NestedEmlAiRiskLevel {
        if sec.replyToMismatch && !sec.suspiciousHostHints.isEmpty { return .critical }
        if sec.replyToMismatch || !sec.suspiciousHostHints.isEmpty || sec.blockedScriptCount > 0 { return .highRisk }
        if let auth = sec.authResultsSnippet?.lowercased(), auth.contains("fail") || auth.contains("softfail") { return .highRisk }
        return sec.blockedRemoteImageCount > 0 ? .caution : .safe
    }

    private static func mapRiskLevel(_ raw: String) -> NestedEmlAiRiskLevel? {
        switch raw.lowercased().replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "") {
        case "safe", "low": .safe
        case "caution", "medium", "moderate": .caution
        case "highrisk", "high": .highRisk
        case "critical", "severe": .critical
        default: nil
        }
    }

    private static func firstNonEmpty(_ values: String?...) -> String? {
        for v in values {
            if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        }
        return nil
    }

    private static func stripGlossaryEcho(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let endRange = text.range(of: "[END GLOSSARY]", options: [.caseInsensitive]) {
            return String(text[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func extractFirstJsonObject(from text: String) -> String? {
        var depth = 0, inString = false, escaped = false
        var startIdx: String.Index?
        for idx in text.indices {
            let ch = text[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
                continue
            }
            if ch == "\"" { inString = true }
            else if ch == "{" { if depth == 0 { startIdx = idx }; depth += 1 }
            else if ch == "}" { depth -= 1; if depth == 0, let s = startIdx { return String(text[s...idx]) } }
        }
        return nil
    }

    private static func extractFirstEmail(from text: String) -> String? {
        firstMatch(in: text, pattern: #"[A-Za-z0-9._%+'-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+"#)?.lowercased()
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard !text.isEmpty, let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: match.range)
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return hash
    }
}
