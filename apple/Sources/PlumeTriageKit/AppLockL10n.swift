import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// native Touch ID / biometric App Lock and privacy shield controls.
public enum AppLockL10n: Sendable {
    public static let enTable: [String: String] = [
        "app_lock.menu.lock_now": "Lock Plume Mail",
        "app_lock.palette.subtitle": "Lock window and require Touch ID or password to unlock",
        "app_lock.palette.preview_subtitle": "Demo Mode: preview the lock screen shield without Touch ID",

        "app_lock.settings.section_title": "App Lock & Privacy Shield",
        "app_lock.settings.section_footer": "Requires Touch ID or your macOS login password to view emails. Preferences stay in-memory during --demo.",
        "app_lock.settings.enable": "Require Touch ID / Password to Unlock",
        "app_lock.settings.enable_hint": "Protect local emails, OTP codes, and AI briefings",
        "app_lock.settings.biometry_label": "Authentication",
        "app_lock.settings.timeout": "Auto-Lock After Inactivity",
        "app_lock.settings.lock_on_sleep": "Lock When Mac Sleeps",
        "app_lock.settings.blur_inactive": "Blur Window When Inactive",
        "app_lock.settings.lock_now": "Lock Now",
        "app_lock.settings.preview": "Preview Lock Screen",
        "app_lock.settings.demo_notice": "Demo Mode: Auto-lock on launch is disabled; use Preview Lock Screen to inspect the shield.",

        "app_lock.biometry.touch_id": "Touch ID Ready",
        "app_lock.biometry.optic_id": "Optic ID Ready",
        "app_lock.biometry.face_id": "Face ID Ready",
        "app_lock.biometry.passcode_only": "macOS Password Fallback",
        "app_lock.biometry.unavailable": "Authentication Unavailable",

        "app_lock.timeout.never": "Never",
        "app_lock.timeout.1m": "1 minute",
        "app_lock.timeout.5m": "5 minutes",
        "app_lock.timeout.15m": "15 minutes",
        "app_lock.timeout.30m": "30 minutes",

        "app_lock.overlay.title": "Plume Mail is Locked",
        "app_lock.overlay.subtitle": "Authenticate to view your local inbox, verification codes, and AI briefings.",
        "app_lock.overlay.unlock_touch_id": "Unlock with Touch ID",
        "app_lock.overlay.unlock_optic_id": "Unlock with Optic ID",
        "app_lock.overlay.unlock_face_id": "Unlock with Face ID",
        "app_lock.overlay.unlock_password": "Unlock with Password",
        "app_lock.overlay.unlock_generic": "Unlock",
        "app_lock.overlay.authenticating": "Authenticating…",
        "app_lock.overlay.exit_preview": "Exit Preview",
        "app_lock.overlay.preview_hint": "Preview Mode — no Touch ID prompt is required to exit.",

        "app_lock.reason.manual": "Manually locked",
        "app_lock.reason.timeout": "Auto-locked after inactivity",
        "app_lock.reason.sleep": "Locked after sleep",
        "app_lock.reason.preview": "Preview Mode",

        "app_lock.error.cancelled": "Authentication was cancelled. Try again or use your macOS password.",
        "app_lock.error.failed": "Authentication failed (%1$lld). Try again or use your macOS password.",
        "app_lock.error.passcode_fallback": "Too many failed attempts (%1$lld). Unlock using your macOS login password.",
        "app_lock.error.unavailable": "Device owner authentication is unavailable on this Mac.",

        "app_lock.veil.label": "Privacy Shield Active",
        "app_lock.veil.hint": "Switch back to Plume Mail to reveal messages",
        "app_lock.prompt.reason": "Unlock Plume Mail to access your emails and verification codes.",
    ]

    public static let zhHansTable: [String: String] = [
        "app_lock.menu.lock_now": "锁定 Plume Mail",
        "app_lock.palette.subtitle": "立即锁定窗口，查看邮件前需通过触控 ID 或密码解锁",
        "app_lock.palette.preview_subtitle": "演示模式：无需触控 ID 即可预览完整锁屏遮罩",

        "app_lock.settings.section_title": "应用锁与隐私遮罩",
        "app_lock.settings.section_footer": "查看邮件前需通过触控 ID 或 macOS 登录密码解锁。--demo 演示模式下设置仅保留在内存中。",
        "app_lock.settings.enable": "启用生物识别 / 密码应用锁",
        "app_lock.settings.enable_hint": "保护本地邮件、验证码与 AI 每日简报隐私",
        "app_lock.settings.biometry_label": "认证方式",
        "app_lock.settings.timeout": "闲置自动锁定",
        "app_lock.settings.lock_on_sleep": "系统睡眠时自动锁定",
        "app_lock.settings.blur_inactive": "失去焦点时启用隐私模糊遮罩",
        "app_lock.settings.lock_now": "立即锁定",
        "app_lock.settings.preview": "预览锁屏",
        "app_lock.settings.demo_notice": "演示模式：已禁用启动自动锁定，点击“预览锁屏”即可体验完整锁屏遮罩。",

        "app_lock.biometry.touch_id": "触控 ID 已就绪",
        "app_lock.biometry.optic_id": "Optic ID 已就绪",
        "app_lock.biometry.face_id": "面容 ID 已就绪",
        "app_lock.biometry.passcode_only": "macOS 登录密码",
        "app_lock.biometry.unavailable": "认证暂不可用",

        "app_lock.timeout.never": "从不",
        "app_lock.timeout.1m": "1 分钟",
        "app_lock.timeout.5m": "5 分钟",
        "app_lock.timeout.15m": "15 分钟",
        "app_lock.timeout.30m": "30 分钟",

        "app_lock.overlay.title": "Plume Mail 已锁定",
        "app_lock.overlay.subtitle": "请验证身份以查看本地收件箱、验证码与 AI 简报。",
        "app_lock.overlay.unlock_touch_id": "使用触控 ID 解锁",
        "app_lock.overlay.unlock_optic_id": "使用 Optic ID 解锁",
        "app_lock.overlay.unlock_face_id": "使用面容 ID 解锁",
        "app_lock.overlay.unlock_password": "使用登录密码解锁",
        "app_lock.overlay.unlock_generic": "解锁",
        "app_lock.overlay.authenticating": "正在验证…",
        "app_lock.overlay.exit_preview": "退出预览",
        "app_lock.overlay.preview_hint": "锁屏预览模式 — 无需触控 ID 验证即可直接退出。",

        "app_lock.reason.manual": "已手动锁定",
        "app_lock.reason.timeout": "闲置超时后自动锁定",
        "app_lock.reason.sleep": "系统睡眠后已锁定",
        "app_lock.reason.preview": "锁屏预览模式",

        "app_lock.error.cancelled": "已取消身份验证，请重试或改用 macOS 登录密码。",
        "app_lock.error.failed": "身份验证失败（第 %1$lld 次），请重试或改用 macOS 登录密码。",
        "app_lock.error.passcode_fallback": "多次验证失败（%1$lld 次），请使用 macOS 登录密码解锁。",
        "app_lock.error.unavailable": "当前 Mac 暂不支持本机用户身份验证。",

        "app_lock.veil.label": "隐私模糊保护中",
        "app_lock.veil.hint": "切回 Plume Mail 窗口即可恢复显示邮件内容",
        "app_lock.prompt.reason": "解锁 Plume Mail 以查看邮件与验证码。",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
