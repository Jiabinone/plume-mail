import Foundation
import PlumeModels

public enum ComposeMarkdownAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose_md_ai.mode.source": "Source",
        "compose_md_ai.mode.translated": "Translated",
        "compose_md_ai.mode.interleaved_bilingual": "Bilingual",

        "compose_md_ai.tone.executive": "Executive",
        "compose_md_ai.tone.technical": "Technical",
        "compose_md_ai.tone.warm": "Warm",
        "compose_md_ai.tone.concise": "Concise",

        "compose_md_ai.block.heading": "Heading",
        "compose_md_ai.block.paragraph": "Paragraph",
        "compose_md_ai.block.list_item": "List Item",
        "compose_md_ai.block.blockquote": "Quote",
        "compose_md_ai.block.code_block": "Code Block",
        "compose_md_ai.block.table": "Table",
        "compose_md_ai.block.divider": "Divider",
        "compose_md_ai.block.frozen_badge": "Frozen Verbatim",
        "compose_md_ai.block.source_label": "Source",
        "compose_md_ai.block.translated_label": "Translation",

        "compose_md_ai.header.translate": "Translate",
        "compose_md_ai.header.translating": "Translating...",
        "compose_md_ai.header.studio": "AI Bilingual Studio",
        "compose_md_ai.header.studio_short": "Studio",
        "compose_md_ai.header.target_lang_help": "Select target translation language",
        "compose_md_ai.header.translate_help": "Run structure-preserving AI translation for this Markdown draft",
        "compose_md_ai.header.studio_help": "Open Markdown Bilingual Translator Studio",

        "compose_md_ai.integrity.clean": "Integrity OK",
        "compose_md_ai.integrity.issues_fmt": "%lld Check",
        "compose_md_ai.status.stale": "Draft edited since last translation",
        "compose_md_ai.status.refresh": "Refresh",
        "compose_md_ai.status.glossary_fmt": "%lld glossary",
        "compose_md_ai.status.error_fmt": "Fallback active: %@",

        "compose_md_ai.badge.cached": "Cached",
        "compose_md_ai.badge.live_local_fmt": "Local AI · %@",
        "compose_md_ai.badge.live_cloud_fmt": "Cloud AI · %@",
        "compose_md_ai.badge.demo": "Demo",
        "compose_md_ai.badge.fallback": "Local Structural",

        "compose_md_ai.banner.privacy_title": "Local-Only Privacy Mode Active",
        "compose_md_ai.banner.privacy_subtitle": "Cloud AI endpoints are blocked for compose translation. Structure-preserving local fallback remains active.",
        "compose_md_ai.banner.disabled_title": "Enable AI for Live Bilingual Markdown Translation",
        "compose_md_ai.banner.disabled_subtitle": "Deterministic block segmentation, code-fence freezing, and syntax/fact guards remain active. Configure AI in Settings for live Responses API translation.",
        "compose_md_ai.banner.open_settings": "Open AI Settings",

        "compose_md_ai.sheet.title": "Markdown Bilingual Translator Studio",
        "compose_md_ai.sheet.subtitle": "Structure-preserving AST translation, code/URL/number guard, and interleaved bilingual synthesis",
        "compose_md_ai.sheet.done": "Done",
        "compose_md_ai.sheet.target_language": "Target",
        "compose_md_ai.sheet.tone": "Register",
        "compose_md_ai.sheet.run_ai": "Translate with AI",
        "compose_md_ai.sheet.running_ai": "Translating...",
        "compose_md_ai.sheet.load_demo": "Load Demo Draft",
        "compose_md_ai.sheet.tab_diff": "Parallel Blocks",
        "compose_md_ai.sheet.tab_interleaved": "Interleaved Preview",
        "compose_md_ai.sheet.empty_title": "No Markdown Content Yet",
        "compose_md_ai.sheet.empty_subtitle": "Write Markdown in the compose editor or load the demo draft with headings, tables, links, numbers, and fenced code.",

        "compose_md_ai.guard.title": "Markdown Syntax & Fact Guard",
        "compose_md_ai.guard.fences": "Code Fences",
        "compose_md_ai.guard.urls": "URLs",
        "compose_md_ai.guard.numbers": "Numbers & Dates",
        "compose_md_ai.guard.headings": "Headings",
        "compose_md_ai.guard.all_preserved": "All code fences, URLs, headings, and numeric facts are preserved verbatim.",
        "compose_md_ai.guard.missing_urls_fmt": "Missing URLs: %@",
        "compose_md_ai.guard.missing_numbers_fmt": "Missing numbers/tokens: %@",
        "compose_md_ai.guard.fence_mismatch_fmt": "Code fence mismatch (%lld vs %lld)",
        "compose_md_ai.guard.heading_mismatch_fmt": "Heading count mismatch (%lld vs %lld)",

        "compose_md_ai.polish.tldr_title": "TL;DR Callout Banner",
        "compose_md_ai.polish.tldr_include": "Include in Output",
        "compose_md_ai.polish.tldr_prepend_now": "Prepend TL;DR to Draft",
        "compose_md_ai.polish.tldr_empty": "Run translation to synthesize a concise TL;DR callout.",
        "compose_md_ai.polish.suggestions_title": "Structural Readability Polish",
        "compose_md_ai.polish.suggestions_empty": "Markdown structure is clean and scannable.",

        "compose_md_ai.footer.copied": "Copied",
        "compose_md_ai.footer.copy_bilingual": "Copy Bilingual Markdown",
        "compose_md_ai.footer.insert_interleaved": "Insert Interleaved Bilingual",
        "compose_md_ai.footer.replace_translation": "Replace Draft with Translation",

        "compose_md_ai.suggest.add_tldr": "Consider prepending a 1–2 line TL;DR blockquote so international executives can grasp key metrics before scrolling.",
        "compose_md_ai.suggest.split_long_para": "At least one paragraph exceeds 260 characters; split it into bullet points for faster cross-language scanning.",
        "compose_md_ai.suggest.add_heading": "Add a top-level Markdown heading (##) to anchor the bilingual section hierarchy.",
        "compose_md_ai.suggest.code_fences_locked_fmt": "Frozen %lld fenced code block(s) verbatim so commands and snippets stay 100%% executable.",
        "compose_md_ai.suggest.links_preserved_fmt": "Verified %lld outbound Markdown/URL reference(s) and numeric tokens across blocks.",
    ]

    public static let zhHansTable: [String: String] = [
        "compose_md_ai.mode.source": "原文",
        "compose_md_ai.mode.translated": "译文",
        "compose_md_ai.mode.interleaved_bilingual": "双语对照",

        "compose_md_ai.tone.executive": "高管汇报",
        "compose_md_ai.tone.technical": "技术严谨",
        "compose_md_ai.tone.warm": "温和商务",
        "compose_md_ai.tone.concise": "精炼直达",

        "compose_md_ai.block.heading": "标题",
        "compose_md_ai.block.paragraph": "正文段落",
        "compose_md_ai.block.list_item": "列表项",
        "compose_md_ai.block.blockquote": "引用块",
        "compose_md_ai.block.code_block": "代码块",
        "compose_md_ai.block.table": "表格",
        "compose_md_ai.block.divider": "分割线",
        "compose_md_ai.block.frozen_badge": "原文冻结",
        "compose_md_ai.block.source_label": "原文",
        "compose_md_ai.block.translated_label": "译文",

        "compose_md_ai.header.translate": "AI 翻译",
        "compose_md_ai.header.translating": "翻译中...",
        "compose_md_ai.header.studio": "AI 双语工作室",
        "compose_md_ai.header.studio_short": "工作室",
        "compose_md_ai.header.target_lang_help": "选择目标翻译语言",
        "compose_md_ai.header.translate_help": "对该 Markdown 草稿执行结构保真 AI 翻译",
        "compose_md_ai.header.studio_help": "打开 Markdown 双语分栏与结构保真翻译工作室",

        "compose_md_ai.integrity.clean": "结构数值保真",
        "compose_md_ai.integrity.issues_fmt": "%lld 项待核",
        "compose_md_ai.status.stale": "草稿已修改，建议刷新译文",
        "compose_md_ai.status.refresh": "刷新",
        "compose_md_ai.status.glossary_fmt": "锁定 %lld 条术语",
        "compose_md_ai.status.error_fmt": "已启用本地回退：%@",

        "compose_md_ai.badge.cached": "已缓存",
        "compose_md_ai.badge.live_local_fmt": "本地 AI · %@",
        "compose_md_ai.badge.live_cloud_fmt": "云端 AI · %@",
        "compose_md_ai.badge.demo": "演示模式",
        "compose_md_ai.badge.fallback": "本地结构保真",

        "compose_md_ai.banner.privacy_title": "已开启「仅本地翻译」隐私保护",
        "compose_md_ai.banner.privacy_subtitle": "写信翻译已阻止发送到云端模型接口，当前继续采用本地结构保真与护栏校验。",
        "compose_md_ai.banner.disabled_title": "启用 AI 以获得实时母语级双语翻译",
        "compose_md_ai.banner.disabled_subtitle": "确定性 Markdown 分块、代码块冻结与语法数值校验仍完整可用；在「设置 → AI」启用后可调用 Responses API。",
        "compose_md_ai.banner.open_settings": "打开 AI 设置",

        "compose_md_ai.sheet.title": "Markdown 双语翻译工作室",
        "compose_md_ai.sheet.subtitle": "结构保真 AST 分块翻译、代码/链接/数值护栏与双语对照正文合成",
        "compose_md_ai.sheet.done": "完成",
        "compose_md_ai.sheet.target_language": "目标语言",
        "compose_md_ai.sheet.tone": "语气风格",
        "compose_md_ai.sheet.run_ai": "AI 结构化翻译",
        "compose_md_ai.sheet.running_ai": "正在翻译...",
        "compose_md_ai.sheet.load_demo": "载入演示草稿",
        "compose_md_ai.sheet.tab_diff": "分块对照",
        "compose_md_ai.sheet.tab_interleaved": "双语对照预览",
        "compose_md_ai.sheet.empty_title": "当前写信正文为空",
        "compose_md_ai.sheet.empty_subtitle": "请先在写信区输入 Markdown 内容，或载入包含标题、表格、链接、数值与代码块的演示草稿。",

        "compose_md_ai.guard.title": "Markdown 语法与事实护栏",
        "compose_md_ai.guard.fences": "代码块",
        "compose_md_ai.guard.urls": "链接",
        "compose_md_ai.guard.numbers": "数值与日期",
        "compose_md_ai.guard.headings": "标题层级",
        "compose_md_ai.guard.all_preserved": "所有代码块、链接、标题层级与关键数值均已原样保留。",
        "compose_md_ai.guard.missing_urls_fmt": "缺失链接：%@",
        "compose_md_ai.guard.missing_numbers_fmt": "缺失数值/标记：%@",
        "compose_md_ai.guard.fence_mismatch_fmt": "代码块数量不一致（%lld vs %lld）",
        "compose_md_ai.guard.heading_mismatch_fmt": "标题数量不一致（%lld vs %lld）",

        "compose_md_ai.polish.tldr_title": "TL;DR 摘要导读框",
        "compose_md_ai.polish.tldr_include": "写入输出正文",
        "compose_md_ai.polish.tldr_prepend_now": "前置插入到草稿",
        "compose_md_ai.polish.tldr_empty": "运行翻译后将生成精炼的 TL;DR 导读摘要框。",
        "compose_md_ai.polish.suggestions_title": "结构可读性润色建议",
        "compose_md_ai.polish.suggestions_empty": "当前 Markdown 结构清晰、层次均衡。",

        "compose_md_ai.footer.copied": "已复制",
        "compose_md_ai.footer.copy_bilingual": "复制双语 Markdown",
        "compose_md_ai.footer.insert_interleaved": "插入双语对照正文",
        "compose_md_ai.footer.replace_translation": "用译文替换草稿",

        "compose_md_ai.suggest.add_tldr": "建议在正文顶部加入 1–2 句 TL;DR 引用摘要框，方便跨国高管快速掌握关键指标。",
        "compose_md_ai.suggest.split_long_para": "存在超过 260 字符的长段落，建议拆分为要点列表以提升跨语言扫读效率。",
        "compose_md_ai.suggest.add_heading": "建议补充二级标题（##），强化双语对照时的视觉锚点与层次感。",
        "compose_md_ai.suggest.code_fences_locked_fmt": "已原文冻结 %lld 处代码块，确保命令与代码片段 100%% 可执行不被误译。",
        "compose_md_ai.suggest.links_preserved_fmt": "已校验 %lld 条链接与关键数值标记在译文中完整保留。",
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
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
