import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization tables for the Cross-Cultural Honorifics & Etiquette Studio.
public enum ComposeHonorificsL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.honorifics_studio.menu.open": "Cultural Honorifics & Etiquette Studio…",

        "honorifics.sheet.title": "Cross-Cultural Honorifics & Etiquette Studio",
        "honorifics.sheet.subtitle": "Audit pronoun register, craft culturally accurate openings/closings, and harmonize tone safely.",
        "honorifics.sheet.close": "Close",
        "honorifics.sheet.culture_label": "Target Culture",
        "honorifics.sheet.hierarchy_label": "Recipient Role",
        "honorifics.sheet.recipient_label": "Recipient Name / Title",
        "honorifics.sheet.recipient_placeholder": "e.g., Tanaka Kenji, Dr. Müller, Mme Laurent…",
        "honorifics.sheet.analyze": "Analyze & Craft",
        "honorifics.sheet.regenerate": "Regenerate",
        "honorifics.sheet.analyzing": "Crafting Etiquette…",
        "honorifics.sheet.loading": "Auditing honorific register and generating 3 cultural etiquette tiers…",
        "honorifics.sheet.elapsed_ms": "%lld ms",

        "honorifics.culture.ja": "Japanese · Keigo (敬語)",
        "honorifics.culture.ko": "Korean · Honorifics (존댓말)",
        "honorifics.culture.de": "German · Sie / du",
        "honorifics.culture.fr": "French · vous / tu",
        "honorifics.culture.zh_hans": "Simplified Chinese · Formal",
        "honorifics.culture.zh_hant": "Traditional Chinese · Formal",
        "honorifics.culture.en_us": "English (US) · Business",
        "honorifics.culture.en_gb": "English (UK) · Formal",
        "honorifics.culture.es": "Spanish · usted / tú",

        "honorifics.hierarchy.executive_client.title": "Executive / VIP Client",
        "honorifics.hierarchy.executive_client.subtitle": "C-suite, board, key external buyer",
        "honorifics.hierarchy.first_contact.title": "First Contact",
        "honorifics.hierarchy.first_contact.subtitle": "New outreach or formal introduction",
        "honorifics.hierarchy.senior_internal.title": "Senior Leadership",
        "honorifics.hierarchy.senior_internal.subtitle": "Director, VP, or senior mentor",
        "honorifics.hierarchy.peer_colleague.title": "Peer Colleague",
        "honorifics.hierarchy.peer_colleague.subtitle": "Cross-team partner or teammate",
        "honorifics.hierarchy.vendor_support.title": "Vendor / Support",
        "honorifics.hierarchy.vendor_support.subtitle": "Supplier, agency, or support desk",

        "honorifics.tier.ceremonial_formal.title": "Ceremonial Formal",
        "honorifics.tier.ceremonial_formal.subtitle": "Highest deference for VIPs, first outreach & formal letters",
        "honorifics.tier.standard_business.title": "Standard Business",
        "honorifics.tier.standard_business.subtitle": "Polished everyday corporate convention",
        "honorifics.tier.warm_professional.title": "Warm Professional",
        "honorifics.tier.warm_professional.subtitle": "Approachable yet culturally respectful",

        "honorifics.badge.demo": "Demo Studio",
        "honorifics.badge.local_ai": "Local AI · %@",
        "honorifics.badge.cloud_ai": "Cloud AI · %@",
        "honorifics.badge.glossary_locked": "%lld Glossary Locked",

        "honorifics.banner.privacy_title": "Cloud AI blocked by Local-Only Privacy",
        "honorifics.banner.privacy_subtitle": "Showing deterministic offline etiquette packages. Switch to a local model or adjust Settings → Privacy.",
        "honorifics.banner.disabled_title": "AI Engine Not Configured",
        "honorifics.banner.disabled_subtitle": "Enable an AI provider in Settings → AI for live cross-cultural harmonization.",
        "honorifics.banner.open_settings": "AI Settings",
        "honorifics.banner.error_prefix": "Analysis failed: %@",

        "honorifics.empty.title": "Draft or Load a Sample to Audit Cultural Etiquette",
        "honorifics.empty.subtitle": "Type your message in Compose, or load a sample draft tailored to the selected culture.",
        "honorifics.empty.load_demo": "Load Cultural Sample",

        "honorifics.diag.title": "Local Honorific & Pronoun Audit",
        "honorifics.diag.score_fmt": "Etiquette %lld/100",
        "honorifics.diag.greeting_ok": "Greeting Present",
        "honorifics.diag.greeting_missing": "Missing Greeting",
        "honorifics.diag.closing_ok": "Closing Present",
        "honorifics.diag.closing_missing": "Missing Closing",
        "honorifics.diag.recipient_fmt": "Recipient: %@",
        "honorifics.diag.domain_fmt": "Domain Hint: %@",
        "honorifics.diag.clean_summary": "No pronoun-register conflicts detected locally for %@.",
        "honorifics.diag.tip_label": "Cultural Tip",

        "honorifics.card.salutation": "Salutation",
        "honorifics.card.opener": "Cultural Opener",
        "honorifics.card.closing": "Closing Line",
        "honorifics.card.signoff": "Sign-Off",
        "honorifics.card.back_translation": "Bilingual Meaning Gloss",
        "honorifics.card.rationale": "Cultural Rationale",
        "honorifics.card.apply_opening_closing": "Apply Opening & Closing",
        "honorifics.card.copy": "Copy Card",
        "honorifics.card.copied": "Copied",

        "honorifics.full.title": "Full Honorific-Harmonized Draft",
        "honorifics.full.subtitle": "Rewrites middle paragraphs as well so verbs and pronouns match the selected etiquette tier.",
        "honorifics.full.fact_clean": "Fact-Guard: All %lld facts preserved",
        "honorifics.full.fact_clean_zero": "Fact-Guard: Clean",
        "honorifics.full.fact_missing_fmt": "Fact-Guard: Check %lld altered item(s)",
        "honorifics.full.missing_list_fmt": "Verify missing tokens: %@",
        "honorifics.full.apply_full": "Apply Full Harmonized Draft",
        "honorifics.full.copy": "Copy Full Draft",

        "honorifics.footer.signature_note": "Your trailing email signature stays preserved untouched.",
        "honorifics.toast.applied_wrapper": "Applied %@ opening & closing",
        "honorifics.toast.applied_full": "Applied full %@ harmonized draft",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.honorifics_studio.menu.open": "跨文化敬语、称谓与礼仪工作室…",

        "honorifics.sheet.title": "跨文化敬语、称谓与开场/落款礼仪工作室",
        "honorifics.sheet.subtitle": "本地校验人称敬语一致性，生成地道开场与落款方案，并安全统一全文礼仪语气。",
        "honorifics.sheet.close": "关闭",
        "honorifics.sheet.culture_label": "目标文化礼仪",
        "honorifics.sheet.hierarchy_label": "收件人身份",
        "honorifics.sheet.recipient_label": "收件人姓名 / 头衔",
        "honorifics.sheet.recipient_placeholder": "例如：Tanaka Kenji、Dr. Müller、Mme Laurent、王总…",
        "honorifics.sheet.analyze": "分析并生成",
        "honorifics.sheet.regenerate": "重新生成",
        "honorifics.sheet.analyzing": "生成礼仪方案中…",
        "honorifics.sheet.loading": "正在审计敬语体系并生成 3 档跨文化开场与落款方案…",
        "honorifics.sheet.elapsed_ms": "%lld ms",

        "honorifics.culture.ja": "日语 · 敬语 (Keigo)",
        "honorifics.culture.ko": "韩语 · 敬语 (존댓말)",
        "honorifics.culture.de": "德语 · Sie / du",
        "honorifics.culture.fr": "法语 · vous / tu",
        "honorifics.culture.zh_hans": "简体中文 · 商务敬语",
        "honorifics.culture.zh_hant": "繁体中文 · 商务敬语",
        "honorifics.culture.en_us": "美式英语 · 商务礼仪",
        "honorifics.culture.en_gb": "英式英语 · 正式礼仪",
        "honorifics.culture.es": "西班牙语 · usted / tú",

        "honorifics.hierarchy.executive_client.title": "高管 / VIP 客户",
        "honorifics.hierarchy.executive_client.subtitle": "核心决策人、董事会或大客户",
        "honorifics.hierarchy.first_contact.title": "初次联系",
        "honorifics.hierarchy.first_contact.subtitle": "首次开发信或正式引荐致信",
        "honorifics.hierarchy.senior_internal.title": "内部上级",
        "honorifics.hierarchy.senior_internal.subtitle": "总监、VP 或资深导师",
        "honorifics.hierarchy.peer_colleague.title": "平级同事",
        "honorifics.hierarchy.peer_colleague.subtitle": "跨团队协作伙伴或同事",
        "honorifics.hierarchy.vendor_support.title": "供应商 / 支持方",
        "honorifics.hierarchy.vendor_support.subtitle": "合作伙伴、服务商或客服支持",

        "honorifics.tier.ceremonial_formal.title": "最高礼仪级",
        "honorifics.tier.ceremonial_formal.subtitle": "适用于 VIP、初次正式致信与重要商务往来",
        "honorifics.tier.standard_business.title": "标准商务级",
        "honorifics.tier.standard_business.subtitle": "符合当地企业日常沟通习惯的标准敬语",
        "honorifics.tier.warm_professional.title": "亲和专业级",
        "honorifics.tier.warm_professional.subtitle": "拉近合作关系又不失礼貌分寸",

        "honorifics.badge.demo": "演示工作室",
        "honorifics.badge.local_ai": "本地 AI · %@",
        "honorifics.badge.cloud_ai": "云端 AI · %@",
        "honorifics.badge.glossary_locked": "锁定 %lld 条术语",

        "honorifics.banner.privacy_title": "仅本地隐私策略已拦截云端 AI",
        "honorifics.banner.privacy_subtitle": "当前展示离线礼仪模板方案；可在「设置 → 隐私」或「设置 → AI」切换本地模型。",
        "honorifics.banner.disabled_title": "尚未配置 AI 引擎",
        "honorifics.banner.disabled_subtitle": "请在「设置 → AI」启用模型，以针对当前正文进行实时全篇敬语统一。",
        "honorifics.banner.open_settings": "AI 设置",
        "honorifics.banner.error_prefix": "分析失败：%@",

        "honorifics.empty.title": "输入草稿或加载示例以体检敬语礼仪",
        "honorifics.empty.subtitle": "请先在写信窗口输入正文，或直接加载对应文化场景的演示草稿。",
        "honorifics.empty.load_demo": "加载文化礼仪示例",

        "honorifics.diag.title": "本地敬语与人称一致性体检",
        "honorifics.diag.score_fmt": "礼仪评分 %lld/100",
        "honorifics.diag.greeting_ok": "已含开场称谓",
        "honorifics.diag.greeting_missing": "缺少开场称谓",
        "honorifics.diag.closing_ok": "已含落款结语",
        "honorifics.diag.closing_missing": "缺少落款结语",
        "honorifics.diag.recipient_fmt": "识别收件人：%@",
        "honorifics.diag.domain_fmt": "域名线索：%@",
        "honorifics.diag.clean_summary": "本地规则未发现「%@」的人称或敬语混用冲突。",
        "honorifics.diag.tip_label": "礼仪提示",

        "honorifics.card.salutation": "称谓",
        "honorifics.card.opener": "文化开场寒暄",
        "honorifics.card.closing": "收尾礼仪句",
        "honorifics.card.signoff": "落款敬辞",
        "honorifics.card.back_translation": "双语语义对照",
        "honorifics.card.rationale": "跨文化选词解析",
        "honorifics.card.apply_opening_closing": "仅应用开场与落款",
        "honorifics.card.copy": "复制礼仪卡",
        "honorifics.card.copied": "已复制",

        "honorifics.full.title": "全篇敬语统一改写预览",
        "honorifics.full.subtitle": "同步调整中间正文的动词敬体与人称代词，确保首尾礼仪与正文完全自洽。",
        "honorifics.full.fact_clean": "事实守卫：全部 %lld 项关键数字/日期完整保留",
        "honorifics.full.fact_clean_zero": "事实守卫：完整",
        "honorifics.full.fact_missing_fmt": "事实守卫：请核对 %lld 项变动内容",
        "honorifics.full.missing_list_fmt": "待核对项：%@",
        "honorifics.full.apply_full": "应用全篇敬语改写",
        "honorifics.full.copy": "复制全篇改写",

        "honorifics.footer.signature_note": "邮件末尾签名档已安全隔离，应用时不会覆盖。",
        "honorifics.toast.applied_wrapper": "已应用「%@」开场与落款",
        "honorifics.toast.applied_full": "已应用全篇「%@」敬语改写",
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
