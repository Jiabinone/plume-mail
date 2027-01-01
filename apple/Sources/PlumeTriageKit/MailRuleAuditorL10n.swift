import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Smart Mail Rules Conflict Auditor and Live Dry-Run Simulator.
public enum MailRuleAuditorL10n: Sendable {
    public static let enTable: [String: String] = [
        // Auditor section & health strip
        "rules.auditor.section": "Rule Health Audit",
        "rules.auditor.badge.healthy": "No rule conflicts",
        "rules.auditor.badge.empty": "No active rules",
        "rules.auditor.badge.issues_one": "1 issue found",
        "rules.auditor.badge.issues_many": "%lld issues found",
        "rules.auditor.summary": "Scanned %1$lld active rules (%2$lld disabled)",
        "rules.auditor.toggle_expand": "Show Details",
        "rules.auditor.toggle_collapse": "Hide Details",
        "rules.auditor.edit_rule": "Edit Rule",

        // Finding titles & explanations
        "rules.auditor.finding.duplicate.title": "Duplicate Rule",
        "rules.auditor.finding.duplicate.desc": "\"%1$@\" duplicates \"%2$@\" with identical conditions and actions.",
        "rules.auditor.finding.shadowed.title": "Shadowed by Stop Processing",
        "rules.auditor.finding.shadowed.desc": "\"%1$@\" has Stop Processing enabled and intercepts messages before \"%2$@\" can run.",
        "rules.auditor.finding.conflict.title": "Conflicting Actions",
        "rules.auditor.finding.conflict.self_desc": "\"%1$@\" contains contradictory actions (%2$@).",
        "rules.auditor.finding.conflict.pair_desc": "\"%1$@\" and \"%2$@\" can match the same message with contradictory actions (%3$@).",
        "rules.auditor.finding.noop.title": "Empty or Unmatchable Rule",
        "rules.auditor.finding.noop.desc": "\"%1$@\" is enabled but has incomplete or self-contradictory conditions/actions.",

        // Conflict detail keys
        "rules.auditor.conflict.folder": "competing destination folders",
        "rules.auditor.conflict.category": "competing categories",
        "rules.auditor.conflict.needs_reply": "conflicting Needs Reply flags",
        "rules.auditor.conflict.trash_vs_keep": "Trash vs. Star/Archive",

        // Simulator section & inputs
        "rules.simulator.section": "Live Dry-Run Simulator",
        "rules.simulator.subtitle": "Test how your ordered rules evaluate a sample message in 0 ms without touching real mail.",
        "rules.simulator.toggle_expand": "Show Simulator",
        "rules.simulator.toggle_collapse": "Hide Simulator",
        "rules.simulator.use_selected": "Use Selected Email",
        "rules.simulator.use_selected_help": "Populate simulator fields from the currently selected email",
        "rules.simulator.presets_label": "Quick Samples",
        "rules.simulator.preset.github": "GitHub Security Alert",
        "rules.simulator.preset.stripe": "Stripe Invoice Receipt",
        "rules.simulator.preset.promo": "Promo Newsletter",
        "rules.simulator.field.from_address": "Sender Email",
        "rules.simulator.field.from_address_placeholder": "e.g. billing@stripe.com",
        "rules.simulator.field.from_name": "Sender Name",
        "rules.simulator.field.from_name_placeholder": "e.g. Stripe Billing",
        "rules.simulator.field.subject": "Subject",
        "rules.simulator.field.subject_placeholder": "e.g. Your Invoice & Receipt",
        "rules.simulator.field.snippet": "Body / Snippet",
        "rules.simulator.field.snippet_placeholder": "Optional message text snippet…",
        "rules.simulator.field.has_attachment": "Has Attachment",
        "rules.simulator.field.has_unsubscribe": "Has Unsubscribe",
        "rules.simulator.field.category": "Initial Category",

        // Simulator outcome & trace
        "rules.simulator.outcome.title": "Predicted Outcome",
        "rules.simulator.outcome.none": "No rules matched — stays in Inbox",
        "rules.simulator.outcome.matched_count": "Matched %lld",
        "rules.simulator.outcome.folder": "Move → %@",
        "rules.simulator.outcome.archive": "Archive",
        "rules.simulator.outcome.delete": "Move → Trash",
        "rules.simulator.outcome.category": "Category: %@",
        "rules.simulator.outcome.mark_read": "Mark Read",
        "rules.simulator.outcome.star": "Starred",
        "rules.simulator.outcome.needs_reply_yes": "Needs Reply",
        "rules.simulator.outcome.needs_reply_no": "Clear Needs Reply",
        "rules.simulator.outcome.stopped_by": "Stopped by \"%@\"",
        "rules.simulator.trace.title": "Execution Trace",
        "rules.simulator.trace.empty": "Create or enable a rule above to trace its execution order.",
        "rules.simulator.step.matched": "Matched",
        "rules.simulator.step.not_matched": "No Match",
        "rules.simulator.step.skipped_after_stop": "Skipped (Stop)",
        "rules.simulator.step.disabled": "Disabled",
        "rules.simulator.step.stop_badge": "STOP",
    ]

