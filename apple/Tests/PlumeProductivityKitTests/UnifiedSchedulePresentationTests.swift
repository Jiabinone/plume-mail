import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Suite
struct UnifiedSchedulePresentationTests {
    @Test
    func badgeOrderingAndTrimmingInEnglishAndChinese() {
        let event = UnifiedScheduleEvent(
            id: "ev-1",
            kind: .meeting,
            title: "Architecture Sync",
            subtitle: "Zoom",
            timestampTs: 1_767_312_000,
            accountId: "work",
            messageId: "msg-1",
            joinUrl: "https://zoom.us/j/123456",
            isOverdue: true,
            isConflict: true,
            badgeText: "  Pending RSVP  ",
            isSample: true
        )

        let en = UnifiedScheduleCardPresentation(event: event, density: .compactSidePane, localeCode: "en")
        #expect(en.badges.map(\.id) == ["kind", "overdue", "conflict", "badgeText", "sample"])
        #expect(en.badges.map(\.tone) == [.kind, .danger, .warning, .subtle, .subtle])
        #expect(en.badges[0].text == "Meetings")
        #expect(en.badges[1].text == "Overdue")
        #expect(en.badges[2].text == "Conflict")
        #expect(en.badges[3].text == "Pending RSVP")
        #expect(en.badges[4].text == "Sample")

        let zh = UnifiedScheduleCardPresentation(event: event, density: .regular, localeCode: "zh-Hans")
        #expect(zh.badges.map(\.id) == ["kind", "overdue", "conflict", "badgeText", "sample"])
        #expect(zh.badges[0].text == "会议")
        #expect(zh.badges[1].text == "已逾期")
        #expect(zh.badges[2].text == "时间冲突")
        #expect(zh.badges[4].text == "示例")

        let whitespaceBadgeEvent = UnifiedScheduleEvent(
            id: "ev-2",
            kind: .snoozeWake,
            title: "Review Invoice",
            timestampTs: 1_767_312_000,
            badgeText: "   \n ",
            isSample: false
        )
        let minimal = UnifiedScheduleCardPresentation(event: whitespaceBadgeEvent, density: .regular, localeCode: "en")
        #expect(minimal.badges.map(\.id) == ["kind"])
    }

    @Test
    func actionResolutionCoversSafeUnsafeJoinScheduledRecurringAndEmailBackedEvents() {
        let safeMeeting = UnifiedScheduleEvent(
            id: "mtg-safe",
            kind: .meeting,
            title: "Safe Meeting",
            timestampTs: 1_767_312_000,
            messageId: "msg-safe",
            joinUrl: "https://meet.google.com/abc-defg-hij"
        )
        let safePres = UnifiedScheduleCardPresentation(event: safeMeeting, density: .compactSidePane, localeCode: "en")
        #expect(safePres.resolvedJoinURL?.absoluteString == "https://meet.google.com/abc-defg-hij")
        #expect(safePres.actions.map(\.kind) == [.joinMeeting, .openEmail])
        #expect(safePres.actions[0].isProminent == true)
        #expect(safePres.actions[1].isProminent == false)

        let unsafeMeeting = UnifiedScheduleEvent(
            id: "mtg-unsafe",
            kind: .meeting,
            title: "Unsafe Meeting",
            timestampTs: 1_767_312_000,
            messageId: "msg-unsafe",
            joinUrl: "https://user@evil.example.com/join"
        )
        let unsafePres = UnifiedScheduleCardPresentation(event: unsafeMeeting, density: .regular, localeCode: "en")
        #expect(unsafePres.resolvedJoinURL == nil)
        #expect(unsafePres.actions.map(\.kind) == [.unverifiedMeetingLink, .openEmail])
        #expect(unsafePres.actions[0].isProminent == false)

        let blankJoinMeeting = UnifiedScheduleEvent(
            id: "mtg-blank",
            kind: .meeting,
            title: "No Link Meeting",
            timestampTs: 1_767_312_000,
            joinUrl: "   "
        )
        let blankPres = UnifiedScheduleCardPresentation(event: blankJoinMeeting, density: .regular, localeCode: "en")
        #expect(blankPres.resolvedJoinURL == nil)
        #expect(blankPres.actions.isEmpty)

        let scheduled = UnifiedScheduleEvent(
            id: "sched-1",
            kind: .scheduledSend,
            title: "Send Weekly Update",
            timestampTs: 1_767_312_000,
            outboxId: "out-1"
        )
        let schedPres = UnifiedScheduleCardPresentation(event: scheduled, density: .compactSidePane, localeCode: "zh-Hans")
        #expect(schedPres.actions.map(\.kind) == [.viewScheduled])
        #expect(schedPres.actions[0].title == "前往定时发件")

        let recurring = UnifiedScheduleEvent(
            id: "rec-1",
            kind: .recurringSend,
            title: "Daily Digest",
            timestampTs: 1_767_312_000,
            recurringId: "rec-daily"
        )
        let recPres = UnifiedScheduleCardPresentation(event: recurring, density: .regular, localeCode: "en")
        #expect(recPres.actions.map(\.kind) == [.viewRecurring])
        #expect(recPres.actions[0].title == "Recurring Task")
    }

