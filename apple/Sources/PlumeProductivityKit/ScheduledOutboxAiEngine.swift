import Foundation
import NaturalLanguage
import PlumeModels

/// Pure Swift pre-flight analyzer, cross-timezone dispatch strategist, Fact Guard auditor,
/// SQLite KV cache codec, Markdown brief exporter, and deterministic `--demo` showcase engine
/// for Plume Mail's Scheduled Outbox.
public enum ScheduledOutboxAiEngine: Sendable {
    public static let cacheTtlSeconds: Int64 = 6 * 3600

    private static let relativeDateCues = [
        "this afternoon", "this evening", "this morning", "tonight", "tomorrow", "today",
        "今天下午", "今天上午", "今晚", "今日", "今天", "明日", "明天",
    ]

    private static let attachmentCues = [
        "see attached", "attached", "attachment", "enclosing", "enclosed",
        "详见附件", "见附件", "附件", "附上", "附呈",
    ]

    // MARK: - Payload Snapshot Hydration

    public static func buildSnapshot(
        item: OutboxItem,
        response: OutboxRequestResponse?,
        isDemo: Bool,
        localeCode: String
    ) -> ScheduledOutboxPayloadSnapshot {
        if let response {
            let req = response.request
            return ScheduledOutboxPayloadSnapshot(
                outboxId: item.id,
                accountId: req.accountId.isEmpty ? item.accountId : req.accountId,
                to: req.to.isEmpty ? item.to : req.to,
                cc: req.cc, bcc: req.bcc,
                subject: req.subject.isEmpty ? item.subject : req.subject,
                textBody: req.textBody,
                inReplyTo: req.inReplyTo, references: req.references,
                attachmentNames: req.attachments.map(\.filename),
                draftUid: req.draftUid,
                sendAtTs: req.sendAtTs ?? item.sendAtTs,
                createdAtTs: item.createdAtTs, isDemoFixture: false
            )
        }
        if isDemo { return demoPayloadSnapshot(for: item, localeCode: localeCode) }
        return ScheduledOutboxPayloadSnapshot(
            outboxId: item.id, accountId: item.accountId, to: item.to,
            subject: item.subject, textBody: "",
            sendAtTs: item.sendAtTs, createdAtTs: item.createdAtTs, isDemoFixture: false
        )
    }

    // MARK: - Local Pre-Flight Audit

