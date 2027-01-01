import AppKit
import PlumeAppCore
import SwiftUI
import Testing
import PlumeTriageKit
@testable import PlumeTriageUI

@Suite("临时邮箱创建栏布局")
@MainActor
struct TempAliasCreationLayoutTests {
    private func hostedSize(width: CGFloat, localeCode: String, isCreating: Bool = false) -> CGSize {
        let bar = TempAliasCreationBar(
            note: .constant(""),
            ttlMinutes: .constant(60),
            autoCopyOnCreate: .constant(true),
            isCreating: isCreating,
            copiedAddress: nil,
            localeCode: localeCode,
            notePlaceholder: localeCode == "en" ? "Optional note" : "可选备注",
            expiresLabel: localeCode == "en" ? "Expires" : "有效期",
            ttl15Label: localeCode == "en" ? "15 minutes" : "15 分钟",
            ttl1hLabel: localeCode == "en" ? "1 hour" : "1 小时",
            ttl24hLabel: localeCode == "en" ? "24 hours" : "24 小时",
            generateLabel: localeCode == "en" ? "Generate" : "生成",
            creatingLabel: localeCode == "en" ? "Generating…" : "正在生成…",
            onAutoCopyChanged: { _ in },
            onCreate: {}
        )
        .environment(\.plumePalette, .light)
        .frame(width: width, alignment: .topLeading)
        let hostingView = NSHostingView(rootView: bar)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }

    @Test
    func englishNarrowBarWrapsControlsAndWideBarStaysCompact() {
        let narrow = hostedSize(width: 300, localeCode: "en")
        let wide = hostedSize(width: 440, localeCode: "en")

        #expect(narrow.width <= 301)
        #expect(narrow.height > wide.height + 20)
        #expect(wide.width <= 441)
        #expect(wide.height > 0)
    }

    @Test
    func simplifiedChineseBarFitsWithinBothWidths() {
        let narrow = hostedSize(width: 300, localeCode: "zh-Hans")
        let wide = hostedSize(width: 440, localeCode: "zh-Hans")

        #expect(narrow.width <= 301)
        #expect(narrow.height > 0)
        #expect(wide.width <= 441)
        #expect(wide.height > 0)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func creatingLabelFitsWithinNarrowBar(locale: String) {
        let size = hostedSize(width: 300, localeCode: locale, isCreating: true)

        #expect(size.width <= 301)
        #expect(size.height > 0)
    }

    @Test
    func autoCopyAccessibilityStateIsLocalizedAndTablesStayAligned() {
        #expect(Set(TempMailHubL10n.enTable.keys) == Set(TempMailHubL10n.zhHansTable.keys))
        #expect(TempMailHubL10n.string("tempmail.hub.auto_copy.enabled", localeCode: "en") == "On")
        #expect(TempMailHubL10n.string("tempmail.hub.auto_copy.disabled", localeCode: "en") == "Off")
        #expect(TempMailHubL10n.string("tempmail.hub.auto_copy.enabled", localeCode: "zh-Hans") == "已开启")
        #expect(TempMailHubL10n.string("tempmail.hub.auto_copy.disabled", localeCode: "zh-Hans") == "已关闭")
    }
}
