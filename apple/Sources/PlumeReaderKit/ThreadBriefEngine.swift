import Foundation
import PlumeModels

/// Pure-Swift, zero-token deterministic bilingual extractor for long email threads.
/// Strips quoted reply blocks and signatures, then extracts Decisions, Questions (with
/// `.open` vs `.likelyAnswered` inference), Deadlines, Amounts, and Participant Pulse.
public enum ThreadBriefEngine: Sendable {
    // MARK: - Public Entry Points

    public static func build(
        messages: [MessageSummary],
        bodyTextById: [String: String] = [:],
        vipAddresses: Set<String> = [],
        isDemo: Bool = false,
        localeCode: String = "en",
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> ThreadExecutiveBrief {
        let ordered = ThreadTimelineHelper.orderedChronologically(messages)
        guard !ordered.isEmpty else {
            if isDemo {
                return demoShowcaseBrief(subject: "", localeCode: localeCode, nowTs: nowTs)
            }
            return ThreadExecutiveBrief(
                subject: "",
                messageCount: 0,
                participantCount: 0,
                spanHours: 0,
                lastSenderName: "",
                lastMessageTs: 0,
                decisions: [],
                openQuestions: [],
                deadlines: [],
                amounts: [],
                participants: [],
                isDemoSample: false
            )
        }

        let resolvedSubject = firstNonEmptySubject(in: ordered)
        let participants = computeParticipantPulse(ordered: ordered, vipAddresses: vipAddresses)

        let earliestTs = ordered.first?.dateTs ?? 0
        let latestTs = ordered.last?.dateTs ?? 0
        let spanSeconds = max(0, latestTs - earliestTs)
        let spanHours = spanSeconds >= 1800 ? max(1, Int((spanSeconds + 1800) / 3600)) : 0
        let lastSenderName = ordered.last?.from.displayLabel ?? ""

        var decisions: [ThreadBriefItem] = []
        var openQuestions: [ThreadBriefItem] = []
        var deadlines: [ThreadBriefItem] = []
        var amounts: [ThreadBriefItem] = []

        var seenDecisionKeys = Set<String>()
        var seenQuestionKeys = Set<String>()
        var seenDeadlineKeys = Set<String>()
        var seenAmountKeys = Set<String>()

        let senderKeys = ordered.map { normalizedSenderKey(for: $0.from) }

        for (index, msg) in ordered.enumerated() {
            let rawContent: String = {
                if let full = bodyTextById[msg.id], !full.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return full
                }
                return msg.snippet
            }()

            let cleaned = stripQuotedRepliesAndSignature(rawContent)
            guard !cleaned.isEmpty else { continue }

            let sentences = segmentSentences(cleaned)
            let senderKey = senderKeys[index]
            let senderName = resolvedSenderName(for: msg.from)
            let senderAddr = SenderPreference.normalizedAddress(msg.from.address)
            let firstResponderName = nextDifferentSenderName(
                in: ordered,
                senderKeys: senderKeys,
                after: index,
                originSenderKey: senderKey
            )

            for (sentIdx, sentence) in sentences.enumerated() {
                let dedupeKey = normalizedDedupeKey(sentence)
                guard !dedupeKey.isEmpty else { continue }

                if let questionConf = questionConfidence(sentence), seenQuestionKeys.insert(dedupeKey).inserted {
                    let status: ThreadBriefQuestionStatus = (firstResponderName != nil) ? .likelyAnswered : .open
                    openQuestions.append(ThreadBriefItem(
                        id: "question:\(msg.id):\(sentIdx)",
                        kind: .question,
                        text: sentence,
                        messageId: msg.id,
                        senderName: senderName,
                        senderAddress: senderAddr,
                        dateTs: msg.dateTs,
                        questionStatus: status,
                        answeredByName: firstResponderName,
                        confidence: questionConf
                    ))
                }

                if let decisionConf = decisionConfidence(sentence), seenDecisionKeys.insert(dedupeKey).inserted {
                    decisions.append(ThreadBriefItem(
                        id: "decision:\(msg.id):\(sentIdx)",
                        kind: .decision,
                        text: sentence,
                        messageId: msg.id,
                        senderName: senderName,
                        senderAddress: senderAddr,
                        dateTs: msg.dateTs,
                        confidence: decisionConf
                    ))
                }

                if let deadlineConf = deadlineConfidence(sentence), seenDeadlineKeys.insert(dedupeKey).inserted {
                    deadlines.append(ThreadBriefItem(
                        id: "deadline:\(msg.id):\(sentIdx)",
                        kind: .deadline,
                        text: sentence,
                        messageId: msg.id,
                        senderName: senderName,
                        senderAddress: senderAddr,
                        dateTs: msg.dateTs,
                        confidence: deadlineConf
                    ))
                }

                if let amountConf = amountConfidence(sentence), seenAmountKeys.insert(dedupeKey).inserted {
                    amounts.append(ThreadBriefItem(
                        id: "amount:\(msg.id):\(sentIdx)",
                        kind: .amount,
                        text: sentence,
                        messageId: msg.id,
                        senderName: senderName,
                        senderAddress: senderAddr,
                        dateTs: msg.dateTs,
                        confidence: amountConf
                    ))
                }
            }
        }

        let brief = ThreadExecutiveBrief(
            subject: resolvedSubject,
            messageCount: ordered.count,
            participantCount: participants.count,
            spanHours: spanHours,
            lastSenderName: lastSenderName,
            lastMessageTs: latestTs,
            decisions: decisions,
            openQuestions: openQuestions,
            deadlines: deadlines,
            amounts: amounts,
            participants: participants,
            isDemoSample: false
        )

        if isDemo && brief.totalExtractedCount < 2 {
            return demoShowcaseBrief(
                subject: resolvedSubject,
                localeCode: localeCode,
                nowTs: nowTs,
                anchorMessageIds: ordered.map(\.id)
            )
        }
        return brief
    }

