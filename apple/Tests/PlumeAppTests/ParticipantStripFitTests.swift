import AppKit
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("阅读区参与者和外域提示")
@MainActor
struct ParticipantStripFitTests {
    @Test(arguments: ["en", "zh-Hans"])
    func externalReminderPreservesTotalAndRiskCount(locale: String) {
        let copy = ParticipantStripPresentation(total: 1_234, externalCount: 123, localeCode: locale)
        let expected = locale == "en" ? "123 external" : "123 位外部"
        #expect(copy.external == expected)
        #expect(copy.shortCount == "1234")
        #expect(copy.accessibility.contains(copy.count))
        #expect(copy.accessibility.hasSuffix(expected))
        let internalOnly = ParticipantStripPresentation(total: 3, externalCount: 0, localeCode: locale)
        #expect(internalOnly.external == nil)
        #expect(internalOnly.accessibility.hasSuffix(internalOnly.count))
    }

    @Test(arguments: ["en", "zh-Hans"])
    func compactAndWideButtonsFitOnOneLine(locale: String) {
        let copy = ParticipantStripPresentation(total: 1_234, externalCount: 123, localeCode: locale)
        let label = ThreadParticipantStripLabel(
            avatars: Circle().frame(width: 58, height: 18),
            presentation: copy, isExpanded: false
        )
        let button = Button(action: {}) { label }
            .buttonStyle(.plain)
            .accessibilityLabel(copy.accessibility)
        let natural = NSHostingView(rootView: button.fixedSize()).fittingSize
        #expect(natural.width > 180)
        for width in [CGFloat(142), 180, 240, 360] {
            let view = NSHostingView(rootView: button.frame(width: width, alignment: .leading))
            view.layoutSubtreeIfNeeded()
            #expect(view.fittingSize.height <= natural.height + 1)
            #expect(view.fittingSize.height > 16)
        }
    }
}
