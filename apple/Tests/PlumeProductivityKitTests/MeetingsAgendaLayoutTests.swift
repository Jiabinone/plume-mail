import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func conflictCountLocalizationAndBadgeFormatting() {
    #expect(MeetingsAgendaL10n.enTable["meetings.badge.conflict_count"] == "%lld conflicts")
    #expect(MeetingsAgendaL10n.zhHansTable["meetings.badge.conflict_count"] == "%lld 个时间冲突")
    #expect(Set(MeetingsAgendaL10n.enTable.keys) == Set(MeetingsAgendaL10n.zhHansTable.keys))

    let singleConflictItem = MeetingAgendaItem(
        id: "m-single",
        sourceMessageId: "msg-single",
        accountId: "work",
        title: "Q1 Architecture Review",
        platform: .zoom,
        rsvpState: .pending,
        hasIcsInvite: true,
        conflictingTitles: ["Design Sync"]
    )

    let singleEn = MeetingsAgendaCardPresentation(item: singleConflictItem, localeCode: "en")
    let singleConflictBadgeEn = singleEn.badges.first { $0.kind == .conflict }
    #expect(singleConflictBadgeEn?.text == "Conflict: Design Sync")
    #expect(singleConflictBadgeEn?.tooltip == "Conflict: Design Sync")

    let multiConflictItem = MeetingAgendaItem(
        id: "m-multi",
        sourceMessageId: "msg-multi",
        accountId: "work",
        title: "Q1 Architecture Review",
        platform: .zoom,
        rsvpState: .accepted,
        conflictingTitles: ["Design Sync", "Product Roadmap", "Hiring Debrief"]
    )

    let multiEn = MeetingsAgendaCardPresentation(item: multiConflictItem, localeCode: "en")
    let multiConflictBadgeEn = multiEn.badges.first { $0.kind == .conflict }
    #expect(multiConflictBadgeEn?.text == "3 conflicts")
    #expect(multiConflictBadgeEn?.tooltip == "Conflicts (3): Design Sync, Product Roadmap, Hiring Debrief")

    let multiZh = MeetingsAgendaCardPresentation(item: multiConflictItem, localeCode: "zh-Hans")
    let multiConflictBadgeZh = multiZh.badges.first { $0.kind == .conflict }
    #expect(multiConflictBadgeZh?.text == "3 个时间冲突")
    #expect(multiConflictBadgeZh?.tooltip == "与 3 项冲突：Design Sync, Product Roadmap, Hiring Debrief")
}

@Test func cardBadgeOrderingLongSingleConflictAndMetadataDescriptors() {
    let longConflictTitle = "Cross-Functional Q3 Platform Reliability & Incident Retro"
    let item = MeetingAgendaItem(
        id: "m-long-conflict",
        sourceMessageId: "msg-long",
        accountId: "work",
        title: "Architecture Sync",
        organizer: "Lin Zhiyao",
        location: "Shanghai 5F / Zoom Room",
        platform: .feishu,
        meetingCode: "884 129 300",
        passcode: "202601",
        rsvpState: .tentative,
        hasIcsInvite: true,
        conflictingTitles: [longConflictTitle],
        isDismissed: true,
        isSample: true
    )

    let presentation = MeetingsAgendaCardPresentation(item: item, localeCode: "en")
    #expect(presentation.badges.map(\.kind) == [.platform, .rsvp, .conflict, .ics, .hidden])

    let conflictBadge = presentation.badges.first { $0.kind == .conflict }
    #expect(conflictBadge?.text.hasSuffix("…") == true)
    #expect(conflictBadge?.tooltip == "Conflict: \(longConflictTitle)")

    #expect(presentation.metadataItems.map(\.kind) == [.organizer, .location, .meetingCode, .passcode])
    #expect(presentation.metadataItems[0].text == "Organizer: Lin Zhiyao")
    #expect(presentation.metadataItems[1].text == "Shanghai 5F / Zoom Room")
    #expect(presentation.metadataItems[2].text == "ID: 884 129 300")
    #expect(presentation.metadataItems[2].isMonospaced == true)
    #expect(presentation.metadataItems[3].text == "Passcode: 202601")
    #expect(presentation.metadataItems[3].isMonospaced == true)
}