    // MARK: - Quote & Signature Stripping

    public static func stripQuotedRepliesAndSignature(_ rawText: String) -> String {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var keptLines: [String] = []
        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if isSignatureOrQuoteBoundary(rawLine: rawLine, trimmed: trimmed) {
                break
            }
            if trimmed.hasPrefix(">") {
                continue
            }
            keptLines.append(rawLine)
        }

        return keptLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isSignatureOrQuoteBoundary(rawLine: String, trimmed: String) -> Bool {
        if rawLine == "-- " || trimmed == "--" { return true }
        if trimmed.count >= 10 && trimmed.allSatisfy({ $0 == "_" }) { return true }

        let lower = trimmed.lowercased()
        let dividers = [
            "-----original message-----", "--- original message ---", "---- original message ----",
            "原始邮件", "---- 回复的原邮件 ----", "-------- 原始邮件 --------",
        ]
        if dividers.contains(lower) || dividers.contains(trimmed) { return true }

        if lower.hasPrefix("sent from my iphone") || lower.hasPrefix("sent from my ipad")
            || lower.hasPrefix("sent from my mac") || trimmed.hasPrefix("发自我的 iPhone")
            || trimmed.hasPrefix("发自我的iPhone") || trimmed.hasPrefix("发自我的 iPad")
        {
            return true
        }

        return matchesRegex(onQuoteHeaderRegex, in: trimmed) || matchesRegex(zhQuoteHeaderRegex, in: trimmed)
    }

    // MARK: - Markdown Export

