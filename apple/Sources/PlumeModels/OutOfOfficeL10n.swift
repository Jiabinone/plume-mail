import Foundation

/// Self-contained English and Simplified Chinese localization table for
/// the Per-Account Out-of-Office (Vacation Auto-Responder) Studio.
public enum OutOfOfficeL10n: Sendable {
    public static let enTable: [String: String] = [
        "ooo.settings.card_title": "Out of Office (Auto-Responder)",
        "ooo.settings.card_subtitle": "Schedule per-account vacation replies with RFC 3834 loop-prevention guardrails and live inbox dry-run preview.",
        "ooo.settings.summary_none": "No accounts have Out of Office enabled",
        "ooo.settings.summary_one": "1 account active or scheduled",
        "ooo.settings.summary_many": "%lld accounts active or scheduled",
        "ooo.settings.configure_button": "Configure…",

        "ooo.status.off": "Off",
        "ooo.status.active": "Active",
        "ooo.status.scheduled": "Scheduled",
        "ooo.status.expired": "Ended",

        "ooo.sheet.title": "Out of Office Studio",
        "ooo.sheet.subtitle": "Configure per-account vacation auto-replies with RFC 3834 safety guardrails.",
        "ooo.sheet.done": "Done",
        "ooo.sheet.accounts_header": "Accounts",
        "ooo.sheet.no_accounts": "Add an email account in Settings → Accounts to configure Out of Office replies.",

        "ooo.tab.settings": "Responder Settings",
        "ooo.tab.preview": "Dry-Run Preview",

        "ooo.section.status": "Auto-Responder",
        "ooo.field.enable": "Enable Out of Office auto-reply",
        "ooo.field.schedule_start": "Start Date",
        "ooo.field.schedule_end": "End Date",
        "ooo.field.enable_start": "Schedule start time",
        "ooo.field.enable_end": "Schedule end time",
        "ooo.error.invalid_schedule": "End time must be after start time.",

        "ooo.section.presets": "Quick Templates",
        "ooo.preset.annual_leave.title": "Annual Leave",
        "ooo.preset.annual_leave.prefix": "Out of Office:",
        "ooo.preset.annual_leave.body": "Thank you for your email. I am currently on annual leave with limited access to email and will respond when I return. For urgent matters, please reach out to our team.",
        "ooo.preset.business_travel.title": "Business Travel",
        "ooo.preset.business_travel.prefix": "Out of Office (Travel):",
        "ooo.preset.business_travel.body": "Thank you for reaching out. I am currently traveling for business with delayed access to email. I will review and reply to your message as soon as possible.",
        "ooo.preset.national_holiday.title": "National Holiday",
        "ooo.preset.national_holiday.prefix": "Holiday Auto-Reply:",
        "ooo.preset.national_holiday.body": "Thank you for your message. Our office is closed for the national holiday. I will respond promptly once normal business hours resume.",

        "ooo.section.message": "Reply Message",
        "ooo.field.subject_prefix": "Subject Prefix",
        "ooo.field.subject_prefix_placeholder": "Out of Office:",
        "ooo.field.body_placeholder": "Write your vacation auto-reply message…",

        "ooo.section.guardrails": "RFC 3834 Loop-Prevention Guardrails",
        "ooo.guardrails.info": "Automatically sets Auto-Submitted: auto-replied and skips mailing lists, no-reply@, automated notifications, and your own address.",
        "ooo.field.cooldown_label": "Reply once per sender every",
        "ooo.field.cooldown_days_one": "1 day",
        "ooo.field.cooldown_days_many": "%lld days",
        "ooo.field.only_known_senders": "Only reply to trusted or VIP senders",
        "ooo.field.excluded_domains": "Excluded Domains",
        "ooo.field.excluded_domains_placeholder": "Add domain (e.g. alerts.example.com)",
        "ooo.field.add_domain": "Add",
        "ooo.field.no_excluded_domains": "No custom excluded domains",

        "ooo.preview.summary": "Simulated against recent inbox messages for this account (read-only).",
        "ooo.preview.eligible_badge": "%lld Would Reply",
        "ooo.preview.skipped_badge": "%lld Skipped",
        "ooo.preview.refresh": "Run Preview",
        "ooo.preview.loading": "Simulating RFC 3834 rules against recent inbox…",
        "ooo.preview.empty": "No recent inbox messages found for this account.",
        "ooo.preview.item.eligible": "Would Reply",
        "ooo.preview.item.skipped": "Skipped · %@",

        "ooo.skip.disabled": "Responder Off",
        "ooo.skip.outside_schedule": "Outside Schedule",
        "ooo.skip.self_sender": "Own Address",
        "ooo.skip.automated_or_list": "Automated / Mailing List",
        "ooo.skip.excluded_domain": "Excluded Domain",
        "ooo.skip.cooldown_active": "Cooldown Active",
        "ooo.skip.not_known_sender": "Unknown Sender",

        "ooo.action.save": "Save Changes",
        "ooo.action.saving": "Saving…",
        "ooo.toast.saved": "Out of Office settings saved",
        "ooo.error.load_failed": "Failed to load Out of Office settings: %@",
        "ooo.error.save_failed": "Failed to save Out of Office settings: %@",
        "ooo.error.preview_failed": "Failed to run dry-run preview: %@",

        "ooo.section.log": "Sent Auto-Replies & Cooldown",
        "ooo.log.clear_all": "Clear All",
        "ooo.log.reset_sender": "Reset Cooldown",
        "ooo.log.empty": "No auto-replies sent for this account yet.",
        "ooo.log.loading": "Loading cooldown log…",
        "ooo.log.replied_at": "Replied %@",
        "ooo.toast.log_cleared": "Cooldown reset for sender",
        "ooo.toast.log_cleared_all": "All cooldown entries cleared",
        "ooo.error.log_failed": "Failed to update cooldown log: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "ooo.settings.card_title": "假期自动回复（Out of Office）",
        "ooo.settings.card_subtitle": "按账号配置定时假期自动回复，内置 RFC 3834 防循环护栏与收件箱命中预演。",
        "ooo.settings.summary_none": "暂无账号开启假期自动回复",
        "ooo.settings.summary_one": "1 个账号已生效或已排程",
        "ooo.settings.summary_many": "%lld 个账号已生效或已排程",
        "ooo.settings.configure_button": "配置…",

        "ooo.status.off": "未开启",
        "ooo.status.active": "生效中",
        "ooo.status.scheduled": "已排程",
        "ooo.status.expired": "已结束",

        "ooo.sheet.title": "假期自动回复工坊",
        "ooo.sheet.subtitle": "按账号设置假期自动回复，严格遵循 RFC 3834 防邮件循环规则。",
        "ooo.sheet.done": "完成",
        "ooo.sheet.accounts_header": "邮箱账号",
        "ooo.sheet.no_accounts": "请先在「设置 → 账号」中添加邮箱账号，再配置假期自动回复。",

        "ooo.tab.settings": "回复配置",
        "ooo.tab.preview": "命中预演",

        "ooo.section.status": "自动回复开关",
        "ooo.field.enable": "开启假期自动回复",
        "ooo.field.schedule_start": "开始时间",
        "ooo.field.schedule_end": "结束时间",
        "ooo.field.enable_start": "设置开始时间",
        "ooo.field.enable_end": "设置结束时间",
        "ooo.error.invalid_schedule": "结束时间必须晚于或等于开始时间。",

        "ooo.section.presets": "快捷模板",
        "ooo.preset.annual_leave.title": "年假休假",
        "ooo.preset.annual_leave.prefix": "假期自动回复：",
        "ooo.preset.annual_leave.body": "您好，感谢来信。我目前正在休年假，期间可能无法及时查看邮件，返岗后会尽快回复您。如有紧急事项，请联系团队同事协助处理。",
        "ooo.preset.business_travel.title": "商务出差",
        "ooo.preset.business_travel.prefix": "出差自动回复：",
        "ooo.preset.business_travel.body": "您好，感谢来信。我目前正在出差途中，回复邮件可能会有延迟，看到后会尽快与您联系。",
        "ooo.preset.national_holiday.title": "法定节假日",
        "ooo.preset.national_holiday.prefix": "节假日自动回复：",
        "ooo.preset.national_holiday.body": "您好，感谢来信。目前正值法定节假日放假期间，我们将在节后恢复办公的第一时间处理并回复您的邮件。",

        "ooo.section.message": "回复内容",
        "ooo.field.subject_prefix": "主题前缀",
        "ooo.field.subject_prefix_placeholder": "假期自动回复：",
        "ooo.field.body_placeholder": "请输入假期自动回复正文内容…",

        "ooo.section.guardrails": "RFC 3834 防循环安全护栏",
        "ooo.guardrails.info": "自动附带 Auto-Submitted: auto-replied 头，并默认跳过邮件列表、no-reply@、系统通知及本人邮箱地址。",
        "ooo.field.cooldown_label": "同一发件人冷却周期",
        "ooo.field.cooldown_days_one": "1 天",
        "ooo.field.cooldown_days_many": "%lld 天",
        "ooo.field.only_known_senders": "仅回复受信任发件人或 VIP 联系人",
        "ooo.field.excluded_domains": "排除域名列表",
        "ooo.field.excluded_domains_placeholder": "输入域名（如 alerts.example.com）",
        "ooo.field.add_domain": "添加",
        "ooo.field.no_excluded_domains": "暂无自定义排除域名",

        "ooo.preview.summary": "基于当前账号最近收件箱邮件进行只读预演，不会发送任何真实邮件。",
        "ooo.preview.eligible_badge": "%lld 封将回复",
        "ooo.preview.skipped_badge": "%lld 封安全跳过",
        "ooo.preview.refresh": "重新预演",
        "ooo.preview.loading": "正在基于最近收件箱运行 RFC 3834 规则预演…",
        "ooo.preview.empty": "当前账号暂无可用于预演的近期收件箱邮件。",
        "ooo.preview.item.eligible": "将自动回复",
        "ooo.preview.item.skipped": "已跳过 · %@",

        "ooo.skip.disabled": "未开启",
        "ooo.skip.outside_schedule": "不在排程时段",
        "ooo.skip.self_sender": "本人邮箱",
        "ooo.skip.automated_or_list": "系统通知 / 邮件列表",
        "ooo.skip.excluded_domain": "排除域名",
        "ooo.skip.cooldown_active": "冷却期内",
        "ooo.skip.not_known_sender": "非受信任发件人",

        "ooo.action.save": "保存配置",
        "ooo.action.saving": "正在保存…",
        "ooo.toast.saved": "假期自动回复配置已保存",
        "ooo.error.load_failed": "加载假期自动回复配置失败：%@",
        "ooo.error.save_failed": "保存假期自动回复配置失败：%@",
        "ooo.error.preview_failed": "运行命中预演失败：%@",

        "ooo.section.log": "已发送自动回复与冷却记录",
        "ooo.log.clear_all": "清空全部",
        "ooo.log.reset_sender": "重置冷却",
        "ooo.log.empty": "此账号暂未发送过自动回复记录。",
        "ooo.log.loading": "正在加载冷却记录…",
        "ooo.log.replied_at": "回复于 %@",
        "ooo.toast.log_cleared": "已重置该发件人冷却期",
        "ooo.toast.log_cleared_all": "已清空全部冷却记录",
        "ooo.error.log_failed": "操作冷却记录失败：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
