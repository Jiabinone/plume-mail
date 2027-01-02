import Foundation
import PlumeModels

/// Self-contained EN / ZH-Hans localization dictionary for the
/// Compose Multi-Recipient Dual-Language & Split-Audience AI Studio.
public enum ComposeDualLanguageAudienceL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar button
        "dual_lang.toolbar.label": "Dual-Lang",
        "dual_lang.toolbar.help": "Multi-Recipient Dual-Language & Split-Audience AI Studio",
        "dual_lang.toolbar.accessibility": "Open Dual-Language Audience Studio",
        "dual_lang.toolbar.badge_fmt": "%lld Lang",

        // Sheet header & badges
        "dual_lang.sheet.title": "Dual-Language Audience Studio",
        "dual_lang.sheet.subtitle": "Synthesize culturally calibrated bilingual emails & split copies with cross-language fact parity",
        "dual_lang.sheet.done": "Done",
        "dual_lang.badge.live_local_fmt": "Local AI · %@",
        "dual_lang.badge.live_cloud_fmt": "Cloud AI · %@",
        "dual_lang.badge.demo": "Demo Mode",
        "dual_lang.badge.ai_off": "AI Disabled",
        "dual_lang.badge.glossary_locked_fmt": "%lld Terms Locked",
        "dual_lang.badge.glossary_none": "No Glossary Locks",

        // Audience strip
        "dual_lang.audience.heading": "Detected Audience",
        "dual_lang.audience.mixed_badge_fmt": "Mixed Audience · %lld Languages",
        "dual_lang.audience.single_badge": "Single Language Audience",
        "dual_lang.audience.empty": "Add recipients in To / Cc / Bcc to auto-detect languages, or load a preset scenario.",
        "dual_lang.audience.preset_menu": "Load Scenario",
        "dual_lang.audience.reason.kana": "Japanese Kana",
        "dual_lang.audience.reason.hangul": "Korean Hangul",
        "dual_lang.audience.reason.cjk": "CJK Script",
        "dual_lang.audience.reason.cctld_fmt": "Domain %@",
        "dual_lang.audience.reason.name_hint": "Name Pattern",
        "dual_lang.audience.reason.default": "Default Locale",

        // Controls
        "dual_lang.controls.primary": "Primary Language",
        "dual_lang.controls.secondary": "Secondary Language",
        "dual_lang.controls.tertiary": "Third Language (Optional)",
        "dual_lang.controls.tertiary_none": "None",
        "dual_lang.controls.layout": "Email Layout",
        "dual_lang.controls.tone": "Honorifics & Tone",
        "dual_lang.controls.use_glossary": "Lock %lld glossary terms",
        "dual_lang.controls.generate": "Generate Dual-Language",
        "dual_lang.controls.regenerating": "Synthesizing...",

        // Layout options
        "dual_lang.layout.stacked_bilingual.title": "Stacked Dual",
        "dual_lang.layout.stacked_bilingual.subtitle": "Full body per language with clear section dividers",
        "dual_lang.layout.executive_summary_dual.title": "Summary + Dual",
        "dual_lang.layout.executive_summary_dual.subtitle": "Top bilingual executive summary followed by full sections",
        "dual_lang.layout.split_per_audience.title": "Split Copies",
        "dual_lang.layout.split_per_audience.subtitle": "Independent audience-ready copies with native honorifics",

        // Tone options
        "dual_lang.tone.executive.title": "Executive Formal",
        "dual_lang.tone.executive.subtitle": "Crisp, authoritative, and boardroom-ready",
        "dual_lang.tone.warm_business.title": "Warm Business",
        "dual_lang.tone.warm_business.subtitle": "Collaborative, approachable, and courteous",
        "dual_lang.tone.formal_honorific.title": "Native Honorifics",
        "dual_lang.tone.formal_honorific.subtitle": "Applies local Keigo (様), Sie/Vous, and business敬辞",

        // Tabs
        "dual_lang.tab.combined": "Combined Email Preview",
        "dual_lang.tab.per_language": "Per-Language Cards & Etiquette",
        "dual_lang.tab.fact_parity": "Fact-Parity Audit",

        // Fact-parity guard
        "dual_lang.fact.pass_fmt": "Fact-Parity Passed · %lld numbers, dates, amounts & URLs verified",
        "dual_lang.fact.pass_empty": "Fact-Parity Passed · No drift detected across generated sections",
        "dual_lang.fact.warn_fmt": "Fact-Parity Alert · %lld item(s) missing or drifted across %lld checked",
        "dual_lang.fact.missing_in_fmt": "Missing in: %@",
        "dual_lang.fact.explanation_fmt": "%@ from source draft was not matched verbatim in %@",
        "dual_lang.fact.kind.number": "Number",
        "dual_lang.fact.kind.currency": "Currency",
        "dual_lang.fact.kind.date": "Date / Time",
        "dual_lang.fact.kind.percentage": "Percentage",
        "dual_lang.fact.kind.url": "URL",
        "dual_lang.fact.empty_title": "No Cross-Language Discrepancies Found",
        "dual_lang.fact.empty_desc_fmt": "Checked %lld factual tokens (numbers, currencies, dates, percentages, URLs) across all generated language sections.",

        // Preview & Per-language actions
        "dual_lang.preview.dual_subject": "Dual Subject",
        "dual_lang.preview.exec_summary": "Executive Summary",
        "dual_lang.preview.salutation": "Salutation",
        "dual_lang.preview.etiquette_note": "Etiquette Calibration",
        "dual_lang.preview.cultural_checks": "Cultural Checks",
        "dual_lang.preview.copy_section": "Copy Version",
        "dual_lang.preview.replace_with_section": "Use This Version in Draft",
        "dual_lang.preview.copied_badge": "Copied",

        // Empty & Error states
        "dual_lang.empty.title": "Ready to Synthesize Multi-Language Email",
        "dual_lang.empty.desc": "Write a draft (or load a sample scenario above), choose your audience languages and honorific tone, then click Generate Dual-Language.",
        "dual_lang.banner.privacy_blocked": "Cloud AI requests are blocked by Privacy Settings (Local-Only Compose Translation is enabled). Switch to a local endpoint or disable Local-Only to call live AI.",
        "dual_lang.banner.ai_disabled": "AI Assistant is currently disabled in Settings. Enable AI to synthesize live responses, or use Demo Mode.",
        "dual_lang.banner.empty_draft": "Please enter an email subject or body (or load a sample scenario) before generating.",
        "dual_lang.error.prefix_fmt": "Synthesis failed: %@",

        // Footer
        "dual_lang.footer.apply_subject": "Also update Subject with Dual Subject",
        "dual_lang.footer.copy_combined": "Copy Combined",
        "dual_lang.footer.apply_draft": "Apply to Draft",
        "dual_lang.footer.demo_badge_note": "Deterministic demo preview · Configure AI in Settings for live synthesis",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar button
        "dual_lang.toolbar.label": "双语受众",
        "dual_lang.toolbar.help": "写信多语种受众双语合成、文化敬语适配与事实守卫工作室",
        "dual_lang.toolbar.accessibility": "打开多语种受众双语合成工作室",
        "dual_lang.toolbar.badge_fmt": "%lld 语",

        // Sheet header & badges
        "dual_lang.sheet.title": "多语种受众双语合成工作室",
        "dual_lang.sheet.subtitle": "自动探测混语种收件人，生成文化敬语得体的双语邮件与跨语种事实一致核验",
        "dual_lang.sheet.done": "完成",
        "dual_lang.badge.live_local_fmt": "本地 AI · %@",
        "dual_lang.badge.live_cloud_fmt": "云端 AI · %@",
        "dual_lang.badge.demo": "演示模式",
        "dual_lang.badge.ai_off": "AI 未启用",
        "dual_lang.badge.glossary_locked_fmt": "已锁定 %lld 条术语",
        "dual_lang.badge.glossary_none": "未锁定术语表",

        // Audience strip
        "dual_lang.audience.heading": "探测到的受众语种",
        "dual_lang.audience.mixed_badge_fmt": "混语种受众 · %lld 种语言",
        "dual_lang.audience.single_badge": "单一语种受众",
        "dual_lang.audience.empty": "在收件人 / 抄送 / 密送填入联系人即可自动识别语种，或直接载入跨国演示场景。",
        "dual_lang.audience.preset_menu": "载入演示场景",
        "dual_lang.audience.reason.kana": "日文假名",
        "dual_lang.audience.reason.hangul": "韩文谚文",
        "dual_lang.audience.reason.cjk": "汉字字符",
        "dual_lang.audience.reason.cctld_fmt": "域名 %@",
        "dual_lang.audience.reason.name_hint": "姓名特征",
        "dual_lang.audience.reason.default": "默认语种",

        // Controls
        "dual_lang.controls.primary": "主语种",
        "dual_lang.controls.secondary": "副语种",
        "dual_lang.controls.tertiary": "第三语种（可选）",
        "dual_lang.controls.tertiary_none": "无",
        "dual_lang.controls.layout": "邮件排版版式",
        "dual_lang.controls.tone": "敬语与语气",
        "dual_lang.controls.use_glossary": "锁定 %lld 条术语词库",
        "dual_lang.controls.generate": "AI 生成双语合成",
        "dual_lang.controls.regenerating": "正在合成...",

        // Layout options
        "dual_lang.layout.stacked_bilingual.title": "上下双语对照",
        "dual_lang.layout.stacked_bilingual.subtitle": "附带清晰语种锚点与分隔线的完整多语种正文",
        "dual_lang.layout.executive_summary_dual.title": "摘要 + 双语正文",
        "dual_lang.layout.executive_summary_dual.subtitle": "顶部呈现双语高层摘要，下方接各语种完整正文",
        "dual_lang.layout.split_per_audience.title": "分语种独立副本",
        "dual_lang.layout.split_per_audience.subtitle": "面向各语种受众拆信分送，保留本土敬语称呼",

        // Tone options
        "dual_lang.tone.executive.title": "高管商务正式",
        "dual_lang.tone.executive.subtitle": "克制干练、结构清晰，适合客户与高层通报",
        "dual_lang.tone.warm_business.title": "友好协作商务",
        "dual_lang.tone.warm_business.subtitle": "亲和得体、顺畅自然，适合跨国团队日常协作",
        "dual_lang.tone.formal_honorific.title": "本土敬语礼仪",
        "dual_lang.tone.formal_honorific.subtitle": "自动启用日语丁寧語(様)、德语Sie、法语Vous与中文敬辞",

        // Tabs
        "dual_lang.tab.combined": "合并双语预览",
        "dual_lang.tab.per_language": "按语种分栏核验",
        "dual_lang.tab.fact_parity": "事实一致性审计",

        // Fact-parity guard
        "dual_lang.fact.pass_fmt": "事实守卫通过 · 已核验 %lld 项数字、金额、日期与链接完全一致",
        "dual_lang.fact.pass_empty": "事实守卫通过 · 各语种版本未发现数值或链接偏差",
        "dual_lang.fact.warn_fmt": "事实守卫告警 · 共核验 %lld 项，发现 %lld 项存在跨语种遗漏或偏差",
        "dual_lang.fact.missing_in_fmt": "缺失语种：%@",
        "dual_lang.fact.explanation_fmt": "源草稿中的「%@」未能在 %@ 版本中原样匹配",
        "dual_lang.fact.kind.number": "数字",
        "dual_lang.fact.kind.currency": "金额币种",
        "dual_lang.fact.kind.date": "日期时间",
        "dual_lang.fact.kind.percentage": "百分比",
        "dual_lang.fact.kind.url": "链接 URL",
        "dual_lang.fact.empty_title": "未发现跨语种事实偏差",
        "dual_lang.fact.empty_desc_fmt": "已逐项比对源草稿与各生成语种正文中的 %lld 处关键数字、金额、日期、百分比与 URL。",

        // Preview & Per-language actions
        "dual_lang.preview.dual_subject": "双语主题",
        "dual_lang.preview.exec_summary": "高层双语摘要",
        "dual_lang.preview.salutation": "称呼与敬语",
        "dual_lang.preview.etiquette_note": "礼仪校准说明",
        "dual_lang.preview.cultural_checks": "文化核查清单",
        "dual_lang.preview.copy_section": "复制此语种版本",
        "dual_lang.preview.replace_with_section": "单独填入草稿正文",
        "dual_lang.preview.copied_badge": "已复制",

        // Empty & Error states
        "dual_lang.empty.title": "准备合成多语种受众邮件",
        "dual_lang.empty.desc": "填写草稿正文（或点击上方载入跨国演示场景），选定主/副语种与敬语礼仪后点击「AI 生成双语合成」。",
        "dual_lang.banner.privacy_blocked": "隐私设置已开启「仅本地写信翻译」，已阻止云端 AI 请求。请切换至本地模型端点或关闭该隐私限制。",
        "dual_lang.banner.ai_disabled": "设置中的 AI 助手尚未启用。请先开启 AI 或在演示模式下体验合成结果。",
        "dual_lang.banner.empty_draft": "请先输入邮件主题或正文（或点击载入演示场景），再执行双语合成。",
        "dual_lang.error.prefix_fmt": "双语合成失败：%@",

        // Footer
        "dual_lang.footer.apply_subject": "同时更新邮件主题为双语主题",
        "dual_lang.footer.copy_combined": "复制合并全文",
        "dual_lang.footer.apply_draft": "应用到草稿",
        "dual_lang.footer.demo_badge_note": "演示模式确定性示例 · 启用 AI 后将调用真实 Responses API",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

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