    @Test
    func cardDensityLayoutRulesDifferentiateRegularAndCompactSidePane() {
        let event = UnifiedScheduleEvent(
            id: "ev-density",
            kind: .followUpDue,
            title: "Follow up on annual renewal contract",
            timestampTs: 1_767_312_000,
            messageId: "msg-follow"
        )

        let regular = UnifiedScheduleCardPresentation(event: event, density: .regular, localeCode: "en")
        #expect(regular.isCompactPane == false)
        #expect(regular.stacksTitleAndTime == false)
        #expect(regular.stacksSubtitleAndActions == false)
        #expect(regular.placesAccountInMetadataRow == false)
        #expect(regular.titleLineLimit == 1)
        #expect(regular.subtitleLineLimit == 1)

        let compact = UnifiedScheduleCardPresentation(event: event, density: .compactSidePane, localeCode: "en")
        #expect(compact.isCompactPane == true)
        #expect(compact.stacksTitleAndTime == true)
        #expect(compact.stacksSubtitleAndActions == true)
        #expect(compact.placesAccountInMetadataRow == true)
        #expect(compact.titleLineLimit == 2)
        #expect(compact.subtitleLineLimit == 2)
    }

    @Test
    func toolbarPresentationTracksActiveFiltersAndInteractiveStats() {
        let stats = UnifiedScheduleStats(
            totalCount: 12,
            todayCount: 5,
            overdueCount: 2,
            conflictCount: 1,
            countsByKind: [.meeting: 4, .scheduledSend: 3, .recurringSend: 2, .snoozeWake: 2, .followUpDue: 1]
        )

        let unfiltered = UnifiedScheduleToolbarPresentation(
            stats: stats,
            selectedKinds: Set(UnifiedScheduleKind.allCases),
            attentionOnly: false,
            searchQuery: "   ",
            localeCode: "en"
        )
        #expect(unfiltered.isDefaultKindSelection == true)
        #expect(unfiltered.isSearchActive == false)
        #expect(unfiltered.activeFilterCount == 0)
        #expect(unfiltered.shouldShowResetButton == false)
        #expect(unfiltered.stats.map(\.kind) == [.today, .overdue, .conflicts])
        #expect(unfiltered.stats[0].text == "Today 5")
        #expect(unfiltered.stats[0].isInteractiveFilter == false)
        #expect(unfiltered.stats[1].text == "Overdue 2")
        #expect(unfiltered.stats[1].isAlertActive == true)
        #expect(unfiltered.stats[1].isInteractiveFilter == true)
        #expect(unfiltered.stats[1].isFilterSelected == false)
        #expect(unfiltered.stats[2].text == "Conflicts 1")
        #expect(unfiltered.stats[2].isAlertActive == true)

        let filtered = UnifiedScheduleToolbarPresentation(
            stats: stats,
            selectedKinds: [.meeting],
            attentionOnly: true,
            searchQuery: "Zoom",
            localeCode: "zh-Hans"
        )
        #expect(filtered.isDefaultKindSelection == false)
        #expect(filtered.isSearchActive == true)
        #expect(filtered.activeFilterCount == 3)
        #expect(filtered.shouldShowResetButton == true)
        #expect(filtered.stats[0].text == "今日 5")
        #expect(filtered.stats[1].isFilterSelected == true)
        #expect(filtered.stats[2].isFilterSelected == true)

        let zeroAlerts = UnifiedScheduleToolbarPresentation(
            stats: .empty,
            selectedKinds: Set(UnifiedScheduleKind.allCases),
            attentionOnly: false,
            searchQuery: "",
            localeCode: "en"
        )
        #expect(zeroAlerts.stats[1].isAlertActive == false)
        #expect(zeroAlerts.stats[2].isAlertActive == false)
    }