    public static func exportMarkdown(_ brief: ThreadExecutiveBrief, localeCode: String) -> String {
        let titlePrefix = ThreadBriefL10n.string("thread.brief.md.title", localeCode: localeCode)
        let trimmedSubject = brief.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let subjectText = trimmedSubject.isEmpty ? ThreadBriefL10n.string("thread.brief.md.untitled", localeCode: localeCode) : trimmedSubject
        let lastSender = brief.lastSenderName.isEmpty ? "—" : brief.lastSenderName

        var lines: [String] = [
            "# \(titlePrefix): \(subjectText)",
            "",
            ThreadBriefL10n.formatted(
                "thread.brief.md.stats", localeCode: localeCode,
                Int64(brief.messageCount), Int64(brief.participantCount), Int64(brief.spanHours), lastSender
            ),
            "",
        ]

        appendMarkdownSection(&lines, titleKey: "thread.brief.md.decisions", items: brief.decisions, localeCode: localeCode) { item in
            "- [x] \(item.text) — **\(item.senderName)** ([plume://message/\(item.messageId)](plume://message/\(item.messageId)))"
        }
        appendMarkdownSection(&lines, titleKey: "thread.brief.md.questions", items: brief.openQuestions, localeCode: localeCode) { item in
            let isAnswered = item.questionStatus == .likelyAnswered
            let check = isAnswered ? "[x]" : "[ ]"
            let statusNote: String = {
                if isAnswered, let responder = item.answeredByName, !responder.isEmpty {
                    return ThreadBriefL10n.formatted("thread.brief.md.answered_note", localeCode: localeCode, responder)
                }
                return ThreadBriefL10n.string(
                    isAnswered ? "thread.brief.question.status.answered_generic" : "thread.brief.md.open_note",
                    localeCode: localeCode
                )
            }()
            return "- \(check) \(item.text) — **\(item.senderName)** (\(statusNote)) ([plume://message/\(item.messageId)](plume://message/\(item.messageId)))"
        }
        appendMarkdownSection(&lines, titleKey: "thread.brief.md.deadlines", items: brief.deadlines, localeCode: localeCode) { item in
            "- \(item.text) — **\(item.senderName)** ([plume://message/\(item.messageId)](plume://message/\(item.messageId)))"
        }
        appendMarkdownSection(&lines, titleKey: "thread.brief.md.amounts", items: brief.amounts, localeCode: localeCode) { item in
            "- \(item.text) — **\(item.senderName)** ([plume://message/\(item.messageId)](plume://message/\(item.messageId)))"
        }

        if !brief.participants.isEmpty {
            lines.append("## \(ThreadBriefL10n.string("thread.brief.md.participants", localeCode: localeCode))")
            for p in brief.participants {
                let pct = Int((p.shareRatio * 100.0).rounded())
                let gapText: String = {
                    if let gap = p.averageReplyGapSeconds {
                        return ThreadBriefL10n.formatted(
                            "thread.brief.pulse.avg_reply_prefix", localeCode: localeCode,
                            ThreadBriefL10n.formatDuration(seconds: gap, localeCode: localeCode)
                        )
                    }
                    return ThreadBriefL10n.string("thread.brief.pulse.no_reply_gap", localeCode: localeCode)
                }()
                let latestTag = p.isLastSender ? " · \(ThreadBriefL10n.string("thread.brief.pulse.last_sender", localeCode: localeCode))" : ""
                lines.append("- **\(p.displayName)** (`\(p.email)`): \(p.messageCount) (\(pct)%) · \(gapText)\(latestTag)")
            }
        }

        return lines.joined(separator: "\n")
    }

    private static func appendMarkdownSection(
        _ lines: inout [String],
        titleKey: String,
        items: [ThreadBriefItem],
        localeCode: String,
        formatter: (ThreadBriefItem) -> String
    ) {
        lines.append("## \(ThreadBriefL10n.string(titleKey, localeCode: localeCode))")
        if items.isEmpty {
            lines.append(ThreadBriefL10n.string("thread.brief.md.none", localeCode: localeCode))
        } else {
            for item in items { lines.append(formatter(item)) }
        }
        lines.append("")
    }

    // MARK: - Demo Showcase Synthesis

