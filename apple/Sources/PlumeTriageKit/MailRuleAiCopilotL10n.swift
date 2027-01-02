import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Mail Rules Conflict Auto-Fixer, Bilingual Policy Explainer & Adversarial Simulator Studio.
public enum MailRuleAiCopilotL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry buttons on RulesAuditorAndSimulatorView
        "rules.copilot.entry.button": "AI Copilot",
        "rules.copilot.entry.button_help": "Explain rules bilingually, auto-fix conflicts, and generate adversarial test emails",
        "rules.copilot.entry.architect": "AI Architect",
        "rules.copilot.entry.architect_help": "Create a multilingual rule from natural language with live conflict verification",

        // Drawer header & status
        "rules.copilot.drawer.title": "AI Rules Copilot & Bilingual Rulebook",
        "rules.copilot.drawer.subtitle": "Plain-language rule translation, one-click conflict auto-fixes, and adversarial multilingual tests.",
        "rules.copilot.drawer.lang_label": "Explain In",
        "rules.copilot.drawer.refresh": "Refresh",
        "rules.copilot.drawer.copy_markdown": "Copy Rulebook",
        "rules.copilot.drawer.open_architect": "Rule Architect",
        "rules.copilot.drawer.collapse": "Collapse",
        "rules.copilot.drawer.loading": "Analyzing rule priority order, stop-processing boundaries, and edge-case traps…",
        "rules.copilot.drawer.empty_rules": "Add or enable at least one mail rule above to generate a bilingual rulebook and adversarial test suite.",
        "rules.copilot.drawer.badge.cached": "Cached",
        "rules.copilot.drawer.badge.heuristic": "Local Analysis",
        "rules.copilot.drawer.badge.live": "AI Analysis",
        "rules.copilot.drawer.ai_disabled_hint": "AI is currently off — showing deterministic local rulebook & conflict repairs. Enable AI in Settings to run deep cross-language analysis.",
        "rules.copilot.drawer.ai_disabled_cta": "AI Settings",

        // Sections
        "rules.copilot.section.overview": "Pipeline Summary",
        "rules.copilot.section.autofix": "Conflict Auto-Fix Proposals",
        "rules.copilot.section.autofix_empty": "No blocking conflicts detected — your active rule chain looks clean.",
        "rules.copilot.section.rulebook": "Plain-Language Bilingual Rulebook",
        "rules.copilot.section.adversarial": "Adversarial Multilingual Test Emails",

        // Rulebook item badges
        "rules.copilot.rule.priority_badge": "P%lld",
        "rules.copilot.rule.disabled_badge": "Disabled",
        "rules.copilot.rule.stop_badge": "STOP",

        // Auto-Fix labels
        "rules.copilot.fix.apply": "Apply Fix",
        "rules.copilot.fix.edit": "Edit Rule",
        "rules.copilot.fix.undo": "Undo",
        "rules.copilot.fix.applied_toast": "Applied fix to \"%@\"",
        "rules.copilot.fix.undone_toast": "Restored \"%@\" to previous state",
        "rules.copilot.fix.copied_toast": "Copied bilingual rulebook Markdown",
        "rules.copilot.fix.loaded_sim_toast": "Loaded \"%@\" into Test Rules simulator",
        "rules.copilot.fix.save_failed": "Could not update rule — check validation in Rule Editor.",

        // Deterministic Auto-Fix proposal templates
        "rules.copilot.fix.stop.title": "Allow Fallthrough on \"%@\"",
        "rules.copilot.fix.stop.impact": "Disabling Stop Processing on \"%1$@\" allows \"%2$@\" and lower-priority rules to evaluate matching messages.",
        "rules.copilot.fix.stop.risk": "Low risk: \"%@\" still executes its own actions; downstream rules can also fire.",
        "rules.copilot.fix.priority.title": "Promote \"%1$@\" to Priority %2$lld",
        "rules.copilot.fix.priority.impact": "Moves \"%1$@\" ahead of \"%2$@\" so specific conditions run before Stop Processing halts the pipeline.",
        "rules.copilot.fix.priority.risk": "Reorders evaluation only; conditions and actions stay unchanged.",
        "rules.copilot.fix.duplicate.title": "Pause Duplicate \"%@\"",
        "rules.copilot.fix.duplicate.impact": "Disables \"%1$@\" while keeping \"%2$@\" active, avoiding redundant rule hits and double maintenance.",
        "rules.copilot.fix.duplicate.risk": "Reversible anytime with the toggle switch or Undo.",
        "rules.copilot.fix.conflict.title": "Resolve Competing Actions on \"%@\"",
        "rules.copilot.fix.conflict.impact": "\"%1$@\" and \"%2$@\" can match the same message with competing actions (%3$@). Open Editor to align target folder or category.",
        "rules.copilot.fix.conflict.risk": "Manual review recommended before changing folder or Trash behavior.",
        "rules.copilot.fix.noop.title": "Repair Incomplete Rule \"%@\"",
        "rules.copilot.fix.noop.impact": "\"%@\" is enabled but has empty or self-contradictory conditions/actions, so it can never fire cleanly.",
        "rules.copilot.fix.noop.risk": "Opens Rule Editor with the broken rule preloaded.",

        // Adversarial test cards
        "rules.copilot.test.load_sim": "Load into Simulator",
        "rules.copilot.test.has_attachment": "Attachment",
        "rules.copilot.test.has_unsubscribe": "Unsubscribe",
        "rules.copilot.test.vip": "VIP",

        // AI Rule Architect Sheet
        "rules.copilot.architect.title": "AI Rule Architect",
        "rules.copilot.architect.subtitle": "Describe an automation in any language, verify conflicts and dry-run impact before saving.",
        "rules.copilot.architect.prompt_label": "Automation Intent (Any Language)",
        "rules.copilot.architect.prompt_placeholder": "e.g. Star Japanese or English invoices with PDF attachments, mark Primary, and route to Finance…",
        "rules.copilot.architect.starters_label": "Cross-Border Starters",
        "rules.copilot.architect.account_label": "Account Scope",
        "rules.copilot.architect.account_all": "All Accounts",
        "rules.copilot.architect.lang_label": "Explanation Language",
        "rules.copilot.architect.generate": "Generate & Verify",
        "rules.copilot.architect.generating": "Synthesizing…",
        "rules.copilot.architect.ai_disabled_note": "AI is off — using smart local pattern synthesis. Enable AI in Settings for full LLM parsing.",
        "rules.copilot.architect.preview_section": "Proposed Rule & Pre-Save Verification",
        "rules.copilot.architect.empty_preview": "Enter an intent above or pick a starter chip, then click Generate & Verify to inspect conditions, actions, and conflict impact.",
        "rules.copilot.architect.name_label": "Rule Name",
        "rules.copilot.architect.priority_label": "Priority",
        "rules.copilot.architect.stop_label": "Stop processing subsequent rules",
        "rules.copilot.architect.conditions_label": "When",
        "rules.copilot.architect.actions_label": "Then",
        "rules.copilot.architect.explanation_label": "Plain-Language Policy Explanation",
        "rules.copilot.architect.conflict_clear": "Zero new conflicts introduced across your %lld existing rules.",
        "rules.copilot.architect.conflict_detected": "%lld potential rule conflict(s) detected if saved at this priority:",
        "rules.copilot.architect.dryrun_label": "Dry-Run Check Against Multilingual Sample",
        "rules.copilot.architect.dryrun_matched": "Matched by candidate rule",
        "rules.copilot.architect.dryrun_not_matched": "Did not match sample",
        "rules.copilot.architect.open_editor": "Open in Full Editor",
        "rules.copilot.architect.save": "Save Rule",
        "rules.copilot.architect.saving": "Saving…",
        "rules.copilot.architect.cancel": "Cancel",

        // Curated Starters
        "rules.copilot.architect.starter.invoice.title": "Foreign Invoice Triage",
        "rules.copilot.architect.starter.invoice.prompt": "Star emails with Invoice, Receipt, or 請求書 in the subject and a PDF attachment, set category to Primary, and move to Finance.",
        "rules.copilot.architect.starter.vip.title": "VIP Bilingual Escalation",
        "rules.copilot.architect.starter.vip.prompt": "When subject contains Urgent, 紧急, or Action Required, star the message, mark Needs Reply, and keep in Primary.",
        "rules.copilot.architect.starter.shipping.title": "Shipping & Customs Tracker",
        "rules.copilot.architect.starter.shipping.prompt": "For tracking, shipment, 物流, or customs updates from carriers, set category to Updates and move to Logistics.",
        "rules.copilot.architect.starter.newsletter.title": "Newsletter Digest Archiver",
        "rules.copilot.architect.starter.newsletter.prompt": "When a message has an unsubscribe link and Promotions or Weekly Digest content, mark read and archive automatically.",

        // Markdown Export
        "rules.copilot.export.heading": "# Plume Mail — Bilingual Rules Policy Book",
        "rules.copilot.export.overview": "## Pipeline Summary",
        "rules.copilot.export.rules": "## Active & Disabled Rules",
        "rules.copilot.export.fixes": "## Recommended Conflict Fixes",
        "rules.copilot.export.rule_line": "- **[P%1$lld · %2$@]** `%3$@` — %4$@",
        "rules.copilot.export.enabled": "Enabled",
        "rules.copilot.export.disabled": "Disabled",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry buttons on RulesAuditorAndSimulatorView
        "rules.copilot.entry.button": "AI 规则副驾",
        "rules.copilot.entry.button_help": "生成双语规则白皮书、一键修复冲突并生成跨语言对抗测试样本",
        "rules.copilot.entry.architect": "AI 规则架构师",
        "rules.copilot.entry.architect_help": "用自然语言描述跨语种规则意图，并在保存前自动进行冲突与试跑校验",

        // Drawer header & status
        "rules.copilot.drawer.title": "AI 规则副驾与双语策略手册",
        "rules.copilot.drawer.subtitle": "人话双语规则翻译、冲突一键自动修复与多语言对抗测试工作室。",
        "rules.copilot.drawer.lang_label": "解释语言",
        "rules.copilot.drawer.refresh": "重新分析",
        "rules.copilot.drawer.copy_markdown": "复制规则手册",
        "rules.copilot.drawer.open_architect": "规则架构师",
        "rules.copilot.drawer.collapse": "收起",
        "rules.copilot.drawer.loading": "正在分析规则优先级链路、停止后续拦截边界与多语言边缘用例…",
        "rules.copilot.drawer.empty_rules": "请先在上方创建或启用至少一条规则，即可生成双语策略手册与对抗测试集。",
        "rules.copilot.drawer.badge.cached": "已缓存",
        "rules.copilot.drawer.badge.heuristic": "本地分析",
        "rules.copilot.drawer.badge.live": "AI 分析",
        "rules.copilot.drawer.ai_disabled_hint": "当前未开启 AI 功能 — 正在展示确定性本地双语解析与冲突修复方案。可在 AI 设置中开启以获得深度跨语种分析。",
        "rules.copilot.drawer.ai_disabled_cta": "前往 AI 设置",

        // Sections
        "rules.copilot.section.overview": "规则链路总览",
        "rules.copilot.section.autofix": "冲突自动修复建议",
        "rules.copilot.section.autofix_empty": "未检测到阻断性冲突 — 当前规则执行链路健康。",
        "rules.copilot.section.rulebook": "人话双语规则手册",
        "rules.copilot.section.adversarial": "多语言对抗测试邮件",

        // Rulebook item badges
        "rules.copilot.rule.priority_badge": "P%lld",
        "rules.copilot.rule.disabled_badge": "已停用",
        "rules.copilot.rule.stop_badge": "停止后续",

        // Auto-Fix labels
        "rules.copilot.fix.apply": "一键修复",
        "rules.copilot.fix.edit": "编辑规则",
        "rules.copilot.fix.undo": "撤销",
        "rules.copilot.fix.applied_toast": "已修复「%@」",
        "rules.copilot.fix.undone_toast": "已撤销并恢复「%@」",
        "rules.copilot.fix.copied_toast": "已复制双语规则手册 Markdown",
        "rules.copilot.fix.loaded_sim_toast": "已将「%@」载入下方规则测试器",
        "rules.copilot.fix.save_failed": "无法保存规则改动 — 请打开规则编辑器检查校验提示。",

        // Deterministic Auto-Fix proposal templates
        "rules.copilot.fix.stop.title": "放行「%@」的后续规则",
        "rules.copilot.fix.stop.impact": "关闭「%1$@」的“停止后续规则”开关，让「%2$@」及更低优先级规则能够继续评估匹配邮件。",
        "rules.copilot.fix.stop.risk": "低风险：「%@」自身动作仍会执行，仅允许后续规则继续匹配。",
        "rules.copilot.fix.priority.title": "将「%1$@」提升至优先级 %2$lld",
        "rules.copilot.fix.priority.impact": "把「%1$@」排到「%2$@」之前，确保精细规则先命中，再由宽泛规则收尾。",
        "rules.copilot.fix.priority.risk": "仅调整评估顺序，不修改条件与动作。",
        "rules.copilot.fix.duplicate.title": "停用重复规则「%@」",
        "rules.copilot.fix.duplicate.impact": "安全停用「%1$@」并保留「%2$@」，避免重复触发和双份维护成本。",
        "rules.copilot.fix.duplicate.risk": "安全可逆：可随时重新启用或点击撤销。",
        "rules.copilot.fix.conflict.title": "人工协调「%@」的冲突动作",
        "rules.copilot.fix.conflict.impact": "「%1$@」与「%2$@」可能命中同一封邮件并产生冲突（%3$@）。建议在编辑器中统一目标文件夹或分类。",
        "rules.copilot.fix.conflict.risk": "涉及文件夹/废纸篓改动，建议人工确认后保存。",
        "rules.copilot.fix.noop.title": "修复空条件或自相矛盾规则「%@」",
        "rules.copilot.fix.noop.impact": "「%@」虽已启用但条件/动作不完整或互相矛盾，实际不会生效。",
        "rules.copilot.fix.noop.risk": "将预载该规则并打开编辑器以便补全。",

        // Adversarial test cards
        "rules.copilot.test.load_sim": "载入模拟器试跑",
        "rules.copilot.test.has_attachment": "含附件",
        "rules.copilot.test.has_unsubscribe": "含退订链接",
        "rules.copilot.test.vip": "VIP",

        // AI Rule Architect Sheet
        "rules.copilot.architect.title": "AI 规则架构师",
        "rules.copilot.architect.subtitle": "用任意语言描述自动化意图，保存前自动完成冲突审计与试跑校验。",
        "rules.copilot.architect.prompt_label": "自动化意图（支持任意语言）",
        "rules.copilot.architect.prompt_placeholder": "例如：把包含 PDF 附件的英文或日文发票（Invoice / 請求書）标星、设为重要并移入 Finance…",
        "rules.copilot.architect.starters_label": "跨境高频模板",
        "rules.copilot.architect.account_label": "适用账号",
        "rules.copilot.architect.account_all": "全部账号",
        "rules.copilot.architect.lang_label": "解释语言",
        "rules.copilot.architect.generate": "生成并校验",
        "rules.copilot.architect.generating": "正在生成…",
        "rules.copilot.architect.ai_disabled_note": "当前未开启 AI — 使用本地智能规则合成。在 AI 设置中启用后可使用完整模型解析。",
        "rules.copilot.architect.preview_section": "候选规则与保存前校验",
        "rules.copilot.architect.empty_preview": "在上方输入规则意图或点击模板芯片，然后点击「生成并校验」预览条件、动作及冲突影响。",
        "rules.copilot.architect.name_label": "规则名称",
        "rules.copilot.architect.priority_label": "优先级",
        "rules.copilot.architect.stop_label": "命中后停止执行后续规则",
        "rules.copilot.architect.conditions_label": "当满足条件",
        "rules.copilot.architect.actions_label": "执行动作",
        "rules.copilot.architect.explanation_label": "双语白话解释",
        "rules.copilot.architect.conflict_clear": "与现有 %lld 条规则零新增冲突，可安全保存。",
        "rules.copilot.architect.conflict_detected": "若以当前优先级保存，将触发 %lld 项规则冲突提示：",
        "rules.copilot.architect.dryrun_label": "多语言对抗样本试跑结果",
        "rules.copilot.architect.dryrun_matched": "候选规则已命中样本",
        "rules.copilot.architect.dryrun_not_matched": "未命中当前样本",
        "rules.copilot.architect.open_editor": "在完整编辑器中打开",
        "rules.copilot.architect.save": "保存规则",
        "rules.copilot.architect.saving": "保存中…",
        "rules.copilot.architect.cancel": "取消",

        // Curated Starters
        "rules.copilot.architect.starter.invoice.title": "跨境发票自动分拣",
        "rules.copilot.architect.starter.invoice.prompt": "主题包含 Invoice、Receipt 或 請求書 且带 PDF 附件的邮件，自动标星、分类为重要并移至 Finance。",
        "rules.copilot.architect.starter.vip.title": "VIP 双语紧急升级",
        "rules.copilot.architect.starter.vip.prompt": "主题包含 Urgent、紧急 或 Action Required 的重要邮件，标星并标记为待回复。",
        "rules.copilot.architect.starter.shipping.title": "国际物流与清关追踪",
        "rules.copilot.architect.starter.shipping.prompt": "包含 tracking、shipment、物流 或 清关 的邮件，设为动态更新并归入 Logistics 文件夹。",
        "rules.copilot.architect.starter.newsletter.title": "订阅简报自动归档",
        "rules.copilot.architect.starter.newsletter.prompt": "包含退订链接且属于促销或 Weekly Digest 的邮件，自动标为已读并归档。",

        // Markdown Export
        "rules.copilot.export.heading": "# Plume Mail — 双语邮件规则策略手册",
        "rules.copilot.export.overview": "## 规则链路总览",
        "rules.copilot.export.rules": "## 规则明细（按优先级）",
        "rules.copilot.export.fixes": "## 冲突自动修复建议",
        "rules.copilot.export.rule_line": "- **[P%1$lld · %2$@]** `%3$@` — %4$@",
        "rules.copilot.export.enabled": "已启用",
        "rules.copilot.export.disabled": "已停用",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? zhHansTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
