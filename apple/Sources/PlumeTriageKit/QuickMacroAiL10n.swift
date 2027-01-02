import Foundation
import PlumeModels

/// Symmetric EN / zh-Hans localization table for the AI Quick-Action Macro
/// Architect, Bilingual Workflow Compiler & Safety Auditor Studio.
public enum QuickMacroAiL10n: Sendable {
    public static func isChineseLocale(_ localeCode: String) -> Bool {
        localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh")
    }

    public static let enTable: [String: String] = [
        // Studio header entry pills
        "macro_ai.entry.architect": "AI Architect",
        "macro_ai.entry.architect_help": "Compile a natural-language workflow brief into a validated quick macro",
        "macro_ai.entry.audit": "AI Audit",
        "macro_ai.entry.audit_help": "Audit active draft and macro suite for conflicts, safety risks, and bilingual clarity",

        // Source badges
        "macro_ai.source.ai": "AI",
        "macro_ai.source.heuristic": "Local Guard",
        "macro_ai.source.demo": "Demo",
        "macro_ai.source.cached": "Cached",

        // Severities
        "macro_ai.severity.critical": "Critical",
        "macro_ai.severity.warning": "Warning",
        "macro_ai.severity.info": "Tip",

        // Issue kinds
        "macro_ai.kind.destructive_action": "Destructive Step",
        "macro_ai.kind.contradictory_steps": "Contradictory Steps",
        "macro_ai.kind.redundant_step": "Redundant Step",
        "macro_ai.kind.duplicate_macro": "Duplicate Macro",
        "macro_ai.kind.empty_label": "Empty Label",
        "macro_ai.kind.missing_follow_up_context": "Follow-Up Hygiene",
        "macro_ai.kind.naming_clarity": "Naming Clarity",

        // Auditor Drawer
        "macro_ai.drawer.title": "AI Macro Safety Auditor & Bilingual Explainer",
        "macro_ai.drawer.safety_score": "Safety %lld/100",
        "macro_ai.drawer.lang_label": "Explain Language",
        "macro_ai.drawer.refresh": "Re-audit",
        "macro_ai.drawer.collapse": "Collapse",
        "macro_ai.drawer.loading": "Auditing macro workflow and suite conflicts…",
        "macro_ai.drawer.bilingual_summary": "Bilingual Execution Summary",
        "macro_ai.drawer.toggle_secondary": "Compare",
        "macro_ai.drawer.suggested_name": "Suggested Title",
        "macro_ai.drawer.apply_name": "Apply Name",
        "macro_ai.drawer.findings_header": "Safety & Conflict Findings (%lld)",
        "macro_ai.drawer.findings_empty": "No conflicts, destructive traps, or duplicate macro signatures detected.",
        "macro_ai.drawer.apply_fix": "Apply Auto-Fix",
        "macro_ai.drawer.fix_applied_toast": "Applied auto-fix: %@",
        "macro_ai.drawer.name_applied_toast": "Updated macro name to “%@”",
        "macro_ai.drawer.copy_playbook": "Copy Bilingual Playbook",
        "macro_ai.drawer.copied_playbook": "Playbook Copied",
        "macro_ai.drawer.playbook_toast": "Copied bilingual Markdown macro playbook",
        "macro_ai.drawer.ai_disabled_hint": "AI is disabled. Deterministic safety checks and local heuristics remain active.",
        "macro_ai.drawer.ai_disabled_cta": "Open AI Settings",
        "macro_ai.drawer.target_macro_tag": "Macro: %@",

        // Architect Modal Sheet
        "macro_ai.architect.title": "AI Macro Workflow Architect",
        "macro_ai.architect.subtitle": "Describe a triage workflow in English or Chinese to compile a validated macro",
        "macro_ai.architect.close": "Close",
        "macro_ai.architect.prompt_header": "Workflow Brief",
        "macro_ai.architect.prompt_placeholder": "e.g. Star vendor invoices, apply Finance label, and set a 2-day follow-up reminder…",
        "macro_ai.architect.presets_header": "Inspiration Presets",
        "macro_ai.architect.target_lang_header": "Explanation Language",
        "macro_ai.architect.compile_btn": "Compile Workflow",
        "macro_ai.architect.compiling": "Compiling…",
        "macro_ai.architect.ai_disabled_note": "AI is off — compiling with deterministic EN/ZH keyword matching.",
        "macro_ai.architect.empty_title": "Ready to Compile a Macro",
        "macro_ai.architect.empty_desc": "Enter a natural-language triage workflow or choose a preset on the left to inspect its safe execution pipeline.",
        "macro_ai.architect.compiled_name_header": "Compiled Macro",
        "macro_ai.architect.validation_ok": "Schema Valid",
        "macro_ai.architect.validation_issues": "%lld Validation Issues",
        "macro_ai.architect.pipeline_header": "Deterministic Execution Order",
        "macro_ai.architect.param_guard_header": "Parameter Preservation Guard",
        "macro_ai.architect.param_guard_ok": "%lld/%lld Preserved",
        "macro_ai.architect.param_guard_warn": "%lld/%lld Matched",
        "macro_ai.architect.param_guard_empty": "No explicit numeric hours, days, or label names detected in brief.",
        "macro_ai.architect.param_hours": "Snooze Hours",
        "macro_ai.architect.param_days": "Follow-Up Days",
        "macro_ai.architect.param_label": "Label Name",
        "macro_ai.architect.bilingual_card_header": "Bilingual Back-Explanation",
        "macro_ai.architect.risk_note_header": "Safety Advisory",
        "macro_ai.architect.load_editor": "Load into Editor",
        "macro_ai.architect.save_macro": "Save Macro",
        "macro_ai.architect.loaded_toast": "Loaded compiled macro “%@” into editor",
        "macro_ai.architect.saved_toast": "Saved compiled macro “%@”",

        // 4 Bilingual Presets
        "macro_ai.preset.vendor_invoice.title": "Vendor Invoice Follow-Up",
        "macro_ai.preset.vendor_invoice.prompt": "Star vendor invoices, apply \"Finance\" label, mark as read, and set a 2-day follow-up reminder.",
        "macro_ai.preset.newsletter_zero.title": "Newsletter Zero",
        "macro_ai.preset.newsletter_zero.prompt": "Mark newsletters read, apply \"Reading\" label, mute thread, and archive immediately.",
        "macro_ai.preset.vip_escalation.title": "VIP Escalation Pin",
        "macro_ai.preset.vip_escalation.prompt": "Pin and star VIP escalation emails, apply \"VIP\" label, and move to inbox.",
        "macro_ai.preset.waiting_snooze.title": "Waiting-On Snooze",
        "macro_ai.preset.waiting_snooze.prompt": "Apply \"Waiting\" label, snooze 12 hours, and set a 3-day follow-up reminder.",
    ]