    public static func demoShowcaseBrief(
        subject: String,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        anchorMessageIds: [String] = []
    ) -> ThreadExecutiveBrief {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        func msgId(_ idx: Int, _ fallback: String) -> String {
            anchorMessageIds.isEmpty ? fallback : anchorMessageIds[idx % anchorMessageIds.count]
        }

        let resolvedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (isZh ? "Q3 企业版授权与 SLA 最终条款确认" : "Q3 Enterprise License & SLA Final Terms")
            : subject

        let pA = isZh ? ("林致远", "zhiyuan.lin@acme.io") : ("Alice Lin", "alice.lin@acme.io")
        let pB = isZh ? ("周若涵", "ruohan.zhou@partner.cn") : ("Marcus Vance", "m.vance@partner.com")
        let pC = isZh ? ("陈宇航", "yuhang.chen@acme.io") : ("Elena Park", "elena.park@acme.io")

        func makeItem(
            _ id: String, _ kind: ThreadBriefEntryKind, _ en: String, _ zh: String,
            _ idx: Int, _ sender: (String, String), _ age: Int64, _ conf: Double,
            status: ThreadBriefQuestionStatus? = nil, answeredBy: String? = nil
        ) -> ThreadBriefItem {
            ThreadBriefItem(
                id: id, kind: kind, text: isZh ? zh : en, messageId: msgId(idx, "demo-msg-\(idx + 1)"),
                senderName: sender.0, senderAddress: sender.1, dateTs: nowTs - age,
                questionStatus: status, answeredByName: answeredBy, confidence: conf
            )
        }

        let decisions = [
            makeItem("demo-dec-1", .decision, "Confirmed the annual tiered licensing plan starting with 250 team seats.", "已确认采用年度阶梯授权方案，首批开放 250 个团队席位。", 0, pA, 14_400, 0.94),
            makeItem("demo-dec-2", .decision, "Legal and Security approved the 99.95% uptime SLA addendum for sign-off.", "法务与安全团队同意将故障响应 SLA 定为 99.95% 并在周四完成签字。", 1, pB, 9_000, 0.91),
            makeItem("demo-dec-3", .decision, "Agreed to proceed with staged rollout next Tuesday at 02:00 UTC.", "双方敲定上线灰度窗口为下周二凌晨 02:00，由运维团队统一值守。", 2, pC, 3_600, 0.89),
        ]

        let questions = [
            makeItem("demo-q-1", .question, "Could your infra team confirm whether SAML SSO staging certs will be ready before Friday?", "单点登录 SAML 证书是否需要在周五前完成预配置测试？", 2, pC, 3_200, 0.92, status: .open),
            makeItem("demo-q-2", .question, "Should the billing entity on the PO remain Acme Holdings Ltd or switch to Acme APAC?", "请问采购发票抬头是继续沿用上海主体还是变更为深圳主体？", 3, pB, 1_800, 0.90, status: .open),
            makeItem("demo-q-3", .question, "Can we lock primary data residency to ap-southeast-1 by default?", "数据驻留区域能否确认默认锁定在亚太新加坡节点？", 0, pA, 13_800, 0.88, status: .likelyAnswered, answeredBy: pB.0),
        ]

        let deadlines = [
            makeItem("demo-dl-1", .deadline, "Final countersigned PO and payment schedule must be submitted by Friday.", "请在周五前提交最终盖章版采购订单（PO）及付款排期。", 1, pB, 8_500, 0.90),
            makeItem("demo-dl-2", .deadline, "Security compliance checklist is due by Monday EOD before rollout.", "安全审计基线检查最晚于下周一 EOD 前完成归档。", 2, pC, 3_500, 0.87),
        ]

        let amounts = [
            makeItem("demo-amt-1", .amount, "Annual enterprise subscription locked in at $42,000 including 24/7 priority support.", "首年企业版年度订阅总价敲定为 ¥288,000（含 7×24 专属技术支持）。", 0, pA, 14_000, 0.93),
            makeItem("demo-amt-2", .amount, "One-time migration and SAML onboarding fee discounted to $2,500.", "一次性历史数据迁移与 SSO 定制集成费用减免至 $2,500。", 1, pB, 8_200, 0.90),
        ]

        let participants = [
            ThreadParticipantPulse(email: pB.1, displayName: pB.0, messageCount: 3, shareRatio: 0.375, isLastSender: true, isVip: true, averageReplyGapSeconds: 4_200),
            ThreadParticipantPulse(email: pA.1, displayName: pA.0, messageCount: 3, shareRatio: 0.375, isLastSender: false, isVip: false, averageReplyGapSeconds: 6_800),
            ThreadParticipantPulse(email: pC.1, displayName: pC.0, messageCount: 2, shareRatio: 0.25, isLastSender: false, isVip: false, averageReplyGapSeconds: 5_400),
        ]

        return ThreadExecutiveBrief(
            subject: resolvedSubject, messageCount: 8, participantCount: participants.count,
            spanHours: 18, lastSenderName: pB.0, lastMessageTs: nowTs - 1_800,
            decisions: decisions, openQuestions: questions, deadlines: deadlines,
            amounts: amounts, participants: participants, isDemoSample: true
        )
    }

    // MARK: - Participant Pulse & Sentence Helpers

    private static func nextDifferentSenderName(
        in ordered: [MessageSummary],
        senderKeys: [String],
        after index: Int,
        originSenderKey: String
    ) -> String? {
        guard index + 1 < ordered.count else { return nil }
        for nextIdx in (index + 1)..<ordered.count where senderKeys[nextIdx] != originSenderKey {
            return resolvedSenderName(for: ordered[nextIdx].from)
        }
        return nil
    }

