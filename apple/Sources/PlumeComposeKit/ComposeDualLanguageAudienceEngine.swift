import Foundation
import PlumeModels

/// Deterministic multi-recipient language detector, Responses API prompt builder,
/// layout synthesizer, cross-language fact-parity auditor, and `--demo` fixtures.
public enum ComposeDualLanguageAudienceEngine: Sendable {
    // MARK: - Multi-Recipient Language Detection

    public static func detectAudience(
        to: String,
        cc: String,
        bcc: String,
        defaultPrimary: TranslationTargetLanguage,
        localeCode: String = "en"
    ) -> ComposeAudienceDetectionSummary {
        let fieldPairs: [(String, String)] = [("To", to), ("Cc", cc), ("Bcc", bcc)]
        var seenEmails: Set<String> = []
        var detected: [ComposeAudienceRecipientLanguage] = []

        for (field, raw) in fieldPairs {
            for addr in AccountOnboardingHelper.parseRecipientAddresses(raw) {
                let normalizedEmail = addr.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !normalizedEmail.isEmpty, seenEmails.insert(normalizedEmail).inserted else { continue }
                let inference = inferRecipientLanguage(
                    name: addr.name ?? "",
                    email: normalizedEmail,
                    defaultPrimary: defaultPrimary,
                    localeCode: localeCode
                )
                detected.append(
                    ComposeAudienceRecipientLanguage(
                        email: normalizedEmail,
                        displayName: addr.displayLabel,
                        field: field,
                        detectedLanguage: inference.language,
                        reasonTag: inference.reason,
                        confidence: inference.confidence
                    )
                )
            }
        }

        var counts: [TranslationTargetLanguage: Int] = [:]
        var firstSeenOrder: [TranslationTargetLanguage] = []
        for item in detected {
            counts[item.detectedLanguage, default: 0] += 1
            if !firstSeenOrder.contains(item.detectedLanguage) { firstSeenOrder.append(item.detectedLanguage) }
        }

        let distinct = firstSeenOrder.sorted { lhs, rhs in
            let lc = counts[lhs, default: 0], rc = counts[rhs, default: 0]
            if lc != rc { return lc > rc }
            if lhs == defaultPrimary { return true }
            if rhs == defaultPrimary { return false }
            return (firstSeenOrder.firstIndex(of: lhs) ?? 0) < (firstSeenOrder.firstIndex(of: rhs) ?? 0)
        }

        return ComposeAudienceDetectionSummary(
            recipients: detected,
            distinctLanguages: distinct,
            suggestedPrimary: distinct.first ?? defaultPrimary,
            suggestedSecondary: distinct.dropFirst().first,
            suggestedTertiary: distinct.dropFirst(2).first
        )
    }

    private static func inferRecipientLanguage(
        name: String,
        email: String,
        defaultPrimary: TranslationTargetLanguage,
        localeCode: String
    ) -> (language: TranslationTargetLanguage, reason: String, confidence: Double) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = email.split(separator: "@", maxSplits: 1).last.map(String.init) ?? ""
        let tld = domain.split(separator: ".").last.map { ".\($0)" } ?? ""

        if containsScalars(trimmedName, in: [(0x3040, 0x30FF), (0x31F0, 0x31FF)]) {
            return (.ja, ComposeDualLanguageAudienceL10n.string("dual_lang.audience.reason.kana", localeCode: localeCode), 0.98)
        }
        if containsScalars(trimmedName, in: [(0xAC00, 0xD7AF), (0x1100, 0x11FF)]) {
            return (.ko, ComposeDualLanguageAudienceL10n.string("dual_lang.audience.reason.hangul", localeCode: localeCode), 0.98)
        }
        if containsScalars(trimmedName, in: [(0x4E00, 0x9FFF)]) {
            if tld == ".jp" {
                return (.ja, ComposeDualLanguageAudienceL10n.format("dual_lang.audience.reason.cctld_fmt", localeCode: localeCode, ".jp"), 0.95)
            }
            return (.zhHans, ComposeDualLanguageAudienceL10n.string("dual_lang.audience.reason.cjk", localeCode: localeCode), 0.94)
        }

