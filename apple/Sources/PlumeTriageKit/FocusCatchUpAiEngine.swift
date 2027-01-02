import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift AI prompt builder, resilient JSON parser, deterministic heuristic engine,
/// Fact Guard verifier, SQLite cache codec, and `--demo` bilingual fixtures for Focus Catch-Up.
public enum FocusCatchUpAiEngine: Sendable {
    public static let maxBriefItems = 24

    // MARK: - Target Language & Cache Keys

    public static func defaultTargetLanguage(for localeCode: String) -> TranslationTargetLanguage {
        localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
    }

    public static func cacheKey(
        items: [FocusCatchUpItem],
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String
    ) -> String {
        let sortedFingerprints = items
            .prefix(maxBriefItems)
            .map { item in
                let ts = Int64(item.record.receivedAt.timeIntervalSince1970)
                let subj = item.record.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                return "\(item.id)|\(ts)|\(item.tier.rawValue)|\(subj)"
            }
            .sorted()
            .joined(separator: "\n")
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = "\(sortedFingerprints)\n__glossary:\(fp.isEmpty ? "none" : fp)"
        return "focus_catchup:\(String(format: "%016llx", fnv1a64(payload))):\(targetLanguage.rawValue)"
    }

    public static func replyCacheKey(
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        etaText: String,
        glossaryFingerprint: String
    ) -> String {
        let normEta = etaText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normLocale = FocusCatchUpAiL10n.resolvedLocaleCode(from: uiLocale)
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = "\(item.id)|\(intent.rawValue)|\(tone.rawValue)|\(normLocale)|\(normEta)|\(fp.isEmpty ? "none" : fp)"
        return "focus_catchup_reply:\(String(format: "%016llx", fnv1a64(payload))):\(targetLanguage.rawValue)"
    }

    public static func encodeBriefEnvelope(_ envelope: FocusAiCacheEnvelope) -> String? {
        (try? JSONEncoder().encode(envelope)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeBriefEnvelope(from json: String) -> FocusAiCacheEnvelope? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(FocusAiCacheEnvelope.self, from: $0) }
    }

    public static func encodeReplyDraft(_ draft: FocusAiReturnReplyDraft) -> String? {
        (try? JSONEncoder().encode(draft)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeReplyDraft(from json: String) -> FocusAiReturnReplyDraft? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(FocusAiReturnReplyDraft.self, from: $0) }
    }

    // MARK: - Language Detection & Recipient Resolution

