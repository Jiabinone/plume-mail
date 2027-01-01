import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite("AppLock Shortcuts Catalog & Palette L10n Discovery Tests")
struct AppLockDiscoveryTests {
    @Test func appLockL10nIncludesPaletteSubtitlesWithExactEnAndZhParity() {
        let enKeys = Set(AppLockL10n.enTable.keys)
        let zhKeys = Set(AppLockL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        let expectedKeys = [
            "app_lock.menu.lock_now",
            "app_lock.palette.subtitle",
            "app_lock.palette.preview_subtitle",
        ]

        for key in expectedKeys {
            let enValue = AppLockL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let zhValue = AppLockL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!enValue.isEmpty)
            #expect(!zhValue.isEmpty)
            #expect(enValue != zhValue)
            #expect(AppLockL10n.string(key, localeCode: "en") == enValue)
            #expect(AppLockL10n.string(key, localeCode: "zh-Hans") == zhValue)
        }

        #expect(
            AppLockL10n.string("app_lock.palette.subtitle", localeCode: "en")
                == "Lock window and require Touch ID or password to unlock"
        )
        #expect(
            AppLockL10n.string("app_lock.palette.subtitle", localeCode: "zh-Hans")
                == "立即锁定窗口，查看邮件前需通过触控 ID 或密码解锁"
        )
        #expect(
            AppLockL10n.string("app_lock.palette.preview_subtitle", localeCode: "en")
                == "Demo Mode: preview the lock screen shield without Touch ID"
        )
        #expect(
            AppLockL10n.string("app_lock.palette.preview_subtitle", localeCode: "zh-Hans")
                == "演示模式：无需触控 ID 即可预览完整锁屏遮罩"
        )
    }

    @Test func shortcutsCatalogIncludesAppLockEntryInAiGlobalGroupForEnAndZh() throws {
        let enGroups = ShortcutsCatalog.groups(localeCode: "en", otpShortcutDisplay: "⌥⌃V")
        let zhGroups = ShortcutsCatalog.groups(localeCode: "zh-Hans", otpShortcutDisplay: "⌥⌃V")

        #expect(enGroups.count == 4)
        #expect(zhGroups.count == 4)

        let enGlobal = try #require(enGroups.first { $0.id == "ai_global" })
        let zhGlobal = try #require(zhGroups.first { $0.id == "ai_global" })

        let enLockEntry = try #require(enGlobal.entries.first { $0.id == "shortcuts.item.lock_app" })
        let zhLockEntry = try #require(zhGlobal.entries.first { $0.id == "shortcuts.item.lock_app" })

        #expect(enGlobal.entries.last?.id == "shortcuts.item.lock_app")
        #expect(zhGlobal.entries.last?.id == "shortcuts.item.lock_app")

        #expect(enLockEntry.keys == ["⌃⌘L"])
        #expect(zhLockEntry.keys == ["⌃⌘L"])
        #expect(enLockEntry.title == "Lock Plume Mail")
        #expect(zhLockEntry.title == "锁定 Plume Mail")
        #expect(enLockEntry.title == AppLockL10n.string("app_lock.menu.lock_now", localeCode: "en"))
        #expect(zhLockEntry.title == AppLockL10n.string("app_lock.menu.lock_now", localeCode: "zh-Hans"))
    }
}
