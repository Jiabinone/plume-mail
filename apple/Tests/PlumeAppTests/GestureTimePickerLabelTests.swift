import SwiftUI
@testable import PlumeTriageUI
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

    @MainActor @Test(arguments: [0, 1, 487, 1_320, 1_439])
    func nativeMenuKeepsMinuteEvenBetweenHalfHours(minute: Int) {
        let control = FocusQuietTimePicker(title: "From", minute: .constant(minute))
        let options = control.options
        #expect(options.contains(minute))
        #expect(options == Array(Set(options)).sorted())
        #expect(options.count == (minute.isMultiple(of: 30) ? 48 : 49))
        #expect(options.first == 0)
        #expect(options.last == max(1_410, minute))
    }
}
