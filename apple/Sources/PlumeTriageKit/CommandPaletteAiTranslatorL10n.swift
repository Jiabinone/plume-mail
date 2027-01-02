import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization table for the `⌘K` AI Translator Studio.
public enum CommandPaletteAiTranslatorL10n: Sendable {
    public static let enTable: [String: String] = [
        "palette_tr.title": "AI Translator Studio",
        "palette_tr.subtitle": "Glossary-locked instant bilingual rewrite",
        "palette_tr.badge.live": "Live AI",
        "palette_tr.badge.cached": "Cached",
        "palette_tr.badge.demo": "Demo",
        "palette_tr.badge.local": "Offline",
        "palette_tr.badge.translating": "Translating…",
        "palette_tr.section.target": "Target",
        "palette_tr.section.tone": "Tone",
        "palette_tr.tone.executive": "Executive",
        "palette_tr.tone.natural": "Natural",
        "palette_tr.tone.diplomatic": "Diplomatic",
        "palette_tr.tone.concise": "Concise",
        "palette_tr.quick.selected_email": "Translate Selected Email",
        "palette_tr.quick.examples": "Quick Examples",
        "palette_tr.quick.hint": "Tip: Type `tr->ja ...` or `翻译: ...` anytime in Cmd+K",
        "palette_tr.glossary.locked_fmt": "Glossary locked (%lld)",
        "palette_tr.fact.verified": "Fact Guard OK",
        "palette_tr.fact.missing_fmt": "Check tokens: %@",
        "palette_tr.detected_fmt": "Detected: %@",
        "palette_tr.back_tr.title": "Back-Translation Check",
        "palette_tr.back_tr.verify": "Verify Back-Translation",
        "palette_tr.back_tr.verifying": "Verifying…",
        "palette_tr.action.copy": "Copy Translation",
        "palette_tr.action.copied": "Copied",
        "palette_tr.action.copy_bilingual": "Copy Bilingual",
        "palette_tr.action.swap": "Swap",
        "palette_tr.action.send_compose": "Send to Compose",
        "palette_tr.action.refresh": "Refresh translation",
        "palette_tr.ai_disabled.hint": "Enable AI in Settings to run live cloud translation.",
        "palette_tr.ai_disabled.open_settings": "AI Settings",
        "palette_tr.empty.prompt": "Type text after tr: or pick a quick action below.",
        "palette_tr.error.failed_fmt": "Translation failed: %@",
        "palette_tr.toast.copied": "Translation copied",
        "palette_tr.toast.copied_bilingual": "Bilingual pair copied",
    ]

    public static let zhHansTable: [String: String] = [
        "palette_tr.title": "AI 即时翻译工作室",
        "palette_tr.subtitle": "锁定术语表的即时双语改写",
        "palette_tr.badge.live": "实时 AI",
        "palette_tr.badge.cached": "已缓存",
        "palette_tr.badge.demo": "演示",
        "palette_tr.badge.local": "离线",
        "palette_tr.badge.translating": "正在翻译…",
        "palette_tr.section.target": "目标语言",
        "palette_tr.section.tone": "语气风格",
        "palette_tr.tone.executive": "高管商务",
        "palette_tr.tone.natural": "自然地道",
        "palette_tr.tone.diplomatic": "委婉外交",
        "palette_tr.tone.concise": "精简直白",
        "palette_tr.quick.selected_email": "翻译当前选中邮件",
        "palette_tr.quick.examples": "示例短语",
        "palette_tr.quick.hint": "提示：在 Cmd+K 中随时输入 `tr->ja ...` 或 `翻译: ...`",
        "palette_tr.glossary.locked_fmt": "已锁定术语 (%lld)",
        "palette_tr.fact.verified": "事实校验通过",
        "palette_tr.fact.missing_fmt": "请核对关键信息：%@",
        "palette_tr.detected_fmt": "识别源语言：%@",
        "palette_tr.back_tr.title": "回译置信度核验",
        "palette_tr.back_tr.verify": "一键回译核验",
        "palette_tr.back_tr.verifying": "回译核验中…",
        "palette_tr.action.copy": "复制译文",
        "palette_tr.action.copied": "已复制",
        "palette_tr.action.copy_bilingual": "复制双语对照",
        "palette_tr.action.swap": "互换语言",
        "palette_tr.action.send_compose": "发送到写邮件",
        "palette_tr.action.refresh": "重新生成译文",
        "palette_tr.ai_disabled.hint": "请在设置中启用 AI 以使用实时云端翻译。",
        "palette_tr.ai_disabled.open_settings": "AI 设置",
        "palette_tr.empty.prompt": "在 tr: 后输入需要翻译的内容，或点击下方快捷入口。",
        "palette_tr.error.failed_fmt": "翻译失败：%@",
        "palette_tr.toast.copied": "已复制译文",
        "palette_tr.toast.copied_bilingual": "已复制双语对照",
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

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en_US")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
