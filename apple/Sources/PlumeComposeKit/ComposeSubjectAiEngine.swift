import Foundation
import PlumeModels

/// Pure-Swift local subject auditor, Fact-Lock parity verifier, structured prompt builder,
/// lenient JSON parser, and deterministic `--demo` candidate studio for Compose Subject Lines.
public enum ComposeSubjectAiEngine: Sendable {
    private static let allowedUpperAcronyms: Set<String> = [
        "Q1", "Q2", "Q3", "Q4", "MSA", "NDA", "SLA", "API", "KPI", "ROI",
        "USD", "EUR", "RMB", "CNY", "JPY", "GBP", "OKR", "FAQ", "ASAP",
        "FYI", "EOD", "COB", "PDF", "AI", "UI", "UX", "PO", "ID", "PR",
        "HR", "CEO", "CTO", "CFO", "COO", "VP", "CC", "BCC", "FY25", "FY26",
        "FY27", "RFQ", "RFP", "SOP", "B2B", "SaaS", "AWS", "GCP", "SSO"
    ]

    private static let spamTriggerPhrases: [String] = [
        "act now", "free money", "100% free", "click here", "limited time offer",
        "no obligation", "risk-free", "risk free", "guaranteed winner", "urgent!!!",
        "wire transfer now", "make money fast", "buy now", "order today",
        "立即领取", "免费赠送", "限时抢购", "稳赚不赔", "点击领取", "百分百免费"
    ]

    // MARK: - Local Subject Audit

    public static func auditSubject(_ subject: String, body: String, localeCode: String) -> ComposeSubjectAudit {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let charCount = trimmed.count
        let band = ComposeSubjectLengthBand.classify(charCount: charCount)
        let bodyFacts = extractKeyFacts(from: body)
        let spamTriggers = detectSpamTriggers(in: trimmed)
        var issues: [String] = []
        var score = 100

        if trimmed.isEmpty {
            issues.append(ComposeSubjectAiL10n.string("subj_ai.issue.empty", localeCode: localeCode))
            score -= 55
        } else {
            if band == .acceptable {
                issues.append(ComposeSubjectAiL10n.format("subj_ai.issue.acceptable_fmt", localeCode: localeCode, Int64(charCount)))
                score -= 8
            } else if band == .truncated {
                issues.append(ComposeSubjectAiL10n.format("subj_ai.issue.truncated_fmt", localeCode: localeCode, Int64(charCount)))
                score -= 22
            }
            if hasExcessiveAllCaps(trimmed) {
                issues.append(ComposeSubjectAiL10n.string("subj_ai.issue.all_caps", localeCode: localeCode))
                score -= 18
            }
            if hasExcessivePunctuation(trimmed) {
                issues.append(ComposeSubjectAiL10n.string("subj_ai.issue.punctuation", localeCode: localeCode))
                score -= 15
            }
            for trigger in spamTriggers {
                issues.append(ComposeSubjectAiL10n.format("subj_ai.issue.spam_fmt", localeCode: localeCode, trigger))
                score -= 16
            }
            if !bodyFacts.isEmpty {
                let lowered = trimmed.lowercased()
                let hasAnyFact = bodyFacts.contains { lowered.contains($0.lowercased()) }
                let hasKeyIdOrMoney = bodyFacts.contains {
                    $0.contains("-") || $0.hasPrefix("#") || $0.hasPrefix("$") || $0.hasPrefix("¥") || $0.hasPrefix("€")
                }
                if hasKeyIdOrMoney && !hasAnyFact {
                    issues.append(ComposeSubjectAiL10n.string("subj_ai.issue.missing_body_id", localeCode: localeCode))
                    score -= 6
                }
            }
        }
        return ComposeSubjectAudit(
            charCount: charCount, lengthBand: band, score: max(0, min(100, score)),
            issues: issues, bodyFacts: bodyFacts, spamTriggers: spamTriggers
        )
    }

    // MARK: - Fact-Lock & Spam / Glossary Checks

