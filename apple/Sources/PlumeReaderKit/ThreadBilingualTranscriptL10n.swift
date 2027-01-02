import Foundation

/// Symmetric EN and ZH-Hans localization table for the Thread Bilingual Transcript
/// & Multi-Language Unifier Studio.
public enum ThreadBilingualTranscriptL10n {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        "transcript.trigger.help": "Thread Bilingual Transcript & Multi-Language Unifier Studio",
        "transcript.trigger.help_multilingual": "Unify Multi-Language Thread (%lld language switches detected)",
        "transcript.menu.open": "Unify Thread Bilingual Transcript…",

        "transcript.sheet.title": "Thread Bilingual Transcript & Unifier",
        "transcript.sheet.subtitle": "Unify mixed-language replies into one glossary-locked bilingual transcript and convergence brief.",
        "transcript.sheet.close": "Done",

        "transcript.badge.ai": "AI Unified",
        "transcript.badge.demo": "Demo Preview",
        "transcript.badge.local": "Local Baseline",
        "transcript.badge.local_endpoint": "Local AI (%@)",
        "transcript.badge.cloud_endpoint": "Cloud AI (%@)",
        "transcript.badge.glossary_count": "%lld Glossary Rules",

        "transcript.control.target_lang": "Unify Into",
        "transcript.control.tone": "Register",
        "transcript.control.show_original": "Show Original",
        "transcript.control.reunify": "Re-Unify",
        "transcript.control.reunifying": "Unifying…",

        "transcript.tone.natural": "Natural",
        "transcript.tone.formal": "Formal",
        "transcript.tone.concise": "Concise",

        "transcript.shift.opening": "Opening",
        "transcript.shift.proposal": "Proposal",
        "transcript.shift.counter": "Counter",
        "transcript.shift.question": "Question",
        "transcript.shift.approval": "Approval",
        "transcript.shift.escalation": "Escalation",
        "transcript.shift.update": "Update",

        "transcript.flow.title": "Thread Language Flow",
        "transcript.flow.turns_count": "%lld turns",
        "transcript.flow.switches_count": "%lld switches",
        "transcript.flow.single_lang": "Single-language thread",
        "transcript.flow.glossary_locked": "%lld glossary terms active",
        "transcript.flow.focused_turn": "Current",

        "transcript.brief.title": "Unified Cross-Language Convergence Brief",
        "transcript.brief.agreed_title": "Key Agreed Points",
        "transcript.brief.open_questions_title": "Unresolved Questions",
        "transcript.brief.none": "None noted yet.",

        "transcript.turn.label": "Turn %lld",
        "transcript.turn.original_label": "Original (%@)",
        "transcript.turn.translated_label": "Unified (%@)",
        "transcript.turn.takeaway_label": "Key Shift",
        "transcript.turn.focused_badge": "Selected Message",

        "transcript.banner.demo": "Demo Preview: Synthesizing a realistic 4-turn international thread (EN → JA → DE → ZH) with glossary-locked bilingual unification.",
        "transcript.banner.ai_disabled": "Live AI is disabled in Settings. Showing local baseline extraction — enable AI to unify multi-language turns.",
        "transcript.banner.privacy_blocked": "Local-Only Translation Privacy Guard is enabled while %@ is a cloud host. Switch to a local endpoint or adjust Privacy in Settings.",
        "transcript.banner.local_notice": "Live thread unification runs strictly on local endpoint %@.",
        "transcript.banner.cloud_notice": "Live thread unification sends bounded turn excerpts to %@.",
        "transcript.banner.settings": "AI Settings",
        "transcript.error.ai_failed": "Live AI unification fell back to baseline: %@",

        "transcript.loading.title": "Hydrating & Unifying Thread Transcript…",
        "transcript.loading.subtitle": "Detecting per-turn languages, applying glossary rules, and aligning cross-language agreements.",
        "transcript.empty.title": "No Thread Turns Available",
        "transcript.empty.subtitle": "Select a message with body content to generate a unified bilingual transcript.",

        "transcript.action.copy_markdown": "Copy Bilingual Markdown",
        "transcript.action.insert_reply": "Insert Brief into Reply",
        "transcript.toast.copied_markdown": "Copied bilingual thread transcript (Markdown) to clipboard",
        "transcript.toast.inserted_reply": "Inserted unified convergence brief into Reply",
        "transcript.footer.summary_hint": "%lld turns unified · %lld glossary terms",

