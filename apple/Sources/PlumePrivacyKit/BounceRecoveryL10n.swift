import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Bounce & NDR Recovery Radar (`bounce-ndr-recovery-radar`).
public enum BounceRecoveryL10n: Sendable {
    public static let enTable: [String: String] = [
        // Failure kinds
        "bounce.kind.hard_bounce": "Hard Bounce",
        "bounce.kind.mailbox_full": "Mailbox Full",
        "bounce.kind.policy_block": "Policy Block",
        "bounce.kind.soft_bounce": "Soft Bounce",
        "bounce.kind.unknown": "Delivery Notice",

        // Filter pills
        "bounce.filter.all": "All",
        "bounce.filter.hard_bounce": "Hard Bounce",
        "bounce.filter.mailbox_full": "Mailbox Full",
        "bounce.filter.policy_block": "Policy Block",
        "bounce.filter.soft_bounce": "Soft Bounce",
        "bounce.filter.suppressed": "Suppressed",

        // Resolution states
        "bounce.state.open": "Open",
        "bounce.state.suppressed": "Suppressed",
        "bounce.state.resolved": "Resolved",

        // Recommended action hints
        "bounce.action_hint.hard_bounce": "Permanent failure: address does not exist or domain cannot receive mail. Suppress it and verify a new address before resending.",
        "bounce.action_hint.mailbox_full": "Recipient mailbox exceeded its storage quota. Wait before retrying or contact them via an alternate channel.",
        "bounce.action_hint.policy_block": "Rejected by recipient SPF/DKIM/DMARC or anti-spam policy. Check sender authentication and remove suspicious links before resending.",
        "bounce.action_hint.soft_bounce": "Temporary greylisting or server timeout. Safe to retry later without permanently suppressing this contact.",
        "bounce.action_hint.unknown": "Remote mail server returned a delivery notice. Inspect the diagnostic reason before resending.",

        // Inline diagnostic card
        "bounce.card.title": "Bounce Diagnostic",
        "bounce.card.recipient_label": "Failed Recipient",
        "bounce.card.unknown_recipient": "(Recipient not parsed)",
        "bounce.card.original_subject_label": "Original Subject",
        "bounce.card.remote_mta_label": "Remote MTA",
        "bounce.card.reason_label": "Diagnostic",
        "bounce.card.action.copy_address": "Copy Address",
        "bounce.card.action.copied": "Copied",
        "bounce.card.action.suppress": "Suppress Address",
        "bounce.card.action.unsuppress": "Unsuppress",
        "bounce.card.action.resolve": "Mark Resolved",
        "bounce.card.action.reopen": "Reopen",
        "bounce.card.action.fix_resend": "Fix & Resend",
        "bounce.card.toast.copied": "Copied %@ to clipboard",
        "bounce.card.toast.suppressed": "Suppressed %@ from future outreach",
        "bounce.card.toast.unsuppressed": "Removed %@ from suppression list",
        "bounce.card.toast.resolved": "Marked bounce diagnostic as resolved",
        "bounce.card.toast.reopened": "Reopened bounce diagnostic",

        // Sent bar entry button
        "bounce.radar.button": "Bounces",
        "bounce.radar.button_help": "Open Bounce & Contact Hygiene Radar (NDR / RFC 3464)",

        // Sheet header & KPIs
        "bounce.sheet.title": "Bounce & Contact Hygiene Radar",
        "bounce.sheet.subtitle": "RFC 3464 & bilingual NDR diagnostics across your mailboxes — 100% local parsing.",
        "bounce.sheet.open_badge": "%lld open",
        "bounce.sheet.demo_badge": "Demo Samples",
        "bounce.sheet.refresh": "Rescan Mailboxes",
        "bounce.sheet.close": "Done",
        "bounce.kpi.total": "Total",
        "bounce.kpi.hard": "Hard Bounce",
        "bounce.kpi.mailbox_full": "Mailbox Full",
        "bounce.kpi.policy_block": "Policy Block",
        "bounce.kpi.suppressed": "Suppressed",

        // Controls
        "bounce.search.placeholder": "Search recipient, code, MTA, or subject…",
        "bounce.search.clear": "Clear search",
        "bounce.toggle.only_open": "Open Only",
        "bounce.toggle.show_all": "All States",

        // Row actions & metadata
        "bounce.row.locate": "Open Bounce",
        "bounce.row.locate_help": "Jump to original bounce email in mailbox",
        "bounce.row.fix_resend": "Fix & Resend",
        "bounce.row.fix_resend_help": "Open Compose with pre-filled subject to fix recipient or retry",
        "bounce.row.suppress": "Suppress",
        "bounce.row.unsuppress": "Unsuppress",
        "bounce.row.resolve": "Resolve",
        "bounce.row.reopen": "Reopen",
        "bounce.row.copy": "Copy",
        "bounce.row.demo_tag": "Demo",

        // Empty states
        "bounce.empty.all.title": "Zero Bounces Detected",
        "bounce.empty.all.subtitle": "No RFC 3464 or MAILER-DAEMON delivery failures were found in your currently loaded messages.",
        "bounce.empty.filtered.title": "No Matching Bounces",
        "bounce.empty.filtered.subtitle": "Adjust your category filter, Open Only toggle, or search query to inspect other bounces.",
        "bounce.empty.reset_filters": "Reset Filters",

        // Export & Footer
        "bounce.action.copy_markdown": "Copy Markdown",
        "bounce.action.export_markdown": "Export Markdown…",
        "bounce.action.export_csv": "Export CSV…",
        "bounce.action.reveal_finder": "Reveal in Finder",
        "bounce.export.csv_panel_title": "Export Bounce Hygiene Report (CSV)",
        "bounce.export.csv_default_name": "bounce-hygiene-report.csv",
        "bounce.export.md_panel_title": "Export Bounce Hygiene Report (Markdown)",
        "bounce.export.md_default_name": "bounce-hygiene-report.md",
        "bounce.feedback.copied_markdown": "Copied %lld diagnostic(s) as Markdown table",
        "bounce.feedback.exported_csv": "Exported %lld record(s) to %@",
        "bounce.feedback.exported_md": "Exported %lld record(s) to %@",
        "bounce.feedback.export_failed": "Export failed: %@",
        "bounce.feedback.empty_export": "Nothing to export under current filters",
        "bounce.feedback.demo_locate_hint": "Demo sample: diagnostic report for %@ is simulated locally.",

        // Export headers
        "bounce.export.col.recipient": "Failed Recipient",
        "bounce.export.col.kind": "Failure Kind",
        "bounce.export.col.smtp": "SMTP Code",
        "bounce.export.col.enhanced": "Enhanced Code",
        "bounce.export.col.mta": "Remote MTA",
        "bounce.export.col.state": "State",
        "bounce.export.col.subject": "Original Subject",
        "bounce.export.col.reason": "Diagnostic Reason",
        "bounce.export.col.link": "Message Link",
        "bounce.export.md_title": "Bounce & Contact Hygiene Audit",
        "bounce.export.md_summary": "Total: %lld | Open: %lld | Hard Bounce: %lld | Mailbox Full: %lld | Policy Block: %lld | Suppressed: %lld",

        // Compose handoff
        "bounce.compose.fix_note_hard": "[Note: Previous address %@ bounced (%@). Please enter an updated recipient before sending.]",
        "bounce.compose.fix_note_retry": "[Note: Follow-up after previous delivery failure (%@).]",
        "bounce.subject.fallback": "(No Subject)",
    ]

