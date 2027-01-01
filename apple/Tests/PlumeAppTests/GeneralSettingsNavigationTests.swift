import AppKit
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("General Settings Navigation")
struct GeneralSettingsNavigationTests {
    @Test func menuFollowsTheCardsInDisplayOrder() {
        let sections = GeneralSettingsSection.allCases
        #expect(sections == [
            .appearance, .reading, .swipeGestures, .shortcuts, .replyTemplates, .verificationCodes,
            .notificationRules, .webhooks, .focus, .spotlight, .sync, .sending
        ])
        #expect(Set(sections).count == sections.count)
    }

    @Test func menuUsesTheSameSectionTitlesInBothLanguages() {
        let sections = GeneralSettingsSection.allCases
        #expect(sections.map { $0.title(localeCode: "en") } == [
            "Appearance & Language", "Reading", "Trackpad Swipe Gestures",
            "KEYBOARD SHORTCUTS STUDIO", "REPLY TEMPLATES & SNIPPETS STUDIO", "Verification Codes (OTP)",
            "NOTIFICATION RULES & PRIVACY", "OUTBOUND WEBHOOKS & PUSH", "FOCUS & QUIET HOURS",
            "Spotlight Search (⌘Space)", "Background Sync", "Sending & Temp Mail"
        ])
        #expect(sections.map { $0.title(localeCode: "zh-Hans") } == [
            "外观与语言", "阅读体验", "触控板滑动手势", "快捷键工坊与预设", "回复模板与快捷片段工坊",
            "验证码与通知", "通知规则与锁屏隐私", "实时出站 WEBHOOK 与多通道推送", "专注模式与免打扰",
            "Spotlight 系统搜索 (⌘Space)", "后台自动收信", "发信与临时邮箱"
        ])
        #expect(GeneralSettingsFooter.menuTitle(localeCode: "en") == "Jump to")
        #expect(GeneralSettingsFooter.menuTitle(localeCode: "zh-Hans") == "跳转至")
        #expect(GeneralSettingsFooter.compactSaveHint(localeCode: "en") == "Autosave on")
        #expect(GeneralSettingsFooter.compactSaveHint(localeCode: "zh-Hans") == "自动保存")
    }

    @Test @MainActor func footerFitsOnOneLineAtStandardAndReducedWidths() {
        for localeCode in ["en", "zh-Hans"] {
            func height(width: CGFloat) -> CGFloat {
                let host = NSHostingView(
                    rootView: GeneralSettingsFooter(localeCode: localeCode) { _ in }
                        .frame(width: width)
                )
                host.layoutSubtreeIfNeeded()
                return host.fittingSize.height
            }

            let standardHeight = height(width: 559)
            #expect(standardHeight > 20)
            #expect(height(width: 340) <= standardHeight + 1, "Footer wraps at 340pt in \(localeCode)")
        }
    }
}
