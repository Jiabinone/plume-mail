import Foundation
import PlumeModels

/// Bilingual English / Simplified Chinese localization table (`compose.slash.ai.*`)
/// for the `/ai` bilingual snippet expander, variable auto-filler, and studio sheet.
public enum ComposeSlashAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.slash.ai.drawer.title": "AI Bilingual Expander",
        "compose.slash.ai.drawer.badge": "/ai",
        "compose.slash.ai.drawer.target_fmt": "Target: %@",
        "compose.slash.ai.drawer.vars_fmt": "%lld vars",
        "compose.slash.ai.drawer.hint": "Type shorthand in your native language after /ai, or pick a quick intent:",
        "compose.slash.ai.drawer.intent_label": "Shorthand intent:",
        "compose.slash.ai.drawer.autofill_btn": "AI Auto-Fill",
        "compose.slash.ai.drawer.autofilling": "Filling…",
        "compose.slash.ai.drawer.open_studio": "Open Bilingual Expander",
        "compose.slash.ai.drawer.open_studio_help": "Expand /ai shorthand or template into target language with back-translation",
        "compose.slash.ai.drawer.dismiss": "Dismiss",

        "compose.slash.ai.action.bilingual": "AI Bilingual",
        "compose.slash.ai.action.bilingual_help": "Open AI Bilingual Snippet Expander & Back-Translation Studio",
        "compose.slash.ai.action.autofill": "AI Auto-Fill",
        "compose.slash.ai.action.autofill_help": "Auto-fill {{placeholders}} from recipients, subject, and reply context",

        "compose.slash.ai.tone.executive": "Executive",
        "compose.slash.ai.tone.warm": "Warm",
        "compose.slash.ai.tone.formal": "Formal",
        "compose.slash.ai.tone.concise": "Concise",

        "compose.slash.ai.lang.auto": "Auto (Detected)",

        "compose.slash.ai.insert.target_only": "Insert Target",
        "compose.slash.ai.insert.bilingual_stacked": "Insert Bilingual",

        "compose.slash.ai.source.freeform": "Free-Form /ai",
        "compose.slash.ai.source.template": "Saved Snippet",

        "compose.slash.ai.conf.high": "High",
        "compose.slash.ai.conf.medium": "Context",
        "compose.slash.ai.conf.inferred": "AI Inferred",

        "compose.slash.ai.sheet.title": "AI Bilingual Snippet & Auto-Fill Studio",
        "compose.slash.ai.sheet.subtitle": "Turn native /ai shorthand or saved snippets into glossary-locked drafts with back-translation.",
        "compose.slash.ai.sheet.done": "Done",
        "compose.slash.ai.sheet.generate": "Generate",
        "compose.slash.ai.sheet.generating": "Generating…",
        "compose.slash.ai.sheet.freeform_placeholder": "Describe what you want to say in your native language (e.g. politely reschedule to Thursday 3pm and confirm $12,500 quote)...",
        "compose.slash.ai.sheet.template_picker": "Snippet",
        "compose.slash.ai.sheet.template_empty": "No saved templates available yet.",
        "compose.slash.ai.sheet.vars_title": "Context Auto-Fill Variables",
        "compose.slash.ai.sheet.vars_none": "No {{placeholders}} in this snippet.",
        "compose.slash.ai.sheet.target_lang": "Target Language",
        "compose.slash.ai.sheet.resolved_fmt": "Auto -> %@",
        "compose.slash.ai.sheet.tone": "Tone",

        "compose.slash.ai.badge.glossary_locked_fmt": "Glossary Locked (%lld)",
        "compose.slash.ai.badge.glossary_none": "No Glossary Rules",
        "compose.slash.ai.badge.cached": "Cached",
        "compose.slash.ai.badge.live_local_fmt": "Local AI · %@",
        "compose.slash.ai.badge.live_cloud_fmt": "Cloud AI · %@",
        "compose.slash.ai.badge.demo": "Demo Studio",
        "compose.slash.ai.badge.offline_fallback": "Context Preview",

        "compose.slash.ai.banner.privacy_title": "Cloud AI Blocked by Compose Privacy Guard",
        "compose.slash.ai.banner.privacy_subtitle": "Local-Only mode is enabled. Switch to a local endpoint or disable the lock in Settings to use cloud AI.",
        "compose.slash.ai.banner.disabled_title": "AI Provider Not Enabled",
        "compose.slash.ai.banner.disabled_subtitle": "Enable an AI provider in Settings to expand live multilingual drafts; local context auto-fill still works.",
        "compose.slash.ai.banner.open_settings": "AI Settings",

        "compose.slash.ai.deck.target_title": "Target-Language Draft (Editable)",
        "compose.slash.ai.deck.back_title": "Native Back-Translation Verification",
        "compose.slash.ai.deck.back_refresh": "Verify",
        "compose.slash.ai.deck.back_loading": "Verifying meaning…",
        "compose.slash.ai.deck.back_same_lang": "Target matches your native locale; ready to review directly.",
        "compose.slash.ai.deck.char_fmt": "%lld chars",

        "compose.slash.ai.fact.verified_all": "Fact Guard: All facts preserved",
        "compose.slash.ai.fact.verified_count_fmt": "Fact Guard: %lld/%lld verified",
        "compose.slash.ai.fact.missing_fmt": "Fact Guard: Missing %@",
        "compose.slash.ai.fact.none": "Fact Guard: No numeric tokens",

        "compose.slash.ai.footer.copy": "Copy",
        "compose.slash.ai.footer.copied": "Copied",
        "compose.slash.ai.footer.hint": "Inserts cleanly above your signature block.",
        "compose.slash.ai.bilingual_ref_header": "--- Native Reference ---",
        "compose.slash.ai.error_fmt": "Expansion failed: %@",

        "compose.slash.ai.intent.reschedule.label": "Polite Reschedule",
        "compose.slash.ai.intent.reschedule.prompt": "Politely propose moving our meeting to Thursday at 3:00 PM and keep the $12,500 scope unchanged",
        "compose.slash.ai.intent.quote.label": "Confirm Quote",
        "compose.slash.ai.intent.quote.prompt": "Confirm the $12,500 proposal for INV-2027-0418 and share next onboarding steps",
        "compose.slash.ai.intent.followup.label": "Gentle Follow-up",
        "compose.slash.ai.intent.followup.prompt": "Follow up politely on our pending review and ask if any clarification is needed before Friday",
        "compose.slash.ai.intent.handoff.label": "Delivery Update",
        "compose.slash.ai.intent.handoff.prompt": "Share that QA sign-off is complete and confirm target release on 2027-01-15",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.slash.ai.drawer.title": "AI 双语片段速写",
        "compose.slash.ai.drawer.badge": "/ai",
        "compose.slash.ai.drawer.target_fmt": "目标语言：%@",
        "compose.slash.ai.drawer.vars_fmt": "%lld 个变量",
        "compose.slash.ai.drawer.hint": "在 /ai 后输入母语简写指令，或直接点选常用快捷意图：",
        "compose.slash.ai.drawer.intent_label": "速写意图：",
        "compose.slash.ai.drawer.autofill_btn": "AI 自动填参",
        "compose.slash.ai.drawer.autofilling": "填充中…",
        "compose.slash.ai.drawer.open_studio": "打开双语展开工作室",
        "compose.slash.ai.drawer.open_studio_help": "将 /ai 简写或模板展开为目标语言并附带母语回译核验",
        "compose.slash.ai.drawer.dismiss": "收起",

        "compose.slash.ai.action.bilingual": "AI 双语展开",
        "compose.slash.ai.action.bilingual_help": "打开 AI 双语片段展开与回译核验工作室",
        "compose.slash.ai.action.autofill": "AI 自动填参",
        "compose.slash.ai.action.autofill_help": "从收件人、主题与来信上下文中自动提取并填充 {{占位符}}",

        "compose.slash.ai.tone.executive": "高管商务",
        "compose.slash.ai.tone.warm": "温和亲切",
        "compose.slash.ai.tone.formal": "正式严谨",
        "compose.slash.ai.tone.concise": "精简直接",

        "compose.slash.ai.lang.auto": "自动识别",

        "compose.slash.ai.insert.target_only": "插入译文",
        "compose.slash.ai.insert.bilingual_stacked": "双语对照插入",

        "compose.slash.ai.source.freeform": "母语 /ai 速写",
        "compose.slash.ai.source.template": "已存短语模板",

        "compose.slash.ai.conf.high": "高置信",
        "compose.slash.ai.conf.medium": "上下文",
        "compose.slash.ai.conf.inferred": "AI 推断",

        "compose.slash.ai.sheet.title": "AI 双语片段与上下文自动填参工作室",
        "compose.slash.ai.sheet.subtitle": "将母语 /ai 简写或短语模板一键展开为术语锁定的外语邮件，并附带回译与事实核验。",
        "compose.slash.ai.sheet.done": "完成",
        "compose.slash.ai.sheet.generate": "生成预览",
        "compose.slash.ai.sheet.generating": "生成中…",
        "compose.slash.ai.sheet.freeform_placeholder": "用母语输入简写意图（例如：礼貌推迟到周四下午 3 点，并确认报价 $12,500 与范围不变）...",
        "compose.slash.ai.sheet.template_picker": "选择模板",
        "compose.slash.ai.sheet.template_empty": "暂无可用的短语模板。",
        "compose.slash.ai.sheet.vars_title": "上下文自动提取变量",
        "compose.slash.ai.sheet.vars_none": "当前模板不含 {{占位符}}。",
        "compose.slash.ai.sheet.target_lang": "目标语言",
        "compose.slash.ai.sheet.resolved_fmt": "自动 -> %@",
        "compose.slash.ai.sheet.tone": "语气风格",

        "compose.slash.ai.badge.glossary_locked_fmt": "术语已锁定 (%lld)",
        "compose.slash.ai.badge.glossary_none": "未启用术语词库",
        "compose.slash.ai.badge.cached": "命中缓存",
        "compose.slash.ai.badge.live_local_fmt": "本地 AI · %@",
        "compose.slash.ai.badge.live_cloud_fmt": "云端 AI · %@",
        "compose.slash.ai.badge.demo": "演示模式",
        "compose.slash.ai.badge.offline_fallback": "上下文预览",

        "compose.slash.ai.banner.privacy_title": "云端 AI 已被写信隐私开关拦截",
        "compose.slash.ai.banner.privacy_subtitle": "当前已开启「仅本地 AI」。请在设置中切换本地端点或关闭隐私限制后再调用云端模型。",
        "compose.slash.ai.banner.disabled_title": "尚未启用 AI 服务",
        "compose.slash.ai.banner.disabled_subtitle": "在设置中启用 AI 后可实时双语生成；本地上下文变量提取仍可正常使用。",
        "compose.slash.ai.banner.open_settings": "前往 AI 设置",

        "compose.slash.ai.deck.target_title": "目标语言输出（可编辑）",
        "compose.slash.ai.deck.back_title": "母语回译核验",
        "compose.slash.ai.deck.back_refresh": "重新回译",
        "compose.slash.ai.deck.back_loading": "正在回译核对语义…",
        "compose.slash.ai.deck.back_same_lang": "目标语言与当前界面母语一致，可直接审阅。",
        "compose.slash.ai.deck.char_fmt": "%lld 字",

        "compose.slash.ai.fact.verified_all": "事实守卫：关键事实全部保留",
        "compose.slash.ai.fact.verified_count_fmt": "事实守卫：%lld/%lld 已核验",
        "compose.slash.ai.fact.missing_fmt": "事实守卫：缺失 %@",
        "compose.slash.ai.fact.none": "事实守卫：无数字或编号",

        "compose.slash.ai.footer.copy": "复制",
        "compose.slash.ai.footer.copied": "已复制",
        "compose.slash.ai.footer.hint": "将精确插入到邮件签名上方。",
        "compose.slash.ai.bilingual_ref_header": "--- 母语对照参考 ---",
        "compose.slash.ai.error_fmt": "展开失败：%@",

        "compose.slash.ai.intent.reschedule.label": "礼貌改期",
        "compose.slash.ai.intent.reschedule.prompt": "礼貌推迟会议到周四下午 3 点，并确认 $12,500 报价与范围不变",
        "compose.slash.ai.intent.quote.label": "确认报价",
        "compose.slash.ai.intent.quote.prompt": "确认编号 INV-2027-0418 的 $12,500 报价方案并同步下一步上线安排",
        "compose.slash.ai.intent.followup.label": "跟进确认",
        "compose.slash.ai.intent.followup.prompt": "礼貌跟进方案评审进展，确认周五前是否需要补充说明",
        "compose.slash.ai.intent.handoff.label": "交付同步",
        "compose.slash.ai.intent.handoff.prompt": "同步提测验收已完成，确认于 2027-01-15 按计划发布",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