@Test func cardPrimaryAndSecondaryActionsRespectStateAndCredentials() throws {
    let joinUrl = try #require(MeetingURLValidator.validate("https://zoom.us/j/98765432100"))
    let activeWithPass = MeetingAgendaItem(
        id: "m-active",
        sourceMessageId: "msg-active",
        accountId: "work",
        title: "Zoom Review",
        platform: .zoom,
        verifiedJoinUrl: joinUrl,
        meetingCode: "987 6543 2100",
        passcode: "202601",
        rsvpState: .pending
    )

    let activeEn = MeetingsAgendaCardPresentation(item: activeWithPass, localeCode: "en")
    #expect(activeEn.isCancelled == false)
    #expect(activeEn.primaryActions == [
        .join(url: joinUrl),
        .copyCredentials(value: "987 6543 2100 (202601)", label: "Copy ID & Passcode"),
        .rsvp(label: "RSVP"),
    ])
    #expect(activeEn.secondaryActions == [
        .exportIcs(label: "Export .ics"),
        .openEmail(label: "Open Email"),
        .toggleHidden(isDismissed: false, label: "Hide", systemImage: "eye.slash"),
    ])

    let idOnlyCancelled = MeetingAgendaItem(
        id: "m-cancelled",
        sourceMessageId: "msg-cancelled",
        accountId: "work",
        title: "Cancelled Tencent Sync",
        platform: .tencentMeeting,
        meetingCode: "318-902-441",
        passcode: nil,
        rsvpState: .cancelled,
        isDismissed: true
    )

    let cancelledZh = MeetingsAgendaCardPresentation(item: idOnlyCancelled, localeCode: "zh-Hans")
    #expect(cancelledZh.isCancelled == true)
    #expect(cancelledZh.primaryActions == [
        .copyCredentials(value: "318-902-441", label: "复制会议号"),
    ])
    #expect(cancelledZh.secondaryActions == [
        .exportIcs(label: "导出 .ics"),
        .openEmail(label: "查看原邮件"),
        .toggleHidden(isDismissed: true, label: "恢复", systemImage: "arrow.uturn.backward"),
    ])
}

@Test func filterStateSummaryTracksConflictsChipAndHiddenCount() {
    let conflictsSummary = MeetingAgendaFilterStateSummary(
        selectedBucket: .all,
        conflictsOnly: true,
        searchQuery: "",
        showHidden: false,
        hiddenCount: 2,
        localeCode: "zh-Hans"
    )
    #expect(conflictsSummary.showsConflictsOnlyChip == true)
    #expect(conflictsSummary.conflictsOnlyLabel == "仅看冲突")
    #expect(conflictsSummary.showHiddenLabel == "显示已隐藏 (2)")
    #expect(conflictsSummary.hasActiveFilters == true)

    let defaultSummary = MeetingAgendaFilterStateSummary(
        selectedBucket: .all,
        conflictsOnly: false,
        searchQuery: "   ",
        showHidden: false,
        hiddenCount: 0,
        localeCode: "en"
    )
    #expect(defaultSummary.showsConflictsOnlyChip == false)
    #expect(defaultSummary.showHiddenLabel == "Show Hidden")
    #expect(defaultSummary.hasActiveFilters == false)
}

@Test func cardHeaderAccountLabelCapsWidthToProtectWrappingBadges() {
    #expect(MeetingsAgendaCardPresentation.accountLabelMaxWidth == 180)
    #expect(MeetingsAgendaCardPresentation.accountLabelMaxWidth >= 120)
    #expect(MeetingsAgendaCardPresentation.accountLabelMaxWidth <= 220)
}