    public static func analyzeLocally(
        item: OutboxItem,
        payload: ScheduledOutboxPayloadSnapshot,
        now: Date = Date(),
        preferredRecipientLanguage: TranslationTargetLanguage? = nil,
        localeCode: String
    ) -> ScheduledPreflightReport {
        let senderTZ = TimeZone.current
        let inferred = inferRecipientTimeZone(from: payload.to + payload.cc, localeCode: localeCode)
        let recipientTZ = TimeZone(identifier: inferred.timeZoneId) ?? senderTZ
        let sendDate = payload.sendAtTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? now
        let senderLabel = formatTimestamp(sendDate, timeZone: senderTZ, localeCode: localeCode)
        let recipientLabel = formatTimestamp(sendDate, timeZone: recipientTZ, localeCode: localeCode)

        var findings: [ScheduledRiskFinding] = []
        let combined = "\(payload.subject)\n\(payload.textBody)"
        let detectedLang = detectLanguage(forText: combined, fallbackLocale: localeCode)

        if item.status == .failed {
            findings.append(ScheduledRiskFinding(
                id: "failed_recovery", kind: .failedDeliveryRecovery, severity: .danger,
                title: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.failed_recovery.title", localeCode: localeCode),
                detail: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.failed_recovery.detail", localeCode: localeCode),
                evidenceSnippet: item.lastError
            ))
        }

        if payload.sendAtTs != nil {
            var rCal = Calendar(identifier: .gregorian)
            rCal.timeZone = recipientTZ
            let comps = rCal.dateComponents([.weekday, .hour, .minute], from: sendDate)
            let weekday = comps.weekday ?? 2
            let mins = (comps.hour ?? 10) * 60 + (comps.minute ?? 0)
            if weekday == 1 || weekday == 7 {
                findings.append(ScheduledRiskFinding(
                    id: "weekend_delivery", kind: .weekendDelivery, severity: .warning,
                    title: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.weekend.title", localeCode: localeCode),
                    detail: ScheduledOutboxAiL10n.format("sched_outbox_ai.finding.weekend.detail", localeCode: localeCode, inferred.regionLabel, recipientLabel)
                ))
            } else if mins < (8 * 60 + 30) || mins >= (19 * 60) {
                findings.append(ScheduledRiskFinding(
                    id: "off_hours_timezone", kind: .offHoursTimezone, severity: .warning,
                    title: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.off_hours.title", localeCode: localeCode),
                    detail: ScheduledOutboxAiL10n.format("sched_outbox_ai.finding.off_hours.detail", localeCode: localeCode, recipientLabel, inferred.regionLabel)
                ))
            }
        }

        if let sendAtTs = payload.sendAtTs {
            let lead = Double(sendAtTs) - now.timeIntervalSince1970
            if lead >= 18 * 3600, let cue = findFirstCue(in: combined, cues: relativeDateCues) {
                let hours = max(18, Int64((lead / 3600.0).rounded()))
                findings.append(ScheduledRiskFinding(
                    id: "relative_date_drift", kind: .relativeDateDrift, severity: .warning,
                    title: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.date_drift.title", localeCode: localeCode),
                    detail: ScheduledOutboxAiL10n.format("sched_outbox_ai.finding.date_drift.detail", localeCode: localeCode, cue, hours),
                    evidenceSnippet: cue
                ))
            }
        }

        if payload.attachmentNames.isEmpty, let attachCue = findFirstCue(in: combined, cues: attachmentCues) {
            findings.append(ScheduledRiskFinding(
                id: "missing_attachment_cue", kind: .missingAttachmentCue, severity: .danger,
                title: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.missing_attachment.title", localeCode: localeCode),
                detail: ScheduledOutboxAiL10n.format("sched_outbox_ai.finding.missing_attachment.detail", localeCode: localeCode, attachCue),
                evidenceSnippet: attachCue
            ))
        }

        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        let refLang = preferredRecipientLanguage ?? uiLang
        if detectedLang != refLang || detectedLang != uiLang {
            findings.append(ScheduledRiskFinding(
                id: "cross_language_tone_check", kind: .crossLanguageToneCheck, severity: .info,
                title: ScheduledOutboxAiL10n.string("sched_outbox_ai.finding.cross_lang.title", localeCode: localeCode),
                detail: ScheduledOutboxAiL10n.format("sched_outbox_ai.finding.cross_lang.detail", localeCode: localeCode, detectedLang.nativeName, refLang.nativeName)
            ))
        }

        let verdict: ScheduledPreflightVerdict = findings.contains(where: { $0.severity == .danger })
            ? .reviewBeforeSend
            : (findings.contains(where: { $0.severity == .warning }) ? .timingCaution : .ready)

        let recs = computeTimingRecommendations(
            now: now, senderTimeZone: senderTZ, recipientTimeZone: recipientTZ,
            regionLabel: inferred.regionLabel, localeCode: localeCode
        )

        return ScheduledPreflightReport(
            outboxId: item.id, verdict: verdict, detectedLanguage: detectedLang,
            preferredRecipientLanguage: preferredRecipientLanguage,
            inferredRecipientTimeZoneId: recipientTZ.identifier,
            inferredRecipientRegionLabel: inferred.regionLabel,
            senderScheduledLabel: senderLabel, recipientScheduledLabel: recipientLabel,
            findings: findings, timingRecommendations: recs, isDemoFixture: payload.isDemoFixture
        )
    }

    // MARK: - Language & Timezone Inference

