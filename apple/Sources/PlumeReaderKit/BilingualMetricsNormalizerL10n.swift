import Foundation

/// 100%-symmetric EN / zh-Hans localization dictionary for the Reader AI Bilingual Metrics,
/// Currency, Date & Timezone Normalizer Studio.
package enum BilingualMetricsNormalizerL10n: Sendable {
    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        // Capsule Trigger
        "metrics.trigger.help": "Metrics, Currency, Date & Timezone Normalizer Studio",
        "metrics.trigger.help_alert": "Metrics & Timezone Normalizer — ambiguities or translation drift detected",

        // Studio Sheet Header
        "metrics.sheet.title": "Metrics, Currency & Timezone Normalizer",
        "metrics.sheet.subtitle": "Disambiguate regional dates, timezones, fiscal terms, units & translation drift",
        "metrics.sheet.close": "Close Normalizer Studio",
        "metrics.sheet.sender_locale": "Sender Locale: %@",
        "metrics.sheet.local_tz": "Local TZ: %@",
        "metrics.sheet.run_ai": "Run Deep AI Audit",
        "metrics.sheet.reanalyze": "Re-analyze with AI",
        "metrics.sheet.running_ai": "Auditing…",
        "metrics.sheet.refresh_local": "Re-scan Locally",
        "metrics.sheet.load_demo": "Preview Demo",

        // Mode & Banners
        "metrics.mode.local": "Local Scan",
        "metrics.mode.ai": "AI Verified",
        "metrics.mode.demo": "Demo Sample",
        "metrics.banner.ai_disabled": "AI is off — showing deterministic local extraction & conversions. Enable AI in Settings for contextual date disambiguation & bilingual confirmation prose.",
        "metrics.banner.open_settings": "AI Settings",
        "metrics.banner.demo": "Showing cross-border demo data. Open any real email with AI enabled to run live contextual normalization.",
        "metrics.banner.fx_disclaimer": "Currency figures reflect stated values and contextual notes only — never live binding FX quotes.",
        "metrics.error.empty_email": "This email contains no readable body text to normalize.",
        "metrics.error.ai_failed": "AI audit failed (%@). Showing deterministic local scan.",

        // KPI Strip
        "metrics.kpi.facts": "Extracted Facts",
        "metrics.kpi.ambiguity": "Ambiguity Alerts",
        "metrics.kpi.drift": "Drift Findings",
        "metrics.kpi.drift_clean": "Verified",
        "metrics.kpi.mode": "Audit Engine",

        // Categories
        "metrics.category.all": "All",
        "metrics.category.date_timezone": "Dates & Timezones",
        "metrics.category.money_fiscal": "Money & Fiscal",
        "metrics.category.unit_quantity": "Units & Quantities",
        "metrics.category.translation_drift": "Translation Drift",

        // Severity & Origin
        "metrics.severity.verified": "Verified",
        "metrics.severity.warning": "Ambiguous",
        "metrics.severity.critical": "Drift Risk",
        "metrics.origin.local": "Local Regex",
        "metrics.origin.ai": "AI Audit",
        "metrics.origin.demo": "Demo",

        // Cards
        "metrics.card.original": "Original",
        "metrics.card.normalized": "Normalized Local",
        "metrics.card.ambiguous_tag": "Needs Verification",
        "metrics.card.copy_item": "Copy normalized value",
        "metrics.card.copied_toast": "Copied normalized fact: %@",
        "metrics.drift.section_title": "Translation Fidelity & Drift Audit",
        "metrics.drift.original_token": "Source Token",
        "metrics.drift.translated_token": "Translated Token",
        "metrics.drift.suggested_fix": "Suggested Fix",
        "metrics.drift.copy_fix": "Copy Fix",
        "metrics.drift.copied_fix_toast": "Copied suggested fix to clipboard",
        "metrics.drift.empty_active": "No numeric, currency, or date drift detected against the active translation.",
        "metrics.drift.no_translation": "Translate this email first to cross-check numbers, currencies, and dates for translation drift.",

        // Confirmation Composer
        "metrics.confirm.title": "Bilingual Confirmation Reply Snippet",
        "metrics.confirm.subtitle": "Confirm exact normalized dates, local/remote times, and amounts before replying",
        "metrics.confirm.target_pane": "Recipient / Bilingual Counterpart",
        "metrics.confirm.native_pane": "Your Reference Language",
        "metrics.confirm.copy_bilingual": "Copy Bilingual",
        "metrics.confirm.copy_target": "Copy Target Only",
        "metrics.confirm.open_reply": "Open Reply in Compose",
        "metrics.confirm.copied_bilingual_toast": "Copied bilingual confirmation snippet",
        "metrics.confirm.copied_target_toast": "Copied recipient-language confirmation",

        // Empty States
        "metrics.empty.all": "No dates, timezones, currencies, or units were detected in this message.",
        "metrics.empty.category": "No items matched this filter category.",
    ]

    private static let zhHans: [String: String] = [
        // Capsule Trigger
        "metrics.trigger.help": "跨语种数字、币种、日期与时区换算核验工作室",
        "metrics.trigger.help_alert": "数字与时区核验工作室 — 检测到格式歧义或译文数值漂移",

        // Studio Sheet Header
        "metrics.sheet.title": "跨语种数字、币种与时区核验工作室",
        "metrics.sheet.subtitle": "消除地区日期歧义、自动换算本地时区、校验财税条款与译文数值保真度",
        "metrics.sheet.close": "关闭核验工作室",
        "metrics.sheet.sender_locale": "发件人惯例：%@",
        "metrics.sheet.local_tz": "本地时区：%@",
        "metrics.sheet.run_ai": "运行 AI 深度核验",
        "metrics.sheet.reanalyze": "AI 重新核验",
        "metrics.sheet.running_ai": "正在核验…",
        "metrics.sheet.refresh_local": "重新本地扫描",
        "metrics.sheet.load_demo": "查看演示样例",

        // Mode & Banners
        "metrics.mode.local": "本地预扫描",
        "metrics.mode.ai": "AI 已核验",
        "metrics.mode.demo": "演示样例",
        "metrics.banner.ai_disabled": "AI 当前未开启 — 正在展示确定性本地提取与换算。前往设置开启 AI 后可进行上下文消歧与双语确认片段生成。",
        "metrics.banner.open_settings": "AI 设置",
        "metrics.banner.demo": "当前展示跨境邮件演示数据。在开启 AI 的真实邮件中打开即可执行实时上下文核验。",
        "metrics.banner.fx_disclaimer": "币种标注仅展示原文面额与上下文换算说明，不构成实时外汇成交报价。",
        "metrics.error.empty_email": "该邮件暂无可供提取核验的正文文本。",
        "metrics.error.ai_failed": "AI 深度核验失败（%@），已回退为本地扫描结果。",

        // KPI Strip
        "metrics.kpi.facts": "提取要素",
        "metrics.kpi.ambiguity": "歧义提醒",
        "metrics.kpi.drift": "译文漂移",
        "metrics.kpi.drift_clean": "已核对一致",
        "metrics.kpi.mode": "核验引擎",

        // Categories
        "metrics.category.all": "全部",
        "metrics.category.date_timezone": "日期与时区",
        "metrics.category.money_fiscal": "币种与财税",
        "metrics.category.unit_quantity": "单位与数量",
        "metrics.category.translation_drift": "译文漂移",

        // Severity & Origin
        "metrics.severity.verified": "已核实",
        "metrics.severity.warning": "存在歧义",
        "metrics.severity.critical": "漂移风险",
        "metrics.origin.local": "本地规则",
        "metrics.origin.ai": "AI 核验",
        "metrics.origin.demo": "演示",

        // Cards
        "metrics.card.original": "原文片段",
        "metrics.card.normalized": "本地标准值",
        "metrics.card.ambiguous_tag": "需重点确认",
        "metrics.card.copy_item": "复制标准值",
        "metrics.card.copied_toast": "已复制核验结果：%@",
        "metrics.drift.section_title": "译文数值与日期保真度审计",
        "metrics.drift.original_token": "原文数值/条款",
        "metrics.drift.translated_token": "译文呈现",
        "metrics.drift.suggested_fix": "建议修正",
        "metrics.drift.copy_fix": "复制修正",
        "metrics.drift.copied_fix_toast": "已复制建议修正文本",
        "metrics.drift.empty_active": "当前译文中的数字、币种与日期与原文核对一致，未发现漂移。",
        "metrics.drift.no_translation": "请先翻译此邮件，系统将自动交叉比对原文与译文的数值、币种和日期。",

        // Confirmation Composer
        "metrics.confirm.title": "双语确认回复片段",
        "metrics.confirm.subtitle": "回复前一键核对并附带标准化日期、本地/对方时区与金额，杜绝跨国误解",
        "metrics.confirm.target_pane": "对方语言版本",
        "metrics.confirm.native_pane": "己方对照参考",
        "metrics.confirm.copy_bilingual": "复制双语片段",
        "metrics.confirm.copy_target": "仅复制对方语言",
        "metrics.confirm.open_reply": "带入回复草稿",
        "metrics.confirm.copied_bilingual_toast": "已复制双语确认片段",
        "metrics.confirm.copied_target_toast": "已复制对方语言确认片段",

        // Empty States
        "metrics.empty.all": "当前邮件中未检测到日期、时区、币种或度量单位。",
        "metrics.empty.category": "当前筛选分类下暂无核验项。",
    ]
}
