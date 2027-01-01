import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

private func makeItem(
    id: String,
    sender: String = "Alice",
    subject: String = "Quarterly Review",
    summary: String = "Please review the attached deck.",
    urgency: BriefingUrgency = .normal,
    dateTs: Int64 = 1_798_710_000,
    isRead: Bool = false,
    isStarred: Bool = false,
    isSnoozed: Bool = false,
    isArchived: Bool = false
) -> BriefingItem {
    BriefingItem(
        messageId: id,
        senderName: sender,
        subject: subject,
        summary: summary,
        urgency: urgency,
        dateTs: dateTs,
        isRead: isRead,
        isStarred: isStarred,
        isSnoozed: isSnoozed,
        isArchived: isArchived
    )
}

@Test func briefingProgressCountsDeduplicatedItemsAndCompletion() {
    let briefing = AiDailyBriefingResult(
        headline: "Morning summary",
        generatedAtTs: 1_798_718_400,
        windowHours: 48,
        analyzedCount: 12,
        sections: [
            BriefingSection(
                kind: .urgentReplies,
                title: "Urgent Replies",
                items: [
                    makeItem(id: "m1", urgency: .high),
                    makeItem(id: "m2", urgency: .normal),
                ]
            ),
            BriefingSection(
                kind: .followUps,
                title: "Follow-ups",
                items: [
                    makeItem(id: "m2", urgency: .normal),
                    makeItem(id: "m3", urgency: .normal),
                ]
            ),
        ]
    )

    let initial = DailyBriefingActionEngine.progress(for: briefing, handledIds: [])
    #expect(initial.totalCount == 3)
    #expect(initial.handledCount == 0)
    #expect(initial.remainingCount == 3)
    #expect(initial.fraction == 0.0)
    #expect(!initial.isComplete)

    let partial = DailyBriefingActionEngine.progress(for: briefing, handledIds: ["m2", "unknown-id"])
    #expect(partial.totalCount == 3)
    #expect(partial.handledCount == 1)
    #expect(partial.remainingCount == 2)
    #expect(abs(partial.fraction - (1.0 / 3.0)) < 0.0001)
    #expect(!partial.isComplete)

    let done = DailyBriefingActionEngine.progress(for: briefing, handledIds: ["m1", "m2", "m3"])
    #expect(done.totalCount == 3)
    #expect(done.handledCount == 3)
    #expect(done.remainingCount == 0)
    #expect(done.fraction == 1.0)
    #expect(done.isComplete)

    let empty = AiDailyBriefingResult(
        headline: "All quiet",
        generatedAtTs: 1_798_718_400,
        windowHours: 24,
        analyzedCount: 0,
        sections: []
    )
    let emptyProgress = DailyBriefingActionEngine.progress(for: empty, handledIds: [])
    #expect(emptyProgress.totalCount == 0)
    #expect(emptyProgress.handledCount == 0)
    #expect(emptyProgress.remainingCount == 0)
    #expect(emptyProgress.fraction == 1.0)
    #expect(emptyProgress.isComplete)
}

@Test func visibleItemsAndUnhandledIdsFilterHandledEntries() {
    let section = BriefingSection(
        kind: .billsAndDeliveries,
        title: "Bills & Deliveries",
        items: [
            makeItem(id: "b1"),
            makeItem(id: "b2"),
            makeItem(id: "b2"),
            makeItem(id: "b3"),
        ]
    )

    let allVisible = DailyBriefingActionEngine.visibleItems(
        in: section,
        handledIds: ["b2"],
        hideHandled: false
    )
    #expect(allVisible.map(\.messageId) == ["b1", "b2", "b2", "b3"])

    let filteredVisible = DailyBriefingActionEngine.visibleItems(
        in: section,
        handledIds: ["b2"],
        hideHandled: true
    )
    #expect(filteredVisible.map(\.messageId) == ["b1", "b3"])

    let unhandled = DailyBriefingActionEngine.unhandledMessageIds(
        in: section,
        handledIds: ["b1"]
    )
    #expect(unhandled == ["b2", "b3"])
}