    @Test
    func l10nIncludesNewAttentionHintKeyInBothLocales() {
        #expect(Set(UnifiedScheduleCalendarL10n.enTable.keys) == Set(UnifiedScheduleCalendarL10n.zhHansTable.keys))
        let enHint = UnifiedScheduleCalendarL10n.string("sched_hub.a11y.filter_attention_hint", localeCode: "en")
        let zhHint = UnifiedScheduleCalendarL10n.string("sched_hub.a11y.filter_attention_hint", localeCode: "zh-Hans")
        #expect(!enHint.isEmpty && enHint != "sched_hub.a11y.filter_attention_hint")
        #expect(!zhHint.isEmpty && zhHint != "sched_hub.a11y.filter_attention_hint")
    }

    @Test
    func formattedTimeAndPeriodTitleHelpers() {
        let startTs: Int64 = 1_767_348_000 // 2026-01-02 10:00:00 UTC
        let endTs: Int64 = 1_767_351_600   // 2026-01-02 11:00:00 UTC
        let withEnd = UnifiedScheduleEvent(
            id: "fmt-1",
            kind: .meeting,
            title: "Sync",
            timestampTs: startTs,
            endTimestampTs: endTs
        )
        let withoutEnd = UnifiedScheduleEvent(
            id: "fmt-2",
            kind: .scheduledSend,
            title: "Send",
            timestampTs: startTs
        )

        let enLocale = Locale(identifier: "en_US")
        let singleTime = UnifiedScheduleCardPresentation.formattedTime(for: withoutEnd, includeDate: false, locale: enLocale)
        let rangeTime = UnifiedScheduleCardPresentation.formattedTime(for: withEnd, includeDate: false, locale: enLocale)
        let rangeWithDate = UnifiedScheduleCardPresentation.formattedTime(for: withEnd, includeDate: true, locale: enLocale)
        #expect(!singleTime.contains("–"))
        #expect(rangeTime.contains("–"))
        #expect(rangeWithDate.contains("–"))
        #expect(rangeWithDate.count > rangeTime.count)

        let anchor = Date(timeIntervalSince1970: TimeInterval(startTs))
        let weekDays = UnifiedScheduleCalendarEngine.buildWeekDays(anchorDate: anchor, events: [])
        let weekTitle = UnifiedScheduleToolbarPresentation.periodTitle(
            viewMode: .week, anchorDate: anchor, weekDays: weekDays, locale: enLocale
        )
        let monthTitle = UnifiedScheduleToolbarPresentation.periodTitle(
            viewMode: .month, anchorDate: anchor, weekDays: weekDays, locale: enLocale
        )
        #expect(weekTitle.contains("–"))
        #expect(!monthTitle.isEmpty)
        #expect(!monthTitle.contains("–"))
    }
}
