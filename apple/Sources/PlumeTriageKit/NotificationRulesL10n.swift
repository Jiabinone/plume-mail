import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Notification Rules Matrix, Lock-Screen Privacy Preview, and Rule Simulator.
public enum NotificationRulesL10n {
    public static let en: [String: String] = [
        // Delivery modes
        "notif_rules.mode.banner_and_sound": "Banner + Sound",
        "notif_rules.mode.banner_and_sound_short": "Sound",
        "notif_rules.mode.silent_banner": "Silent Banner",
        "notif_rules.mode.silent_banner_short": "Silent",
        "notif_rules.mode.off": "Off",

        // Categories
        "notif_rules.category.primary": "Primary",
        "notif_rules.category.vip": "VIP Senders",
        "notif_rules.category.updates": "Updates",
        "notif_rules.category.newsletters": "Newsletters",
        "notif_rules.category.promotions": "Promotions",
        "notif_rules.category.otp": "Verification Codes (OTP)",

        // Account modes
        "notif_rules.account_mode.inherit": "Inherit Matrix",
        "notif_rules.account_mode.primary_and_vip": "Primary & VIP",
        "notif_rules.account_mode.vip_only": "VIP Only",
        "notif_rules.account_mode.off": "Off",

        // Privacy levels
        "notif_rules.privacy.full": "Full Preview",
        "notif_rules.privacy.full_desc": "Show sender, subject, and message snippet.",
        "notif_rules.privacy.sender_and_subject": "Sender + Subject",
        "notif_rules.privacy.sender_and_subject_desc": "Hide message body and OTP codes on lock screen.",
        "notif_rules.privacy.minimal": "Minimal",
        "notif_rules.privacy.minimal_desc": "Hide sender, subject, and body completely.",
        "notif_rules.privacy.minimal_body": "You have a new message",
        "notif_rules.privacy.body_hidden_hint": "Body snippet hidden on lock screen",

        // Sender rule actions
        "notif_rules.sender_action.always": "Always Notify",
        "notif_rules.sender_action.muted": "Always Silence",

        // Evaluation reasons
        "notif_rules.reason.sender_muted": "Silenced by sender rule (%@)",
        "notif_rules.reason.sender_always": "Allowed by sender rule (%@)",
        "notif_rules.reason.otp_rule": "OTP policy: %@",
        "notif_rules.reason.account_off": "Account notifications are Off",
        "notif_rules.reason.account_vip_only": "Account override requires VIP",
        "notif_rules.reason.account_primary_vip": "Account override allows Primary & VIP only",
        "notif_rules.reason.category_rule": "Category policy (%@): %@",
        "notif_rules.reason.focus_held": "Held by active Focus Mode",
        "notif_rules.reason.focus_breakthrough_vip": "Delivered via VIP Focus break-through",
        "notif_rules.reason.focus_breakthrough_otp": "Delivered via OTP Focus break-through",

        // Settings General Card
        "notif_rules.card.section": "NOTIFICATION RULES & PRIVACY",
        "notif_rules.card.title": "Per-Category & Lock-Screen Rules",
        "notif_rules.card.subtitle": "Control alerts by category, account, sender domain, and lock-screen redaction.",
        "notif_rules.card.footer": "Rules filter incoming notifications before macOS banners appear while preserving Focus Mode catch-up.",
        "notif_rules.card.configure": "Configure Matrix…",
        "notif_rules.card.global_off_hint": "Global notifications are paused above; rules are saved and ready for preview.",
        "notif_rules.pill.cat_off": "%@ Off",
        "notif_rules.pill.cat_silent": "%@ Silent",
        "notif_rules.pill.privacy": "Privacy: %@",
        "notif_rules.pill.exceptions_count": "%lld Exceptions",
        "notif_rules.pill.accounts_count": "%lld Account Overrides",

        // Studio Sheet
        "notif_rules.studio.title": "Notification Rules Studio",
        "notif_rules.studio.subtitle": "Tune category alert modes, account overrides, lock-screen redaction, and sender exceptions.",
        "notif_rules.studio.reset": "Reset Defaults",
        "notif_rules.studio.done": "Done",
        "notif_rules.studio.categories_header": "CATEGORY ALERT MATRIX",
        "notif_rules.studio.accounts_header": "PER-ACCOUNT OVERRIDES",
        "notif_rules.studio.accounts_empty": "No accounts connected yet. Connect an account or use Demo Mode to configure overrides.",
        "notif_rules.studio.privacy_header": "LOCK-SCREEN PRIVACY & LIVE BANNER",
        "notif_rules.studio.preview_now": "now",
        "notif_rules.studio.preview_sound_on": "Sound On",
        "notif_rules.studio.preview_sound_off": "Silent",
        "notif_rules.studio.preview_sample_sender": "Elena Vance",
        "notif_rules.studio.preview_sample_subject": "Q4 Board Deck — Final Review",
        "notif_rules.studio.preview_sample_snippet": "Please review slides 12–18 before tomorrow's 9:00 AM leadership sync.",
        "notif_rules.studio.senders_header": "SENDER & DOMAIN EXCEPTIONS",
        "notif_rules.studio.sender_placeholder": "ceo@acme.io or @promo.example",
        "notif_rules.studio.sender_add": "Add",
        "notif_rules.studio.sender_invalid": "Enter a valid email address or @domain.com pattern.",
        "notif_rules.studio.sender_empty": "No sender or domain exceptions yet.",
        "notif_rules.studio.sender_toggle_help": "Enable or pause this rule",
        "notif_rules.studio.sender_switch_help": "Switch between Always Notify and Always Silence",
        "notif_rules.studio.sender_remove_help": "Remove rule",
        "notif_rules.studio.simulator_header": "LIVE RULE SIMULATOR",
        "notif_rules.studio.sim_account": "Account",
        "notif_rules.studio.sim_any_account": "Any / Default",
        "notif_rules.studio.sim_category": "Category",
        "notif_rules.studio.sim_sender": "From",
        "notif_rules.studio.sim_vip": "VIP",
        "notif_rules.studio.sim_otp": "OTP",
        "notif_rules.studio.sim_result_banner_sound": "Banner + Sound",
        "notif_rules.studio.sim_result_silent": "Silent Banner",
        "notif_rules.studio.sim_result_suppressed": "Suppressed",
    ]

