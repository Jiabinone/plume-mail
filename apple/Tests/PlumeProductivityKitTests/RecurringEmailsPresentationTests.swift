import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func recurringStatusKindResolvesActivePausedAndCompleted() {
    let active = RecurringSchedule(id: "s-1", accountId: "work", enabled: true, maxRuns: 5, runCount: 2)
    #expect(RecurringEmailsPresentationModel.statusKind(for: active) == .active)
    #expect(RecurringScheduleStatusKind(schedule: active).badgeText(localeCode: "en") == "Active")
    #expect(RecurringScheduleStatusKind(schedule: active).badgeText(localeCode: "zh-Hans") == "运行中")
    #expect(RecurringScheduleStatusKind(schedule: active).allowsPauseResume == true)
    #expect(RecurringScheduleStatusKind.canTogglePause(for: active) == true)

    let paused = RecurringSchedule(id: "s-2", accountId: "work", enabled: false, maxRuns: 5, runCount: 2)
    #expect(RecurringEmailsPresentationModel.statusKind(for: paused) == .paused)
    #expect(RecurringScheduleStatusKind(schedule: paused).badgeText(localeCode: "en") == "Paused")
    #expect(RecurringScheduleStatusKind(schedule: paused).badgeText(localeCode: "zh-Hans") == "已暂停")
    #expect(RecurringScheduleStatusKind(schedule: paused).allowsPauseResume == true)
    #expect(RecurringScheduleStatusKind.canTogglePause(for: paused) == true)

    let completedDisabled = RecurringSchedule(id: "s-3", accountId: "work", enabled: false, maxRuns: 3, runCount: 3)
    #expect(RecurringEmailsPresentationModel.statusKind(for: completedDisabled) == .completed)
    #expect(RecurringScheduleStatusKind(schedule: completedDisabled).badgeText(localeCode: "en") == "Completed")
    #expect(RecurringScheduleStatusKind(schedule: completedDisabled).badgeText(localeCode: "zh-Hans") == "已完成")
    #expect(RecurringScheduleStatusKind(schedule: completedDisabled).allowsPauseResume == false)
    #expect(RecurringScheduleStatusKind.canTogglePause(for: completedDisabled) == false)

    // Completed schedule whose enabled flag is still true can still be paused.
    let completedEnabled = RecurringSchedule(id: "s-4", accountId: "work", enabled: true, maxRuns: 3, runCount: 3)
    #expect(RecurringScheduleStatusKind(schedule: completedEnabled) == .completed)
    #expect(RecurringScheduleStatusKind.canTogglePause(for: completedEnabled) == true)
}

@Test func recurringSidebarSummaryAggregatesCounts() {
    let schedules = [
        RecurringSchedule(id: "1", accountId: "work", enabled: true),
        RecurringSchedule(id: "2", accountId: "work", enabled: true, maxRuns: 10, runCount: 4),
        RecurringSchedule(id: "3", accountId: "work", enabled: false),
        RecurringSchedule(id: "4", accountId: "work", enabled: false, maxRuns: 2, runCount: 2),
    ]

    let summaryEn = RecurringEmailsPresentationModel.sidebarSummary(for: schedules, localeCode: "en")
    #expect(summaryEn.totalCount == 4)
    #expect(summaryEn.activeCount == 2)
    #expect(summaryEn.pausedCount == 1)
    #expect(summaryEn.completedCount == 1)
    #expect(summaryEn.countBadgeText == "4")
    #expect(summaryEn.activeBadgeText == "2 active")

    let summaryZh = RecurringEmailsPresentationModel.sidebarSummary(for: schedules, localeCode: "zh-Hans")
    #expect(summaryZh.countBadgeText == "4")
    #expect(summaryZh.activeBadgeText == "2 运行中")

    let empty = RecurringSidebarSummary(schedules: [], localeCode: "en")
    #expect(empty.totalCount == 0)
    #expect(empty.activeCount == 0)
    #expect(empty.countBadgeText == "0")
}

