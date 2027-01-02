import Foundation
import PlumeModels

public enum ComposeTableAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "table_ai.header.architect": "AI Architect",
        "table_ai.header.architect_help": "Toggle AI Table Architect drawer",
        "table_ai.header.localize": "Localize",
        "table_ai.header.localize_help": "Open Multilingual Table Localizer & Dual-Header Studio",
        "table_ai.header.undo": "Undo AI",
        "table_ai.header.undo_help": "Restore previous table before AI edit",

        "table_ai.mode.synthesize": "New Table",
        "table_ai.mode.refine": "Refine Current",

        "table_ai.drawer.title": "AI Table Architect",
        "table_ai.drawer.subtitle": "Turn messy notes or prompts into aligned tables",
        "table_ai.badge.live": "Live AI",
        "table_ai.badge.demo": "Demo",
        "table_ai.badge.heuristic": "Offline",
        "table_ai.badge.cached": "Cached",
        "table_ai.badge.glossary_fmt": "%lld terms",

        "table_ai.disabled.title": "Cloud AI is disabled",
        "table_ai.disabled.subtitle": "Deterministic offline parsing is active. Enable AI in Settings for intelligent table synthesis and multilingual translation.",
        "table_ai.disabled.open_settings": "Open AI Settings",

        "table_ai.lang.target": "Target",
        "table_ai.toggle.bilingual_takeaway": "Bilingual executive takeaway",

        "table_ai.prompt.label": "Prompt or Messy Notes",
        "table_ai.prompt.placeholder": "e.g. Compare 3 cloud vendors on setup fee, monthly seat price, SLA, and onboarding timeline...",
        "table_ai.presets.label": "Quick Starters",
        "table_ai.preset.vendor_quote": "Vendor Quotes",
        "table_ai.preset.vendor_quote.prompt": "Build a vendor quote comparison table for 3 email security providers: CloudShield ($1,200 setup, $18/seat, 99.9% SLA, 2 weeks), MailVault ($800 setup, $22/seat, 99.95% SLA, 1 week), and TrustGate ($0 setup, $26/seat, 99.99% SLA, 3 days).",
        "table_ai.preset.milestones": "Project Milestones",
        "table_ai.preset.milestones.prompt": "Create a Q3 launch milestone tracker with Milestone, Owner, Target Date (2026-07-10 to 2026-08-25), Status, and Risk Level across API freeze, localization QA, and general availability.",
        "table_ai.preset.kpi_summary": "Executive KPI",
        "table_ai.preset.kpi_summary.prompt": "Summarize Q2 executive KPIs in a table: ARR $2.45M (+18.5% YoY), Net Retention 114%, Enterprise Seats 4,820 (+22%), Median Response 1.4h (-31%).",
        "table_ai.preset.incident_matrix": "Incident Matrix",
        "table_ai.preset.incident_matrix.prompt": "Structure an incident action matrix with Ticket ID (INC-401, INC-402, INC-403), Severity, Affected Region, Owner, and ETA.",

        "table_ai.action.synthesize": "Synthesize Table",
        "table_ai.action.synthesizing": "Synthesizing…",
        "table_ai.action.cancel": "Cancel",
        "table_ai.action.from_draft": "Use Email Draft",
        "table_ai.action.from_draft_help": "Extract a structured table from the current compose subject & body",
        "table_ai.action.apply_grid": "Apply to Grid",
        "table_ai.action.append_rows": "Append Rows",
        "table_ai.action.localize_result": "Localize",

        "table_ai.preview.title": "Synthesized Preview",
        "table_ai.preview.empty": "Enter notes or pick a starter above to synthesize a structured, right-aligned email table.",
        "table_ai.preview.takeaway_label": "Executive Takeaway",
        "table_ai.preview.dimensions_fmt": "%lld cols × %lld rows",

        "table_ai.feedback.applied": "Applied AI table to grid",
        "table_ai.feedback.appended": "Appended AI rows to grid",
        "table_ai.feedback.undone": "Restored previous table",
        "table_ai.feedback.localized_applied": "Applied localized table to grid",

        "table_ai.error.empty_prompt": "Enter notes or pick a quick starter before synthesizing.",
        "table_ai.error.empty_table": "Add at least one column or row before localizing.",
        "table_ai.error.request_fmt": "AI request failed: %@",

        "table_ai.takeaway.banner_label": "Takeaway Callout:",
        "table_ai.takeaway.clear_help": "Remove takeaway callout",
        "table_ai.takeaway.callout_prefix": "Key Takeaway:",

        "table_ai.localizer.title": "Multilingual Table Localizer",
        "table_ai.localizer.subtitle": "Translate headers & text cells with strict numeric, currency, date & SKU preservation",
        "table_ai.localizer.target_lang": "Target Language",
        "table_ai.localizer.layout_label": "Layout",
        "table_ai.layout.targetOnly": "Target Only",
        "table_ai.layout.targetOnly.desc": "Cleanly translate headers and text cells into the target language.",
        "table_ai.layout.bilingualDualHeader": "Dual-Header",
        "table_ai.layout.bilingualDualHeader.desc": "Format headers as Source / Translated while translating descriptive cells.",
        "table_ai.layout.bilingualDualCell": "Dual-Cell",
        "table_ai.layout.bilingualDualCell.desc": "Show Source / Translated pairs for text cells; keep numbers and SKUs single-value.",
        "table_ai.localizer.run": "Localize Table",
        "table_ai.localizer.running": "Localizing…",
        "table_ai.localizer.source_pane": "Source Table",
        "table_ai.localizer.preview_pane": "Localized Preview",
        "table_ai.localizer.takeaway_toggle": "Include executive takeaway callout",
        "table_ai.localizer.takeaway_placeholder": "Optional 1–2 sentence executive takeaway shown beneath the Markdown table...",
        "table_ai.localizer.back_translation_label": "Native Verification:",
        "table_ai.localizer.apply_grid": "Apply to Grid",
        "table_ai.localizer.insert_compose": "Insert Localized Table",
        "table_ai.localizer.close": "Cancel",

        "table_ai.guard.title": "Numeric & Entity Integrity Guard",
        "table_ai.guard.all_ok_fmt": "Verified: %lld/%lld numbers, currencies, dates & SKUs preserved 100%",
        "table_ai.guard.zero_tokens": "Verified: No numeric or entity tokens at risk",
        "table_ai.guard.drift_fmt": "Drift detected: %lld cell(s) missing or altered protected tokens",
        "table_ai.guard.missing_tokens_fmt": "Missing: %@",
        "table_ai.guard.header_loc": "Header",
        "table_ai.guard.row_col_fmt": "R%lld·C%lld",
    ]

    public static let zhHansTable: [String: String] = [
        "table_ai.header.architect": "AI 制表助手",
        "table_ai.header.architect_help": "展开或收起 AI 制表助手面板",
        "table_ai.header.localize": "多语本地化",
        "table_ai.header.localize_help": "打开多语表格本地化与双语表头工坊",
        "table_ai.header.undo": "撤销 AI",
        "table_ai.header.undo_help": "恢复应用 AI 修改前的表格",

        "table_ai.mode.synthesize": "全新生成",
        "table_ai.mode.refine": "优化当前表格",

        "table_ai.drawer.title": "AI 制表助手",
        "table_ai.drawer.subtitle": "将零散笔记或指令一键转为规范对齐的邮件表格",
        "table_ai.badge.live": "实时 AI",
        "table_ai.badge.demo": "演示模式",
        "table_ai.badge.heuristic": "离线解析",
        "table_ai.badge.cached": "缓存命中",
        "table_ai.badge.glossary_fmt": "%lld 条术语",

        "table_ai.disabled.title": "AI 功能尚未启用",
        "table_ai.disabled.subtitle": "当前使用离线规则解析；在设置中开启 AI 后可使用智能制表与多语精确翻译。",
        "table_ai.disabled.open_settings": "打开 AI 设置",

        "table_ai.lang.target": "目标语言",
        "table_ai.toggle.bilingual_takeaway": "附带双语核心结论",

        "table_ai.prompt.label": "输入需求描述或零散笔记",
        "table_ai.prompt.placeholder": "例如：对比三家供应商的实施费、单席位月费、SLA 与上线周期…",
        "table_ai.presets.label": "常用场景模板",
        "table_ai.preset.vendor_quote": "供应商比价",
        "table_ai.preset.vendor_quote.prompt": "生成三家供应商的报价对比表：云盾安全（实施费 ¥8,500、单席位 ¥120/月、SLA 99.9%、周期 2 周），邮密堡垒（实施费 ¥5,000、单席位 ¥150/月、SLA 99.95%、周期 1 周），信网关（零实施费、单席位 ¥180/月、SLA 99.99%、周期 3 天）。",
        "table_ai.preset.milestones": "项目里程碑",
        "table_ai.preset.milestones.prompt": "创建 Q3 上线里程碑跟踪表，包含里程碑、负责人、目标日期（2026-07-10 至 2026-08-25）、当前状态与风险等级，覆盖 API 冻结、多语 QA 与正式发布。",
        "table_ai.preset.kpi_summary": "核心 KPI 汇报",
        "table_ai.preset.kpi_summary.prompt": "整理 Q2 核心 KPI 汇报表格：年度经常性收入 ARR ¥1,780 万（同比 +18.5%）、净留存率 114%、企业席位数 4,820（+22%）、平均响应时长 1.4h（-31%）。",
        "table_ai.preset.incident_matrix": "故障应急矩阵",
        "table_ai.preset.incident_matrix.prompt": "整理线上事件处置矩阵，包含工单号（INC-401、INC-402、INC-403）、严重级别、影响区域、负责人与预计恢复时间 ETA。",

        "table_ai.action.synthesize": "AI 生成表格",
        "table_ai.action.synthesizing": "正在生成表格…",
        "table_ai.action.cancel": "取消",
        "table_ai.action.from_draft": "从正文中提取",
        "table_ai.action.from_draft_help": "从当前写信主题与正文中提炼结构化表格",
        "table_ai.action.apply_grid": "替换当前表格",
        "table_ai.action.append_rows": "追加行到表格",
        "table_ai.action.localize_result": "去本地化",

        "table_ai.preview.title": "生成结果预览",
        "table_ai.preview.empty": "输入需求或点击上方场景模板，即可生成数字右对齐的规范邮件表格。",
        "table_ai.preview.takeaway_label": "核心结论摘要",
        "table_ai.preview.dimensions_fmt": "%lld 列 × %lld 行",

        "table_ai.feedback.applied": "已将 AI 表格应用到编辑区",
        "table_ai.feedback.appended": "已将 AI 数据行追加到当前表格",
        "table_ai.feedback.undone": "已恢复之前的表格内容",
        "table_ai.feedback.localized_applied": "已将本地化表格应用到编辑区",

        "table_ai.error.empty_prompt": "请先输入需求描述、零散笔记或选择一个模板。",
        "table_ai.error.empty_table": "请先添加至少一列或一行表格数据后再进行本地化。",
        "table_ai.error.request_fmt": "AI 请求失败：%@",

        "table_ai.takeaway.banner_label": "附带结论块：",
        "table_ai.takeaway.clear_help": "移除附带结论块",
        "table_ai.takeaway.callout_prefix": "核心结论：",

        "table_ai.localizer.title": "多语表格本地化与双语表头工坊",
        "table_ai.localizer.subtitle": "精确翻译表头与文本单元格，严格锁定数字、货币、日期与编号零失真",
        "table_ai.localizer.target_lang": "目标语言",
        "table_ai.localizer.layout_label": "双语排版模式",
        "table_ai.layout.targetOnly": "纯目标语言",
        "table_ai.layout.targetOnly.desc": "将表头与文本内容完整翻译为目标语言。",
        "table_ai.layout.bilingualDualHeader": "双语表头",
        "table_ai.layout.bilingualDualHeader.desc": "表头采用「原文 / 译文」双语对照，正文单元格译为目标语言。",
        "table_ai.layout.bilingualDualCell": "双语单元格",
        "table_ai.layout.bilingualDualCell.desc": "文本单元格采用「原文 / 译文」对照，纯数字、货币与编号保持单值。",
        "table_ai.localizer.run": "开始本地化",
        "table_ai.localizer.running": "正在本地化…",
        "table_ai.localizer.source_pane": "原始表格",
        "table_ai.localizer.preview_pane": "本地化预览",
        "table_ai.localizer.takeaway_toggle": "插入时附带核心结论块",
        "table_ai.localizer.takeaway_placeholder": "可选：在表格下方附带 1–2 句总结性结论…",
        "table_ai.localizer.back_translation_label": "母语回译核对：",
        "table_ai.localizer.apply_grid": "应用到编辑区",
        "table_ai.localizer.insert_compose": "插入本地化表格",
        "table_ai.localizer.close": "取消",

        "table_ai.guard.title": "数值与实体完整性校验",
        "table_ai.guard.all_ok_fmt": "校验通过：%lld/%lld 项数字、货币、日期与编号 100% 原样保留",
        "table_ai.guard.zero_tokens": "校验通过：当前表格无高风险数值或实体令牌",
        "table_ai.guard.drift_fmt": "检测到偏差：%lld 个单元格丢失或改动了受保护数值/编号",
        "table_ai.guard.missing_tokens_fmt": "缺失项：%@",
        "table_ai.guard.header_loc": "表头",
        "table_ai.guard.row_col_fmt": "第%lld行·第%lld列",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: template, locale: Locale(identifier: localeId), arguments: args)
    }
}
