import Foundation
import PlumeModels

/// Pure-Swift AI prompt builder, fence-tolerant JSON parser, deterministic fact-preservation guard,
/// offline heuristic rewriter, FNV-1a 12h cache serializer, and `--demo` showcase engine for
/// `ComposeDeliverabilityAiCoachSheetView`.
public enum ComposeDeliverabilityAiEngine: Sendable {
    private struct ExtractedToken {
        let kind: DeliverabilityFactKind
        let token: String
        let range: Range<String.Index>
    }

    // MARK: - FNV-1a Cache Keys & 12-Hour TTL Serialization

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        subject: String, editableBody: String, targetLanguage: DeliverabilityTargetLanguageOption, uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [normUi, targetLanguage.rawValue, subject, editableBody].joined(separator: "\u{0000}")
        return "deliverability_ai_v1:\(targetLanguage.rawValue):\(fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ report: DeliverabilityCoachReport) -> String? {
        guard report.sourceMode != .demo else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(DeliverabilityCoachCacheEnvelope(report: report)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> DeliverabilityCoachReport? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(DeliverabilityCoachCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now),
              envelope.report.sourceMode != .demo else { return nil }
        return envelope.report
    }

    // MARK: - Language Detection & Prompt Construction

    public static func resolveDraftLanguageCode(subject: String, editableBody: String, fallbackLocale: String) -> String {
        let combined = [subject, editableBody].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: "\n")
        if !combined.isEmpty, let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combined) {
            return TranslationTargetLanguage.from(code: detected).rawValue
        }
        return AppLanguage.from(code: fallbackLocale) == .zhHans ? "zh-Hans" : "en"
    }

    public static func buildCoachPrompt(
        subject: String, editableBody: String, report: ComposeDeliverabilityReport,
        targetLanguage: DeliverabilityTargetLanguageOption, uiLocale: String
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let uiLangName = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let detectedCode = resolveDraftLanguageCode(subject: subject, editableBody: editableBody, fallbackLocale: uiLocale)
        let resolvedTarget = targetLanguage.translationTarget ?? TranslationTargetLanguage.from(code: detectedCode)
        let targetDirective = targetLanguage == .auto
            ? "Keep the draft's primary language (\(resolvedTarget.nativeName), code \(resolvedTarget.rawValue))"
            : "Write all rewritten subjects and bodies in \(resolvedTarget.nativeName) (code \(resolvedTarget.rawValue))"

        let signalsSummary = report.signals.isEmpty
            ? "None (score \(report.score)/100 Clean — focus on cross-cultural warmth, clarity, and natural business phrasing)."
            : report.signals.map { sig in
                let ev = sig.evidence.isEmpty ? "" : " [evidence: \(sig.evidence.joined(separator: ", "))]"
                return "- \(sig.kind.rawValue) (\(sig.severity.rawValue), -\(sig.deduction))\(ev)"
            }.joined(separator: "\n")

        let facts = extractFactTokens(from: combinedText(subject: subject, body: editableBody))
        let factsList = facts.isEmpty ? "None extracted" : facts.map { "[\($0.kind.rawValue)] \($0.token)" }.joined(separator: ", ")
        let backTransHint = resolvedTarget.rawValue != (isZhUi ? "zh-Hans" : "en")
            ? "Provide \"back_translation_subject\" and \"back_translation_body\" in \(uiLangName) for each variant."
            : "Set \"back_translation_subject\" and \"back_translation_body\" to null."

        return """
        You are Plume Mail's Senior Email Deliverability & Cross-Cultural Business Coach.
        Diagnose why the draft below could trigger enterprise spam filters (Gmail, Outlook, corporate gateways) or feel culturally pushy/blunt, and generate 3 inbox-safe rewrite variants.
        Output ONLY a single valid JSON object (no markdown fences, no commentary outside JSON).
        Use \(uiLangName) for "overall_diagnosis", "findings[].bilingual_explanation", "findings[].remediation_tip", and "variants[].rationale".
        Rewrite language rule: \(targetDirective).
        \(backTransHint)

        CRITICAL RULES:
        1. Remove ALL shouting ALL-CAPS, repeated exclamation/question marks (!!! / ???), and spam triggers (URGENT, ACT NOW, CLICK HERE, 100% FREE, LIMITED TIME, GUARANTEED, WIRE TRANSFER, 限时, 免费, 立即领取, 稳赚).
        2. Preserve EVERY factual token verbatim: \(factsList). Do NOT invent or alter numbers, dates, currency amounts, emails, reference IDs, or URLs.
        3. Do NOT include a trailing email signature block ("-- ").
        4. Return ALL 3 styles in "variants": "warm_human", "concise_executive", "low_friction_follow_up".

        JSON Schema:
        {
          "overall_diagnosis": "2 concise sentences summarizing gateway spam risk & cross-cultural tone",
          "detected_language": "\(detectedCode)",
          "findings": [
            {"category": "subject_all_caps|spam_keywords|urgency_pressure|suspicious_link|cultural_tone", "severity": "critical|warning|info", "risky_snippet": "exact phrase", "bilingual_explanation": "why penalized", "remediation_tip": "actionable fix"}
          ],
          "variants": [
            {"style": "warm_human", "subject": "...", "body": "...", "rationale": "...", "back_translation_subject": null, "back_translation_body": null},
            {"style": "concise_executive", "subject": "...", "body": "...", "rationale": "...", "back_translation_subject": null, "back_translation_body": null},
            {"style": "low_friction_follow_up", "subject": "...", "body": "...", "rationale": "...", "back_translation_subject": null, "back_translation_body": null}
          ]
        }

        [LOCAL RADAR REPORT]
        Score: \(report.score)/100 (\(report.grade.rawValue))
        \(signalsSummary)
        [ORIGINAL SUBJECT]
        \(subject)
        [ORIGINAL BODY]
        \(editableBody)
        """
    }

    // MARK: - Fence-Tolerant JSON Parser & Deterministic Scorer

    public static func parseCoachResponse(
        _ rawText: String, originalSubject: String, originalBody: String,
        originalReport: ComposeDeliverabilityReport, targetLanguage: DeliverabilityTargetLanguageOption, uiLocale: String
    ) -> DeliverabilityCoachReport {
        let fallback = heuristicCoachReport(
            subject: originalSubject, editableBody: originalBody, report: originalReport,
            targetLanguage: targetLanguage, uiLocale: uiLocale
        )
        struct RawFinding: Decodable {
            let category: String?; let severity: String?; let risky_snippet: String?
            let bilingual_explanation: String?; let remediation_tip: String?
        }
        struct RawVariant: Decodable {
            let style: String?; let subject: String?; let body: String?; let rationale: String?
            let back_translation_subject: String?; let back_translation_body: String?
        }
        struct RawCoach: Decodable {
            let overall_diagnosis: String?; let detected_language: String?
            let findings: [RawFinding]?; let variants: [RawVariant]?
        }

        guard let jsonString = extractJsonObjectString(from: rawText),
              let data = jsonString.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(RawCoach.self, from: data) else {
            let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return fallback }
            return DeliverabilityCoachReport(
                originalReport: originalReport, overallDiagnosis: String(trimmed.prefix(480)),
                detectedDraftLanguage: fallback.detectedDraftLanguage, findings: fallback.findings,
                variants: fallback.variants, sourceMode: .ai
            )
        }

        let detectedLang = (parsed.detected_language ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDetected = detectedLang.isEmpty ? fallback.detectedDraftLanguage : detectedLang
        let resolvedTargetCode = (targetLanguage.translationTarget
            ?? TranslationTargetLanguage.from(code: resolvedDetected)).rawValue
        let diagnosis = (parsed.overall_diagnosis ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let parsedFindings: [DeliverabilityAiFinding] = (parsed.findings ?? []).compactMap { item in
            let explanation = (item.bilingual_explanation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !explanation.isEmpty else { return nil }
            let tip = (item.remediation_tip ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let snippet = (item.risky_snippet ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let category = (item.category ?? "deliverability").trimmingCharacters(in: .whitespacesAndNewlines)
            let sev = ComposeDeliverabilitySeverity(rawValue: (item.severity ?? "").lowercased()) ?? .warning
            return DeliverabilityAiFinding(
                category: category.isEmpty ? "deliverability" : category, severity: sev,
                riskySnippet: snippet.isEmpty ? "-" : snippet,
                bilingualExplanation: explanation, remediationTip: tip.isEmpty ? explanation : tip
            )
        }

        var variantsByStyle: [DeliverabilityRewriteStyle: DeliverabilityRewriteVariant] = [:]
        for item in parsed.variants ?? [] {
            guard let style = parseVariantStyle(item.style) else { continue }
            let subj = (item.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let body = (item.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !subj.isEmpty || !body.isEmpty else { continue }
            let finalSubj = subj.isEmpty ? ComposeDeliverabilityEngine.normalizeSubject(originalSubject) : subj
            let finalBody = body.isEmpty ? originalBody : body
            let rat = (item.rationale ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackVariant = fallback.variants.first(where: { $0.style == style })
            let backSubj = (item.back_translation_subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let backBody = (item.back_translation_body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            variantsByStyle[style] = buildScoredVariant(
                style: style, subject: finalSubj, body: finalBody,
                rationale: rat.isEmpty ? (fallbackVariant?.rationale ?? "") : rat,
                targetLanguageCode: resolvedTargetCode,
                backTranslationSubject: backSubj.isEmpty ? nil : backSubj,
                backTranslationBody: backBody.isEmpty ? nil : backBody,
                originalSubject: originalSubject, originalBody: originalBody, originalReport: originalReport
            )
        }

        let orderedVariants = DeliverabilityRewriteStyle.allCases.map { style in
            variantsByStyle[style] ?? fallback.variants.first(where: { $0.style == style })!
        }

        return DeliverabilityCoachReport(
            originalReport: originalReport,
            overallDiagnosis: diagnosis.isEmpty ? fallback.overallDiagnosis : diagnosis,
            detectedDraftLanguage: resolvedDetected,
            findings: parsedFindings.isEmpty ? fallback.findings : parsedFindings,
            variants: orderedVariants, sourceMode: .ai
        )
    }

    private static func parseVariantStyle(_ raw: String?) -> DeliverabilityRewriteStyle? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        if let exact = DeliverabilityRewriteStyle(rawValue: norm) { return exact }
        if norm.contains("warm") || norm.contains("human") { return .warmHuman }
        if norm.contains("concise") || norm.contains("exec") { return .conciseExecutive }
        if norm.contains("follow") || norm.contains("low") { return .lowFrictionFollowUp }
        return nil
    }

    public static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let closing = text.range(of: "```", options: .backwards) { text = String(text[..<closing.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped { escaped = false }
            else if ch == "\\" && inString { escaped = true }
            else if ch == "\"" { inString.toggle() }
            else if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(text[start...idx]) } }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    // MARK: - Short-Link Remediation Helpers

    public static let shortenerHosts: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl",
        "ow.ly", "is.gd", "dwz.cn", "suo.im",
        "cutt.ly", "rb.gy",
    ]

    public static func isShortenerHost(_ rawHost: String) -> Bool {
        var host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        guard !host.isEmpty else { return false }
        return shortenerHosts.contains(host) || shortenerHosts.contains(where: { host.hasSuffix(".\($0)") })
    }

    public static func detectedShortLinks(in text: String) -> [String] {
        guard !text.isEmpty,
              let regex = try? NSRegularExpression(pattern: #"https?://[^\s<>()\[\]"']+"#, options: [.caseInsensitive]) else {
            return []
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var matches: [String] = []
        for match in regex.matches(in: text, options: [], range: nsRange) {
            guard let range = Range(match.range, in: text) else { continue }
            let urlStr = trimTrailingUrlPunctuation(String(text[range]))
            guard !urlStr.isEmpty,
                  let host = URLComponents(string: urlStr)?.host,
                  isShortenerHost(host) else { continue }
            if seen.insert(urlStr.lowercased()).inserted {
                matches.append(urlStr)
            }
        }
        return matches
    }

    public static func normalizeCanonicalReplacementURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let withScheme = trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://")
            ? trimmed
            : "https://\(trimmed)"
        guard let components = URLComponents(string: withScheme),
              let scheme = components.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = components.host?.lowercased(),
              host.contains("."), !host.hasPrefix("."), !host.hasSuffix("."),
              !isShortenerHost(host) else {
            return nil
        }
        return withScheme
    }

    public static func replacingShortLink(_ shortLink: String, with replacementURL: String, in text: String) -> String {
        let cleanShort = shortLink.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = normalizeCanonicalReplacementURL(replacementURL)
            ?? replacementURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanShort.isEmpty, !target.isEmpty else { return text }
        return text.replacingOccurrences(of: cleanShort, with: target, options: [.caseInsensitive])
    }

    // MARK: - Factual Preservation Guard

    public static func verifyFactPreservation(
        originalSubject: String, originalBody: String, rewrittenSubject: String, rewrittenBody: String,
        replacedShortLinks: [String: String] = [:]
    ) -> [DeliverabilityFactCheckItem] {
        let originalText = combinedText(subject: originalSubject, body: originalBody)
        guard !originalText.isEmpty else { return [] }
        let extracted = extractFactTokens(from: originalText)
        guard !extracted.isEmpty else { return [] }

        let rewrittenText = combinedText(subject: rewrittenSubject, body: rewrittenBody)
        let rewrittenLower = rewrittenText.lowercased()
        let rewrittenCompact = rewrittenLower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        let rewrittenDigits = compactDigitTokens(in: rewrittenText)
        let normalizedReplacements: [String: String] = Dictionary(
            replacedShortLinks.map {
                (trimTrailingUrlPunctuation($0.key).lowercased(), trimTrailingUrlPunctuation($0.value).lowercased())
            },
            uniquingKeysWith: { _, latest in latest }
        )

        var seen = Set<String>()
        var results: [DeliverabilityFactCheckItem] = []
        for item in extracted {
            let dedupKey = "\(item.kind.rawValue):\(item.token.lowercased())"
            guard seen.insert(dedupKey).inserted else { continue }
            var preserved = isTokenPreserved(
                item.token, kind: item.kind, rewrittenLower: rewrittenLower,
                rewrittenCompact: rewrittenCompact, rewrittenDigits: rewrittenDigits
            )
            if !preserved, item.kind == .url,
               let canonical = normalizedReplacements[trimTrailingUrlPunctuation(item.token).lowercased()],
               rewrittenLower.contains(canonical) {
                preserved = true
            }
            results.append(DeliverabilityFactCheckItem(id: dedupKey, token: item.token, kind: item.kind, preserved: preserved))
        }
        return results
    }

    private static func extractFactTokens(from text: String) -> [ExtractedToken] {
        let patterns: [(DeliverabilityFactKind, String)] = [
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
            (.url, #"https?://[^\s<>"'\)\]]+"#),
            (.amount, #"(?:[$€£¥₩]|USD|EUR|GBP|CNY|RMB|JPY)\s*\d[\d,]*(?:\.\d+)?(?:\s*[kKmMbB%])?|\d[\d,]*(?:\.\d+)?\s*(?:%|percent|万|亿|元|美元|欧元|日元)"#),
            (.date, #"\d{4}[-/]\d{1,2}[-/]\d{1,2}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}(?:,\s*\d{4})?|\d{1,2}月\d{1,2}日?|\b\d{1,2}:\d{2}(?:\s*(?:AM|PM|am|pm))?\b|\bQ[1-4](?:\s*20\d{2})?\b"#),
            (.identifier, #"\b[A-Z]{2,8}-\d[\dA-Z\-]*\b|#[0-9]{2,}\b"#),
            (.number, #"\b\d[\d,]*(?:\.\d+)?\b"#),
        ]

        var collected: [ExtractedToken] = []
        var occupiedRanges: [Range<String.Index>] = []
        for (kind, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, options: [], range: nsRange) {
                guard let range = Range(match.range, in: text),
                      !occupiedRanges.contains(where: { $0.overlaps(range) }) else { continue }
                var token = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                if kind == .url { token = trimTrailingUrlPunctuation(token) }
                guard !token.isEmpty else { continue }
                occupiedRanges.append(range)
                collected.append(ExtractedToken(kind: kind, token: token, range: range))
            }
        }
        return collected.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func isTokenPreserved(
        _ token: String, kind: DeliverabilityFactKind, rewrittenLower: String,
        rewrittenCompact: String, rewrittenDigits: Set<String>
    ) -> Bool {
        let lower = token.lowercased()
        if rewrittenLower.contains(lower) { return true }
        let compactToken = lower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        if !compactToken.isEmpty && rewrittenCompact.contains(compactToken) { return true }
        if kind == .url && rewrittenLower.contains(trimTrailingUrlPunctuation(lower)) { return true }
        if kind == .number {
            if rewrittenDigits.contains(token.replacingOccurrences(of: ",", with: "")) { return true }
            if ComposeCrossLangEngine.matchesSpelledNumber(token: token, in: rewrittenLower) { return true }
        }
        if kind == .amount {
            let digits = digitsOnly(from: token)
            if !digits.isEmpty && rewrittenDigits.contains(digits) { return true }
        }
        return false
    }

    // MARK: - Deterministic Offline Heuristic Fallback

    public static func heuristicCoachReport(
        subject: String, editableBody: String, report: ComposeDeliverabilityReport,
        targetLanguage: DeliverabilityTargetLanguageOption, uiLocale: String
    ) -> DeliverabilityCoachReport {
        let isZh = AppLanguage.from(code: uiLocale) == .zhHans
        let detectedCode = resolveDraftLanguageCode(subject: subject, editableBody: editableBody, fallbackLocale: uiLocale)
        let targetCode = (targetLanguage.translationTarget ?? TranslationTargetLanguage.from(code: detectedCode)).rawValue

        let cleanSubject = sanitizeSubjectOffline(subject)
        let cleanBody = sanitizeBodyOffline(editableBody)
        let bodyIsZh = TranslationTargetLanguage.from(code: detectedCode) == .zhHans

        let warmVariant = buildScoredVariant(
            style: .warmHuman, subject: cleanSubject,
            body: frameOfflineBody(cleanBody, style: .warmHuman, isChineseDraft: bodyIsZh),
            rationale: isZh ? "本地已收敛全大写、连续标点与强营销触发词，采用自然协作口吻并完整保留原事实与链接。"
                : "Offline cleanup removed shouting caps, repeated punctuation, and trigger phrases using a warm collaborative tone.",
            targetLanguageCode: targetCode, originalSubject: subject, originalBody: editableBody, originalReport: report
        )
        let execSubject = bodyIsZh
            ? (cleanSubject.isEmpty ? "工作进展与事项确认" : cleanSubject)
            : (cleanSubject.isEmpty ? "Quick update and next steps" : cleanSubject)
        let execVariant = buildScoredVariant(
            style: .conciseExecutive, subject: execSubject,
            body: frameOfflineBody(cleanBody, style: .conciseExecutive, isChineseDraft: bodyIsZh),
            rationale: isZh ? "提炼高管可直接浏览的精简结构，消除多余修辞，减少反垃圾特征分。"
                : "Tightened into a direct, low-noise executive note while preserving every original number, date, and link.",
            targetLanguageCode: targetCode, originalSubject: subject, originalBody: editableBody, originalReport: report
        )
        let followSubject = bodyIsZh
            ? (cleanSubject.isEmpty ? "跟进确认：请按方便时间反馈" : "跟进：\(cleanSubject)")
            : (cleanSubject.isEmpty ? "Following up when convenient" : "Follow-up: \(cleanSubject)")
        let followVariant = buildScoredVariant(
            style: .lowFrictionFollowUp, subject: followSubject,
            body: frameOfflineBody(cleanBody, style: .lowFrictionFollowUp, isChineseDraft: bodyIsZh),
            rationale: isZh ? "弱化催促感，改用低压力确认收尾，降低陌生收件人误标垃圾邮件的概率。"
                : "Softened urgency cues into a low-friction follow-up to avoid spam complaints and filter penalties.",
            targetLanguageCode: targetCode, originalSubject: subject, originalBody: editableBody, originalReport: report
        )

        let diagnosis: String = if report.signals.isEmpty {
            isZh ? "本地雷达未发现高危反垃圾触发词（\(report.score)/100）。当前展示离线语气微调方案；启用 AI 后可进行跨语言文化核验。"
                : "Local radar found 0 spam triggers (\(report.score)/100). Offline tone polish variants are ready; enable AI for cross-language cultural coaching."
        } else {
            isZh ? "本地雷达检出 \(report.signals.count) 项投递风险（\(report.score)/100）。已通过离线规则清理主题全大写、连续符号与常见促发词。"
                : "Local radar flagged \(report.signals.count) deliverability signal(s) (\(report.score)/100). Offline cleanup neutralized shouting caps, symbol clusters, and trigger words."
        }

        return DeliverabilityCoachReport(
            originalReport: report, overallDiagnosis: diagnosis, detectedDraftLanguage: detectedCode,
            findings: buildFindingsFromSignals(report.signals, isZh: isZh),
            variants: [warmVariant, execVariant, followVariant], sourceMode: .heuristic
        )
    }

    // MARK: - Rich Offline --demo Showcase

    public static func demoCoachReport(
        subject: String, editableBody: String, report: ComposeDeliverabilityReport,
        targetLanguage: DeliverabilityTargetLanguageOption, uiLocale: String
    ) -> DeliverabilityCoachReport {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let detectedCode = resolveDraftLanguageCode(subject: subject, editableBody: editableBody, fallbackLocale: uiLocale)
        let resolvedTarget = targetLanguage.translationTarget ?? TranslationTargetLanguage.from(code: detectedCode)
        let facts = extractFactTokens(from: combinedText(subject: subject, body: editableBody))
        let factTokens = Array(Set(facts.map(\.token))).sorted()
        let preservedUrl = facts.first(where: { $0.kind == .url })?.token
        let isDefaultDemoSample = subject.contains("Q4 API PARTNER") || editableBody.contains("plume-q4")

        let variants = DeliverabilityRewriteStyle.allCases.map { style in
            let draft = demoVariantContent(
                style: style, target: resolvedTarget, originalSubject: subject, originalBody: editableBody,
                preservedUrl: preservedUrl, factTokens: factTokens, isDefaultDemoSample: isDefaultDemoSample
            )
            let back = demoBackTranslation(subject: draft.subject, body: draft.body, variantTarget: resolvedTarget, uiLocale: uiLocale)
            return buildScoredVariant(
                style: style, subject: draft.subject, body: draft.body,
                rationale: demoRationale(style: style, target: resolvedTarget, isZhUi: isZhUi),
                targetLanguageCode: resolvedTarget.rawValue,
                backTranslationSubject: back?.subject, backTranslationBody: back?.body,
                originalSubject: subject, originalBody: editableBody, originalReport: report
            )
        }

        let diagnosis: String = if isZhUi {
            report.signals.isEmpty
                ? "当前草稿本地评分良好（\(report.score)/100）。Coach 已为您生成 3 种适配 \(resolvedTarget.nativeName) 商务礼仪的零压迫感改写，并附母语回译核验。"
                : "原文命中 \(report.signals.count) 项垃圾网关高危特征（\(report.score)/100）：全大写主题与「URGENT / 限时 / !!!」压迫性措辞易触发拦截。下方 3 种重写已消除话术风险并完整保留全部链接与关键数据。"
        } else {
            report.signals.isEmpty
                ? "Draft passes local spam checks (\(report.score)/100). Generated 3 culturally natural \(resolvedTarget.nativeName) variants with fact guard and back-translation."
                : "Draft triggered \(report.signals.count) gateway filter signal(s) (\(report.score)/100): shouting caps, 'URGENT' pressure, and '!!!' look promotional. All 3 rewrites remove trigger phrasing while preserving every fact and link."
        }

        return DeliverabilityCoachReport(
            originalReport: report, overallDiagnosis: diagnosis, detectedDraftLanguage: detectedCode,
            findings: buildDemoFindings(signals: report.signals, subject: subject, isZhUi: isZhUi, isDefaultDemoSample: isDefaultDemoSample),
            variants: variants, sourceMode: .demo
        )
    }

    // MARK: - Variant Scoring & Private Helpers

    public static func buildScoredVariant(
        style: DeliverabilityRewriteStyle, subject: String, body: String, rationale: String,
        targetLanguageCode: String, backTranslationSubject: String? = nil, backTranslationBody: String? = nil,
        originalSubject: String, originalBody: String, originalReport: ComposeDeliverabilityReport
    ) -> DeliverabilityRewriteVariant {
        let postReport = ComposeDeliverabilityEngine.analyze(subject: subject, body: body)
        let factChecks = verifyFactPreservation(
            originalSubject: originalSubject, originalBody: originalBody, rewrittenSubject: subject, rewrittenBody: body
        )
        return DeliverabilityRewriteVariant(
            style: style, subject: subject, body: body, rationale: rationale,
            targetLanguageCode: targetLanguageCode, backTranslationSubject: backTranslationSubject,
            backTranslationBody: backTranslationBody, postRewriteReport: postReport,
            scoreDelta: postReport.score - originalReport.score, factChecks: factChecks
        )
    }

    private static func combinedText(subject: String, body: String) -> String {
        [subject.trimmingCharacters(in: .whitespacesAndNewlines), body.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func trimTrailingUrlPunctuation(_ raw: String) -> String {
        var s = raw
        let trailing: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "\"", "'"]
        while let last = s.last, trailing.contains(last) { s.removeLast() }
        return s
    }

    private static func compactDigitTokens(in text: String) -> Set<String> {
        let cleaned = text.replacingOccurrences(of: ",", with: "")
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)?"#) else { return [] }
        let range = NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
        return Set(regex.matches(in: cleaned, range: range).compactMap {
            Range($0.range, in: cleaned).map { String(cleaned[$0]) }
        })
    }

    private static func digitsOnly(from token: String) -> String {
        token.replacingOccurrences(of: ",", with: "").filter { $0.isNumber || $0 == "." }
    }

    private static func sanitizeSubjectOffline(_ subject: String) -> String {
        var s = ComposeDeliverabilityEngine.normalizeSubject(subject)
        let replacements: [(String, String)] = [
            (#"(?i)^\s*urgent\s*[:\-–—]?\s*"#, ""), (#"(?i)\bact\s+now\b"#, "when ready"),
            (#"(?i)\b100%\s*free\b"#, "complimentary"), (#"(?i)\blimited\s+time\b"#, "upcoming"),
            (#"(?i)\burgent\b"#, "timely"), ("限时确认", "日程确认"), ("限时", "近期"),
            ("免费", "附带"), ("立即领取", "查阅详情"),
        ]
        for (pattern, target) in replacements {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                s = regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..<s.endIndex, in: s), withTemplate: target)
            }
        }
        return ComposeDeliverabilityEngine.normalizeSubject(s).trimmingCharacters(in: CharacterSet(charactersIn: " !！?？:-–—"))
    }

    private static func sanitizeBodyOffline(_ body: String) -> String {
        var text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let replacements: [(String, String)] = [
            (#"[!！]{2,}"#, "."), (#"[?？]{2,}"#, "?"), (#"(?i)\bact\s+now\b"#, "at your earliest convenience"),
            (#"(?i)\bclick\s+here\b"#, "please review"), (#"(?i)\bwire\s+transfer\b"#, "bank settlement"),
            (#"(?i)\b100%\s*guaranteed\b"#, "verified"), (#"(?i)\b100%\s*free\b"#, "complimentary"),
            (#"(?i)\blimited\s+time\b"#, "upcoming window"), (#"(?i)\brisk[-\s]+free\b"#, "straightforward"),
            (#"(?i)\burgent\b"#, "time-sensitive"), ("限时抢购", "近期安排"), ("限时", "近期"),
            ("立即领取", "点击查看"), ("点击领奖", "查看详情"), ("稳赚不赔", "稳定收益参考"), ("零风险", "低门槛"),
        ]
        for (pattern, target) in replacements {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text), withTemplate: target)
            }
        }
        return text
    }

    private static func frameOfflineBody(_ cleanedBody: String, style: DeliverabilityRewriteStyle, isChineseDraft: Bool) -> String {
        let base = cleanedBody.isEmpty
            ? (isChineseDraft ? "希望与您同步接下来的合作安排。" : "Sharing a quick update on our upcoming plans.")
            : cleanedBody
        switch (style, isChineseDraft) {
        case (.warmHuman, true):
            return base.hasPrefix("您好") ? base : "您好，\n\n\(base)\n\n如有任何细节需要对齐，欢迎随时回复。"
        case (.conciseExecutive, true):
            return "您好，简要同步以下确认事项：\n\n\(base)\n\n期待您的确认。"
        case (.lowFrictionFollowUp, true):
            return "您好，\n\n轻声跟进一下以下安排，方便时再回复即可：\n\n\(base)\n\n感谢您的时间！"
        case (.warmHuman, false):
            return base.lowercased().hasPrefix("hi") || base.lowercased().hasPrefix("hello")
                ? base : "Hi there,\n\n\(base)\n\nHappy to answer any questions."
        case (.conciseExecutive, false):
            return "Hi there,\n\nQuick summary for your review:\n\n\(base)\n\nPlease let me know if this works on your end."
        case (.lowFrictionFollowUp, false):
            return "Hi there,\n\nNo rush on this—just following up on the note below whenever you have a moment:\n\n\(base)\n\nThanks so much."
        }
    }

    private static func buildFindingsFromSignals(_ signals: [ComposeDeliverabilitySignal], isZh: Bool) -> [DeliverabilityAiFinding] {
        if signals.isEmpty {
            return [DeliverabilityAiFinding(
                category: "cultural_tone", severity: .info, riskySnippet: isZh ? "无触发词" : "Clean draft",
                bilingualExplanation: isZh
                    ? "未触发反垃圾关键词或高危链接特征，仅可按收件人文化习惯微调礼貌度与篇幅。"
                    : "No spam-filter triggers found. You can optionally tune warmth or brevity for your recipient.",
                remediationTip: isZh
                    ? "若发往跨文化客户，建议使用左侧「温和自然」或「低压力跟进」版本。"
                    : "Use Warm & Human or Low-Friction Follow-Up for cross-border outreach."
            )]
        }
        let loc = isZh ? "zh-Hans" : "en"
        return signals.map { sig in
            DeliverabilityAiFinding(
                category: sig.kind.rawValue, severity: sig.severity,
                riskySnippet: sig.evidence.isEmpty ? sig.kind.rawValue : sig.evidence.joined(separator: ", "),
                bilingualExplanation: ComposeDeliverabilityL10n.signalExplanation(for: sig, localeCode: loc),
                remediationTip: ComposeDeliverabilityL10n.signalSuggestion(for: sig, localeCode: loc)
            )
        }
    }

    private static func buildDemoFindings(
        signals: [ComposeDeliverabilitySignal], subject: String, isZhUi: Bool, isDefaultDemoSample: Bool
    ) -> [DeliverabilityAiFinding] {
        var findings = buildFindingsFromSignals(signals, isZh: isZhUi)
        if isDefaultDemoSample {
            findings.append(DeliverabilityAiFinding(
                category: "cultural_tone", severity: .warning,
                riskySnippet: subject.isEmpty ? "URGENT / 限时确认" : String(subject.prefix(48)),
                bilingualExplanation: isZhUi
                    ? "跨文化视角：欧美及日韩收件人将全大写 + 「URGENT / 限时」视为钓鱼或高压催单，回复意愿反而下降 40%。"
                    : "Cross-cultural note: ALL-CAPS paired with 'URGENT' reads as phishing or cold-blast pressure to enterprise recipients.",
                remediationTip: isZhUi
                    ? "将主题改为具体议程（如「Q4 合作方案与日程确认」），并把短链替换为公司主域名链接可进一步达到 100 分。"
                    : "Use a specific agenda subject ('Q4 Partnership Deck & Call') and swap the shortener link for your canonical domain to reach 100."
            ))
        }
        return findings
    }

    private static func demoVariantContent(
        style: DeliverabilityRewriteStyle, target: TranslationTargetLanguage,
        originalSubject: String, originalBody: String,
        preservedUrl: String?, factTokens: [String], isDefaultDemoSample: Bool
    ) -> (subject: String, body: String) {
        let linkLine = preservedUrl ?? ""
        let extraFacts = factTokens.filter { $0 != preservedUrl }
        let factFooterEn = extraFacts.isEmpty ? "" : "\n\nConfirmed details: \(extraFacts.joined(separator: " · "))"
        let factFooterZh = extraFacts.isEmpty ? "" : "\n\n关键确认项：\(extraFacts.joined(separator: " · "))"

        if !isDefaultDemoSample {
            let cleanSubj = sanitizeSubjectOffline(originalSubject)
            let cleanBody = sanitizeBodyOffline(originalBody)
            let useZh = target == .zhHans
            if target == .en || target == .zhHans {
                return (
                    subject: cleanSubj.isEmpty ? (useZh ? "工作同步与事项确认" : "Project Sync & Next Steps") : cleanSubj,
                    body: frameOfflineBody(cleanBody, style: style, isChineseDraft: useZh)
                )
            }
            let factFooter = extraFacts.isEmpty ? "" : "\n\n[\(extraFacts.joined(separator: " · "))]"
            return (
                subject: cleanSubj.isEmpty ? "Update" : cleanSubj,
                body: "\(cleanBody)\(factFooter)"
            )
        }

        let deckLink = linkLine.isEmpty ? "https://docs.acme-partner.com/q4-deck" : linkLine
        switch (target, style) {
        case (.zhHans, .warmHuman):
            return ("Q4 API 合作方案与沟通日程确认",
                    "您好，\n\n随信附上 Q4 API 合作方案与日程安排供您审阅：\(deckLink)\(factFooterZh)\n\n如果您希望先了解某一部分细节，或需要调整沟通时间，欢迎随时回复告诉我。\n\n祝工作顺利")
        case (.zhHans, .conciseExecutive):
            return ("Q4 API 合作方案审阅（会前同步）",
                    "您好，\n\n会前简要同步 Q4 合作方案资料：\(deckLink)\(factFooterZh)\n\n请您抽空预览，若方向一致我们可在明天会议上直接敲定下一步。\n\n谢谢")
        case (.zhHans, .lowFrictionFollowUp):
            return ("跟进：Q4 API 合作资料供参考",
                    "您好，\n\n不打扰您太多时间——将 Q4 合作方案整理在这里，方便时查阅即可：\(deckLink)\(factFooterZh)\n\n有任何问题或需要补充材料，随时邮件告知。")
        case (.en, .warmHuman):
            return ("Q4 API partnership deck for tomorrow's sync",
                    "Hi there,\n\nSharing our Q4 partnership deck ahead of tomorrow's call so you have time to glance through it: \(deckLink)\(factFooterEn)\n\nHappy to walk through any section or adjust the agenda based on your priorities.\n\nWarm regards")
        case (.en, .conciseExecutive):
            return ("Q4 API partnership deck — pre-read",
                    "Hi there,\n\nHere is the Q4 partnership deck ahead of tomorrow's discussion: \(deckLink)\(factFooterEn)\n\nLet me know if you'd like us to focus on specific milestones during the call.\n\nBest")
        case (.en, .lowFrictionFollowUp):
            return ("Following up on our Q4 API partnership notes",
                    "Hi there,\n\nNo rush at all—I'm passing along the Q4 partnership deck whenever you have a spare moment: \(deckLink)\(factFooterEn)\n\nFeel free to reply with any questions beforehand.")
        case (.ja, _):
            return ("Q4 APIパートナーシップ資料のご共有",
                    "お世話になっております。\n\n明日のお打ち合わせに先立ち、Q4提携資料をお送りいたします：\(deckLink)\n\nご不明点がございましたら、お気軽にご返信ください。\n\nよろしくお願いいたします。")
        case (.ko, _):
            return ("Q4 API 파트너십 제안서 공유드립니다",
                    "안녕하세요,\n\n내일 미팅에 앞서 Q4 파트너십 자료를 먼저 공유드립니다: \(deckLink)\n\n편하신 시간에 검토 부탁드리며, 궁금한 점이 있으면 언제든 말씀해 주세요.\n\n감사합니다.")
        case (.fr, _):
            return ("Présentation partenariat API Q4 pour notre échange",
                    "Bonjour,\n\nVoici le document de partenariat Q4 en préparation de notre appel de demain : \(deckLink)\n\nN'hésitez pas à me faire part de vos questions d'ici là.\n\nBien cordialement")
        case (.de, _):
            return ("Q4 API-Partnerschaftsunterlagen zur Vorabansicht",
                    "Hallo,\n\nanbei finden Sie unsere Q4-Partnerschaftsunterlagen für unser morgiges Gespräch: \(deckLink)\n\nGeben Sie mir gerne Bescheid, falls vorab Fragen aufkommen.\n\nViele Grüße")
        case (.es, _):
            return ("Material de colaboración API Q4 para nuestra reunión",
                    "Hola,\n\nComparto nuestra presentación de colaboración para el Q4 antes de la llamada de mañana: \(deckLink)\n\nQuedo atento a cualquier comentario previo.\n\nSaludos cordiales")
        }
    }

    private static func demoRationale(style: DeliverabilityRewriteStyle, target: TranslationTargetLanguage, isZhUi: Bool) -> String {
        if isZhUi {
            switch style {
            case .warmHuman: return "去除全大写、感叹号与「URGENT/限时」触发词，改为平等自然的 \(target.nativeName) 商务问候。"
            case .conciseExecutive: return "直入主题与会前预读目标，保持高信噪比并保留全部关键链接/数字。"
            case .lowFrictionFollowUp: return "以零压迫感话术降低收件人防备心，显著减少被标为垃圾邮件的风险。"
            }
        }
        switch style {
        case .warmHuman: return "Eliminated ALL-CAPS, '!!!', and urgency triggers with a warm \(target.nativeName) greeting."
        case .conciseExecutive: return "Front-loaded the pre-read purpose in crisp \(target.nativeName) while preserving every URL and fact."
        case .lowFrictionFollowUp: return "Replaced pushy wording with a zero-pressure cadence to maximize reply rate and inbox placement."
        }
    }

    private static func demoBackTranslation(
        subject: String, body: String, variantTarget: TranslationTargetLanguage, uiLocale: String
    ) -> (subject: String, body: String)? {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        if (isZhUi && variantTarget == .zhHans) || (!isZhUi && variantTarget == .en) { return nil }
        if isZhUi {
            return (
                subject: "【母语回译 · \(variantTarget.nativeName)】\(subject)",
                body: "（中文回译核验：语气礼貌克制，无强推销或催促压迫感，原始链接与关键数据均完整保留）\n\n\(body)"
            )
        }
        return (
            subject: "[Back-Translation · \(variantTarget.nativeName)] \(subject)",
            body: "(English back-translation check: calm, collaborative tone with zero spam pressure; all original links and facts intact)\n\n\(body)"
        )
    }
}
