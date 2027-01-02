import Foundation
import NaturalLanguage
import PlumeModels

/// Zero-latency local L1-interference / register detector, Responses API prompt builder & parser,
/// fact-token preservation verifier, surgical span applier, and `--demo` fixture generator.
public enum ComposeNativeProofreaderEngine: Sendable {
    private struct LocalRule {
        let id: String
        let category: ProofreadIssueCategory
        let severity: ProofreadSeverity
        let pattern: String
        let isWordBounded: Bool
        let replacement: String
        let enWhy: String
        let zhWhy: String
        let enTag: String
        let zhTag: String
    }

    private static let rules: [LocalRule] = [
        .init(id: "calque-please-kindly", category: .l1Calque, severity: .moderate,
              pattern: "please kindly", isWordBounded: true, replacement: "please",
              enWhy: "Pairing 'please' and 'kindly' is redundant in modern native English and reads like a stiff L1 transfer of '请惠予/敬请'.",
              zhWhy: "「please kindly」属于礼貌叠词直译（敬请/烦请），母语者读起来显得生硬冗余，保留「please」或改用「could you」更自然。",
              enTag: "Redundant Politeness Calque", zhTag: "礼貌叠词直译"),
        .init(id: "calque-do-the-needful", category: .l1Calque, severity: .critical,
              pattern: "do the needful", isWordBounded: true, replacement: "handle the next steps",
              enWhy: "'Do the needful' is an outdated regionalism rarely used in contemporary executive correspondence and feels vague.",
              zhWhy: "「do the needful」是过时的非母语套话，在国际商务邮件中缺乏明确行动指向，建议改为「handle the next steps」。",
              enTag: "Outdated Calque", zhTag: "非地道商务套话"),
        .init(id: "calque-looking-forward-receive", category: .grammar, severity: .critical,
              pattern: "looking forward to receive", isWordBounded: true, replacement: "looking forward to receiving",
              enWhy: "In 'look forward to', 'to' is a preposition, not an infinitive marker, so it must take the gerund (-ing).",
              zhWhy: "「look forward to」中的「to」是介词，后面必须接动名词「receiving」而非动词原形。",
              enTag: "Preposition + Gerund", zhTag: "介词 to + 动名词"),
        .init(id: "calque-looking-forward-hear", category: .grammar, severity: .critical,
              pattern: "looking forward to hear", isWordBounded: true, replacement: "looking forward to hearing",
              enWhy: "'Look forward to' requires a gerund ('hearing from you'), not the base verb 'hear'.",
              zhWhy: "「look forward to」后需接动名词「hearing」，直接接原形「hear」属于典型语法误用。",
              enTag: "Preposition + Gerund", zhTag: "介词 to + 动名词"),
        .init(id: "calque-according-requirement", category: .l1Calque, severity: .moderate,
              pattern: "according to your requirement", isWordBounded: true, replacement: "as requested",
              enWhy: "'According to your requirement' literally translates '根据您的要求' and sounds rigid; natives prefer 'as requested'.",
              zhWhy: "「according to your requirement」是「根据您的要求」的逐字直译，母语者通常写「as requested」或「per your specifications」。",
              enTag: "Chinglish Literal Transfer", zhTag: "中式逐字直译"),
        .init(id: "calque-revert-back", category: .l1Calque, severity: .moderate,
              pattern: "revert back", isWordBounded: true, replacement: "get back to you",
              enWhy: "'Revert' already means to return; adding 'back' is redundant, and 'get back to you' or 'reply' sounds warmer.",
              zhWhy: "「revert」本身已含“返回”之意，「revert back」语义重复；商务沟通中用「reply」或「get back to you」更地道。",
              enTag: "Redundant Verb Calque", zhTag: "动词语义重复"),
        .init(id: "calque-sorry-trouble", category: .l1Calque, severity: .moderate,
              pattern: "sorry to trouble you", isWordBounded: true, replacement: "thank you for your help with",
              enWhy: "Opening with 'sorry to trouble you' transfers Chinese/Japanese apology etiquette into English, sounding overly self-deprecating.",
              zhWhy: "「sorry to trouble you」直接套用了中文「不好意思打扰您」或日语致歉开场，在英语职场中改用感谢型表达更得体。",
              enTag: "Apology-to-Gratitude Shift", zhTag: "致歉转感谢语用"),
        .init(id: "calque-discuss-about", category: .grammar, severity: .critical,
              pattern: "discuss about", isWordBounded: true, replacement: "discuss",
              enWhy: "'Discuss' is a transitive verb and takes its object directly without 'about'.",
              zhWhy: "「discuss」是及物动词，直接接宾语即可（受「discussion about」影响常误加「about」）。",
              enTag: "Transitive Verb", zhTag: "及物动词冗余介词"),
        .init(id: "calque-reply-you", category: .grammar, severity: .critical,
              pattern: "reply you", isWordBounded: true, replacement: "reply to you",
              enWhy: "'Reply' is intransitive when referring to a person and requires the preposition 'to' ('reply to you').",
              zhWhy: "受中文「回复你」影响常漏掉介词；英文「reply」指回复某人时必须加「to」（reply to you）。",
              enTag: "Missing Preposition", zhTag: "动词漏掉介词 to"),
        .init(id: "calque-hope-understand", category: .l1Calque, severity: .polish,
              pattern: "hope you can understand", isWordBounded: true, replacement: "thank you for your understanding",
              enWhy: "'Hope you can understand' can sound slightly defensive; 'thank you for your understanding' assumes goodwill gracefully.",
              zhWhy: "直译「希望你能理解」略带防备或强硬感，母语者更习惯用「thank you for your understanding」。",
              enTag: "Tone & Cadence", zhTag: "高情商表达转换"),
        .init(id: "ff-knowledges", category: .falseFriend, severity: .moderate,
              pattern: "knowledges", isWordBounded: true, replacement: "insights",
              enWhy: "'Knowledge' is uncountable in English; use 'knowledge' or 'insights'.",
              zhWhy: "「knowledge」在英语中为不可数名词，不能加 -s，建议改为「knowledge」或「insights」。",
              enTag: "Uncountable Noun", zhTag: "不可数名词误加复数"),
        .init(id: "ff-informations", category: .falseFriend, severity: .critical,
              pattern: "informations", isWordBounded: true, replacement: "information",
              enWhy: "'Information' is strictly uncountable in English (common French/German plural transfer).",
              zhWhy: "「information」在英文中不可数，受德/法/中文量词影响加上复数 -s 会显得明显不地道。",
              enTag: "Uncountable Noun", zhTag: "不可数名词误加复数"),
        .init(id: "ff-feedbacks", category: .falseFriend, severity: .moderate,
              pattern: "feedbacks", isWordBounded: true, replacement: "feedback",
              enWhy: "'Feedback' is uncountable in standard English; say 'feedback' or 'comments'.",
              zhWhy: "「feedback」是不可数名词，无需加 -s；若强调多条建议可用「comments」。",
              enTag: "Uncountable Noun", zhTag: "不可数名词误加复数"),
        .init(id: "ff-sensible-data", category: .falseFriend, severity: .critical,
              pattern: "sensible data", isWordBounded: true, replacement: "sensitive data",
              enWhy: "French/German false friend: 'sensible' means practical, whereas confidential data is 'sensitive'.",
              zhWhy: "典型德/法语假朋友词：英文「sensible」意为“明智的”，涉密数据应写「sensitive data」。",
              enTag: "FR/DE False Friend", zhTag: "德法假朋友词汇"),
        .init(id: "ff-actual-status", category: .falseFriend, severity: .moderate,
              pattern: "actual status", isWordBounded: true, replacement: "current status",
              enWhy: "In German/French ('aktuell'/'actuel'), 'actual' falsely suggests 'current', whereas in English it means 'real/in fact'.",
              zhWhy: "「actual」受德语 aktuell / 法语 actuel 干扰常被误用作“当前的”，应写「current status」。",
              enTag: "FR/DE False Friend", zhTag: "假朋友：当前 vs 实际"),
        .init(id: "ff-demand-request", category: .falseFriend, severity: .moderate,
              pattern: "we demand your", isWordBounded: true, replacement: "we kindly request your",
              enWhy: "French 'demander' means 'ask', whereas English 'demand' sounds confrontational.",
              zhWhy: "受法语 demander 影响误用「demand」会带有强硬命令口吻，应改用「request」。",
              enTag: "FR False Friend", zhTag: "法语假朋友：语气过重"),
        .init(id: "ja-gokurosama", category: .honorificRegister, severity: .critical,
              pattern: "ご苦労様", isWordBounded: false, replacement: "お疲れ様",
              enWhy: "'ご苦労様' is strictly downward (manager to subordinate) and feels disrespectful to clients or superiors.",
              zhWhy: "「ご苦労様」只能用于上级对下级；对客户或上司使用属于严重敬语失礼，应改为「お疲れ様」。",
              enTag: "Upward Keigo Violation", zhTag: "日语敬语尊卑误用"),
        .init(id: "ja-ryokai", category: .honorificRegister, severity: .moderate,
              pattern: "了解しました", isWordBounded: false, replacement: "承知いたしました",
              enWhy: "'了解しました' is too casual for external clients; '承知いたしました' is standard business Keigo.",
              zhWhy: "「了解しました」对外部客户略显随意，商务邮件标准谦让敬语应使用「承知いたしました」。",
              enTag: "Business Keigo", zhTag: "日语商务谦让敬语"),
    ]