@Test func sectionBatchActionsRespectSectionKindAndHighUrgency() {
    let urgentSection = BriefingSection(
        kind: .urgentReplies,
        title: "Urgent Replies",
        items: [makeItem(id: "u1", urgency: .high)]
    )
    #expect(DailyBriefingActionEngine.supportsSectionArchive(kind: .urgentReplies) == false)
    #expect(DailyBriefingActionEngine.supportsSectionArchive(kind: .followUps) == false)
    #expect(DailyBriefingActionEngine.supportsSectionArchive(kind: .billsAndDeliveries) == true)
    #expect(DailyBriefingActionEngine.supportsSectionArchive(kind: .highlights) == true)
    #expect(DailyBriefingActionEngine.availableBatchActions(for: urgentSection, handledIds: []) == [.markRead])
    #expect(DailyBriefingActionEngine.archivableMessageIds(in: urgentSection, handledIds: []).isEmpty)

    let billsSection = BriefingSection(
        kind: .billsAndDeliveries,
        title: "Bills & Deliveries",
        items: [
            makeItem(id: "b1", urgency: .normal),
            makeItem(id: "b2", urgency: .high),
            makeItem(id: "b3", urgency: .low),
        ]
    )
    #expect(DailyBriefingActionEngine.archivableMessageIds(in: billsSection, handledIds: ["b1"]) == ["b3"])
    #expect(
        DailyBriefingActionEngine.availableBatchActions(for: billsSection, handledIds: []) == [.markRead, .archive]
    )
    #expect(
        DailyBriefingActionEngine.availableBatchActions(for: billsSection, handledIds: ["b1", "b2", "b3"]).isEmpty
    )
}

@Test func tomorrowMorningDateAlwaysResolvesNextCalendarDayAtNineAm() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 8 * 3600))

    let earlyMorning = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 7, minute: 15)))
    let afternoon = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 15, minute: 40)))
    let lateNight = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 55)))

    for sample in [earlyMorning, afternoon, lateNight] {
        let resolved = DailyBriefingActionEngine.tomorrowMorningDate(from: sample, calendar: calendar)
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: resolved)
        #expect(comps.year == 2027)
        #expect(comps.month == 1)
        #expect(comps.day == 1)
        #expect(comps.hour == 9)
        #expect(comps.minute == 0)
        #expect(comps.second == 0)
    }
}

@Test func renderMarkdownBriefingOutputsCheckboxesUrgencyAndDeepLinksInEnAndZh() {
    let briefing = AiDailyBriefingResult(
        headline: "Two replies needed before noon",
        generatedAtTs: 1_798_718_400,
        windowHours: 24,
        analyzedCount: 18,
        sections: [
            BriefingSection(
                kind: .urgentReplies,
                title: "Urgent Replies",
                items: [
                    makeItem(
                        id: "msg-101",
                        sender: "Lin Zhiyao",
                        subject: "Contract Sign-off",
                        summary: "Waiting for final approval.",
                        urgency: .high
                    ),
                    makeItem(
                        id: "msg-102",
                        sender: "Finance Bot",
                        subject: "",
                        summary: "Invoice #8841 attached.",
                        urgency: .normal
                    ),
                ]
            ),
            BriefingSection(
                kind: .highlights,
                title: "Highlights",
                items: []
            ),
        ]
    )

    let enMarkdown = DailyBriefingActionEngine.renderMarkdownBriefing(
        briefing: briefing,
        windowHours: 24,
        handledIds: ["msg-101"],
        localeCode: "en"
    )
    #expect(enMarkdown.contains("# Daily Inbox Briefing"))
    #expect(enMarkdown.contains("Window: Last 24h · Analyzed: 18 emails"))
    #expect(enMarkdown.contains("Catch-up progress: 1 / 2 handled"))
    #expect(enMarkdown.contains("## Urgent Replies (2)"))
    #expect(!enMarkdown.contains("## Highlights"))
    #expect(enMarkdown.contains("- [x] [Urgent] **Lin Zhiyao** — Contract Sign-off: Waiting for final approval. ([Open in Plume](plume://message/msg-101))"))
    #expect(enMarkdown.contains("- [ ] **Finance Bot** — (No Subject): Invoice #8841 attached. ([Open in Plume](plume://message/msg-102))"))

    let zhMarkdown = DailyBriefingActionEngine.renderMarkdownBriefing(
        briefing: briefing,
        windowHours: 24,
        handledIds: ["msg-101"],
        localeCode: "zh-Hans"
    )
    #expect(zhMarkdown.contains("# 每日收件箱简报"))
    #expect(zhMarkdown.contains("时间范围：过去 24 小时 · 已分析 18 封邮件"))
    #expect(zhMarkdown.contains("清零进度：已处理 1 / 2"))
    #expect(zhMarkdown.contains("- [x] [加急] **Lin Zhiyao** — Contract Sign-off: Waiting for final approval. ([在 Plume 中打开](plume://message/msg-101))"))
    #expect(zhMarkdown.contains("- [ ] **Finance Bot** — (无主题): Invoice #8841 attached. ([在 Plume 中打开](plume://message/msg-102))"))
}

