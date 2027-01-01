import Foundation
import PlumeModels

/// Pure-Swift, zero-dependency aggregation, recurrence expansion, calendar grid,
/// filtering, Markdown export, and demo data engine for the Unified Schedule Hub.
public enum UnifiedScheduleCalendarEngine: Sendable {
    public static let maxRecurringInstancesPerSchedule = 64
    private static let secsPerMinute: Int64 = 60
    private static let secsPerDay: Int64 = 86_400

    // MARK: - Aggregation

    public static func buildEvents(
        meetings: [MeetingAgendaItem] = [],
        outboxItems: [OutboxItem] = [],
        recurringSchedules: [RecurringSchedule] = [],
        messages: [MessageSummary] = [],
        rangeStart: Date,
        rangeEnd: Date,
        now: Date = Date(),
        localeCode: String = "en",
        calendar: Calendar = .current
    ) -> [UnifiedScheduleEvent] {
        let nowTs = Int64(now.timeIntervalSince1970)
        var byId: [String: UnifiedScheduleEvent] = [:]

        let activeMeetings = meetings.filter {
            !$0.isDismissed && $0.rsvpState != .cancelled && $0.rsvpState != .declined && $0.startDate != nil
        }
        for mtg in activeMeetings {
            guard let start = mtg.startDate else { continue }
            let startTs = Int64(start.timeIntervalSince1970)
            let endTs = mtg.effectiveInterval.map { Int64($0.end.timeIntervalSince1970) }
            let hasOverlap = mtg.hasConflict || activeMeetings.contains {
                $0.id != mtg.id && intervalsOverlap(mtg.effectiveInterval, $0.effectiveInterval)
            }
            let subtitleParts = [mtg.organizer, mtg.platform.displayName(localeCode: localeCode)]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let event = UnifiedScheduleEvent(
                id: "meeting:\(mtg.id)",
                kind: .meeting,
                title: resolvedTitle(mtg.title, localeCode: localeCode),
                subtitle: subtitleParts.joined(separator: " · "),
                timestampTs: startTs,
                endTimestampTs: endTs,
                accountId: mtg.accountId,
                messageId: mtg.sourceMessageId,
                joinUrl: mtg.verifiedJoinUrl?.absoluteString,
                isOverdue: false,
                isConflict: hasOverlap,
                badgeText: mtg.rsvpState.localizedTitle(localeCode: localeCode),
                isSample: mtg.isSample
            )
            byId[event.id] = byId[event.id] ?? event
        }

        for item in outboxItems {
            guard let sendTs = item.sendAtTs,
                  item.status != .sent, item.status != .archivedInSent, item.status != .canceled else {
                continue
            }
            let recipients = item.to.map(\.address).filter { !$0.isEmpty }.joined(separator: ", ")
            let event = UnifiedScheduleEvent(
                id: "scheduled:\(item.id)",
                kind: .scheduledSend,
                title: resolvedTitle(item.subject, localeCode: localeCode),
                subtitle: recipients.isEmpty ? item.accountId : recipients,
                timestampTs: sendTs,
                accountId: item.accountId,
                outboxId: item.id,
                isOverdue: sendTs < nowTs || item.status == .failed,
                badgeText: item.status.localizedTitle(localeCode: localeCode)
            )
            byId[event.id] = byId[event.id] ?? event
        }

        for schedule in recurringSchedules {
            let occurrences = expandRecurringOccurrences(
                schedule: schedule, rangeStart: rangeStart, rangeEnd: rangeEnd, maxInstances: maxRecurringInstancesPerSchedule
            )
            let summaryLabel = schedule.cadenceSummary(localeCode: localeCode)
            let titleSource = schedule.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? schedule.subject : schedule.title
            for occTs in occurrences {
                let event = UnifiedScheduleEvent(
                    id: "recurring:\(schedule.id):\(occTs)",
                    kind: .recurringSend,
                    title: resolvedTitle(titleSource, localeCode: localeCode),
                    subtitle: summaryLabel,
                    timestampTs: occTs,
                    accountId: schedule.accountId,
                    recurringId: schedule.id,
                    isOverdue: schedule.nextRunTs == occTs && occTs < nowTs,
                    badgeText: schedule.cadence.localizedTitle(localeCode: localeCode)
                )
                byId[event.id] = byId[event.id] ?? event
            }
        }

        for msg in messages {
            guard !msg.id.isEmpty, !msg.isDraft else { continue }
            let lowerFolder = msg.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lowerFolder == "trash" || lowerFolder == "spam" || lowerFolder == "junk" { continue }
            let senderLabel = (msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? (msg.from.name ?? msg.from.address) : msg.from.address

            if let snoozeTs = msg.snoozeUntilTs {
                let event = UnifiedScheduleEvent(
                    id: "snooze:\(msg.id):\(snoozeTs)", kind: .snoozeWake,
                    title: resolvedTitle(msg.subject, localeCode: localeCode), subtitle: senderLabel,
                    timestampTs: snoozeTs, accountId: msg.accountId, messageId: msg.id,
                    isOverdue: snoozeTs <= nowTs
                )
                byId[event.id] = byId[event.id] ?? event
            }
            if let followUpTs = msg.followUpAtTs {
                let event = UnifiedScheduleEvent(
                    id: "followup:\(msg.id):\(followUpTs)", kind: .followUpDue,
                    title: resolvedTitle(msg.subject, localeCode: localeCode), subtitle: senderLabel,
                    timestampTs: followUpTs, accountId: msg.accountId, messageId: msg.id,
                    isOverdue: followUpTs <= nowTs
                )
                byId[event.id] = byId[event.id] ?? event
            }
        }

        return sortEvents(Array(byId.values))
    }

    // MARK: - Recurring Schedule Expansion

    /// Expands a `RecurringSchedule` across `[rangeStart, rangeEnd]` up to `maxInstances` (capped at 64),
    /// prioritizing `nextRunTs` when set and truncating at `endAtTs` / `maxRuns`.
    public static func expandRecurringOccurrences(
        schedule: RecurringSchedule,
        rangeStart: Date,
        rangeEnd: Date,
        maxInstances: Int = maxRecurringInstancesPerSchedule
    ) -> [Int64] {
        let cap = min(max(0, maxInstances), maxRecurringInstancesPerSchedule)
        let rangeStartTs = Int64(rangeStart.timeIntervalSince1970)
        let rangeEndTs = Int64(rangeEnd.timeIntervalSince1970)

        guard cap > 0, rangeEndTs >= rangeStartTs, schedule.enabled, !schedule.isCompleted,
              (0...23).contains(schedule.hour), (0...59).contains(schedule.minute),
              (-720...840).contains(schedule.tzOffsetMinutes) else {
            return []
        }

        var results: [Int64] = []
        var simRunCount = schedule.runCount
        var cursor: Int64

        if let nextRunTs = schedule.nextRunTs {
            if let endAtTs = schedule.endAtTs, nextRunTs > endAtTs { return [] }
            if nextRunTs > rangeEndTs { return [] }
            if nextRunTs >= rangeStartTs {
                results.append(nextRunTs)
                simRunCount += 1
                cursor = nextRunTs
            } else {
                cursor = nextRunTs
                simRunCount += 1
                var guardSteps = 0
                while guardSteps < 2_048 {
                    guardSteps += 1
                    guard let candidate = computeNextRunTs(
                        schedule: schedule, simulatedRunCount: simRunCount, afterTs: cursor
                    ) else { return results }
                    if candidate > rangeEndTs { return results }
                    cursor = candidate
                    simRunCount += 1
                    if candidate >= rangeStartTs {
                        results.append(candidate)
                        break
                    }
                }
            }
        } else {
            cursor = rangeStartTs - 1
        }

        while results.count < cap {
            guard let candidate = computeNextRunTs(
                schedule: schedule, simulatedRunCount: simRunCount, afterTs: cursor
            ) else { break }
            if candidate > rangeEndTs { break }
            if candidate >= rangeStartTs { results.append(candidate) }
            cursor = candidate
            simRunCount += 1
        }
        return results
    }

    private static func computeNextRunTs(
        schedule: RecurringSchedule,
        simulatedRunCount: Int,
        afterTs: Int64
    ) -> Int64? {
        if let maxRuns = schedule.maxRuns, simulatedRunCount >= maxRuns { return nil }
        let localAfter = afterTs + Int64(schedule.tzOffsetMinutes) * secsPerMinute
        let localDays = floorDiv(localAfter, secsPerDay)

        let candidate: Int64
        switch schedule.cadence {
        case .daily:
            let today = localTimeToUtcTs(localDays, schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
            candidate = today > afterTs
                ? today : localTimeToUtcTs(localDays + 1, schedule.hour, schedule.minute, schedule.tzOffsetMinutes)

        case .weekdays:
            var dayCursor = localDays
            var found: Int64?
            for _ in 0..<14 {
                if (1...5).contains(isoWeekdayFromDays(dayCursor)) {
                    let ts = localTimeToUtcTs(dayCursor, schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
                    if ts > afterTs { found = ts; break }
                }
                dayCursor += 1
            }
            guard let resolved = found else { return nil }
            candidate = resolved

        case .weekly:
            let targetWd = min(max(schedule.weekday ?? 1, 1), 7)
            var delta = floorMod(targetWd - isoWeekdayFromDays(localDays), 7)
            let ts = localTimeToUtcTs(localDays + Int64(delta), schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
            if ts > afterTs { candidate = ts } else {
                delta += 7
                candidate = localTimeToUtcTs(localDays + Int64(delta), schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
            }

        case .biweekly:
            let targetWd = min(max(schedule.weekday ?? 1, 1), 7)
            var delta = floorMod(targetWd - isoWeekdayFromDays(localDays), 7)
            let ts = localTimeToUtcTs(localDays + Int64(delta), schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
            if ts > afterTs { candidate = ts } else {
                delta += 14
                candidate = localTimeToUtcTs(localDays + Int64(delta), schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
            }

        case .monthly:
            let targetDom = min(max(schedule.dayOfMonth ?? 1, 1), 31)
            var (year, month, _) = civilFromDays(localDays)
            var found: Int64?
            for _ in 0..<24 {
                let day = min(targetDom, daysInMonth(year: year, month: month))
                let ts = localTimeToUtcTs(daysFromCivil(year: year, month: month, day: day), schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
                if ts > afterTs { found = ts; break }
                (year, month) = nextYearMonth(year: year, month: month)
            }
            guard let resolved = found else { return nil }
            candidate = resolved

        case .lastDayOfMonth:
            var (year, month, _) = civilFromDays(localDays)
            var found: Int64?
            for _ in 0..<24 {
                let lastDay = daysInMonth(year: year, month: month)
                let ts = localTimeToUtcTs(daysFromCivil(year: year, month: month, day: lastDay), schedule.hour, schedule.minute, schedule.tzOffsetMinutes)
                if ts > afterTs { found = ts; break }
                (year, month) = nextYearMonth(year: year, month: month)
            }
            guard let resolved = found else { return nil }
            candidate = resolved
        }

        if let endAtTs = schedule.endAtTs, candidate > endAtTs { return nil }
        return candidate
    }

    // MARK: - Week, Month Grid & Summaries

    public static func buildWeekDays(
        anchorDate: Date,
        events: [UnifiedScheduleEvent],
        calendar: Calendar = .current
    ) -> [UnifiedScheduleDaySummary] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: anchorDate)?.start ?? calendar.startOfDay(for: anchorDate)
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { return nil }
            return summarizeDay(day, events: events, calendar: calendar)
        }
    }

    /// Always returns 42 cells (7x6 grid) covering the month containing `monthAnchor`.
    public static func buildMonthGrid(
        monthAnchor: Date,
        events: [UnifiedScheduleEvent],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [UnifiedScheduleMonthCell] {
        let monthComps = calendar.dateComponents([.year, .month], from: monthAnchor)
        let firstOfMonth = calendar.date(from: monthComps) ?? calendar.startOfDay(for: monthAnchor)
        let gridStart = calendar.dateInterval(of: .weekOfYear, for: firstOfMonth)?.start ?? calendar.startOfDay(for: firstOfMonth)
        let targetMonth = calendar.component(.month, from: firstOfMonth)
        let targetYear = calendar.component(.year, from: firstOfMonth)

        return (0..<42).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: gridStart) else { return nil }
            let dayStart = calendar.startOfDay(for: day)
            let comps = calendar.dateComponents([.year, .month, .day], from: dayStart)
            return UnifiedScheduleMonthCell(
                dayStart: dayStart,
                dayNumber: comps.day ?? 1,
                isCurrentMonth: comps.month == targetMonth && comps.year == targetYear,
                isToday: calendar.isDate(dayStart, inSameDayAs: now),
                summary: summarizeDay(dayStart, events: events, calendar: calendar)
            )
        }
    }

    public static func summarizeDay(
        _ dayStart: Date,
        events: [UnifiedScheduleEvent],
        calendar: Calendar = .current
    ) -> UnifiedScheduleDaySummary {
        let normalizedStart = calendar.startOfDay(for: dayStart)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: normalizedStart)
            ?? normalizedStart.addingTimeInterval(TimeInterval(secsPerDay))
        let startTs = Int64(normalizedStart.timeIntervalSince1970)
        let endTs = Int64(nextDay.timeIntervalSince1970)

        let dayEvents = sortEvents(events.filter { $0.timestampTs >= startTs && $0.timestampTs < endTs })
        var countsByKind: [UnifiedScheduleKind: Int] = [:]
        for event in dayEvents { countsByKind[event.kind, default: 0] += 1 }
        return UnifiedScheduleDaySummary(
            dayStart: normalizedStart, events: dayEvents, countsByKind: countsByKind,
            densityTier: UnifiedScheduleDensityTier.from(eventCount: dayEvents.count)
        )
    }

    public static func summarizeStats(
        events: [UnifiedScheduleEvent],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> UnifiedScheduleStats {
        var countsByKind: [UnifiedScheduleKind: Int] = [:]
        var todayCount = 0
        var overdueCount = 0
        var conflictCount = 0

        for event in events {
            countsByKind[event.kind, default: 0] += 1
            if calendar.isDate(event.date, inSameDayAs: now) { todayCount += 1 }
            if event.isOverdue { overdueCount += 1 }
            if event.isConflict { conflictCount += 1 }
        }
        return UnifiedScheduleStats(
            totalCount: events.count, todayCount: todayCount, overdueCount: overdueCount,
            conflictCount: conflictCount, countsByKind: countsByKind
        )
    }

    // MARK: - Filtering, Grouping & Markdown Export

    public static func filter(
        events: [UnifiedScheduleEvent],
        kinds: Set<UnifiedScheduleKind>,
        query: String,
        attentionOnly: Bool = false,
        localeCode: String = "en"
    ) -> [UnifiedScheduleEvent] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return events.filter { event in
            guard kinds.contains(event.kind) else { return false }
            if attentionOnly && !event.isOverdue && !event.isConflict { return false }
            if !trimmed.isEmpty && !event.matches(query: trimmed, localeCode: localeCode) { return false }
            return true
        }
    }

    public static func groupForAgenda(
        events: [UnifiedScheduleEvent],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [(section: UnifiedScheduleAgendaSection, events: [UnifiedScheduleEvent])] {
        let todayStart = calendar.startOfDay(for: now)
        let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: todayStart)
            ?? todayStart.addingTimeInterval(TimeInterval(secsPerDay))
        let dayAfterTomorrowStart = calendar.date(byAdding: .day, value: 2, to: todayStart)
            ?? todayStart.addingTimeInterval(TimeInterval(secsPerDay * 2))
        let weekHorizon = calendar.date(byAdding: .day, value: 7, to: todayStart)
            ?? todayStart.addingTimeInterval(TimeInterval(secsPerDay * 7))

        var buckets: [UnifiedScheduleAgendaSection: [UnifiedScheduleEvent]] = [:]
        for event in sortEvents(events) {
            let section: UnifiedScheduleAgendaSection
            if event.isOverdue { section = .overdue }
            else if event.date < tomorrowStart { section = .today }
            else if event.date < dayAfterTomorrowStart { section = .tomorrow }
            else if event.date < weekHorizon { section = .thisWeek }
            else { section = .later }
            buckets[section, default: []].append(event)
        }
        return UnifiedScheduleAgendaSection.allCases.compactMap { section in
            guard let list = buckets[section], !list.isEmpty else { return nil }
            return (section: section, events: list)
        }
    }

    public static func exportMarkdown(
        events: [UnifiedScheduleEvent],
        title: String,
        localeCode: String = "en",
        timeZone: TimeZone = .current
    ) -> String {
        let heading = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? UnifiedScheduleCalendarL10n.string("sched_hub.markdown.heading", localeCode: localeCode)
            : "# \(title.trimmingCharacters(in: .whitespacesAndNewlines))"
        let summaryLine = UnifiedScheduleCalendarL10n.format("sched_hub.markdown.summary", localeCode: localeCode, Int64(events.count))
        let openLabel = UnifiedScheduleCalendarL10n.string("sched_hub.markdown.open_in_plume", localeCode: localeCode)
        let overdueTag = UnifiedScheduleCalendarL10n.string("sched_hub.badge.overdue", localeCode: localeCode)
        let conflictTag = UnifiedScheduleCalendarL10n.string("sched_hub.badge.conflict", localeCode: localeCode)
        let posix = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_CN" : "en_US_POSIX")

        var lines: [String] = [heading, "", summaryLine, ""]
        for event in sortEvents(events) {
            let timeStr = PlumeDateFormatterPool.shared.string(
                from: event.date, dateFormat: "yyyy-MM-dd HH:mm", locale: posix, timeZone: timeZone
            )
            var tags: [String] = [event.kind.localizedTitle(localeCode: localeCode)]
            if event.isOverdue { tags.append(overdueTag) }
            if event.isConflict { tags.append(conflictTag) }
            let tagBlock = tags.map { "[\($0)]" }.joined(separator: " ")
            var line = "- **\(timeStr)** \(tagBlock) **\(event.title)**"
            if !event.subtitle.isEmpty { line += " — \(event.subtitle)" }
            if let msgId = event.messageId,
               let deepUrl = PlumeDeepLinkBuilder.messageURL(id: msgId, accountId: event.accountId)?.absoluteString {
                line += " ([\(openLabel)](\(deepUrl)))"
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Join URL Security Validation

    public static func validateJoinURL(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        for scalar in raw.unicodeScalars {
            if scalar.value == 0 || CharacterSet.controlCharacters.contains(scalar)
                || CharacterSet.whitespacesAndNewlines.contains(scalar) {
                return nil
            }
        }
        if let schemeEnd = raw.range(of: "://") {
            let afterScheme = raw[schemeEnd.upperBound...]
            let authority = afterScheme.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            if authority.contains("@") { return nil }
        }
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http", url.user == nil, url.password == nil else {
            return nil
        }
        let asciiHost = url.host?.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased() ?? ""
        let decodedHost = url.host(percentEncoded: false)?.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased() ?? asciiHost
        guard !asciiHost.isEmpty, !decodedHost.isEmpty else { return nil }
        if SuspiciousLinkInterceptor.isPunycodeOrHomographHost(asciiHost)
            || SuspiciousLinkInterceptor.isPunycodeOrHomographHost(decodedHost) {
            return nil
        }
        return url
    }

    // MARK: - Demo Showcase Data

    /// Generates 12+ bilingual realistic demo events across yesterday (overdue), today (with a meeting conflict),
    /// and the next 6 days covering all 5 `UnifiedScheduleKind` categories.
    public static func demoEvents(
        now: Date = Date(),
        calendar: Calendar = .current,
        localeCode: String = "en"
    ) -> [UnifiedScheduleEvent] {
        let zh = AppLanguage.from(code: localeCode) == .zhHans
        let todayStart = calendar.startOfDay(for: now)

        func ts(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Int64 {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: todayStart) ?? todayStart
            let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
            return Int64(date.timeIntervalSince1970)
        }

        let items: [UnifiedScheduleEvent] = [
            UnifiedScheduleEvent(
                id: "demo-sched-yesterday-followup", kind: .followUpDue,
                title: zh ? "法务合同签章跟进提醒" : "Legal Contract Countersign Follow-Up",
                subtitle: zh ? "李明律师 · legal@partner.cn" : "Legal Counsel · legal@partner.cn",
                timestampTs: ts(-1, 15, 30), accountId: "work", messageId: "demo-followup-1",
                isOverdue: true, badgeText: zh ? "逾期 1 天" : "1d overdue", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-yesterday-snooze", kind: .snoozeWake,
                title: zh ? "云服务账单续费确认" : "Cloud Billing Renewal Review",
                subtitle: "AWS Billing", timestampTs: ts(-1, 18, 0), accountId: "personal",
                messageId: "demo-snooze-1", isOverdue: true, isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-today-mtg-1", kind: .meeting,
                title: zh ? "Q1 架构评审会" : "Q1 Architecture Review",
                subtitle: zh ? "林知遥 · Zoom" : "Lin Zhiyao · Zoom",
                timestampTs: ts(0, 10, 0), endTimestampTs: ts(0, 11, 0), accountId: "work",
                messageId: "demo-meeting-msg-1", joinUrl: "https://zoom.us/j/98765432100",
                isConflict: true, badgeText: zh ? "待回复" : "Pending RSVP", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-today-mtg-2", kind: .meeting,
                title: zh ? "客户方案对齐（腾讯会议）" : "Partner Sync (Tencent Meeting)",
                subtitle: zh ? "王晨 · 腾讯会议" : "Chen Wang · Tencent Meeting",
                timestampTs: ts(0, 10, 30), endTimestampTs: ts(0, 11, 30), accountId: "personal",
                messageId: "demo-meeting-msg-2", joinUrl: "https://meeting.tencent.com/dm/318902441",
                isConflict: true, badgeText: zh ? "已接受" : "Accepted", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-today-scheduled", kind: .scheduledSend,
                title: zh ? "发送 Q1 迭代复盘纪要" : "Send Q1 Sprint Retrospective Notes",
                subtitle: "team@studio.example.com", timestampTs: ts(0, 14, 0), accountId: "work",
                outboxId: "demo-outbox-1", badgeText: zh ? "已定时" : "Scheduled", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-today-recurring", kind: .recurringSend,
                title: zh ? "每日研发站会汇总" : "Daily Engineering Standup Digest",
                subtitle: zh ? "每天 · 18:00" : "Daily · 18:00", timestampTs: ts(0, 18, 0),
                accountId: "work", recurringId: "demo-rec-daily", badgeText: zh ? "每天" : "Daily", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-today-snooze", kind: .snoozeWake,
                title: zh ? "机票行程单核对提醒" : "Flight Itinerary Check-in Wakeup",
                subtitle: "Cathay Pacific", timestampTs: ts(0, 20, 0), accountId: "personal",
                messageId: "demo-snooze-2", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d1-mtg", kind: .meeting,
                title: zh ? "macOS 发版门禁评审" : "macOS Release Gate Review",
                subtitle: "Sarah Jenkins · Google Meet", timestampTs: ts(1, 10, 0), endTimestampTs: ts(1, 11, 0),
                accountId: "gmail", messageId: "demo-meeting-msg-4",
                joinUrl: "https://meet.google.com/plume-arch-sync", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d1-followup", kind: .followUpDue,
                title: zh ? "向供应商确认报价有效期" : "Confirm Vendor Quote Expiry",
                subtitle: "procurement@vendor.io", timestampTs: ts(1, 15, 0), accountId: "work",
                messageId: "demo-followup-2", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d2-scheduled", kind: .scheduledSend,
                title: zh ? "客户季度账单提醒邮件" : "Client Quarterly Invoice Notice",
                subtitle: "billing@client.co", timestampTs: ts(2, 9, 30), accountId: "work",
                outboxId: "demo-outbox-2", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d3-recurring", kind: .recurringSend,
                title: zh ? "每周安全合规巡检简报" : "Weekly Security & Compliance Digest",
                subtitle: zh ? "每周 · 09:00" : "Weekly · 09:00", timestampTs: ts(3, 9, 0),
                accountId: "work", recurringId: "demo-rec-weekly", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d4-snooze", kind: .snoozeWake,
                title: zh ? "设计稿终版反馈唤醒" : "Final Design Critique Thread Wakeup",
                subtitle: "Alex Chen", timestampTs: ts(4, 11, 0), accountId: "work",
                messageId: "demo-snooze-3", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d5-mtg", kind: .meeting,
                title: zh ? "飞书产品路线图同步" : "Feishu Product Roadmap Sync",
                subtitle: zh ? "产品团队 · 飞书会议" : "Product Team · Feishu",
                timestampTs: ts(5, 16, 0), endTimestampTs: ts(5, 17, 0), accountId: "work",
                messageId: "demo-meeting-msg-3", joinUrl: "https://vc.feishu.cn/j/884129300", isSample: true
            ),
            UnifiedScheduleEvent(
                id: "demo-sched-d6-followup", kind: .followUpDue,
                title: zh ? "年度续约条款确认跟进" : "Annual Renewal Terms Follow-Up",
                subtitle: "account-mgr@saas.dev", timestampTs: ts(6, 10, 0), accountId: "gmail",
                messageId: "demo-followup-3", isSample: true
            ),
        ]
        return sortEvents(items)
    }

    // MARK: - Private Helpers

    private static func sortEvents(_ events: [UnifiedScheduleEvent]) -> [UnifiedScheduleEvent] {
        events.sorted { lhs, rhs in
            if lhs.timestampTs != rhs.timestampTs { return lhs.timestampTs < rhs.timestampTs }
            if lhs.kind.sortRank != rhs.kind.sortRank { return lhs.kind.sortRank < rhs.kind.sortRank }
            if lhs.title != rhs.title { return lhs.title < rhs.title }
            return lhs.id < rhs.id
        }
    }

    private static func intervalsOverlap(_ a: (start: Date, end: Date)?, _ b: (start: Date, end: Date)?) -> Bool {
        guard let a, let b else { return false }
        return a.start < b.end && b.start < a.end
    }

    private static func resolvedTitle(_ raw: String, localeCode: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? UnifiedScheduleCalendarL10n.string("sched_hub.fallback.untitled", localeCode: localeCode) : trimmed
    }

    private static func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
        let q = a / b
        return (a % b != 0 && ((a % b < 0) != (b < 0))) ? q - 1 : q
    }

    private static func floorMod(_ a: Int, _ b: Int) -> Int { ((a % b) + b) % b }

    private static func isoWeekdayFromDays(_ daysSinceEpoch: Int64) -> Int {
        Int(((daysSinceEpoch + 3) % 7 + 7) % 7) + 1
    }

    private static func localTimeToUtcTs(_ localDays: Int64, _ hour: Int, _ minute: Int, _ tzOffsetMinutes: Int) -> Int64 {
        (localDays * secsPerDay + Int64(hour) * 3_600 + Int64(minute) * 60) - Int64(tzOffsetMinutes) * secsPerMinute
    }

    private static func daysFromCivil(year: Int, month: Int, day: Int) -> Int64 {
        let y = year - (month <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let m = month + (month > 2 ? -3 : 9)
        let doy = (153 * m + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return Int64(era * 146_097 + doe - 719_468)
    }

    private static func civilFromDays(_ z: Int64) -> (year: Int, month: Int, day: Int) {
        let shifted = z + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let doe = Int(shifted - era * 146_097)
        let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365
        let y = yoe + Int(era) * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        return (y + (m <= 2 ? 1 : 0), m, d)
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2: return ((year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)) ? 29 : 28
        default: return 30
        }
    }

    private static func nextYearMonth(year: Int, month: Int) -> (Int, Int) {
        month == 12 ? (year + 1, 1) : (year, month + 1)
    }
}
