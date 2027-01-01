import Testing
import PlumeTriageKit
@testable import PlumeTriageUI

@Suite("Workspace switcher presentation")
struct WorkspaceSwitcherPresentationTests {
    @Test func allSpacesTooltipKeepsUnreadAndAccountCountsDistinct() {
        let key = "spaces.switcher.all_tooltip"
        let unread = Int64(20)
        let accounts = Int64(3)
        #expect(WorkspaceSpaceL10n.format(key, localeCode: "zh-Hans", unread, accounts)
            == "全部空间 · 20 封未读 · 共 3 个账户")
        #expect(WorkspaceSpaceL10n.format(key, localeCode: "en", unread, accounts)
            == "All Spaces · 20 unread across 3 accounts")
    }

    private let spaces = [
        WorkspaceSpace(id: "work", name: "Work"),
        WorkspaceSpace(id: "personal", name: "Personal Gmail"),
        WorkspaceSpace(id: "receipts", name: "Receipts"),
        WorkspaceSpace(id: "project", name: "Side Project"),
    ]

    @Test func activeSpaceOutsideTheLeadingSlotsRemainsVisible() {
        let presentation = WorkspaceSpaceSwitcherPresentation.make(
            spaces: spaces,
            activeSpaceId: "receipts"
        )

        #expect(presentation.activeSpace?.id == "receipts")
        #expect(presentation.narrow.visibleSpaces.map(\.id) == ["receipts"])
        #expect(presentation.compact.visibleSpaces.map(\.id) == ["work", "receipts"])
        #expect(presentation.compact.hiddenSpaces.map(\.id) == ["personal", "project"])
    }

    @Test func expandedLayoutKeepsAllSpacesAndSourceOrder() {
        let presentation = WorkspaceSpaceSwitcherPresentation.make(
            spaces: spaces,
            activeSpaceId: "receipts"
        )

        #expect(presentation.expanded.visibleSpaces.map(\.id) == ["work", "personal", "receipts", "project"])
        #expect(presentation.expanded.hiddenSpaces.isEmpty)
        #expect(presentation.narrow.visibleSpaces.count + presentation.narrow.hiddenSpaces.count == spaces.count)
        #expect(presentation.narrow.hiddenSpaces.map(\.id) == ["work", "personal", "project"])
    }

    @Test func fullSpaceNameSurvivesCompactPresentation() {
        let longName = "Client Operations and Receipts"
        let presentation = WorkspaceSpaceSwitcherPresentation.make(
            spaces: [spaces[0], WorkspaceSpace(id: "client", name: longName), spaces[2]],
            activeSpaceId: "client"
        )

        #expect(presentation.activeSpace?.name == longName)
        #expect(presentation.narrow.visibleSpaces.first?.name == longName)
    }

    @Test func focusModeOmitsUnreadCountsFromVisiblePresentation() {
        #expect(WorkspaceSpaceSwitcherPresentation.unreadCountForDisplay(3, hideUnreadBadges: false) == 3)
        #expect(WorkspaceSpaceSwitcherPresentation.unreadCountForDisplay(3, hideUnreadBadges: true) == nil)
        #expect(WorkspaceSpaceSwitcherPresentation.unreadCountForDisplay(0, hideUnreadBadges: false) == nil)
    }
}
