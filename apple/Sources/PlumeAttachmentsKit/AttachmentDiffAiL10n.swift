import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Attachment Version Diff AI Semantic Redline & Bilingual Sign-Off Studio.
public enum AttachmentDiffAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(format: string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Header & Drawer Toggle
        "diff_ai.header.toggle": "AI Redline",
        "diff_ai.header.toggle_help": "Audit semantic risks, numeric deltas, and draft bilingual sign-off",
        "diff_ai.drawer.title": "AI Semantic Redline",
        "diff_ai.drawer.refresh": "Refresh",
        "diff_ai.drawer.refresh_help": "Re-run AI redline analysis",
        "diff_ai.drawer.copy_md": "Copy Redline MD",
        "diff_ai.drawer.copy_md_help": "Copy bilingual semantic redline report as Markdown",
        "diff_ai.drawer.draft_signoff": "Draft Bilingual Sign-Off",
        "diff_ai.drawer.collapse_help": "Collapse AI Redline drawer",
        "diff_ai.drawer.language_label": "Briefing language",
        "diff_ai.drawer.loading": "Auditing commercial, legal, and numeric deltas…",
        "diff_ai.drawer.retry": "Retry",
        "diff_ai.drawer.empty": "Click Refresh to generate an AI semantic redline audit.",
        "diff_ai.drawer.deltas_heading": "Commercial & Numeric Deltas",
        "diff_ai.drawer.changes_heading": "Semantic Clause & Row Changes (%lld)",
        "diff_ai.drawer.no_changes": "No material semantic risks detected between these two versions.",
        "diff_ai.drawer.original_label": "Before",
        "diff_ai.drawer.revised_label": "After",
        "diff_ai.drawer.recommended_label": "Action:",
        "diff_ai.drawer.jump_line": "Jump to Line %lld",
        "diff_ai.drawer.jump_row": "Jump to Row %lld",
        "diff_ai.drawer.jump_change": "Jump to Change",

        // Badges & Status
        "diff_ai.badge.cached": "Cached",
        "diff_ai.badge.demo": "Demo AI",
        "diff_ai.badge.heuristic": "Local Scan",
        "diff_ai.badge.live": "Live AI",
        "diff_ai.badge.source_lang": "Source: %@",
        "diff_ai.heuristic.notice": "AI is currently disabled — showing deterministic local numeric & clause extraction.",
        "diff_ai.heuristic.open_settings": "Enable AI in Settings…",

        // Risk Levels
        "diff_ai.risk.low": "Low Risk",
        "diff_ai.risk.medium": "Medium Risk",
        "diff_ai.risk.high": "High Risk",
        "diff_ai.risk.critical": "Critical Risk",

        // Categories
        "diff_ai.category.pricing": "Pricing",
        "diff_ai.category.liability": "Liability",
        "diff_ai.category.deadline": "Timeline",
        "diff_ai.category.scope": "Scope",
        "diff_ai.category.compliance": "Compliance",
        "diff_ai.category.editorial": "Editorial",

        // Feedback & Errors
        "diff_ai.feedback.copied_markdown": "Copied bilingual AI redline report to clipboard.",
        "diff_ai.error.generic": "AI redline error: %@",

        // Sign-Off Studio Sheet
        "diff_ai.signoff.title": "Bilingual Sign-Off & Pushback Studio",
        "diff_ai.signoff.subtitle": "Draft a culturally calibrated counterparty reply or internal escalation backed by cited version deltas.",
        "diff_ai.signoff.close": "Close",
        "diff_ai.signoff.intent_heading": "Response Intent",
        "diff_ai.signoff.language_heading": "Recipient Language",
        "diff_ai.signoff.detected_hint": "Auto-detected: %@",
        "diff_ai.signoff.tone_heading": "Tone",
        "diff_ai.signoff.cite_heading": "Cite Changes (%1$lld / %2$lld)",
        "diff_ai.signoff.select_all": "All",
        "diff_ai.signoff.clear_all": "None",
        "diff_ai.signoff.no_cited_changes": "No semantic changes available to cite; draft will reference the overall version comparison.",
        "diff_ai.signoff.generate": "Generate Bilingual Draft",
        "diff_ai.signoff.regenerate": "Regenerate Draft",
        "diff_ai.signoff.generating": "Drafting reply and native back-translation…",

        // Sign-Off Intents
        "diff_ai.signoff.intent.approveAsRevised": "Approve & Proceed",
        "diff_ai.signoff.intent.approveAsRevised.desc": "Confirm acceptance of the revised terms and unblock execution.",
        "diff_ai.signoff.intent.requestEdits": "Push Back / Request Edits",
        "diff_ai.signoff.intent.requestEdits.desc": "Counter specific fee, payment-term, or liability revisions.",
        "diff_ai.signoff.intent.askClarification": "Ask Clarification",
        "diff_ai.signoff.intent.askClarification.desc": "Request context on ambiguous scope, timing, or pricing edits.",
        "diff_ai.signoff.intent.internalEscalation": "Internal Escalation Brief",
        "diff_ai.signoff.intent.internalEscalation.desc": "Summarize commercial & legal risk for internal Finance/Legal sign-off.",

        // Sign-Off Tones
        "diff_ai.signoff.tone.formal": "Formal",
        "diff_ai.signoff.tone.collaborative": "Collaborative",
        "diff_ai.signoff.tone.firm": "Firm",
        "diff_ai.signoff.tone.concise": "Concise",

        // Sign-Off Right Column
        "diff_ai.signoff.draft_card_title": "Target-Language Draft (%@)",
        "diff_ai.signoff.subject_label": "Subject",
        "diff_ai.signoff.body_label": "Message Body",
        "diff_ai.signoff.back_card_title": "Native Back-Translation Verification (%@)",
        "diff_ai.signoff.back_card_hint": "Verify exact nuance before sending.",
        "diff_ai.signoff.empty_title": "Configure intent & cited clauses on the left",
        "diff_ai.signoff.empty_subtitle": "Click \"Generate Bilingual Draft\" to compose a ready-to-send email alongside a back-translation and factual number check.",

        // Factual Preservation Guard
        "diff_ai.factual.heading": "Factual Preservation Guard",
        "diff_ai.factual.summary": "%1$lld / %2$lld key figures preserved",
        "diff_ai.factual.empty": "No numeric, currency, or date tokens detected in selected clauses.",
        "diff_ai.factual.preserved": "Preserved",
        "diff_ai.factual.missing": "Review",
        "diff_ai.factual.currency": "Currency",
        "diff_ai.factual.number": "Number",
        "diff_ai.factual.date": "Date",
        "diff_ai.factual.percent": "Percent",
        "diff_ai.factual.identifier": "ID",

        // Sign-Off Footer Actions
        "diff_ai.signoff.copy_email": "Copy Email",
        "diff_ai.signoff.copy_bilingual": "Copy Bilingual Note",
        "diff_ai.signoff.open_compose": "Open in Compose",
        "diff_ai.signoff.copied_email": "Copied target-language email draft.",
        "diff_ai.signoff.copied_bilingual": "Copied bilingual sign-off note.",
        "diff_ai.signoff.toast_compose_ready": "Sign-off draft loaded into Compose.",

        // Markdown Export Headings
        "diff_ai.md.title": "# AI Semantic Redline & Risk Audit",
        "diff_ai.md.pair": "- **Comparison:** `%1$@` → `%2$@`",
        "diff_ai.md.overall_risk": "- **Overall Risk:** %@ (%@)",
        "diff_ai.md.summary_heading": "## Executive Summary",
        "diff_ai.md.deltas_heading": "## Commercial & Numeric Deltas",
        "diff_ai.md.changes_heading": "## Semantic Clause & Row Changes",
        "diff_ai.md.recommended": "**Recommended Action:** %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Drawer Toggle
        "diff_ai.header.toggle": "AI 语义红线",
        "diff_ai.header.toggle_help": "审查条款风险、数值变动，并生成跨语种签署回复",
        "diff_ai.drawer.title": "AI 语义红线审计",
        "diff_ai.drawer.refresh": "重新分析",
        "diff_ai.drawer.refresh_help": "强制重新运行 AI 语义红线审计",
        "diff_ai.drawer.copy_md": "复制红线 MD",
        "diff_ai.drawer.copy_md_help": "复制双语语义红线审计报告（Markdown）",
        "diff_ai.drawer.draft_signoff": "生成跨语种签署回复",
        "diff_ai.drawer.collapse_help": "收起 AI 语义红线面板",
        "diff_ai.drawer.language_label": "简报语言",
        "diff_ai.drawer.loading": "正在审计商务条款、法务风险与数值变动…",
        "diff_ai.drawer.retry": "重试",
        "diff_ai.drawer.empty": "点击「重新分析」生成 AI 语义红线报告。",
        "diff_ai.drawer.deltas_heading": "关键商务与数值变动",
        "diff_ai.drawer.changes_heading": "语义条款与表格变动（%lld）",
        "diff_ai.drawer.no_changes": "两个版本之间未发现显著语义或条款风险。",
        "diff_ai.drawer.original_label": "原版",
        "diff_ai.drawer.revised_label": "新版",
        "diff_ai.drawer.recommended_label": "建议：",
        "diff_ai.drawer.jump_line": "定位第 %lld 行",
        "diff_ai.drawer.jump_row": "定位第 %lld 行表格",
        "diff_ai.drawer.jump_change": "定位改动",

        // Badges & Status
        "diff_ai.badge.cached": "已缓存",
        "diff_ai.badge.demo": "演示 AI",
        "diff_ai.badge.heuristic": "本地扫描",
        "diff_ai.badge.live": "实时 AI",
        "diff_ai.badge.source_lang": "源语言：%@",
        "diff_ai.heuristic.notice": "当前未开启 AI —— 已自动展示确定性的本地数值与条款变更扫描。",
        "diff_ai.heuristic.open_settings": "前往设置开启 AI…",

        // Risk Levels
        "diff_ai.risk.low": "低风险",
        "diff_ai.risk.medium": "中风险",
        "diff_ai.risk.high": "高风险",
        "diff_ai.risk.critical": "严重风险",

        // Categories
        "diff_ai.category.pricing": "费用定价",
        "diff_ai.category.liability": "责任赔付",
        "diff_ai.category.deadline": "周期期限",
        "diff_ai.category.scope": "服务范围",
        "diff_ai.category.compliance": "合规审计",
        "diff_ai.category.editorial": "文字修订",

        // Feedback & Errors
        "diff_ai.feedback.copied_markdown": "已复制双语 AI 红线报告到剪贴板。",
        "diff_ai.error.generic": "AI 语义红线出错：%@",

        // Sign-Off Studio Sheet
        "diff_ai.signoff.title": "跨语种签署与退回协商工作台",
        "diff_ai.signoff.subtitle": "基于勾选的红线条款与数值差异，生成对方语言的得体邮件及母语回译核对。",
        "diff_ai.signoff.close": "关闭",
        "diff_ai.signoff.intent_heading": "回复意图",
        "diff_ai.signoff.language_heading": "收件人语言",
        "diff_ai.signoff.detected_hint": "自动识别：%@",
        "diff_ai.signoff.tone_heading": "语气风格",
        "diff_ai.signoff.cite_heading": "引用变动条款（%1$lld / %2$lld）",
        "diff_ai.signoff.select_all": "全选",
        "diff_ai.signoff.clear_all": "清空",
        "diff_ai.signoff.no_cited_changes": "当前暂无可勾选的语义条目，草稿将基于整体版本对比生成。",
        "diff_ai.signoff.generate": "生成跨语种草稿",
        "diff_ai.signoff.regenerate": "重新生成草稿",
        "diff_ai.signoff.generating": "正在生成目标语言回复与母语回译核对…",

        // Sign-Off Intents
        "diff_ai.signoff.intent.approveAsRevised": "确认签署并推进",
        "diff_ai.signoff.intent.approveAsRevised.desc": "确认接受新版修订条款，推进后续签署或执行。",
        "diff_ai.signoff.intent.requestEdits": "提出异议并要求修改",
        "diff_ai.signoff.intent.requestEdits.desc": "针对高风险费用、账期或赔付上限变动提出还价修改。",
        "diff_ai.signoff.intent.askClarification": "请求澄清说明",
        "diff_ai.signoff.intent.askClarification.desc": "请对方解释范围调整、交付时间或费用变化的背景。",
        "diff_ai.signoff.intent.internalEscalation": "内部法务/财务升级简报",
        "diff_ai.signoff.intent.internalEscalation.desc": "生成中英对照摘要，抄送内部法务或财务审批。",

        // Sign-Off Tones
        "diff_ai.signoff.tone.formal": "正式",
        "diff_ai.signoff.tone.collaborative": "协作",
        "diff_ai.signoff.tone.firm": "坚定",
        "diff_ai.signoff.tone.concise": "简练",

        // Sign-Off Right Column
        "diff_ai.signoff.draft_card_title": "目标语言邮件草稿（%@）",
        "diff_ai.signoff.subject_label": "邮件主题",
        "diff_ai.signoff.body_label": "邮件正文",
        "diff_ai.signoff.back_card_title": "母语回译核对（%@）",
        "diff_ai.signoff.back_card_hint": "发送前核对语气与关键条件是否准确。",
        "diff_ai.signoff.empty_title": "在左侧选择回复意图与引用条款",
        "diff_ai.signoff.empty_subtitle": "点击「生成跨语种草稿」，一次生成外文邮件、母语回译以及关键数字核验。",

        // Factual Preservation Guard
        "diff_ai.factual.heading": "关键数值与日期保真核验",
        "diff_ai.factual.summary": "已保留 %1$lld / %2$lld 项关键数值",
        "diff_ai.factual.empty": "所选条款中未检测到金额、百分比、日期或编号。",
        "diff_ai.factual.preserved": "已保留",
        "diff_ai.factual.missing": "需核对",
        "diff_ai.factual.currency": "金额",
        "diff_ai.factual.number": "数值",
        "diff_ai.factual.date": "日期",
        "diff_ai.factual.percent": "百分比",
        "diff_ai.factual.identifier": "编号",

        // Sign-Off Footer Actions
        "diff_ai.signoff.copy_email": "复制邮件",
        "diff_ai.signoff.copy_bilingual": "复制双语对照",
        "diff_ai.signoff.open_compose": "载入写信窗口",
        "diff_ai.signoff.copied_email": "已复制目标语言邮件草稿。",
        "diff_ai.signoff.copied_bilingual": "已复制双语签署备忘。",
        "diff_ai.signoff.toast_compose_ready": "签署回复草稿已载入写信窗口。",

        // Markdown Export Headings
        "diff_ai.md.title": "# AI 语义红线与风险审计报告",
        "diff_ai.md.pair": "- **对比版本：** `%1$@` → `%2$@`",
        "diff_ai.md.overall_risk": "- **总体风险：** %@（%@）",
        "diff_ai.md.summary_heading": "## 执行摘要",
        "diff_ai.md.deltas_heading": "## 关键商务与数值变动",
        "diff_ai.md.changes_heading": "## 语义条款与表格变动",
        "diff_ai.md.recommended": "**建议行动：** %@",
    ]
}
