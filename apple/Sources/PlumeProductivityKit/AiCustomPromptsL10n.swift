import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Custom AI Prompt Templates Library & One-Click Action Studio.
public enum AiCustomPromptsL10n: Sendable {
    public static let enTable: [String: String] = [
        // Categories
        "category.all": "All",
        "category.reply": "Reply",
        "category.extract": "Extract",
        "category.review": "Review",
        "category.rewrite": "Rewrite",
        "category.custom": "Custom",

        // Action Modes
        "mode.draft_reply": "Draft Reply",
        "mode.draft_reply.desc": "Streams an AI reply draft in the Compose window using this instruction.",
        "mode.copy_prompt": "Copy Prompt",
        "mode.copy_prompt.desc": "Interpolates variables and copies a ready-to-paste prompt locally with zero cloud calls.",

        // Placeholders
        "placeholder.sender": "Sender",
        "placeholder.sender.desc": "Display name and email address of the message sender",
        "placeholder.subject": "Subject",
        "placeholder.subject.desc": "Email subject line",
        "placeholder.date": "Date",
        "placeholder.date.desc": "Formatted timestamp of the email",
        "placeholder.output_language": "Output Language",
        "placeholder.output_language.desc": "Active AI output language preference",
        "placeholder.snippet": "Message Excerpt",
        "placeholder.snippet.desc": "Sanitized, length-capped email body excerpt",

        // Fallbacks
        "fallback.unknown_sender": "(Unknown sender)",
        "fallback.no_subject": "(No subject)",
        "fallback.unknown_date": "(Unknown date)",
        "fallback.empty_body": "(Empty message body)",
        "fallback.copy_suffix": "Copy",

        // Built-in Templates (6 curated starters)
        "builtin.exec_brief.name": "Executive 3-Bullet Brief",
        "builtin.exec_brief.instruction": "Read the email below and produce a crisp 3-bullet executive brief in {{output_language}}: (1) core ask or decision, (2) key dates/numbers, (3) recommended next move.\n\nFrom: {{sender}}\nSubject: {{subject}}\nDate: {{date}}\n\nEmail:\n{{snippet}}",

        "builtin.polite_decline.name": "Polite Decline & Defer",
        "builtin.polite_decline.instruction": "Write a warm, respectful reply in {{output_language}} to {{sender}} regarding \"{{subject}}\". Decline the current request/timing gracefully without over-apologizing, appreciate them reaching out, and leave the door open for a later date.",

        "builtin.extract_ticket.name": "Extract Issue / Ticket Fields",
        "builtin.extract_ticket.instruction": "Convert this email into structured issue-tracker fields in {{output_language}} (Title, Reporter, Priority, Reproduction/Context, Expected Outcome, Open Questions).\n\nFrom: {{sender}}\nSubject: {{subject}}\nDate: {{date}}\n\nMessage:\n{{snippet}}",

        "builtin.next_steps.name": "Confirm Next Steps & Deadlines",
        "builtin.next_steps.instruction": "Draft a concise reply in {{output_language}} to {{sender}} confirming the agreed next steps, owners, and deadlines from \"{{subject}}\". Keep bullet points scannable and ask for quick confirmation if anything is off.",

        "builtin.risk_check.name": "Risk & Missing-Info Check",
        "builtin.risk_check.instruction": "Audit the email below in {{output_language}} for ambiguities, hidden commitments, missing owners, or deadline risks before I reply. List concrete questions I should clarify.\n\nFrom: {{sender}}\nSubject: {{subject}}\nDate: {{date}}\n\nEmail:\n{{snippet}}",

        "builtin.formal_followup.name": "Formal Polite Follow-Up",
        "builtin.formal_followup.instruction": "Draft a polite, professional follow-up reply in {{output_language}} to {{sender}} on \"{{subject}}\" (originally dated {{date}}). Briefly recap the pending item and suggest a clear, low-friction next step.",

        // Demo custom starter
        "demo.custom.weekly_digest.name": "Weekly Status Digest",
        "demo.custom.weekly_digest.instruction": "Summarize the updates in \"{{subject}}\" from {{sender}} into Shipped / In Progress / Blockers bullets in {{output_language}}.\n\n{{snippet}}",

        // Settings Card
        "settings.card.title": "Custom AI Prompt Library",
        "settings.card.footer": "Reusable email prompt templates with {{sender}}, {{subject}}, {{date}}, {{output_language}}, and {{snippet}} variables. Stored locally; --demo stays in memory.",
        "settings.card.description": "Build one-click prompt templates for drafting replies or copying structured context to external tools.",
        "settings.card.count_badge": "%1$lld templates · %2$lld pinned",
        "settings.card.manage": "Manage Prompts…",
        "settings.card.new_prompt": "New Prompt",
        "settings.card.pinned_label": "Pinned Quick Actions",
        "settings.card.no_pinned": "No pinned templates yet. Open the studio to pin your favorites.",

        // Reader Capsule Menu
        "reader.menu.title": "Prompts",
        "reader.menu.help": "Run or copy a custom AI prompt template",
        "reader.menu.pinned_section": "Pinned Prompts",
        "reader.menu.manage": "Manage Prompts…",

        // Studio Sheet
        "studio.title": "AI Prompt Studio",
        "studio.subtitle": "Create reusable email instructions with live variable interpolation",
        "studio.done": "Done",
        "studio.search_placeholder": "Search prompts…",
        "studio.filter.pinned_only": "Pinned",
        "studio.new_prompt": "New Prompt",
        "studio.import": "Import",
        "studio.export": "Export",
        "studio.restore_builtins": "Restore Built-ins",
        "studio.empty_list.title": "No matching prompts",
        "studio.empty_list.subtitle": "Clear filters or create a new custom template.",
        "studio.badge.builtin": "Built-in",
        "studio.badge.pinned": "Pinned",
        "studio.badge.uses": "%1$lld uses",
        "studio.editor.new_title": "New Custom Prompt",
        "studio.editor.edit_title": "Prompt Template",
        "studio.editor.builtin_notice": "Built-in starter templates stay protected from deletion and adapt automatically to your app language until edited.",
        "studio.field.name": "Template Name",
        "studio.field.name_placeholder": "e.g., Turn feedback into Linear ticket",
        "studio.field.icon": "Icon",
        "studio.field.category": "Category",
        "studio.field.mode": "Execution Mode",
        "studio.field.instruction": "Instruction Template",
        "studio.field.variables": "Insert Variable",
        "studio.field.pin_toggle": "Pin to quick prompts menu",
        "studio.action.save": "Save Changes",
        "studio.action.create": "Create Prompt",
        "studio.action.discard": "Revert",
        "studio.action.pin": "Pin",
        "studio.action.unpin": "Unpin",
        "studio.action.duplicate": "Duplicate",
        "studio.action.delete": "Delete",
        "studio.action.delete_confirm": "Confirm Delete",
        "studio.action.cancel": "Cancel",
        "studio.preview.header": "Live Preview",
        "studio.preview.source_selected": "Using selected email: %1$@",
        "studio.preview.source_sample": "Using sample email context",
        "studio.preview.copy": "Copy Preview",
        "studio.preview.run": "Run on Email",
        "studio.sample.sender": "Maya Lin <maya.lin@acme-studio.io>",
        "studio.sample.subject": "Q2 Launch Checklist & API Latency Sign-off",
        "studio.sample.body": "Hi team,\n\nBefore we freeze the Q2 release branch on Friday 16:00, we still need sign-off on the p95 latency regression test and final copy for the migration banner. Can you confirm who owns the rollback runbook and whether Tuesday's customer beta window works?\n\nThanks,\nMaya",

        // Toasts & Status
        "toast.copied_prompt": "Copied Prompt",
        "toast.saved": "Prompt saved",
        "toast.created": "Prompt created",
        "toast.duplicated": "Duplicated as custom prompt",
        "toast.deleted": "Custom prompt deleted",
        "toast.restored_builtins": "Built-in starter prompts restored",
        "toast.exported": "Exported %1$lld prompt templates",
        "toast.imported": "Imported %1$lld templates",
        "toast.imported_with_skipped": "Imported %1$lld templates (%2$lld skipped)",

        // Validation & Import Errors
        "error.empty_name": "Template name cannot be empty.",
        "error.empty_instruction": "Instruction template cannot be empty.",
        "error.payload_too_large": "Import file exceeds the 512 KiB safety limit.",
        "error.invalid_json": "Could not decode prompt library JSON.",
        "error.unsupported_schema": "Unsupported export schema version (%1$lld).",
        "error.too_many_templates": "Template library cannot exceed 100 templates.",
        "error.no_valid_templates": "No valid prompt templates found in the selected file.",
    ]

