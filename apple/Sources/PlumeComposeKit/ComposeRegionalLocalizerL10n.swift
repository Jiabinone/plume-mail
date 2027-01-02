import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization tables for the Compose Regional Localizer Studio.
public enum ComposeRegionalLocalizerL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.regional_localizer.menu.open": "Regional Locale & Convention Localizer…",

        "regional.sheet.title": "Regional Locale, Vocabulary & Convention Studio",
        "regional.sheet.subtitle": "Adapt regional terminology, spelling (ß/ss, -ize/-ise), currencies, and disambiguate dates safely.",
        "regional.sheet.close": "Close",
        "regional.sheet.source_label": "Detected Source",
        "regional.sheet.target_label": "Target Region",
        "regional.sheet.recommended_badge": "TLD Match",
        "regional.sheet.analyze": "Localize Draft",
        "regional.sheet.regenerate": "Re-Analyze",
        "regional.sheet.analyzing": "Localizing…",
        "regional.sheet.loading": "Scanning regional vocabulary, ambiguous dates, and business conventions…",
        "regional.sheet.elapsed_ms": "%lld ms",
        "regional.sheet.filter_all": "All (%lld)",
        "regional.sheet.select_all": "Enable All",
        "regional.sheet.deselect_all": "Clear All",
        "regional.sheet.adaptations_header": "Regional Adaptations (%lld/%lld active)",
        "regional.sheet.no_adaptations_filter": "No adaptations match the selected category filter.",
        "regional.sheet.no_adaptations_needed": "Your draft already aligns cleanly with %@ conventions.",

        "regional.family.chinese": "Chinese",
        "regional.family.english": "English",
        "regional.family.german": "German",
        "regional.family.spanish": "Spanish",
        "regional.family.french": "French",
        "regional.family.japanese": "Japanese",

        "regional.locale.zh-CN": "简体中文 · Mainland (zh-CN)",
        "regional.locale.zh-TW": "繁體中文 · Taiwan (zh-TW)",
        "regional.locale.zh-HK": "繁體中文 · Hong Kong (zh-HK)",
        "regional.locale.en-US": "English · United States (en-US)",
        "regional.locale.en-GB": "English · United Kingdom (en-GB)",
        "regional.locale.ja-JP": "日本語 · Japan (ja-JP)",
        "regional.locale.de-DE": "Deutsch · Germany (de-DE)",
        "regional.locale.de-CH": "Deutsch · Switzerland (de-CH)",
        "regional.locale.es-ES": "Español · Spain (es-ES)",
        "regional.locale.es-MX": "Español · Mexico / LATAM (es-MX)",
        "regional.locale.fr-FR": "Français · France (fr-FR)",
        "regional.locale.fr-CA": "Français · Québec / Canada (fr-CA)",

        "regional.category.vocabulary": "Vocabulary",
        "regional.category.date_time": "Dates & Time",
        "regional.category.currency_tax": "Currency & Tax",
        "regional.category.spelling": "Spelling",
        "regional.category.business_convention": "Conventions",
        "regional.category.units": "Units",

        "regional.badge.demo": "Demo Studio",
        "regional.badge.local_ai": "Local AI · %@",
        "regional.badge.cloud_ai": "Cloud AI · %@",
        "regional.badge.glossary_locked": "%lld Glossary Locked",

        "regional.banner.privacy_title": "Cloud AI blocked by Local-Only Privacy",
        "regional.banner.privacy_subtitle": "Running deterministic regional rules offline. Switch to a local model or adjust Settings → Privacy.",
        "regional.banner.disabled_title": "AI Engine Not Configured (Offline Rules Active)",
        "regional.banner.disabled_subtitle": "Curated regional lexicon and date rules are active. Enable AI in Settings → AI for deep idiomatic rewrites.",
        "regional.banner.open_settings": "AI Settings",
        "regional.banner.error_prefix": "Localization failed: %@",

        "regional.empty.title": "Write a Draft or Load a Regional Sample",
        "regional.empty.subtitle": "Enter a message in Compose or load a sample containing cross-border vocabulary, spelling, and ambiguous dates.",
        "regional.empty.load_demo": "Load Regional Sample",

        "regional.dates.title": "Ambiguous Numeric Date Risk Detected",
        "regional.dates.subtitle": "Numeric dates like MM/DD vs DD/MM cause cross-border scheduling errors. Unambiguous month-name rewrites are recommended.",
        "regional.dates.us_label": "US (MM/DD)",
        "regional.dates.intl_label": "Intl (DD/MM)",
        "regional.dates.rewrite_label": "Safe Rewrite",

        "regional.fact.clean": "Fact-Guard: All %lld numbers & glossary terms preserved",
        "regional.fact.clean_zero": "Fact-Guard: Clean (no figures altered)",
        "regional.fact.warning_fmt": "Fact-Guard: Verify %lld altered token(s)",
        "regional.fact.missing_fmt": "Missing tokens: %@",

        "regional.preview.title": "Localized Draft Preview",
        "regional.preview.subject_label": "Subject",
        "regional.preview.body_label": "Body",
        "regional.preview.apply_body": "Apply Body to Draft",
        "regional.preview.apply_all": "Apply Subject & Body",
        "regional.preview.copy": "Copy Localized",
        "regional.preview.copied": "Copied",

        "regional.conventions.date_prefix": "Date",
        "regional.conventions.tax_prefix": "Currency/Tax",

        "regional.footer.signature_note": "Trailing email signature stays preserved untouched.",
        "regional.toast.applied_body": "Applied %@ body localization",
        "regional.toast.applied_all": "Applied %@ subject & body localization",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.regional_localizer.menu.open": "地区用词、拼写与商务惯例本地化…",

        "regional.sheet.title": "写信 AI 地区用词、拼写与商务惯例本地化工作室",
        "regional.sheet.subtitle": "精准适配陆港台术语、英美拼写、德瑞 ß/ss、货币税制，并消除跨区数字日期歧义。",
        "regional.sheet.close": "关闭",
        "regional.sheet.source_label": "识别源地区",
        "regional.sheet.target_label": "目标地区",
        "regional.sheet.recommended_badge": "域名推荐",
        "regional.sheet.analyze": "本地化分析",
        "regional.sheet.regenerate": "重新分析",
        "regional.sheet.analyzing": "本地化中…",
        "regional.sheet.loading": "正在扫描地区词汇、歧义日期与商务惯例…",
        "regional.sheet.elapsed_ms": "%lld ms",
        "regional.sheet.filter_all": "全部 (%lld)",
        "regional.sheet.select_all": "全部启用",
        "regional.sheet.deselect_all": "全部取消",
        "regional.sheet.adaptations_header": "逐项地区适配清单（已启用 %lld/%lld）",
        "regional.sheet.no_adaptations_filter": "当前筛选分类下暂无适配项。",
        "regional.sheet.no_adaptations_needed": "当前草稿已符合「%@」的用词与商务惯例。",

        "regional.family.chinese": "中文",
        "regional.family.english": "英语",
        "regional.family.german": "德语",
        "regional.family.spanish": "西班牙语",
        "regional.family.french": "法语",
        "regional.family.japanese": "日语",

        "regional.locale.zh-CN": "简体中文 · 中国大陆 (zh-CN)",
        "regional.locale.zh-TW": "繁体中文 · 中国台湾 (zh-TW)",
        "regional.locale.zh-HK": "繁体中文 · 中国香港 (zh-HK)",
        "regional.locale.en-US": "英语 · 美国 (en-US)",
        "regional.locale.en-GB": "英语 · 英国 (en-GB)",
        "regional.locale.ja-JP": "日语 · 日本 (ja-JP)",
        "regional.locale.de-DE": "德语 · 德国 (de-DE)",
        "regional.locale.de-CH": "德语 · 瑞士 (de-CH)",
        "regional.locale.es-ES": "西班牙语 · 西班牙 (es-ES)",
        "regional.locale.es-MX": "西班牙语 · 墨西哥/拉美 (es-MX)",
        "regional.locale.fr-FR": "法语 · 法国 (fr-FR)",
        "regional.locale.fr-CA": "法语 · 加拿大魁北克 (fr-CA)",

        "regional.category.vocabulary": "地区词汇",
        "regional.category.date_time": "日期与时间",
        "regional.category.currency_tax": "货币与税制",
        "regional.category.spelling": "地区拼写",
        "regional.category.business_convention": "商务惯例",
        "regional.category.units": "度量单位",

        "regional.badge.demo": "演示工作室",
        "regional.badge.local_ai": "本地 AI · %@",
        "regional.badge.cloud_ai": "云端 AI · %@",
        "regional.badge.glossary_locked": "锁定 %lld 条术语",

        "regional.banner.privacy_title": "仅本地隐私策略已拦截云端 AI",
        "regional.banner.privacy_subtitle": "当前使用离线确定性地区词库与日期规则；可在「设置 → 隐私」或「设置 → AI」切换本地模型。",
        "regional.banner.disabled_title": "未配置 AI 引擎（离线词库引擎已就绪）",
        "regional.banner.disabled_subtitle": "内置地区词汇对照与日期消歧已生效；在「设置 → AI」启用模型可获得全句地道润色。",
        "regional.banner.open_settings": "AI 设置",
        "regional.banner.error_prefix": "本地化失败：%@",

        "regional.empty.title": "撰写草稿或加载跨区本地化示例",
        "regional.empty.subtitle": "在写信窗口输入正文，或直接加载包含跨区用词、拼写差异与歧义日期的演示草稿。",
        "regional.empty.load_demo": "加载地区示例草稿",

        "regional.dates.title": "检测到跨区数字日期歧义风险",
        "regional.dates.subtitle": "如 03/04/2027 在美式 (月/日) 与英欧 (日/月) 中含义相反，建议改写为无歧义月份表达。",
        "regional.dates.us_label": "美式 (月/日)",
        "regional.dates.intl_label": "国际 (日/月)",
        "regional.dates.rewrite_label": "安全改写",

        "regional.fact.clean": "事实守卫：全部 %lld 项数字与锁定术语完整保留",
        "regional.fact.clean_zero": "事实守卫：完整（未改动关键数字）",
        "regional.fact.warning_fmt": "事实守卫：请核对 %lld 项变动内容",
        "regional.fact.missing_fmt": "待核对项：%@",

        "regional.preview.title": "本地化草稿实时预览",
        "regional.preview.subject_label": "主题",
        "regional.preview.body_label": "正文",
        "regional.preview.apply_body": "仅应用正文",
        "regional.preview.apply_all": "应用主题与正文",
        "regional.preview.copy": "复制结果",
        "regional.preview.copied": "已复制",

        "regional.conventions.date_prefix": "日期格式",
        "regional.conventions.tax_prefix": "货币/税制",

        "regional.footer.signature_note": "邮件末尾签名档已安全隔离，应用时不会覆盖。",
        "regional.toast.applied_body": "已应用「%@」正文地区本地化",
        "regional.toast.applied_all": "已应用「%@」主题与正文地区本地化",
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
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
