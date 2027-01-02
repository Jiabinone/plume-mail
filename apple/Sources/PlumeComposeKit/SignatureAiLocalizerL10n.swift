import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table (100% key parity)
/// for the AI Multilingual Signature Localizer & Legal Disclaimer Studio.
public enum SignatureAiLocalizerL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Drawer Chrome
        "sig_ai.header.toggle": "AI Localizer",
        "sig_ai.header.toggle_help": "Open the AI Multilingual Signature Localizer & Legal Disclaimer drawer",
        "sig_ai.drawer.title": "AI Signature Localizer",
        "sig_ai.drawer.subtitle": "Cultural sign-offs, titles & bilingual stacks",
        "sig_ai.badge.live": "Live AI",
        "sig_ai.badge.demo": "Demo",
        "sig_ai.badge.cached": "Cached",
        "sig_ai.badge.scaffold": "Offline",
        "sig_ai.badge.glossary_fmt": "%lld glossary",

        // AI Disabled Notice
        "sig_ai.disabled.title": "Cloud AI is turned off",
        "sig_ai.disabled.subtitle": "Preview deterministic localized scaffolds & legal templates now, or enable AI in Settings for bespoke phrasing.",
        "sig_ai.disabled.open_settings": "Settings → AI",

        // Controls
        "sig_ai.lang.label": "Target Language",
        "sig_ai.register.label": "Cultural Register",
        "sig_ai.register.executiveFormal": "Executive Formal",
        "sig_ai.register.executiveFormal.desc": "Boardroom, client & keigo/Sie honorifics",
        "sig_ai.register.modernTech": "Modern Tech",
        "sig_ai.register.modernTech.desc": "Crisp studio & engineering phrasing",
        "sig_ai.register.warmDiplomatic": "Warm Diplomatic",
        "sig_ai.register.warmDiplomatic.desc": "Approachable cross-border rapport",
        "sig_ai.register.compactReply": "Ultra-Compact",
        "sig_ai.register.compactReply.desc": "2-line sign-off for fast replies",
        "sig_ai.format.label": "Output Format",
        "sig_ai.format.targetOnly": "Target Only",
        "sig_ai.format.bilingualStack": "Bilingual Stack",

        // Action CTAs
        "sig_ai.action.localize": "Localize Signature",
        "sig_ai.action.localizing": "Localizing…",
        "sig_ai.action.regenerate": "Regenerate",
        "sig_ai.action.save_new": "Save as New Profile",
        "sig_ai.action.apply_current": "Apply to Current",
        "sig_ai.action.undo_apply": "Undo Last AI Apply",
        "sig_ai.action.resync_tokens": "Re-sync Missing",
        "sig_ai.action.open_disclaimer": "Legal & Confidentiality Disclaimer Studio…",

        // Result Cards
        "sig_ai.empty.title": "Select a language & cultural register",
        "sig_ai.empty.subtitle": "Adapts salutations and job titles while keeping {{name}}, {{email}}, {{date}}, URLs, and phone numbers verbatim.",
        "sig_ai.result.title_label": "Localized Profile Title",
        "sig_ai.result.body_label": "Localized Signature (Editable)",
        "sig_ai.result.rendered_label": "Rendered Preview",
        "sig_ai.result.back_translation": "Back-Translation Verification",
        "sig_ai.result.cultural_notes": "Cultural Etiquette Notes",
        "sig_ai.guard.title": "Identity Fact Guard",
        "sig_ai.guard.all_verified_fmt": "%lld/%lld facts verified",
        "sig_ai.guard.no_tokens": "No tokens/links to lock",
        "sig_ai.guard.missing_fmt": "%lld missing",

        // Feedback & Errors
        "sig_ai.feedback.saved_new_fmt": "Saved \"%@\" and selected it",
        "sig_ai.feedback.applied": "Applied AI signature to current profile",
        "sig_ai.feedback.undone": "Restored signature before last AI change",
        "sig_ai.feedback.disclaimer_appended": "Appended legal disclaimer to current signature",
        "sig_ai.feedback.tokens_resynced": "Re-synced missing tokens into localized preview",
        "sig_ai.error.no_profile": "Select or create a signature profile first.",
        "sig_ai.error.empty_body": "Add signature text before running AI localization.",
        "sig_ai.error.request_fmt": "AI request failed: %@",

        // Disclaimer Studio Sheet
        "sig_ai.disclaimer.title": "AI Legal & Confidentiality Disclaimer Studio",
        "sig_ai.disclaimer.subtitle": "Draft jurisdiction-aware single or bilingual compliance footers and attach them cleanly to your active signature.",
        "sig_ai.disclaimer.presets_label": "Compliance Template",
        "sig_ai.disclaimer.kind.standardCorporate": "Standard Corporate",
        "sig_ai.disclaimer.kind.standardCorporate.desc": "Intended recipient & confidentiality notice",
        "sig_ai.disclaimer.kind.strictNda": "Strict NDA / Privileged",
        "sig_ai.disclaimer.kind.strictNda.desc": "Legally privileged & non-disclosure footer",
        "sig_ai.disclaimer.kind.gdprPrivacy": "GDPR / Data Protection",
        "sig_ai.disclaimer.kind.gdprPrivacy.desc": "EU/global personal data processing notice",
        "sig_ai.disclaimer.kind.financialAdvisory": "Financial / Regulatory",
        "sig_ai.disclaimer.kind.financialAdvisory.desc": "Informational only — not investment advice",
        "sig_ai.disclaimer.kind.conciseEcoSecurity": "Concise Eco & Security",
        "sig_ai.disclaimer.kind.conciseEcoSecurity.desc": "Compact security & paperless reply footer",
        "sig_ai.disclaimer.lang_label": "Target Language",
        "sig_ai.disclaimer.bilingual_toggle": "Bilingual Dual-Language Disclaimer",
        "sig_ai.disclaimer.entity_label": "Company / Legal Entity",
        "sig_ai.disclaimer.entity_placeholder": "e.g. Plume Studio Inc.",
        "sig_ai.disclaimer.generate": "Generate Disclaimer",
        "sig_ai.disclaimer.generating": "Drafting…",
        "sig_ai.disclaimer.regenerate": "Regenerate",
        "sig_ai.disclaimer.preview_label": "Disclaimer Copy (Editable)",
        "sig_ai.disclaimer.back_translation_label": "Back-Translation Verification",
        "sig_ai.disclaimer.entity_verified": "Entity name preserved",
        "sig_ai.disclaimer.entity_missing": "Entity name not found in copy",
        "sig_ai.disclaimer.copy": "Copy Disclaimer",
        "sig_ai.disclaimer.copied": "Copied",
        "sig_ai.disclaimer.append_cta": "Append to Current Signature",
        "sig_ai.disclaimer.close": "Close",
        "sig_ai.disclaimer.active_target_fmt": "Target profile: %@",
        "sig_ai.disclaimer.no_profile_hint": "No active profile selected — copy disclaimer or create a signature first.",

        // Compose Per-Language Signature Hint
        "sig_ai.compose_hint.title_fmt": "Match %@ signature · %@",
        "sig_ai.compose_hint.switch": "Switch",
        "sig_ai.compose_hint.dismiss": "Dismiss signature suggestion",
        "sig_ai.compose_hint.switched_toast_fmt": "Switched signature to \"%@\"",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Drawer Chrome
        "sig_ai.header.toggle": "AI 多语种工坊",
        "sig_ai.header.toggle_help": "展开 AI 多语种邮件签名本地化与合规免责声明抽屉",
        "sig_ai.drawer.title": "AI 多语种签名工坊",
        "sig_ai.drawer.subtitle": "文化礼仪落款、职衔本地化与双语堆叠",
        "sig_ai.badge.live": "实时 AI",
        "sig_ai.badge.demo": "演示模式",
        "sig_ai.badge.cached": "已缓存",
        "sig_ai.badge.scaffold": "离线模板",
        "sig_ai.badge.glossary_fmt": "%lld 条术语",

        // AI Disabled Notice
        "sig_ai.disabled.title": "云端 AI 尚未开启",
        "sig_ai.disabled.subtitle": "当前可立即预览多语种本地化范本与合规免责声明；前往设置开启 AI 后可按职衔与语气定制生成。",
        "sig_ai.disabled.open_settings": "前往 设置 → AI",

        // Controls
        "sig_ai.lang.label": "目标语言",
        "sig_ai.register.label": "商务文化语域",
        "sig_ai.register.executiveFormal": "高管正式",
        "sig_ai.register.executiveFormal.desc": "客户高管、日语敬语与德语尊称礼仪",
        "sig_ai.register.modernTech": "现代科技",
        "sig_ai.register.modernTech.desc": "干练利落的产品与工程团队风格",
        "sig_ai.register.warmDiplomatic": "温暖外交",
        "sig_ai.register.warmDiplomatic.desc": "亲和得体的跨国合作沟通语气",
        "sig_ai.register.compactReply": "极简回复",
        "sig_ai.register.compactReply.desc": "2 行轻量化落款，适合高频往来回复",
        "sig_ai.format.label": "输出版式",
        "sig_ai.format.targetOnly": "仅目标语言",
        "sig_ai.format.bilingualStack": "双语对照堆叠",

        // Action CTAs
        "sig_ai.action.localize": "生成本地化签名",
        "sig_ai.action.localizing": "正在本地化…",
        "sig_ai.action.regenerate": "重新生成",
        "sig_ai.action.save_new": "另存为新签名",
        "sig_ai.action.apply_current": "应用到当前签名",
        "sig_ai.action.undo_apply": "撤销上次 AI 应用",
        "sig_ai.action.resync_tokens": "一键补回缺失项",
        "sig_ai.action.open_disclaimer": "双语合规与保密免责声明工坊…",

        // Result Cards
        "sig_ai.empty.title": "选择目标语言与文化语域",
        "sig_ai.empty.subtitle": "地道改写致意语与职衔头衔，同时原样锁死 {{name}}、{{email}}、{{date}}、链接与电话号码。",
        "sig_ai.result.title_label": "建议签名名称",
        "sig_ai.result.body_label": "本地化签名正文（可微调）",
        "sig_ai.result.rendered_label": "动态变量渲染预览",
        "sig_ai.result.back_translation": "回译核对（中文）",
        "sig_ai.result.cultural_notes": "跨文化礼仪说明",
        "sig_ai.guard.title": "身份与变量事实校验",
        "sig_ai.guard.all_verified_fmt": "%lld/%lld 项事实完整保留",
        "sig_ai.guard.no_tokens": "无待锁定的变量或链接",
        "sig_ai.guard.missing_fmt": "缺失 %lld 项",

        // Feedback & Errors
        "sig_ai.feedback.saved_new_fmt": "已另存为「%@」并自动选中",
        "sig_ai.feedback.applied": "已将 AI 本地化签名应用到当前配置",
        "sig_ai.feedback.undone": "已撤销上次 AI 修改并恢复原签名",
        "sig_ai.feedback.disclaimer_appended": "已将合规免责声明附加到当前签名末尾",
        "sig_ai.feedback.tokens_resynced": "已将缺失变量与联系方式补回预览区",
        "sig_ai.error.no_profile": "请先在左侧选择或新建一个签名配置。",
        "sig_ai.error.empty_body": "请先输入签名正文再执行 AI 本地化。",
        "sig_ai.error.request_fmt": "AI 请求失败：%@",

        // Disclaimer Studio Sheet
        "sig_ai.disclaimer.title": "AI 双语合规与保密免责声明工坊",
        "sig_ai.disclaimer.subtitle": "按法域与合规场景生成单语或双语邮件免责声明，并无重复分隔线地附加到当前签名。",
        "sig_ai.disclaimer.presets_label": "合规声明模板",
        "sig_ai.disclaimer.kind.standardCorporate": "标准企业保密",
        "sig_ai.disclaimer.kind.standardCorporate.desc": "指定收件人、禁止未授权转发与误发删除提示",
        "sig_ai.disclaimer.kind.strictNda": "严格 NDA / 特权保密",
        "sig_ai.disclaimer.kind.strictNda.desc": "受保密协议及法律特权保护的敏感信息声明",
        "sig_ai.disclaimer.kind.gdprPrivacy": "GDPR / 数据隐私合规",
        "sig_ai.disclaimer.kind.gdprPrivacy.desc": "符合欧盟及跨境隐私法规的数据处理提示",
        "sig_ai.disclaimer.kind.financialAdvisory": "金融 / 投资合规免责",
        "sig_ai.disclaimer.kind.financialAdvisory.desc": "仅供参考，不构成投资、税务或法律建议",
        "sig_ai.disclaimer.kind.conciseEcoSecurity": "极简环保与安全落款",
        "sig_ai.disclaimer.kind.conciseEcoSecurity.desc": "1–2 句轻量安全核验与无纸化提示",
        "sig_ai.disclaimer.lang_label": "声明语言",
        "sig_ai.disclaimer.bilingual_toggle": "生成双语对照免责声明",
        "sig_ai.disclaimer.entity_label": "公司 / 法律主体名称",
        "sig_ai.disclaimer.entity_placeholder": "例如：Plume Studio Inc.",
        "sig_ai.disclaimer.generate": "生成免责声明",
        "sig_ai.disclaimer.generating": "正在起草…",
        "sig_ai.disclaimer.regenerate": "重新生成",
        "sig_ai.disclaimer.preview_label": "免责声明正文（可微调）",
        "sig_ai.disclaimer.back_translation_label": "回译核对",
        "sig_ai.disclaimer.entity_verified": "企业主体名称已原样保留",
        "sig_ai.disclaimer.entity_missing": "正文中未检测到所填主体名称",
        "sig_ai.disclaimer.copy": "复制声明",
        "sig_ai.disclaimer.copied": "已复制",
        "sig_ai.disclaimer.append_cta": "附加到当前签名末尾",
        "sig_ai.disclaimer.close": "关闭",
        "sig_ai.disclaimer.active_target_fmt": "目标签名：%@",
        "sig_ai.disclaimer.no_profile_hint": "尚未选中签名配置，可直接复制或先新建签名。",

        // Compose Per-Language Signature Hint
        "sig_ai.compose_hint.title_fmt": "匹配%@签名 · %@",
        "sig_ai.compose_hint.switch": "切换",
        "sig_ai.compose_hint.dismiss": "忽略签名建议",
        "sig_ai.compose_hint.switched_toast_fmt": "已切换签名为「%@」",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let localeId = localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en"
        return String(format: template, locale: Locale(identifier: localeId), arguments: arguments)
    }
}
