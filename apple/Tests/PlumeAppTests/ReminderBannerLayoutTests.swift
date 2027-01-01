import AppKit
import PlumeAppCore
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("提醒横幅按钮宽度")
@MainActor
struct ReminderBannerLayoutTests {
    @Test func keepsBothActionsIntactWhenMessageNeedsItsOwnLine() {
        let content = ReminderBannerContents(
            icon: "bell.badge.fill", tint: .orange,
            text: "Follow-up reminder set for Today 19:40 if no reply"
        ) {
            HStack(spacing: 6) {
                PlumeSubtlePillButton(title: "Change Time") {}
                PlumeSubtlePillButton(title: "Cancel Follow-up") {}
            }
        }
        let narrow = NSHostingView(rootView: content.frame(width: 358))
        let wide = NSHostingView(rootView: content.frame(width: 600))
        #expect(narrow.fittingSize.height > wide.fittingSize.height + 12)
        #expect(wide.fittingSize.height > 15)
    }
}
