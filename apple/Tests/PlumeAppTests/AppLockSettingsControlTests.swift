import AppKit
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI
import Testing

@MainActor
struct AppLockSettingsControlTests {
    @Test(arguments: [false, true])
    func nativeSwitchReflectsAppLockState(isEnabled: Bool) throws {
        _ = NSApplication.shared
        let controls = AppLockSettingsControls(
            localeCode: "en",
            isEnabled: .constant(isEnabled),
            timeout: .constant(.fiveMinutes)
        )
        let host = NSHostingView(rootView: VStack { controls }.frame(width: 320))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer { window.contentView = nil }
        _ = host.fittingSize
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()

        let switches = nativeSwitches(in: host)
        #expect(switches.count == 1)
        let toggle = try #require(switches.first)
        #expect(toggle.state == (isEnabled ? .on : .off))
        #expect(toggle.isEnabled)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func usesLocalizedTitlesAndProtectionHint(localeCode: String) {
        let controls = AppLockSettingsControls(
            localeCode: localeCode,
            isEnabled: .constant(false),
            timeout: .constant(.never)
        )

        if localeCode == "en" {
            #expect(controls.enableTitle == "Require Touch ID / Password to Unlock")
            #expect(controls.enableHint == "Protect local emails, OTP codes, and AI briefings")
            #expect(controls.timeoutTitle == "Auto-Lock After Inactivity")
        } else {
            #expect(controls.enableTitle == "启用生物识别 / 密码应用锁")
            #expect(controls.enableHint == "保护本地邮件、验证码与 AI 每日简报隐私")
            #expect(controls.timeoutTitle == "闲置自动锁定")
        }
    }

    @Test func protectionHintWrapsBesideControlsAtNarrowWidth() {
        _ = NSApplication.shared
        let controls = AppLockSettingsControls(
            localeCode: "en",
            isEnabled: .constant(false),
            timeout: .constant(.fiveMinutes)
        )
        let wide = NSHostingView(rootView: VStack { controls }.frame(width: 420))
        let narrow = NSHostingView(rootView: VStack { controls }.frame(width: 190))
        wide.layoutSubtreeIfNeeded()
        narrow.layoutSubtreeIfNeeded()

        #expect(narrow.fittingSize.width == 190)
        #expect(narrow.fittingSize.height > wide.fittingSize.height)
    }

    private func nativeSwitches(in view: NSView) -> [NSSwitch] {
        view.subviews.flatMap { child -> [NSSwitch] in
            if let toggle = child as? NSSwitch { return [toggle] }
            return nativeSwitches(in: child)
        }
    }
}
