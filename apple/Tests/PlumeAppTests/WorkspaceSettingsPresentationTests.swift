import AppKit
import SwiftUI
import PlumeTriageUI
import Testing
import PlumeTriageKit

@Suite("Workspace settings presentation")
struct WorkspaceSettingsPresentationTests {
    @Test func spaceCountsCoverEmptySingleAndMultipleSpaces() {
        #expect(WorkspaceSpaceL10n.spaceCount(0, localeCode: "en") == "No spaces")
        #expect(WorkspaceSpaceL10n.spaceCount(1, localeCode: "en") == "1 space")
        #expect(WorkspaceSpaceL10n.spaceCount(3, localeCode: "en") == "3 spaces")
        #expect(WorkspaceSpaceL10n.spaceCount(0, localeCode: "zh-Hans") == "暂无空间")
        #expect(WorkspaceSpaceL10n.spaceCount(1, localeCode: "zh-Hans") == "1 个空间")
        #expect(WorkspaceSpaceL10n.spaceCount(3, localeCode: "zh-Hans") == "3 个空间")
    }

    @Test func memberCountsUseEnglishSingularAndChineseUnits() {
        #expect(WorkspaceSpaceL10n.memberCount(0, localeCode: "en") == "0 accounts")
        #expect(WorkspaceSpaceL10n.memberCount(1, localeCode: "en") == "1 account")
        #expect(WorkspaceSpaceL10n.memberCount(3, localeCode: "en") == "3 accounts")
        #expect(WorkspaceSpaceL10n.memberCount(0, localeCode: "zh-Hans") == "0 个账户")
        #expect(WorkspaceSpaceL10n.memberCount(1, localeCode: "zh-Hans") == "1 个账户")
        #expect(WorkspaceSpaceL10n.memberCount(3, localeCode: "zh-Hans") == "3 个账户")
    }

    @Test func activeSpaceLabelKeepsTheAccountUnitAndUnreadCount() {
        for locale in ["en", "zh-Hans"] {
            let members = WorkspaceSpaceL10n.memberCount(1, localeCode: locale)
            let tooltip = WorkspaceSpaceL10n.format(
                "spaces.switcher.space_tooltip", localeCode: locale, "Work", members, Int64(8)
            )
            #expect(tooltip == (locale == "en" ? "Work · 1 account · 8 unread" : "Work · 1 个账户 · 8 封未读"))
        }
    }

    @Test func cardAndManagerUseTheSameValidMemberCount() {
        let space = WorkspaceSpace(id: "work", name: "Client Operations and Receipts", accountIds: ["a", "b", "removed"])
        let validCount = WorkspaceSpaceEngine.validAccountIds(for: space, availableAccountIds: ["a", "b"]).count

        #expect(validCount == 2)
        #expect(WorkspaceSpaceL10n.memberCount(validCount, localeCode: "en") == "2 accounts")
        #expect(WorkspaceSpaceL10n.memberCount(validCount, localeCode: "zh-Hans") == "2 个账户")
        #expect(space.name == "Client Operations and Receipts")
    }
}

@Suite("空间管理列表行")
@MainActor
struct WorkspaceMemberSummaryTests {
    @Test func selectionControlsKeepBothCountsVisible() {
        let view = WorkspaceMemberSummary(members: "1 account", unread: 11, localeCode: "en", accent: .blue)
        let roomy = NSHostingView(rootView: view.frame(width: 180))
        let selected = NSHostingView(rootView: view.frame(width: 112))
        let smallest = NSHostingView(rootView: view.frame(width: 62))
        #expect(roomy.fittingSize.height > 0)
        #expect(selected.fittingSize.height == roomy.fittingSize.height)
        #expect(smallest.fittingSize.height > selected.fittingSize.height)
    }
}
