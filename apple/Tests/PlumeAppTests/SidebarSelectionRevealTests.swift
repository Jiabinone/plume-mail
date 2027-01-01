import Foundation
import PlumeAppCore
import PlumeModels
import Testing
@testable import PlumeApp

struct SidebarSelectionRevealTests {
    @Test(arguments: [SmartFolder.drafts, .sent, .attachments, .subscriptions])
    func exposesTheEntireTargetAboveTheFooterFade(_ folder: SmartFolder) {
        var reveal = SidebarSelectionReveal()
        #expect(reveal.update(layout(.smart(folder), row: 530...558)) == 70)
    }

    @Test func visibleInboxDoesNotScrollOnLaunch() {
        var reveal = SidebarSelectionReveal()
        #expect(reveal.update(layout(.smart(.unifiedInbox), row: 40...68)) == nil)
    }

    @Test func selectionChangeScrollsUpJustEnoughAndOffsetUpdatesDoNotRepeatIt() {
        var reveal = SidebarSelectionReveal()
        #expect(reveal.update(layout(.smart(.sent), row: 530...558)) == 70)
        #expect(reveal.update(layout(.smart(.sent), row: 530...558, offset: 70)) == nil)
        #expect(reveal.update(layout(.smart(.sent), row: 530...558, offset: 69.8)) == nil)
        #expect(reveal.update(layout(.smart(.unifiedInbox), row: 40...68, offset: 69.8)) == 40)
        #expect(reveal.update(layout(.smart(.unifiedInbox), row: 40...68, offset: 40)) == nil)
    }

    @Test func lateRowsAndSectionsCanShiftTheSelectedRow() {
        var reveal = SidebarSelectionReveal()
        let label = SidebarSelection.label("later")
        #expect(reveal.update(layout(label)) == nil)
        #expect(reveal.update(layout(label, row: 480...508)) == 20)
        #expect(reveal.update(layout(label, row: 560...588, offset: 20)) == 100)
    }

    @Test func shrinkingTheWindowKeepsTheCurrentRowAboveTheFade() {
        var reveal = SidebarSelectionReveal()
        #expect(reveal.update(layout(.smart(.drafts), row: 450...478)) == nil)
        #expect(reveal.update(layout(.smart(.drafts), row: 450...478, height: 440)) == 50)
    }

    @Test func editingTheFilterAndReopeningACollapsedSectionKeepTheScrollPosition() {
        var reveal = SidebarSelectionReveal()
        let sent = SidebarSelection.smart(.sent)
        #expect(reveal.update(layout(sent, row: 530...558)) == 70)
        #expect(reveal.update(layout(sent, query: "draft")) == nil)
        #expect(reveal.update(layout(sent, row: 530...558)) == nil)
        #expect(reveal.update(layout(.smart(.drafts), row: 530...558)) == 70)
        #expect(reveal.update(layout(.smart(.drafts), offset: 70)) == nil)
        #expect(reveal.update(layout(.smart(.drafts), row: 530...558, offset: 0)) == nil)
    }

    @Test func navigationWaitsForTheTargetIfTheCurrentFilterHidesIt() {
        var reveal = SidebarSelectionReveal()
        #expect(reveal.update(layout(.smart(.drafts), row: 40...68, query: "draft")) == nil)
        #expect(reveal.update(layout(.smart(.sent), query: "draft")) == nil)
        #expect(reveal.update(layout(.smart(.sent), row: 530...558)) == 70)
    }

    @Test func manualScrollingTakesPriorityUntilTheNextSelection() {
        var reveal = SidebarSelectionReveal()
        let sent = SidebarSelection.smart(.sent)
        #expect(reveal.update(layout(sent, row: 530...558)) == 70)
        reveal.userDidScroll()
        #expect(reveal.update(layout(sent, row: 530...558, offset: 70)) == nil)
        #expect(reveal.update(layout(sent, row: 590...618, height: 440)) == nil)
        #expect(reveal.update(layout(.smart(.drafts), row: 530...558, height: 440)) == 130)
    }

    private func layout(
        _ selection: SidebarSelection,
        row: ClosedRange<CGFloat>? = nil,
        offset: CGFloat = 0,
        height: CGFloat = 500,
        query: String = ""
    ) -> SidebarSelectionReveal.Layout {
        SidebarSelectionReveal.Layout(
            selection: selection,
            filterQuery: query,
            selectedRow: row.map { SidebarSelectionReveal.Row(selection: selection, verticalBounds: $0) },
            viewport: SidebarSelectionReveal.Viewport(offset: offset, height: height)
        )
    }
}
