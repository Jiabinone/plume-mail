import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Multilingual Mail Merge Localization & Cultural Verification Studio.
public enum MailMergeAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Entry & Main Sheet Controls
        "merge_ai.toolbar.button": "AI Multilingual",
        "merge_ai.toolbar.button_count_fmt": "AI Multilingual · %lld",
        "merge_ai.toolbar.help": "Open AI Multilingual Localization & Verification Studio",
        "merge_ai.toggle.active": "Multilingual On",
        "merge_ai.toggle.paused": "Multilingual Off",
        "merge_ai.toggle.help": "Toggle per-recipient localized template rendering and dispatch",
        "merge_ai.source.load_multilingual_demo": "Multilingual Demo",
        "merge_ai.source.load_multilingual_demo_help": "Load 4-language international demo list (EN, ZH, JA, DE) and template",

        // Studio Header & Badges
        "merge_ai.studio.title": "AI Multilingual Localization Studio",
        "merge_ai.studio.subtitle": "Localize mail merge templates per recipient language with {{placeholder}} integrity audit & back-translation",
        "merge_ai.studio.close": "Done",
        "merge_ai.studio.live_badge": "Live AI",
        "merge_ai.studio.demo_badge": "Demo Mode",
        "merge_ai.studio.glossary_fmt": "Glossary: %lld",
        "merge_ai.studio.apply_enable": "Apply & Enable Multilingual Merge",
        "merge_ai.studio.enable_toggle": "Use localized variants per recipient",
        "merge_ai.studio.ready_summary_fmt": "%lld / %lld target languages ready",

        // Top Controls
        "merge_ai.tone.label": "Cultural Tone",
        "merge_ai.tone.executive": "Executive",
        "merge_ai.tone.warm": "Warm",
        "merge_ai.tone.concise": "Concise",
        "merge_ai.tone.formal": "Formal",
        "merge_ai.source_lang_fmt": "Source: %@",
        "merge_ai.localize_all": "Localize All Languages",
        "merge_ai.localizing_all": "Localizing…",
        "merge_ai.relocalize": "Auto-Repair / Re-Localize",

        // Cultural Notes
        "merge_ai.culture.en": "Crisp international English with clear value framing and direct next steps.",
        "merge_ai.culture.zh-Hans": "Natural Simplified Chinese business register with respectful opening and clear action items.",
        "merge_ai.culture.ja": "Polite Japanese Keigo (敬語) phrasing with thoughtful business cushioning and courteous closing.",
        "merge_ai.culture.ko": "Formal Korean honorifics (존댓말) balancing respect with collaborative warmth.",
        "merge_ai.culture.de": "Professional German Sie-form register with structured clarity and reliable commitments.",
        "merge_ai.culture.fr": "Courteous French vous-form phrasing balancing diplomacy with executive clarity.",
        "merge_ai.culture.es": "Warm yet professional Spanish usted register suited for cross-border client communication.",

        // Language Rail & Statuses
        "merge_ai.rail.languages_title": "Batch Languages",
        "merge_ai.rail.recipients_count_fmt": "%lld",
        "merge_ai.rail.empty": "Load recipients in Mail Merge first to detect target languages.",
        "merge_ai.status.source": "Source",
        "merge_ai.status.ready": "Ready",
        "merge_ai.status.cached": "Cached",
        "merge_ai.status.warning": "Placeholder Warning",
        "merge_ai.status.generating": "Generating",
        "merge_ai.status.pending": "Pending",
        "merge_ai.status.failed": "Failed",

        // Inspector & Editor Workspace
        "merge_ai.inspector.source_title": "Source Language Template",
        "merge_ai.inspector.source_desc": "Recipients assigned to %@ receive your original Compose subject and body directly without AI translation.",
        "merge_ai.inspector.select_first_target": "Inspect First Target Language",
        "merge_ai.inspector.generate_this": "Localize to %@",
        "merge_ai.inspector.not_generated_title": "Variant not localized yet",
        "merge_ai.inspector.not_generated_subtitle": "Click Localize to generate a culturally adapted %@ template while preserving every {{placeholder}}.",
        "merge_ai.inspector.localized_editor": "Localized Template (Editable)",
        "merge_ai.inspector.subject_label": "Subject",
        "merge_ai.inspector.body_label": "Body",
        "merge_ai.inspector.back_translation": "Back-Translation Verification",
        "merge_ai.inspector.back_translation_lang_fmt": "Verified in %@",
        "merge_ai.inspector.back_translation_refresh": "Refresh Back-Translation",
        "merge_ai.inspector.back_translation_auto_refresh": "Auto-refresh",
        "merge_ai.inspector.back_translation_auto_refresh_help": "Automatically refresh back-translation 1.2s after you pause editing",
        "merge_ai.inspector.back_translation_stale": "Edited · Stale",
        "merge_ai.inspector.back_translation_stale_hint": "Template edited since last back-translation",
        "merge_ai.inspector.back_translation_empty": "Edit or localize the template to inspect its back-translation.",
        "merge_ai.inspector.glossary_applied_fmt": "%lld glossary term(s) active",

        // Placeholder Integrity Audit
        "merge_ai.audit.none": "No {{placeholders}} in source template",
        "merge_ai.audit.valid_fmt": "Placeholder Guard: %lld/%lld {{tokens}} preserved 100%",
        "merge_ai.audit.missing_fmt": "Missing {{placeholders}}: %@",
        "merge_ai.audit.unexpected_fmt": "Unexpected {{placeholders}}: %@",

        // Per-Recipient Language Overrides
        "merge_ai.overrides.title": "Recipient Language Overrides",
        "merge_ai.overrides.auto": "Auto",
        "merge_ai.overrides.empty": "No recipients loaded.",

        // AI Disabled & Errors
        "merge_ai.disabled.title": "AI Assistant is not enabled yet",
        "merge_ai.disabled.subtitle": "Enable an OpenAI-compatible provider in Settings → AI to run live multilingual mail merge localization and back-translation.",
        "merge_ai.disabled.open_settings": "Open AI Settings",
        "merge_ai.error.empty_draft": "Add a subject or body in Compose before localizing.",
        "merge_ai.error.request_fmt": "Localization failed: %@",
        "merge_ai.preview.lang_badge_fmt": "%@ · %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry & Main Sheet Controls
        "merge_ai.toolbar.button": "AI 多语种",
        "merge_ai.toolbar.button_count_fmt": "AI 多语种 · %lld",
        "merge_ai.toolbar.help": "打开 AI 多语种群发本地化与占位符核验工作室",
        "merge_ai.toggle.active": "多语种已开启",
        "merge_ai.toggle.paused": "多语种已暂停",
        "merge_ai.toggle.help": "切换按收件人语种渲染与发送本地化邮件",
        "merge_ai.source.load_multilingual_demo": "多语种演示",
        "merge_ai.source.load_multilingual_demo_help": "加载 4 国语言国际演示名单（英/中/日/德）与示例模板",

        // Studio Header & Badges
        "merge_ai.studio.title": "AI 多语种群发本地化工作室",
        "merge_ai.studio.subtitle": "按收件人语种自动本地化邮件模板，提供 {{占位符}} 100% 保真核验与回译校验",
        "merge_ai.studio.close": "完成",
        "merge_ai.studio.live_badge": "实时 AI",
        "merge_ai.studio.demo_badge": "演示模式",
        "merge_ai.studio.glossary_fmt": "术语表：%lld 条",
        "merge_ai.studio.apply_enable": "应用并开启多语种群发",
        "merge_ai.studio.enable_toggle": "按收件人语种发送本地化变体",
        "merge_ai.studio.ready_summary_fmt": "已就绪 %lld / %lld 个目标语种",

        // Top Controls
        "merge_ai.tone.label": "跨文化语气",
        "merge_ai.tone.executive": "高管汇报",
        "merge_ai.tone.warm": "温暖亲和",
        "merge_ai.tone.concise": "精炼直达",
        "merge_ai.tone.formal": "正式商务",
        "merge_ai.source_lang_fmt": "源语言：%@",
        "merge_ai.localize_all": "一键本地化全部语种",
        "merge_ai.localizing_all": "正在本地化…",
        "merge_ai.relocalize": "自动修复 / 重新生成",

        // Cultural Notes
        "merge_ai.culture.en": "地道国际商务英语，表达利落、重点明确且下一步清晰。",
        "merge_ai.culture.zh-Hans": "符合简体中文商务沟通习惯，开场得体、重点突出且行动项明确。",
        "merge_ai.culture.ja": "标准日语商务敬语（敬語），注重委婉缓冲与礼貌落款。",
        "merge_ai.culture.ko": "得体韩语商务敬语（존댓말），兼顾礼节分寸与合作诚意。",
        "merge_ai.culture.de": "严谨德语 Sie 敬称商务风格，条理清晰、时间节点明确。",
        "merge_ai.culture.fr": "优雅法语 vous 敬称外交辞令，兼顾礼貌与核心诉求。",
        "merge_ai.culture.es": "亲切而专业的西班牙语 usted 商务表达，适合跨国客户协同。",

        // Language Rail & Statuses
        "merge_ai.rail.languages_title": "本批语种分布",
        "merge_ai.rail.recipients_count_fmt": "%lld",
        "merge_ai.rail.empty": "请先在群发工坊导入或加载收件人列表以识别目标语种。",
        "merge_ai.status.source": "源语言",
        "merge_ai.status.ready": "已就绪",
        "merge_ai.status.cached": "已缓存",
        "merge_ai.status.warning": "占位符告警",
        "merge_ai.status.generating": "生成中",
        "merge_ai.status.pending": "待生成",
        "merge_ai.status.failed": "失败",

        // Inspector & Editor Workspace
        "merge_ai.inspector.source_title": "源语言模板",
        "merge_ai.inspector.source_desc": "语种为「%@」的收件人将直接发送你在写信窗编写的原始主题与正文，无需额外翻译。",
        "merge_ai.inspector.select_first_target": "查看首个目标语种",
        "merge_ai.inspector.generate_this": "本地化为 %@",
        "merge_ai.inspector.not_generated_title": "尚未生成该语种变体",
        "merge_ai.inspector.not_generated_subtitle": "点击生成即可按跨文化商务习惯本地化为 %@，同时 100% 保留所有 {{占位符}}。",
        "merge_ai.inspector.localized_editor": "本地化模板（可微调编辑）",
        "merge_ai.inspector.subject_label": "主题",
        "merge_ai.inspector.body_label": "正文",
        "merge_ai.inspector.back_translation": "回译语义核验",
        "merge_ai.inspector.back_translation_lang_fmt": "已回译为 %@",
        "merge_ai.inspector.back_translation_refresh": "刷新回译校验",
        "merge_ai.inspector.back_translation_auto_refresh": "自动刷新",
        "merge_ai.inspector.back_translation_auto_refresh_help": "停止编辑 1.2 秒后自动刷新回译语义核验",
        "merge_ai.inspector.back_translation_stale": "已修改 · 待核验",
        "merge_ai.inspector.back_translation_stale_hint": "内容已手动微调，建议刷新回译核验语义",
        "merge_ai.inspector.back_translation_empty": "生成或编辑本地化内容后，此处将显示回译语义供发前核对。",
        "merge_ai.inspector.glossary_applied_fmt": "已注入 %lld 条术语规则",

        // Placeholder Integrity Audit
        "merge_ai.audit.none": "源模板不含 {{占位符}}",
        "merge_ai.audit.valid_fmt": "占位符保真核验：%lld/%lld 个 {{变量}} 100% 完整保留",
        "merge_ai.audit.missing_fmt": "缺失占位符：%@",
        "merge_ai.audit.unexpected_fmt": "异常新增占位符：%@",

        // Per-Recipient Language Overrides
        "merge_ai.overrides.title": "逐人语种覆写",
        "merge_ai.overrides.auto": "自动识别",
        "merge_ai.overrides.empty": "暂无收件人。",

        // AI Disabled & Errors
        "merge_ai.disabled.title": "尚未启用 AI 助手",
        "merge_ai.disabled.subtitle": "请在「设置 → AI 助手」启用兼容 OpenAI 的模型服务，即可运行实时多语种群发本地化与回译校验。",
        "merge_ai.disabled.open_settings": "打开 AI 设置",
        "merge_ai.error.empty_draft": "请先在写信窗填写邮件主题或正文，再进行多语种本地化。",
        "merge_ai.error.request_fmt": "本地化请求失败：%@",
        "merge_ai.preview.lang_badge_fmt": "%@ · %@",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let pattern = string(key, localeCode: resolved)
        return String(format: pattern, locale: Locale(identifier: resolved), arguments: args)
    }
}