        "transcript.export.title": "Unified Bilingual Thread Transcript",
        "transcript.export.flow": "Language Flow",
        "transcript.export.brief": "Convergence Brief",
        "transcript.export.agreed": "Agreed Points",
        "transcript.export.open": "Unresolved Questions",
        "transcript.export.turns": "Chronological Turns",
        "transcript.reply_seed.header": "Unified Thread Summary",
        "transcript.reply_seed.agreed": "Agreed Points:",
        "transcript.reply_seed.open": "Open Questions:",
    ]

    private static let zhHans: [String: String] = [
        "transcript.trigger.help": "跨语种整串会话统一双语译本工作室",
        "transcript.trigger.help_multilingual": "统一多语种整串会话（检测到 %lld 次语种切换）",
        "transcript.menu.open": "跨语种整串会话统一双语译本…",

        "transcript.sheet.title": "跨语种整串会话统一双语译本工作室",
        "transcript.sheet.subtitle": "将跨语种多轮邮件统一为锁术语表的时间线双语译本与收敛纪要，告别逐封切换翻译。",
        "transcript.sheet.close": "完成",

        "transcript.badge.ai": "AI 整串统一",
        "transcript.badge.demo": "演示预览",
        "transcript.badge.local": "本地基线",
        "transcript.badge.local_endpoint": "本地 AI (%@)",
        "transcript.badge.cloud_endpoint": "云端 AI (%@)",
        "transcript.badge.glossary_count": "%lld 条术语锁",

        "transcript.control.target_lang": "统一译为",
        "transcript.control.tone": "语气",
        "transcript.control.show_original": "显示原文对照",
        "transcript.control.reunify": "重新统一",
        "transcript.control.reunifying": "正在统一…",

        "transcript.tone.natural": "自然流畅",
        "transcript.tone.formal": "正式商务",
        "transcript.tone.concise": "精炼摘要",

        "transcript.shift.opening": "发起开场",
        "transcript.shift.proposal": "方案提议",
        "transcript.shift.counter": "还盘修订",
        "transcript.shift.question": "待确认疑问",
        "transcript.shift.approval": "拍板同意",
        "transcript.shift.escalation": "升级预警",
        "transcript.shift.update": "进展同步",

        "transcript.flow.title": "整串语种流向图谱",
        "transcript.flow.turns_count": "%lld 轮对话",
        "transcript.flow.switches_count": "%lld 次语种切换",
        "transcript.flow.single_lang": "单语种会话",
        "transcript.flow.glossary_locked": "已锁定 %lld 条术语",
        "transcript.flow.focused_turn": "当前邮件",

        "transcript.brief.title": "跨语种整串收敛纪要",
        "transcript.brief.agreed_title": "已达成共识",
        "transcript.brief.open_questions_title": "未决待定问题",
        "transcript.brief.none": "暂未识别到明确条目。",

        "transcript.turn.label": "第 %lld 轮",
        "transcript.turn.original_label": "原文 (%@)",
        "transcript.turn.translated_label": "统一译本 (%@)",
        "transcript.turn.takeaway_label": "关键转折",
        "transcript.turn.focused_badge": "当前选中",

        "transcript.banner.demo": "演示预览：展示 4 轮跨国会话（EN → JA → DE → ZH）如何通过术语表锁定一键统一为全串双语译本与收敛纪要。",
        "transcript.banner.ai_disabled": "设置中未启用实时 AI，当前展示本地提取基线。启用 AI 后可自动生成跨语种统一译本。",
        "transcript.banner.privacy_blocked": "已开启「仅本地翻译」隐私保护，而当前接口 (%@) 为云端主机。请在设置中切换本地模型或调整隐私开关。",
        "transcript.banner.local_notice": "整串统一仅在本地端 %@ 执行，正文不会离开本机。",
        "transcript.banner.cloud_notice": "整串统一会将裁剪后的轮次正文发送至 %@。",
        "transcript.banner.settings": "AI 设置",
        "transcript.error.ai_failed": "实时 AI 统一失败，已回退本地基线：%@",

        "transcript.loading.title": "正在拉取整串邮件并生成统一双语译本…",
        "transcript.loading.subtitle": "正在识别各轮语种、注入启用术语表并汇总跨语种共识与分歧。",
        "transcript.empty.title": "暂无可统一的会话轮次",
        "transcript.empty.subtitle": "请选择包含正文内容的邮件以生成整串双语译本。",

        "transcript.action.copy_markdown": "复制双语 Markdown",
        "transcript.action.insert_reply": "插入纪要至回复",
        "transcript.toast.copied_markdown": "已复制整串双语译本 (Markdown) 到剪贴板",
        "transcript.toast.inserted_reply": "已将跨语种收敛纪要插入回复正文",
        "transcript.footer.summary_hint": "已统一 %lld 轮 · 注入 %lld 条术语",

        "transcript.export.title": "跨语种整串会话统一双语译本",
        "transcript.export.flow": "语种流向",
        "transcript.export.brief": "收敛纪要",
        "transcript.export.agreed": "已达成共识",
        "transcript.export.open": "未决待定问题",
        "transcript.export.turns": "按时间线双语轮次",
        "transcript.reply_seed.header": "会话跨语种统一纪要",
        "transcript.reply_seed.agreed": "已确认共识：",
        "transcript.reply_seed.open": "待确认事项：",
    ]
}
