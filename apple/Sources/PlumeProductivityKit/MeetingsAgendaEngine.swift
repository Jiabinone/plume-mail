import Foundation
import PlumeModels

/// Pure-Swift, zero-token aggregation, conflict detection, and demo showcase engine
/// for the Cross-Inbox Meetings & Invites Agenda Hub.
public enum MeetingsAgendaEngine: Sendable {
    private static let urlRegex = try! NSRegularExpression(
        pattern: "https?://[^\\s<>\"'\\)\\]\u{3002}\u{FF0C}\u{FF1B}]+"
    )
    private static let meetingCodeRegex = try! NSRegularExpression(
        pattern: "(?i)(?:会议号|Meeting\\s*ID|Conference\\s*ID|Webinar\\s*ID|会议\\s*ID)\\s*[:：#]?\\s*([0-9][0-9\\-\\s]{6,18}[0-9])"
    )
    private static let passcodeRegex = try! NSRegularExpression(
        pattern: "(?i)(?:入会密码|会议密码|密码|Passcode|Password|PIN)\\s*[:：]?\\s*([A-Za-z0-9]{4,16})"
    )
    private static let isoDateTimeRangeRegex = try! NSRegularExpression(
        pattern: "(\\d{4}[-/]\\d{1,2}[-/]\\d{1,2})[\\sT,]+(\\d{1,2}:\\d{2})(?:\\s*[-–~至]\\s*(\\d{1,2}:\\d{2}))?"
    )
    private static let relativeTimeRangeRegex = try! NSRegularExpression(
        pattern: "(?i)(今天|今日|today|明天|明日|tomorrow)[^\\n\\d]{0,12}(\\d{1,2}:\\d{2})(?:\\s*[-–~至]\\s*(\\d{1,2}:\\d{2}))?"
    )
    private static let zoomPathIdRegex = try! NSRegularExpression(pattern: "/j/(\\d{9,12})")

    // MARK: - Aggregation

    public static func buildAgenda(
        from messages: [MessageSummary],
        details: [String: MessageDetail] = [:],
        rsvpOverrides: [String: MeetingRsvpState] = [:],
        dismissedIds: Set<String> = [],
        externalDayEvents: [CalendarDayEventSlot] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MeetingAgendaItem] {
        var byKey: [String: MeetingAgendaItem] = [:]
        var coveredMessages: Set<String> = []

        for msg in messages {
            guard !msg.id.isEmpty, !msg.isDraft else { continue }
            let lowerFolder = msg.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lowerFolder == "trash" || lowerFolder == "spam" || lowerFolder == "junk" {
                continue
            }

            let detail = details[msg.id]
            let combinedText = combinedBodyText(summary: msg, detail: detail)

            if let detail, !detail.calendarInvites.isEmpty {
                for invite in detail.calendarInvites {
                    guard let item = makeIcsItem(
                        from: invite,
                        message: msg,
                        combinedText: combinedText,
                        rsvpOverrides: rsvpOverrides,
                        dismissedIds: dismissedIds,
                        calendar: calendar
                    ) else {
                        continue
                    }
                    coveredMessages.insert(msg.id)
                    upsertItem(item, into: &byKey)
                }
            }

            if !coveredMessages.contains(msg.id),
               let textItem = makeTextItem(
                   from: msg,
                   combinedText: combinedText,
                   rsvpOverrides: rsvpOverrides,
                   dismissedIds: dismissedIds,
                   calendar: calendar
               ) {
                upsertItem(textItem, into: &byKey)
            }
        }

        let withConflicts = detectConflicts(
            items: Array(byKey.values),
            externalDayEvents: externalDayEvents
        )
        return sortChronologically(withConflicts, now: now)
    }

    // MARK: - Conflict Detection

