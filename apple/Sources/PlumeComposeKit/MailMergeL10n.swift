import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Compose Personalized Mail Merge Studio.
public enum MailMergeL10n: Sendable {
    public static let enTable: [String: String] = [
        "merge.toolbar.button": "Merge",
        "merge.toolbar.help": "Personalized Mail Merge Studio (CSV / Contacts)",

        "merge.sheet.title": "Mail Merge Studio",
        "merge.sheet.subtitle": "Send individualized 1-on-1 emails without CC/BCC leaks",
        "merge.sheet.close": "Done",

        "merge.source.import_csv": "Import CSV/TSV",
        "merge.source.paste_toggle": "Edit CSV/TSV",
        "merge.source.from_contacts": "From Contacts",
        "merge.source.load_demo": "Load Demo Sample",
        "merge.source.use_demo_template": "Insert Sample Template",
        "merge.source.paste_placeholder": "Paste CSV or TSV rows with an email column, e.g.:\nemail,name,company\nalex@acme.com,Alex,Acme",
        "merge.source.clear": "Clear",

        "merge.contacts.title": "Pick Contacts",
        "merge.contacts.search_placeholder": "Filter contacts...",
        "merge.contacts.empty": "No saved contacts available yet.",
        "merge.contacts.add_selected_fmt": "Add %lld Contacts",

        "merge.summary.recipients_fmt": "%lld recipients ready",
        "merge.summary.email_col_fmt": "Email column: %@",
        "merge.summary.no_email_col": "No email column detected",
        "merge.summary.duplicates_fmt": "%lld duplicate skipped",
        "merge.summary.invalid_fmt": "%lld invalid skipped",
        "merge.summary.capped_fmt": "%lld over %lld limit trimmed",
        "merge.skipped.click_hint": "Click to inspect skipped rows",
        "merge.skipped.duplicates_title_fmt": "Skipped Duplicates (%lld)",
        "merge.skipped.invalid_title_fmt": "Skipped Invalid Rows (%lld)",
        "merge.skipped.row_fmt": "Row #%lld",
        "merge.skipped.first_seen_fmt": "matches row #%lld",
        "merge.skipped.reason_empty": "Empty email",
        "merge.skipped.reason_invalid": "Invalid format",
        "merge.skipped.empty_value": "(empty)",
        "merge.skipped.more_fmt": "+%lld more not shown",

        "merge.variables.title": "Variables",
        "merge.variables.target_body": "Body",
        "merge.variables.target_subject": "Subject",
        "merge.variables.insert_hint": "Click a chip to insert into %@",
        "merge.variables.inserted_fmt": "Inserted {{%@}}",
        "merge.variables.missing_batch_fmt": "%lld recipient(s) have unresolved variables",
        "merge.variables.missing_row_fmt": "Missing for this recipient: %@",

        "merge.preview.title": "Live Recipient Preview",
        "merge.preview.counter_fmt": "%lld / %lld",
        "merge.preview.prev_help": "Previous recipient",
        "merge.preview.next_help": "Next recipient",
        "merge.preview.from_label": "From",
        "merge.preview.to_label": "To",
        "merge.preview.subject_label": "Subject",
        "merge.preview.empty_subject": "(No subject)",
        "merge.preview.empty_body": "(Empty body — write your template in Compose)",
        "merge.preview.mode_markdown": "Markdown → HTML",
        "merge.preview.mode_source": "Source",
        "merge.preview.mode_rendered": "Rendered",
        "merge.preview.mode_toggle_help": "Switch between template text and rendered HTML preview",
        "merge.preview.attachments_fmt": "%lld attachment(s)",
        "merge.preview.empty_state_title": "Import a CSV, pick contacts, or load the demo sample",
        "merge.preview.empty_state_subtitle": "Each recipient receives a separate 1-on-1 message rendered with {{variable}} placeholders.",

        "merge.pacing.label": "Pacing",
        "merge.pacing.immediate_undo": "Undo Window",
        "merge.pacing.stagger_5s": "+5s / email",
        "merge.pacing.stagger_15s": "+15s / email",
        "merge.pacing.stagger_30s": "+30s / email",
        "merge.pacing.span_fmt": "Total span ~%llds",

        "merge.action.enqueue_fmt": "Queue %lld Emails",
        "merge.action.enqueuing_fmt": "Queueing %lld / %lld...",
        "merge.action.retry_failed": "Retry Failed",
        "merge.action.attachments_busy": "Wait for attachments to finish uploading before queueing.",
        "merge.action.empty_content": "Add a subject or body in Compose before queueing.",

        "merge.alert.missing_vars.title": "Unresolved Variables Detected",
        "merge.alert.missing_vars.message_fmt": "%lld recipient(s) still have unfilled {{variable}} placeholders. Queue anyway?",
        "merge.alert.missing_vars.confirm": "Queue Anyway",
        "merge.alert.missing_vars.cancel": "Review Template",

        "merge.results.title": "Outbox Queue Status",
        "merge.results.summary_fmt": "%lld queued · %lld failed",
        "merge.results.status.queued": "Queued",
        "merge.results.status.scheduled": "Scheduled",
        "merge.results.status.failed": "Failed",
        "merge.results.status.pending": "Pending",
        "merge.results.error_import_fmt": "Could not read CSV file: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "merge.toolbar.button": "群发",
        "merge.toolbar.help": "个性化群发工坊（CSV / 通讯录导入与逐人预览）",

        "merge.sheet.title": "个性化群发工坊",
        "merge.sheet.subtitle": "逐人渲染主题与正文，无需抄送/密送即可 1 对 1 安全发送",
        "merge.sheet.close": "完成",

        "merge.source.import_csv": "导入 CSV/TSV",
        "merge.source.paste_toggle": "粘贴/编辑 CSV",
        "merge.source.from_contacts": "从通讯录选择",
        "merge.source.load_demo": "加载演示样本",
        "merge.source.use_demo_template": "填入示例模板",
        "merge.source.paste_placeholder": "粘贴包含邮箱列的 CSV 或 TSV 内容，例如：\nemail,name,company\nalex@acme.com,Alex,Acme",
        "merge.source.clear": "清空",

        "merge.contacts.title": "选择联系人",
        "merge.contacts.search_placeholder": "筛选联系人...",
        "merge.contacts.empty": "暂无可用的已保存联系人。",
        "merge.contacts.add_selected_fmt": "添加 %lld 位联系人",

        "merge.summary.recipients_fmt": "%lld 位收件人就绪",
        "merge.summary.email_col_fmt": "邮箱列：%@",
        "merge.summary.no_email_col": "未检测到邮箱列",
        "merge.summary.duplicates_fmt": "已去重 %lld 条",
        "merge.summary.invalid_fmt": "已跳过 %lld 条无效邮箱",
        "merge.summary.capped_fmt": "超出 %lld 封上限，已截断 %lld 条",
        "merge.skipped.click_hint": "点击查看被跳过行明细",
        "merge.skipped.duplicates_title_fmt": "已跳过重复行（%lld）",
        "merge.skipped.invalid_title_fmt": "已跳过无效行（%lld）",
        "merge.skipped.row_fmt": "第 %lld 行",
        "merge.skipped.first_seen_fmt": "与第 %lld 行重复",
        "merge.skipped.reason_empty": "邮箱为空",
        "merge.skipped.reason_invalid": "格式无效",
        "merge.skipped.empty_value": "（空）",
        "merge.skipped.more_fmt": "其余 %lld 条已折叠",

        "merge.variables.title": "模板变量",
        "merge.variables.target_body": "正文",
        "merge.variables.target_subject": "主题",
        "merge.variables.insert_hint": "点击变量胶囊插入到%@",
        "merge.variables.inserted_fmt": "已插入 {{%@}}",
        "merge.variables.missing_batch_fmt": "%lld 位收件人存在未解析的变量",
        "merge.variables.missing_row_fmt": "当前收件人缺失变量：%@",

        "merge.preview.title": "实时逐人预览",
        "merge.preview.counter_fmt": "%lld / %lld",
        "merge.preview.prev_help": "上一位收件人",
        "merge.preview.next_help": "下一位收件人",
        "merge.preview.from_label": "发件人",
        "merge.preview.to_label": "收件人",
        "merge.preview.subject_label": "主题",
        "merge.preview.empty_subject": "（无主题）",
        "merge.preview.empty_body": "（正文为空 — 请在写信窗编写包含 {{变量}} 的模板）",
        "merge.preview.mode_markdown": "Markdown → HTML",
        "merge.preview.mode_source": "源码",
        "merge.preview.mode_rendered": "渲染预览",
        "merge.preview.mode_toggle_help": "切换模板原文与渲染后的 HTML 预览",
        "merge.preview.attachments_fmt": "%lld 个附件",
        "merge.preview.empty_state_title": "导入 CSV、从通讯录挑选或加载演示样本",
        "merge.preview.empty_state_subtitle": "每位收件人都会收到独立的 1 对 1 邮件，按 {{变量}} 实时渲染。",

        "merge.pacing.label": "错峰节奏",
        "merge.pacing.immediate_undo": "撤销窗口",
        "merge.pacing.stagger_5s": "每封 +5秒",
        "merge.pacing.stagger_15s": "每封 +15秒",
        "merge.pacing.stagger_30s": "每封 +30秒",
        "merge.pacing.span_fmt": "总跨度约 %lld秒",

        "merge.action.enqueue_fmt": "加入队列发送 %lld 封",
        "merge.action.enqueuing_fmt": "正在排队 %lld / %lld...",
        "merge.action.retry_failed": "重试失败项",
        "merge.action.attachments_busy": "请等待附件上传完成后再加入群发队列。",
        "merge.action.empty_content": "请先在写信窗填写邮件主题或正文。",

        "merge.alert.missing_vars.title": "检测到未解析的模板变量",
        "merge.alert.missing_vars.message_fmt": "仍有 %lld 位收件人存在空的 {{变量}} 占位符，确认继续加入队列吗？",
        "merge.alert.missing_vars.confirm": "仍然发送",
        "merge.alert.missing_vars.cancel": "回去检查",

        "merge.results.title": "发件箱队列状态",
        "merge.results.summary_fmt": "%lld 封已排队 · %lld 封失败",
        "merge.results.status.queued": "已入队",
        "merge.results.status.scheduled": "已定时",
        "merge.results.status.failed": "失败",
        "merge.results.status.pending": "等待中",
        "merge.results.error_import_fmt": "无法读取 CSV 文件：%@",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