    private static func computeParticipantPulse(
        ordered: [MessageSummary],
        vipAddresses: Set<String>
    ) -> [ThreadParticipantPulse] {
        guard !ordered.isEmpty else { return [] }
        let normalizedVips = Set(vipAddresses.map { SenderPreference.normalizedAddress($0) })
        let total = ordered.count
        let lastSenderKey = normalizedSenderKey(for: ordered[ordered.count - 1].from)

        struct Bucket {
            var displayName: String
            var count: Int
            var latestTs: Int64
            var isVip: Bool
            var replyGaps: [Int64]
        }

        var buckets: [String: Bucket] = [:]
        var prevSenderKey: String? = nil
        var prevTs: Int64 = 0

        for msg in ordered {
            let key = normalizedSenderKey(for: msg.from)
            let name = resolvedSenderName(for: msg.from)
            let isVip = msg.isVip || normalizedVips.contains(key)

            var bucket = buckets[key] ?? Bucket(displayName: name, count: 0, latestTs: msg.dateTs, isVip: isVip, replyGaps: [])
            bucket.count += 1
            if msg.dateTs >= bucket.latestTs {
                bucket.latestTs = msg.dateTs
                if let trimmed = msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                    bucket.displayName = trimmed
                }
            }
            bucket.isVip = bucket.isVip || isVip
            if let prev = prevSenderKey, prev != key {
                bucket.replyGaps.append(max(0, msg.dateTs - prevTs))
            }

            buckets[key] = bucket
            prevSenderKey = key
            prevTs = msg.dateTs
        }