    public static let zhHansTable: [String: String] = [
        // Studio header entry pills
        "macro_ai.entry.architect": "AI 架构师",
        "macro_ai.entry.architect_help": "将自然语言分拣需求编译为经过校验的快捷宏",
        "macro_ai.entry.audit": "AI 审计",
        "macro_ai.entry.audit_help": "审计当前草稿与整个宏列表的冲突步骤、破坏性风险与双语可读性",

        // Source badges
        "macro_ai.source.ai": "AI",
        "macro_ai.source.heuristic": "本地规则",
        "macro_ai.source.demo": "演示",
        "macro_ai.source.cached": "已缓存",

        // Severities
        "macro_ai.severity.critical": "严重",
        "macro_ai.severity.warning": "警告",
        "macro_ai.severity.info": "建议",

        // Issue kinds
        "macro_ai.kind.destructive_action": "高危动作",
        "macro_ai.kind.contradictory_steps": "步骤冲突",
        "macro_ai.kind.redundant_step": "冗余步骤",
        "macro_ai.kind.duplicate_macro": "重复宏",
        "macro_ai.kind.empty_label": "空标签",
        "macro_ai.kind.missing_follow_up_context": "跟进上下文",
        "macro_ai.kind.naming_clarity": "命名清晰度",

        // Auditor Drawer
        "macro_ai.drawer.title": "AI 快捷宏安全审计与双语释义",
        "macro_ai.drawer.safety_score": "安全分 %lld/100",
        "macro_ai.drawer.lang_label": "释义语言",
        "macro_ai.drawer.refresh": "重新审计",
        "macro_ai.drawer.collapse": "收起",
        "macro_ai.drawer.loading": "正在审计当前宏与全套工作流冲突…",
        "macro_ai.drawer.bilingual_summary": "双语执行摘要",
        "macro_ai.drawer.toggle_secondary": "双语对照",
        "macro_ai.drawer.suggested_name": "建议名称",
        "macro_ai.drawer.apply_name": "应用名称",
        "macro_ai.drawer.findings_header": "安全与冲突检查 (%lld)",
        "macro_ai.drawer.findings_empty": "未发现步骤冲突、高危删除陷阱或重复宏定义。",
        "macro_ai.drawer.apply_fix": "一键修复",
        "macro_ai.drawer.fix_applied_toast": "已应用修复：%@",
        "macro_ai.drawer.name_applied_toast": "已将宏名称更新为“%@”",
        "macro_ai.drawer.copy_playbook": "复制双语手册",
        "macro_ai.drawer.copied_playbook": "已复制手册",
        "macro_ai.drawer.playbook_toast": "已复制 Markdown 双语分拣手册到剪贴板",
        "macro_ai.drawer.ai_disabled_hint": "AI 未启用，当前由确定性冲突检测与本地启发式引擎保底运行。",
        "macro_ai.drawer.ai_disabled_cta": "前往 AI 设置",
        "macro_ai.drawer.target_macro_tag": "涉及：%@",

        // Architect Modal Sheet
        "macro_ai.architect.title": "AI 快捷宏工作流架构师",
        "macro_ai.architect.subtitle": "用中文或英文描述邮件分拣需求，自动编译并校验为可执行快捷宏",
        "macro_ai.architect.close": "关闭",
        "macro_ai.architect.prompt_header": "工作流需求描述",
        "macro_ai.architect.prompt_placeholder": "例如：把供应商发票邮件标星、打上 Finance 标签并设 2 天跟进提醒…",
        "macro_ai.architect.presets_header": "灵感预设",
        "macro_ai.architect.target_lang_header": "释义语言",
        "macro_ai.architect.compile_btn": "编译工作流",
        "macro_ai.architect.compiling": "编译中…",
        "macro_ai.architect.ai_disabled_note": "AI 未开启 — 当前使用本地中英文确定性关键词编译器。",
        "macro_ai.architect.empty_title": "准备编译快捷宏",
        "macro_ai.architect.empty_desc": "在左侧输入自然语言分拣流程或点击预设模板，即可预览安全执行顺序与参数校验。",
        "macro_ai.architect.compiled_name_header": "编译结果",
        "macro_ai.architect.validation_ok": "校验通过",
        "macro_ai.architect.validation_issues": "%lld 项校验问题",
        "macro_ai.architect.pipeline_header": "确定性安全执行顺序",
        "macro_ai.architect.param_guard_header": "参数保真守卫",
        "macro_ai.architect.param_guard_ok": "%lld/%lld 完整保留",
        "macro_ai.architect.param_guard_warn": "%lld/%lld 匹配",
        "macro_ai.architect.param_guard_empty": "需求中未检测到显式小时数、跟进天数或标签名参数。",
        "macro_ai.architect.param_hours": "推迟小时",
        "macro_ai.architect.param_days": "跟进天数",
        "macro_ai.architect.param_label": "标签名",
        "macro_ai.architect.bilingual_card_header": "双语反向释义",
        "macro_ai.architect.risk_note_header": "安全提示",
        "macro_ai.architect.load_editor": "载入编辑器",
        "macro_ai.architect.save_macro": "直接保存宏",
        "macro_ai.architect.loaded_toast": "已将编译结果“%@”载入编辑器",
        "macro_ai.architect.saved_toast": "已保存编译生成的快捷宏“%@”",

        // 4 Bilingual Presets
        "macro_ai.preset.vendor_invoice.title": "供应商发票跟进",
        "macro_ai.preset.vendor_invoice.prompt": "把供应商发票邮件标星、打上 \"Finance\" 标签、标为已读并设 2 天跟进提醒。",
        "macro_ai.preset.newsletter_zero.title": "简报清零归档",
        "macro_ai.preset.newsletter_zero.prompt": "将简报邮件标为已读、打上 \"Reading\" 标签、静音会话并立即归档。",
        "macro_ai.preset.vip_escalation.title": "VIP 升级置顶",
        "macro_ai.preset.vip_escalation.prompt": "置顶并标星 VIP 升级邮件，打上 \"VIP\" 标签并移回收件箱。",
        "macro_ai.preset.waiting_snooze.title": "暂缓等待回音",
        "macro_ai.preset.waiting_snooze.prompt": "打上 \"Waiting\" 标签，推迟 12 小时处理，并设置 3 天跟进提醒。",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        if isChineseLocale(localeCode), let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
