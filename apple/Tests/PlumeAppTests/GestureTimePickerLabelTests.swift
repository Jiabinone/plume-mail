import Foundation
import PlumeTriageKit
import Testing

struct GestureTimePickerLabelTests {
    @Test(arguments: ["en", "zh-Hans"])
    func swipeTitlesDistinguishDirectionAndActionPriority(localeCode: String) {
        let keys = [
            "swipe.leading.primary", "swipe.leading.secondary",
            "swipe.trailing.primary", "swipe.trailing.secondary",
        ]
        let expected = localeCode == "en"
            ? ["Swipe Right — Primary", "Swipe Right — Secondary", "Swipe Left — Primary", "Swipe Left — Secondary"]
            : ["向右滑 — 主动作", "向右滑 — 次动作", "向左滑 — 主动作", "向左滑 — 次动作"]

        #expect(keys.map { SwipeTriageL10n.string($0, localeCode: localeCode) } == expected)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func quietTimeTitlesDistinguishStartAndEnd(localeCode: String) {
        let titles = ["focus.quiet.start", "focus.quiet.end"].map {
            FocusModeL10n.string($0, localeCode: localeCode)
        }

        #expect(titles == (localeCode == "en" ? ["From", "To"] : ["开始时间", "结束时间"]))
        #expect(FocusModeConfig.formatMinute(FocusModeConfig.defaultQuietStartMinute) == "22:00")
        #expect(FocusModeConfig.formatMinute(FocusModeConfig.defaultQuietEndMinute) == "08:00")
        #expect(FocusModeConfig.formatMinute(1439) == "23:59")
    }

    @Test func menusUseNativeTitlesAndKeepTheirSelectionTags() throws {
        let views = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/PlumeTriageUI/Views")
        let swipe = try String(
            contentsOf: views.appendingPathComponent("SwipeGestureSettingsSectionView.swift"),
            encoding: .utf8
        )
        let focus = try String(
            contentsOf: views.appendingPathComponent("FocusModePopoverView.swift"),
            encoding: .utf8
        )

        // 无窗口测试核对原生菜单接线，实际辅助功能树由演示窗口验收。
        #expect(swipe.contains("Picker(label, selection: selection)"))
        #expect(swipe.contains(".tag(action)"))
        #expect(focus.contains("Picker(title, selection: $minute)"))
        #expect(focus.contains(".tag(m)"))
        let start = #"FocusQuietTimePicker(title: l("focus.quiet.start"), minute: startMinuteBinding"#
        let end = #"FocusQuietTimePicker(title: l("focus.quiet.end"), minute: endMinuteBinding"#
        #expect(focus.components(separatedBy: start).count == 3)
        #expect(focus.components(separatedBy: end).count == 3)
    }
}
