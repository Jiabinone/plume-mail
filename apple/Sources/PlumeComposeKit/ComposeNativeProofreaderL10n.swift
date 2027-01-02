import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization catalog for Compose AI Native-Fluency Proofreader Studio.
public enum ComposeNativeProofreaderL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar trigger
        "native_proof.toolbar.label": "Native Check",
        "native_proof.toolbar.help": "AI Native-Fluency Proofreader, L1-Interference & Honorifics Studio",
        "native_proof.toolbar.accessibility": "Open Native-Fluency Proofreader Studio",
        "native_proof.toolbar.badge_fmt": "%lld Note",
        "native_proof.toolbar.badge_plural_fmt": "%lld Notes",

        // Sheet header & status pills
        "native_proof.sheet.title": "Native-Fluency & Honorifics Studio",
        "native_proof.sheet.subtitle": "Spot L1 calques, grammar slips, false friends, and register drift with surgical bilingual explanations",
        "native_proof.sheet.done": "Done",
        "native_proof.badge.overall_fmt": "Fluency %lld/100",
        "native_proof.badge.live_local_fmt": "Local AI · %@",
        "native_proof.badge.live_cloud_fmt": "Cloud AI · %@",
        "native_proof.badge.demo": "Demo Studio",
        "native_proof.badge.local_scan": "Local Pre-Scan",
        "native_proof.badge.ai_off": "AI Off",
        "native_proof.badge.glossary_fmt": "%lld Glossary",

        // Controls
        "native_proof.control.l1_label": "Writer L1",
        "native_proof.control.register_label": "Target Register",
        "native_proof.action.run_ai": "Run AI Deep Proofread",
        "native_proof.action.re_run_ai": "Re-Run AI Proofread",
        "native_proof.action.proofreading": "Proofreading...",
        "native_proof.action.select_all": "Select All",
        "native_proof.action.critical_only": "Critical Only",
        "native_proof.action.clear": "Clear",
        "native_proof.action.load_sample": "Load Sample Draft",
        "native_proof.action.restore_original": "Restore Original",
        "native_proof.action.copy_corrected": "Copy Corrected Text",
        "native_proof.action.copied": "Copied",
        "native_proof.action.apply_selected_fmt": "Apply Selected Fixes (%lld)",
        "native_proof.action.apply_full": "Apply Full Native Rewrite",

        // Writer L1 backgrounds
        "native_proof.l1.auto": "Auto-Detect L1",
        "native_proof.l1.chinese": "Chinese (中文母语)",
        "native_proof.l1.japanese": "Japanese (日本語母語)",
        "native_proof.l1.english": "English (Native EN)",
        "native_proof.l1.german": "German (Deutsch)",
        "native_proof.l1.french": "French (Français)",
        "native_proof.l1.korean": "Korean (한국어)",

        // Target register profiles
        "native_proof.register.intl_business": "Intl Business (EN)",
        "native_proof.register.us_executive": "US Executive (EN-US)",
        "native_proof.register.uk_formal": "UK Formal (EN-GB)",
        "native_proof.register.japanese_keigo": "Japanese Keigo (敬語)",
        "native_proof.register.german_sie": "German Formal (Sie)",
        "native_proof.register.french_vous": "French Formal (Vous)",
        "native_proof.register.chinese_business": "Chinese Business (商务敬辞)",

        // Categories
        "native_proof.category.all": "All",
        "native_proof.category.l1_calque": "L1 Calques",
        "native_proof.category.grammar": "Grammar",
        "native_proof.category.honorific_register": "Honorifics & Register",
        "native_proof.category.false_friend": "False Friends",
        "native_proof.category.punctuation_flow": "Flow & Punctuation",

        // Severities
        "native_proof.severity.critical": "Critical",
        "native_proof.severity.moderate": "Moderate",
        "native_proof.severity.polish": "Polish",

        // Scorecard axes
        "native_proof.score.overall": "Overall Fluency",
        "native_proof.score.grammar": "Grammar Accuracy",
        "native_proof.score.idiomaticity": "Native Idiomaticity",
        "native_proof.score.honorifics": "Honorific & Register",
        "native_proof.score.flow": "Natural Flow",
        "native_proof.score.detected_lang_fmt": "Draft: %@",

        // Finding cards
        "native_proof.finding.include_fix": "Apply Fix",
        "native_proof.finding.source_ai": "AI Proofread",
        "native_proof.finding.source_local": "Local Scan",
        "native_proof.finding.original_label": "Original Span",
        "native_proof.finding.suggested_label": "Native Replacement",
        "native_proof.finding.why_label": "Why Native Speakers Notice This",

        // Live preview & fact guard
        "native_proof.preview.title": "Live Resulting Draft Preview",
        "native_proof.preview.subtitle": "Preview reflects checked fixes only; quoted history and signature stay untouched",
        "native_proof.preview.full_rewrite_tab": "AI Full Rewrite",
        "native_proof.preview.selective_tab": "Selected Fixes",
        "native_proof.fact_guard.safe": "Fact-Safe · All numbers, dates & URLs preserved",
        "native_proof.fact_guard.warn_fmt": "Check Numbers/Dates · Altered tokens: %@",

        // Banners, empty states & toasts
        "native_proof.banner.privacy_title": "Cloud AI Blocked by Local-Only Privacy Mode",
        "native_proof.banner.privacy_subtitle": "Using zero-latency local L1-interference scan. Switch to a local AI endpoint or adjust Privacy Settings for full neural proofreading.",
        "native_proof.banner.ai_disabled_title": "AI Assistant Is Disabled",
        "native_proof.banner.ai_disabled_subtitle": "Showing deterministic local scan. Enable AI in Settings for deep grammar, idiomaticity, and honorific proofreading.",
        "native_proof.banner.open_settings": "Open AI Settings",
        "native_proof.banner.empty_draft": "Your compose draft is empty. Write a draft or click Load Sample Draft to test native-fluency proofreading.",
        "native_proof.error.prefix_fmt": "AI proofreading failed: %@",
        "native_proof.empty.clean_title": "Sounds Natural & Idiomatic",
        "native_proof.empty.clean_desc": "No L1 calques or register slips flagged locally. Run AI Deep Proofread for subtle phrasing and cadence polish.",
        "native_proof.empty.category_title": "No findings in this category",
        "native_proof.empty.category_desc": "Switch back to All to inspect findings in other dimensions.",
        "native_proof.footer.demo_note": "Demo mode · Live AI proofreading available once configured in Settings",
        "native_proof.toast.applied_selected_fmt": "Applied %lld native-fluency fix(es) to draft",
        "native_proof.toast.applied_full": "Applied full native-fluency rewrite to draft",
        "native_proof.toast.restored": "Restored original draft before proofreading edits",
        "native_proof.toast.loaded_sample": "Loaded sample non-native draft for proofreading",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar trigger
        "native_proof.toolbar.label": "母语精校",
        "native_proof.toolbar.help": "写信母语干扰（中式/日式外语）、语法与敬语 AI 双语精校工作室",
        "native_proof.toolbar.accessibility": "打开 AI 双语母语精校工作室",
        "native_proof.toolbar.badge_fmt": "%lld 处可润色",
        "native_proof.toolbar.badge_plural_fmt": "%lld 处可润色",

        // Sheet header & status pills
        "native_proof.sheet.title": "母语干扰与敬语 AI 双语精校工作室",
        "native_proof.sheet.subtitle": "精准定位中式/日式外语直译、语法冠词疏漏、假朋友词与敬语混用，附中文原理解析",
        "native_proof.sheet.done": "完成",
        "native_proof.badge.overall_fmt": "地道度 %lld/100",
        "native_proof.badge.live_local_fmt": "本地 AI · %@",
        "native_proof.badge.live_cloud_fmt": "云端 AI · %@",
        "native_proof.badge.demo": "演示精校",
        "native_proof.badge.local_scan": "本地预检",
        "native_proof.badge.ai_off": "AI 未启用",
        "native_proof.badge.glossary_fmt": "%lld 条术语",

        // Controls
        "native_proof.control.l1_label": "写信人母语",
        "native_proof.control.register_label": "目标语域/敬语",
        "native_proof.action.run_ai": "AI 深度母语精校",
        "native_proof.action.re_run_ai": "重新 AI 精校",
        "native_proof.action.proofreading": "正在深度精校...",
        "native_proof.action.select_all": "全选",
        "native_proof.action.critical_only": "仅选关键项",
        "native_proof.action.clear": "清空",
        "native_proof.action.load_sample": "载入示例草稿",
        "native_proof.action.restore_original": "还原修改前原稿",
        "native_proof.action.copy_corrected": "复制精校后文本",
        "native_proof.action.copied": "已复制",
        "native_proof.action.apply_selected_fmt": "应用已选修复 (%lld)",
        "native_proof.action.apply_full": "一键应用完整地道版",

        // Writer L1 backgrounds
        "native_proof.l1.auto": "自动识别母语背景",
        "native_proof.l1.chinese": "中文母语（防中式英语）",
        "native_proof.l1.japanese": "日语母语（防日式英语/敬语）",
        "native_proof.l1.english": "英语母语（写多语外文）",
        "native_proof.l1.german": "德语母语（防德式直译）",
        "native_proof.l1.french": "法语母语（防法式假朋友）",
        "native_proof.l1.korean": "韩语母语（防韩式搭配）",

        // Target register profiles
        "native_proof.register.intl_business": "国际商务英语 (EN)",
        "native_proof.register.us_executive": "美式高管简练 (EN-US)",
        "native_proof.register.uk_formal": "英式正式礼貌 (EN-GB)",
        "native_proof.register.japanese_keigo": "日语商务敬语 (敬語)",
        "native_proof.register.german_sie": "德语正式敬称 (Sie)",
        "native_proof.register.french_vous": "法语正式敬称 (Vous)",
        "native_proof.register.chinese_business": "中文商务敬辞 (ZH)",

        // Categories
        "native_proof.category.all": "全部",
        "native_proof.category.l1_calque": "母语直译干扰",
        "native_proof.category.grammar": "语法与冠词",
        "native_proof.category.honorific_register": "敬语与语域一致",
        "native_proof.category.false_friend": "假朋友与搭配",
        "native_proof.category.punctuation_flow": "语流与标点",

        // Severities
        "native_proof.severity.critical": "关键",
        "native_proof.severity.moderate": "中等",
        "native_proof.severity.polish": "润色",

        // Scorecard axes
        "native_proof.score.overall": "综合地道度",
        "native_proof.score.grammar": "语法准确度",
        "native_proof.score.idiomaticity": "母语地道度",
        "native_proof.score.honorifics": "敬语与语域一致",
        "native_proof.score.flow": "行文自然流畅",
        "native_proof.score.detected_lang_fmt": "草稿语种：%@",

        // Finding cards
        "native_proof.finding.include_fix": "应用此项",
        "native_proof.finding.source_ai": "AI 精校",
        "native_proof.finding.source_local": "本地预检",
        "native_proof.finding.original_label": "原表述片段",
        "native_proof.finding.suggested_label": "地道母语替换",
        "native_proof.finding.why_label": "母语者为何会察觉不自然",

        // Live preview & fact guard
        "native_proof.preview.title": "精校结果实时预览",
        "native_proof.preview.subtitle": "仅修改你编写的正文部分；引用历史邮件与签名档保持原样不动",
        "native_proof.preview.full_rewrite_tab": "AI 完整地道改写",
        "native_proof.preview.selective_tab": "勾选片段合并预览",
        "native_proof.fact_guard.safe": "事实零漂移 · 所有数字、日期、金额与链接已完整保留",
        "native_proof.fact_guard.warn_fmt": "请核对数字/日期 · 变动标识：%@",

        // Banners, empty states & toasts
        "native_proof.banner.privacy_title": "仅本地写信隐私模式已拦截云端 AI",
        "native_proof.banner.privacy_subtitle": "当前使用零延迟本地母语干扰扫描；切换为本地模型或调整隐私设置后即可运行深度 AI 精校。",
        "native_proof.banner.ai_disabled_title": "AI 助手尚未开启",
        "native_proof.banner.ai_disabled_subtitle": "当前展示本地规则预检结果；在设置中启用 AI 后可深度精校冠词、时态、语气流畅度与敬语。",
        "native_proof.banner.open_settings": "打开 AI 设置",
        "native_proof.banner.empty_draft": "写信正文为空。请先输入草稿，或点击「载入示例草稿」体验双语精校工作室。",
        "native_proof.error.prefix_fmt": "AI 深度精校失败：%@",
        "native_proof.empty.clean_title": "表达自然地道",
        "native_proof.empty.clean_desc": "本地预检未发现明显母语直译或敬语混用。可点击「AI 深度母语精校」进一步润色细节语流。",
        "native_proof.empty.category_title": "该分类下暂无精校条目",
        "native_proof.empty.category_desc": "可切换回「全部」查看其余维度的精校建议。",
        "native_proof.footer.demo_note": "演示模式 · 在设置中配置 AI 即可对任意真实草稿深度精校",
        "native_proof.toast.applied_selected_fmt": "已将 %lld 处地道润色应用到写信正文",
        "native_proof.toast.applied_full": "已将 AI 完整地道改写应用到写信正文",
        "native_proof.toast.restored": "已一键还原到精校前的原始草稿",
        "native_proof.toast.loaded_sample": "已载入含典型母语干扰的示例草稿",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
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

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