@Test func recurringFooterStateHandlesUnsavedSavedCompletedAndValidationStates() {
    // 1. Unsaved invalid draft
    let newDraft = RecurringSchedule(id: "", accountId: "work")
    let unsavedInvalid = RecurringEmailsPresentationModel.footerState(
        for: newDraft,
        isSaving: false,
        isRunningNow: false,
        validationError: "Please provide at least one valid recipient email.",
        localeCode: "en"
    )
    #expect(unsavedInvalid.secondaryActions.isEmpty)
    #expect(unsavedInvalid.primaryAction == RecurringFooterPrimaryAction(title: "Save Schedule", isDisabled: true))
    #expect(unsavedInvalid.showsValidationBanner == true)
    #expect(unsavedInvalid.validationMessage == "Please provide at least one valid recipient email.")

    // 2. Saved active valid draft
    let savedActive = RecurringSchedule(
        id: "sched-1",
        accountId: "work",
        title: "Weekly",
        to: [EmailAddress(address: "team@example.com")],
        subject: "Update",
        enabled: true
    )
    let savedValid = RecurringFooterState(
        schedule: savedActive,
        isSaving: false,
        isRunningNow: false,
        validationError: "   ",
        localeCode: "zh-Hans"
    )
    #expect(savedValid.showsValidationBanner == false)
    #expect(savedValid.validationMessage == nil)
    #expect(savedValid.primaryAction == RecurringFooterPrimaryAction(title: "保存排程", isDisabled: false))
    #expect(savedValid.secondaryActions.map(\.kind) == [.delete, .togglePause, .runNow])
    #expect(savedValid.secondaryActions[0].isDestructive == true)
    #expect(savedValid.secondaryActions[0].isDisabled == false)
    #expect(savedValid.secondaryActions[1].title == "暂停")
    #expect(savedValid.secondaryActions[1].isDisabled == false)
    #expect(savedValid.secondaryActions[2].title == "立即发送一次")
    #expect(savedValid.secondaryActions[2].isDisabled == false)

    // 3. Saved completed & paused schedule disables Resume while keeping Delete/Send Now available
    let savedCompleted = RecurringSchedule(
        id: "sched-2",
        accountId: "work",
        enabled: false,
        maxRuns: 3,
        runCount: 3
    )
    let completedState = RecurringFooterState(
        schedule: savedCompleted,
        isSaving: false,
        isRunningNow: true,
        validationError: nil,
        localeCode: "en"
    )
    #expect(completedState.secondaryActions[0].isDisabled == true)
    #expect(completedState.secondaryActions[1].title == "Resume")
    #expect(completedState.secondaryActions[1].isDisabled == true)
    #expect(completedState.secondaryActions[2].title == "Sending…")
    #expect(completedState.secondaryActions[2].isDisabled == true)

    // 4. Saving state disables primary & secondary actions
    let savingState = RecurringFooterState(
        schedule: savedActive,
        isSaving: true,
        isRunningNow: false,
        validationError: nil,
        localeCode: "en"
    )
    #expect(savingState.primaryAction == RecurringFooterPrimaryAction(title: "Saving…", isDisabled: true))
    #expect(savingState.secondaryActions.allSatisfy { $0.isDisabled })
}

@Test func recurringTimeFormatterFormatsOffsetsTimestampsRunCountsAndHints() {
    #expect(RecurringTimeFormatter.formatUTCOffset(0) == "UTC")
    #expect(RecurringTimeFormatter.formatUTCOffset(480) == "UTC+08:00")
    #expect(RecurringTimeFormatter.formatUTCOffset(330) == "UTC+05:30")
    #expect(RecurringTimeFormatter.formatUTCOffset(-300) == "UTC-05:00")

    let choices = RecurringTimeFormatter.timezoneChoices(including: 180)
    #expect(choices.contains(180))
    #expect(choices == choices.sorted())

    let unlimited = RecurringSchedule(id: "u", accountId: "work", enabled: true, maxRuns: nil, runCount: 4)
    #expect(RecurringTimeFormatter.runCountSummary(for: unlimited, localeCode: "en") == "Sent 4 times")
    #expect(RecurringTimeFormatter.runCountSummary(for: unlimited, localeCode: "zh-Hans") == "已发送 4 次")

    let limited = RecurringSchedule(id: "l", accountId: "work", enabled: false, maxRuns: 10, runCount: 4)
    #expect(RecurringTimeFormatter.runCountSummary(for: limited, localeCode: "en") == "Sent 4 / 10 times")
    #expect(RecurringTimeFormatter.runCountSummary(for: limited, localeCode: "zh-Hans") == "已发送 4 / 10 次")

    let formattedUtc = RecurringTimeFormatter.formatScheduledTimestamp(
        1_700_000_000,
        tzOffsetMinutes: 0,
        localeCode: "en"
    )
    #expect(formattedUtc.hasPrefix("2023-11-14"))
    #expect(formattedUtc.hasSuffix("22:13"))

    let formattedPlus8 = RecurringTimeFormatter.formatScheduledTimestamp(
        1_700_000_000,
        tzOffsetMinutes: 480,
        localeCode: "en"
    )
    #expect(formattedPlus8.hasPrefix("2023-11-15"))
    #expect(formattedPlus8.hasSuffix("06:13"))

    #expect(RecurringTimeFormatter.enabledStatusHint(for: unlimited, localeCode: "en") == "Runs automatically via local daemon Outbox")
    #expect(RecurringTimeFormatter.enabledStatusHint(for: limited, localeCode: "zh-Hans") == "已暂停 — 后台自动触发已挂起")
    let done = RecurringSchedule(id: "d", accountId: "work", enabled: false, maxRuns: 4, runCount: 4)
    #expect(RecurringTimeFormatter.enabledStatusHint(for: done, localeCode: "en") == "Completed — maximum send limit reached")
}

@Test func recurringEmailL10nParityAndNewKeysCheck() throws {
    let enKeys = Set(RecurringEmailL10n.enTable.keys)
    let zhKeys = Set(RecurringEmailL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(enKeys.contains("rec.sidebar.count_badge"))
    #expect(enKeys.contains("rec.sidebar.active_count"))
    #expect(enKeys.contains("rec.field.enabled_hint"))
    #expect(enKeys.contains("rec.field.enabled_paused_hint"))
    #expect(enKeys.contains("rec.field.enabled_completed_hint"))

    let formatRegex = try NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|ld|d|@|f|\\.\\d+f)")
    for key in enKeys.sorted() {
        let enVal = try #require(RecurringEmailL10n.enTable[key])
        let zhVal = try #require(RecurringEmailL10n.zhHansTable[key])
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enSpecs = formatRegex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal)).map {
            String(enVal[Range($0.range, in: enVal)!])
        }
        let zhSpecs = formatRegex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal)).map {
            String(zhVal[Range($0.range, in: zhVal)!])
        }
        #expect(enSpecs == zhSpecs, "Format specifier mismatch for key \(key): EN=\(enSpecs) ZH=\(zhSpecs)")
    }
}