    // MARK: - Quoted History & Signature Splitting

    /// Separates the writer's editable draft from trailing `-- ` signatures and quoted reply chains.
    public static func stripQuotedAndSignature(
        _ body: String,
        activeSignature: String? = nil
    ) -> (editable: String, suffix: String) {
        let normalized = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let sigSplit = ComposeSignatureHelper.splitBodyAndSignature(normalized, signature: activeSignature)
        let lines = sigSplit.editableBody.components(separatedBy: "\n")

        var splitIndex: Int? = nil
        for (idx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "--" || isReplyChainHeader(trimmed)
                || (trimmed.hasPrefix(">") && remainingNonEmptyLinesAreQuoted(lines, from: idx))
            {
                splitIndex = idx
                break
            }
        }

        let editableCore = splitIndex.map { lines[..<$0].joined(separator: "\n") } ?? sigSplit.editableBody
        let quoteBlock = splitIndex.map { lines[$0...].joined(separator: "\n") } ?? ""
        let cleanEditable = editableCore.trimmingCharacters(in: .whitespacesAndNewlines)

        var combinedSuffix = quoteBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : quoteBlock
        if !sigSplit.trailingSignatureBlock.isEmpty {
            combinedSuffix += sigSplit.trailingSignatureBlock
        }
        return (editable: cleanEditable, suffix: combinedSuffix)
    }

