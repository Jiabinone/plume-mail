import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// ZIP Archive AI Bilingual Manifest, Deliverable Audit & Cross-Language Reply Studio.
public enum ZipArchiveAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(
            format: string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    public static let enTable: [String: String] = [
        // Header Toggle & Drawer Chrome
        "zip_ai.header.toggle": "AI Manifest",
        "zip_ai.header.toggle_help": "Open AI Bilingual Manifest, Deliverable Audit & Cross-Language Reply Studio",
        "zip_ai.drawer.title": "AI Manifest Studio",
        "zip_ai.drawer.language_label": "Target language",
        "zip_ai.drawer.refresh_help": "Refresh AI manifest audit or bilingual filenames",
        "zip_ai.drawer.close_help": "Close AI Manifest drawer",
        "zip_ai.drawer.retry": "Retry",

        // Drawer Tabs
        "zip_ai.tab.audit": "Audit",
        "zip_ai.tab.bilingual": "Bilingual",

        // Status Badges & AI-Disabled Banner
        "zip_ai.badge.cached": "Cached",
        "zip_ai.badge.demo": "Demo AI",
        "zip_ai.badge.local": "Local Audit",
        "zip_ai.badge.live": "Live AI",
        "zip_ai.badge.source_lang": "Detected: %@",
        "zip_ai.ai_disabled.banner": "AI is disabled — showing local heuristic manifest audit. Enable AI for live deliverable intelligence and bilingual paths.",
        "zip_ai.ai_disabled.open_settings": "Open AI Settings…",

        // Extraction Guidance
        "zip_ai.guidance.safe_all": "Safe to Extract All",
        "zip_ai.guidance.selective_safe_only": "Extract Safe Files Only",
        "zip_ai.guidance.quarantine_reject": "Quarantine / Reject Archive",

        // Deliverable Check Statuses
        "zip_ai.check_status.present": "Present",
        "zip_ai.check_status.missing_suspected": "Missing?",
        "zip_ai.check_status.needs_review": "Review",

        // Audit Tab Sections
        "zip_ai.audit.loading": "Auditing ZIP manifest, deliverables, and risk findings…",
        "zip_ai.audit.empty": "Run AI Manifest Audit to summarize deliverables and explain flagged entries.",
        "zip_ai.audit.run_now": "Run Manifest Audit",
        "zip_ai.audit.summary_heading": "Package Summary",
        "zip_ai.audit.guidance_heading": "Extraction Guidance",
        "zip_ai.audit.categories_heading": "Deliverable Rollup",
        "zip_ai.audit.category_count": "%lld files",
        "zip_ai.audit.risks_heading": "Forensic Risk Insights (%1$lld selected / %2$lld)",
        "zip_ai.audit.risks_hint": "Click a finding to inspect the file; check items to cite in your reply",
        "zip_ai.audit.no_risks": "No security red flags detected across archive entries.",
        "zip_ai.audit.checks_heading": "Completeness Checks (%lld)",
        "zip_ai.audit.checks_hint": "Check missing or review items to include in follow-up",
        "zip_ai.audit.locate_entry": "Inspect",

        // Bilingual Tree Tab & Inline Rows
        "zip_ai.bilingual.loading": "Translating ZIP filenames and folder paths with glossary…",
        "zip_ai.bilingual.empty": "Translate archive filenames and nested paths while keeping extensions intact.",
        "zip_ai.bilingual.run_now": "Translate Filenames",
        "zip_ai.bilingual.ai_disabled_empty": "Enable AI in Settings to run live glossary-aware filename translation.",
        "zip_ai.bilingual.mode.original": "Original",
        "zip_ai.bilingual.mode.bilingual": "Bilingual",
        "zip_ai.bilingual.inline_label": "Inline list:",
        "zip_ai.bilingual.glossary_badge": "%lld glossary terms",
        "zip_ai.bilingual.count_badge": "%lld paths translated",
        "zip_ai.bilingual.truncated_notice": "Large archive capped at the first 80 entries for fast filename translation.",
        "zip_ai.bilingual.no_changes": "Filenames already match the selected language or have no translatable stems.",

        // Drawer Footer & Clipboard Feedback
        "zip_ai.drawer.copy_manifest": "Copy Bilingual Manifest MD",
        "zip_ai.drawer.draft_reply": "Draft Cross-Language Reply",
        "zip_ai.drawer.draft_reply_count": "Draft Reply (%lld selected)",
        "zip_ai.feedback.copied_manifest": "Bilingual ZIP manifest Markdown copied to clipboard.",
        "zip_ai.error.generic": "AI request failed: %@",

        // Reply Studio Sheet
        "zip_ai.reply.title": "Cross-Language Archive Reply Studio",
        "zip_ai.reply.subtitle": "Confirm receipt, request missing files, or reject unsafe deliverables with back-translation.",
        "zip_ai.reply.close": "Close",
        "zip_ai.reply.intent_heading": "Reply Intent",
        "zip_ai.reply.tone_heading": "Tone",
        "zip_ai.reply.language_heading": "Reply Language",
        "zip_ai.reply.detected_hint": "Source: %@",
        "zip_ai.reply.entries_heading": "Cited Entries (%1$lld / %2$lld)",
        "zip_ai.reply.select_risky": "Risky",
        "zip_ai.reply.select_all": "All",
        "zip_ai.reply.clear_all": "None",
        "zip_ai.reply.checks_heading": "Missing / Review Notes (%lld)",
        "zip_ai.reply.generate": "Generate Reply",
        "zip_ai.reply.regenerate": "Regenerate Reply",
        "zip_ai.reply.generating": "Drafting cross-language reply & native back-translation…",
        "zip_ai.reply.draft_heading": "Target Reply (%@)",
        "zip_ai.reply.recipient_label": "To",
        "zip_ai.reply.recipient_placeholder": "Enter sender email address…",
        "zip_ai.reply.subject_label": "Subject",
        "zip_ai.reply.body_label": "Message Body",
        "zip_ai.reply.back_heading": "Back-Translation (%@)",
        "zip_ai.reply.back_hint": "Verify intent & accuracy before sending",
        "zip_ai.reply.guard_heading": "Manifest Fact Guard",
        "zip_ai.reply.guard_summary": "%1$lld / %2$lld verified",
        "zip_ai.reply.guard_empty": "Archive name and cited filenames will be checked here.",
        "zip_ai.reply.guard_ok": "Exact",
        "zip_ai.reply.guard_missing": "Missing",
        "zip_ai.reply.copy_draft": "Copy Draft",
        "zip_ai.reply.open_compose": "Open in Compose",
        "zip_ai.reply.copied": "Reply draft copied to clipboard.",
        "zip_ai.reply.toast_compose": "Archive reply loaded into Compose.",

        // Reply Intents
        "zip_ai.intent.confirm_receipt": "Confirm Receipt & Manifest",
        "zip_ai.intent.confirm_receipt.desc": "Acknowledge archive delivery and summarize received files.",
        "zip_ai.intent.request_missing": "Request Missing Deliverables",
        "zip_ai.intent.request_missing.desc": "Follow up on missing or incomplete files in the bundle.",
        "zip_ai.intent.flag_unsafe_reupload": "Flag Unsafe File & Re-Upload",
        "zip_ai.intent.flag_unsafe_reupload.desc": "Reject risky scripts/lures and request a clean archive.",
        "zip_ai.intent.clarify_version": "Ask Filename / Version Clarification",
        "zip_ai.intent.clarify_version.desc": "Confirm file naming, language version, or nested archives.",

        // Reply Tones
        "zip_ai.tone.diplomatic": "Diplomatic",
        "zip_ai.tone.direct": "Direct",
        "zip_ai.tone.compliance_strict": "Compliance-Strict",

        // Markdown Export Headings
        "zip_ai.md.title": "ZIP Archive AI Bilingual Manifest",
        "zip_ai.md.archive": "Archive",
        "zip_ai.md.package_type": "Package Archetype",
        "zip_ai.md.guidance": "Extraction Guidance",
        "zip_ai.md.entries": "Entries",
        "zip_ai.md.summary": "Executive Summary",
        "zip_ai.md.categories": "Deliverable Categories",
        "zip_ai.md.risks": "Forensic Risk Insights",
        "zip_ai.md.checks": "Deliverable Completeness Checks",
        "zip_ai.md.tree": "Bilingual Entry Manifest",
        "zip_ai.md.table_header": "| Original Path | Translated Path | Size | Risk Verdict |",
    ]

    public static let zhHansTable: [String: String] = [
        // Header Toggle & Drawer Chrome
        "zip_ai.header.toggle": "AI 清单",
        "zip_ai.header.toggle_help": "打开 ZIP AI 双语清单、交付完整性审计与跨语言回复工作室",
        "zip_ai.drawer.title": "AI 清单工作室",
        "zip_ai.drawer.language_label": "目标语言",
        "zip_ai.drawer.refresh_help": "重新生成 AI 清单审计或双语文件名翻译",
        "zip_ai.drawer.close_help": "关闭 AI 清单抽屉",
        "zip_ai.drawer.retry": "重试",

        // Drawer Tabs
        "zip_ai.tab.audit": "交付审计",
        "zip_ai.tab.bilingual": "双语目录",

        // Status Badges & AI-Disabled Banner
        "zip_ai.badge.cached": "已缓存",
        "zip_ai.badge.demo": "演示 AI",
        "zip_ai.badge.local": "本地审计",
        "zip_ai.badge.live": "实时 AI",
        "zip_ai.badge.source_lang": "检测语言：%@",
        "zip_ai.ai_disabled.banner": "AI 功能未开启，当前显示本地启发式清单审计。开启 AI 后可获得完整交付解读与双语路径翻译。",
        "zip_ai.ai_disabled.open_settings": "前往 AI 设置…",

        // Extraction Guidance
        "zip_ai.guidance.safe_all": "可安全全部解压",
        "zip_ai.guidance.selective_safe_only": "仅提取安全文件",
        "zip_ai.guidance.quarantine_reject": "隔离 / 退回压缩包",

        // Deliverable Check Statuses
        "zip_ai.check_status.present": "已包含",
        "zip_ai.check_status.missing_suspected": "疑似缺失",
        "zip_ai.check_status.needs_review": "待复核",

        // Audit Tab Sections
        "zip_ai.audit.loading": "正在审计 ZIP 清单、交付物分类与风险条目…",
        "zip_ai.audit.empty": "运行 AI 清单审计，快速总结交付内容并解读风险文件。",
        "zip_ai.audit.run_now": "运行清单审计",
        "zip_ai.audit.summary_heading": "压缩包概览",
        "zip_ai.audit.guidance_heading": "解压处置建议",
        "zip_ai.audit.categories_heading": "交付物分类汇总",
        "zip_ai.audit.category_count": "%lld 个文件",
        "zip_ai.audit.risks_heading": "取证风险解读（已选 %1$lld / %2$lld）",
        "zip_ai.audit.risks_hint": "点击条目定位文件；勾选后可带入跨语言回复",
        "zip_ai.audit.no_risks": "压缩包内未检测到安全风险红旗。",
        "zip_ai.audit.checks_heading": "交付完整性检查（%lld）",
        "zip_ai.audit.checks_hint": "勾选缺失或待复核条目以便在回复中追问",
        "zip_ai.audit.locate_entry": "定位",

        // Bilingual Tree Tab & Inline Rows
        "zip_ai.bilingual.loading": "正在结合术语表批量翻译 ZIP 文件名与目录路径…",
        "zip_ai.bilingual.empty": "一键翻译压缩包内文件名与子目录路径，并严格保留原始后缀名。",
        "zip_ai.bilingual.run_now": "翻译文件名",
        "zip_ai.bilingual.ai_disabled_empty": "请在设置中启用 AI，以运行支持术语表的实时双语文件名翻译。",
        "zip_ai.bilingual.mode.original": "仅原文",
        "zip_ai.bilingual.mode.bilingual": "双语对照",
        "zip_ai.bilingual.inline_label": "列表显示：",
        "zip_ai.bilingual.glossary_badge": "%lld 条术语生效",
        "zip_ai.bilingual.count_badge": "已译 %lld 条路径",
        "zip_ai.bilingual.truncated_notice": "大型压缩包仅翻译前 80 条路径以保证响应速度。",
        "zip_ai.bilingual.no_changes": "文件名与目标语言一致，或暂无可翻译路径段。",

        // Drawer Footer & Clipboard Feedback
        "zip_ai.drawer.copy_manifest": "复制双语清单 Markdown",
        "zip_ai.drawer.draft_reply": "起草跨语言回复",
        "zip_ai.drawer.draft_reply_count": "起草跨语言回复（已选 %lld 项）",
        "zip_ai.feedback.copied_manifest": "已将双语 ZIP 清单 Markdown 复制到剪贴板。",
        "zip_ai.error.generic": "AI 请求失败：%@",

        // Reply Studio Sheet
        "zip_ai.reply.title": "跨语言压缩包回复工作室",
        "zip_ai.reply.subtitle": "确认收件、追讨缺失交付物或退回高危文件，并附母语回译与文件名核验。",
        "zip_ai.reply.close": "关闭",
        "zip_ai.reply.intent_heading": "回复意图",
        "zip_ai.reply.tone_heading": "语气风格",
        "zip_ai.reply.language_heading": "目标回复语言",
        "zip_ai.reply.detected_hint": "源语言：%@",
        "zip_ai.reply.entries_heading": "引用条目（%1$lld / %2$lld）",
        "zip_ai.reply.select_risky": "仅风险",
        "zip_ai.reply.select_all": "全选",
        "zip_ai.reply.clear_all": "清空",
        "zip_ai.reply.checks_heading": "缺失 / 待复核条目（%lld）",
        "zip_ai.reply.generate": "生成回复草稿",
        "zip_ai.reply.regenerate": "重新生成草稿",
        "zip_ai.reply.generating": "正在生成目标语言回复与母语回译…",
        "zip_ai.reply.draft_heading": "目标语言回复（%@）",
        "zip_ai.reply.recipient_label": "收件人",
        "zip_ai.reply.recipient_placeholder": "输入发件人邮箱地址…",
        "zip_ai.reply.subject_label": "主题",
        "zip_ai.reply.body_label": "正文内容",
        "zip_ai.reply.back_heading": "母语回译核对（%@）",
        "zip_ai.reply.back_hint": "发送前核对措辞与语气",
        "zip_ai.reply.guard_heading": "清单事实护栏",
        "zip_ai.reply.guard_summary": "已精准核验 %1$lld / %2$lld",
        "zip_ai.reply.guard_empty": "此处将实时核对压缩包名称与引用文件名是否准确。",
        "zip_ai.reply.guard_ok": "精准",
        "zip_ai.reply.guard_missing": "缺失",
        "zip_ai.reply.copy_draft": "复制草稿",
        "zip_ai.reply.open_compose": "在写信窗口打开",
        "zip_ai.reply.copied": "已将回复草稿复制到剪贴板。",
        "zip_ai.reply.toast_compose": "压缩包回复草稿已载入写信窗口。",

        // Reply Intents
        "zip_ai.intent.confirm_receipt": "确认收件与清单汇总",
        "zip_ai.intent.confirm_receipt.desc": "向发件人确认已收到压缩包并列出核心文件。",
        "zip_ai.intent.request_missing": "追讨缺失 / 不完整交付物",
        "zip_ai.intent.request_missing.desc": "指出疑似缺失或需补充的交付文件并请补发。",
        "zip_ai.intent.flag_unsafe_reupload": "退回高危文件并请重新上传",
        "zip_ai.intent.flag_unsafe_reupload.desc": "标出可执行脚本/伪装后缀并要求提供干净压缩包。",
        "zip_ai.intent.clarify_version": "询问文件名或版本差异",
        "zip_ai.intent.clarify_version.desc": "核实外语文件名含义、版本号或嵌套压缩包用途。",

        // Reply Tones
        "zip_ai.tone.diplomatic": "礼貌委婉",
        "zip_ai.tone.direct": "清晰直接",
        "zip_ai.tone.compliance_strict": "合规严谨",

        // Markdown Export Headings
        "zip_ai.md.title": "ZIP 压缩包 AI 双语清单报告",
        "zip_ai.md.archive": "压缩包",
        "zip_ai.md.package_type": "交付包类型",
        "zip_ai.md.guidance": "解压处置建议",
        "zip_ai.md.entries": "条目数",
        "zip_ai.md.summary": "执行摘要",
        "zip_ai.md.categories": "交付物分类汇总",
        "zip_ai.md.risks": "取证风险解读",
        "zip_ai.md.checks": "交付完整性检查",
        "zip_ai.md.tree": "双语文件清单",
        "zip_ai.md.table_header": "| 原始路径 | 翻译路径 | 体积 | 风险评级 |",
    ]
}