@Test func dailyBriefingActionL10nEnAndZhParityAndPlaceholdersMatch() throws {
    let enKeys = Set(DailyBriefingActionL10n.enTable.keys)
    let zhKeys = Set(DailyBriefingActionL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = DailyBriefingActionL10n.enTable[key]!
        let zhVal = DailyBriefingActionL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}

@Test func briefingItemDecodesSnakeCaseStateFlagsAndDefaultsMissingFlagsToFalse() throws {
    let hydratedJSON = """
    {
      "message_id": "work:INBOX:42",
      "sender_name": "Alice",
      "subject": "Status Update",
      "summary": "All tasks complete.",
      "urgency": "high",
      "date_ts": 1798710000,
      "is_read": true,
      "is_starred": true,
      "is_snoozed": true,
      "is_archived": true
    }
    """.data(using: .utf8)!

    let hydrated = try JSONDecoder().decode(BriefingItem.self, from: hydratedJSON)
    #expect(hydrated.isRead)
    #expect(hydrated.isStarred)
    #expect(hydrated.isSnoozed)
    #expect(hydrated.isArchived)

    let legacyJSON = """
    {
      "message_id": "work:INBOX:43",
      "sender_name": "Bob",
      "subject": "Legacy Payload",
      "summary": "No triage flags present."
    }
    """.data(using: .utf8)!

    let legacy = try JSONDecoder().decode(BriefingItem.self, from: legacyJSON)
    #expect(!legacy.isRead)
    #expect(!legacy.isStarred)
    #expect(!legacy.isSnoozed)
    #expect(!legacy.isArchived)
}

@Test func initialOutcomeRespectsDeterministicPrecedence() {
    #expect(
        DailyBriefingActionEngine.initialOutcome(
            for: makeItem(id: "1", isRead: true, isStarred: true, isSnoozed: true, isArchived: true)
        ) == .archive
    )
    #expect(
        DailyBriefingActionEngine.initialOutcome(
            for: makeItem(id: "2", isRead: true, isStarred: true, isSnoozed: true, isArchived: false)
        ) == .snoozeTomorrow
    )
    #expect(
        DailyBriefingActionEngine.initialOutcome(
            for: makeItem(id: "3", isRead: true, isStarred: true, isSnoozed: false, isArchived: false)
        ) == .star
    )
    #expect(
        DailyBriefingActionEngine.initialOutcome(
            for: makeItem(id: "4", isRead: true, isStarred: false, isSnoozed: false, isArchived: false)
        ) == .markRead
    )
    #expect(
        DailyBriefingActionEngine.initialOutcome(
            for: makeItem(id: "5", isRead: false, isStarred: false, isSnoozed: false, isArchived: false)
        ) == nil
    )
}

@Test func hydratedOutcomesPopulatesFromBackendFlagsPreservesExistingAndSkipsBlankIds() {
    let briefing = AiDailyBriefingResult(
        headline: "Morning summary",
        generatedAtTs: 1_798_718_400,
        windowHours: 48,
        analyzedCount: 7,
        sections: [
            BriefingSection(
                kind: .urgentReplies,
                title: "Urgent Replies",
                items: [
                    makeItem(id: "m-archived", isRead: true, isArchived: true),
                    makeItem(id: "m-snoozed", isSnoozed: true),
                    makeItem(id: "m-starred", isRead: true, isStarred: true),
                ]
            ),
            BriefingSection(
                kind: .highlights,
                title: "Highlights",
                items: [
                    makeItem(id: "m-read", isRead: true),
                    makeItem(id: "m-unhandled"),
                    makeItem(id: "   ", isRead: true),
                    makeItem(id: "  m-trimmed  ", isRead: true),
                ]
            ),
        ]
    )

    let hydrated = DailyBriefingActionEngine.hydratedOutcomes(
        for: briefing,
        existing: [
            "m-starred": .markRead,
            "m-session-only": .archive,
        ]
    )

    #expect(hydrated["m-archived"] == .archive)
    #expect(hydrated["m-snoozed"] == .snoozeTomorrow)
    #expect(hydrated["m-starred"] == .markRead)
    #expect(hydrated["m-read"] == .markRead)
    #expect(hydrated["m-trimmed"] == .markRead)
    #expect(hydrated["m-session-only"] == .archive)
    #expect(hydrated["m-unhandled"] == nil)
    #expect(hydrated["   "] == nil)
    #expect(hydrated[""] == nil)
}