        let ccTldMap: [String: TranslationTargetLanguage] = [
            ".jp": .ja, ".cn": .zhHans, ".hk": .zhHans, ".tw": .zhHans, ".sg": .zhHans,
            ".kr": .ko, ".de": .de, ".at": .de, ".ch": .de, ".fr": .fr,
            ".es": .es, ".mx": .es, ".ar": .es, ".uk": .en, ".us": .en, ".au": .en, ".ca": .en,
        ]
        if let mapped = ccTldMap[tld] {
            return (mapped, ComposeDualLanguageAudienceL10n.format("dual_lang.audience.reason.cctld_fmt", localeCode: localeCode, tld), 0.90)
        }

        let combined = "\(trimmedName.lowercased()) \(email.split(separator: "@").first.map(String.init) ?? "")"
        if let hinted = inferFromNameHints(combined) {
            return (hinted, ComposeDualLanguageAudienceL10n.string("dual_lang.audience.reason.name_hint", localeCode: localeCode), 0.74)
        }

        if [".com", ".io", ".org", ".net", ".dev", ".ai", ".co"].contains(tld) {
            return (.en, ComposeDualLanguageAudienceL10n.format("dual_lang.audience.reason.cctld_fmt", localeCode: localeCode, tld), 0.78)
        }
        return (defaultPrimary, ComposeDualLanguageAudienceL10n.string("dual_lang.audience.reason.default", localeCode: localeCode), 0.60)
    }

    private static func inferFromNameHints(_ sample: String) -> TranslationTargetLanguage? {
        let tokens = Set(sample.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
        let jaNames: Set<String> = ["tanaka", "suzuki", "yamamoto", "sato", "watanabe", "takahashi", "nakamura", "kobayashi", "ito", "kato", "kenji", "haruka", "yuki", "akira"]
        let zhNames: Set<String> = ["zhang", "wang", "li", "zhao", "chen", "liu", "yang", "huang", "zhou", "wu", "xu", "sun", "wei", "ming", "xiaoming", "meiling"]
        let deNames: Set<String> = ["mueller", "müller", "schmidt", "weber", "schneider", "fischer", "becker", "hoffmann", "klaus", "stefan", "lukas", "johanna"]
        let frNames: Set<String> = ["dubois", "laurent", "moreau", "lefebvre", "bernard", "rousseau", "camille", "julien", "antoine", "chloe", "chloé"]
        let koNames: Set<String> = ["kim", "park", "choi", "jung", "kang", "yoon", "minho", "jisoo", "seojun"]
        let esNames: Set<String> = ["garcia", "garcía", "rodriguez", "martinez", "lopez", "hernandez", "gonzalez", "carlos", "mateo", "sofia", "sofía"]

        if !tokens.isDisjoint(with: jaNames) { return .ja }
        if !tokens.isDisjoint(with: zhNames) { return .zhHans }
        if !tokens.isDisjoint(with: deNames) || sample.contains("ä") || sample.contains("ö") || sample.contains("ü") || sample.contains("ß") { return .de }
        if !tokens.isDisjoint(with: frNames) || sample.contains("é") || sample.contains("è") || sample.contains("ç") { return .fr }
        if !tokens.isDisjoint(with: koNames) { return .ko }
        if !tokens.isDisjoint(with: esNames) || sample.contains("ñ") { return .es }
        return nil
    }

    private static func containsScalars(_ text: String, in ranges: [(UInt32, UInt32)]) -> Bool {
        text.unicodeScalars.contains { scalar in
            ranges.contains { scalar.value >= $0.0 && scalar.value <= $0.1 }
        }
    }

    // MARK: - Prompt Builder

    public static func buildPrompt(
        subject: String,
        body: String,
        primary: TranslationTargetLanguage,
        secondary: TranslationTargetLanguage,
        tertiary: TranslationTargetLanguage?,
        layout: ComposeDualLanguageLayout,
        tone: ComposeDualLanguageTone,
        recipients: [ComposeAudienceRecipientLanguage],
        isMarkdown: Bool,
        localeCode: String,
        glossary: [TranslationGlossaryEntry] = []
    ) -> (system: String, user: String) {
        let targetLanguages = orderedTargetLanguages(primary: primary, secondary: secondary, tertiary: tertiary)
        let uiLanguage = AppLanguage.from(code: localeCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let audienceSummary = recipients.isEmpty
            ? "No explicit recipients parsed; synthesize cleanly for target languages."
            : recipients.map { "\($0.field): \($0.displayName) <\($0.email)> -> \($0.detectedLanguage.nativeName) (\($0.detectedLanguage.rawValue))" }.joined(separator: "\n")

        let glossaryBlock: String = glossary.isEmpty ? "None" : glossary.map { entry in
            (entry.preserveOriginal || entry.target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                ? "- Keep \"\(entry.source)\" verbatim"
                : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")

        let langList = targetLanguages.map { "\($0.nativeName) (language_code: \"\($0.rawValue)\")" }.joined(separator: ", ")
        let toneRule: String = switch tone {
        case .executive:
            "Executive Formal: concise, authoritative, boardroom-ready phrasing with respectful openings and closings."
        case .warmBusiness:
            "Warm Business: collaborative, friendly, courteous phrasing for trusted cross-border colleagues and partners."
        case .formalHonorific:
            "Native Honorifics: strictly apply authentic local honorifics (Japanese 丁寧語 e.g. 〇〇様 + お世話になっております; German formal Sie; French formal Vous; Korean 합쇼체; Chinese 商务敬辞 e.g. 尊敬的/您好/顺颂商祺; Executive English)."
        }
        let layoutRule: String = switch layout {
        case .stackedBilingual:
            "Stacked Dual-Language: complete parallel body for each language so all recipients can read the full message."
        case .executiveSummaryDual:
            "Executive Summary + Dual: also include a concise 2-sentence bilingual `executive_summary` covering key decisions, amounts, and deadlines."
        case .splitPerAudience:
            "Split Per-Audience Copies: tailor each section's `salutation` directly to detected recipients of that language for standalone sending."
        }

        let system = """
        You are a multilingual executive communications architect inside Plume Mail.
        Synthesize culturally calibrated, audience-tailored versions of the user's draft email across the requested target languages.
        Output ONLY a single valid JSON object with no markdown fences and no commentary outside JSON.
        """
        let user = """
        UI Language (for `etiquette_note` and `cultural_checks`): \(uiLanguage)
        Target Languages (exact order): \(langList)
        Format Mode: \(isMarkdown ? "Markdown" : "Plain Text")
        Tone & Honorifics Policy: \(toneRule)
        Layout Policy: \(layoutRule)

        Detected Audience:
        \(audienceSummary)

        Glossary Locks (strictly enforce):
        \(glossaryBlock)

        CRITICAL FACT-PARITY RULES:
        1. Preserve EVERY number, currency symbol/code & amount, date, time, percentage, reference ID, and URL verbatim across ALL sections.
        2. Generate `dual_subject` combining primary and secondary subjects separated by ` / `.
        3. Populate `sections` with one object per requested target language in exact order.

        Required JSON Schema:
        {"dual_subject":"...","executive_summary":"concise bilingual summary or null","sections":[{"language_code":"\(primary.rawValue)","salutation":"culturally appropriate greeting line","body":"email body without repeating salutation","etiquette_note":"1-sentence note in \(uiLanguage)","cultural_checks":["2-3 check items in \(uiLanguage)"]}]}

        Source Draft Subject: \(subject.isEmpty ? "(No subject)" : subject)
        Source Draft Body:
        \(body.prefix(4000))
        """
        return (system, user)
    }

    // MARK: - Response Parser & Layout Combiner

    public static func parseResponse(
        _ rawText: String,
        rawSubject: String,
        rawBody: String,
        primary: TranslationTargetLanguage,
        secondary: TranslationTargetLanguage,
        tertiary: TranslationTargetLanguage?,
        layout: ComposeDualLanguageLayout,
        isMarkdown: Bool,
        glossaryCount: Int,
        localeCode: String
    ) -> ComposeDualLanguageSynthesisResult {
        struct RawSection: Decodable {
            let language_code, salutation, body, etiquette_note: String?
            let cultural_checks: [String]?
        }
        struct RawSynthesis: Decodable {
            let dual_subject, executive_summary: String?
            let sections: [RawSection]?
        }

        if let jsonStr = extractJsonObjectString(from: rawText),
           let data = jsonStr.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawSynthesis.self, from: data),
           let rawSections = decoded.sections {
            let parsedSections: [ComposeDualLanguageSection] = rawSections.compactMap { item in
                let lang = TranslationTargetLanguage.from(code: item.language_code ?? primary.rawValue)
                let bodyText = (item.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !bodyText.isEmpty else { return nil }
                let salutation = (item.salutation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let note = (item.etiquette_note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let checks = (item.cultural_checks ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                return ComposeDualLanguageSection(
                    targetLanguage: lang,
                    salutation: salutation,
                    body: bodyText,
                    etiquetteNote: note.isEmpty ? defaultEtiquetteNote(for: lang, tone: .executive, localeCode: localeCode) : note,
                    culturalChecks: checks
                )
            }

            if !parsedSections.isEmpty {
                let dualSubject = (decoded.dual_subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let execRaw = decoded.executive_summary?.trimmingCharacters(in: .whitespacesAndNewlines)
                let execSummary = (execRaw?.isEmpty == false) ? execRaw : nil
                let combined = composeCombinedBody(
                    sections: parsedSections,
                    executiveSummary: execSummary,
                    layout: layout,
                    isMarkdown: isMarkdown,
                    localeCode: localeCode
                )
                let parity = auditFactParity(sourceText: "\(rawSubject)\n\(rawBody)", sections: parsedSections, localeCode: localeCode)
                return ComposeDualLanguageSynthesisResult(
                    dualSubject: dualSubject.isEmpty ? rawSubject : dualSubject,
                    executiveSummary: execSummary,
                    sections: parsedSections,
                    combinedBody: combined,
                    factParity: parity,
                    usedDemoFallback: false,
                    glossaryCount: glossaryCount,
                    layout: layout
                )
            }
        }

        return buildDemoResult(
            subject: rawSubject, body: rawBody, primary: primary, secondary: secondary, tertiary: tertiary,
            layout: layout, tone: .formalHonorific, recipients: [], isMarkdown: isMarkdown,
            glossaryCount: glossaryCount, localeCode: localeCode, usedDemoFallback: true
        )
    }

    public static func composeCombinedBody(
        sections: [ComposeDualLanguageSection],
        executiveSummary: String?,
        layout: ComposeDualLanguageLayout,
        isMarkdown: Bool,
        localeCode: String
    ) -> String {
        var blocks: [String] = []
        if layout == .executiveSummaryDual,
           let summary = executiveSummary?.trimmingCharacters(in: .whitespacesAndNewlines),
           !summary.isEmpty {
            let header = ComposeDualLanguageAudienceL10n.string("dual_lang.preview.exec_summary", localeCode: localeCode)
            blocks.append(isMarkdown ? "### \(header)\n\n\(summary)" : "[\(header)]\n\(summary)")
        }

        for section in sections {
            let anchor = isMarkdown
                ? "### \(section.languageLabel)"
                : (layout == .splitPerAudience ? "[\(section.languageLabel)]" : "— \(section.languageLabel) —")
            blocks.append("\(anchor)\n\n\(section.standaloneMessageText)")
        }
        return blocks.joined(separator: isMarkdown ? "\n\n---\n\n" : "\n\n━━━━━━━━━━━━━━━━━━━━\n\n")
    }

    // MARK: - Deterministic Cross-Language Fact-Parity Audit

    public static func auditFactParity(
        sourceText: String,
        sections: [ComposeDualLanguageSection],
        localeCode: String
    ) -> ComposeDualLanguageFactParityReport {
        let trimmedSource = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty, !sections.isEmpty else {
            return ComposeDualLanguageFactParityReport(checkedTokenCount: 0, issues: [])
        }

        var tokens: [(kind: ComposeDualLanguageFactKind, raw: String, canonical: String)] = []
        var seenCanonical: Set<String> = []

        func appendMatches(pattern: String, kind: ComposeDualLanguageFactKind, normalizer: (String) -> String) {
            for raw in extractMatches(in: trimmedSource, pattern: pattern) {
                let canonical = normalizer(raw)
                guard !canonical.isEmpty, seenCanonical.insert("\(kind.rawValue):\(canonical)").inserted else { continue }
                tokens.append((kind, raw, canonical))
            }
        }

        appendMatches(pattern: #"https?://[^\s\)\]>,"']+"#, kind: .url) {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?")).lowercased()
        }
        appendMatches(
            pattern: #"(?:(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|HKD)\s*)?[$€£¥₩]\s*\d+(?:[.,]\d+)*|\b\d+(?:[.,]\d+)*\s*(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|HKD)\b"#,
            kind: .currency
        ) { extractNumericDigits(from: $0) }
        appendMatches(pattern: #"\b\d+(?:[.,]\d+)?%"#, kind: .percentage) { $0.replacingOccurrences(of: ",", with: "") }
        appendMatches(pattern: #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b|20\d{2}年\d{1,2}月\d{1,2}日?"#, kind: .date) { normalizeDateDigits($0) }

        let capturedNumbers = Set(tokens.map(\.canonical))
        for raw in extractMatches(in: trimmedSource, pattern: #"\b\d{2,}(?:[.,]\d+)*\b"#) {
            let digits = extractNumericDigits(from: raw)
            if !digits.isEmpty && !capturedNumbers.contains(digits) && !tokens.contains(where: { $0.canonical.contains(digits) }) {
                if seenCanonical.insert("number:\(digits)").inserted { tokens.append((.number, raw, digits)) }
            }
        }

        let issues: [ComposeDualLanguageFactParityIssue] = tokens.compactMap { token in
            let missingLangs = sections.compactMap { section in
                sectionContainsToken(section.standaloneMessageText, kind: token.kind, raw: token.raw, canonical: token.canonical)
                    ? nil
                    : section.languageLabel
            }
            guard !missingLangs.isEmpty else { return nil }
            let joined = missingLangs.joined(separator: ", ")
            let explanation = ComposeDualLanguageAudienceL10n.format("dual_lang.fact.explanation_fmt", localeCode: localeCode, token.raw, joined)
            return ComposeDualLanguageFactParityIssue(kind: token.kind, token: token.raw, missingInLanguages: missingLangs, explanation: explanation)
        }

        return ComposeDualLanguageFactParityReport(checkedTokenCount: tokens.count, issues: issues)
    }

    private static func sectionContainsToken(_ text: String, kind: ComposeDualLanguageFactKind, raw: String, canonical: String) -> Bool {
        switch kind {
        case .url:
            return text.lowercased().contains(canonical)
        case .percentage:
            return text.replacingOccurrences(of: ",", with: "").contains(canonical)
        case .date:
            let candidates = extractMatches(in: text, pattern: #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b|20\d{2}年\d{1,2}月\d{1,2}日?"#)
            return candidates.contains { normalizeDateDigits($0) == canonical }
        case .currency, .number:
            let stripped = text.replacingOccurrences(of: ",", with: "")
            return stripped.contains(canonical) || stripped.contains(raw.replacingOccurrences(of: ",", with: ""))
        }
    }

    private static func orderedTargetLanguages(
        primary: TranslationTargetLanguage,
        secondary: TranslationTargetLanguage,
        tertiary: TranslationTargetLanguage?
    ) -> [TranslationTargetLanguage] {
        var langs = [primary]
        if !langs.contains(secondary) { langs.append(secondary) }
        if let tertiary, !langs.contains(tertiary) { langs.append(tertiary) }
        return langs
    }

    private static func extractMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    private static func extractNumericDigits(from raw: String) -> String {
        raw.filter { $0.isNumber || $0 == "." }.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    private static func normalizeDateDigits(_ raw: String) -> String {
        let parts = raw.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
        guard parts.count >= 3 else { return raw }
        return "\(parts[0])-\(Int(parts[1]) ?? 0)-\(Int(parts[2]) ?? 0)"
    }

    private static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: "\n")
            if lines.count >= 3 {
                text = lines.dropFirst().dropLast().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first < last else { return nil }
        return String(text[first...last])
    }

    // MARK: - Demo Presets & Deterministic Fallback Synthesis

    public static func demoPresets(localeCode: String) -> [ComposeDualLanguageDemoPreset] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        return [
            ComposeDualLanguageDemoPreset(
                id: "apac-launch",
                title: isZh ? "亚太发布公告（英 / 中 / 日）" : "APAC Release Notice (EN / ZH / JA)",
                to: "Sarah Chen <sarah.chen@acme.com>, 田中健二 <tanaka@tokyo-corp.jp>",
                cc: "李伟 <li.wei@shanghai-hq.cn>",
                subject: "Q2 APAC SDK Cutover & SLA Terms ($48,500 / 2027-04-15)",
                body: """
                Hi Team,

                We are confirming the Q2 APAC SDK cutover scheduled for 2027-04-15. The enterprise license tier remains $48,500/year with 99.95% SLA uptime guaranteed across Tokyo and Shanghai edge nodes.

                Please review the final migration checklist and status dashboard at https://status.plumemail.dev/apac-cutover before 2027-04-10.
                """,
                primary: .en,
                secondary: .zhHans,
                tertiary: .ja
            ),
            ComposeDualLanguageDemoPreset(
                id: "eu-contract",
                title: isZh ? "欧洲客户合同补充条款（德 / 英）" : "EU Contract Addendum (DE / EN)",
                to: "Dr. Lukas Weber <weber@munich-tech.de>, Claire Martin <claire@london-partners.co.uk>",
                cc: "",
                subject: "Enterprise SLA Addendum — €12,800 Credit & 99.95% Uptime",
                body: """
                Dear Dr. Weber and Claire,

                Following our March review, we have updated the annual enterprise SLA addendum to include a €12,800 service credit cap and a 99.95% availability commitment effective 2027-05-01.

                Full documentation is posted at https://docs.plumemail.dev/sla-2027. Kindly confirm sign-off by 2027-04-20.
                """,
                primary: .de,
                secondary: .en,
                tertiary: nil
            ),
        ]
    }

    public static func buildDemoResult(
        subject: String,
        body: String,
        primary: TranslationTargetLanguage,
        secondary: TranslationTargetLanguage,
        tertiary: TranslationTargetLanguage?,
        layout: ComposeDualLanguageLayout,
        tone: ComposeDualLanguageTone,
        recipients: [ComposeAudienceRecipientLanguage],
        isMarkdown: Bool,
        glossaryCount: Int,
        localeCode: String,
        usedDemoFallback: Bool = true
    ) -> ComposeDualLanguageSynthesisResult {
        let langs = orderedTargetLanguages(primary: primary, secondary: secondary, tertiary: tertiary)
        let cleanedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBody = cleanedBody.isEmpty
            ? "We confirm the rollout milestone on 2027-04-15 with $48,500 annual budget and 99.95% SLA uptime. See https://status.plumemail.dev/apac-cutover."
            : cleanedBody

        let sections = langs.map { lang in
            let names = recipients.filter { $0.detectedLanguage == lang }.map(\.displayName)
            let factLine = extractFactPreservationLine(from: effectiveBody)
            return ComposeDualLanguageSection(
                targetLanguage: lang,
                salutation: demoSalutation(for: lang, names: names, tone: tone),
                body: demoLocalizedBody(for: lang, sourceBody: effectiveBody, factLine: factLine, tone: tone),
                etiquetteNote: defaultEtiquetteNote(for: lang, tone: tone, localeCode: localeCode),
                culturalChecks: defaultCulturalChecks(for: lang, tone: tone, localeCode: localeCode)
            )
        }

        let execSummary = layout == .executiveSummaryDual
            ? demoExecutiveSummary(primary: primary, secondary: secondary, sourceText: "\(subject)\n\(effectiveBody)")
            : nil
        let combined = composeCombinedBody(sections: sections, executiveSummary: execSummary, layout: layout, isMarkdown: isMarkdown, localeCode: localeCode)
        let baseSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let dualSubject = buildDemoDualSubject(baseSubject: baseSubject.isEmpty ? "Project Update" : baseSubject, primary: primary, secondary: secondary)
        let parity = auditFactParity(sourceText: "\(subject)\n\(effectiveBody)", sections: sections, localeCode: localeCode)

        return ComposeDualLanguageSynthesisResult(
            dualSubject: dualSubject,
            executiveSummary: execSummary,
            sections: sections,
            combinedBody: combined,
            factParity: parity,
            usedDemoFallback: usedDemoFallback,
            glossaryCount: glossaryCount,
            layout: layout
        )
    }

    private static func demoSalutation(for lang: TranslationTargetLanguage, names: [String], tone: ComposeDualLanguageTone) -> String {
        let first = names.first
        switch lang {
        case .ja:
            return first.map { "\($0) 様\n\nいつも大変お世話になっております。" }
                ?? (tone == .formalHonorific ? "関係各位\n\n平素より格別のご高配を賜り、厚く御礼申し上げます。" : "関係者の皆様\n\nいつもお世話になっております。")
        case .zhHans:
            return first.map { tone == .formalHonorific ? "尊敬的 \($0) 及团队，您好：" : "\($0) 您好：" }
                ?? (tone == .formalHonorific ? "尊敬的各位合作伙伴，您好：" : "各位同事与合作伙伴，大家好：")
        case .de: return first.map { "Sehr geehrte(r) \($0)," } ?? "Sehr geehrte Damen und Herren,"
        case .fr: return first.map { "Bonjour \($0)," } ?? "Madame, Monsieur,"
        case .ko: return first.map { "\($0) 님께," } ?? "안녕하십니까,"
        case .es: return first.map { "Estimado/a \($0)," } ?? "Estimados colaboradores,"
        case .en: return first.map { tone == .warmBusiness ? "Hi \($0)," : "Dear \($0)," } ?? (tone == .warmBusiness ? "Hi Team," : "Dear Partners and Colleagues,")
        }
    }

    private static func demoLocalizedBody(for lang: TranslationTargetLanguage, sourceBody: String, factLine: String, tone: ComposeDualLanguageTone) -> String {
        let isApac = sourceBody.contains("$48,500") || sourceBody.contains("2027-04-15")
        let isEu = sourceBody.contains("12,800") || sourceBody.contains("2027-05-01")
        switch lang {
        case .en:
            if isApac {
                return "We confirm the Q2 APAC SDK cutover scheduled for 2027-04-15. The enterprise license remains $48,500/year with 99.95% SLA uptime across Tokyo and Shanghai edge nodes.\n\nPlease review the final migration checklist at https://status.plumemail.dev/apac-cutover before 2027-04-10.\n\nBest regards,"
            }
            if isEu {
                return "Following our March review, we have updated the enterprise SLA addendum with a €12,800 service credit cap and a 99.95% availability commitment effective 2027-05-01.\n\nPlease review https://docs.plumemail.dev/sla-2027 and confirm sign-off by 2027-04-20.\n\nKind regards,"
            }
            return "\(sourceBody)\n\n\(tone == .warmBusiness ? "Best," : "Sincerely,")"
        case .zhHans:
            if isApac {
                return "谨此确认，Q2 亚太区 SDK 切换将于 2027-04-15 正式执行。企业版授权费用保持 $48,500/年，东京与上海边缘节点提供 99.95% SLA 可用性保障。\n\n烦请于 2027-04-10 前查阅最终迁移清单及状态看板：https://status.plumemail.dev/apac-cutover。\n\n顺颂商祺！"
            }
            if isEu {
                return "结合三月份审阅意见，我们已更新企业级 SLA 补充协议：自 2027-05-01 起生效，包含 €12,800 年度服务抵扣上限及 99.95% 可用性承诺。\n\n详情请查阅 https://docs.plumemail.dev/sla-2027，敬请于 2027-04-20 前确认签署。\n\n此致\n敬礼"
            }
            return "谨此同步最新进展如下：\n\n\(sourceBody)\n\n\(factLine.isEmpty ? "" : "关键核对信息：\(factLine)\n\n")顺颂商祺！"
        case .ja:
            if isApac {
                return "2027-04-15 に予定しております Q2 APAC SDK 切り替えについて正式にご案内申し上げます。エンタープライズライセンスは年額 $48,500 のまま据え置き、東京および上海エッジノードにて 99.95% の SLA 稼働率を保証いたします。\n\n恐れ入りますが、2027-04-10 までに移行チェックリスト（https://status.plumemail.dev/apac-cutover）をご確認賜れますと幸いです。\n\n何卒よろしくお願い申し上げます。"
            }
            return "本件の最新状況につきまして、以下の通りご案内申し上げます。\n\n\(factLine.isEmpty ? sourceBody : "重要確認事項: \(factLine)")\n\n引き続き何卒よろしくお願い申し上げます。"
        case .de:
            if isEu {
                return "Im Nachgang zu unserer März-Prüfung haben wir den Enterprise-SLA-Nachtrag aktualisiert: Ab dem 2027-05-01 gelten eine Gutschriftenobergrenze von €12,800 sowie eine Verfügbarkeitszusage von 99.95%.\n\nDie vollständigen Unterlagen finden Sie unter https://docs.plumemail.dev/sla-2027. Wir bitten um Rückbestätigung bis zum 2027-04-20.\n\nMit freundlichen Grüßen"
            }
            return "gerne teilen wir Ihnen das aktuelle Update mit:\n\n\(factLine.isEmpty ? sourceBody : factLine)\n\nMit freundlichen Grüßen"
        case .fr: return "Veuillez trouver ci-dessous la mise à jour officielle :\n\n\(factLine.isEmpty ? sourceBody : factLine)\n\nCordialement,"
        case .ko: return "관련 일정 및 주요 사항을 아래와 같이 정중히 안내드립니다.\n\n\(factLine.isEmpty ? sourceBody : factLine)\n\n감사합니다."
        case .es: return "Por medio de la presente confirmamos los detalles clave del proyecto:\n\n\(factLine.isEmpty ? sourceBody : factLine)\n\nAtentamente,"
        }
    }

    private static func extractFactPreservationLine(from sourceBody: String) -> String {
        let patterns = [
            #"https?://[^\s\)\]>,"']+"#,
            #"(?:USD|EUR|GBP|JPY|CNY)?\s*[$€£¥₩]\s*\d+(?:[.,]\d+)*"#,
            #"\b\d+(?:[.,]\d+)?%"#,
            #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b"#
        ]
        var collected: [String] = []
        for pattern in patterns {
            for item in extractMatches(in: sourceBody, pattern: pattern) where !collected.contains(item) {
                collected.append(item)
            }
        }
        return collected.joined(separator: " · ")
    }

    private static func demoExecutiveSummary(primary: TranslationTargetLanguage, secondary: TranslationTargetLanguage, sourceText: String) -> String {
        let factLine = extractFactPreservationLine(from: sourceText)
        let detail = factLine.isEmpty ? "Milestone & alignment confirmation" : factLine
        if primary == .zhHans || secondary == .zhHans {
            return "[EN] Key Facts: \(detail)\n[中文] 核心摘要：\(detail)"
        }
        return "[\(primary.nativeName)] \(detail)\n[\(secondary.nativeName)] \(detail)"
    }

    private static func buildDemoDualSubject(baseSubject: String, primary: TranslationTargetLanguage, secondary: TranslationTargetLanguage) -> String {
        if baseSubject.contains("/") { return baseSubject }
        switch (primary, secondary) {
        case (.en, .zhHans), (.zhHans, .en):
            return baseSubject.contains("APAC") ? "\(baseSubject) / Q2 亚太区 SDK 切换与 SLA 条款确认" : "\(baseSubject) / 双语协作同步"
        case (.de, .en), (.en, .de):
            return "\(baseSubject) / Enterprise-SLA-Nachtrag"
        default:
            return "\(baseSubject) / \(secondary.nativeName)"
        }
    }

    private static func defaultEtiquetteNote(for lang: TranslationTargetLanguage, tone: ComposeDualLanguageTone, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch lang {
        case .ja: return isZh ? "已启用日语商务丁寧語与「様」尊称，附带标准商务开场寒暄。" : "Applied Japanese business Keigo (丁寧語) with 「様」 honorific and courtesy opening."
        case .zhHans: return isZh ? "已启用中文商务敬辞（「谨此确认」「烦请」「顺颂商祺」），条理清晰。" : "Applied formal Chinese business honorifics and structured paragraphing."
        case .de: return isZh ? "已使用德语正式尊称「Sie」与商务落款「Mit freundlichen Grüßen」。" : "Applied formal German 'Sie' register and standard business sign-off."
        case .fr: return isZh ? "已使用法语正式尊称「Vous」与礼貌商务结尾。" : "Applied formal French 'Vous' register and courteous closing."
        case .ko: return isZh ? "已启用韩语商务敬语体与「님께」尊称。" : "Applied respectful Korean business honorifics."
        case .es: return isZh ? "已使用西班牙语正式商务敬称与规范结尾。" : "Applied formal Spanish business register."
        case .en: return isZh
            ? (tone == .warmBusiness ? "已采用温和协作的国际英文商务语气。" : "已采用简洁权威的英文高管商务语气。")
            : (tone == .warmBusiness ? "Calibrated warm collaborative English business tone." : "Calibrated crisp executive English business tone.")
        }
    }

    private static func defaultCulturalChecks(for lang: TranslationTargetLanguage, tone: ComposeDualLanguageTone, localeCode: String) -> [String] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch lang {
        case .ja:
            return isZh
                ? ["收件人尊称已使用「様」", "委婉敬语收束（「ご確認賜れますと幸いです」）", "金额/日期/URL 保持原样"]
                : ["Applied 「様」 honorific", "Softened CTA using Keigo framing", "Preserved amounts, dates & URLs verbatim"]
        case .zhHans:
            return isZh
                ? ["敬辞称呼与「顺颂商祺」落款得体", "保留专有名词与数字原貌"]
                : ["Formal Chinese salutation & sign-off", "Locked brand & numeric tokens"]
        case .de:
            return isZh
                ? ["全程保持正式「Sie」尊称", "使用「Mit freundlichen Grüßen」标准结尾"]
                : ["Consistent formal 'Sie' address", "Standard German closing formula"]
        default:
            return isZh
                ? ["符合\(tone.localizedTitle(localeCode: localeCode))礼仪规范", "核心承诺与时间节点无歧义"]
                : ["Aligned with \(tone.localizedTitle(localeCode: localeCode)) register", "Clear commitments & deadlines"]
        }
    }
}