        return buckets.map { key, bucket in
            let avgGap: Int64? = bucket.replyGaps.isEmpty ? nil : bucket.replyGaps.reduce(0, +) / Int64(bucket.replyGaps.count)
            return ThreadParticipantPulse(
                email: key, displayName: bucket.displayName, messageCount: bucket.count,
                shareRatio: Double(bucket.count) / Double(total), isLastSender: key == lastSenderKey,
                isVip: bucket.isVip, averageReplyGapSeconds: avgGap
            )
        }
        .sorted { lhs, rhs in
            if lhs.messageCount != rhs.messageCount { return lhs.messageCount > rhs.messageCount }
            if lhs.isLastSender != rhs.isLastSender { return lhs.isLastSender && !rhs.isLastSender }
            return lhs.email < rhs.email
        }
    }

    private static func segmentSentences(_ text: String) -> [String] {
        var results: [String] = []
        for rawLine in text.components(separatedBy: "\n") {
            let trimmedLine = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedLine.isEmpty { continue }

            let chars = Array(trimmedLine)
            var start = 0
            for idx in chars.indices {
                let ch = chars[idx]
                let shouldSplit: Bool = {
                    if ch == "。" || ch == "！" || ch == "？" || ch == "?" || ch == "!" || ch == ";" || ch == "；" {
                        return !(ch == "?" && isInsideURLToken(chars, at: idx))
                    }
                    return ch == "." && isSentenceEndingPeriod(chars, at: idx, segmentStart: start)
                }()

                if shouldSplit {
                    if let cleaned = cleanSentence(String(chars[start...idx])) { results.append(cleaned) }
                    start = idx + 1
                }
            }
            if start < chars.count, let cleaned = cleanSentence(String(chars[start..<chars.count])) {
                results.append(cleaned)
            }
        }
        return results
    }

    private static func isInsideURLToken(_ chars: [Character], at index: Int) -> Bool {
        var i = index - 1
        var prefix: [Character] = []
        while i >= 0 && !chars[i].isWhitespace {
            prefix.append(chars[i])
            i -= 1
        }
        let token = String(prefix.reversed()).lowercased()
        return token.contains("http://") || token.contains("https://")
    }

    private static func isSentenceEndingPeriod(_ chars: [Character], at index: Int, segmentStart: Int) -> Bool {
        let prev: Character? = index > 0 ? chars[index - 1] : nil
        let next: Character? = (index + 1 < chars.count) ? chars[index + 1] : nil
        if let prev, let next, prev.isNumber && next.isNumber { return false }
        if let prev, prev.isNumber {
            let prefix = String(chars[segmentStart..<index]).trimmingCharacters(in: .whitespaces)
            if !prefix.isEmpty && prefix.allSatisfy(\.isNumber) { return false }
        }
        if let next, !next.isWhitespace && next != "\"" && next != "'" && next != ")" && next != "）" {
            return false
        }
        let wordBefore = trailingAlphaToken(chars, before: index).lowercased()
        return !["mr", "mrs", "ms", "dr", "prof", "vs", "etc", "eg", "ie", "e.g", "i.e", "inc", "ltd", "co"].contains(wordBefore)
    }

    private static func trailingAlphaToken(_ chars: [Character], before index: Int) -> String {
        var i = index - 1
        var buf: [Character] = []
        while i >= 0 && (chars[i].isLetter || chars[i] == ".") {
            buf.append(chars[i])
            i -= 1
        }
        return String(buf.reversed())
    }

    private static func cleanSentence(_ raw: String) -> String? {
        var text = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: #"^(?:[-*•]+|\d+[.)、])\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard text.count >= 4 else { return nil }
        if text.count > 220 {
            let endIdx = text.index(text.startIndex, offsetBy: 219)
            text = String(text[..<endIdx]).trimmingCharacters(in: .whitespaces) + "…"
        }
        return text
    }

    // MARK: - Signal Classifiers

    private static func decisionConfidence(_ sentence: String) -> Double? {
        if sentence.hasSuffix("?") || sentence.hasSuffix("？") { return nil }
        let lower = sentence.lowercased()
        if matchesRegex(decisionNegationRegex, in: lower) || matchesRegex(politenessReceiptRegex, in: lower) { return nil }
        if matchesRegex(requestPhraseRegex, in: lower) && !matchesRegex(strongDecisionLeadRegex, in: lower) { return nil }
        if matchesRegex(strongDecisionRegex, in: lower) || matchesRegex(zhDecisionRegex, in: sentence) { return 0.92 }
        if matchesRegex(secondaryDecisionRegex, in: lower) { return 0.84 }
        return nil
    }

    private static func questionConfidence(_ sentence: String) -> Double? {
        let strippedURLs = sentence.replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
        let lower = strippedURLs.lowercased()
        if matchesRegex(rhetoricalGreetingRegex, in: lower) { return nil }
        if strippedURLs.contains("?") || strippedURLs.contains("？") { return 0.94 }
        if matchesRegex(requestPhraseRegex, in: lower) || matchesRegex(zhQuestionPhraseRegex, in: strippedURLs) { return 0.86 }
        return nil
    }

    private static func deadlineConfidence(_ sentence: String) -> Double? {
        let lower = sentence.lowercased()
        return (matchesRegex(enDeadlineRegex, in: lower) || matchesRegex(zhDeadlineRegex, in: sentence)) ? 0.89 : nil
    }

    private static func amountConfidence(_ sentence: String) -> Double? {
        matchesRegex(amountRegex, in: sentence) ? 0.91 : nil
    }

    // MARK: - Utilities & Regexes

    private static func normalizedSenderKey(for address: EmailAddress) -> String {
        let norm = SenderPreference.normalizedAddress(address.address)
        return norm.isEmpty ? SenderPreference.normalizedAddress(address.displayLabel) : norm
    }

    private static func resolvedSenderName(for address: EmailAddress) -> String {
        let trimmed = address.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? address.displayLabel : trimmed
    }

    private static func firstNonEmptySubject(in ordered: [MessageSummary]) -> String {
        for msg in ordered {
            let trimmed = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }

    private static func normalizedDedupeKey(_ sentence: String) -> String {
        sentence.lowercased().replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: "", options: .regularExpression)
    }

    private static func matchesRegex(_ regex: NSRegularExpression, in text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
    }

    private static let onQuoteHeaderRegex = try! NSRegularExpression(pattern: #"^on\s+.+\s+wrote:\s*$"#, options: [.caseInsensitive])
    private static let zhQuoteHeaderRegex = try! NSRegularExpression(pattern: #"^(?:在\s*.+\s*写道|.+在.+写道)\s*[：:]\s*$"#, options: [])
    private static let strongDecisionLeadRegex = try! NSRegularExpression(pattern: #"^(?:confirmed|agreed|approved|decided|finalized|signed off)\s*[:：\-]"#, options: [.caseInsensitive])
    private static let strongDecisionRegex = try! NSRegularExpression(
        pattern: #"\b(?:agreed(?:\s+to|\s+on|\s+that)?|approved|confirmed(?:\s+that|\s+the|\s+for|\s+at|\s+with)?|decided(?:\s+to|\s+on|\s+that)?|finalized|signed\s+off|go\s+ahead\s+with|let'?s\s+proceed\s+with|we\s+(?:will|'ll)\s+use|locked\s+in|settled\s+on|greenlit)\b"#,
        options: [.caseInsensitive]
    )
    private static let secondaryDecisionRegex = try! NSRegularExpression(pattern: #"\b(?:approve\s+the|we\s+are\s+aligned\s+on|consensus\s+is)\b"#, options: [.caseInsensitive])
    private static let zhDecisionRegex = try! NSRegularExpression(
        pattern: #"(?:已确认|确认采用|确认按|已批准|通过审批|已审批|达成一致|敲定|拍板|定下来|按此执行|没问题[，,]?\s*就按|就按这个|最终决定|确定使用|同意(?:采用|按|该|此|上述|将|这|方案|报价)|(?:^|[，,\s])同意(?:$|[，,。！\s]))"#,
        options: []
    )
    private static let decisionNegationRegex = try! NSRegularExpression(
        pattern: #"(?:\b(?:not|never|haven't|hasn't|didn't|cannot|can't|won't|pending|unconfirmed|disagree)\s+(?:agreed|approved|confirmed|decided|finalized|signed\s+off)\b|暂未确认|尚未确认|未批准|尚未敲定|不同意|暂不同意|还未决定)"#,
        options: [.caseInsensitive]
    )
    private static let politenessReceiptRegex = try! NSRegularExpression(
        pattern: #"(?:\b(?:confirmed\s+receipt|confirm\s+receipt|received\s+with\s+thanks|got\s+it[,!\s]+thanks)\b|^(?:已收到[，,！!\s]*(?:谢谢|感谢)?|确认收到|收到确认|谢谢确认|感谢确认)[.!！。]*$)"#,
        options: [.caseInsensitive]
    )
    private static let requestPhraseRegex = try! NSRegularExpression(
        pattern: #"\b(?:could\s+you|can\s+you\s+confirm|can\s+you|would\s+you|will\s+you|please\s+advise|please\s+confirm|any\s+update\s+on|let\s+us\s+know\s+(?:if|when|whether)|what\s+do\s+you\s+think|which\s+option)\b"#,
        options: [.caseInsensitive]
    )
    private static let zhQuestionPhraseRegex = try! NSRegularExpression(
        pattern: #"(?:是否可以|能否提供|能否确认|可否确认|请确认|什么时候|是否需要|请问|怎么看|麻烦确认)"#,
        options: []
    )
    private static let rhetoricalGreetingRegex = try! NSRegularExpression(
        pattern: #"^(?:hi[^.!?]*,?\s*)?(?:how\s+are\s+you|how'?s\s+it\s+going|hope\s+(?:you'?re|this\s+finds\s+you)\s+well|你好吗|最近怎么样)[?？!！.\s]*$"#,
        options: [.caseInsensitive]
    )
    private static let enDeadlineRegex = try! NSRegularExpression(
        pattern: #"\b(?:by\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday|tomorrow|eod|cob|noon|end\s+of\s+(?:day|week|month|quarter)|\d{1,2}[/-]\d{1,2}(?:[/-]\d{2,4})?|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+\d{1,2})|before\s+(?:monday|tuesday|wednesday|thursday|friday|tomorrow|eod|cob|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+\d{1,2}|\d{1,2}[/-]\d{1,2})|due\s+(?:on|by)|no\s+later\s+than|deadline|eod|cob)\b"#,
        options: [.caseInsensitive]
    )
    private static let zhDeadlineRegex = try! NSRegularExpression(
        pattern: #"(?:周[一二三四五六日天]前|下周[一二三四五六日天]|本?月底前|明天前|今晚前|今日前|截止|最晚|\d{1,2}月\d{1,2}[日号]前)"#,
        options: []
    )
    private static let amountRegex = try! NSRegularExpression(
        pattern: #"(?:^|[\s(（:：,，])(?:(?:US\$|\$|USD|CNY|RMB|¥|￥|€|EUR|£|GBP)\s*\d[\d,]*(?:\.\d+)?(?:\s*[kKmMbB]|万|千|亿)?|\d[\d,]*(?:\.\d+)?\s*(?:(?:USD|CNY|RMB|EUR|GBP)\b|美元|人民币|欧元|英镑|万元|元))"#,
        options: [.caseInsensitive]
    )
}
