import Foundation
import PlumeModels

// MARK: - Domain Model

/// A single actionable checklist item extracted from an email or created by the user.
public struct EmailActionTask: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public var title: String
    public var dueHint: String?
    public var dueDateTs: Int64?
    public var isCompleted: Bool
    public var isUserCreated: Bool
    public var exportedToReminders: Bool

    public init(
        id: String,
        title: String,
        dueHint: String? = nil,
        dueDateTs: Int64? = nil,
        isCompleted: Bool = false,
        isUserCreated: Bool = false,
        exportedToReminders: Bool = false
    ) {
        self.id = id
        self.title = title
        self.dueHint = dueHint
        self.dueDateTs = dueDateTs
        self.isCompleted = isCompleted
        self.isUserCreated = isUserCreated
        self.exportedToReminders = exportedToReminders
    }
}

/// Snapshot of a message's persisted checklist record for cross-inbox aggregation.
public struct PersistedMessageTaskRecord: Sendable, Equatable {
    public let messageId: String
    public let tasks: [EmailActionTask]
    public let dismissedExtractedIds: Set<String>
    public let updatedAtTs: Int64

    public init(messageId: String, tasks: [EmailActionTask], dismissedExtractedIds: Set<String> = [], updatedAtTs: Int64 = 0) {
        self.messageId = messageId
        self.tasks = tasks
        self.dismissedExtractedIds = dismissedExtractedIds
        self.updatedAtTs = updatedAtTs
    }
}

// MARK: - Deterministic Bilingual Extractor

/// Zero-latency, dependency-free deterministic extractor that identifies high-confidence
/// English and Simplified Chinese action items and due-date hints from email content.
public enum EmailActionTaskExtractor: Sendable {
    public static let maxExtractedTasks = 6
    public static let maxTitleLength = 140
    private static let maxScanLength = 32_768
    private static let maxRawHtmlScanLength = maxScanLength * 4

    private static let automatedLocalPartSubstrings = [
        "noreply", "no-reply", "no_reply", "donotreply", "do-not-reply", "do_not_reply", "mailer-daemon",
    ]
    private static let automatedLocalPartExact: Set<String> = [
        "notifications", "notification", "automated", "autoreply", "auto-reply", "postmaster", "bounce", "bounces",
    ]
    private static let suppressedFolderTokens: Set<String> = [
        "trash", "deleted", "deleted items", "deleted messages", "bin", "draft", "drafts", "已删除", "废纸篓", "草稿箱",
    ]

    // MARK: - Precompiled Regexes

    private static let htmlBlockquoteRegex = try! NSRegularExpression(pattern: "(?is)<blockquote[^>]*>.*?</blockquote>")
    private static let htmlScriptStyleRegex = try! NSRegularExpression(pattern: "(?is)<(script|style)[^>]*>.*?</\\1>")
    private static let htmlListItemOpenRegex = try! NSRegularExpression(pattern: "(?i)<li\\b[^>]*>")
    private static let htmlBlockTagRegex = try! NSRegularExpression(pattern: "(?i)</?(br|p|div|tr|li|h[1-6])\\b[^>]*>")
    private static let htmlAnyTagRegex = try! NSRegularExpression(pattern: "<[^>]+>")
    private static let htmlHorizontalSpaceRegex = try! NSRegularExpression(pattern: "[ \\t\\r]+")
    private static let htmlBlankLinesRegex = try! NSRegularExpression(pattern: "\\n[ \\t]*\\n+")

    private static let enQuoteHeaderRegex = try! NSRegularExpression(pattern: "(?i)^on .+ wrote:\\s*$")
    private static let zhQuoteHeaderRegex = try! NSRegularExpression(pattern: "^在 .+ 写道[：:]\\s*$")
    private static let separatorQuoteHeaderRegex = try! NSRegularExpression(
        pattern: "(?i)^-{2,}\\s*(original message|forwarded message|原始邮件|转发的邮件)\\s*-{2,}\\s*$"
    )
    private static let signOffLineRegex = try! NSRegularExpression(
        pattern: "(?i)^(best|best regards|regards|kind regards|warm regards|thanks|thank you|cheers|sincerely|warmly|祝好|顺颂商祺|此致)[,，!！.]?$"
    )

