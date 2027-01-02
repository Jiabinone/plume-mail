import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Rule Templates Multilingual Keyword Expander, NL Customizer & Live Match Studio.
public enum RuleTemplatesAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Gallery Entry
        "rules.ai_localizer.entry.button": "AI Multilingual",
        "rules.ai_localizer.entry.button_help": "Expand rule templates across languages, customize in natural language, and dry-run against your inbox",
        "rules.ai_localizer.card.action_help": "Open AI Multilingual Studio for this template",

        // Language Packs
        "rules.ai_localizer.lang.en": "English (EN)",
        "rules.ai_localizer.lang.zh-Hans": "Chinese (ZH)",
        "rules.ai_localizer.lang.ja": "Japanese (JA)",
        "rules.ai_localizer.lang.ko": "Korean (KO)",
        "rules.ai_localizer.lang.de": "German (DE)",
        "rules.ai_localizer.lang.fr": "French (FR)",
        "rules.ai_localizer.lang.es": "Spanish (ES)",

        // Risk Levels
        "rules.ai_localizer.risk.low": "Low Risk",
        "rules.ai_localizer.risk.moderate": "Moderate Risk",
        "rules.ai_localizer.risk.high": "Guardrail Alert",

        // Badges & Source
        "rules.ai_localizer.badge.live": "AI Live",
        "rules.ai_localizer.badge.cache": "6h Cache",
        "rules.ai_localizer.badge.local": "Local Expander",
        "rules.ai_localizer.badge.demo": "Demo Sample",
        "rules.ai_localizer.badge.fact_guard": "Fact Guard · %1$lld conditions · %2$lld actions",
        "rules.ai_localizer.badge.fact_guard_blocked": "Fact Guard · %lld unsafe wildcard(s) blocked",

        // Drawer
        "rules.ai_localizer.drawer.title": "AI Multilingual Template Localizer",
        "rules.ai_localizer.drawer.loading": "Expanding multilingual keywords and running inbox dry-run…",
        "rules.ai_localizer.drawer.refresh": "Refresh",
        "rules.ai_localizer.drawer.open_studio": "Open Studio",
        "rules.ai_localizer.drawer.collapse": "Collapse",
        "rules.ai_localizer.drawer.ai_off_hint": "AI is currently off — showing deterministic 7-language template expansion. Enable AI in Settings for live custom phrasing.",
        "rules.ai_localizer.drawer.coverage": "%1$lld -> %2$lld langs",
        "rules.ai_localizer.drawer.added_keywords": "+%lld expanded keywords",
        "rules.ai_localizer.drawer.hits_count": "%lld inbox hits",
        "rules.ai_localizer.drawer.fp_count": "%lld false-positive watch",
        "rules.ai_localizer.drawer.install_localized": "Install Localized Rule",
        "rules.ai_localizer.drawer.installing": "Installing…",
        "rules.ai_localizer.drawer.open_editor": "Open in Rule Editor",

        // Studio Sheet (780x580)
        "rules.ai_localizer.studio.title": "AI Rule Template Multilingual Studio",
        "rules.ai_localizer.studio.subtitle": "Expand built-in templates into 7 languages, refine with natural language, and dry-run before installing.",
        "rules.ai_localizer.studio.tab.expander": "Multilingual Expander & NL Customizer",
        "rules.ai_localizer.studio.tab.dry_run": "Live Dry-Run & 7-Lang Policy Doc",

        // Tab 1: Expander & Customizer
        "rules.ai_localizer.studio.template_label": "Base Template",
        "rules.ai_localizer.studio.languages_label": "Target Language Packs",
        "rules.ai_localizer.studio.nl_label": "Natural Language Customization",
        "rules.ai_localizer.studio.nl_placeholder": "e.g. Also match German Rechnung & French Facture, exclude internal.com, and star + mark Primary",
        "rules.ai_localizer.studio.compile_btn": "Expand & Compile",
        "rules.ai_localizer.studio.compiling": "Compiling…",
        "rules.ai_localizer.studio.compiled_rule": "Compiled Rule Draft",
        "rules.ai_localizer.studio.match_mode.all": "Match ALL",
        "rules.ai_localizer.studio.match_mode.any": "Match ANY",
        "rules.ai_localizer.studio.conditions_header": "Condition Diffs (Base vs AI Expanded)",
        "rules.ai_localizer.studio.conditions_limit": "%1$lld / %2$lld active (max 10)",
        "rules.ai_localizer.studio.tag.base": "Base",
        "rules.ai_localizer.studio.tag.ai_added": "Expanded",
        "rules.ai_localizer.studio.actions_header": "Compiled Actions",
        "rules.ai_localizer.studio.stop_processing": "Stop Processing After Match",

        // Tab 2: Live Dry-Run & Policy Doc
        "rules.ai_localizer.studio.dry_run.summary": "Matched %lld sample email(s) across your inbox",
        "rules.ai_localizer.studio.dry_run.rerun": "Re-run Dry-Run",
        "rules.ai_localizer.studio.dry_run.empty": "No existing inbox messages matched the active conditions — try enabling more language packs or switching to Match ANY.",
        "rules.ai_localizer.studio.dry_run.fp_badge": "False-Positive Watch",
        "rules.ai_localizer.studio.dry_run.safe_badge": "Clean Match",
        "rules.ai_localizer.studio.dry_run.matched_terms": "Matched:",
        "rules.ai_localizer.studio.doc.header": "7-Language Shareable Policy Document",
        "rules.ai_localizer.studio.doc.language": "Doc Language",
        "rules.ai_localizer.studio.doc.ai_polish": "AI Polish Doc",
        "rules.ai_localizer.studio.doc.polishing": "Polishing…",
        "rules.ai_localizer.studio.doc.copy": "Copy Markdown",
        "rules.ai_localizer.studio.doc.copied": "Copied Policy Markdown",

        // Studio Footer & Feedback
        "rules.ai_localizer.studio.close": "Done",
        "rules.ai_localizer.status.installed": "Installed localized rule \"%@\"",
        "rules.ai_localizer.status.opened_editor": "Loaded localized draft into Rule Editor",
        "rules.ai_localizer.error.save_failed": "Could not save localized rule: %@",
        "rules.ai_localizer.error.ai_fallback": "Live AI unavailable; using deterministic 7-language expansion (%@).",
    ]

    public static let zhHansTable: [String: String] = [
        // Gallery Entry
        "rules.ai_localizer.entry.button": "AI 多语种扩展",
        "rules.ai_localizer.entry.button_help": "将规则模板一键扩展至多语种关键词、用自然语言定制，并在安装前实时命中演练",
        "rules.ai_localizer.card.action_help": "为此规则模板打开 AI 多语种定制工作室",

        // Language Packs
        "rules.ai_localizer.lang.en": "英文 (EN)",
        "rules.ai_localizer.lang.zh-Hans": "简体中文 (ZH)",
        "rules.ai_localizer.lang.ja": "日文 (JA)",
        "rules.ai_localizer.lang.ko": "韩文 (KO)",
        "rules.ai_localizer.lang.de": "德文 (DE)",
        "rules.ai_localizer.lang.fr": "法文 (FR)",
        "rules.ai_localizer.lang.es": "西班牙文 (ES)",

        // Risk Levels
        "rules.ai_localizer.risk.low": "低风险",
        "rules.ai_localizer.risk.moderate": "中等风险",
        "rules.ai_localizer.risk.high": "防误伤预警",

        // Badges & Source
        "rules.ai_localizer.badge.live": "AI 实时编译",
        "rules.ai_localizer.badge.cache": "6小时缓存",
        "rules.ai_localizer.badge.local": "本地词库扩展",
        "rules.ai_localizer.badge.demo": "演示样本",
        "rules.ai_localizer.badge.fact_guard": "事实守卫 · %1$lld 条有效条件 · %2$lld 个动作",
        "rules.ai_localizer.badge.fact_guard_blocked": "事实守卫 · 已拦截 %lld 条空值通配条件",

        // Drawer
        "rules.ai_localizer.drawer.title": "AI 多语种规则模板定制",
        "rules.ai_localizer.drawer.loading": "正在扩展多语种关键词并执行真实邮箱命中演练…",
        "rules.ai_localizer.drawer.refresh": "重新扩展",
        "rules.ai_localizer.drawer.open_studio": "打开工作室",
        "rules.ai_localizer.drawer.collapse": "收起",
        "rules.ai_localizer.drawer.ai_off_hint": "当前 AI 未启用，已展示确定性 7 语种模板扩展；在设置中启用 AI 后可结合自然语言动态编译。",
        "rules.ai_localizer.drawer.coverage": "%1$lld → %2$lld 语种",
        "rules.ai_localizer.drawer.added_keywords": "+%lld 扩展词条",
        "rules.ai_localizer.drawer.hits_count": "预计命中 %lld 封",
        "rules.ai_localizer.drawer.fp_count": "%lld 封需留意误伤",
        "rules.ai_localizer.drawer.install_localized": "一键安装多语种规则",
        "rules.ai_localizer.drawer.installing": "正在安装…",
        "rules.ai_localizer.drawer.open_editor": "在规则编辑器中打开",

        // Studio Sheet (780x580)
        "rules.ai_localizer.studio.title": "规则模板 AI 多语种扩展与命中演练工作室",
        "rules.ai_localizer.studio.subtitle": "一键扩展 7 语种同义词、自然语言微调条件，并在安装前基于真实邮箱双语 Dry-Run 演练。",
        "rules.ai_localizer.studio.tab.expander": "多语种扩展与自然语言定制",
        "rules.ai_localizer.studio.tab.dry_run": "实时命中演练与 7 语种策略文档",

        // Tab 1: Expander & Customizer
        "rules.ai_localizer.studio.template_label": "基准规则模板",
        "rules.ai_localizer.studio.languages_label": "目标语种包",
        "rules.ai_localizer.studio.nl_label": "自然语言微调需求",
        "rules.ai_localizer.studio.nl_placeholder": "例如：同时匹配德文 Rechnung 与法文 Facture，排除公司内部域名 internal.com，命中后标星并归类",
        "rules.ai_localizer.studio.compile_btn": "AI 扩展并编译",
        "rules.ai_localizer.studio.compiling": "编译中…",
        "rules.ai_localizer.studio.compiled_rule": "编译后规则草案",
        "rules.ai_localizer.studio.match_mode.all": "满足全部条件 (ALL)",
        "rules.ai_localizer.studio.match_mode.any": "满足任一条件 (ANY)",
        "rules.ai_localizer.studio.conditions_header": "条件 Diff（原生条件 vs AI 多语种扩展）",
        "rules.ai_localizer.studio.conditions_limit": "已启用 %1$lld / %2$lld（规则上限 10 条）",
        "rules.ai_localizer.studio.tag.base": "原生",
        "rules.ai_localizer.studio.tag.ai_added": "扩展",
        "rules.ai_localizer.studio.actions_header": "执行动作",
        "rules.ai_localizer.studio.stop_processing": "命中后停止继续执行后续规则",

        // Tab 2: Live Dry-Run & Policy Doc
        "rules.ai_localizer.studio.dry_run.summary": "在当前收件箱中共命中 %lld 封样本邮件",
        "rules.ai_localizer.studio.dry_run.rerun": "重新演练",
        "rules.ai_localizer.studio.dry_run.empty": "当前收件箱暂无命中样本——可尝试勾选更多语种包或切换匹配条件。",
        "rules.ai_localizer.studio.dry_run.fp_badge": "疑似误伤提醒",
        "rules.ai_localizer.studio.dry_run.safe_badge": "精准命中",
        "rules.ai_localizer.studio.dry_run.matched_terms": "命中条件：",
        "rules.ai_localizer.studio.doc.header": "7 语种团队共享规则策略文档",
        "rules.ai_localizer.studio.doc.language": "文档语种",
        "rules.ai_localizer.studio.doc.ai_polish": "AI 润色文档",
        "rules.ai_localizer.studio.doc.polishing": "润色中…",
        "rules.ai_localizer.studio.doc.copy": "复制 Markdown",
        "rules.ai_localizer.studio.doc.copied": "已复制策略文档 Markdown",

        // Studio Footer & Feedback
        "rules.ai_localizer.studio.close": "完成",
        "rules.ai_localizer.status.installed": "已成功安装多语种规则「%@」",
        "rules.ai_localizer.status.opened_editor": "已将多语种规则草案载入规则编辑器",
        "rules.ai_localizer.error.save_failed": "保存多语种规则失败：%@",
        "rules.ai_localizer.error.ai_fallback": "实时 AI 暂不可用，已切换为确定性 7 语种扩展（%@）。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? zhHansTable[key] ?? key
    }

    public static func formatted(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