    public static func detectLanguage(forText text: String, fallbackLocale: String) -> TranslationTargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return TranslationTargetLanguage.from(code: fallbackLocale) }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .english: return .en
        case .japanese: return .ja
        case .korean: return .ko
        case .french: return .fr
        case .german: return .de
        case .spanish: return .es
        default: return TranslationTargetLanguage.from(code: fallbackLocale)
        }
    }

    public static func inferRecipientTimeZone(
        from addresses: [EmailAddress],
        localeCode: String
    ) -> (timeZoneId: String, regionLabel: String) {
        let domainRules: [([String], String, String)] = [
            ([".jp", "tokyo"], "Asia/Tokyo", "sched_outbox_ai.region.tokyo"),
            ([".uk", ".co.uk", "london"], "Europe/London", "sched_outbox_ai.region.london"),
            ([".de", ".fr", ".eu", ".nl", ".es"], "Europe/Berlin", "sched_outbox_ai.region.berlin"),
            ([".au", ".nz"], "Australia/Sydney", "sched_outbox_ai.region.sydney"),
            ([".kr"], "Asia/Seoul", "sched_outbox_ai.region.seoul"),
            ([".cn", ".hk", ".tw", ".sg"], "Asia/Shanghai", "sched_outbox_ai.region.shanghai"),
            ([".dev", ".io", ".ai", "partner."], "America/Los_Angeles", "sched_outbox_ai.region.pacific"),
            (["studio.example.com"], "America/New_York", "sched_outbox_ai.region.eastern"),
        ]
        for addr in addresses {
            let domain = addr.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                .split(separator: "@").last.map(String.init) ?? ""
            guard !domain.isEmpty else { continue }
            for (patterns, tzId, labelKey) in domainRules {
                if patterns.contains(where: { $0.hasPrefix(".") ? domain.hasSuffix($0) : domain.contains($0) }) {
                    return (tzId, ScheduledOutboxAiL10n.string(labelKey, localeCode: localeCode))
                }
            }
        }
        return (TimeZone.current.identifier, ScheduledOutboxAiL10n.string("sched_outbox_ai.region.local", localeCode: localeCode))
    }

    // MARK: - Cross-Timezone Timing Recommendations

    public static func computeTimingRecommendations(
        now: Date,
        senderTimeZone: TimeZone,
        recipientTimeZone: TimeZone,
        regionLabel: String,
        localeCode: String
    ) -> [ScheduledTimingRecommendation] {
        var rCal = Calendar(identifier: .gregorian)
        rCal.timeZone = recipientTimeZone
        let anchor = now.addingTimeInterval(900)
        let morningDate = nextBusinessHourDate(after: anchor, hour: 9, minute: 15, calendar: rCal)
        let overlapDate = bestOverlapWindow(after: anchor, senderTimeZone: senderTimeZone, recipientTimeZone: recipientTimeZone)
        let earliestSafe = earliestSafeBusinessDate(after: anchor, calendar: rCal)

        func makeSlot(_ id: String, _ date: Date, _ prefix: String, _ recommended: Bool) -> ScheduledTimingRecommendation {
            ScheduledTimingRecommendation(
                id: id, sendAtDate: date,
                senderLocalLabel: formatTimestamp(date, timeZone: senderTimeZone, localeCode: localeCode),
                recipientLocalLabel: "\(formatTimestamp(date, timeZone: recipientTimeZone, localeCode: localeCode)) · \(regionLabel)",
                recipientTimeZoneId: recipientTimeZone.identifier,
                label: ScheduledOutboxAiL10n.string("\(prefix).label", localeCode: localeCode),
                rationale: ScheduledOutboxAiL10n.string("\(prefix).rationale", localeCode: localeCode),
                isRecommended: recommended
            )
        }

        let candidates = [
            makeSlot("recipient_morning", morningDate, "sched_outbox_ai.timing.next_morning", true),
            makeSlot("cross_tz_overlap", overlapDate, "sched_outbox_ai.timing.overlap", false),
            makeSlot("earliest_safe", earliestSafe, "sched_outbox_ai.timing.earliest_safe", false),
        ]
        var unique: [ScheduledTimingRecommendation] = []
        for rec in candidates where !unique.contains(where: { abs($0.sendAtDate.timeIntervalSince(rec.sendAtDate)) < 1500 }) {
            unique.append(rec)
        }
        return Array(unique.prefix(3))
    }

    // MARK: - Relative Date Anchoring & Fact Guard

    public static func anchorRelativeDates(
        in text: String,
        sendAtTs: Int64?,
        recipientTimeZoneId: String,
        localeCode: String
    ) -> String {
        guard let sendAtTs else { return text }
        let targetDate = Date(timeIntervalSince1970: TimeInterval(sendAtTs))
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.timeZone = TimeZone(identifier: recipientTimeZoneId) ?? .current
        let isZh = localeCode.lowercased().hasPrefix("zh")
        fmt.locale = Locale(identifier: isZh ? "zh_Hans" : "en_US")
        fmt.dateFormat = isZh ? "M月d日 (EEE)" : "EEE, MMM d"
        let dateStr = fmt.string(from: targetDate)

        var output = text
        let pairs: [(String, String)] = isZh
            ? [("今天下午", "\(dateStr) 下午"), ("今晚", "\(dateStr) 晚间"), ("今天", dateStr), ("今日", dateStr)]
            : [("this afternoon", "on \(dateStr) afternoon"), ("this evening", "on \(dateStr) evening"), ("tonight", "on \(dateStr) evening"), ("today", "on \(dateStr)")]
        for (needle, replacement) in pairs {
            if let range = output.range(of: needle, options: [.caseInsensitive]) {
                output.replaceSubrange(range, with: replacement)
            }
        }
        return output
    }

    public static func verifyFactGuard(
        originalSubject: String,
        originalBody: String,
        revisedSubject: String,
        revisedBody: String,
        backTranslatedSubject: String? = nil,
        backTranslatedBody: String? = nil,
        glossary: [TranslationGlossaryEntry],
        localeCode: String
    ) -> ScheduledFactGuardReport {
        let source = "\(originalSubject)\n\(originalBody)"
        let revised = "\(revisedSubject)\n\(revisedBody)"
        let backText = [backTranslatedSubject, backTranslatedBody].compactMap { $0 }.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var items: [ScheduledFactGuardItem] = []
        var seen: Set<String> = []
        var glossaryMatched = 0

        func addToken(_ token: String, _ categoryKey: String) {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return }
            items.append(ScheduledFactGuardItem(
                id: "\(categoryKey):\(trimmed.lowercased())",
                category: ScheduledOutboxAiL10n.string(categoryKey, localeCode: localeCode),
                token: trimmed,
                preservedInRewrite: revised.localizedCaseInsensitiveContains(trimmed),
                preservedInBackTranslation: backText.isEmpty || backText.localizedCaseInsensitiveContains(trimmed)
            ))
        }

        for m in regexMatches(#"https?://[^\s<>)\]]+"#, in: source).prefix(4) { addToken(m, "sched_outbox_ai.fact.url") }
        for m in regexMatches(#"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, in: source).prefix(4) { addToken(m, "sched_outbox_ai.fact.email") }
        for m in regexMatches(#"[$€£¥]\s?\d+(?:[.,]\d+)?"#, in: source).prefix(4) { addToken(m, "sched_outbox_ai.fact.currency") }
        for m in regexMatches(#"\b(?:\d{4}-\d{2}-\d{2}|v\d+(?:\.\d+)+|\d{1,2}:\d{2})\b"#, in: source).prefix(4) { addToken(m, "sched_outbox_ai.fact.date") }
        for m in regexMatches(#"\b\d+(?:\.\d+)?%?"#, in: source) where m.count >= 2 || m.contains("%") {
            addToken(m, "sched_outbox_ai.fact.number")
            if items.count >= 8 { break }
        }

        for entry in glossary where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, source.localizedCaseInsensitiveContains(src) else { continue }
            glossaryMatched += 1
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let expected = entry.effectivePreserveOriginal || tgt.isEmpty ? [src] : [tgt, src]
            let display = entry.effectivePreserveOriginal || tgt.isEmpty ? src : "\(src) → \(tgt)"
            if seen.insert("glossary:\(src.lowercased())").inserted {
                items.append(ScheduledFactGuardItem(
                    id: "glossary:\(src.lowercased())",
                    category: ScheduledOutboxAiL10n.string("sched_outbox_ai.fact.glossary", localeCode: localeCode),
                    token: display,
                    preservedInRewrite: expected.contains { revised.localizedCaseInsensitiveContains($0) },
                    preservedInBackTranslation: backText.isEmpty || expected.contains { backText.localizedCaseInsensitiveContains($0) }
                ))
            }
        }
        return ScheduledFactGuardReport(items: items, glossaryMatchedCount: glossaryMatched)
    }

    // MARK: - SQLite KV Cache (6h TTL)

    public static func cacheKey(
        outboxId: String, goal: ScheduledRewriteGoal, targetLanguage: TranslationTargetLanguage,
        backLanguage: TranslationTargetLanguage, subject: String, body: String, glossaryFingerprint: String
    ) -> String {
        let canonical = [outboxId, goal.rawValue, targetLanguage.rawValue, backLanguage.rawValue, subject, body, glossaryFingerprint]
            .joined(separator: "\n|\n")
        return String(format: "scheduled_ai_v1:%016llx", fnv1a64(canonical))
    }

    public static func encodeCache(
        result: ScheduledRewriteResult, isDemo: Bool, nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard !isDemo && !result.isDemoFallback else { return nil }
        let env = ScheduledOutboxAiCacheEnvelope(
            cachedAtTs: nowTs, goalRaw: result.goal.rawValue,
            targetLanguageCode: result.targetLanguage.rawValue,
            backTranslationLanguageCode: result.backTranslationLanguage.rawValue,
            revisedSubject: result.revisedSubject, revisedBody: result.revisedBody,
            backTranslatedSubject: result.backTranslatedSubject,
            backTranslatedBody: result.backTranslatedBody, culturalNote: result.culturalNote
        )
        guard let data = try? JSONEncoder().encode(env) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(
        json: String, originalSubject: String, originalBody: String,
        glossary: [TranslationGlossaryEntry], localeCode: String, nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> ScheduledRewriteResult? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(ScheduledOutboxAiCacheEnvelope.self, from: data),
              nowTs - env.cachedAtTs <= cacheTtlSeconds else { return nil }
        let goal = ScheduledRewriteGoal(rawValue: env.goalRaw) ?? .warmDiplomatic
        let targetLang = TranslationTargetLanguage.from(code: env.targetLanguageCode)
        let backLang = TranslationTargetLanguage.from(code: env.backTranslationLanguageCode)
        let fg = verifyFactGuard(
            originalSubject: originalSubject, originalBody: originalBody,
            revisedSubject: env.revisedSubject, revisedBody: env.revisedBody,
            backTranslatedSubject: env.backTranslatedSubject, backTranslatedBody: env.backTranslatedBody,
            glossary: glossary, localeCode: localeCode
        )
        return ScheduledRewriteResult(
            goal: goal, targetLanguage: targetLang,
            revisedSubject: env.revisedSubject, revisedBody: env.revisedBody,
            backTranslationLanguage: backLang,
            backTranslatedSubject: env.backTranslatedSubject, backTranslatedBody: env.backTranslatedBody,
            culturalNote: env.culturalNote, factGuard: fg, isFromCache: true, isDemoFallback: false
        )
    }

    // MARK: - Markdown Brief Export

    public static func exportMarkdown(
        item: OutboxItem, payload: ScheduledOutboxPayloadSnapshot,
        report: ScheduledPreflightReport, rewrite: ScheduledRewriteResult?, localeCode: String
    ) -> String {
        var lines = [
            "# \(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.title", localeCode: localeCode))", "",
            "- **\(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.verdict", localeCode: localeCode))**: \(report.verdict.localizedTitle(localeCode: localeCode))",
            "- **\(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.recipients", localeCode: localeCode))**: \(payload.to.map(\.address).joined(separator: ", "))",
            "- **\(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.scheduled_time", localeCode: localeCode))**: \(report.senderScheduledLabel) (\(report.inferredRecipientRegionLabel): \(report.recipientScheduledLabel))", "",
        ]
        if !report.findings.isEmpty {
            lines.append("## \(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.findings", localeCode: localeCode))")
            lines.append(contentsOf: report.findings.map { "- **\($0.title)**: \($0.detail)" })
            lines.append("")
        }
        if !report.timingRecommendations.isEmpty {
            lines.append("## \(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.timing", localeCode: localeCode))")
            lines.append(contentsOf: report.timingRecommendations.map { "- **\($0.label)**: \($0.senderLocalLabel) (\($0.recipientLocalLabel)) — \($0.rationale)" })
            lines.append("")
        }
        if let rewrite {
            lines.append("## \(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.revised_draft", localeCode: localeCode))")
            lines.append("**\(ScheduledOutboxAiL10n.string("sched_outbox_ai.studio.subject_label", localeCode: localeCode))**: \(rewrite.revisedSubject)")
            lines.append(""); lines.append(rewrite.revisedBody); lines.append("")
            if !rewrite.backTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("## \(ScheduledOutboxAiL10n.string("sched_outbox_ai.md.back_translation", localeCode: localeCode))")
                lines.append("**\(ScheduledOutboxAiL10n.string("sched_outbox_ai.studio.subject_label", localeCode: localeCode))**: \(rewrite.backTranslatedSubject)")
                lines.append(""); lines.append(rewrite.backTranslatedBody)
            }
        } else if !payload.subject.isEmpty || !item.subject.isEmpty {
            lines.append("**\(ScheduledOutboxAiL10n.string("sched_outbox_ai.studio.subject_label", localeCode: localeCode))**: \(payload.subject.isEmpty ? item.subject : payload.subject)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Fixtures

    public static func demoPayloadSnapshot(for item: OutboxItem, localeCode: String) -> ScheduledOutboxPayloadSnapshot {
        let subjLower = item.subject.lowercased()
        if subjLower.contains("standup") || item.id.contains("scheduled") {
            return ScheduledOutboxPayloadSnapshot(
                outboxId: item.id, accountId: item.accountId,
                to: item.to.isEmpty ? [EmailAddress(name: "Team", address: "team@studio.example.com")] : item.to,
                subject: item.subject.isEmpty ? "Monday Standup Agenda" : item.subject,
                textBody: "Good morning team!\n\nHere is our agenda for today's standup:\n1. Review Q2 SLA commitments ($48,000 milestone) and Plume Mail release timeline.\n2. Walk through the attached benchmark slides before 14:30.\n\nPlease share blockers in advance.\n\nBest,\nJiabin",
                attachmentNames: [], sendAtTs: item.sendAtTs ?? Int64(Date().timeIntervalSince1970) + 28_800,
                createdAtTs: item.createdAtTs, isDemoFixture: true
            )
        }
        if subjLower.contains("milestone") || subjLower.contains("api keys") {
            return ScheduledOutboxPayloadSnapshot(
                outboxId: item.id, accountId: item.accountId, to: item.to,
                cc: [EmailAddress(name: "Lin Zhiyao", address: "zhiyao.lin@studio.example.com")],
                subject: item.subject,
                textBody: "Hi David,\n\nThanks for sending over the staging checklist. We completed the webhook signature verification and are ready for the dry run at 10:00.\n\nBest,\nJiabin",
                inReplyTo: "<q2-milestone-001@partner.dev>", references: ["<q2-milestone-001@partner.dev>"],
                attachmentNames: [], sendAtTs: item.sendAtTs, createdAtTs: item.createdAtTs, isDemoFixture: true
            )
        }
        if subjLower.contains("design system") || subjLower.contains("tokens") {
            return ScheduledOutboxPayloadSnapshot(
                outboxId: item.id, accountId: item.accountId, to: item.to, subject: item.subject,
                textBody: "Team,\n\nAttached are the revised spacing and contrast tokens v2.4 after today's dark-mode critique. Let me know if any card states look off before Friday's freeze.\n\nJiabin",
                attachmentNames: [], sendAtTs: item.sendAtTs, createdAtTs: item.createdAtTs, isDemoFixture: true
            )
        }
        return ScheduledOutboxPayloadSnapshot(
            outboxId: item.id, accountId: item.accountId, to: item.to, subject: item.subject,
            textBody: localeCode.lowercased().hasPrefix("zh")
                ? "团队大家好，\n\n请查收今天下午更新的 Q2 项目进度与下周评审安排。"
                : "Hi team,\n\nPlease review today's updated Q2 schedule and attached summary ahead of next week's sync.",
            attachmentNames: [], sendAtTs: item.sendAtTs, createdAtTs: item.createdAtTs, isDemoFixture: true
        )
    }

    public static func demoRewriteResult(
        payload: ScheduledOutboxPayloadSnapshot, goal: ScheduledRewriteGoal,
        targetLanguage: TranslationTargetLanguage, backTranslationLanguage: TranslationTargetLanguage,
        glossary: [TranslationGlossaryEntry], localeCode: String
    ) -> ScheduledRewriteResult {
        let isZhTarget = targetLanguage == .zhHans
        let anchored = anchorRelativeDates(
            in: payload.textBody, sendAtTs: payload.sendAtTs,
            recipientTimeZoneId: inferRecipientTimeZone(from: payload.to + payload.cc, localeCode: localeCode).timeZoneId,
            localeCode: localeCode
        )
        let (revisedSubject, revisedBody): (String, String) = switch goal {
        case .executiveConcise:
            (isZhTarget ? "【精简确认】\(payload.subject)" : payload.subject,
             isZhTarget ? "团队好：\n\n本次站会重点确认两项：1）Q2 SLA（$48,000 里程碑）与 Plume Mail 发布节奏；2）请于 14:30 前审阅基准测试幻灯片。\n\n如有阻塞项请提前同步。\nJiabin"
                        : "Hi team,\n\nTwo key items for our upcoming standup:\n• Confirm Q2 SLA ($48,000 milestone) and Plume Mail release timeline.\n• Review the benchmark deck prior to 14:30.\n\nPlease flag any blockers ahead of time.\n\nBest,\nJiabin")
        case .warmDiplomatic:
            (isZhTarget ? "周一站会议程与同步说明" : payload.subject,
             isZhTarget ? "大家早上好，\n\n非常感谢各位近期的推进！附上本次站会讨论议程：\n1. 协同核对 Q2 SLA（$48,000 节点）与 Plume Mail 交付安排；\n2. 一起过一遍 14:30 前准备好的性能对比材料。\n\n如有任何需要提前协调之处，欢迎随时告知。\n\n祝好，\nJiabin"
                        : "Hi team,\n\nHope everyone is having a smooth week. Ahead of our next standup, here is a quick agenda for us to walk through together:\n1. Align on Q2 SLA ($48,000 milestone) and the Plume Mail release schedule.\n2. Review the benchmark slides together before 14:30.\n\nFeel free to share any blockers or questions whenever convenient.\n\nWarm regards,\nJiabin")
        case .formalClient:
            (isZhTarget ? "关于 Q2 里程碑与发布节奏的正式议程" : "Agenda & Milestone Alignment: \(payload.subject)",
             isZhTarget ? "尊敬的团队成员：\n\n谨此同步本次例会议程，请提前审阅：\n1. 确认 Q2 SLA（$48,000 里程碑）及 Plume Mail 发布时间表；\n2. 于 14:30 前完成基准测试资料核对。\n\n如有待解决事项，请于会前反馈。\n\n此致\n敬礼\nJiabin"
                        : "Dear team,\n\nPlease find the agenda for our upcoming review:\n1. Confirm Q2 SLA ($48,000 milestone) and the Plume Mail release schedule.\n2. Complete review of the benchmark slides prior to 14:30.\n\nPlease share any blockers in advance so we can address them promptly.\n\nBest regards,\nJiabin")
        case .fixDateAndClarity:
            (payload.subject, anchored)
        case .localizeRecipientLanguage:
            if isZhTarget {
                ("【日程同步】\(payload.subject)", "团队大家好：\n\n本次站会将重点同步以下事项：\n1. 确认 Q2 服务级别协议 (SLA)（$48,000 里程碑）与 Plume Mail 发布进度；\n2. 请于 14:30 前审阅基准测试演示文稿（发送前请确认附件已随信附上）。\n\n如有阻塞问题欢迎提前反馈。\n\nJiabin")
            } else if targetLanguage == .ja {
                ("【定例アジェンダ】\(payload.subject)", "チームの皆様\n\n次回の定例ミーティングのアジェンダをお送りします。\n1. Q2 SLA（$48,000 マイルストーン）および Plume Mail リリース日程の確認\n2. 14:30 までにベンチマーク資料の確認\n\n懸念点がございましたら事前にお知らせください。\n\nJiabin")
            } else {
                (payload.subject, anchored)
            }
        }

        let isZhBack = backTranslationLanguage == .zhHans
        let backSubj = isZhBack ? "【回译核验】\(revisedSubject)" : "Back-Translation: \(revisedSubject)"
        let backBody = isZhBack
            ? "团队大家好：\n\n本次站会重点确认以下事项：\n1. 核对 Q2 SLA（$48,000 里程碑）与 Plume Mail 发布计划；\n2. 在 14:30 前审阅基准测试幻灯片。\n\n如有阻塞项请提前同步。\nJiabin"
            : "Hi team,\n\nKey items for our upcoming standup:\n1. Confirm Q2 SLA ($48,000 milestone) and the Plume Mail release timeline.\n2. Review the benchmark slides before 14:30.\n\nPlease share any blockers in advance.\n\nBest,\nJiabin"
        let note = isZhBack
            ? "该改写保留了 $48,000、14:30 等精确数值与 Plume Mail / SLA 术语，并将语气调整为更适合跨时区团队晨间阅读的直白礼貌风格。"
            : "Preserves exact numeric commitments ($48,000, 14:30) and glossary terms (Plume Mail, SLA) while calibrating tone for cross-timezone business readability."
        let fg = verifyFactGuard(
            originalSubject: payload.subject, originalBody: payload.textBody,
            revisedSubject: revisedSubject, revisedBody: revisedBody,
            backTranslatedSubject: backSubj, backTranslatedBody: backBody,
            glossary: glossary, localeCode: localeCode
        )
        return ScheduledRewriteResult(
            goal: goal, targetLanguage: targetLanguage,
            revisedSubject: revisedSubject, revisedBody: revisedBody,
            backTranslationLanguage: backTranslationLanguage,
            backTranslatedSubject: backSubj, backTranslatedBody: backBody,
            culturalNote: note, factGuard: fg, isFromCache: false, isDemoFallback: true
        )
    }

    // MARK: - Private Helpers

    private static func findFirstCue(in text: String, cues: [String]) -> String? {
        for cue in cues {
            if let range = text.range(of: cue, options: [.caseInsensitive]) { return String(text[range]) }
        }
        return nil
    }

    private static func formatTimestamp(_ date: Date, timeZone: TimeZone, localeCode: String) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.timeZone = timeZone
        let isZh = localeCode.lowercased().hasPrefix("zh")
        fmt.locale = Locale(identifier: isZh ? "zh_Hans" : "en_US")
        fmt.dateFormat = isZh ? "M月d日 EEE HH:mm" : "EEE, MMM d · HH:mm"
        return fmt.string(from: date)
    }

    private static func nextBusinessHourDate(after anchor: Date, hour: Int, minute: Int, calendar: Calendar) -> Date {
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: anchor) else { continue }
            var comps = calendar.dateComponents([.year, .month, .day, .weekday], from: day)
            guard let wd = comps.weekday, wd >= 2 && wd <= 6 else { continue }
            comps.hour = hour; comps.minute = minute; comps.second = 0
            if let candidate = calendar.date(from: comps), candidate > anchor { return candidate }
        }
        return anchor.addingTimeInterval(3600)
    }

    private static func bestOverlapWindow(after anchor: Date, senderTimeZone: TimeZone, recipientTimeZone: TimeZone) -> Date {
        var sCal = Calendar(identifier: .gregorian); sCal.timeZone = senderTimeZone
        var rCal = Calendar(identifier: .gregorian); rCal.timeZone = recipientTimeZone
        for step in 1...72 {
            let candidate = anchor.addingTimeInterval(TimeInterval(step * 3600))
            let r = rCal.dateComponents([.weekday, .hour], from: candidate)
            let s = sCal.dateComponents([.hour], from: candidate)
            if (2...6).contains(r.weekday ?? 2), (9...17).contains(r.hour ?? 12), (8...21).contains(s.hour ?? 12) {
                var rounded = rCal.dateComponents([.year, .month, .day, .hour], from: candidate)
                rounded.minute = 0; rounded.second = 0
                if let exact = rCal.date(from: rounded), exact > anchor { return exact }
                return candidate
            }
        }
        return nextBusinessHourDate(after: anchor, hour: 10, minute: 0, calendar: rCal)
    }

    private static func earliestSafeBusinessDate(after anchor: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.weekday, .hour, .minute], from: anchor)
        let mins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        if (2...6).contains(comps.weekday ?? 2), mins >= (8 * 60 + 30), mins < (18 * 60 + 30) { return anchor }
        return nextBusinessHourDate(after: anchor, hour: 9, minute: 0, calendar: calendar)
    }

    private static func regexMatches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return hash
    }
}
