import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Focus Mode, Quiet Hours, VIP/OTP break-through, and the held-notifications digest.
public enum FocusModeL10n {
    public static let en: [String: String] = [
        "focus.title": "Focus Mode",
        "focus.toolbar.label": "Focus",
        "focus.toolbar.help_off": "Focus Mode & Quiet Hours",
        "focus.toolbar.help_active": "Focus Mode Active — %lld held",
        "focus.status.off": "Notifications Active",
        "focus.status.active": "Active",
        "focus.status.inactive": "Off",
        "focus.status.session_remaining": "Focus Active · %lldm left",
        "focus.status.quiet_hours": "Quiet Hours Active",
        "focus.status.weekend_quiet": "Weekend Quiet Mode",
        "focus.subtitle.off": "Start a timed focus block or schedule daily quiet hours.",
        "focus.subtitle.active": "Non-urgent notifications are held until focus ends.",
        "focus.action.end": "End Focus",
        "focus.presets.header": "QUICK FOCUS",
        "focus.preset.25m": "25m",
        "focus.preset.50m": "50m",
        "focus.preset.90m": "90m",
        "focus.preset.tomorrow": "Until 8:00 AM",
        "focus.quiet.section": "QUIET HOURS",
        "focus.quiet.enable": "Daily Quiet Hours",
        "focus.quiet.start": "From",
        "focus.quiet.end": "To",
        "focus.quiet.window_label": "Window",
        "focus.quiet.weekends": "Quiet All Day on Weekends",
        "focus.quiet.window_summary": "%@ – %@",
        "focus.breakthrough.section": "BREAK-THROUGH",
        "focus.breakthrough.vip": "Allow VIP Senders",
        "focus.breakthrough.otp": "Allow Verification Codes (OTP)",
        "focus.badges.hide_unread": "Hide Unread Badges in Focus",
        "focus.held.section": "HELD NOTIFICATIONS (%lld)",
        "focus.held.clear_all": "Clear",
        "focus.held.empty": "No held notifications",
        "focus.held.empty_hint": "Non-urgent mail held during Focus appears here.",
        "focus.held.open_help": "Open message in inbox",
        "focus.settings.section": "FOCUS & QUIET HOURS",
        "focus.settings.footer": "During Focus or Quiet Hours, non-urgent mail notifications are held in a digest while VIP and OTP alerts can still break through.",
        "focus.settings.status_row": "Current Status",
        "focus.settings.start_25m": "Start 25m Focus",
        "focus.demo.held_sender_1": "Product Weekly",
        "focus.demo.held_subject_1": "Issue #142: Design systems at scale",
        "focus.demo.held_sender_2": "Acme Billing",
        "focus.demo.held_subject_2": "Your December invoice receipt is ready",
    ]

    public static let zhHans: [String: String] = [
        "focus.title": "专注模式",
        "focus.toolbar.label": "专注",
        "focus.toolbar.help_off": "专注模式与免打扰时段",
        "focus.toolbar.help_active": "专注模式已开启 — 已暂存 %lld 条通知",
        "focus.status.off": "通知已开启",
        "focus.status.active": "生效中",
        "focus.status.inactive": "未开启",
        "focus.status.session_remaining": "专注中 · 剩余 %lld 分钟",
        "focus.status.quiet_hours": "免打扰时段生效中",
        "focus.status.weekend_quiet": "周末全天免打扰",
        "focus.subtitle.off": "开启定时专注时段，或设置每日免打扰时间。",
        "focus.subtitle.active": "非紧急通知将在专注结束前静默暂存。",
        "focus.action.end": "结束专注",
        "focus.presets.header": "快速专注",
        "focus.preset.25m": "25 分钟",
        "focus.preset.50m": "50 分钟",
        "focus.preset.90m": "90 分钟",
        "focus.preset.tomorrow": "至明早 8:00",
        "focus.quiet.section": "免打扰时段",
        "focus.quiet.enable": "每日免打扰时段",
        "focus.quiet.start": "开始时间",
        "focus.quiet.end": "结束时间",
        "focus.quiet.window_label": "时段",
        "focus.quiet.weekends": "周末全天免打扰",
        "focus.quiet.window_summary": "%@ – %@",
        "focus.breakthrough.section": "紧急放行",
        "focus.breakthrough.vip": "放行 VIP 发件人",
        "focus.breakthrough.otp": "放行验证码 (OTP)",
        "focus.badges.hide_unread": "专注时隐藏未读角标",
        "focus.held.section": "已暂存通知 (%lld)",
        "focus.held.clear_all": "清空",
        "focus.held.empty": "暂无被拦截的通知",
        "focus.held.empty_hint": "专注期间静默暂存的非紧急邮件通知会汇总在此。",
        "focus.held.open_help": "在收件箱中打开邮件",
        "focus.settings.section": "专注模式与免打扰",
        "focus.settings.footer": "在专注或免打扰期间，非紧急邮件通知会进入汇总暂存，同时仍可放行 VIP 发件人与验证码提醒。",
        "focus.settings.status_row": "当前状态",
        "focus.settings.start_25m": "开启 25 分钟专注",
        "focus.demo.held_sender_1": "产品周刊",
        "focus.demo.held_subject_1": "第 142 期：大规模设计系统演进",
        "focus.demo.held_sender_2": "Acme 账单中心",
        "focus.demo.held_subject_2": "您的 12 月账单收据已生成",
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
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