    private static let completedCheckboxPrefixRegex = try! NSRegularExpression(pattern: "^(?:[-*]\\s*)?(?:\\[\\s*[xX]\\s*\\]|☑)\\s+")
    private static let openCheckboxPrefixRegex = try! NSRegularExpression(pattern: "^(?:[-*]\\s*)?(?:\\[\\s*\\]|☐)\\s+")
    private static let explicitTaskTagPrefixRegex = try! NSRegularExpression(
        pattern: "(?i)^(?:\\[?todo\\]?|action(?:\\s+required|\\s+item)?|next\\s+step|待办(?:事项)?|行动项)\\s*[:：]\\s*"
    )
    private static let bulletOrNumberPrefixRegex = try! NSRegularExpression(pattern: "^(?:[-*•]|\\d{1,2}[.)、]|[(（]\\d{1,2}[)）])\\s*")
    private static let metadataLabelPrefixRegex = try! NSRegularExpression(
        pattern: "(?i)^(?:时间|地点|会议链接|主题|发件人|收件人|抄送|日期|time|when|location|venue|where|meeting link|link|url|subject|from|to|cc|date)\\s*[:：]"
    )
    private static let sentenceSplitRegex = try! NSRegularExpression(
        pattern: "(?<=[。！？!?])\\s*|(?<=\\.)\\s+(?=[A-Z\\u4e00-\\u9fff])|(?<=[;；])\\s+"
    )

    private static let enActionVerbRegex = try! NSRegularExpression(
        pattern: "(?i)\\b(?:please|pls|could you|can you|would you|need to|needs to|required to|action required|action item|follow[\\s-]?up|make sure|remember to|don't forget|review|approve|confirm|send|reply|submit|schedule|sign|complete|update|verify|prepare|share|finalize|check|rsvp)\\b"
    )
    private static let zhActionVerbRegex = try! NSRegularExpression(
        pattern: "请|麻烦|需要你|需要您|务必|记得|别忘了|确认|审阅|审核|回复|提交|安排|跟进|核对|拍板|签字|签署|处理|补充|发送|提供|反馈|更新|完成|回我"
    )
    private static let listContextCueRegex = try! NSRegularExpression(
        pattern: "(?i)(?:need|please|action|todo|next\\s+step|follow[\\s-]?up|confirm|review|需要|请|如下|待办|细节|事项|确认|拍板|议程|agenda).*[:：]\\s*$"
    )
    private static let noiseClauseRegex = try! NSRegularExpression(
        pattern: "(?i)(?:please\\s+(?:ignore|disregard)|do\\s+not\\s+reply|if\\s+you\\s+(?:did\\s+not|didn't)\\s+(?:request|attempt)|unsubscribe|opt[\\s-]?out|如非本人操作|请勿回复|请忽略|请勿向他人泄露|点击退订|取消订阅)"
    )

