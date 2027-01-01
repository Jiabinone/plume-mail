import AppKit
import PlumeAppCore
import PlumeModels
import SwiftUI
import Testing

@MainActor
struct SettingsToggleLabelTests {
    @Test(arguments: [false, true])
    func nativeSwitchPreservesLocalizedTitleAndState(isOn: Bool) throws {
        _ = NSApplication.shared
        let localizations = [
            ("en", "Enable macOS notifications"),
            ("zh-Hans", "启用 macOS 系统通知"),
        ]

        for (localeCode, expectedTitle) in localizations {
            let title = L10n.string("settings.otp.notifications", localeCode: localeCode)
            let row = SettingsToggleRow(label: title, isOn: .constant(isOn))
            #expect(row.label == expectedTitle)
            let host = NSHostingView(rootView: row.frame(width: 180))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 180, height: 80),
                styleMask: [.titled],
                backing: .buffered,
                defer: false
            )
            window.contentView = host
            _ = host.fittingSize
            window.layoutIfNeeded()
            host.layoutSubtreeIfNeeded()
            defer { window.contentView = nil }

            // 未显示的 NSHostingView 不发布 SwiftUI 的辅助功能树，窗口内直接核对原生开关。
            let switches = nativeSwitches(in: host)
            #expect(switches.count == 1)
            let toggle = try #require(switches.first)
            #expect(toggle.state == (isOn ? .on : .off))
            #expect(toggle.isEnabled)
        }
    }

    @Test func visibleTitleWrapsBesideSwitchAtNarrowWidth() {
        let title = "Allow priority messages to interrupt Quiet Hours"
        let row = SettingsToggleRow(label: title, isOn: .constant(true))

        let wide = NSHostingView(rootView: row.frame(width: 420))
        let narrow = NSHostingView(rootView: row.frame(width: 190))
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
