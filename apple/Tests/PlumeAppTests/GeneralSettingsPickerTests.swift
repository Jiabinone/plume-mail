import AppKit
import SwiftUI
import Testing
@testable import PlumeApp

@MainActor
struct GeneralSettingsPickerTests {
    @Test func pickerTitlesMatchExistingEnglishAndChineseSettingsLabels() {
        let titles = GeneralSettingsPickerTitle.allCases

        #expect(titles.map { $0.localized(localeCode: "en") } == [
            "Appearance", "List Density", "Display Language", "Reading Width", "Mark as Read",
            "Check Interval", "Delay before sending",
        ])
        #expect(titles.map { $0.localized(localeCode: "zh-Hans") } == [
            "界面外观", "列表密度", "界面语言", "阅读宽度", "自动标记已读", "后台轮询频率", "发送前延迟时间",
        ])
    }

    @Test(arguments: [false, true])
    func visibleTitleWrapsBesidePickerAtReducedWidth(useSegments: Bool) {
        _ = NSApplication.shared
        let row = GeneralSettingsPicker(
            title: "A longer settings title that wraps when space is limited",
            selection: .constant(1),
            style: useSegments ? .segmented : .menu,
            width: 200
        ) {
            Text("First").tag(0)
            Text("Second").tag(1)
        }
        let wide = NSHostingView(rootView: row.frame(width: 580))
        let narrow = NSHostingView(rootView: row.frame(width: 330))

        wide.layoutSubtreeIfNeeded()
        narrow.layoutSubtreeIfNeeded()

        #expect(narrow.fittingSize.width == 330)
        #expect(narrow.fittingSize.height > wide.fittingSize.height)
    }
}