    private static let enDueHintRegex = try! NSRegularExpression(
        pattern: "(?i)\\b((?:by|before|on|until|due(?:\\s+by)?)\\s+(?:eod|end\\s+of\\s+day|today|tonight|tomorrow|next\\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)|(?:this\\s+)?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)|\\d{4}-\\d{2}-\\d{2}|(?:jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\\s+\\d{1,2}(?:,?\\s*\\d{4})?|\\d{1,2}(?::\\d{2})?\\s*(?:am|pm)|\\d{1,2}:\\d{2}))\\b"
    )
    private static let zhDueHintRegex = try! NSRegularExpression(
        pattern: "(?:(?:今天|今日|明天|明日|后天|本周[一二三四五六日天]|下周[一二三四五六日天]|周[一二三四五六日天]|月底|\\d{4}年\\d{1,2}月\\d{1,2}日|\\d{1,2}月\\d{1,2}日)(?:\\s*(?:上午|下午|晚上|早|晚|下班)?\\s*(?:\\d{1,2}\\s*(?:[:：]\\d{2}|点(?:\\d{1,2}分?)?))?)?\\s*前)|(?:今天|明天|后天)\\s*(?:上午|下午|晚上)?\\s*\\d{1,2}(?:[:：]\\d{2}|\\s*点(?:\\d{1,2}分?)?)"
    )
    private static let isoDateRegex = try! NSRegularExpression(pattern: "\\d{4}-\\d{2}-\\d{2}")
    private static let enTimeRegex = try! NSRegularExpression(pattern: "(?i)(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?")
    private static let zhTimeRegex = try! NSRegularExpression(pattern: "\\d{1,2}(?:[:：]\\d{2}|\\s*点(?:\\d{1,2}分?)?)")

    // MARK: - Public API

