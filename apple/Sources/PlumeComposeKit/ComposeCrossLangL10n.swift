import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Compose Cross-Language Verify Studio and Reply Language Mismatch Banner.
public enum ComposeCrossLangL10n: Sendable {
    public static let enTable: [String: String] = [
        // Cultural registers
        "compose.crosslang.register.section": "Cultural Tone",
        "compose.crosslang.register.formal": "Formal Executive",
        "compose.crosslang.register.formal.sub": "Polished & authoritative for clients or leadership",
        "compose.crosslang.register.warm": "Warm & Natural",
        "compose.crosslang.register.warm.sub": "Approachable & courteous for colleagues and partners",
        "compose.crosslang.register.diplomatic": "Diplomatic & Soft",
        "compose.crosslang.register.diplomatic.sub": "Cushions refusals, follow-ups, or schedule shifts",
        "compose.crosslang.register.concise": "Crisp & Direct",
        "compose.crosslang.register.concise.sub": "High information density, straight to the point",
        "compose.crosslang.register.local_etiquette": "Local Etiquette",
        "compose.crosslang.register.local_etiquette.sub": "Applies native business honorifics & conventions",
        "compose.crosslang.etiquette.ja": "Keigo (敬語)",
        "compose.crosslang.etiquette.de": "Formal Sie",
        "compose.crosslang.etiquette.fr": "Formal Vous",
        "compose.crosslang.etiquette.ko": "Honorifics (합쇼체)",
        "compose.crosslang.etiquette.es": "Formal Usted",
        "compose.crosslang.etiquette.zh": "Business Honorifics (敬辞)",
        "compose.crosslang.etiquette.en": "Executive Courtesy",
        "compose.crosslang.register.offline_note": "On-device offline translation uses neutral phrasing; switch to AI to calibrate cultural tone.",

        // Verify Studio card
        "compose.crosslang.studio.title": "Cross-Language Verify · %@",
        "compose.crosslang.studio.demo_badge": "Demo",
        "compose.crosslang.badge.offline": "On-Device Offline",
        "compose.crosslang.badge.local_ai": "Local AI · %@",
        "compose.crosslang.badge.cloud_ai": "Cloud · %@",
        "compose.crosslang.subject_prefix": "Subject: %@",
        "compose.crosslang.loading_offline": "Translating offline on-device...",
        "compose.crosslang.loading_ai": "Calibrating %@ tone with AI (%@)...",
        "compose.crosslang.action.replace": "Replace Body",
        "compose.crosslang.action.bilingual": "Insert Bilingual",
        "compose.crosslang.action.copy": "Copy",
        "compose.crosslang.action.copied": "Copied",
        "compose.crosslang.action.close": "Close",

        // Fact-check preservation bar
        "compose.crosslang.facts.pass": "All numbers, dates & contacts preserved",
        "compose.crosslang.facts.warn": "Verify %lld item(s) not matched verbatim: %@",

        // Back-translation verification
        "compose.crosslang.back.cta": "Verify Meaning",
        "compose.crosslang.back.rerun": "Re-verify",
        "compose.crosslang.back.hide": "Hide",
        "compose.crosslang.back.header": "Back-Translated to %@ · Meaning Check",
        "compose.crosslang.back.loading": "Back-translating to %@ to verify intent...",
        "compose.crosslang.back.prompt_hint": "Back-translate into %@ to confirm tone, dates, and commitments before sending.",
        "compose.crosslang.back.error.local_only": "Cloud AI back-translation is blocked by Privacy Settings.",
        "compose.crosslang.back.error.ai_disabled": "Enable AI Assistant in Settings to run back-translation verification.",
        "compose.crosslang.back.error.failed": "Back-translation failed: %@",

        // Reply language mismatch banner
        "compose.crosslang.banner.prompt": "Replying to %@ thread in %@",
        "compose.crosslang.banner.convert": "Convert to %@ & Verify",
        "compose.crosslang.banner.convert_help": "Translate draft into %@ (%@) and open back-translation verification",
        "compose.crosslang.banner.dismiss": "Dismiss",
    ]