    public static let zhHansTable: [String: String] = [
        // Auditor section & health strip
        "rules.auditor.section": "规则冲突审计",
        "rules.auditor.badge.healthy": "无规则冲突",
        "rules.auditor.badge.empty": "暂无启用规则",
        "rules.auditor.badge.issues_one": "发现 1 处问题",
        "rules.auditor.badge.issues_many": "发现 %lld 处问题",
        "rules.auditor.summary": "已扫描 %1$lld 条启用规则（%2$lld 条已停用）",
        "rules.auditor.toggle_expand": "展开详情",
        "rules.auditor.toggle_collapse": "收起详情",
        "rules.auditor.edit_rule": "编辑规则",

        // Finding titles & explanations
        "rules.auditor.finding.duplicate.title": "重复规则",
        "rules.auditor.finding.duplicate.desc": "「%1$@」与「%2$@」的条件和动作完全重复。",
        "rules.auditor.finding.shadowed.title": "被“停止后续规则”遮蔽",
        "rules.auditor.finding.shadowed.desc": "「%1$@」开启了停止后续处理，会在「%2$@」执行前拦截匹配邮件。",
        "rules.auditor.finding.conflict.title": "动作相互冲突",
        "rules.auditor.finding.conflict.self_desc": "「%1$@」内部包含相互矛盾的动作（%2$@）。",
        "rules.auditor.finding.conflict.pair_desc": "「%1$@」与「%2$@」可能命中同一封邮件并产生冲突动作（%3$@）。",
        "rules.auditor.finding.noop.title": "规则为空或无法命中",
        "rules.auditor.finding.noop.desc": "「%1$@」处于启用状态，但条件或动作不完整或自相矛盾。",

        // Conflict detail keys
        "rules.auditor.conflict.folder": "目标文件夹冲突",
        "rules.auditor.conflict.category": "邮件分类冲突",
        "rules.auditor.conflict.needs_reply": "待回复标记冲突",
        "rules.auditor.conflict.trash_vs_keep": "移至废纸篓与标星/归档冲突",

        // Simulator section & inputs
        "rules.simulator.section": "实时规则沙盒模拟器",
        "rules.simulator.subtitle": "输入测试邮件或导入当前选中邮件，在 0 ms 内纯本地演练规则执行链与最终状态。",
        "rules.simulator.toggle_expand": "展开模拟器",
        "rules.simulator.toggle_collapse": "收起模拟器",
        "rules.simulator.use_selected": "使用当前选中邮件",
        "rules.simulator.use_selected_help": "将当前预览邮件的发件人、主题与附件状态填入模拟器",
        "rules.simulator.presets_label": "快速样本",
        "rules.simulator.preset.github": "GitHub 安全提醒",
        "rules.simulator.preset.stripe": "Stripe 账单收据",
        "rules.simulator.preset.promo": "促销订阅邮件",
        "rules.simulator.field.from_address": "发件人邮箱",
        "rules.simulator.field.from_address_placeholder": "例如 billing@stripe.com",
        "rules.simulator.field.from_name": "发件人名称",
        "rules.simulator.field.from_name_placeholder": "例如 Stripe Billing",
        "rules.simulator.field.subject": "邮件主题",
        "rules.simulator.field.subject_placeholder": "例如 Your Invoice & Receipt",
        "rules.simulator.field.snippet": "正文 / 摘要",
        "rules.simulator.field.snippet_placeholder": "可选的正文或摘要文本…",
        "rules.simulator.field.has_attachment": "包含附件",
        "rules.simulator.field.has_unsubscribe": "含退订链接",
        "rules.simulator.field.category": "初始分类",

        // Simulator outcome & trace
        "rules.simulator.outcome.title": "预测执行结果",
        "rules.simulator.outcome.none": "未命中任何规则 — 保留在收件箱",
        "rules.simulator.outcome.matched_count": "命中 %lld 条规则",
        "rules.simulator.outcome.folder": "移动 → %@",
        "rules.simulator.outcome.archive": "归档",
        "rules.simulator.outcome.delete": "移至废纸篓",
        "rules.simulator.outcome.category": "分类：%@",
        "rules.simulator.outcome.mark_read": "标为已读",
        "rules.simulator.outcome.star": "已加星标",
        "rules.simulator.outcome.needs_reply_yes": "标记待回复",
        "rules.simulator.outcome.needs_reply_no": "清除待回复",
        "rules.simulator.outcome.stopped_by": "由「%@」终止后续规则",
        "rules.simulator.trace.title": "规则执行轨迹",
        "rules.simulator.trace.empty": "在上方新建或启用规则后，即可在此实时追踪执行顺序。",
        "rules.simulator.step.matched": "命中",
        "rules.simulator.step.not_matched": "未命中",
        "rules.simulator.step.skipped_after_stop": "已跳过（前序终止）",
        "rules.simulator.step.disabled": "已停用",
        "rules.simulator.step.stop_badge": "终止后续",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