    public static func detectConflicts(
        items: [MeetingAgendaItem],
        externalDayEvents: [CalendarDayEventSlot] = []
    ) -> [MeetingAgendaItem] {
        let busyExternal = externalDayEvents.filter {
            !$0.isAllDay && $0.isBusy && $0.endDate > $0.startDate
        }

        return items.map { current in
            guard current.rsvpState != .cancelled,
                  current.rsvpState != .declined,
                  !current.isDismissed,
                  let interval = current.effectiveInterval else {
                return current.withConflictingTitles([])
            }

            var titles: [String] = []
            var seenLower: Set<String> = []

            for other in items {
                guard other.id != current.id,
                      other.rsvpState != .cancelled,
                      other.rsvpState != .declined,
                      !other.isDismissed,
                      let otherInterval = other.effectiveInterval else {
                    continue
                }
                if interval.start < otherInterval.end && otherInterval.start < interval.end {
                    let trimmed = other.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let key = trimmed.lowercased()
                    if !trimmed.isEmpty, seenLower.insert(key).inserted {
                        titles.append(trimmed)
                    }
                }
            }

            for ext in busyExternal {
                guard interval.start < ext.endDate && ext.startDate < interval.end else {
                    continue
                }
                // Avoid flagging the exact same event already synced to Apple Calendar
                let sameTitle = ext.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(current.title.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                if sameTitle && abs(ext.startDate.timeIntervalSince(interval.start)) < 60 {
                    continue
                }
                let trimmed = ext.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = trimmed.lowercased()
                if !trimmed.isEmpty, seenLower.insert(key).inserted {
                    titles.append(trimmed)
                }
            }

            return current.withConflictingTitles(titles)
        }
    }

    // MARK: - Filtering & Summary

    public static func filter(
        items: [MeetingAgendaItem],
        bucket: MeetingAgendaBucket,
        query: String,
        showHidden: Bool = false,
        conflictsOnly: Bool = false,
        localeCode: String = "en",
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MeetingAgendaItem] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            if !showHidden && item.isDismissed {
                return false
            }
            if conflictsOnly && !item.hasConflict {
                return false
            }
            if !item.matches(bucket: bucket, now: now, calendar: calendar) {
                return false
            }
            if !trimmedQuery.isEmpty && !item.matches(query: trimmedQuery, localeCode: localeCode) {
                return false
            }
            return true
        }
    }

    public static func summarize(
        items: [MeetingAgendaItem],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> MeetingsAgendaSummary {
        var totalActive = 0
        var hiddenCount = 0
        var pendingRsvpCount = 0
        var todayCount = 0
        var conflictCount = 0
        var upcomingCount = 0
        var pastCount = 0

        for item in items {
            if item.isDismissed {
                hiddenCount += 1
                continue
            }
            totalActive += 1
            if item.hasConflict {
                conflictCount += 1
            }
            if item.matches(bucket: .needsRsvp, now: now, calendar: calendar) {
                pendingRsvpCount += 1
            }
            if item.matches(bucket: .today, now: now, calendar: calendar) {
                todayCount += 1
            }
            if item.matches(bucket: .upcoming, now: now, calendar: calendar) {
                upcomingCount += 1
            }
            if item.matches(bucket: .past, now: now, calendar: calendar) {
                pastCount += 1
            }
        }

        return MeetingsAgendaSummary(
            totalActive: totalActive,
            hiddenCount: hiddenCount,
            pendingRsvpCount: pendingRsvpCount,
            todayCount: todayCount,
            conflictCount: conflictCount,
            upcomingCount: upcomingCount,
            pastCount: pastCount
        )
    }

    // MARK: - Demo Showcase

    public static func demoShowcaseItems(
        now: Date = Date(),
        localeCode: String = "en"
    ) -> [MeetingAgendaItem] {
        let zh = AppLanguage.from(code: localeCode) == .zhHans
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: now)
        let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)

        // Ensure today's demo slots stay in the remaining window of `now`'s local calendar day
        let maxTodayStart = dayEnd.addingTimeInterval(-3_900)
        let slot1Start = min(now.addingTimeInterval(2_400), maxTodayStart)
        let slot1End = slot1Start.addingTimeInterval(3_600)

        let slot2Start = slot1Start.addingTimeInterval(1_800) // overlaps slot1 by 30m
        let slot2End = slot2Start.addingTimeInterval(3_600)

        let slot3Start = min(slot2End.addingTimeInterval(3_600), dayEnd.addingTimeInterval(-1_800))
        let slot3End = min(slot3Start.addingTimeInterval(2_700), dayEnd.addingTimeInterval(-60))

        let tomorrowStart = dayEnd.addingTimeInterval(10 * 3_600)
        let tomorrowEnd = tomorrowStart.addingTimeInterval(3_600)

        let yesterdayStart = dayStart.addingTimeInterval(-9 * 3_600)
        let yesterdayEnd = yesterdayStart.addingTimeInterval(2_700)

        let nowTs = Int64(now.timeIntervalSince1970)

        let raw: [MeetingAgendaItem] = [
            MeetingAgendaItem(
                id: "demo-meeting-rsvp-zoom",
                sourceMessageId: "demo-meeting-msg-1",
                accountId: "work",
                title: zh ? "Q1 产品架构评审会" : "Q1 Architecture Review",
                organizer: zh ? "林知遥" : "Lin Zhiyao",
                organizerEmail: "zhiyao.lin@studio.example.com",
                startDate: slot1Start,
                endDate: slot1End,
                location: zh ? "上海研发中心 5F 望江厅 / Zoom" : "Shanghai 5F / Zoom",
                platform: .zoom,
                verifiedJoinUrl: MeetingURLValidator.validate("https://zoom.us/j/98765432100"),
                meetingCode: "987 6543 2100",
                passcode: "202601",
                rsvpState: .pending,
                hasIcsInvite: true,
                calendarInvite: CalendarInvite(
                    uid: "demo-meeting-rsvp-zoom",
                    summary: zh ? "Q1 产品架构评审会" : "Q1 Architecture Review",
                    location: zh ? "上海研发中心 5F 望江厅 / Zoom" : "Shanghai 5F / Zoom",
                    conferenceUrl: "https://zoom.us/j/98765432100",
                    organizerName: zh ? "林知遥" : "Lin Zhiyao",
                    organizerEmail: "zhiyao.lin@studio.example.com",
                    startTs: Int64(slot1Start.timeIntervalSince1970),
                    endTs: Int64(slot1End.timeIntervalSince1970)
                ),
                isSample: true,
                receivedAt: nowTs - 600
            ),
            MeetingAgendaItem(
                id: "demo-meeting-today-tencent",
                sourceMessageId: "demo-meeting-msg-2",
                accountId: "personal",
                title: zh ? "客户需求对齐会（腾讯会议）" : "Partner Sync (Tencent Meeting)",
                organizer: zh ? "王晨" : "Chen Wang",
                organizerEmail: "chen.wang@partner.cn",
                startDate: slot2Start,
                endDate: slot2End,
                location: zh ? "腾讯会议线上房间" : "Tencent Meeting Room",
                platform: .tencentMeeting,
                verifiedJoinUrl: MeetingURLValidator.validate("https://meeting.tencent.com/dm/318902441"),
                meetingCode: "318-902-441",
                passcode: "8821",
                rsvpState: .accepted,
                hasIcsInvite: false,
                isSample: true,
                receivedAt: nowTs - 1_800
            ),
            MeetingAgendaItem(
                id: "demo-meeting-today-feishu",
                sourceMessageId: "demo-meeting-msg-3",
                accountId: "work",
                title: zh ? "设计系统与动效走查" : "Design System & Motion Critique",
                organizer: "Alex Chen",
                organizerEmail: "alex.chen@studio.example.com",
                startDate: slot3Start,
                endDate: slot3End,
                location: zh ? "飞书会议" : "Feishu / Lark Video",
                platform: .feishu,
                verifiedJoinUrl: MeetingURLValidator.validate("https://vc.feishu.cn/j/884129300"),
                meetingCode: "884 129 300",
                passcode: nil,
                rsvpState: .tentative,
                hasIcsInvite: false,
                isSample: true,
                receivedAt: nowTs - 3_600
            ),
            MeetingAgendaItem(
                id: "demo-meeting-upcoming-meet",
                sourceMessageId: "demo-meeting-msg-4",
                accountId: "gmail",
                title: zh ? "macOS 发版节奏与测试门禁复盘" : "macOS Release Cadence & QA Gate",
                organizer: "Sarah Jenkins",
                organizerEmail: "sarah@plume.dev",
                startDate: tomorrowStart,
                endDate: tomorrowEnd,
                location: "Google Meet",
                platform: .googleMeet,
                verifiedJoinUrl: MeetingURLValidator.validate("https://meet.google.com/plume-arch-sync"),
                meetingCode: "plume-arch-sync",
                passcode: nil,
                rsvpState: .pending,
                hasIcsInvite: true,
                calendarInvite: CalendarInvite(
                    uid: "demo-meeting-upcoming-meet",
                    summary: zh ? "macOS 发版节奏与测试门禁复盘" : "macOS Release Cadence & QA Gate",
                    conferenceUrl: "https://meet.google.com/plume-arch-sync",
                    organizerName: "Sarah Jenkins",
                    organizerEmail: "sarah@plume.dev",
                    startTs: Int64(tomorrowStart.timeIntervalSince1970),
                    endTs: Int64(tomorrowEnd.timeIntervalSince1970)
                ),
                isSample: true,
                receivedAt: nowTs - 7_200
            ),
            MeetingAgendaItem(
                id: "demo-meeting-past-teams",
                sourceMessageId: "demo-meeting-msg-5",
                accountId: "work",
                title: zh ? "Rust 异步同步引擎技术周会" : "Rust Sync Engine Weekly",
                organizer: "David Wu",
                organizerEmail: "david@partner.dev",
                startDate: yesterdayStart,
                endDate: yesterdayEnd,
                location: "Microsoft Teams",
                platform: .teams,
                verifiedJoinUrl: MeetingURLValidator.validate("https://teams.microsoft.com/l/meetup-join/plume-sync-weekly"),
                meetingCode: nil,
                passcode: nil,
                rsvpState: .accepted,
                hasIcsInvite: false,
                isSample: true,
                receivedAt: nowTs - 86_400
            ),
        ]

        return sortChronologically(detectConflicts(items: raw), now: now)
    }

    public static func mergeDemoShowcase(
        extracted: [MeetingAgendaItem],
        now: Date = Date(),
        localeCode: String = "en",
        rsvpOverrides: [String: MeetingRsvpState] = [:],
        dismissedIds: Set<String> = [],
        externalDayEvents: [CalendarDayEventSlot] = []
    ) -> [MeetingAgendaItem] {
        var byKey: [String: MeetingAgendaItem] = [:]
        var coveredTitles: Set<String> = []

        for item in extracted {
            var updated = item.withDismissed(dismissedIds.contains(item.id))
            if let override = rsvpOverrides[item.id] {
                updated = updated.withRsvpState(override)
            }
            byKey[updated.id] = updated
            coveredTitles.insert(normalizedTitleKey(updated.title))
        }

        for sample in demoShowcaseItems(now: now, localeCode: localeCode) {
            let titleKey = normalizedTitleKey(sample.title)
            if byKey[sample.id] == nil && !coveredTitles.contains(titleKey) {
                var updated = sample.withDismissed(dismissedIds.contains(sample.id))
                if let override = rsvpOverrides[sample.id] {
                    updated = updated.withRsvpState(override)
                }
                byKey[updated.id] = updated
            }
        }

        let withConflicts = detectConflicts(
            items: Array(byKey.values),
            externalDayEvents: externalDayEvents
        )
        return sortChronologically(withConflicts, now: now)
    }

    // MARK: - Private Extraction & Helpers

    private static func makeIcsItem(
        from invite: CalendarInvite,
        message: MessageSummary,
        combinedText: String,
        rsvpOverrides: [String: MeetingRsvpState],
        dismissedIds: Set<String>,
        calendar: Calendar
    ) -> MeetingAgendaItem? {
        let interval = CalendarConflictEngine.resolveEventInterval(for: invite, calendar: calendar)
        let title = firstNonEmpty(invite.summary, message.subject)
        guard !title.isEmpty else { return nil }

        let startTsKey = Int64(interval?.start.timeIntervalSince1970 ?? 0)
        let trimmedUid = invite.uid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let dedupKey = !trimmedUid.isEmpty
            ? "ics:\(trimmedUid)|\(startTsKey)"
            : "ics:\(normalizedTitleKey(title))|\(startTsKey)"

        let candidateUrls = [invite.conferenceUrl] + extractCandidateUrls(from: [invite.location, invite.description, combinedText].compactMap { $0 }.joined(separator: "\n"))
        let verifiedUrl = candidateUrls.compactMap { MeetingURLValidator.validate($0) }.first

        let platform = MeetingURLValidator.inferPlatform(
            url: verifiedUrl,
            text: [invite.location, invite.description, title, combinedText].compactMap { $0 }.joined(separator: "\n")
        )

        let metadataText = [invite.description, invite.location, combinedText].compactMap { $0 }.joined(separator: "\n")
        let meetingCode = extractMeetingCode(from: metadataText, joinUrl: verifiedUrl)
        let passcode = extractPasscode(from: metadataText)

        let attendeePartStat = resolveAttendeeStatus(invite: invite, recipientEmails: message.to.map(\.address))
        let baseRsvp = MeetingRsvpState.from(icsStatus: invite.status, attendeePartStat: attendeePartStat)
        let finalRsvp = rsvpOverrides[dedupKey] ?? (baseRsvp == .cancelled ? .cancelled : baseRsvp)

        let organizerName = firstNonEmpty(invite.organizerName, message.from.name, invite.organizerEmail, message.from.address)
        let organizerEmail = CalendarInviteHelper.singleSafeEmail(invite.organizerEmail) ?? message.from.address

        return MeetingAgendaItem(
            id: dedupKey,
            sourceMessageId: message.id,
            accountId: message.accountId,
            title: title,
            organizer: organizerName.isEmpty ? nil : organizerName,
            organizerEmail: organizerEmail,
            startDate: interval?.start,
            endDate: interval?.end,
            location: invite.location?.trimmingCharacters(in: .whitespacesAndNewlines),
            platform: platform,
            verifiedJoinUrl: verifiedUrl,
            meetingCode: meetingCode,
            passcode: passcode,
            rsvpState: finalRsvp,
            hasIcsInvite: true,
            calendarInvite: invite,
            conflictingTitles: [],
            isDismissed: dismissedIds.contains(dedupKey),
            isSample: false,
            receivedAt: message.dateTs
        )
    }

    private static func makeTextItem(
        from message: MessageSummary,
        combinedText: String,
        rsvpOverrides: [String: MeetingRsvpState],
        dismissedIds: Set<String>,
        calendar: Calendar
    ) -> MeetingAgendaItem? {
        let verifiedUrl = extractCandidateUrls(from: combinedText)
            .compactMap { MeetingURLValidator.validate($0) }
            .first
        let meetingCode = extractMeetingCode(from: combinedText, joinUrl: verifiedUrl)
        let passcode = extractPasscode(from: combinedText)

        let platform = MeetingURLValidator.inferPlatform(url: verifiedUrl, text: combinedText)

        // Require either a verified conferencing URL OR an explicit meeting code on a known platform
        guard verifiedUrl != nil || (meetingCode != nil && platform != .other) else {
            return nil
        }

        let title = message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = title.isEmpty ? platform.displayName(localeCode: "en") : title

        let parsedInterval = extractTimeInterval(
            from: combinedText,
            referenceDate: Date(timeIntervalSince1970: TimeInterval(message.dateTs)),
            calendar: calendar
        )

        let identityToken = meetingCode?.replacingOccurrences(of: " ", with: "").lowercased()
            ?? verifiedUrl?.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
            ?? normalizedTitleKey(resolvedTitle)
        let timeToken = parsedInterval.map { Int64($0.start.timeIntervalSince1970) } ?? message.dateTs
        let dedupKey = "text:\(platform.rawValue):\(identityToken)|\(timeToken)"

        let organizerName = firstNonEmpty(message.from.name, message.from.address)
        let rsvpState = rsvpOverrides[dedupKey] ?? .pending

        return MeetingAgendaItem(
            id: dedupKey,
            sourceMessageId: message.id,
            accountId: message.accountId,
            title: resolvedTitle,
            organizer: organizerName.isEmpty ? nil : organizerName,
            organizerEmail: message.from.address,
            startDate: parsedInterval?.start,
            endDate: parsedInterval?.end,
            location: platform.displayName(localeCode: "en"),
            platform: platform,
            verifiedJoinUrl: verifiedUrl,
            meetingCode: meetingCode,
            passcode: passcode,
            rsvpState: rsvpState,
            hasIcsInvite: false,
            calendarInvite: nil,
            conflictingTitles: [],
            isDismissed: dismissedIds.contains(dedupKey),
            isSample: false,
            receivedAt: message.dateTs
        )
    }

    private static func upsertItem(_ candidate: MeetingAgendaItem, into map: inout [String: MeetingAgendaItem]) {
        if let existing = map[candidate.id] {
            if candidate.hasIcsInvite && !existing.hasIcsInvite {
                map[candidate.id] = candidate
            } else if candidate.receivedAt > existing.receivedAt
                || (candidate.receivedAt == existing.receivedAt && candidate.sourceMessageId < existing.sourceMessageId) {
                map[candidate.id] = candidate
            }
        } else {
            map[candidate.id] = candidate
        }
    }

    private static func sortChronologically(_ items: [MeetingAgendaItem], now: Date) -> [MeetingAgendaItem] {
        items.sorted { lhs, rhs in
            let lhsPast = lhs.isPast(now: now)
            let rhsPast = rhs.isPast(now: now)
            if lhsPast != rhsPast {
                return !lhsPast
            }
            let lhsAnchor = lhs.startDate ?? Date(timeIntervalSince1970: TimeInterval(lhs.receivedAt))
            let rhsAnchor = rhs.startDate ?? Date(timeIntervalSince1970: TimeInterval(rhs.receivedAt))
            if lhsAnchor != rhsAnchor {
                return lhsPast ? (lhsAnchor > rhsAnchor) : (lhsAnchor < rhsAnchor)
            }
            if lhs.receivedAt != rhs.receivedAt {
                return lhs.receivedAt > rhs.receivedAt
            }
            return lhs.id < rhs.id
        }
    }

    private static func combinedBodyText(summary: MessageSummary, detail: MessageDetail?) -> String {
        let parts: [String] = [
            summary.subject,
            summary.snippet,
            detail?.textBody ?? "",
        ]
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func extractCandidateUrls(from text: String) -> [String] {
        let nsRange = NSRange(text.startIndex..., in: text)
        return urlRegex.matches(in: text, range: nsRange).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let raw = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]}>。，；"))
            return raw.isEmpty ? nil : raw
        }
    }

    private static func extractMeetingCode(from text: String, joinUrl: URL?) -> String? {
        let nsRange = NSRange(text.startIndex..., in: text)
        if let match = meetingCodeRegex.firstMatch(in: text, range: nsRange),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: text) {
            let code = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !code.isEmpty { return code }
        }
        if let url = joinUrl {
            let path = url.path
            let pathRange = NSRange(path.startIndex..., in: path)
            if let match = zoomPathIdRegex.firstMatch(in: path, range: pathRange),
               match.numberOfRanges > 1,
               let range = Range(match.range(at: 1), in: path) {
                return String(path[range])
            }
        }
        return nil
    }

    private static func extractPasscode(from text: String) -> String? {
        let nsRange = NSRange(text.startIndex..., in: text)
        guard let match = passcodeRegex.firstMatch(in: text, range: nsRange),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func extractTimeInterval(
        from text: String,
        referenceDate: Date,
        calendar: Calendar
    ) -> (start: Date, end: Date)? {
        let nsRange = NSRange(text.startIndex..., in: text)
        if let match = isoDateTimeRangeRegex.firstMatch(in: text, range: nsRange),
           let dateRange = Range(match.range(at: 1), in: text),
           let startRange = Range(match.range(at: 2), in: text) {
            let dateStr = String(text[dateRange]).replacingOccurrences(of: "/", with: "-")
            let startTimeStr = String(text[startRange])
            if let start = combineDateAndTime(dateString: dateStr, timeString: startTimeStr, calendar: calendar) {
                var end: Date?
                if match.numberOfRanges > 3,
                   match.range(at: 3).location != NSNotFound,
                   let endRange = Range(match.range(at: 3), in: text) {
                    end = combineDateAndTime(dateString: dateStr, timeString: String(text[endRange]), calendar: calendar)
                }
                let resolvedEnd = (end.flatMap { $0 > start ? $0 : nil }) ?? start.addingTimeInterval(1_800)
                return (start, resolvedEnd)
            }
        }

        if let match = relativeTimeRangeRegex.firstMatch(in: text, range: nsRange),
           let dayWordRange = Range(match.range(at: 1), in: text),
           let startRange = Range(match.range(at: 2), in: text) {
            let dayWord = String(text[dayWordRange]).lowercased()
            let dayOffset = (dayWord.contains("明") || dayWord == "tomorrow") ? 1 : 0
            let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: referenceDate) ?? referenceDate
            if let start = applyingTime(String(text[startRange]), toDay: targetDay, calendar: calendar) {
                var end: Date?
                if match.numberOfRanges > 3,
                   match.range(at: 3).location != NSNotFound,
                   let endRange = Range(match.range(at: 3), in: text) {
                    end = applyingTime(String(text[endRange]), toDay: targetDay, calendar: calendar)
                }
                let resolvedEnd = (end.flatMap { $0 > start ? $0 : nil }) ?? start.addingTimeInterval(1_800)
                return (start, resolvedEnd)
            }
        }

        return nil
    }

    private static func combineDateAndTime(dateString: String, timeString: String, calendar: Calendar) -> Date? {
        let dateParts = dateString.split(separator: "-").compactMap { Int($0) }
        let timeParts = timeString.split(separator: ":").compactMap { Int($0) }
        guard dateParts.count == 3, timeParts.count == 2 else { return nil }
        var comps = DateComponents()
        comps.calendar = calendar
        comps.timeZone = calendar.timeZone
        comps.year = dateParts[0]
        comps.month = dateParts[1]
        comps.day = dateParts[2]
        comps.hour = timeParts[0]
        comps.minute = timeParts[1]
        return calendar.date(from: comps)
    }

    private static func applyingTime(_ timeString: String, toDay day: Date, calendar: Calendar) -> Date? {
        let timeParts = timeString.split(separator: ":").compactMap { Int($0) }
        guard timeParts.count == 2 else { return nil }
        return calendar.date(bySettingHour: timeParts[0], minute: timeParts[1], second: 0, of: day)
    }

    private static func resolveAttendeeStatus(invite: CalendarInvite, recipientEmails: [String]) -> CalendarRsvpStatus? {
        let normalizedRecipients = Set(recipientEmails.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        if let matched = invite.attendees.first(where: { normalizedRecipients.contains($0.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }) {
            return matched.status
        }
        return invite.attendees.first?.status
    }

    private static func normalizedTitleKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func firstNonEmpty(_ values: String?...) -> String {
        for value in values {
            if let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }
}