    public static let zhHansTable: [String: String] = [
        // Cultural registers
        "compose.crosslang.register.section": "文化语气",
        "compose.crosslang.register.formal": "商务正式",
        "compose.crosslang.register.formal.sub": "克制专业，适合客户、外部合作与高层汇报",
        "compose.crosslang.register.warm": "友好自然",
        "compose.crosslang.register.warm.sub": "亲和得体，适合日常协作与团队沟通",
        "compose.crosslang.register.diplomatic": "委婉外交",
        "compose.crosslang.register.diplomatic.sub": "柔化婉拒、催促或排期调整的锋芒",
        "compose.crosslang.register.concise": "简洁高效",
        "compose.crosslang.register.concise.sub": "高信息密度，直奔主题不拖沓",
        "compose.crosslang.register.local_etiquette": "本土敬语",
        "compose.crosslang.register.local_etiquette.sub": "按目标语言惯例自动应用本土敬语与尊称",
        "compose.crosslang.etiquette.ja": "日语敬语 (敬語)",
        "compose.crosslang.etiquette.de": "德语尊称 (Sie)",
        "compose.crosslang.etiquette.fr": "法语尊称 (Vous)",
        "compose.crosslang.etiquette.ko": "韩语敬语 (합쇼체)",
        "compose.crosslang.etiquette.es": "西语敬称 (Usted)",
        "compose.crosslang.etiquette.zh": "中文商务敬辞",
        "compose.crosslang.etiquette.en": "英式/高管礼仪",
        "compose.crosslang.register.offline_note": "本机离线翻译为中性直译；切换至 AI 引擎可启用 5 档文化语气校准。",

        // Verify Studio card
        "compose.crosslang.studio.title": "跨语言核验工作室 · %@",
        "compose.crosslang.studio.demo_badge": "演示",
        "compose.crosslang.badge.offline": "本机离线",
        "compose.crosslang.badge.local_ai": "本地 AI · %@",
        "compose.crosslang.badge.cloud_ai": "云端 · %@",
        "compose.crosslang.subject_prefix": "主题：%@",
        "compose.crosslang.loading_offline": "正在本机离线翻译...",
        "compose.crosslang.loading_ai": "正在通过 AI 校准「%@」语气（%@）...",
        "compose.crosslang.action.replace": "替换正文",
        "compose.crosslang.action.bilingual": "插入双语对照",
        "compose.crosslang.action.copy": "复制译文",
        "compose.crosslang.action.copied": "已复制",
        "compose.crosslang.action.close": "关闭",

        // Fact-check preservation bar
        "compose.crosslang.facts.pass": "数字、日期与联系信息完整保留",
        "compose.crosslang.facts.warn": "请核对 %lld 项关键信息在译文中未原样出现：%@",

        // Back-translation verification
        "compose.crosslang.back.cta": "AI 回译核验",
        "compose.crosslang.back.rerun": "重新核验",
        "compose.crosslang.back.hide": "收起",
        "compose.crosslang.back.header": "已回译为 %@ · 语义核验",
        "compose.crosslang.back.loading": "正在忠实回译为 %@ 以核验原意...",
        "compose.crosslang.back.prompt_hint": "发送前可一键回译为 %@，核对承诺时间、婉拒语气与金额是否走样。",
        "compose.crosslang.back.error.local_only": "隐私设置已禁用云端 AI 回译核验。",
        "compose.crosslang.back.error.ai_disabled": "请在设置中启用 AI 助手后使用回译核验。",
        "compose.crosslang.back.error.failed": "回译核验失败：%@",

        // Reply language mismatch banner
        "compose.crosslang.banner.prompt": "对方来信为 %@，当前正用 %@ 起草",
        "compose.crosslang.banner.convert": "转为 %@ 并核验",
        "compose.crosslang.banner.convert_help": "将草稿转为 %@（%@）并打开回译核验工作室",
        "compose.crosslang.banner.dismiss": "忽略",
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
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