    /// Returns `true` for drafts, OTPs, newsletters/promotions, automated senders, and trash/draft folders.
    public static func shouldSuppress(detail: MessageDetail) -> Bool {
        let summary = detail.summary
        if summary.isDraft || summary.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            return true
        }
        if summary.category == .promotions || summary.category == .newsletters || isSuppressedFolder(summary.folderPath) {
            return true
        }
        let fromAddr = summary.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = fromAddr.split(separator: "@", omittingEmptySubsequences: false)
        if parts.count == 2 {
            let localPart = String(parts[0])
            if automatedLocalPartExact.contains(localPart) || automatedLocalPartSubstrings.contains(where: { localPart.contains($0) }) {
                return true
            }
        }
        return false
    }

    /// Extracts up to 6 deduplicated, high-confidence action items from a `MessageDetail`.
    public static func extract(from detail: MessageDetail, referenceDate: Date = Date()) -> [EmailActionTask] {
        guard !shouldSuppress(detail: detail) else { return [] }
        return extract(
            subject: detail.summary.subject,
            textBody: detail.textBody,
            htmlBody: detail.sanitizedHtml ?? detail.htmlBody,
            referenceDate: referenceDate
        )
    }

    /// Extracts up to 6 deduplicated action items from raw subject and body text/HTML.
    public static func extract(
        subject: String,
        textBody: String,
        htmlBody: String? = nil,
        referenceDate: Date = Date()
    ) -> [EmailActionTask] {
        let strippedBody = stripQuotesAndSignature(from: normalizedBody(textBody: textBody, htmlBody: htmlBody))
        guard !strippedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        var tasks: [EmailActionTask] = []
        var seenKeys: Set<String> = []
        var inActionListContext = false

        for rawLine in strippedBody.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                inActionListContext = false
                continue
            }
            if trimmed.hasPrefix(">")
                || matchesRegex(completedCheckboxPrefixRegex, in: trimmed)
                || matchesRegex(metadataLabelPrefixRegex, in: trimmed) {
                continue
            }

            let isContextHeader = matchesRegex(listContextCueRegex, in: trimmed)
            let lineAnalysis = analyzePrefix(of: trimmed)
            if lineAnalysis.isListItem || lineAnalysis.hasExplicitMarker {
                appendIfActionable(
                    candidate: cleanTitle(lineAnalysis.content),
                    hasExplicitMarker: lineAnalysis.hasExplicitMarker,
                    inListContext: lineAnalysis.isListItem && inActionListContext,
                    referenceDate: referenceDate,
                    into: &tasks,
                    seenKeys: &seenKeys
                )
                if tasks.count >= maxExtractedTasks { break }
                continue
            }

            if isContextHeader {
                inActionListContext = true
                continue
            }

            for clause in splitIntoClauses(trimmed) {
                let sub = analyzePrefix(of: clause)
                appendIfActionable(
                    candidate: cleanTitle(sub.content),
                    hasExplicitMarker: sub.hasExplicitMarker,
                    inListContext: false,
                    referenceDate: referenceDate,
                    into: &tasks,
                    seenKeys: &seenKeys
                )
                if tasks.count >= maxExtractedTasks { break }
            }
            inActionListContext = isContextHeader
            if tasks.count >= maxExtractedTasks { break }
        }

        if tasks.isEmpty {
            let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if matchesRegex(explicitTaskTagPrefixRegex, in: trimmedSubject)
                || trimmedSubject.lowercased().contains("[action required]")
                || trimmedSubject.contains("【待办】") {
                let sub = analyzePrefix(of: trimmedSubject)
                appendIfActionable(
                    candidate: cleanTitle(sub.content),
                    hasExplicitMarker: true,
                    inListContext: false,
                    referenceDate: referenceDate,
                    into: &tasks,
                    seenKeys: &seenKeys
                )
            }
        }
        return tasks
    }

    /// Formats the checklist as standard Markdown with a `plume://message/<id>` origin link.
    public static func exportMarkdownChecklist(
        subject: String,
        messageId: String,
        accountId: String? = nil,
        tasks: [EmailActionTask]
    ) -> String {
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let displaySubject = cleanSubject.isEmpty ? "(No Subject)" : cleanSubject
        let deepLink = PlumeDeepLinkBuilder.messageURLString(id: messageId, accountId: accountId)
        var lines = ["### \(displaySubject) ([Plume](\(deepLink)))"]
        for task in tasks {
            let box = task.isCompleted ? "[x]" : "[ ]"
            if let due = task.dueHint, !due.isEmpty {
                lines.append("- \(box) \(task.title) (\(due))")
            } else {
                lines.append("- \(box) \(task.title)")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Extracts a human-readable due-date hint and best-effort timestamp relative to `referenceDate`.
    public static func extractDueInfo(
        from text: String,
        referenceDate: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> (hint: String?, timestamp: Int64?) {
        if let zhHint = firstMatch(zhDueHintRegex, in: text)?.trimmingCharacters(in: .whitespacesAndNewlines) {
            return (zhHint, resolveChineseDueTimestamp(hint: zhHint, referenceDate: referenceDate, calendar: calendar))
        }
        if let enHint = firstMatch(enDueHintRegex, in: text)?.trimmingCharacters(in: .whitespacesAndNewlines) {
            return (enHint, resolveEnglishDueTimestamp(hint: enHint, referenceDate: referenceDate, calendar: calendar))
        }
        return (nil, nil)
    }

    // MARK: - Internal Helpers

    public static func deterministicTaskId(forNormalizedTitle title: String) -> String {
        let normalized = title.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in normalized.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return "task-\(String(hash, radix: 16))"
    }

    static func normalizedBody(textBody: String, htmlBody: String?) -> String {
        let trimmedText = textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw: String
        if !trimmedText.isEmpty {
            raw = trimmedText
        } else if let htmlBody, !htmlBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            raw = stripHtmlTags(String(htmlBody.prefix(maxRawHtmlScanLength)))
        } else {
            raw = ""
        }
        return raw.count > maxScanLength ? String(raw.prefix(maxScanLength)) : raw
    }

    static func stripQuotesAndSignature(from text: String) -> String {
        var kept: [String] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if rawLine == "-- " || trimmed == "--" || trimmed == "---" || trimmed == "___" { break }
            if matchesRegex(enQuoteHeaderRegex, in: trimmed)
                || matchesRegex(zhQuoteHeaderRegex, in: trimmed)
                || matchesRegex(separatorQuoteHeaderRegex, in: trimmed)
                || matchesRegex(signOffLineRegex, in: trimmed) {
                break
            }
            if trimmed.hasPrefix(">") { continue }
            kept.append(rawLine)
        }
        return kept.joined(separator: "\n")
    }

    private static func stripHtmlTags(_ html: String) -> String {
        var text = replacingRegex(htmlScriptStyleRegex, in: html, with: " ")
        text = replacingRegex(htmlBlockquoteRegex, in: text, with: " ")
        text = replacingRegex(htmlListItemOpenRegex, in: text, with: "\n- ")
        text = replacingRegex(htmlBlockTagRegex, in: text, with: "\n")
        text = replacingRegex(htmlAnyTagRegex, in: text, with: " ")
        for (entity, replacement) in [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"),
            ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
        ] {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = replacingRegex(htmlHorizontalSpaceRegex, in: text, with: " ")
        text = replacingRegex(htmlBlankLinesRegex, in: text, with: "\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isSuppressedFolder(_ folderPath: String) -> Bool {
        let lower = folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if suppressedFolderTokens.contains(lower) { return true }
        return suppressedFolderTokens.contains { lower.hasSuffix("/\($0)") || lower.hasSuffix(":\($0)") }
    }

    private static func analyzePrefix(of line: String) -> (content: String, isListItem: Bool, hasExplicitMarker: Bool) {
        var current = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var hasExplicit = false
        var isList = false
        if let range = firstMatchRange(openCheckboxPrefixRegex, in: current) {
            current = String(current[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            hasExplicit = true
            isList = true
        } else if let range = firstMatchRange(bulletOrNumberPrefixRegex, in: current) {
            current = String(current[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            isList = true
        }
        if let range = firstMatchRange(explicitTaskTagPrefixRegex, in: current) {
            current = String(current[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            hasExplicit = true
        }
        return (current, isList, hasExplicit)
    }

    private static func splitIntoClauses(_ paragraph: String) -> [String] {
        let ns = paragraph as NSString
        let matches = sentenceSplitRegex.matches(in: paragraph, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [paragraph] }
        var result: [String] = []
        var cursor = 0
        for match in matches {
            let len = match.range.location - cursor
            if len > 0 {
                let piece = ns.substring(with: NSRange(location: cursor, length: len)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty { result.append(piece) }
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            let tail = ns.substring(from: cursor).trimmingCharacters(in: .whitespacesAndNewlines)
            if !tail.isEmpty { result.append(tail) }
        }
        return result
    }

    private static func appendIfActionable(
        candidate: String,
        hasExplicitMarker: Bool,
        inListContext: Bool,
        referenceDate: Date,
        into tasks: inout [EmailActionTask],
        seenKeys: inout Set<String>
    ) {
        guard tasks.count < maxExtractedTasks,
              isValidCandidateLength(candidate),
              !matchesRegex(noiseClauseRegex, in: candidate),
              !matchesRegex(metadataLabelPrefixRegex, in: candidate),
              !candidate.lowercased().hasPrefix("http://"),
              !candidate.lowercased().hasPrefix("https://") else { return }

        let isActionable = hasExplicitMarker
            || inListContext
            || matchesRegex(enActionVerbRegex, in: candidate)
            || matchesRegex(zhActionVerbRegex, in: candidate)
        guard isActionable else { return }

        let dedupKey = candidate.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard seenKeys.insert(dedupKey).inserted else { return }

        let due = extractDueInfo(from: candidate, referenceDate: referenceDate)
        tasks.append(EmailActionTask(
            id: deterministicTaskId(forNormalizedTitle: dedupKey),
            title: candidate,
            dueHint: due.hint,
            dueDateTs: due.timestamp
        ))
    }

    private static func isValidCandidateLength(_ text: String) -> Bool {
        guard text.count >= 4 else { return false }
        let hasCjk = text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        return hasCjk ? text.count >= 4 : text.split(whereSeparator: { $0.isWhitespace }).count >= 2
    }

    private static func cleanTitle(_ raw: String) -> String {
        var text = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r.。;；!！?？"))
        if text.count > maxTitleLength {
            let prefix = text.prefix(maxTitleLength - 1)
            if let lastSpace = prefix.lastIndex(of: " "),
               prefix.distance(from: prefix.startIndex, to: lastSpace) > maxTitleLength / 2 {
                text = String(prefix[..<lastSpace]) + "…"
            } else {
                text = String(prefix) + "…"
            }
        }
        return text
    }

    // MARK: - Due-Date Parsing

    private static func resolveEnglishDueTimestamp(hint: String, referenceDate: Date, calendar: Calendar) -> Int64? {
        let lower = hint.lowercased()
        var targetDate: Date? = nil
        if lower.contains("today") || lower.contains("tonight") || lower.contains("eod") || lower.contains("end of day") {
            targetDate = referenceDate
        } else if lower.contains("tomorrow") {
            targetDate = calendar.date(byAdding: .day, value: 1, to: referenceDate)
        } else if let iso = firstMatch(isoDateRegex, in: lower) {
            let p = iso.split(separator: "-").compactMap { Int($0) }
            if p.count == 3 { targetDate = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) }
        } else {
            let weekdays = [("sunday", 1), ("monday", 2), ("tuesday", 3), ("wednesday", 4), ("thursday", 5), ("friday", 6), ("saturday", 7)]
            for (name, wd) in weekdays where lower.contains(name) {
                targetDate = nextWeekday(wd, after: referenceDate, nextWeekOffset: lower.contains("next "), calendar: calendar)
                break
            }
        }

        var hour = 17, minute = 0
        if let timeMatch = firstMatch(enTimeRegex, in: lower), !lower.contains("-") {
            let parsed = parseEnglishTime(timeMatch)
            if let h = parsed.hour {
                hour = h
                minute = parsed.minute
                if targetDate == nil { targetDate = referenceDate }
            }
        }
        return buildDueTimestamp(baseDate: targetDate, hour: hour, minute: minute, calendar: calendar)
    }

    private static func resolveChineseDueTimestamp(hint: String, referenceDate: Date, calendar: Calendar) -> Int64? {
        var targetDate: Date? = nil
        if hint.contains("今天") || hint.contains("今日") {
            targetDate = referenceDate
        } else if hint.contains("明天") || hint.contains("明日") {
            targetDate = calendar.date(byAdding: .day, value: 1, to: referenceDate)
        } else if hint.contains("后天") {
            targetDate = calendar.date(byAdding: .day, value: 2, to: referenceDate)
        } else if hint.contains("月底"), let range = calendar.range(of: .day, in: .month, for: referenceDate) {
            var comps = calendar.dateComponents([.year, .month], from: referenceDate)
            comps.day = range.upperBound - 1
            targetDate = calendar.date(from: comps)
        } else {
            let weekdays = [("周日", 1), ("周天", 1), ("周一", 2), ("周二", 3), ("周三", 4), ("周四", 5), ("周五", 6), ("周六", 7)]
            for (name, wd) in weekdays where hint.contains(name) {
                targetDate = nextWeekday(wd, after: referenceDate, nextWeekOffset: hint.contains("下周"), calendar: calendar)
                break
            }
        }

        var hour = 17, minute = 0
        if let timeStr = firstMatch(zhTimeRegex, in: hint) {
            let digits = timeStr.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
            if let h = digits.first, (0...23).contains(h) {
                hour = (hint.contains("下午") || hint.contains("晚上")) && h < 12 ? h + 12 : h
                if digits.count >= 2, (0...59).contains(digits[1]) { minute = digits[1] }
                if targetDate == nil { targetDate = referenceDate }
            }
        }
        return buildDueTimestamp(baseDate: targetDate, hour: hour, minute: minute, calendar: calendar)
    }

    private static func buildDueTimestamp(baseDate: Date?, hour: Int, minute: Int, calendar: Calendar) -> Int64? {
        guard let baseDate else { return nil }
        var comps = calendar.dateComponents([.year, .month, .day], from: baseDate)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps).map { Int64($0.timeIntervalSince1970) }
    }

    private static func nextWeekday(_ targetWeekday: Int, after referenceDate: Date, nextWeekOffset: Bool, calendar: Calendar) -> Date? {
        let currentWeekday = calendar.component(.weekday, from: referenceDate)
        var delta = (targetWeekday - currentWeekday + 7) % 7
        if delta == 0 { delta = 7 }
        if nextWeekOffset && delta < 7 { delta += 7 }
        return calendar.date(byAdding: .day, value: delta, to: referenceDate)
    }

    private static func parseEnglishTime(_ token: String) -> (hour: Int?, minute: Int) {
        let lower = token.lowercased()
        let digits = lower.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        guard var hour = digits.first, (0...23).contains(hour) else { return (nil, 0) }
        let minute = (digits.count >= 2 && digits[1] <= 59) ? digits[1] : 0
        if lower.contains("pm") && hour < 12 { hour += 12 }
        else if lower.contains("am") && hour == 12 { hour = 0 }
        else if !lower.contains("am") && !lower.contains("pm") && !lower.contains(":") { return (nil, 0) }
        return (hour, minute)
    }

    private static func matchesRegex(_ regex: NSRegularExpression, in text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
    }

    private static func firstMatch(_ regex: NSRegularExpression, in text: String) -> String? {
        firstMatchRange(regex, in: text).map { String(text[$0]) }
    }

    private static func firstMatchRange(_ regex: NSRegularExpression, in text: String) -> Range<String.Index>? {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, range: nsRange).flatMap { Range($0.range, in: text) }
    }

    private static func replacingRegex(_ regex: NSRegularExpression, in text: String, with replacement: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text), withTemplate: replacement)
    }
}

// MARK: - Thread-Safe Per-Message Store

/// Thread-safe local persistence store for per-message action checklists,
/// respecting `PLUME_HOME` and `--demo` directory isolation.
public final class EmailActionTaskStore: @unchecked Sendable {
    private struct MessageRecord: Codable {
        var messageId: String
        var tasks: [EmailActionTask]
        var dismissedExtractedIds: Set<String>
        var updatedAtTs: Int64
    }

    private struct PersistedPayload: Codable {
        var version: Int = 1
        var records: [String: MessageRecord]
    }

    private let lock = NSLock()
    public let storageURL: URL
    private var records: [String: MessageRecord] = [:]

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines), !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true).appendingPathComponent("action-tasks.json")
        }
        if isDemoMode || commandLineArguments.contains("--demo") {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-demo-\(pid)", isDirectory: true)
                .appendingPathComponent("action-tasks.json")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent("PlumeMail", isDirectory: true).appendingPathComponent("action-tasks.json")
    }

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        loadFromDisk()
    }

    /// Merges freshly extracted items with persisted user edits, completions, and dismissals.
    public func tasks(for messageId: String, extracted: [EmailActionTask]) -> [EmailActionTask] {
        lock.lock()
        defer { lock.unlock() }
        guard let existing = records[messageId] else { return extracted }

        let persistedById = Dictionary(uniqueKeysWithValues: existing.tasks.map { ($0.id, $0) })
        var merged: [EmailActionTask] = []
        var seenIds: Set<String> = []

        for item in extracted where !existing.dismissedExtractedIds.contains(item.id) {
            if var saved = persistedById[item.id] {
                saved.dueHint = saved.dueHint ?? item.dueHint
                saved.dueDateTs = saved.dueDateTs ?? item.dueDateTs
                merged.append(saved)
            } else {
                merged.append(item)
            }
            seenIds.insert(item.id)
        }
        for saved in existing.tasks where saved.isUserCreated && !seenIds.contains(saved.id) {
            merged.append(saved)
            seenIds.insert(saved.id)
        }
        return merged
    }

    public func hasDismissedExtracted(for messageId: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !(records[messageId]?.dismissedExtractedIds.isEmpty ?? true)
    }

    /// Returns all persisted message task records ordered from most recently updated.
    public func allPersistedRecords() -> [PersistedMessageTaskRecord] {
        lock.lock()
        defer { lock.unlock() }
        return records.values
            .sorted { $0.updatedAtTs > $1.updatedAtTs }
            .map { PersistedMessageTaskRecord(messageId: $0.messageId, tasks: $0.tasks, dismissedExtractedIds: $0.dismissedExtractedIds, updatedAtTs: $0.updatedAtTs) }
    }

    @discardableResult
    public func toggleCompleted(messageId: String, taskId: String, currentTasks: [EmailActionTask]) -> [EmailActionTask] {
        mutateRecord(messageId: messageId, baseline: currentTasks) { record in
            if let idx = record.tasks.firstIndex(where: { $0.id == taskId }) {
                record.tasks[idx].isCompleted.toggle()
            }
        }
    }

    @discardableResult
    public func addTask(
        messageId: String,
        title: String,
        dueHint: String? = nil,
        dueDateTs: Int64? = nil,
        currentTasks: [EmailActionTask]
    ) -> [EmailActionTask] {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return currentTasks }
        let capped = trimmed.count > EmailActionTaskExtractor.maxTitleLength
            ? String(trimmed.prefix(EmailActionTaskExtractor.maxTitleLength)) : trimmed
        let due = (dueHint == nil && dueDateTs == nil) ? EmailActionTaskExtractor.extractDueInfo(from: capped) : (dueHint, dueDateTs)

        return mutateRecord(messageId: messageId, baseline: currentTasks) { record in
            record.tasks.append(EmailActionTask(
                id: "user-\(UUID().uuidString.lowercased())",
                title: capped,
                dueHint: due.0,
                dueDateTs: due.1,
                isUserCreated: true
            ))
        }
    }

    @discardableResult
    public func deleteTask(messageId: String, taskId: String, currentTasks: [EmailActionTask]) -> [EmailActionTask] {
        mutateRecord(messageId: messageId, baseline: currentTasks) { record in
            if let removed = record.tasks.first(where: { $0.id == taskId }), !removed.isUserCreated {
                record.dismissedExtractedIds.insert(removed.id)
            }
            record.tasks.removeAll { $0.id == taskId }
        }
    }

    @discardableResult
    public func markExported(messageId: String, taskIds: Set<String>, currentTasks: [EmailActionTask]) -> [EmailActionTask] {
        guard !taskIds.isEmpty else { return currentTasks }
        return mutateRecord(messageId: messageId, baseline: currentTasks) { record in
            for idx in record.tasks.indices where taskIds.contains(record.tasks[idx].id) {
                record.tasks[idx].exportedToReminders = true
            }
        }
    }

    @discardableResult
    public func resetExtracted(messageId: String, extracted: [EmailActionTask]) -> [EmailActionTask] {
        lock.lock()
        defer { lock.unlock() }
        let combined = extracted + (records[messageId]?.tasks.filter { $0.isUserCreated } ?? [])
        records[messageId] = MessageRecord(
            messageId: messageId,
            tasks: combined,
            dismissedExtractedIds: [],
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
        persistLocked()
        return combined
    }

    private func mutateRecord(
        messageId: String,
        baseline: [EmailActionTask],
        mutation: (inout MessageRecord) -> Void
    ) -> [EmailActionTask] {
        lock.lock()
        defer { lock.unlock() }
        var record = records[messageId] ?? MessageRecord(
            messageId: messageId,
            tasks: baseline,
            dismissedExtractedIds: [],
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
        let existingIds = Set(record.tasks.map(\.id))
        for item in baseline where !existingIds.contains(item.id) && !record.dismissedExtractedIds.contains(item.id) {
            record.tasks.append(item)
        }
        mutation(&record)
        record.updatedAtTs = Int64(Date().timeIntervalSince1970)
        records[messageId] = record
        persistLocked()
        return record.tasks
    }

    private func loadFromDisk() {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else { return }
        records = payload.records
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(version: 1, records: records)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: [.atomic])
    }
}