    public static let zhHans: [String: String] = [
        // Delivery modes
        "notif_rules.mode.banner_and_sound": "横幅 + 声音",
        "notif_rules.mode.banner_and_sound_short": "响铃",
        "notif_rules.mode.silent_banner": "静默横幅",
        "notif_rules.mode.silent_banner_short": "静默",
        "notif_rules.mode.off": "关闭",

        // Categories
        "notif_rules.category.primary": "重要收件箱",
        "notif_rules.category.vip": "VIP 发件人",
        "notif_rules.category.updates": "动态通知",
        "notif_rules.category.newsletters": "订阅简报",
        "notif_rules.category.promotions": "推广促销",
        "notif_rules.category.otp": "验证码 (OTP)",

        // Account modes
        "notif_rules.account_mode.inherit": "沿用全局矩阵",
        "notif_rules.account_mode.primary_and_vip": "仅重要与 VIP",
        "notif_rules.account_mode.vip_only": "仅 VIP",
        "notif_rules.account_mode.off": "全部静音",

        // Privacy levels
        "notif_rules.privacy.full": "完整预览",
        "notif_rules.privacy.full_desc": "显示发件人、主题与正文摘要。",
        "notif_rules.privacy.sender_and_subject": "仅发件人与主题",
        "notif_rules.privacy.sender_and_subject_desc": "锁屏时隐藏正文摘要与验证码内容。",
        "notif_rules.privacy.minimal": "极简隐私",
        "notif_rules.privacy.minimal_desc": "完全隐藏发件人、主题与正文内容。",
        "notif_rules.privacy.minimal_body": "您有一封新邮件",
        "notif_rules.privacy.body_hidden_hint": "正文摘要已在锁屏隐藏",

        // Sender rule actions
        "notif_rules.sender_action.always": "始终提醒",
        "notif_rules.sender_action.muted": "始终静音",

        // Evaluation reasons
        "notif_rules.reason.sender_muted": "已被发件人规则静音（%@）",
        "notif_rules.reason.sender_always": "已由发件人例外放行（%@）",
        "notif_rules.reason.otp_rule": "验证码策略：%@",
        "notif_rules.reason.account_off": "该账号通知已关闭",
        "notif_rules.reason.account_vip_only": "账号覆盖仅允许 VIP 通知",
        "notif_rules.reason.account_primary_vip": "账号覆盖仅允许重要与 VIP",
        "notif_rules.reason.category_rule": "分类策略（%@）：%@",
        "notif_rules.reason.focus_held": "已被当前专注模式暂存",
        "notif_rules.reason.focus_breakthrough_vip": "通过 VIP 专注放行提醒",
        "notif_rules.reason.focus_breakthrough_otp": "通过验证码专注放行提醒",

        // Settings General Card
        "notif_rules.card.section": "通知规则与锁屏隐私",
        "notif_rules.card.title": "分类通知矩阵与锁屏隐私",
        "notif_rules.card.subtitle": "按邮件分类、账号、发件域名及锁屏脱敏级别精细控制提醒。",
        "notif_rules.card.footer": "规则会在系统横幅弹出前过滤通知，并完整保留专注模式的延迟汇总队列。",
        "notif_rules.card.configure": "配置规则矩阵…",
        "notif_rules.card.global_off_hint": "上方总开关已暂停通知；当前规则仍会保存并支持即时模拟。",
        "notif_rules.pill.cat_off": "%@ 关闭",
        "notif_rules.pill.cat_silent": "%@ 静默",
        "notif_rules.pill.privacy": "隐私：%@",
        "notif_rules.pill.exceptions_count": "%lld 条例外",
        "notif_rules.pill.accounts_count": "%lld 个账号覆盖",

        // Studio Sheet
        "notif_rules.studio.title": "通知规则工坊",
        "notif_rules.studio.subtitle": "自定义分类提醒方式、账号覆盖策略、锁屏隐私脱敏与发件人例外。",
        "notif_rules.studio.reset": "恢复默认",
        "notif_rules.studio.done": "完成",
        "notif_rules.studio.categories_header": "分类提醒矩阵",
        "notif_rules.studio.accounts_header": "按账号覆盖策略",
        "notif_rules.studio.accounts_empty": "暂未连接邮箱账号。添加账号或使用演示模式即可配置按账号覆盖策略。",
        "notif_rules.studio.privacy_header": "锁屏隐私与实时横幅预览",
        "notif_rules.studio.preview_now": "刚刚",
        "notif_rules.studio.preview_sound_on": "响铃提示",
        "notif_rules.studio.preview_sound_off": "静音横幅",
        "notif_rules.studio.preview_sample_sender": "林知微 (Elena)",
        "notif_rules.studio.preview_sample_subject": "Q4 董事会汇报材料 — 终稿审阅",
        "notif_rules.studio.preview_sample_snippet": "请在明早 9:00 管理层同步前审阅第 12–18 页财务预测。",
        "notif_rules.studio.senders_header": "发件人与域名例外",
        "notif_rules.studio.sender_placeholder": "输入 ceo@acme.io 或 @promo.example",
        "notif_rules.studio.sender_add": "添加",
        "notif_rules.studio.sender_invalid": "请输入有效的邮箱地址或 @domain.com 域名格式。",
        "notif_rules.studio.sender_empty": "暂无发件人或域名例外规则。",
        "notif_rules.studio.sender_toggle_help": "启用或暂停此规则",
        "notif_rules.studio.sender_switch_help": "在始终提醒与始终静音间切换",
        "notif_rules.studio.sender_remove_help": "删除规则",
        "notif_rules.studio.simulator_header": "实时规则模拟器",
        "notif_rules.studio.sim_account": "账号",
        "notif_rules.studio.sim_any_account": "任意 / 默认",
        "notif_rules.studio.sim_category": "分类",
        "notif_rules.studio.sim_sender": "发件邮箱",
        "notif_rules.studio.sim_vip": "VIP",
        "notif_rules.studio.sim_otp": "验证码",
        "notif_rules.studio.sim_result_banner_sound": "弹窗 + 响铃",
        "notif_rules.studio.sim_result_silent": "静默弹窗",
        "notif_rules.studio.sim_result_suppressed": "已拦截静音",
    ]

    public static var allKeys: Set<String> {
        Set(en.keys)
    }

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
