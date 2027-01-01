import AppKit
import PlumeAppCore
import PlumeProductivityKit
import PlumeProductivityUI
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI
import Testing

@MainActor
struct SpecializedSettingsLabelTests {
    @Test(arguments: ["en", "zh-Hans"])
    func focusControlsKeepLocalizedTitlesAndNativeValues(localeCode: String) {
        let expectedTitles = localeCode == "en"
            ? ["Allow VIP Senders", "Allow Verification Codes (OTP)", "Hide Unread Badges in Focus"]
            : ["放行 VIP 发件人", "放行验证码 (OTP)", "专注时隐藏未读角标"]
        let keys = ["focus.breakthrough.vip", "focus.breakthrough.otp", "focus.badges.hide_unread"]
        #expect(keys.map { FocusModeL10n.string($0, localeCode: localeCode) } == expectedTitles)

        let controller = FocusModeController(isDemoMode: true)
        controller.config.quietHoursEnabled = false
        controller.config.quietWeekendsAllDay = false
        controller.config.allowVipBreakthrough = true
        controller.config.allowOtpBreakthrough = false
        controller.config.hideUnreadBadgesInFocus = true

        for useSettingsRows in [false, true] {
            let controls = FocusQuietScheduleControls(
                controller: controller,
                localeCode: localeCode,
                useSettingsRows: useSettingsRows
            )
            inspectSwitches(in: controls) { switches in
                #expect(switches.count == 5)
                #expect(switches.filter { $0.state == .on }.count == 2)
                let allEnabled = switches.allSatisfy { $0.isEnabled }
                #expect(allEnabled)
            }
        }
    }

    @Test(arguments: ["en", "zh-Hans"])
    func fullSwipeKeepsLocalizedTitleAndDemoValue(localeCode: String) throws {
        let expectedTitle = localeCode == "en" ? "Full Swipe Triggers Primary Action" : "全滑触发主动作"
        #expect(SwipeTriageL10n.string("swipe.full_swipe.toggle", localeCode: localeCode) == expectedTitle)

        let section = SwipeGestureSettingsSectionView(localeCode: localeCode, isDemoMode: true)
        let isOn = SwipeTriagePreferences.load(isDemoMode: true).allowsFullSwipe
        try inspectSwitches(in: section) { switches in
            #expect(switches.count == 1)
            let toggle = try #require(switches.first)
            #expect(toggle.state == (isOn ? .on : .off))
            #expect(toggle.isEnabled)
        }
    }

    @Test(arguments: ["en", "zh-Hans"], [false, true])
    func spotlightPrivacyKeepsLocalizedTitleValueAndAvailability(
        localeCode: String,
        isEnabled: Bool
    ) throws {
        let expectedTitle = localeCode == "en" ? "Index Subject & Sender Only" : "仅索引主题与发件人"
        #expect(SpotlightIndexingL10n.string("spotlight.toggle.privacy_mode", localeCode: localeCode) == expectedTitle)

        for isIndexing in [false, true] {
            let row = SpotlightPrivacySettingsRow(
                localeCode: localeCode,
                isOn: .constant(!isEnabled),
                isSpotlightEnabled: isEnabled,
                isIndexing: isIndexing
            )
            try inspectSwitches(in: row) { switches in
                #expect(switches.count == 1)
                let toggle = try #require(switches.first)
                #expect(toggle.state == (isEnabled ? .off : .on))
                #expect(toggle.isEnabled == (isEnabled && !isIndexing))
            }
        }
    }

    private func inspectSwitches(
        in view: some View,
        inspect: ([NSSwitch]) throws -> Void
    ) rethrows {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view.frame(width: 520))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 520),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer { window.contentView = nil }
        _ = host.fittingSize
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()

        // 隐藏窗口不发布完整的 SwiftUI 辅助功能树，这里直接核对原生开关。
        try inspect(nativeSwitches(in: host))
    }

    private func nativeSwitches(in view: NSView) -> [NSSwitch] {
        view.subviews.flatMap { child -> [NSSwitch] in
            if let toggle = child as? NSSwitch { return [toggle] }
            return nativeSwitches(in: child)
        }
    }
}