    private static func remainingNonEmptyLinesAreQuoted(_ lines: [String], from start: Int) -> Bool {
        var sawQuote = false
        for idx in start..<lines.count {
            let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            guard trimmed.hasPrefix(">") else { return false }
            sawQuote = true
        }
        return sawQuote
    }

    private static func isReplyChainHeader(_ trimmedLine: String) -> Bool {
        let lower = trimmedLine.lowercased()
        if lower.hasPrefix("-----original message-----")
            || lower.hasPrefix("-----原始邮件-----")
            || lower.hasPrefix("________________________________")
        {
            return true
        }
        if lower.hasPrefix("on ") && (lower.hasSuffix("wrote:") || lower.hasSuffix("wrote：")) {
            return true
        }
        return trimmedLine.hasPrefix("在 ") && (trimmedLine.hasSuffix("写道：") || trimmedLine.hasSuffix("写道:"))
    }

    // MARK: - Default Register Inference

    public static func inferDefaultRegister(
        suggestedLanguage: TranslationTargetLanguage?,
        subject: String,
        body: String,
        fallbackLocale: String
    ) -> TargetRegisterProfile {
        if let suggestedLanguage {
            return register(for: suggestedLanguage)
        }
        let sample = "\(subject)\n\(stripQuotedAndSignature(body).editable)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !sample.isEmpty {
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(String(sample.prefix(600)))
            if let dominant = recognizer.dominantLanguage {
                return register(for: TranslationTargetLanguage.from(code: dominant.rawValue))
            }
        }
        let fallbackLang = TranslationTargetLanguage.from(code: fallbackLocale)
        return fallbackLang == .zhHans ? .intlBusiness : register(for: fallbackLang)
    }

    private static func register(for language: TranslationTargetLanguage) -> TargetRegisterProfile {
        switch language {
        case .en: .intlBusiness
        case .ja: .japaneseKeigo
        case .de: .germanSie
        case .fr: .frenchVous
        case .zhHans: .chineseBusiness
        case .ko, .es: .intlBusiness
        }
    }

    // MARK: - Zero-Latency Local Pre-Detector

    public static func localScan(
        subject: String,
        body: String,
        nativeL1: WriterNativeBackground,
        register: TargetRegisterProfile,
        localeCode: String
    ) -> ComposeNativeProofreadReport {
        let editable = stripQuotedAndSignature(body).editable
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let detectedCode = detectLanguageCode(subject: subject, editable: editable, fallback: register.aiLanguageCode)

        guard !editable.isEmpty else {
            return ComposeNativeProofreadReport(
                scores: FluencyAxisScores(overall: 100, grammar: 100, idiomaticity: 100, honorificConsistency: 100, naturalFlow: 100),
                detectedLanguage: detectedCode,
                summaryVerdict: ComposeNativeProofreaderL10n.string("native_proof.empty.clean_title", localeCode: localeCode),
                findings: [],
                fullNativeRewrite: "",
                isAiAudited: false
            )
        }

        var findings: [ProofreadSpanFinding] = []
        var seenSpans: Set<String> = []

        for rule in rules {
            guard let matched = findMatch(pattern: rule.pattern, isWordBounded: rule.isWordBounded, in: editable),
                  seenSpans.insert(matched.lowercased()).inserted else { continue }
            findings.append(ProofreadSpanFinding(
                id: rule.id,
                category: rule.category,
                severity: rule.severity,
                originalText: matched,
                suggestedText: preserveLeadingCase(matched: matched, replacement: rule.replacement),
                whyNativeNotices: isZh ? rule.zhWhy : rule.enWhy,
                nativeRuleTag: isZh ? rule.zhTag : rule.enTag,
                isAppliedByDefault: true,
                isFromAi: false
            ))
        }

        for extra in [
            detectDuplicateWord(in: editable, isZh: isZh),
            detectGermanRegisterMixing(in: editable, isZh: isZh),
            detectFrenchRegisterMixing(in: editable, isZh: isZh),
            detectSpacingSlip(in: editable, isZh: isZh),
        ].compactMap({ $0 }) where seenSpans.insert(extra.originalText.lowercased()).inserted {
            findings.append(extra)
        }

        let scores = computeScores(from: findings)
        let defaultIds = Set(findings.filter(\.isAppliedByDefault).map(\.id))
        let rewrite = applyFindingsToEditable(editable, findings: findings, selectedIds: defaultIds)
        return ComposeNativeProofreadReport(
            scores: scores,
            detectedLanguage: detectedCode,
            summaryVerdict: buildLocalSummary(findings: findings, scores: scores, isZh: isZh),
            findings: findings,
            fullNativeRewrite: rewrite,
            isAiAudited: false
        )
    }

    // MARK: - Responses API Prompts & Parser

    public static func buildProofreadPrompts(
        subject: String,
        editableBody: String,
        nativeL1: WriterNativeBackground,
        targetLanguage: TranslationTargetLanguage,
        register: TargetRegisterProfile,
        uiLocaleCode: String
    ) -> (system: String, prompt: String) {
        let uiLang = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "Simplified Chinese (简体中文)" : "English"
        let system = """
        You are an elite bilingual native-fluency editor and cross-cultural business communication coach inside Plume Mail.
        Detect L1-interference calques (Chinglish, Japanglish, Denglisch, Frenglish), grammar/article/preposition slips, false friends, and honorific/register drift (Japanese Keigo, German Sie/du, French vous/tu).
        NEVER alter numbers, currency amounts, dates, times, proper names, URLs, or email addresses.
        Output ONLY one valid JSON object with no markdown fences and no commentary outside JSON.
        """
        let prompt = """
        Writer L1: \(nativeL1.promptLabel)
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Target Register: \(register.promptDescription)
        Explanation Language (`summary_verdict`, `why_native_notices`, `native_rule_tag`): \(uiLang)

        Rules:
        1. Every `original_text` MUST be an exact verbatim substring of Editable Draft Body.
        2. `suggested_text` MUST be idiomatic in \(targetLanguage.nativeName) matching the target register, preserving all facts/numbers/dates/URLs verbatim.
        3. `category`: `l1_calque` | `grammar` | `honorific_register` | `false_friend` | `punctuation_flow`.
        4. `severity`: `critical` | `moderate` | `polish`.
        5. Provide `full_native_rewrite` as a cohesive fluent revision preserving all facts/numbers/dates/URLs.

        JSON Schema:
        {"scores":{"overall":82,"grammar":85,"idiomaticity":76,"honorific_consistency":88,"natural_flow":80},"detected_language":"\(targetLanguage.aiLanguageCode)","summary_verdict":"...","findings":[{"id":"f1","category":"l1_calque","severity":"moderate","original_text":"...","suggested_text":"...","why_native_notices":"...","native_rule_tag":"...","is_applied_by_default":true}],"full_native_rewrite":"..."}

        Subject: \(subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(No subject)" : subject)
        Editable Draft Body:
        \(editableBody.prefix(4500))
        """
        return (system, prompt)
    }

    public static func parseAiResponse(
        _ rawText: String,
        editableBody: String,
        nativeL1: WriterNativeBackground,
        register: TargetRegisterProfile,
        localeCode: String
    ) -> ComposeNativeProofreadReport? {
        struct RawScores: Decodable { let overall, grammar, idiomaticity, honorific_consistency, natural_flow: Int? }
        struct RawFinding: Decodable {
            let id, category, severity, original_text, suggested_text, why_native_notices, native_rule_tag: String?
            let is_applied_by_default: Bool?
        }
        struct RawPayload: Decodable {
            let scores: RawScores?
            let detected_language, summary_verdict, full_native_rewrite: String?
            let findings: [RawFinding]?
        }

        guard let jsonStr = extractJsonObjectString(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawPayload.self, from: data) else {
            return nil
        }

        var findings: [ProofreadSpanFinding] = []
        var seenOrig: Set<String> = []
        for (idx, item) in (decoded.findings ?? []).enumerated() {
            let orig = (item.original_text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let sug = (item.suggested_text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !orig.isEmpty, !sug.isEmpty, orig != sug, seenOrig.insert(orig.lowercased()).inserted else { continue }

            let rawCat = (item.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let parsedCat = ProofreadIssueCategory(rawValue: rawCat) ?? .l1Calque
            let category: ProofreadIssueCategory = parsedCat == .all ? .l1Calque : parsedCat
            let severity = ProofreadSeverity(rawValue: (item.severity ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .moderate

            findings.append(ProofreadSpanFinding(
                id: nonEmpty(item.id) ?? "ai-\(idx)-\(category.rawValue)",
                category: category,
                severity: severity,
                originalText: orig,
                suggestedText: sug,
                whyNativeNotices: nonEmpty(item.why_native_notices) ?? "-",
                nativeRuleTag: nonEmpty(item.native_rule_tag) ?? category.localizedTitle(localeCode: localeCode),
                isAppliedByDefault: item.is_applied_by_default ?? true,
                isFromAi: true
            ))
        }

        let fallbackScores = computeScores(from: findings)
        let scores = FluencyAxisScores(
            overall: decoded.scores?.overall ?? fallbackScores.overall,
            grammar: decoded.scores?.grammar ?? fallbackScores.grammar,
            idiomaticity: decoded.scores?.idiomaticity ?? fallbackScores.idiomaticity,
            honorificConsistency: decoded.scores?.honorific_consistency ?? fallbackScores.honorificConsistency,
            naturalFlow: decoded.scores?.natural_flow ?? fallbackScores.naturalFlow
        )
        let detected = nonEmpty(decoded.detected_language)
            ?? detectLanguageCode(subject: "", editable: editableBody, fallback: register.aiLanguageCode)
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let rewrite = nonEmpty(decoded.full_native_rewrite)
            ?? applyFindingsToEditable(editableBody, findings: findings, selectedIds: Set(findings.filter(\.isAppliedByDefault).map(\.id)))

        return ComposeNativeProofreadReport(
            scores: scores,
            detectedLanguage: detected,
            summaryVerdict: nonEmpty(decoded.summary_verdict) ?? buildLocalSummary(findings: findings, scores: scores, isZh: isZh),
            findings: findings,
            fullNativeRewrite: rewrite,
            isAiAudited: true,
            isDemoData: false
        )
    }

    // MARK: - Fact-Token Preservation Guard

    public static func verifyFactPreservation(original: String, candidate: String) -> ProofreadFactGuardResult {
        let origTokens = extractCriticalTokens(from: original)
        let candTokens = extractCriticalTokens(from: candidate)

        var origCounts: [String: Int] = [:]
        var candCounts: [String: Int] = [:]
        for token in origTokens { origCounts[token, default: 0] += 1 }
        for token in candTokens { candCounts[token, default: 0] += 1 }

        var missing: [String] = []
        for token in origTokens {
            if candCounts[token, default: 0] > 0 {
                candCounts[token, default: 0] -= 1
            } else if !missing.contains(token) {
                missing.append(token)
            }
        }

        var remOrig = origCounts
        var added: [String] = []
        for token in candTokens {
            if remOrig[token, default: 0] > 0 {
                remOrig[token, default: 0] -= 1
            } else if !added.contains(token) {
                added.append(token)
            }
        }

        return ProofreadFactGuardResult(isSafe: missing.isEmpty && added.isEmpty, missingTokens: missing, addedTokens: added)
    }

    private static func extractCriticalTokens(from text: String) -> [String] {
        let patterns = [
            #"https?://[^\s<>\)\]\"']+"#,
            #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
            #"(?:[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?|\d[\d,]*(?:\.\d+)?%|\b\d{4}-\d{2}-\d{2}\b|\b\d[\d,]*(?:\.\d+)?\b)"#,
        ]
        var matches: [(Int, String)] = []
        var occupied = IndexSet()
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
                guard let swRange = Range(match.range, in: text) else { continue }
                let idxRange = match.range.location..<(match.range.location + match.range.length)
                if occupied.intersects(integersIn: idxRange) { continue }
                occupied.insert(integersIn: idxRange)
                let token = String(text[swRange]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
                if !token.isEmpty { matches.append((match.range.location, token.lowercased())) }
            }
        }
        return matches.sorted { $0.0 < $1.0 }.map(\.1)
    }

    // MARK: - Surgical Span & Full Rewrite Application

    public static func applySelectedFixes(
        to fullBody: String,
        findings: [ProofreadSpanFinding],
        selectedIds: Set<String>,
        activeSignature: String? = nil
    ) -> String {
        let split = stripQuotedAndSignature(fullBody, activeSignature: activeSignature)
        let edited = applyFindingsToEditable(split.editable, findings: findings, selectedIds: selectedIds)
        return rejoin(editable: edited, suffix: split.suffix)
    }

    public static func applyFullRewrite(
        to fullBody: String,
        rewrite: String,
        activeSignature: String? = nil
    ) -> String {
        let trimmedRewrite = rewrite.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRewrite.isEmpty else { return fullBody }
        let split = stripQuotedAndSignature(fullBody, activeSignature: activeSignature)
        return rejoin(editable: trimmedRewrite, suffix: split.suffix)
    }

    public static func applyFindingsToEditable(
        _ editable: String,
        findings: [ProofreadSpanFinding],
        selectedIds: Set<String>
    ) -> String {
        var working = editable
        for finding in findings where selectedIds.contains(finding.id) {
            let orig = finding.originalText.trimmingCharacters(in: .whitespacesAndNewlines)
            let sug = finding.suggestedText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !orig.isEmpty, !sug.isEmpty, orig != sug else { continue }
            if let exact = working.range(of: orig) {
                working.replaceSubrange(exact, with: sug)
            } else if let insensitive = working.range(of: orig, options: .caseInsensitive) {
                working.replaceSubrange(insensitive, with: sug)
            }
        }
        return working
    }

    private static func rejoin(editable: String, suffix: String) -> String {
        guard !suffix.isEmpty else { return editable }
        let cleanEditable = editable.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanEditable.isEmpty { return suffix.trimmingCharacters(in: .newlines) }
        if suffix.hasPrefix("\n\n") { return cleanEditable + suffix }
        if suffix.hasPrefix("\n") { return cleanEditable + "\n" + suffix }
        return cleanEditable + "\n\n" + suffix
    }

    // MARK: - Demo Fixtures

    public static func demoSampleDraft(
        nativeL1: WriterNativeBackground,
        register: TargetRegisterProfile,
        localeCode: String
    ) -> (subject: String, body: String) {
        let _ = (nativeL1, localeCode)
        if register == .japaneseKeigo {
            return (
                "Q2契約更新のご相談（$48,500・2026-04-15締切）",
                """
                田中様

                いつもご苦労様です。先日のミーティングで議論したQ2プラン（$48,500）について、ご要望の資料を添付いたしました。
                2026-04-15までに社内確認を完了し、了解しましたら改めてご連絡いたします。

                よろしくお願いいたします。
                """
            )
        }
        return (
            "Q2 Enterprise Rollout Plan ($48,500) — Feedback by 2026-04-15",
            """
            Hi Elena,

            Sorry to trouble you again. According to your requirement, we updated the Q2 rollout budget to $48,500 and uploaded the actual status deck at https://portal.acme.io/q2.

            Please kindly review the the attached schedule so we can discuss about the milestone before 2026-04-15. I am looking forward to receive your valuable feedbacks soon.

            Best regards,
            Kenji
            """
        )
    }

    public static func demoReport(
        for editableBody: String,
        nativeL1: WriterNativeBackground,
        register: TargetRegisterProfile,
        localeCode: String
    ) -> ComposeNativeProofreadReport {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let trimmed = editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let local = localScan(subject: "", body: trimmed, nativeL1: nativeL1, register: register, localeCode: localeCode)
            if !local.findings.isEmpty {
                return ComposeNativeProofreadReport(
                    scores: local.scores,
                    detectedLanguage: local.detectedLanguage,
                    summaryVerdict: local.summaryVerdict,
                    findings: local.findings,
                    fullNativeRewrite: local.fullNativeRewrite,
                    isAiAudited: true,
                    isDemoData: true
                )
            }
        }

        let findings: [ProofreadSpanFinding] = [
            ProofreadSpanFinding(
                id: "demo-calque-sorry", category: .l1Calque, severity: .moderate,
                originalText: "Sorry to trouble you again.",
                suggestedText: "Thank you for taking a look at this.",
                whyNativeNotices: isZh
                    ? "英文开篇说「Sorry to trouble you」直接套用了中文/日语的“不好意思打扰您”，改用感谢表达更显专业自信。"
                    : "Opening with 'Sorry to trouble you' transfers East Asian apology etiquette into English; native executives prefer appreciative framing.",
                nativeRuleTag: isZh ? "致歉转感谢语用" : "Apology-to-Gratitude",
                isAppliedByDefault: true, isFromAi: true
            ),
            ProofreadSpanFinding(
                id: "demo-calque-requirement", category: .l1Calque, severity: .moderate,
                originalText: "According to your requirement,",
                suggestedText: "As requested,",
                whyNativeNotices: isZh
                    ? "「According to your requirement」是「根据您的要求」的逐字直译，商务英语通常写「As requested,」。"
                    : "'According to your requirement' is a stiff literal calque; 'As requested,' sounds natural and concise.",
                nativeRuleTag: isZh ? "中式逐字直译" : "L1 Literal Calque",
                isAppliedByDefault: true, isFromAi: true
            ),
            ProofreadSpanFinding(
                id: "demo-ff-actual", category: .falseFriend, severity: .moderate,
                originalText: "actual status deck",
                suggestedText: "latest status deck",
                whyNativeNotices: isZh
                    ? "「actual」受德/法语（aktuell / actuel）干扰易误作“最新的”，英文应改为「latest」或「current」。"
                    : "'Actual' means 'real/in fact' rather than 'current/latest' — a classic European L1 false friend.",
                nativeRuleTag: isZh ? "假朋友：最新 vs 实际" : "False Friend",
                isAppliedByDefault: true, isFromAi: true
            ),
            ProofreadSpanFinding(
                id: "demo-calque-kindly", category: .l1Calque, severity: .polish,
                originalText: "Please kindly review the the attached schedule",
                suggestedText: "Please review the attached schedule",
                whyNativeNotices: isZh
                    ? "既包含「Please kindly」礼貌叠词直译，又出现了重复冠词「the the」；精简后最干练。"
                    : "Removes both redundant 'Please kindly' and the duplicate article 'the the' for crisp executive clarity.",
                nativeRuleTag: isZh ? "叠词与重复词修正" : "Redundancy & Duplicate",
                isAppliedByDefault: true, isFromAi: true
            ),
            ProofreadSpanFinding(
                id: "demo-grammar-discuss-receive", category: .grammar, severity: .critical,
                originalText: "discuss about the milestone before 2026-04-15. I am looking forward to receive your valuable feedbacks",
                suggestedText: "align on the milestone before 2026-04-15. I look forward to your feedback",
                whyNativeNotices: isZh
                    ? "一处修复三项高频错误：及物动词「discuss」去「about」、介词「look forward to」后接动名词/名词、不可数名词「feedback」去 -s。"
                    : "Fixes three classic slips in one span: transitive 'discuss' without 'about', gerund/noun after 'look forward to', and uncountable 'feedback'.",
                nativeRuleTag: isZh ? "介词 / 动名词 / 不可数名词" : "Grammar & Uncountable",
                isAppliedByDefault: true, isFromAi: true
            ),
        ]

        let fullRewrite = """
        Hi Elena,

        Thank you for taking a look at this. As requested, we updated the Q2 rollout budget to $48,500 and uploaded the latest status deck at https://portal.acme.io/q2.

        Please review the attached schedule so we can align on the milestone before 2026-04-15. I look forward to your feedback.

        Best regards,
        Kenji
        """

        return ComposeNativeProofreadReport(
            scores: FluencyAxisScores(overall: 68, grammar: 62, idiomaticity: 58, honorificConsistency: 79, naturalFlow: 73),
            detectedLanguage: "en",
            summaryVerdict: isZh
                ? "发现 5 处母语迁移与语法细节（含 1 项关键语法、3 项中式直译/假朋友、1 项礼貌叠词），数字 $48,500、日期 2026-04-15 与链接均已锁定保护。"
                : "5 non-native spans flagged (1 critical grammar cluster, 3 L1 calques/false friends, 1 phrasing polish); $48,500, 2026-04-15, and URLs remain untouched.",
            findings: findings,
            fullNativeRewrite: fullRewrite,
            isAiAudited: true,
            isDemoData: true
        )
    }

    // MARK: - Private Detection & Scoring Helpers

    private static func detectDuplicateWord(in text: String, isZh: Bool) -> ProofreadSpanFinding? {
        let pattern = #"\b([A-Za-z]{2,})\s+\1\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let fullRange = Range(match.range, in: text),
              let wordRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        let word = String(text[wordRange])
        return ProofreadSpanFinding(
            id: "local-dup-word", category: .grammar, severity: .critical,
            originalText: String(text[fullRange]), suggestedText: word,
            whyNativeNotices: isZh ? "连续重复了同一个单词「\(word)」。" : "Accidental consecutive duplicate word '\(word)'.",
            nativeRuleTag: isZh ? "重复单词" : "Duplicate Word",
            isAppliedByDefault: true, isFromAi: false
        )
    }

    private static func detectGermanRegisterMixing(in text: String, isZh: Bool) -> ProofreadSpanFinding? {
        let hasSie = findMatch(pattern: "Sie", isWordBounded: true, caseSensitive: true, in: text) != nil
            || findMatch(pattern: "Ihnen", isWordBounded: true, caseSensitive: true, in: text) != nil
        guard hasSie, let informal = findMatch(pattern: "du", isWordBounded: true, in: text)
            ?? findMatch(pattern: "dein", isWordBounded: true, in: text)
            ?? findMatch(pattern: "dir", isWordBounded: true, in: text) else {
            return nil
        }
        let rep = informal.lowercased() == "dir" ? "Ihnen" : (informal.lowercased() == "dein" ? "Ihr" : "Sie")
        return ProofreadSpanFinding(
            id: "local-de-sie-du-mix", category: .honorificRegister, severity: .critical,
            originalText: informal, suggestedText: rep,
            whyNativeNotices: isZh
                ? "同一封德语邮件中混用了正式敬称「Sie/Ihnen」与非正式「\(informal)」，属于明显语域冲突。"
                : "Mixing formal 'Sie' and informal '\(informal)' in the same German email creates an abrupt register clash.",
            nativeRuleTag: isZh ? "德语 Sie/du 混用" : "German Sie/du Drift",
            isAppliedByDefault: true, isFromAi: false
        )
    }

    private static func detectFrenchRegisterMixing(in text: String, isZh: Bool) -> ProofreadSpanFinding? {
        let hasVous = findMatch(pattern: "vous", isWordBounded: true, in: text) != nil
            || findMatch(pattern: "votre", isWordBounded: true, in: text) != nil
        guard hasVous, let informal = findMatch(pattern: "tu", isWordBounded: true, in: text)
            ?? findMatch(pattern: "ton", isWordBounded: true, in: text)
            ?? findMatch(pattern: "tes", isWordBounded: true, in: text) else {
            return nil
        }
        let rep = informal.lowercased() == "tes" ? "vos" : (informal.lowercased() == "ton" ? "votre" : "vous")
        return ProofreadSpanFinding(
            id: "local-fr-vous-tu-mix", category: .honorificRegister, severity: .critical,
            originalText: informal, suggestedText: rep,
            whyNativeNotices: isZh
                ? "同一封法语邮件中混用了敬称「vous/votre」与非正式「\(informal)」，需统一为正式商务敬称。"
                : "Mixing formal 'vous' and informal '\(informal)' in the same French business email breaks register consistency.",
            nativeRuleTag: isZh ? "法语 vous/tu 混用" : "French Vous/Tu Drift",
            isAppliedByDefault: true, isFromAi: false
        )
    }

    private static func detectSpacingSlip(in text: String, isZh: Bool) -> ProofreadSpanFinding? {
        guard let regex = try? NSRegularExpression(pattern: #"[A-Za-z0-9]  +[A-Za-z0-9]"#),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let swRange = Range(match.range, in: text) else {
            return nil
        }
        let matched = String(text[swRange])
        return ProofreadSpanFinding(
            id: "local-double-space", category: .punctuationFlow, severity: .polish,
            originalText: matched,
            suggestedText: matched.replacingOccurrences(of: #"  +"#, with: " ", options: .regularExpression),
            whyNativeNotices: isZh ? "词间出现多余连续空格，建议规范为单个空格。" : "Extra consecutive spaces between words.",
            nativeRuleTag: isZh ? "多余空格" : "Spacing Slip",
            isAppliedByDefault: true, isFromAi: false
        )
    }

    private static func computeScores(from findings: [ProofreadSpanFinding]) -> FluencyAxisScores {
        var gDed = 0, iDed = 0, hDed = 0, fDed = 0
        for item in findings {
            let w = item.severity.deductionWeight
            switch item.category {
            case .grammar: gDed += w
            case .l1Calque, .falseFriend: iDed += w
            case .honorificRegister: hDed += w
            case .punctuationFlow, .all: fDed += w
            }
        }
        let g = max(40, 96 - gDed), i = max(38, 95 - iDed), h = max(42, 97 - hDed), f = max(45, 95 - fDed)
        return FluencyAxisScores(overall: (g + i + h + f) / 4, grammar: g, idiomaticity: i, honorificConsistency: h, naturalFlow: f)
    }

    private static func buildLocalSummary(findings: [ProofreadSpanFinding], scores: FluencyAxisScores, isZh: Bool) -> String {
        guard !findings.isEmpty else {
            return isZh
                ? "地道度 \(scores.overall)/100 · 本地预检未发现明显母语直译、语法或敬语冲突。"
                : "Fluency \(scores.overall)/100 · No obvious L1 calques, grammar slips, or register clashes found locally."
        }
        let criticalCount = findings.filter { $0.severity == .critical }.count
        return isZh
            ? "地道度 \(scores.overall)/100 · 检出 \(findings.count) 处可优化表达（含 \(criticalCount) 项关键问题），点击「AI 深度母语精校」可做全句级润色。"
            : "Fluency \(scores.overall)/100 · \(findings.count) span(s) flagged locally (\(criticalCount) critical); run AI Deep Proofread for full contextual polish."
    }

    private static func findMatch(pattern: String, isWordBounded: Bool, caseSensitive: Bool = false, in text: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: pattern)
        let regexPattern = isWordBounded ? "(?<![A-Za-z0-9])\(escaped)(?![A-Za-z0-9])" : escaped
        let opts: NSRegularExpression.Options = caseSensitive ? [] : [.caseInsensitive]
        guard let regex = try? NSRegularExpression(pattern: regexPattern, options: opts),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let swRange = Range(match.range, in: text) else {
            return nil
        }
        return String(text[swRange])
    }

    private static func preserveLeadingCase(matched: String, replacement: String) -> String {
        guard let firstMatched = matched.first, firstMatched.isUppercase,
              let firstRep = replacement.first, firstRep.isLowercase else {
            return replacement
        }
        return firstRep.uppercased() + replacement.dropFirst()
    }

    private static func detectLanguageCode(subject: String, editable: String, fallback: String) -> String {
        let sample = "\(subject)\n\(editable)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return fallback }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(sample.prefix(600)))
        if let dominant = recognizer.dominantLanguage {
            return TranslationTargetLanguage.from(code: dominant.rawValue).aiLanguageCode
        }
        return fallback
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNewline)...]) }
            if let lastFence = text.range(of: "```", options: .backwards) { text = String(text[..<lastFence.lowerBound]) }
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return nil }
        return String(text[first...last])
    }
}
