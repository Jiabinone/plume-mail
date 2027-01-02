import Foundation
import PlumeModels

/// 100% symmetric EN / ZH-Hans localization catalog for Compose AI Bilingual Commitment & Pre-Send Risk Gate Studio.
package enum ComposeCommitmentGateL10n: Sendable {
    package static let enTable: [String: String] = [
        // Toolbar trigger
        "commit_gate.toolbar.label": "Risk Gate",
        "commit_gate.toolbar.help": "Pre-Send Bilingual Commitment, Over-Promise & Commercial Risk Gate",
        "commit_gate.toolbar.accessibility": "Open Bilingual Commitment & Pre-Send Risk Gate Studio",
        "commit_gate.toolbar.badge_risk_fmt": "%lld Risk",
        "commit_gate.toolbar.badge_high_fmt": "%lld High",

        // Sheet header & badges
        "commit_gate.sheet.title": "Commitment & Pre-Send Risk Gate",
        "commit_gate.sheet.subtitle": "Audit unintentional binding promises, commercial over-commitments, and fact mismatches with native back-translation",
        "commit_gate.sheet.done": "Done",
        "commit_gate.badge.score_fmt": "Risk %lld/100",
        "commit_gate.badge.live_local_fmt": "Local AI · %@",
        "commit_gate.badge.live_cloud_fmt": "Cloud AI · %@",
        "commit_gate.badge.demo": "Demo Audit",
        "commit_gate.badge.local_scan": "Local Scan",
        "commit_gate.badge.ai_off": "AI Off",
        "commit_gate.badge.glossary_fmt": "%lld Glossary",

        // Verdicts
        "commit_gate.verdict.safe": "Safe to Send",
        "commit_gate.verdict.safe.subtitle": "No binding over-commitments or subject/body mismatches detected.",
        "commit_gate.verdict.caution": "Caution Advised",
        "commit_gate.verdict.caution.subtitle": "Softening or scope/timezone conditions recommended before sending.",
        "commit_gate.verdict.high_risk": "High Commitment Risk",
        "commit_gate.verdict.high_risk.subtitle": "Binding warranty, open-ended pricing, or numeric discrepancies detected.",

        // Categories
        "commit_gate.category.all": "All",
        "commit_gate.category.liability_warranty": "Liability & Warranty",
        "commit_gate.category.pricing_scope": "Pricing & Scope",
        "commit_gate.category.deadline_timezone": "Deadlines & Timezones",
        "commit_gate.category.authority_approval": "Authority",
        "commit_gate.category.fact_mismatch": "Fact Mismatch",

        // Severities
        "commit_gate.severity.high": "High Risk",
        "commit_gate.severity.medium": "Medium",
        "commit_gate.severity.low": "Advisory",

        // KPI & Controls
        "commit_gate.kpi.score": "Risk Score",
        "commit_gate.kpi.findings": "Flagged Clauses",
        "commit_gate.kpi.selected": "Selected Fixes",
        "commit_gate.kpi.draft_lang": "Draft Language",
        "commit_gate.action.run_ai": "Run Deep AI Gate",
        "commit_gate.action.re_audit": "Re-Audit",
        "commit_gate.action.auditing": "Auditing Draft...",
        "commit_gate.action.load_sample": "Load Sample Risky Draft",
        "commit_gate.action.preview_demo": "Preview Demo Audit",
        "commit_gate.action.select_all": "Select All",
        "commit_gate.action.clear_selection": "Clear Selection",

        // Finding Cards
        "commit_gate.finding.include_fix": "Include Fix",
        "commit_gate.finding.source_ai": "AI Audit",
        "commit_gate.finding.source_local": "Local Scan",
        "commit_gate.finding.original_label": "Original Phrase",
        "commit_gate.finding.safer_label": "Safer Conditioned Wording",
        "commit_gate.finding.rationale_label": "Risk Rationale",
        "commit_gate.finding.backtrans_label": "Native Back-Translation",
        "commit_gate.finding.backtrans_show": "Show Back-Translation",
        "commit_gate.finding.backtrans_hide": "Hide Back-Translation",
        "commit_gate.finding.manual_note": "Fact mismatch requires manual number verification; safer wording suggests reconciling subject and body.",

        // Safe Draft Preview & Caveat
        "commit_gate.preview.heading": "Conditioned Draft Preview",
        "commit_gate.preview.backtrans_heading": "Native Back-Translation Summary",
        "commit_gate.preview.caveat_toggle": "Append Non-Binding Caveat Footer",
        "commit_gate.preview.caveat_backtrans_label": "Caveat Back-Translation",
        "commit_gate.preview.apply_selected_fmt": "Apply %lld Selected Fix(es)",
        "commit_gate.preview.apply_selected_caveat": "Apply Selected + Caveat",
        "commit_gate.preview.apply_full": "Apply Full AI Safe Draft",
        "commit_gate.preview.copy": "Copy Safe Draft",
        "commit_gate.preview.copied": "Copied",

        // Banners, Empty States & Toasts
        "commit_gate.banner.privacy_title": "Cloud AI Blocked by Privacy Mode",
        "commit_gate.banner.privacy_subtitle": "Local-Only Compose Translation is enabled. Using deterministic local risk scan; switch to a local AI endpoint or adjust Privacy Settings for deep AI audit.",
        "commit_gate.banner.ai_disabled_title": "AI Assistant Is Disabled",
        "commit_gate.banner.ai_disabled_subtitle": "Showing deterministic local scan. Enable AI in Settings for deep cross-lingual legal & commercial nuance audit.",
        "commit_gate.banner.open_settings": "Open AI Settings",
        "commit_gate.banner.empty_draft": "Your compose draft is empty. Write a message or click Load Sample Risky Draft to preview the Risk Gate.",
        "commit_gate.error.prefix_fmt": "Deep AI audit failed: %@",
        "commit_gate.empty.category_title": "No findings in this category",
        "commit_gate.empty.category_desc": "Switch back to All or adjust your draft to inspect other commitment dimensions.",
        "commit_gate.empty.safe_title": "Zero Risky Commitments Flagged",
        "commit_gate.empty.safe_desc": "Your draft passed local commitment checks cleanly. Run Deep AI Gate for full contextual legal & commercial review.",
        "commit_gate.footer.demo_note": "Demo preview active · Configure AI in Settings for live draft auditing",
        "commit_gate.toast.applied_selected_fmt": "Applied %lld risk-gate safeguard(s) to draft",
        "commit_gate.toast.applied_full": "Applied full safe-conditioned draft",
        "commit_gate.toast.loaded_sample": "Loaded sample cross-border proposal draft",
    ]

    package static let zhHansTable: [String: String] = [
        // Toolbar trigger
        "commit_gate.toolbar.label": "风险护栏",
        "commit_gate.toolbar.help": "写信发前跨语种承诺与法律/商业风险 AI 护栏工作室",
        "commit_gate.toolbar.accessibility": "打开跨语种承诺与发前风险护栏工作室",
        "commit_gate.toolbar.badge_risk_fmt": "%lld 项风险",
        "commit_gate.toolbar.badge_high_fmt": "%lld 高风险",

        // Sheet header & badges
        "commit_gate.sheet.title": "跨语种承诺与发前风险护栏",
        "commit_gate.sheet.subtitle": "发前排查无意间许下的刚性承诺、商业过度担保与主旨/正文数字冲突，附母语回译核验",
        "commit_gate.sheet.done": "完成",
        "commit_gate.badge.score_fmt": "风险 %lld/100",
        "commit_gate.badge.live_local_fmt": "本地 AI · %@",
        "commit_gate.badge.live_cloud_fmt": "云端 AI · %@",
        "commit_gate.badge.demo": "演示审计",
        "commit_gate.badge.local_scan": "本地扫描",
        "commit_gate.badge.ai_off": "AI 未启用",
        "commit_gate.badge.glossary_fmt": "%lld 条术语",

        // Verdicts
        "commit_gate.verdict.safe": "低风险可发送",
        "commit_gate.verdict.safe.subtitle": "未发现刚性过度承诺或主旨/正文金额日期不一致。",
        "commit_gate.verdict.caution": "建议补充前置条件",
        "commit_gate.verdict.caution.subtitle": "检测到可收紧的措辞或缺少时区/范围边界，建议发送前微调。",
        "commit_gate.verdict.high_risk": "存在高承诺风险",
        "commit_gate.verdict.high_risk.subtitle": "检测到绝对担保、无限范围承诺或主旨与正文关键数字矛盾。",

        // Categories
        "commit_gate.category.all": "全部",
        "commit_gate.category.liability_warranty": "责任与担保",
        "commit_gate.category.pricing_scope": "价格与范围",
        "commit_gate.category.deadline_timezone": "期限与时区",
        "commit_gate.category.authority_approval": "权限与审批",
        "commit_gate.category.fact_mismatch": "事实冲突",

        // Severities
        "commit_gate.severity.high": "高风险",
        "commit_gate.severity.medium": "中风险",
        "commit_gate.severity.low": "提示",

        // KPI & Controls
        "commit_gate.kpi.score": "风险评分",
        "commit_gate.kpi.findings": "风险条款数",
        "commit_gate.kpi.selected": "已选修复",
        "commit_gate.kpi.draft_lang": "草稿语种",
        "commit_gate.action.run_ai": "深度 AI 风险审计",
        "commit_gate.action.re_audit": "重新审计",
        "commit_gate.action.auditing": "正在深度审计...",
        "commit_gate.action.load_sample": "载入高风险示例草稿",
        "commit_gate.action.preview_demo": "预览演示审计",
        "commit_gate.action.select_all": "全选修复",
        "commit_gate.action.clear_selection": "清空选择",

        // Finding Cards
        "commit_gate.finding.include_fix": "启用替换",
        "commit_gate.finding.source_ai": "AI 深度审计",
        "commit_gate.finding.source_local": "本地规则扫描",
        "commit_gate.finding.original_label": "原高风险表述",
        "commit_gate.finding.safer_label": "建议安全措辞（含前置条件）",
        "commit_gate.finding.rationale_label": "风险解析",
        "commit_gate.finding.backtrans_label": "安全改写母语回译",
        "commit_gate.finding.backtrans_show": "展开母语回译",
        "commit_gate.finding.backtrans_hide": "收起母语回译",
        "commit_gate.finding.manual_note": "主旨与正文数字不一致需人工核实；建议先统一双方确认后的准确金额或百分比。",

        // Safe Draft Preview & Caveat
        "commit_gate.preview.heading": "安全改写草稿预览",
        "commit_gate.preview.backtrans_heading": "完整母语回译摘要",
        "commit_gate.preview.caveat_toggle": "末尾追加「非正式约束力 / 以书面合同为准」声明页脚",
        "commit_gate.preview.caveat_backtrans_label": "免责声明母语回译",
        "commit_gate.preview.apply_selected_fmt": "应用已选 %lld 项修复",
        "commit_gate.preview.apply_selected_caveat": "应用修复并附免责声明",
        "commit_gate.preview.apply_full": "一键应用完整 AI 安全版",
        "commit_gate.preview.copy": "复制安全版正文",
        "commit_gate.preview.copied": "已复制",

        // Banners, Empty States & Toasts
        "commit_gate.banner.privacy_title": "隐私模式已拦截云端 AI 请求",
        "commit_gate.banner.privacy_subtitle": "当前已开启「仅本地写信翻译」。目前使用零延迟本地风险扫描；切换为本地模型或调整隐私设置即可开启深度 AI 审计。",
        "commit_gate.banner.ai_disabled_title": "AI 助手尚未开启",
        "commit_gate.banner.ai_disabled_subtitle": "当前展示本地规则扫描结果；前往设置启用 AI 后，可对任意外语草稿进行深度商业与法务语境审计。",
        "commit_gate.banner.open_settings": "打开 AI 设置",
        "commit_gate.banner.empty_draft": "写信正文为空。请输入草稿内容，或点击「载入高风险示例草稿」立即体验风险护栏。",
        "commit_gate.error.prefix_fmt": "深度 AI 审计失败：%@",
        "commit_gate.empty.category_title": "该分类下暂无风险条目",
        "commit_gate.empty.category_desc": "可切回「全部」查看其余风险维度，或点击深度 AI 审计复核上下文。",
        "commit_gate.empty.safe_title": "未检测到高风险刚性承诺",
        "commit_gate.empty.safe_desc": "当前草稿已通过本地承诺扫描。如需排查隐含商业条件或语境歧义，可运行深度 AI 风险审计。",
        "commit_gate.footer.demo_note": "演示预览模式 · 在设置中配置 AI 即可对真实草稿实时深度审计",
        "commit_gate.toast.applied_selected_fmt": "已将 %lld 项风险护栏改写应用到草稿",
        "commit_gate.toast.applied_full": "已将完整安全改写草稿应用到写信正文",
        "commit_gate.toast.loaded_sample": "已载入跨境商务报价高风险示例草稿",
    ]

    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let table = isZh ? zhHansTable : enTable
        if let hit = table[key] {
            return hit
        }
        if let fallback = enTable[key] {
            return fallback
        }
        return key
    }

    package static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