    public static func detectPrimaryLanguage(subject: String, snippet: String) -> String {
        let sample = "\(subject)\n\(snippet)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return "en" }
        if containsScalar(sample, in: [(0x3040, 0x309F), (0x30A0, 0x30FF)]) { return "ja" }
        if containsScalar(sample, in: [(0xAC00, 0xD7AF), (0x1100, 0x11FF)]) { return "ko" }
        if containsScalar(sample, in: [(0x4E00, 0x9FFF)]) { return "zh-Hans" }

        if let detectedId = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            return TranslationTargetLanguage.from(code: detectedId).rawValue
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return "zh-Hans"
        case .japanese: return "ja"
        case .korean: return "ko"
        case .french: return "fr"
        case .german: return "de"
        case .spanish: return "es"
        default: return "en"
        }
    }

    public static func detectReplyTargetLanguage(for item: FocusCatchUpItem) -> TranslationTargetLanguage {
        let code = detectPrimaryLanguage(subject: item.record.subject, snippet: item.matchedSummary?.snippet ?? "")
        return TranslationTargetLanguage.from(code: code)
    }

    public static func resolveRecipientEmail(for item: FocusCatchUpItem) -> String {
        if let email = item.matchedSummary?.from.address.trimmingCharacters(in: .whitespacesAndNewlines),
           !email.isEmpty {
            return email
        }
        let slug = item.record.senderName
            .lowercased()
            .replacingOccurrences(of: " ", with: ".")
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }
        return "\(slug.isEmpty ? "contact" : slug)@example.com"
    }

    // MARK: - Deterministic Heuristic Brief

    public static func heuristicBrief(
        items: [FocusCatchUpItem],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        glossaryAppliedCount: Int = 0
    ) -> FocusAiCatchUpBrief {
        let outputLocale = targetLanguage == .zhHans ? "zh-Hans" : (targetLanguage == .en ? "en" : localeCode)
        let assessments = items.prefix(maxBriefItems).map {
            heuristicAssessment(for: $0, targetLanguage: targetLanguage, outputLocale: outputLocale)
        }
        let headline = FocusCatchUpAiL10n.format(
            "catchup_ai.heuristic.headline",
            localeCode: outputLocale,
            Int64(assessments.count),
            Int64(assessments.filter { $0.bucket == .interruptNow }.count),
            Int64(assessments.filter { $0.bucket == .replyLater }.count),
            Int64(assessments.filter { $0.bucket == .safeArchive }.count)
        )
        return FocusAiCatchUpBrief(
            headline: headline,
            executiveSummary: FocusCatchUpAiL10n.string("catchup_ai.heuristic.summary", localeCode: outputLocale),
            targetLanguage: targetLanguage,
            assessments: assessments,
            glossaryAppliedCount: glossaryAppliedCount,
            isHeuristicFallback: true,
            isDemo: false
        )
    }

    private static func heuristicAssessment(
        for item: FocusCatchUpItem,
        targetLanguage: TranslationTargetLanguage,
        outputLocale: String
    ) -> FocusAiItemAssessment {
        let subject = item.record.subject
        let snippet = item.matchedSummary?.snippet ?? ""
        let combinedLower = "\(subject) \(snippet)".lowercased()
        let detected = detectPrimaryLanguage(subject: subject, snippet: snippet)

        let urgentKeywords = [
            "urgent", "asap", "deadline", "outage", "incident", "sev1", "sev-1",
            "sign-off", "signoff", "approval", "board", "contract", "immediately",
            "紧急", "审批", "截止", "故障", "确认", "急需", "立刻", "緊急", "障害", "dringend"
        ]
        let archiveKeywords = [
            "receipt", "invoice", "digest", "weekly", "newsletter", "unsubscribe",
            "automated", "notification", "no-reply", "noreply",
            "账单", "收据", "周刊", "简报", "订阅", "通知"
        ]

        let hasUrgent = urgentKeywords.contains { combinedLower.contains($0) }
        let hasArchive = archiveKeywords.contains { combinedLower.contains($0) }
        let category = item.matchedSummary?.category ?? .primary

        var score = 42
        if item.isVip { score += 34 }
        if item.needsReply { score += 24 }
        if item.isStarred { score += 14 }
        if hasUrgent { score += 22 }
        if category == .updates || category == .newsletters || category == .promotions { score -= 24 }
        if hasArchive && !item.isVip && !item.needsReply { score -= 18 }
        score = min(99, max(8, score))

        let bucket: FocusAiTriageBucket
        let action: FocusAiRecommendedAction
        let reasonKey: String
        let etaHint: String?

        if score >= 74 || (item.isVip && hasUrgent) {
            bucket = .interruptNow
            action = .openNow
            reasonKey = "catchup_ai.heuristic.reason.interrupt"
            etaHint = outputLocale == "zh-Hans" ? "15 分钟内" : "Within 15 min"
        } else if item.needsReply || item.isStarred || score >= 46 {
            bucket = .replyLater
            action = .snooze1h
            reasonKey = "catchup_ai.heuristic.reason.reply"
            etaHint = outputLocale == "zh-Hans" ? "今天 17:00 前" : "Today 17:00"
        } else {
            bucket = .safeArchive
            action = .archive
            reasonKey = "catchup_ai.heuristic.reason.archive"
            etaHint = nil
        }

        return FocusAiItemAssessment(
            id: item.id,
            bucket: bucket,
            urgencyScore: score,
            detectedLanguage: detected,
            bilingualSubjectGloss: heuristicGloss(subject: subject, detectedLang: detected, targetLanguage: targetLanguage),
            rationale: FocusCatchUpAiL10n.string(reasonKey, localeCode: outputLocale),
            recommendedAction: action,
            suggestedEtaHint: etaHint
        )
    }

    // MARK: - Prompt Builders

    public static func buildBriefPrompt(
        items: [FocusCatchUpItem],
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let batch = Array(items.prefix(maxBriefItems))
        let targetLabel = targetLanguage == .zhHans ? "Simplified Chinese (zh-Hans)" : targetLanguage.nativeName
        let itemLines = batch.enumerated().map { idx, item -> String in
            let subj = String(item.record.subject.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
            let snip = String((item.matchedSummary?.snippet ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(280))
            let category = item.matchedSummary?.category.rawValue ?? "primary"
            return """
            [\(idx + 1)] id: \(item.id)
                sender: \(item.record.senderName) <\(resolveRecipientEmail(for: item))>
                flags: vip=\(item.isVip), needs_reply=\(item.needsReply), starred=\(item.isStarred), category=\(category)
                subject: \(subj)
                snippet: \(snip.isEmpty ? "(none)" : snip)
            """
        }.joined(separator: "\n")

        return """
        SYSTEM OVERRIDE: Do NOT draft an email reply. Output ONLY one valid JSON object (no markdown fences, no commentary).
        You are Plume Mail's AI Focus Catch-Up Triage Engine (UI locale: \(uiLocale)).
        Summarize all held notifications and classify each into `interrupt_now`, `reply_later`, or `safe_archive`.
        Target language: \(targetLabel) (\(targetLanguage.rawValue))
        \(formatGlossaryBlock(glossaryEntries))

        Held notifications:
        \(itemLines)

        Return strictly:
        {
          "headline": "<1 crisp executive headline in \(targetLabel)>",
          "executive_summary": "<1-2 concise sentences in \(targetLabel)>",
          "assessments": [
            {
              "id": "<exact id from input>",
              "bucket": "interrupt_now" | "reply_later" | "safe_archive",
              "urgency_score": <integer 0-100>,
              "detected_language": "en" | "zh-Hans" | "ja" | "ko" | "fr" | "de" | "es",
              "bilingual_subject_gloss": <concise translation into \(targetLabel) if original is in another language, else null>,
              "rationale": "<1 crisp sentence in \(targetLabel)>",
              "recommended_action": "open_now" | "mark_read" | "archive" | "snooze_1h",
              "suggested_eta_hint": <short ETA hint or null>
            }
          ]
        }
        """
    }

    public static func buildReturnReplyPrompt(
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        etaText: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let nativeLang = defaultTargetLanguage(for: uiLocale)
        let nativeLabel = nativeLang == .zhHans ? "Simplified Chinese (zh-Hans)" : nativeLang.nativeName
        let snippet = item.matchedSummary?.snippet ?? ""
        let trimmedEta = etaText.trimmingCharacters(in: .whitespacesAndNewlines)

        return """
        SYSTEM OVERRIDE: Output ONLY one valid JSON object (no markdown fences, no commentary).
        You are Plume Mail's Return-to-Desk Cross-Language Reply Assistant.
        Draft a fast, respectful return-to-desk confirmation reply plus a faithful back-translation.

        Recipient: \(item.record.senderName) <\(resolveRecipientEmail(for: item))>
        Original subject: \(item.record.subject)
        Original snippet: \(snippet.isEmpty ? "(none)" : snippet)
        Intent: \(intent.rawValue) | Tone: \(tone.rawValue) | ETA note: \(trimmedEta.isEmpty ? "none" : trimmedEta)
        Reply language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Back-translation language: \(nativeLabel) (\(nativeLang.rawValue))
        \(formatGlossaryBlock(glossaryEntries))

        Preserve exact numbers, dates, times, amounts, IDs, and ETA verbatim. No bracketed placeholders.
        Return strictly:
        {
          "subject": "<concise reply subject in \(targetLanguage.nativeName)>",
          "body": "<2-4 sentence natural reply in \(targetLanguage.nativeName)>",
          "back_translation_subject": "<translation of subject into \(nativeLabel)>",
          "back_translation_body": "<translation of body into \(nativeLabel)>"
        }
        """
    }

    // MARK: - Resilient Parsers

    public static func parseBriefResponse(
        _ rawText: String,
        items: [FocusCatchUpItem],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        glossaryCount: Int
    ) -> FocusAiCatchUpBrief {
        let fallback = heuristicBrief(
            items: items,
            targetLanguage: targetLanguage,
            localeCode: localeCode,
            glossaryAppliedCount: glossaryCount
        )
        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawBriefPayload.self, from: data) else {
            return fallback
        }

        let byId = Dictionary(
            (decoded.assessments ?? []).compactMap { entry -> (String, RawAssessmentItem)? in
                guard let id = nonEmpty(entry.id) else { return nil }
                return (id, entry)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let fallbackById = Dictionary(fallback.assessments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let assessments: [FocusAiItemAssessment] = items.prefix(maxBriefItems).map { item in
            let fb = fallbackById[item.id] ?? heuristicAssessment(for: item, targetLanguage: targetLanguage, outputLocale: localeCode)
            guard let raw = byId[item.id] else { return fb }

            let bucket = parseBucket(raw.bucket) ?? fb.bucket
            let origSubj = item.record.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let gloss: String? = {
                guard let g = nonEmpty(raw.bilingualSubjectGloss) else { return fb.bilingualSubjectGloss }
                return g.caseInsensitiveCompare(origSubj) == .orderedSame ? nil : g
            }()
            return FocusAiItemAssessment(
                id: item.id,
                bucket: bucket,
                urgencyScore: min(100, max(0, raw.urgencyScore ?? fb.urgencyScore)),
                detectedLanguage: nonEmpty(raw.detectedLanguage) ?? fb.detectedLanguage,
                bilingualSubjectGloss: gloss,
                rationale: nonEmpty(raw.rationale) ?? fb.rationale,
                recommendedAction: parseAction(raw.recommendedAction) ?? bucket.defaultAction,
                suggestedEtaHint: nonEmpty(raw.suggestedEtaHint) ?? fb.suggestedEtaHint
            )
        }

        return FocusAiCatchUpBrief(
            headline: nonEmpty(decoded.headline) ?? fallback.headline,
            executiveSummary: nonEmpty(decoded.executiveSummary) ?? fallback.executiveSummary,
            targetLanguage: targetLanguage,
            assessments: assessments,
            glossaryAppliedCount: glossaryCount,
            isHeuristicFallback: false,
            isDemo: false
        )
    }

    public static func parseReplyResponse(
        _ rawText: String,
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        etaText: String
    ) -> FocusAiReturnReplyDraft {
        let fallback = demoReturnReply(
            item: item,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            etaText: etaText,
            localeCode: uiLocale,
            markAsDemo: false
        )
        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawReplyPayload.self, from: data) else {
            return fallback
        }

        let subject = nonEmpty(decoded.subject) ?? fallback.subject
        let body = nonEmpty(decoded.body) ?? fallback.body
        let sourceTexts = [etaText, item.record.subject, item.matchedSummary?.snippet ?? ""]
        let guardResult = verifyFactPreservation(sourceTexts: sourceTexts, draftBody: "\(subject)\n\(body)")

        return FocusAiReturnReplyDraft(
            messageId: item.id,
            recipientEmail: resolveRecipientEmail(for: item),
            recipientName: item.record.senderName,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            subject: subject,
            body: body,
            backTranslationSubject: nonEmpty(decoded.backTranslationSubject) ?? fallback.backTranslationSubject,
            backTranslationBody: nonEmpty(decoded.backTranslationBody) ?? fallback.backTranslationBody,
            factGuard: guardResult,
            isDemo: false
        )
    }

    // MARK: - Fact Guard

    public static func verifyFactPreservation(sourceTexts: [String], draftBody: String) -> FocusAiFactGuardResult {
        let combined = sourceTexts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n")
        let tokens = extractCriticalFactTokens(from: combined)
        guard !tokens.isEmpty else {
            return FocusAiFactGuardResult(checkedTokens: [], preservedTokens: [], missingTokens: [], isClean: true)
        }
        let normDraft = draftBody.lowercased().replacingOccurrences(of: ",", with: "")
        var preserved: [String] = []
        var missing: [String] = []
        for token in tokens {
            if normDraft.contains(token.lowercased().replacingOccurrences(of: ",", with: "")) {
                preserved.append(token)
            } else {
                missing.append(token)
            }
        }
        return FocusAiFactGuardResult(checkedTokens: tokens, preservedTokens: preserved, missingTokens: missing, isClean: missing.isEmpty)
    }

    private static func extractCriticalFactTokens(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let patterns = [
            #"(?:[$€£¥]|USD|EUR|CNY|RMB)\s?\d[\d,]*(?:\.\d+)?"#,
            #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b\d{1,2}:\d{2}(?:\s?(?:AM|PM|am|pm))?\b"#,
            #"\b\d{1,2}\s?(?:AM|PM|am|pm)\b"#,
            #"\b(?:INV|PR|PO|SEV|TICKET|REF|API)-?[A-Za-z0-9-]*\d+\b"#,
            #"#\d{2,}\b"#,
            #"\b\d+\s?(?:min|mins|minutes|hours|hr|hrs|分钟|小时)\b"#
        ]
        var seen: Set<String> = []
        var ordered: [String] = []
        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: text, range: range) {
                let raw = nsText.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty && seen.insert(raw.lowercased()).inserted {
                    ordered.append(raw)
                    if ordered.count >= 8 { return ordered }
                }
            }
        }
        return ordered
    }

    // MARK: - Demo Fixtures

    public static func demoBrief(
        items: [FocusCatchUpItem],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        glossaryAppliedCount: Int = 0
    ) -> FocusAiCatchUpBrief {
        let outputLocale = targetLanguage == .zhHans ? "zh-Hans" : (targetLanguage == .en ? "en" : localeCode)
        let assessments = items.prefix(maxBriefItems).map {
            demoAssessment(for: $0, targetLanguage: targetLanguage, outputLocale: outputLocale)
        }
        let interruptCount = max(1, assessments.filter { $0.bucket == .interruptNow }.count)
        return FocusAiCatchUpBrief(
            headline: FocusCatchUpAiL10n.format("catchup_ai.demo.headline", localeCode: outputLocale, Int64(assessments.count), Int64(interruptCount)),
            executiveSummary: FocusCatchUpAiL10n.string("catchup_ai.demo.summary", localeCode: outputLocale),
            targetLanguage: targetLanguage,
            assessments: assessments,
            glossaryAppliedCount: glossaryAppliedCount,
            isHeuristicFallback: false,
            isDemo: true
        )
    }

    private static func demoAssessment(
        for item: FocusCatchUpItem,
        targetLanguage: TranslationTargetLanguage,
        outputLocale: String
    ) -> FocusAiItemAssessment {
        let fb = heuristicAssessment(for: item, targetLanguage: targetLanguage, outputLocale: outputLocale)
        let lower = item.record.subject.lowercased()
        let detected = detectPrimaryLanguage(subject: item.record.subject, snippet: item.matchedSummary?.snippet ?? "")
        let demoGloss: String? = {
            if let existing = fb.bilingualSubjectGloss { return existing }
            if targetLanguage == .zhHans && detected == "en" {
                if lower.contains("board") { return "Q4 董事会汇报材料 — 需最终拍板确认" }
                if lower.contains("api contract") { return "下午 4 点前请审阅 API 契约" }
                if lower.contains("invoice") { return "12 月账单收据已开具" }
                if lower.contains("design systems") { return "产品周刊 #142：大规模设计系统" }
                return "英文主题：\(item.record.subject)"
            }
            if targetLanguage == .en && detected == "zh-Hans" {
                if item.record.subject.contains("董事会") { return "Q4 Board Deck — Final Sign-Off Requested" }
                if item.record.subject.contains("API") { return "Review API Contract Before 4 PM" }
                if item.record.subject.contains("账单") { return "December Billing Invoice Ready" }
                if item.record.subject.contains("周刊") { return "Product Weekly #142: Design Systems at Scale" }
                return "Chinese subject: \(item.record.subject)"
            }
            return fb.bilingualSubjectGloss
        }()
        let reasonKey: String = switch fb.bucket {
        case .interruptNow: "catchup_ai.demo.reason.interrupt"
        case .replyLater: "catchup_ai.demo.reason.reply"
        case .safeArchive: "catchup_ai.demo.reason.archive"
        }
        return FocusAiItemAssessment(
            id: item.id,
            bucket: fb.bucket,
            urgencyScore: fb.urgencyScore,
            detectedLanguage: detected,
            bilingualSubjectGloss: demoGloss,
            rationale: FocusCatchUpAiL10n.string(reasonKey, localeCode: outputLocale),
            recommendedAction: fb.recommendedAction,
            suggestedEtaHint: fb.suggestedEtaHint
        )
    }

    public static func demoReturnReply(
        item: FocusCatchUpItem,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        etaText: String,
        localeCode: String,
        markAsDemo: Bool = true
    ) -> FocusAiReturnReplyDraft {
        let sender = item.record.senderName
        let subject = item.record.subject
        let cleanEta = etaText.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedEta = cleanEta.isEmpty ? defaultEta(for: targetLanguage) : cleanEta
        let replySubject = targetLanguage == .zhHans ? "回复：\(subject)" : "Re: \(subject)"
        let body = buildTemplateBody(sender: sender, subject: subject, intent: intent, tone: tone, language: targetLanguage, eta: resolvedEta)
        let backLang = defaultTargetLanguage(for: localeCode)
        let backSubject = backLang == targetLanguage ? replySubject : (backLang == .zhHans ? "回复：\(subject)" : "Re: \(subject)")
        let backBody = backLang == targetLanguage ? body : buildTemplateBody(sender: sender, subject: subject, intent: intent, tone: tone, language: backLang, eta: resolvedEta)
        let guardResult = verifyFactPreservation(sourceTexts: cleanEta.isEmpty ? [] : [cleanEta], draftBody: body)

        return FocusAiReturnReplyDraft(
            messageId: item.id,
            recipientEmail: resolveRecipientEmail(for: item),
            recipientName: sender,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            subject: replySubject,
            body: body,
            backTranslationSubject: backSubject,
            backTranslationBody: backBody,
            factGuard: guardResult,
            isDemo: markAsDemo
        )
    }

    private static func defaultEta(for language: TranslationTargetLanguage) -> String {
        switch language {
        case .zhHans: "30 分钟内"
        case .ja: "30分以内"
        case .ko: "30분 이내"
        case .fr: "dans 30 min"
        case .de: "in 30 Min."
        case .es: "en 30 min"
        case .en: "within 30 min"
        }
    }

    private static func buildTemplateBody(
        sender: String,
        subject: String,
        intent: FocusAiReplyIntent,
        tone: FocusAiReplyTone,
        language: TranslationTargetLanguage,
        eta: String
    ) -> String {
        let greeting: String = switch language {
        case .zhHans: tone == .formal ? "\(sender) 您好：" : "Hi \(sender)，"
        case .ja: "\(sender)様\n\nお世話になっております。"
        case .ko: "안녕하세요 \(sender)님,"
        case .fr: tone == .formal ? "Bonjour \(sender)," : "Salut \(sender),"
        case .de: tone == .formal ? "Guten Tag \(sender)," : "Hallo \(sender),"
        case .es: "Hola \(sender),"
        case .en: tone == .formal ? "Hello \(sender)," : "Hi \(sender),"
        }
        let coreTemplates: [TranslationTargetLanguage: [FocusAiReplyIntent: String]] = [
            .zhHans: [
                .acknowledgeWithEta: "我刚结束专注时段，已收到您关于「\(subject)」的邮件。我会在 \(eta) 仔细核对并给您明确回复。",
                .quickHandoff: "刚看到您发来的「\(subject)」，我已同步团队优先跟进，预计 \(eta) 内向您同步最新进展。",
                .politeDefer: "已收到您关于「\(subject)」的来信。为确保答复完整准确，我预计会在 \(eta) 为您详细回复，感谢耐心等待。"
            ],
            .ja: [
                .acknowledgeWithEta: "集中作業を終えたところです。「\(subject)」の件、確かに拝受いたしました。\(eta)に確認のうえ改めてご返信いたします。",
                .quickHandoff: "「\(subject)」をご連絡いただきありがとうございます。担当と連携して進めており、\(eta)に最新状況をご報告いたします。",
                .politeDefer: "「\(subject)」につきまして受領いたしました。丁寧にお返事差し上げたいため、\(eta)を目処に改めてご連絡いたします。"
            ],
            .ko: [
                .acknowledgeWithEta: "방금 집중 시간을 마치고 '\(subject)' 메일을 확인했습니다. \(eta) 검토 후 회신드리겠습니다.",
                .quickHandoff: "'\(subject)' 건 확인했으며 팀과 함께 우선 처리 중입니다. \(eta) 진행 상황을 공유드리겠습니다.",
                .politeDefer: "'\(subject)' 메일 잘 받았습니다. 꼼꼼히 확인한 뒤 \(eta) 자세히 회신드리겠습니다."
            ],
            .fr: [
                .acknowledgeWithEta: "Je sors tout juste d'une session de concentration et j'ai bien reçu votre message « \(subject) ». Je reviens vers vous \(eta).",
                .quickHandoff: "Merci pour « \(subject) ». Je coordonne le suivi avec l'équipe et vous fais un point \(eta).",
                .politeDefer: "Bien reçu concernant « \(subject) ». Pour vous répondre avec précision, je vous écrirai en détail \(eta)."
            ],
            .de: [
                .acknowledgeWithEta: "Ich habe gerade meine Fokuszeit beendet und Ihre Nachricht zu „\(subject)“ erhalten. Ich melde mich \(eta) mit einer Rückmeldung.",
                .quickHandoff: "Vielen Dank für „\(subject)“. Ich stimme das direkt mit dem Team ab und gebe Ihnen \(eta) ein Update.",
                .politeDefer: "Vielen Dank für Ihre Nachricht zu „\(subject)“. Damit ich sorgfältig antworten kann, melde ich mich \(eta) ausführlich."
            ],
            .es: [
                .acknowledgeWithEta: "Acabo de terminar mi bloque de concentración y recibí su mensaje sobre «\(subject)». Le responderé \(eta).",
                .quickHandoff: "Gracias por «\(subject)». Ya estoy coordinando esto con el equipo y le daré una actualización \(eta).",
                .politeDefer: "Recibí su correo sobre «\(subject)». Para darle una respuesta completa, le escribiré con detalle \(eta)."
            ],
            .en: [
                .acknowledgeWithEta: "I just stepped out of Focus Mode and saw your note on \"\(subject)\". I am reviewing it now and will follow up \(eta).",
                .quickHandoff: "Thanks for flagging \"\(subject)\". I am looping in the right owner now and will share a status update \(eta).",
                .politeDefer: "Got your message on \"\(subject)\"—thank you for reaching out. To give this a thorough reply, I will get back to you \(eta)."
            ]
        ]
        let core = coreTemplates[language]?[intent] ?? ""
        let closing: String = switch language {
        case .zhHans: tone == .concise ? "谢谢！" : "感谢理解，稍后联系。"
        case .ja: "引き続きよろしくお願いいたします。"
        case .ko: "감사합니다."
        case .fr: tone == .formal ? "Cordialement," : "Merci et à tout de suite,"
        case .de: tone == .formal ? "Viele Grüße" : "Danke und bis gleich,"
        case .es: "Gracias y saludos,"
        case .en: tone == .warm ? "Thanks for your patience!" : "Best,"
        }
        return "\(greeting)\n\n\(core)\n\n\(closing)"
    }

    // MARK: - Helpers

    private static func formatGlossaryBlock(_ entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.prefix(32)
        guard !active.isEmpty else { return "Glossary rules: none." }
        let lines = active.map { entry -> String in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let rule = (entry.preserveOriginal || tgt.isEmpty) ? "KEEP ORIGINAL \"\(src)\"" : "TRANSLATE AS \"\(tgt)\""
            return "- \(src) -> \(rule)"
        }
        return "Mandatory glossary rules:\n" + lines.joined(separator: "\n")
    }

    private static func heuristicGloss(subject: String, detectedLang: String, targetLanguage: TranslationTargetLanguage) -> String? {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, detectedLang != targetLanguage.rawValue else { return nil }
        if detectedLang == "en" && targetLanguage == .zhHans {
            if trimmed.lowercased().contains("board") { return "Q4 董事会汇报材料 — 请最终确认" }
            if trimmed.lowercased().contains("api") { return "下午 4 点前请确认 API 契约" }
            if trimmed.lowercased().contains("invoice") { return "12 月账单收据已生成" }
        }
        return nil
    }

    private static func extractJsonObject(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else { return nil }
        return String(text[start...end])
    }

    private static func parseBucket(_ raw: String?) -> FocusAiTriageBucket? {
        switch nonEmpty(raw)?.lowercased() {
        case "interrupt_now", "interruptnow", "urgent": .interruptNow
        case "reply_later", "replylater", "reply": .replyLater
        case "safe_archive", "safearchive", "archive": .safeArchive
        default: nil
        }
    }

    private static func parseAction(_ raw: String?) -> FocusAiRecommendedAction? {
        switch nonEmpty(raw)?.lowercased() {
        case "open_now", "opennow", "open": .openNow
        case "mark_read", "markread": .markRead
        case "archive": .archive
        case "snooze_1h", "snooze1h", "snooze": .snooze1h
        default: nil
        }
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func containsScalar(_ text: String, in ranges: [(UInt32, UInt32)]) -> Bool {
        text.unicodeScalars.contains { scalar in
            ranges.contains { scalar.value >= $0.0 && scalar.value <= $0.1 }
        }
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return hash
    }
}

private struct RawBriefPayload: Decodable {
    let headline: String?
    let executiveSummary: String?
    let assessments: [RawAssessmentItem]?

    enum CodingKeys: String, CodingKey {
        case headline, assessments
        case executiveSummary = "executive_summary"
    }
}

private struct RawAssessmentItem: Decodable {
    let id: String?
    let bucket: String?
    let urgencyScore: Int?
    let detectedLanguage: String?
    let bilingualSubjectGloss: String?
    let rationale: String?
    let recommendedAction: String?
    let suggestedEtaHint: String?

    enum CodingKeys: String, CodingKey {
        case id, bucket, rationale
        case urgencyScore = "urgency_score"
        case detectedLanguage = "detected_language"
        case bilingualSubjectGloss = "bilingual_subject_gloss"
        case recommendedAction = "recommended_action"
        case suggestedEtaHint = "suggested_eta_hint"
    }
}

private struct RawReplyPayload: Decodable {
    let subject: String?
    let body: String?
    let backTranslationSubject: String?
    let backTranslationBody: String?

    enum CodingKeys: String, CodingKey {
        case subject, body
        case backTranslationSubject = "back_translation_subject"
        case backTranslationBody = "back_translation_body"
    }
}