    public static let zhHansTable: [String: String] = [
        // Failure kinds
        "bounce.kind.hard_bounce": "永久退信",
        "bounce.kind.mailbox_full": "邮箱已满",
        "bounce.kind.policy_block": "策略拒收",
        "bounce.kind.soft_bounce": "临时退信",
        "bounce.kind.unknown": "退信通知",

        // Filter pills
        "bounce.filter.all": "全部",
        "bounce.filter.hard_bounce": "永久退信",
        "bounce.filter.mailbox_full": "邮箱已满",
        "bounce.filter.policy_block": "策略拒收",
        "bounce.filter.soft_bounce": "临时退信",
        "bounce.filter.suppressed": "已抑制",

        // Resolution states
        "bounce.state.open": "待处理",
        "bounce.state.suppressed": "已抑制",
        "bounce.state.resolved": "已解决",

        // Recommended action hints
        "bounce.action_hint.hard_bounce": "永久性投递失败：收件人地址不存在或域名无法收信。建议立即抑制该地址，核实新地址后再重发。",
        "bounce.action_hint.mailbox_full": "对方邮箱空间或配额已满。建议稍后再试，或通过其他渠道联系对方清理收件箱。",
        "bounce.action_hint.policy_block": "被对方 SPF/DKIM/DMARC 或反垃圾策略拒收。请检查发件域认证并精简敏感链接后重发。",
        "bounce.action_hint.soft_bounce": "对方服务器临时灰名单或连接超时，可稍后安全重试，无需永久拉黑该联系人。",
        "bounce.action_hint.unknown": "远端邮件服务器返回投递异常通知，请核对诊断原因后再决定是否重发。",

        // Inline diagnostic card
        "bounce.card.title": "退信诊断",
        "bounce.card.recipient_label": "失败收件人",
        "bounce.card.unknown_recipient": "（未解析出收件人）",
        "bounce.card.original_subject_label": "原邮件主题",
        "bounce.card.remote_mta_label": "远端 MTA",
        "bounce.card.reason_label": "诊断详情",
        "bounce.card.action.copy_address": "复制地址",
        "bounce.card.action.copied": "已复制",
        "bounce.card.action.suppress": "抑制此地址",
        "bounce.card.action.unsuppress": "解除抑制",
        "bounce.card.action.resolve": "标记已解决",
        "bounce.card.action.reopen": "重新打开",
        "bounce.card.action.fix_resend": "修正后重发",
        "bounce.card.toast.copied": "已复制 %@ 到剪贴板",
        "bounce.card.toast.suppressed": "已抑制 %@，避免后续误发",
        "bounce.card.toast.unsuppressed": "已将 %@ 移出抑制列表",
        "bounce.card.toast.resolved": "已将该退信诊断标记为已解决",
        "bounce.card.toast.reopened": "已重新打开该退信诊断",

        // Sent bar entry button
        "bounce.radar.button": "退信雷达",
        "bounce.radar.button_help": "打开退信诊断与联系人卫生雷达（DSN / RFC 3464）",

        // Sheet header & KPIs
        "bounce.sheet.title": "退信诊断与联系人卫生雷达",
        "bounce.sheet.subtitle": "纯本地解析 RFC 3464 与中英文系统退信，识别死链邮箱并保护发信声誉。",
        "bounce.sheet.open_badge": "%lld 条待处理",
        "bounce.sheet.demo_badge": "演示样本",
        "bounce.sheet.refresh": "重新扫描邮箱",
        "bounce.sheet.close": "完成",
        "bounce.kpi.total": "总退信",
        "bounce.kpi.hard": "永久退信",
        "bounce.kpi.mailbox_full": "邮箱已满",
        "bounce.kpi.policy_block": "策略拒收",
        "bounce.kpi.suppressed": "已抑制",

        // Controls
        "bounce.search.placeholder": "搜索收件人、状态码、MTA 或主题…",
        "bounce.search.clear": "清除搜索",
        "bounce.toggle.only_open": "仅待处理",
        "bounce.toggle.show_all": "全部状态",

        // Row actions & metadata
        "bounce.row.locate": "定位原退信",
        "bounce.row.locate_help": "跳转到原退信邮件详情",
        "bounce.row.fix_resend": "修正并写信",
        "bounce.row.fix_resend_help": "打开写信窗口并预填主题，修正坏地址或重新投递",
        "bounce.row.suppress": "抑制地址",
        "bounce.row.unsuppress": "解除抑制",
        "bounce.row.resolve": "标记已处理",
        "bounce.row.reopen": "重新打开",
        "bounce.row.copy": "复制",
        "bounce.row.demo_tag": "演示",

        // Empty states
        "bounce.empty.all.title": "未检测到退信",
        "bounce.empty.all.subtitle": "当前已加载的邮件中未发现 RFC 3464 或 MAILER-DAEMON 退信通知。",
        "bounce.empty.filtered.title": "无匹配退信记录",
        "bounce.empty.filtered.subtitle": "可调整分类筛选、关闭「仅待处理」或清空搜索词查看其他退信。",
        "bounce.empty.reset_filters": "重置筛选",

        // Export & Footer
        "bounce.action.copy_markdown": "复制 Markdown",
        "bounce.action.export_markdown": "导出 Markdown…",
        "bounce.action.export_csv": "导出 CSV…",
        "bounce.action.reveal_finder": "在访达中显示",
        "bounce.export.csv_panel_title": "导出退信卫生审计报告 (CSV)",
        "bounce.export.csv_default_name": "bounce-hygiene-report.csv",
        "bounce.export.md_panel_title": "导出退信卫生审计报告 (Markdown)",
        "bounce.export.md_default_name": "bounce-hygiene-report.md",
        "bounce.feedback.copied_markdown": "已复制 %lld 条退信诊断为 Markdown 表格",
        "bounce.feedback.exported_csv": "已导出 %lld 条记录至 %@",
        "bounce.feedback.exported_md": "已导出 %lld 条记录至 %@",
        "bounce.feedback.export_failed": "导出失败：%@",
        "bounce.feedback.empty_export": "当前筛选条件下无可导出的退信记录",
        "bounce.feedback.demo_locate_hint": "演示样本：针对 %@ 的退信诊断为本地模拟数据。",

        // Export headers
        "bounce.export.col.recipient": "失败收件人",
        "bounce.export.col.kind": "退信类型",
        "bounce.export.col.smtp": "SMTP 状态码",
        "bounce.export.col.enhanced": "增强状态码",
        "bounce.export.col.mta": "远端 MTA",
        "bounce.export.col.state": "处置状态",
        "bounce.export.col.subject": "原邮件主题",
        "bounce.export.col.reason": "诊断原因",
        "bounce.export.col.link": "邮件链接",
        "bounce.export.md_title": "退信与联系人卫生审计报告",
        "bounce.export.md_summary": "总计：%lld | 待处理：%lld | 永久退信：%lld | 邮箱已满：%lld | 策略拒收：%lld | 已抑制：%lld",

        // Compose handoff
        "bounce.compose.fix_note_hard": "[提示：原地址 %@ 已退信（%@），请填写核实后的新收件人再发送。]",
        "bounce.compose.fix_note_retry": "[提示：针对此前投递失败（%@）的重试跟进。]",
        "bounce.subject.fallback": "（无主题）",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