    public static let zhHansTable: [String: String] = [
        // Categories
        "category.all": "全部",
        "category.reply": "回复",
        "category.extract": "提炼",
        "category.review": "审阅",
        "category.rewrite": "改写",
        "category.custom": "自定义",

        // Action Modes
        "mode.draft_reply": "生成回复草稿",
        "mode.draft_reply.desc": "替换变量后直接在写信窗口流式生成 AI 回复草稿。",
        "mode.copy_prompt": "复制完整指令",
        "mode.copy_prompt.desc": "本地替换变量并附上邮件摘要复制到剪贴板，零云端调用。",

        // Placeholders
        "placeholder.sender": "发件人",
        "placeholder.sender.desc": "发件人显示名称与邮箱地址",
        "placeholder.subject": "主题",
        "placeholder.subject.desc": "邮件主题行",
        "placeholder.date": "日期",
        "placeholder.date.desc": "格式化后的邮件时间",
        "placeholder.output_language": "输出语言",
        "placeholder.output_language.desc": "当前 AI 输出语言偏好",
        "placeholder.snippet": "正文摘录",
        "placeholder.snippet.desc": "已清洗并安全截断的邮件正文摘录",

        // Fallbacks
        "fallback.unknown_sender": "（未知发件人）",
        "fallback.no_subject": "（无主题）",
        "fallback.unknown_date": "（未知日期）",
        "fallback.empty_body": "（邮件正文为空）",
        "fallback.copy_suffix": "副本",

        // Built-in Templates (6 curated starters)
        "builtin.exec_brief.name": "三要点高管简报",
        "builtin.exec_brief.instruction": "请用{{output_language}}阅读下方邮件并提炼 3 条高管级要点：(1) 核心诉求或决策事项，(2) 关键日期与数字，(3) 建议的下一步动作。\n\n发件人：{{sender}}\n主题：{{subject}}\n时间：{{date}}\n\n邮件正文：\n{{snippet}}",

        "builtin.polite_decline.name": "礼貌婉拒与延后",
        "builtin.polite_decline.instruction": "请用{{output_language}}就“{{subject}}”给 {{sender}} 起草一封温和得体的回复：感谢对方联系，清晰但礼貌地婉拒当前请求或时间安排，不过度道歉，并保留后续再合作的余地。",

        "builtin.extract_ticket.name": "提炼工单 / Issue 字段",
        "builtin.extract_ticket.instruction": "请用{{output_language}}将下方邮件整理为结构化工单字段（标题、反馈人、优先级、复现/背景上下文、预期结果、待确认问题）。\n\n发件人：{{sender}}\n主题：{{subject}}\n时间：{{date}}\n\n邮件内容：\n{{snippet}}",

        "builtin.next_steps.name": "确认下一步与截止时间",
        "builtin.next_steps.instruction": "请用{{output_language}}就“{{subject}}”给 {{sender}} 起草一封简洁回复，确认双方达成的下一步行动项、负责人与截止时间，使用清晰条目并请对方如有偏差及时确认。",

        "builtin.risk_check.name": "风险与缺失信息检查",
        "builtin.risk_check.instruction": "在我回复之前，请用{{output_language}}审阅下方邮件是否存在表述歧义、隐含承诺、责任人缺失或排期风险，并列出我应进一步澄清的具体问题。\n\n发件人：{{sender}}\n主题：{{subject}}\n时间：{{date}}\n\n邮件正文：\n{{snippet}}",

        "builtin.formal_followup.name": "正式礼貌跟进",
        "builtin.formal_followup.instruction": "请用{{output_language}}就“{{subject}}”（原邮件时间：{{date}}）向 {{sender}} 撰写一封专业礼貌的跟进回复：简明回顾待办事项，并给出低摩擦的下一步推进建议。",

        // Demo custom starter
        "demo.custom.weekly_digest.name": "周报进展提炼",
        "demo.custom.weekly_digest.instruction": "请用{{output_language}}将来自 {{sender}} 关于“{{subject}}”的邮件整理为「已完成 / 进行中 / 阻塞项」三条。\n\n{{snippet}}",

        // Settings Card
        "settings.card.title": "自定义 AI 提示词模板库",
        "settings.card.footer": "支持 {{sender}}、{{subject}}、{{date}}、{{output_language}} 与 {{snippet}} 动态变量替换。仅存于本地；--demo 模式下仅保留在内存中。",
        "settings.card.description": "打造可复用的一键邮件指令模板，支持直连写信流式草稿或离线复制完整提示词。",
        "settings.card.count_badge": "%1$lld 个模板 · %2$lld 个置顶",
        "settings.card.manage": "管理提示词…",
        "settings.card.new_prompt": "新建模板",
        "settings.card.pinned_label": "置顶快捷指令",
        "settings.card.no_pinned": "暂无置顶模板，打开工坊即可将常用指令置顶。",

        // Reader Capsule Menu
        "reader.menu.title": "指令库",
        "reader.menu.help": "运行或复制自定义 AI 提示词模板",
        "reader.menu.pinned_section": "置顶指令",
        "reader.menu.manage": "管理提示词…",

        // Studio Sheet
        "studio.title": "AI 提示词工坊",
        "studio.subtitle": "编写可复用的邮件指令模板并实时预览变量替换效果",
        "studio.done": "完成",
        "studio.search_placeholder": "搜索模板…",
        "studio.filter.pinned_only": "仅置顶",
        "studio.new_prompt": "新建模板",
        "studio.import": "导入",
        "studio.export": "导出",
        "studio.restore_builtins": "恢复内置模板",
        "studio.empty_list.title": "没有匹配的模板",
        "studio.empty_list.subtitle": "清除筛选条件或新建一个自定义模板。",
        "studio.badge.builtin": "内置",
        "studio.badge.pinned": "已置顶",
        "studio.badge.uses": "%1$lld 次使用",
        "studio.editor.new_title": "新建自定义模板",
        "studio.editor.edit_title": "编辑指令模板",
        "studio.editor.builtin_notice": "内置模板不可直接删除，未修改时会自动跟随应用语言切换；编辑后将保留您的自定义内容。",
        "studio.field.name": "模板名称",
        "studio.field.name_placeholder": "例如：将用户反馈整理为 Linear 工单",
        "studio.field.icon": "图标",
        "studio.field.category": "分类",
        "studio.field.mode": "执行模式",
        "studio.field.instruction": "指令模板正文",
        "studio.field.variables": "插入变量",
        "studio.field.pin_toggle": "置顶到阅读器快捷指令菜单",
        "studio.action.save": "保存修改",
        "studio.action.create": "创建模板",
        "studio.action.discard": "还原",
        "studio.action.pin": "置顶",
        "studio.action.unpin": "取消置顶",
        "studio.action.duplicate": "复制为自定义",
        "studio.action.delete": "删除",
        "studio.action.delete_confirm": "确认删除",
        "studio.action.cancel": "取消",
        "studio.preview.header": "实时预览",
        "studio.preview.source_selected": "基于当前选中邮件：%1$@",
        "studio.preview.source_sample": "基于示例邮件上下文",
        "studio.preview.copy": "复制预览",
        "studio.preview.run": "应用到当前邮件",
        "studio.sample.sender": "林思远 <maya.lin@acme-studio.io>",
        "studio.sample.subject": "Q2 发布检查清单与 API 延迟验收确认",
        "studio.sample.body": "团队好，\n\n在周五 16:00 冻结 Q2 发布分支前，我们还需要确认 p95 延迟回归测试签字以及迁移提示横幅的最终文案。请确认回滚手册的负责人，以及周二的客户内测窗口是否合适？\n\n谢谢，\n思远",

        // Toasts & Status
        "toast.copied_prompt": "已复制完整指令",
        "toast.saved": "模板已保存",
        "toast.created": "模板已创建",
        "toast.duplicated": "已复制为自定义模板",
        "toast.deleted": "已删除自定义模板",
        "toast.restored_builtins": "已恢复内置模板",
        "toast.exported": "已导出 %1$lld 个提示词模板",
        "toast.imported": "已导入 %1$lld 个模板",
        "toast.imported_with_skipped": "已导入 %1$lld 个模板（跳过 %2$lld 个无效项）",

        // Validation & Import Errors
        "error.empty_name": "模板名称不能为空。",
        "error.empty_instruction": "指令模板正文不能为空。",
        "error.payload_too_large": "导入文件超过 512 KiB 安全上限。",
        "error.invalid_json": "无法解析提示词库 JSON 文件。",
        "error.unsupported_schema": "不支持的导出格式版本（%1$lld）。",
        "error.too_many_templates": "模板库最多支持 100 个模板。",
        "error.no_valid_templates": "所选文件中未包含有效的提示词模板。",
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
