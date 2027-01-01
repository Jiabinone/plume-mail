import AppKit
import PlumePrivacyUI
import SwiftUI
import Testing

@MainActor
struct SyncErrorDisclosureTests {
    @Test(arguments: [nil as String?, "", " \n\t "])
    func missingErrorUsesNoSpace(error: String?) {
        let view = disclosure(error, expanded: true)
        #expect(view.visibleDetail == nil)
        #expect(height(of: view) == 0)
    }

    @Test
    func collapsedErrorsUseTheSameSpaceRegardlessOfDetailLength() {
        let short = disclosure("Timeout", expanded: false)
        let long = disclosure(longError, expanded: false)

        #expect(long.visibleDetail == nil)
        #expect(height(of: long) > 0)
        #expect(height(of: long) == height(of: short))
    }

    @Test
    func expandedTextWrapsAndPreservesTheCompleteServerResponse() {
        let expanded = disclosure(longError, expanded: true)

        #expect(expanded.visibleDetail == longError)
        #expect(height(of: expanded, width: 230) > height(of: expanded, width: 500))
        #expect(height(of: expanded) > height(of: disclosure(longError, expanded: false)))
    }

    @Test
    func expandingOneRowDoesNotShowAnotherRowsError() {
        var firstExpanded = false
        var secondExpanded = false
        let first = SyncErrorDisclosureView(
            error: longError,
            title: "Error details",
            isExpanded: Binding(get: { firstExpanded }, set: { firstExpanded = $0 })
        )
        let second = SyncErrorDisclosureView(
            error: "Another account's error",
            title: "Error details",
            isExpanded: Binding(get: { secondExpanded }, set: { secondExpanded = $0 })
        )
        let initialSecondHeight = height(of: second)

        firstExpanded = true
        #expect(first.visibleDetail == longError)
        #expect(second.visibleDetail == nil)
        #expect(height(of: second) == initialSecondHeight)

        secondExpanded = true
        firstExpanded = false
        #expect(first.visibleDetail == nil)
        #expect(second.visibleDetail == "Another account's error")
    }

    private var longError: String {
        "  IMAP NO [UNAVAILABLE]\n" + String(
            repeating: "The requested mailbox is temporarily unavailable. ",
            count: 16
        ) + "\nResponse ID 8872  "
    }

    private func disclosure(_ error: String?, expanded: Bool) -> SyncErrorDisclosureView {
        SyncErrorDisclosureView(error: error, title: "Error details", isExpanded: .constant(expanded))
    }

    private func height(of view: SyncErrorDisclosureView, width: CGFloat = 280) -> CGFloat {
        let host = NSHostingView(rootView: view.frame(width: width, alignment: .leading))
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }
}