    public static func extractKeyFacts(from text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let patterns: [String] = [
            // Prefixed IDs and document numbers: INV-2048, PO-8831, MSA-2025, #1042
            #"\b[A-Z]{2,8}-\d{2,10}\b"#,
            #"#\d{2,8}\b"#,
            // Currencies and percentages
            #"[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?[kKmMbB]?"#,
            #"\b(?:USD|EUR|RMB|CNY|JPY|GBP)\s?\d[\d,]*(?:\.\d+)?[kKmMbB]?\b"#,
            #"\b\d+(?:\.\d+)?%"#,
            // Dates (ISO, slash, English month+day, Chinese month+day)
            #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b"#,
            #"\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}(?:st|nd|rd|th)?\b"#,
            #"\d{1,2}月\d{1,2}[日号]"#,
            // Quarters / fiscal tags
            #"\bQ[1-4](?:\s?20\d{2})?\b"#,
        ]

        var collected: [String] = []
        var seenLower: Set<String> = []
        let nsText = trimmed as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let matches = regex.matches(in: trimmed, options: [], range: fullRange)
            for match in matches {
                let raw = nsText.substring(with: match.range)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { continue }
                let key = raw.lowercased()
                if !seenLower.contains(key) {
                    seenLower.insert(key)
                    collected.append(raw)
                }
                if collected.count >= 12 {
                    return collected
                }
            }
        }
        return collected
    }

    public static func verifyCandidateFacts(
        candidateSubject: String,
        body: String,
        currentSubject: String
    ) -> ComposeSubjectFactCheck {
        let sourceCorpus = "\(currentSubject)\n\(body)"
        let sourceFacts = extractKeyFacts(from: sourceCorpus)
        let candidateLower = candidateSubject.lowercased()

        var preserved: [String] = []
        var missing: [String] = []
        for fact in sourceFacts {
            if candidateLower.contains(fact.lowercased()) {
                preserved.append(fact)
            } else {
                missing.append(fact)
            }
        }

        let candidateFacts = extractKeyFacts(from: candidateSubject)
        let sourceLower = sourceCorpus.lowercased()
        let unverified = candidateFacts.filter { fact in
            let normalized = fact.lowercased()
            if sourceLower.contains(normalized) { return false }
            // Also check digits-only core so "$48,500" vs "48500" is not falsely flagged
            let digits = normalized.filter(\.isNumber)
            if digits.count >= 2 && sourceLower.filter({ $0.isNumber || !$0.isWhitespace }).contains(digits) {
                return false
            }
            return true
        }

        return ComposeSubjectFactCheck(
            preservedFacts: preserved,
            missingBodyFacts: Array(missing.prefix(4)),
            unverifiedNumbers: unverified
        )
    }

    public static func detectSpamTriggers(in subject: String) -> [String] {
        let lower = subject.lowercased()
        var found: [String] = []
        for phrase in spamTriggerPhrases where lower.contains(phrase) {
            found.append(phrase)
        }
        return found
    }

    public static func detectSpamFlags(in subject: String, localeCode: String) -> [String] {
        var flags: [String] = []
        if hasExcessiveAllCaps(subject) {
            flags.append(ComposeSubjectAiL10n.string("subj_ai.issue.all_caps", localeCode: localeCode))
        }
        if hasExcessivePunctuation(subject) {
            flags.append(ComposeSubjectAiL10n.string("subj_ai.issue.punctuation", localeCode: localeCode))
        }
        for phrase in detectSpamTriggers(in: subject) {
            flags.append(ComposeSubjectAiL10n.format("subj_ai.issue.spam_fmt", localeCode: localeCode, phrase))
        }
        return flags
    }

    public static func detectGlossaryHits(
        in subject: String,
        glossary: [TranslationGlossaryParam]
    ) -> [String] {
        guard !glossary.isEmpty else { return [] }
        let lower = subject.lowercased()
        var hits: [String] = []
        var seen: Set<String> = []

        for item in glossary {
            let expected = (!item.preserveOriginal ? (item.target ?? item.source) : item.source)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackSource = item.source.trimmingCharacters(in: .whitespacesAndNewlines)
            if !expected.isEmpty && lower.contains(expected.lowercased()) {
                let key = expected.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    hits.append(expected)
                }
            } else if !fallbackSource.isEmpty && lower.contains(fallbackSource.lowercased()) {
                let key = fallbackSource.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    hits.append(fallbackSource)
                }
            }
        }
        return hits
    }

    // MARK: - Language Detection & Prompt Builder

    public static func detectLanguageLabel(for text: String, fallbackLocale: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return TranslationTargetLanguage.from(code: fallbackLocale).nativeName
        }
        if let code = EmailTranslationHelper.detectSourceLanguageIdentifier(for: String(trimmed.prefix(1500))) {
            return TranslationTargetLanguage.from(code: code).nativeName
        }
        return TranslationTargetLanguage.from(code: fallbackLocale).nativeName
    }

    public static func recommendedTargetLanguage(
        currentSubject: String,
        body: String,
        recipientsSummary: String,
        suggestedTarget: TranslationTargetLanguage?,
        uiLocaleCode: String
    ) -> TranslationTargetLanguage {
        if let suggestedTarget {
            return suggestedTarget
        }
        let sample = "\(currentSubject)\n\(body)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !sample.isEmpty,
           let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: String(sample.prefix(1200))) {
            let detectedLang = TranslationTargetLanguage.from(code: detected)
            // When drafting in Simplified Chinese, cross-border emails most often optimize into English.
            if detectedLang == .zhHans {
                return .en
            }
            return detectedLang
        }
        return AppLanguage.from(code: uiLocaleCode) == .zhHans ? .en : .zhHans
    }

    public static func buildSystemPrompt(
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage?,
        nativeLanguage: TranslationTargetLanguage,
        glossary: [TranslationGlossaryParam]
    ) -> String {
        let dualDesc: String = if let secondaryLanguage {
            "For the 'bilingual_dual' strategy, format the subject as a clean dual-language line combining \(targetLanguage.nativeName) and \(secondaryLanguage.nativeName) separated by ' / ', e.g., '[Action] Q3 MSA Redline / 【需确认】Q3 协议修订'."
        } else {
            "For the 'bilingual_dual' strategy, include a scannable international prefix tag (e.g., [Action], [FYI], [Decision]) in \(targetLanguage.nativeName) optimized for multinational CC threads."
        }

        var glossaryBlock = ""
        if !glossary.isEmpty {
            let rules = glossary.prefix(12).map { item -> String in
                if item.preserveOriginal || (item.target ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return "- Keep '\(item.source)' exact and untranslated"
                }
                return "- Translate '\(item.source)' strictly as '\(item.target ?? item.source)'"
            }.joined(separator: "\n")
            glossaryBlock = "\nACTIVE GLOSSARY RULES (must be honored when relevant):\n\(rules)\n"
        }

        return """
        You are Plume Mail's Cross-Cultural Email Subject Strategist.
        Generate 4 distinct, realistic, high-open-rate email subject line candidates in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        \(dualDesc)
        \(glossaryBlock)
        STRICT RULES:
        1. Output ONLY valid JSON matching the schema below (no markdown fences, no commentary).
        2. Single-language subject variants ('executive', 'action_deadline', 'warm_collaborative') MUST target <= 52 characters for mobile preview safety.
        3. NEVER invent numbers, invoice IDs, currencies, percentages, or dates that are not present in the source email.
        4. Avoid ALL-CAPS shouting, repeated punctuation ('!!!', '???'), and spammy marketing clichés.
        5. Write 'back_translation' and 'cultural_note' in \(nativeLanguage.nativeName) (\(nativeLanguage.aiLanguageCode)) so the sender can verify exact nuance before applying.

        JSON SCHEMA:
        {
          "detected_body_language": "string",
          "candidates": [
            {
              "strategy": "executive | action_deadline | warm_collaborative | bilingual_dual",
              "subject": "string",
              "back_translation": "string",
              "cultural_note": "string"
            }
          ]
        }
        """
    }

    public static func buildUserPrompt(
        currentSubject: String,
        body: String,
        recipientsSummary: String,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage?,
        quickHints: Set<ComposeSubjectQuickHint>,
        customHint: String,
        audit: ComposeSubjectAudit
    ) -> String {
        let trimmedSubject = currentSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let clippedBody = String(body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2600))
        let hintLines = quickHints.map(\.promptDirective).sorted()
        let custom = customHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let dualText = secondaryLanguage.map { "Enabled (\(targetLanguage.nativeName) + \($0.nativeName))" } ?? "Disabled"
        let factsText = audit.bodyFacts.isEmpty ? "None detected" : audit.bodyFacts.joined(separator: ", ")

        return """
        CURRENT SUBJECT: \(trimmedSubject.isEmpty ? "(empty)" : trimmedSubject)
        RECIPIENTS CONTEXT: \(recipientsSummary.isEmpty ? "(not specified)" : recipientsSummary)
        TARGET LANGUAGE: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        DUAL-LANGUAGE MODE: \(dualText)
        EXTRACTED KEY FACTS (preserve accurately if referenced): \(factsText)
        QUICK REFINEMENT HINTS: \(hintLines.isEmpty ? "None" : hintLines.joined(separator: " | "))
        CUSTOM USER REFINEMENT: \(custom.isEmpty ? "None" : custom)

        EMAIL BODY:
        \(clippedBody.isEmpty ? "(No body yet; optimize from current subject or general professional follow-up context.)" : clippedBody)
        """
    }

    // MARK: - Lenient JSON Parser

    private struct RawAiSubjectPayload: Decodable {
        let detectedBodyLanguage: String?
        let candidates: [RawAiSubjectCandidate]?

        enum CodingKeys: String, CodingKey {
            case detectedBodyLanguage = "detected_body_language"
            case detectedBodyLanguageCamel = "detectedBodyLanguage"
            case candidates
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            detectedBodyLanguage = try c.decodeIfPresent(String.self, forKey: .detectedBodyLanguage)
                ?? c.decodeIfPresent(String.self, forKey: .detectedBodyLanguageCamel)
            candidates = try c.decodeIfPresent([RawAiSubjectCandidate].self, forKey: .candidates)
        }
    }

    private struct RawAiSubjectCandidate: Decodable {
        let strategy: String?
        let subject: String?
        let backTranslation: String?
        let culturalNote: String?

        enum CodingKeys: String, CodingKey {
            case strategy
            case subject
            case backTranslation = "back_translation"
            case backTranslationCamel = "backTranslation"
            case culturalNote = "cultural_note"
            case culturalNoteCamel = "culturalNote"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            strategy = try c.decodeIfPresent(String.self, forKey: .strategy)
            subject = try c.decodeIfPresent(String.self, forKey: .subject)
            backTranslation = try c.decodeIfPresent(String.self, forKey: .backTranslation)
                ?? c.decodeIfPresent(String.self, forKey: .backTranslationCamel)
            culturalNote = try c.decodeIfPresent(String.self, forKey: .culturalNote)
                ?? c.decodeIfPresent(String.self, forKey: .culturalNoteCamel)
        }
    }

    public static func parseAiResponse(
        _ rawText: String,
        body: String,
        currentSubject: String,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage?,
        glossary: [TranslationGlossaryParam],
        localeCode: String,
        elapsedMs: Int = 0
    ) -> ComposeSubjectAiReport {
        let audit = auditSubject(currentSubject, body: body, localeCode: localeCode)
        let fallbackReport = buildDemoReport(
            currentSubject: currentSubject,
            body: body,
            targetLanguage: targetLanguage,
            secondaryLanguage: secondaryLanguage,
            quickHints: [],
            customHint: "",
            glossary: glossary,
            localeCode: localeCode,
            isDemoFallback: false
        )

        let cleanedJson = extractJsonObject(from: rawText)
        guard let data = cleanedJson.data(using: .utf8),
              let payload = try? JSONDecoder().decode(RawAiSubjectPayload.self, from: data),
              let rawCandidates = payload.candidates,
              !rawCandidates.isEmpty else {
            return ComposeSubjectAiReport(
                detectedBodyLanguage: detectLanguageLabel(for: body, fallbackLocale: localeCode),
                targetLanguage: targetLanguage,
                dualSecondaryLanguage: secondaryLanguage,
                currentSubjectScore: audit.score,
                currentSubjectIssues: audit.issues,
                candidates: fallbackReport.candidates,
                isDemoFallback: true,
                elapsedMs: elapsedMs
            )
        }

        var parsedByStrategy: [ComposeSubjectStrategy: ComposeSubjectCandidate] = [:]
        for (index, item) in rawCandidates.enumerated() {
            let subj = (item.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !subj.isEmpty else { continue }
            let strategy = mapStrategy(item.strategy, index: index)
            if parsedByStrategy[strategy] != nil { continue }

            let backGloss = (item.backTranslation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let note = (item.culturalNote ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let factCheck = verifyCandidateFacts(candidateSubject: subj, body: body, currentSubject: currentSubject)
            let spamFlags = detectSpamFlags(in: subj, localeCode: localeCode)
            let glossaryHits = detectGlossaryHits(in: subj, glossary: glossary)

            parsedByStrategy[strategy] = ComposeSubjectCandidate(
                id: strategy.rawValue,
                strategy: strategy,
                subject: subj,
                backTranslation: backGloss.isEmpty ? subj : backGloss,
                culturalNote: note.isEmpty ? strategy.localizedSubtitle(localeCode: localeCode) : note,
                spamRiskFlags: spamFlags,
                factCheck: factCheck,
                glossaryHits: glossaryHits
            )
        }

        var orderedCandidates: [ComposeSubjectCandidate] = []
        for strategy in ComposeSubjectStrategy.allCases {
            if let parsed = parsedByStrategy[strategy] {
                orderedCandidates.append(parsed)
            } else if let fallback = fallbackReport.candidates.first(where: { $0.strategy == strategy }) {
                orderedCandidates.append(fallback)
            }
        }

        let detectedLang = (payload.detectedBodyLanguage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedLang = detectedLang.isEmpty
            ? detectLanguageLabel(for: body, fallbackLocale: localeCode)
            : detectedLang

        return ComposeSubjectAiReport(
            detectedBodyLanguage: resolvedLang,
            targetLanguage: targetLanguage,
            dualSecondaryLanguage: secondaryLanguage,
            currentSubjectScore: audit.score,
            currentSubjectIssues: audit.issues,
            candidates: orderedCandidates,
            isDemoFallback: false,
            elapsedMs: elapsedMs
        )
    }

    // MARK: - Deterministic Demo Sample & Fallback Candidates

    public static func sampleDemoDraft(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "关于 Q3 协议和发票 INV-2048 付款时间的紧急确认！！！",
                body: """
                Hi Alex & Tokyo team,

                附件是更新后的 Q3 MSA 协议修订版，以及对应的发票 INV-2048（金额 $48,500）。
                为了不影响下周上线排期，麻烦在 Oct 18（本周五 17:00）前确认条款并反馈是否可按期安排首笔款项。

                如有需要法务补充说明的地方，请随时告诉我。
                """
            )
        }
        return (
            subject: "URGENT: Need quick confirmation on Q3 MSA and INV-2048 payment!!",
            body: """
            Hi Lin & Tokyo Team,

            Please find the updated Q3 MSA redline along with invoice INV-2048 ($48,500).
            To keep next week's rollout on schedule, could you confirm sign-off and payment timing by Oct 18 (5:00 PM)?

            Let me know if your legal team needs any clarification.
            """
        )
    }

    public static func buildDemoReport(
        currentSubject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage?,
        quickHints: Set<ComposeSubjectQuickHint>,
        customHint: String,
        glossary: [TranslationGlossaryParam],
        localeCode: String,
        isDemoFallback: Bool = true
    ) -> ComposeSubjectAiReport {
        let audit = auditSubject(currentSubject, body: body, localeCode: localeCode)
        let facts = audit.bodyFacts
        let primaryFact = facts.first(where: { $0.contains("-") || $0.hasPrefix("#") || $0.hasPrefix("Q") }) ?? facts.first
        let dateFact = facts.first(where: { token in
            token.contains("月") || token.contains("/") || token.contains("-") && token.count >= 8
                || token.range(of: #"(?i)\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)"#, options: .regularExpression) != nil
        })
        let topicBase = deriveCompactTopic(from: currentSubject, body: body, targetLanguage: targetLanguage)
        let isZhUi = AppLanguage.from(code: localeCode) == .zhHans
        let isShorter = quickHints.contains(.shorterMobile)
        let isDeadline = quickHints.contains(.highlightDeadline)
        let isSofter = quickHints.contains(.softerTone)
        let isExecCc = quickHints.contains(.executiveCc)

        let secondary = secondaryLanguage ?? (targetLanguage == .zhHans ? .en : .zhHans)

        let rawItems: [(ComposeSubjectStrategy, String, String, String)] = ComposeSubjectStrategy.allCases.map { strategy in
            let generated = synthesizeDemoSubject(
                strategy: strategy,
                topic: topicBase,
                primaryFact: primaryFact,
                dateFact: dateFact,
                targetLanguage: targetLanguage,
                secondaryLanguage: secondaryLanguage != nil ? secondary : nil,
                isShorter: isShorter,
                isDeadline: isDeadline,
                isSofter: isSofter,
                isExecCc: isExecCc,
                customHint: customHint
            )
            let backGloss = synthesizeDemoBackGloss(
                strategy: strategy,
                subject: generated,
                primaryFact: primaryFact,
                dateFact: dateFact,
                isZhUi: isZhUi
            )
            let note = synthesizeDemoCulturalNote(
                strategy: strategy,
                targetLanguage: targetLanguage,
                isDual: secondaryLanguage != nil,
                isZhUi: isZhUi
            )
            return (strategy, generated, backGloss, note)
        }

        let candidates = rawItems.map { strategy, subj, backGloss, note in
            let factCheck = verifyCandidateFacts(candidateSubject: subj, body: body, currentSubject: currentSubject)
            let spamFlags = detectSpamFlags(in: subj, localeCode: localeCode)
            let glossaryHits = detectGlossaryHits(in: subj, glossary: glossary)
            return ComposeSubjectCandidate(
                id: strategy.rawValue,
                strategy: strategy,
                subject: subj,
                backTranslation: backGloss,
                culturalNote: note,
                spamRiskFlags: spamFlags,
                factCheck: factCheck,
                glossaryHits: glossaryHits
            )
        }

        return ComposeSubjectAiReport(
            detectedBodyLanguage: detectLanguageLabel(for: body.isEmpty ? currentSubject : body, fallbackLocale: localeCode),
            targetLanguage: targetLanguage,
            dualSecondaryLanguage: secondaryLanguage,
            currentSubjectScore: audit.score,
            currentSubjectIssues: audit.issues,
            candidates: candidates,
            isDemoFallback: isDemoFallback,
            elapsedMs: 0
        )
    }

    // MARK: - Private Helpers

    private static func hasExcessiveAllCaps(_ text: String) -> Bool {
        let words = text.split { $0.isWhitespace || $0.isPunctuation }
        var capsWords = 0, totalLetters = 0, upperLetters = 0
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            totalLetters += 1
            if CharacterSet.uppercaseLetters.contains(scalar) { upperLetters += 1 }
        }
        if totalLetters >= 8 && Double(upperLetters) / Double(totalLetters) >= 0.72 { return true }
        for word in words {
            let s = String(word)
            guard s.count >= 4, !allowedUpperAcronyms.contains(s.uppercased()) else { continue }
            let letters = s.filter(\.isLetter)
            if letters.count >= 4 && letters.allSatisfy(\.isUppercase) { capsWords += 1 }
        }
        return capsWords >= 2
    }

    private static func hasExcessivePunctuation(_ text: String) -> Bool {
        if text.contains("!!") || text.contains("??") || text.contains("！？") || text.contains("？！") || text.contains("！！") {
            return true
        }
        return text.filter { $0 == "!" || $0 == "！" }.count >= 2
    }

    private static func extractJsonObject(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines)
            let dropEnd = lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true ? 1 : 0
            text = lines.dropFirst().dropLast(dropEnd).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end {
            return String(text[start...end])
        }
        return text
    }

    private static func mapStrategy(_ raw: String?, index: Int) -> ComposeSubjectStrategy {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "-", with: "_")
        if norm.contains("exec") { return .executive }
        if norm.contains("action") || norm.contains("dead") { return .actionDeadline }
        if norm.contains("warm") || norm.contains("collab") || norm.contains("polite") { return .warmCollaborative }
        if norm.contains("bilingual") || norm.contains("dual") { return .bilingualDual }
        let all = ComposeSubjectStrategy.allCases
        return all[min(index, all.count - 1)]
    }

    private static func deriveCompactTopic(from subject: String, body: String, targetLanguage: TranslationTargetLanguage) -> String {
        let trimmedSubj = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSubj.localizedCaseInsensitiveContains("MSA") || body.localizedCaseInsensitiveContains("MSA") {
            return switch targetLanguage {
            case .zhHans: "Q3 MSA 协议及 INV-2048"
            case .ja: "Q3 MSA契約・INV-2048"
            case .de: "Q3 MSA & INV-2048"
            case .fr: "MSA Q3 & INV-2048"
            case .ko: "Q3 MSA 계약 및 INV-2048"
            case .es: "MSA Q3 e INV-2048"
            case .en: "Q3 MSA & INV-2048"
            }
        }
        if !trimmedSubj.isEmpty {
            let cleaned = trimmedSubj
                .replacingOccurrences(of: "URGENT:", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "!", with: "")
                .replacingOccurrences(of: "！", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { return String(cleaned.prefix(28)) }
        }
        return switch targetLanguage {
        case .zhHans: "项目进度与确认"
        case .ja: "進行状況のご確認"
        case .de: "Projekt-Update"
        case .fr: "Suivi du projet"
        case .ko: "프로젝트 진행 확인"
        case .es: "Seguimiento del proyecto"
        case .en: "Project Alignment"
        }
    }

    private static func synthesizeDemoSubject(
        strategy: ComposeSubjectStrategy, topic: String, primaryFact: String?, dateFact: String?,
        targetLanguage: TranslationTargetLanguage, secondaryLanguage: TranslationTargetLanguage?,
        isShorter: Bool, isDeadline: Bool, isSofter: Bool, isExecCc: Bool, customHint: String
    ) -> String {
        let factTag = primaryFact.map { topic.contains($0) ? "" : " (\($0))" } ?? ""
        let dueSuffix = (isDeadline || dateFact != nil) ? (dateFact.map { " · \($0)" } ?? "") : ""
        let customSnippet = customHint.trimmingCharacters(in: .whitespacesAndNewlines)

        switch strategy {
        case .executive:
            let base: String = switch targetLanguage {
            case .zhHans: isExecCc ? "【决策】\(topic)\(factTag)" : "\(topic)\(factTag) 确认"
            case .ja: "【要確認】\(topic)\(factTag)"
            case .de: "Freigabe: \(topic)\(factTag)"
            case .fr: "Validation : \(topic)\(factTag)"
            case .ko: "[확인] \(topic)\(factTag)"
            case .es: "Aprobación: \(topic)\(factTag)"
            case .en: isExecCc ? "Decision: \(topic)\(factTag)" : "\(topic)\(factTag) Sign-off"
            }
            return isShorter ? String(base.prefix(38)) : base
        case .actionDeadline:
            let base: String = switch targetLanguage {
            case .zhHans: "[需回复] \(topic)\(factTag)\(dueSuffix)"
            case .ja: "【\(dateFact ?? "期限")迄】\(topic)\(factTag) ご確認"
            case .de: "Aktion bis \(dateFact ?? "Frist"): \(topic)\(factTag)"
            case .fr: "Action requise\(dueSuffix) : \(topic)\(factTag)"
            case .ko: "[회신 요청] \(topic)\(factTag)\(dueSuffix)"
            case .es: "Acción requerida\(dueSuffix): \(topic)\(factTag)"
            case .en: "[Action] \(topic)\(factTag)\(dueSuffix)"
            }
            return isShorter ? String(base.prefix(42)) : base
        case .warmCollaborative:
            let base: String = switch targetLanguage {
            case .zhHans: isSofter ? "请协助确认：\(topic)\(factTag)" : "同步与确认：\(topic)\(factTag)\(dueSuffix)"
            case .ja: "\(topic)\(factTag) ご確認のお願い"
            case .de: "Kurze Abstimmung zu \(topic)\(factTag)"
            case .fr: "Point rapide sur \(topic)\(factTag)"
            case .ko: "\(topic)\(factTag) 검토 부탁드립니다"
            case .es: "Consulta breve sobre \(topic)\(factTag)"
            case .en: isSofter ? "Quick check-in: \(topic)\(factTag)" : "Alignment on \(topic)\(factTag)\(dueSuffix)"
            }
            return isShorter ? String(base.prefix(42)) : base
        case .bilingualDual:
            let primaryLine: String = switch targetLanguage {
            case .zhHans: "【需确认】\(topic)\(dueSuffix)"
            case .ja: "【要確認】\(topic)\(dueSuffix)"
            case .de: "[Aktion] \(topic)\(dueSuffix)"
            case .fr: "[Action] \(topic)\(dueSuffix)"
            case .ko: "[확인] \(topic)\(dueSuffix)"
            case .es: "[Acción] \(topic)\(dueSuffix)"
            case .en: "[Action] \(topic)\(dueSuffix)"
            }
            if let secondary = secondaryLanguage {
                let secondaryLine: String = switch secondary {
                case .zhHans: "【需确认】\(primaryFact ?? "协议与付款")\(dueSuffix)"
                case .ja: "【ご確認】\(primaryFact ?? "契約・お支払い")\(dueSuffix)"
                case .de: "[Freigabe] \(primaryFact ?? "Abstimmung")"
                case .fr: "[Validation] \(primaryFact ?? "Suivi")"
                case .ko: "[확인 요청] \(primaryFact ?? "일정 확인")"
                case .es: "[Revisión] \(primaryFact ?? "Seguimiento")"
                case .en: "[Action] \(primaryFact ?? "Sign-off")\(dueSuffix)"
                }
                return "\(primaryLine) / \(secondaryLine)"
            }
            return (!customSnippet.isEmpty && customSnippet.count <= 16) ? "\(primaryLine) · \(customSnippet)" : primaryLine
        }
    }

    private static func synthesizeDemoBackGloss(
        strategy: ComposeSubjectStrategy, subject: String, primaryFact: String?, dateFact: String?, isZhUi: Bool
    ) -> String {
        let factDesc = primaryFact ?? (isZhUi ? "核心事项" : "key item")
        let dueDesc = dateFact.map { isZhUi ? "（截止 \($0)）" : " (by \($0))" } ?? ""
        if isZhUi {
            return switch strategy {
            case .executive: "决策/签核确认：\(factDesc) — 紧凑直给，适合高管收件箱首屏浏览。"
            case .actionDeadline: "明确行动请求：请\(dueDesc)确认 \(factDesc) 的签署与付款安排。"
            case .warmCollaborative: "温和协同跟进：方便时请帮忙核对 \(factDesc)\(dueDesc)，保持合作氛围。"
            case .bilingualDual: "双语对照主题：\(subject) — 兼顾中外双方收件人快速检索。"
            }
        }
        return switch strategy {
        case .executive: "Executive sign-off on \(factDesc) — crisp bottom-line framing for leadership skim."
        case .actionDeadline: "Clear action ask for \(factDesc)\(dueDesc) with upfront timeline."
        case .warmCollaborative: "Polite partner alignment on \(factDesc)\(dueDesc) without sounding pushy."
        case .bilingualDual: "Dual-language header (\(subject)) so both regional teams scan at a glance."
        }
    }

    private static func synthesizeDemoCulturalNote(
        strategy: ComposeSubjectStrategy, targetLanguage: TranslationTargetLanguage, isDual: Bool, isZhUi: Bool
    ) -> String {
        if isZhUi {
            return switch strategy {
            case .executive: "去掉感叹号与情绪词，符合 \(targetLanguage.nativeName) 商务收件箱的简洁决策习惯。"
            case .actionDeadline: "用方括号标签前置行动期望，在 \(targetLanguage.nativeName) 职场中能显著提升按期回复率。"
            case .warmCollaborative: "避免命令式 URGENT，改用协作型措辞，对外部合作方及跨文化团队更得体。"
            case .bilingualDual: isDual ? "保留统一编号并列双语，抄送多地区干系人时无需逐人切换理解成本。" : "采用国际通用的状态前缀标签，兼顾简洁长度与跨团队可读性。"
            }
        }
        return switch strategy {
        case .executive: "Strips urgency clichés for clean executive scannability in \(targetLanguage.nativeName)."
        case .actionDeadline: "Bracketed action + upfront timing boosts timely responses in \(targetLanguage.nativeName) business threads."
        case .warmCollaborative: "Replaces abrupt 'URGENT' framing with respectful partner tone suited for external stakeholders."
        case .bilingualDual: isDual ? "Pairs both languages with shared reference IDs so mixed multinational CC lists stay aligned." : "Uses an international bracket tag to clarify intent while staying compact."
        }
    }
}
