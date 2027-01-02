import Foundation

/// Self-contained English & Simplified Chinese localization table (100% key parity)
/// for the Email Table AI Bilingual Translator, Executive Analyst & Cross-Language Inquiry Studio.
public enum EmailTableAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Display Modes
        "table_ai.trigger.title": "AI Analyst",
        "table_ai.trigger.help": "Open AI Bilingual Translator, Executive Insights, Table Q&A, and Inquiry Studio",
        "table_ai.display_mode.original": "Original",
        "table_ai.display_mode.translated": "Translated",
        "table_ai.display_mode.bilingual": "Bilingual",

        // Drawer Header & Tabs
        "table_ai.drawer.title": "Table AI Analyst",
        "table_ai.drawer.tab.insights": "Insights",
        "table_ai.drawer.tab.bilingual": "Bilingual",
        "table_ai.drawer.tab.qa": "Q&A",
        "table_ai.drawer.badge_cached": "Cached",
        "table_ai.drawer.badge_demo": "Demo",
        "table_ai.drawer.badge_local": "Local",
        "table_ai.drawer.lang.help": "Choose target language for table translation and insights",
        "table_ai.drawer.refresh": "Refresh",
        "table_ai.drawer.refresh.help": "Re-run AI analysis and bypass cache",
        "table_ai.drawer.close": "Close AI Analyst drawer",

        // Severity
        "table_ai.severity.high": "High",
        "table_ai.severity.medium": "Medium",
        "table_ai.severity.low": "Low",

        // Insights Tab
        "table_ai.insights.loading": "Analyzing table structure, figures, and anomalies…",
        "table_ai.insights.empty_title": "AI Executive Analyst Ready",
        "table_ai.insights.empty_subtitle": "Generate a bilingual executive summary, clickable row takeaways, and pricing/spec anomaly radar.",
        "table_ai.insights.run": "Analyze Table",
        "table_ai.insights.summary_section": "Executive Brief",
        "table_ai.insights.next_step": "Recommended Action",
        "table_ai.insights.takeaways_section": "Key Takeaways",
        "table_ai.insights.anomalies_section": "Anomaly & Risk Radar",
        "table_ai.insights.no_anomalies": "No obvious pricing, unit, or missing-cell anomalies detected.",
        "table_ai.insights.row_badge": "Row %lld",
        "table_ai.insights.row_click_help": "Highlight Row %lld in the table grid",
        "table_ai.insights.select_for_inquiry": "Select for follow-up inquiry",
        "table_ai.insights.selected_count": "%lld selected",
        "table_ai.insights.clear_selection": "Clear",

        // Bilingual Tab
        "table_ai.bilingual.section_title": "Glossary-Aware Bilingual Table",
        "table_ai.bilingual.section_subtitle": "Translates headers & descriptive text while locking all numbers, currencies, percentages, and dates.",
        "table_ai.bilingual.display_label": "Grid Display Mode",
        "table_ai.bilingual.translate_now": "Translate Table",
        "table_ai.bilingual.retranslate": "Re-translate",
        "table_ai.bilingual.translating": "Translating text cells with Numeric Shield…",
        "table_ai.bilingual.shield_title": "Numeric Shield & Glossary",
        "table_ai.bilingual.stat_skipped": "%lld numeric cells locked",
        "table_ai.bilingual.stat_glossary": "%lld glossary terms",
        "table_ai.bilingual.stat_verified": "%lld text cells verified",
        "table_ai.bilingual.export_section": "Bilingual Exports",
        "table_ai.bilingual.copy_md": "Copy Bilingual Markdown",
        "table_ai.bilingual.export_csv": "Export Translated CSV",
        "table_ai.bilingual.not_translated_hint": "Run translation first to view Translated / Bilingual modes and export localized tables.",

        // Q&A Tab
        "table_ai.qa.starter_compare": "Compare options & best value",
        "table_ai.qa.starter_anomalies": "Spot hidden fees or missing cells",
        "table_ai.qa.starter_deadlines": "Summarize deadlines & owners",
        "table_ai.qa.empty_title": "Ask Anything About This Table",
        "table_ai.qa.empty_subtitle": "Ask in English or Chinese. Answers cite exact row numbers and values.",
        "table_ai.qa.placeholder": "Ask about pricing, tiers, outliers…",
        "table_ai.qa.send": "Ask",
        "table_ai.qa.thinking": "Checking table rows…",
        "table_ai.qa.clear": "Clear Q&A",

        // Drawer Footer CTA
        "table_ai.drawer.cta_inquiry": "Draft Cross-Language Inquiry",
        "table_ai.drawer.cta_inquiry_count": "Draft Inquiry (%lld items)",

        // AI Disabled & Feedback
        "table_ai.disabled.title": "AI Provider Not Enabled",
        "table_ai.disabled.subtitle": "Enable an AI provider in Settings → AI for live translation, Q&A, and cross-language drafting. Local stats & heuristic checks remain available.",
        "table_ai.disabled.open_settings": "Open AI Settings",
        "table_ai.feedback.translated": "Translated table to %@ (%lld numeric cells locked)",
        "table_ai.feedback.copied_bilingual_md": "Copied bilingual Markdown (%lld rows)",
        "table_ai.feedback.saved_translated_csv": "Saved translated CSV: %@",
        "table_ai.feedback.save_failed": "Export failed: %@",
        "table_ai.save_panel.translated_csv": "Export Translated Table as CSV",
        "table_ai.grid.row_select_help": "Click to toggle Row %lld for cross-language inquiry",

        // Inquiry Studio Sheet
        "table_ai.inquiry.title": "Cross-Language Inquiry Studio",
        "table_ai.inquiry.subtitle": "Turn flagged rows & anomalies into a fact-checked follow-up email with back-translation",
        "table_ai.inquiry.close": "Close",
        "table_ai.inquiry.context_section": "Referenced Anomalies & Rows (%lld)",
        "table_ai.inquiry.select_all_anomalies": "Flagged",
        "table_ai.inquiry.clear_items": "Clear",
        "table_ai.inquiry.no_context_hint": "Select at least one anomaly or table row below.",
        "table_ai.inquiry.rows_section": "Table Rows",
        "table_ai.inquiry.intent_section": "Inquiry Intent",
        "table_ai.inquiry.intent.clarify_pricing": "Clarify Pricing / Anomaly",
        "table_ai.inquiry.intent.request_revision": "Request Revision / Discount",
        "table_ai.inquiry.intent.confirm_approve": "Confirm & Approve",
        "table_ai.inquiry.intent.ask_missing_details": "Ask Missing Cell Details",
        "table_ai.inquiry.tone_section": "Tone",
        "table_ai.inquiry.tone.diplomatic": "Diplomatic",
        "table_ai.inquiry.tone.direct": "Direct",
        "table_ai.inquiry.tone.executive": "Executive",
        "table_ai.inquiry.lang_section": "Recipient Language",
        "table_ai.inquiry.lang_auto": "Auto (%@)",
        "table_ai.inquiry.note_label": "Optional Guidance",
        "table_ai.inquiry.note_placeholder": "e.g., Ask for 20% volume discount or itemized tax breakdown…",
        "table_ai.inquiry.generate": "Generate Inquiry Draft",
        "table_ai.inquiry.regenerate": "Regenerate Draft",
        "table_ai.inquiry.generating": "Drafting recipient email & back-translation…",
        "table_ai.inquiry.empty_title": "Ready to Draft Your Follow-Up",
        "table_ai.inquiry.empty_subtitle": "Pick the rows or anomalies to question, choose intent & tone, and generate a verified bilingual draft.",
        "table_ai.inquiry.subject_label": "Subject",
        "table_ai.inquiry.body_label": "Recipient Draft (%@)",
        "table_ai.inquiry.back_trans_title": "Back-Translation Verification (%@)",
        "table_ai.inquiry.fact_guard_title": "Cell & Numeric Fact Guard",
        "table_ai.inquiry.fact_guard_all_ok": "All %lld figures verified",
        "table_ai.inquiry.fact_guard_missing": "%lld figure(s) missing from draft",
        "table_ai.inquiry.fact_guard_none": "No numeric figures referenced",
        "table_ai.inquiry.copy_bilingual": "Copy Bilingual Draft",
        "table_ai.inquiry.copied": "Copied",
        "table_ai.inquiry.open_compose": "Open in Compose",
        "table_ai.inquiry.ai_disabled_banner": "Enable AI in Settings to draft live emails",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Display Modes
        "table_ai.trigger.title": "AI 表格分析",
        "table_ai.trigger.help": "展开 AI 双语翻译、财务/规格洞察、表格追问与跨语言回复工作室",
        "table_ai.display_mode.original": "原文",
        "table_ai.display_mode.translated": "译文",
        "table_ai.display_mode.bilingual": "双语",

        // Drawer Header & Tabs
        "table_ai.drawer.title": "表格 AI 分析师",
        "table_ai.drawer.tab.insights": "洞察",
        "table_ai.drawer.tab.bilingual": "双语",
        "table_ai.drawer.tab.qa": "追问",
        "table_ai.drawer.badge_cached": "已缓存",
        "table_ai.drawer.badge_demo": "演示",
        "table_ai.drawer.badge_local": "本地",
        "table_ai.drawer.lang.help": "选择表格翻译与分析的目标语言",
        "table_ai.drawer.refresh": "刷新",
        "table_ai.drawer.refresh.help": "忽略缓存重新执行 AI 分析",
        "table_ai.drawer.close": "收起 AI 分析抽屉",

        // Severity
        "table_ai.severity.high": "高风险",
        "table_ai.severity.medium": "需关注",
        "table_ai.severity.low": "提示",

        // Insights Tab
        "table_ai.insights.loading": "正在分析表格结构、核心数值与异常项…",
        "table_ai.insights.empty_title": "AI 表格洞察就绪",
        "table_ai.insights.empty_subtitle": "一键生成高管双语摘要、可点击定位行号的结论，以及价格/规格异常雷达。",
        "table_ai.insights.run": "分析当前表格",
        "table_ai.insights.summary_section": "核心摘要",
        "table_ai.insights.next_step": "建议下一步",
        "table_ai.insights.takeaways_section": "关键结论",
        "table_ai.insights.anomalies_section": "异常与风险雷达",
        "table_ai.insights.no_anomalies": "未发现明显价格跳变、单位不一致或空单元格异常。",
        "table_ai.insights.row_badge": "第 %lld 行",
        "table_ai.insights.row_click_help": "在左侧表格中高亮定位第 %lld 行",
        "table_ai.insights.select_for_inquiry": "勾选加入跨语言追问",
        "table_ai.insights.selected_count": "已选 %lld 项",
        "table_ai.insights.clear_selection": "清空",

        // Bilingual Tab
        "table_ai.bilingual.section_title": "术语表感知 · 双语对照翻译",
        "table_ai.bilingual.section_subtitle": "仅翻译表头与文本单元格，自动锁定所有数字、货币金额、百分比与日期不被篡改。",
        "table_ai.bilingual.display_label": "表格展示模式",
        "table_ai.bilingual.translate_now": "翻译表格",
        "table_ai.bilingual.retranslate": "重新翻译",
        "table_ai.bilingual.translating": "正在启用数值护盾批量翻译文本单元格…",
        "table_ai.bilingual.shield_title": "数值护盾与术语表",
        "table_ai.bilingual.stat_skipped": "锁定 %lld 个数值格",
        "table_ai.bilingual.stat_glossary": "命中 %lld 条术语",
        "table_ai.bilingual.stat_verified": "已校验 %lld 个文本格",
        "table_ai.bilingual.export_section": "双语导出",
        "table_ai.bilingual.copy_md": "复制双语 Markdown",
        "table_ai.bilingual.export_csv": "导出译文 CSV",
        "table_ai.bilingual.not_translated_hint": "请先翻译当前表格，即可切换译文/双语对照展示并导出译文表格。",

        // Q&A Tab
        "table_ai.qa.starter_compare": "对比各方案与最优性价比",
        "table_ai.qa.starter_anomalies": "排查隐藏费用或缺失项",
        "table_ai.qa.starter_deadlines": "汇总截止日期与负责人",
        "table_ai.qa.empty_title": "向当前表格自由提问",
        "table_ai.qa.empty_subtitle": "支持中英文自然语言追问，回答将精确引用行号与原表数值。",
        "table_ai.qa.placeholder": "输入关于价格、折扣、异常行的问题…",
        "table_ai.qa.send": "提问",
        "table_ai.qa.thinking": "正在核对表格数据…",
        "table_ai.qa.clear": "清空对话",

        // Drawer Footer CTA
        "table_ai.drawer.cta_inquiry": "起草跨语言追问邮件",
        "table_ai.drawer.cta_inquiry_count": "起草跨语言追问（%lld 项）",

        // AI Disabled & Feedback
        "table_ai.disabled.title": "尚未启用 AI 服务",
        "table_ai.disabled.subtitle": "前往「设置 → AI」开启模型后即可使用实时双语翻译、表格追问与跨语言回复；本地统计与启发式核查仍可直接使用。",
        "table_ai.disabled.open_settings": "打开 AI 设置",
        "table_ai.feedback.translated": "已翻译为%@（锁定 %lld 个数值单元格）",
        "table_ai.feedback.copied_bilingual_md": "已复制双语 Markdown（%lld 行）",
        "table_ai.feedback.saved_translated_csv": "已导出译文 CSV：%@",
        "table_ai.feedback.save_failed": "导出失败：%@",
        "table_ai.save_panel.translated_csv": "导出译文表格为 CSV",
        "table_ai.grid.row_select_help": "点击勾选/取消第 %lld 行作为追问依据",

        // Inquiry Studio Sheet
        "table_ai.inquiry.title": "跨语言追问与议价工作室",
        "table_ai.inquiry.subtitle": "基于已勾异常与表格行生成对方语言邮件，附带母语回译与单元格数值防漂移校验",
        "table_ai.inquiry.close": "关闭",
        "table_ai.inquiry.context_section": "引用的异常与行（%lld）",
        "table_ai.inquiry.select_all_anomalies": "选异常项",
        "table_ai.inquiry.clear_items": "清空",
        "table_ai.inquiry.no_context_hint": "请在下方至少勾选一条异常或数据行。",
        "table_ai.inquiry.rows_section": "数据行",
        "table_ai.inquiry.intent_section": "追问意图",
        "table_ai.inquiry.intent.clarify_pricing": "澄清价格 / 异常项",
        "table_ai.inquiry.intent.request_revision": "申请修改 / 争取折扣",
        "table_ai.inquiry.intent.confirm_approve": "确认并批准方案",
        "table_ai.inquiry.intent.ask_missing_details": "补充缺失单元格明细",
        "table_ai.inquiry.tone_section": "沟通语气",
        "table_ai.inquiry.tone.diplomatic": "委婉专业",
        "table_ai.inquiry.tone.direct": "直截了当",
        "table_ai.inquiry.tone.executive": "高管简明",
        "table_ai.inquiry.lang_section": "对方收件语言",
        "table_ai.inquiry.lang_auto": "自动识别（%@）",
        "table_ai.inquiry.note_label": "补充说明（可选）",
        "table_ai.inquiry.note_placeholder": "例如：希望争取 20% 阶梯折扣，或补充税费拆分说明…",
        "table_ai.inquiry.generate": "生成跨语言追问草稿",
        "table_ai.inquiry.regenerate": "重新生成草稿",
        "table_ai.inquiry.generating": "正在生成对方语言草稿与母语回译…",
        "table_ai.inquiry.empty_title": "准备生成跨语言追问邮件",
        "table_ai.inquiry.empty_subtitle": "勾选需要核实的行或异常项，选择意图与语气，一键生成带回译与数值校验的邮件草稿。",
        "table_ai.inquiry.subject_label": "邮件主题",
        "table_ai.inquiry.body_label": "发件正文（%@）",
        "table_ai.inquiry.back_trans_title": "母语回译核对（%@）",
        "table_ai.inquiry.fact_guard_title": "单元格数值防漂移校验",
        "table_ai.inquiry.fact_guard_all_ok": "已校验全部 %lld 项关键数值",
        "table_ai.inquiry.fact_guard_missing": "草稿缺失 %lld 项原表数值",
        "table_ai.inquiry.fact_guard_none": "当前所选行无待校验数值",
        "table_ai.inquiry.copy_bilingual": "复制双语草稿",
        "table_ai.inquiry.copied": "已复制",
        "table_ai.inquiry.open_compose": "在写信窗口打开",
        "table_ai.inquiry.ai_disabled_banner": "请在设置中启用 AI 以生成实时邮件草稿",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
