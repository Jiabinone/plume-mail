import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Multilingual Reply Templates & Playbook Lab Studio.
public enum ReplyTemplateAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Studio Entry Points
        "studio.ai_lab_button": "AI Lab",
        "strip.title": "AI Multilingual Playbook",
        "strip.generate": "Generate with AI",
        "strip.clone_lang": "Clone to Language…",
        "strip.rewrite_tone": "Rewrite Tone…",

        // Lab Header & Badges
        "ai_lab.title": "AI Multilingual Templates Lab",
        "ai_lab.subtitle": "Generate /slash templates, clone localized variants with {{variable}} protection, and calibrate tone.",
        "ai_lab.done": "Close",
        "ai_lab.live_badge": "Live AI",
        "ai_lab.demo_badge": "Demo Mode",
        "ai_lab.cached_badge": "Cached",

        // Modes
        "ai_lab.mode.generate": "Generate from Brief",
        "ai_lab.mode.translate_variant": "Multilingual Variant",
        "ai_lab.mode.rewrite_tone": "Rewrite Tone",

        // Tones
        "ai_lab.tone.concise": "Concise",
        "ai_lab.tone.diplomatic": "Diplomatic",
        "ai_lab.tone.executive": "Executive",
        "ai_lab.tone.warm": "Warm",
        "ai_lab.tone.support": "Support",

        // Cultural Register Notes
        "ai_lab.culture.zh": "Natural Chinese business register with clear action items and courteous closing.",
        "ai_lab.culture.en": "Crisp international English with direct structure and clear next steps.",
        "ai_lab.culture.ja": "Polite Keigo (敬語) business phrasing with thoughtful seasonal/context cushioning.",
        "ai_lab.culture.ko": "Formal Korean honorifics (존댓말) with respectful opening and collaborative close.",
        "ai_lab.culture.de": "Professional Sie-form register with structured clarity and reliable commitments.",
        "ai_lab.culture.fr": "Courteous vous-form phrasing balancing diplomacy with clear executive takeaways.",
        "ai_lab.culture.es": "Warm yet professional usted/equipo register suited for cross-border collaboration.",

        // Quick Scenario Presets
        "ai_lab.preset.pushback": "Vendor price pushback",
        "ai_lab.preset.pushback.prompt": "Polite vendor pricing pushback asking for a 15% volume discount and revised quote before deadline",
        "ai_lab.preset.timezone": "Cross-timezone meeting",
        "ai_lab.preset.timezone.prompt": "Confirm a cross-timezone product sync meeting with agenda alignment and calendar details",
        "ai_lab.preset.apology": "Customer issue & ETA",
        "ai_lab.preset.apology.prompt": "Empathetic apology for a customer-reported service issue with root-cause reassurance and next-update ETA",
        "ai_lab.preset.partner": "Warm partnership intro",
        "ai_lab.preset.partner.prompt": "Warm partnership introduction proposing a brief discovery call and sharing project context",

        // Generate Mode
        "ai_lab.generate.brief_label": "Communication Scenario Brief",
        "ai_lab.generate.brief_placeholder": "Describe the reply scenario in any language (e.g. polite deadline extension, invoice follow-up)…",
        "ai_lab.generate.presets_label": "Quick Scenarios",
        "ai_lab.generate.language_label": "Target Language",
        "ai_lab.generate.tone_label": "Tone",
        "ai_lab.generate.include_vars": "Include {{variables}}",
        "ai_lab.generate.run": "Generate Template",
        "ai_lab.generate.running": "Generating…",
        "ai_lab.generate.result_title": "Generated Template Preview",
        "ai_lab.generate.variables_label": "Detected Variables",
        "ai_lab.generate.load_editor": "Load into Editor",
        "ai_lab.generate.save_new": "Save as New Template",

        // Multilingual Variant Mode
        "ai_lab.variant.source_label": "Source Template",
        "ai_lab.variant.empty_source": "Type a template title and body in the Studio editor (or pick a template) before cloning.",
        "ai_lab.variant.target_label": "Target Language",
        "ai_lab.variant.culture_label": "Localization Register",
        "ai_lab.variant.run": "Clone & Verify Variables",
        "ai_lab.variant.running": "Localizing…",
        "ai_lab.variant.original_col": "Original",
        "ai_lab.variant.localized_col": "Localized Variant",
        "ai_lab.variant.shortcut_label": "Variant /Shortcut",
        "ai_lab.variant.tag_label": "Language Tag",
        "ai_lab.variant.replace_draft": "Replace Current Draft",
        "ai_lab.variant.save_new": "Save as Linked Variant",

        // Rewrite Tone Mode
        "ai_lab.rewrite.tone_label": "Target Communication Register",
        "ai_lab.rewrite.empty_source": "Write a template body in the Studio editor first so AI can calibrate its tone.",
        "ai_lab.rewrite.run": "Rewrite Draft",
        "ai_lab.rewrite.running": "Rewriting…",
        "ai_lab.rewrite.before_col": "Before",
        "ai_lab.rewrite.after_col": "After (%@)",
        "ai_lab.rewrite.delta_chars": "%+lld chars",
        "ai_lab.rewrite.apply": "Apply to Editor",

        // Variable Integrity Badges
        "ai_lab.audit.preserved_all": "Variable Guard: %lld/%lld {{tokens}} preserved 100%",
        "ai_lab.audit.missing": "Variable Guard: %lld missing (%@)",
        "ai_lab.audit.no_vars": "No {{variables}} in source draft",

        // AI Disabled & Error States
        "ai_lab.disabled.title": "AI Assistant is not enabled yet",
        "ai_lab.disabled.subtitle": "Enable an OpenAI-compatible provider in Settings → AI to run live multilingual generation and tone calibration.",
        "ai_lab.disabled.open_settings": "Open AI Settings",
        "ai_lab.error.prefix": "AI request failed: %@",

        // Studio Status Toasts
        "studio.ai_status.loaded_generated": "Loaded AI draft \"%@\" into editor.",
        "studio.ai_status.saved_generated": "Saved AI-generated template \"%@\".",
        "studio.ai_status.saved_variant": "Saved localized variant \"%@\" (/%@).",
        "studio.ai_status.replaced_variant": "Replaced current draft with localized %@ variant.",
        "studio.ai_status.applied_rewrite": "Applied %@ rewrite to draft body.",
    ]

    public static let zhHansTable: [String: String] = [
        // Studio Entry Points
        "studio.ai_lab_button": "AI 实验室",
        "strip.title": "AI 多语种模板工坊",
        "strip.generate": "AI 生成模板",
        "strip.clone_lang": "克隆为其他语种…",
        "strip.rewrite_tone": "语气润色改写…",

        // Lab Header & Badges
        "ai_lab.title": "AI 多语种模板与变量保真实验室",
        "ai_lab.subtitle": "自然语言生成 /斜杠模板、{{变量}} 隔离保护跨语种克隆与多维语气校准。",
        "ai_lab.done": "关闭",
        "ai_lab.live_badge": "实时 AI",
        "ai_lab.demo_badge": "演示模式",
        "ai_lab.cached_badge": "已缓存",

        // Modes
        "ai_lab.mode.generate": "场景生成模板",
        "ai_lab.mode.translate_variant": "多语种变体克隆",
        "ai_lab.mode.rewrite_tone": "语气与篇幅改写",

        // Tones
        "ai_lab.tone.concise": "精炼直达",
        "ai_lab.tone.diplomatic": "委婉得体",
        "ai_lab.tone.executive": "高管汇报",
        "ai_lab.tone.warm": "温暖亲和",
        "ai_lab.tone.support": "客服支持",

        // Cultural Register Notes
        "ai_lab.culture.zh": "符合中文商务沟通习惯，重点突出、落款礼貌、行动项清晰。",
        "ai_lab.culture.en": "地道国际商务英语，结构利落、表达直接且明确下一步。",
        "ai_lab.culture.ja": "标准日语商务敬语（敬語），兼顾缓冲措辞与礼貌收尾。",
        "ai_lab.culture.ko": "得体韩语商务敬语（존댓말），开场尊重且强调协作共赢。",
        "ai_lab.culture.de": "严谨德语 Sie 敬称商务风格，条理清晰、承诺明确。",
        "ai_lab.culture.fr": "优雅法语 vous 敬称外交辞令，兼顾分寸感与核心诉求。",
        "ai_lab.culture.es": "亲切而专业的西语商务表达，适合跨时区团队协同。",

        // Quick Scenario Presets
        "ai_lab.preset.pushback": "供应商报价议价",
        "ai_lab.preset.pushback.prompt": "礼貌向供应商提出价格议价，基于长期合作请求 15% 批量折扣并在截止日期前更新报价单",
        "ai_lab.preset.timezone": "跨时区会议确认",
        "ai_lab.preset.timezone.prompt": "确认跨时区产品同步会议时间，核对议程重点并请对方确认参会信息",
        "ai_lab.preset.apology": "客诉致歉与 ETA",
        "ai_lab.preset.apology.prompt": "就客户反馈的服务异常诚恳致歉，说明排查进展与预计修复时间（ETA）",
        "ai_lab.preset.partner": "商务合作破冰",
        "ai_lab.preset.partner.prompt": "温暖得体地发起合作破冰邮件，介绍项目背景并邀约简短线上沟通",

        // Generate Mode
        "ai_lab.generate.brief_label": "沟通场景描述",
        "ai_lab.generate.brief_placeholder": "用任意语言描述回复场景（例如：礼貌延期申请、发票付款提醒）…",
        "ai_lab.generate.presets_label": "高频场景一键填入",
        "ai_lab.generate.language_label": "目标语种",
        "ai_lab.generate.tone_label": "沟通语气",
        "ai_lab.generate.include_vars": "自动嵌入 {{变量}} 占位符",
        "ai_lab.generate.run": "生成结构化模板",
        "ai_lab.generate.running": "正在生成…",
        "ai_lab.generate.result_title": "生成结果预览",
        "ai_lab.generate.variables_label": "识别变量",
        "ai_lab.generate.load_editor": "载入编辑器",
        "ai_lab.generate.save_new": "保存为新模板",

        // Multilingual Variant Mode
        "ai_lab.variant.source_label": "源模板上下文",
        "ai_lab.variant.empty_source": "请先在右侧编辑器输入模板标题与正文（或选择一个已有模板）后再克隆语种变体。",
        "ai_lab.variant.target_label": "目标语种",
        "ai_lab.variant.culture_label": "本地化语境说明",
        "ai_lab.variant.run": "克隆并校验变量",
        "ai_lab.variant.running": "正在本地化…",
        "ai_lab.variant.original_col": "原模板",
        "ai_lab.variant.localized_col": "多语种变体",
        "ai_lab.variant.shortcut_label": "推荐 /指令",
        "ai_lab.variant.tag_label": "语种标签",
        "ai_lab.variant.replace_draft": "替换当前草稿",
        "ai_lab.variant.save_new": "另存为关联变体",

        // Rewrite Tone Mode
        "ai_lab.rewrite.tone_label": "目标沟通风格",
        "ai_lab.rewrite.empty_source": "请先在编辑器中输入模板正文，再进行语气改写。",
        "ai_lab.rewrite.run": "一键改写草稿",
        "ai_lab.rewrite.running": "正在改写…",
        "ai_lab.rewrite.before_col": "改写前",
        "ai_lab.rewrite.after_col": "改写后（%@）",
        "ai_lab.rewrite.delta_chars": "%+lld 字符",
        "ai_lab.rewrite.apply": "应用到编辑器",

        // Variable Integrity Badges
        "ai_lab.audit.preserved_all": "变量保真守卫：%lld/%lld 个 {{变量}} 100% 完整保留",
        "ai_lab.audit.missing": "变量保真警告：缺失 %lld 个（%@）",
        "ai_lab.audit.no_vars": "源草稿中不含 {{变量}} 占位符",

        // AI Disabled & Error States
        "ai_lab.disabled.title": "尚未启用 AI 助手",
        "ai_lab.disabled.subtitle": "请在「设置 → AI 助手」启用兼容 OpenAI 的模型接口，即可进行实时多语种模板生成与语气校准。",
        "ai_lab.disabled.open_settings": "打开 AI 设置",
        "ai_lab.error.prefix": "AI 请求失败：%@",

        // Studio Status Toasts
        "studio.ai_status.loaded_generated": "已将 AI 草稿「%@」载入编辑器。",
        "studio.ai_status.saved_generated": "已保存 AI 生成的新模板「%@」。",
        "studio.ai_status.saved_variant": "已另存为多语种变体「%@」（/%@）。",
        "studio.ai_status.replaced_variant": "已用 %@ 本地化变体替换当前草稿。",
        "studio.ai_status.applied_rewrite": "已将「%@」风格改写结果应用到模板正文。",
    ]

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
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
