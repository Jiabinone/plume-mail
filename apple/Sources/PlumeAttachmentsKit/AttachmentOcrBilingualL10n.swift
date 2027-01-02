import Foundation

public enum AttachmentOcrBilingualL10n: Sendable {
    public static let enTable: [String: String] = [
        "ocr_studio.hub.button": "OCR Bilingual Scan",
        "ocr_studio.hub.button_help": "Run multilingual Apple Vision OCR, clean recognition noise, and translate side-by-side with Fact-Guard",

        "ocr_studio.sheet.title": "Vision OCR Bilingual Studio",
        "ocr_studio.sheet.subtitle": "On-device Apple Vision OCR + AI Artifact Repair & Glossary-Locked Translation",
        "ocr_studio.action.close": "Close",
        "ocr_studio.action.run_scan": "Run OCR & Translate",
        "ocr_studio.action.rescan": "Re-Scan & Translate",
        "ocr_studio.action.scanning": "Scanning…",
        "ocr_studio.action.open_settings": "Open AI Settings",
        "ocr_studio.action.copy_markdown": "Copy Bilingual Markdown",
        "ocr_studio.action.open_reply_draft": "Open Cross-Language Reply Draft",
        "ocr_studio.action.copy_segment": "Copy segment",
        "ocr_studio.action.copy_ocr": "Copy Cleaned OCR",
        "ocr_studio.action.ask": "Ask",
        "ocr_studio.action.clear_qa": "Clear",

        "ocr_studio.preset.label": "OCR Language",
        "ocr_studio.preset.auto_multilingual": "Auto Multilingual (CJK + EU)",
        "ocr_studio.preset.cjk_english": "Chinese + English",
        "ocr_studio.preset.japanese": "Japanese + English",
        "ocr_studio.preset.korean": "Korean + English",
        "ocr_studio.preset.european": "English + DE / FR / ES",
        "ocr_studio.preset.de_fr_es": "German / French / Spanish",

        "ocr_studio.control.target_lang": "Target",
        "ocr_studio.control.tone": "Register",

        "ocr_studio.badge.vision_local": "Vision OCR · On-Device",
        "ocr_studio.badge.demo_ai": "Demo AI",
        "ocr_studio.badge.local_ai": "Local AI · %@",
        "ocr_studio.badge.cloud_ai": "Cloud AI · %@",
        "ocr_studio.badge.local_only_blocked": "Cloud AI Blocked (Local-Only)",
        "ocr_studio.badge.ai_disabled": "AI Off (OCR Only)",
        "ocr_studio.badge.source_lang": "Source: %@",
        "ocr_studio.badge.pages_confidence": "%lld/%lld pages · %lld%% conf.",
        "ocr_studio.badge.glossary_active": "%lld glossary locks",

        "ocr_studio.banner.local_only_blocked": "Privacy Settings restrict AI uploads to local endpoints. On-device Vision OCR completed, while cloud AI repair & translation to %@ are blocked.",
        "ocr_studio.banner.ai_disabled": "AI Assistant is turned off. On-device Vision OCR text is ready in Raw OCR; enable AI in Settings to repair & translate.",
        "ocr_studio.banner.high_risk": "Automatic scanning is paused because safety checks flagged this file as high risk.",

        "ocr_studio.tab.bilingual": "Bilingual Parallel",
        "ocr_studio.tab.facts": "Key Facts & Fact-Guard",
        "ocr_studio.tab.raw_and_qa": "Raw OCR & Follow-Up",

        "ocr_studio.state.loading_ocr": "Running on-device Apple Vision OCR…",
        "ocr_studio.state.loading_ai": "Repairing OCR artifacts & translating with Glossary Lock…",
        "ocr_studio.state.no_text_title": "No Readable Text Recognized",
        "ocr_studio.state.no_text_body": "Apple Vision OCR did not detect readable text under the current language preset. Try another OCR preset or inspect the attachment directly.",
        "ocr_studio.state.empty_bilingual": "Click \"Run OCR & Translate\" to clean recognition line breaks and generate aligned bilingual segments.",

        "ocr_studio.bilingual.all_pages": "All Pages (%lld)",
        "ocr_studio.bilingual.page_pill": "Page %lld",
        "ocr_studio.bilingual.original_col": "Cleaned OCR Original",
        "ocr_studio.bilingual.translated_col": "Target Translation",
        "ocr_studio.bilingual.glossary_hit": "Locked: %@",
        "ocr_studio.bilingual.page_tag": "P.%lld",

        "ocr_studio.facts.summary_title": "Document Brief & OCR Quality",
        "ocr_studio.facts.confidence_note": "OCR Assessment",
        "ocr_studio.facts.guard_title": "Fact-Guard Parity Check",
        "ocr_studio.facts.guard_pass": "All %lld detected numbers, dates, IDs, and emails preserved accurately.",
        "ocr_studio.facts.guard_warn": "%lld factual token(s) missing or altered in translation — verify before replying.",
        "ocr_studio.facts.guard_none": "No numeric IDs, dates, amounts, or emails required parity locking.",
        "ocr_studio.facts.guard_checked": "Verified Tokens",
        "ocr_studio.facts.guard_missing": "Missing / Drifted Tokens",
        "ocr_studio.facts.grid_title": "Extracted Structured Fields",
        "ocr_studio.facts.original_val": "OCR Value",
        "ocr_studio.facts.translated_val": "Translated",
        "ocr_studio.facts.actions_title": "Recommended Action Items",
        "ocr_studio.facts.empty": "Run AI repair & translation to populate structured document fields and Fact-Guard verification.",

        "ocr_studio.fact_category.issuer": "Issuer",
        "ocr_studio.fact_category.date": "Date",
        "ocr_studio.fact_category.reference": "Reference ID",
        "ocr_studio.fact_category.amount": "Amount",
        "ocr_studio.fact_category.party": "Party",
        "ocr_studio.fact_category.clause": "Clause",
        "ocr_studio.fact_category.other": "Detail",

        "ocr_studio.raw.cleaned_heading": "Cleaned OCR Text (Editable)",
        "ocr_studio.raw.pages_heading": "Per-Page Vision OCR Metrics",
        "ocr_studio.raw.page_metrics": "Page %lld · %lld lines · %lld%% confidence",
        "ocr_studio.qa.heading": "Document Follow-Up Q&A",
        "ocr_studio.qa.quick_prompts": "Quick Prompts",
        "ocr_studio.qa.placeholder": "Ask about amounts, deadlines, clauses, or discrepancies…",
        "ocr_studio.qa.thinking": "Checking cleaned OCR evidence…",
        "ocr_studio.qa.evidence": "OCR Excerpt",
        "ocr_studio.qa.empty": "Ask a follow-up question grounded strictly in the recognized OCR text.",

        "ocr_studio.footer.privacy_note": "Vision OCR executes 100% locally on your Mac before any AI prompt is built.",
        "ocr_studio.toast.segment_copied": "Copied bilingual segment to clipboard.",
        "ocr_studio.toast.ocr_copied": "Copied cleaned OCR text to clipboard.",
        "ocr_studio.toast.markdown_copied": "Copied bilingual Markdown report to clipboard.",
        "ocr_studio.toast.reply_ready": "Cross-language reply draft opened in Compose.",
        "ocr_studio.error.download_failed": "Failed to load attachment bytes: %@",
        "ocr_studio.error.ai_failed": "AI translation failed: %@",
        "ocr_studio.error.qa_failed": "Follow-up Q&A failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "ocr_studio.hub.button": "OCR 双语扫描",
        "ocr_studio.hub.button_help": "运行多语种 Apple Vision 本地 OCR，AI 修复断行噪点并生成术语锁定双语对照与事实守卫核验",

        "ocr_studio.sheet.title": "Vision OCR 双语扫描工作室",
        "ocr_studio.sheet.subtitle": "本机 Apple Vision OCR + AI 断行噪点修复与术语锁定双语对照翻译",
        "ocr_studio.action.close": "关闭",
        "ocr_studio.action.run_scan": "扫描并双语翻译",
        "ocr_studio.action.rescan": "重新扫描翻译",
        "ocr_studio.action.scanning": "扫描中…",
        "ocr_studio.action.open_settings": "打开 AI 设置",
        "ocr_studio.action.copy_markdown": "复制双语 Markdown",
        "ocr_studio.action.open_reply_draft": "生成跨语种回复草稿",
        "ocr_studio.action.copy_segment": "复制本段",
        "ocr_studio.action.copy_ocr": "复制修复后 OCR",
        "ocr_studio.action.ask": "提问",
        "ocr_studio.action.clear_qa": "清空",

        "ocr_studio.preset.label": "OCR 语种预设",
        "ocr_studio.preset.auto_multilingual": "自动多语种（中日韩 + 欧美）",
        "ocr_studio.preset.cjk_english": "中文 + 英文",
        "ocr_studio.preset.japanese": "日语 + 英文",
        "ocr_studio.preset.korean": "韩语 + 英文",
        "ocr_studio.preset.european": "英文 + 德 / 法 / 西语",
        "ocr_studio.preset.de_fr_es": "德语 / 法语 / 西班牙语",

        "ocr_studio.control.target_lang": "目标语言",
        "ocr_studio.control.tone": "译文语气",

        "ocr_studio.badge.vision_local": "Vision OCR · 本机离线",
        "ocr_studio.badge.demo_ai": "演示 AI",
        "ocr_studio.badge.local_ai": "本地 AI · %@",
        "ocr_studio.badge.cloud_ai": "云端 AI · %@",
        "ocr_studio.badge.local_only_blocked": "云端 AI 已拦截（仅本地模式）",
        "ocr_studio.badge.ai_disabled": "未启用 AI（仅本地 OCR）",
        "ocr_studio.badge.source_lang": "识别语种: %@",
        "ocr_studio.badge.pages_confidence": "%lld/%lld 页 · 置信度 %lld%%",
        "ocr_studio.badge.glossary_active": "%lld 条术语锁定",

        "ocr_studio.banner.local_only_blocked": "隐私设置已开启「仅本地处理」。Apple Vision 已在本机完成 OCR，但已拦截向云端主机 %@ 发送 AI 修复与翻译请求。",
        "ocr_studio.banner.ai_disabled": "AI 助手尚未启用。Apple Vision 已完成本机识别，可在「原始识别与追问」查看文本，或在设置中启用 AI。",
        "ocr_studio.banner.high_risk": "由于安全检测将该附件标记为高风险，已暂停自动扫描与 AI 处理。",

        "ocr_studio.tab.bilingual": "双语对照",
        "ocr_studio.tab.facts": "关键字段与事实守卫",
        "ocr_studio.tab.raw_and_qa": "原始识别与追问",

        "ocr_studio.state.loading_ocr": "正在本机运行 Apple Vision OCR 识别…",
        "ocr_studio.state.loading_ai": "正在修复 OCR 断行噪点并执行术语锁定翻译…",
        "ocr_studio.state.no_text_title": "未识别到可读文本",
        "ocr_studio.state.no_text_body": "当前 OCR 语种预设未能从该附件提取出有效文本，请切换上方语种预设重试或直接预览原文件。",
        "ocr_studio.state.empty_bilingual": "点击「扫描并双语翻译」以修复扫描断行噪点并生成逐段双语对照。",

        "ocr_studio.bilingual.all_pages": "全部页面 (%lld)",
        "ocr_studio.bilingual.page_pill": "第 %lld 页",
        "ocr_studio.bilingual.original_col": "噪点修复后原文",
        "ocr_studio.bilingual.translated_col": "目标语言译文",
        "ocr_studio.bilingual.glossary_hit": "术语锁定: %@",
        "ocr_studio.bilingual.page_tag": "第 %lld 页",

        "ocr_studio.facts.summary_title": "文档摘要与识别质量",
        "ocr_studio.facts.confidence_note": "OCR 质量评估",
        "ocr_studio.facts.guard_title": "Fact-Guard 事实守卫核验",
        "ocr_studio.facts.guard_pass": "已核验 %lld 项关键数字、金额、日期、单号与邮箱，译文 100% 保留无漂移。",
        "ocr_studio.facts.guard_warn": "检测到 %lld 项关键事实字段在译文中缺失或发生变化，回复前请复核。",
        "ocr_studio.facts.guard_none": "未检测到需要强制守卫核验的单号、金额、日期或邮箱。",
        "ocr_studio.facts.guard_checked": "已核验字段",
        "ocr_studio.facts.guard_missing": "缺失或疑似漂移字段",
        "ocr_studio.facts.grid_title": "结构化关键字段",
        "ocr_studio.facts.original_val": "原文提取值",
        "ocr_studio.facts.translated_val": "译文对照",
        "ocr_studio.facts.actions_title": "建议跟进事项",
        "ocr_studio.facts.empty": "运行 AI 修复与翻译后，将在此展示结构化关键字段与事实守卫结果。",

        "ocr_studio.fact_category.issuer": "出具方",
        "ocr_studio.fact_category.date": "日期",
        "ocr_studio.fact_category.reference": "单据编号",
        "ocr_studio.fact_category.amount": "金额",
        "ocr_studio.fact_category.party": "往来主体",
        "ocr_studio.fact_category.clause": "条款",
        "ocr_studio.fact_category.other": "详情",

        "ocr_studio.raw.cleaned_heading": "修复后 OCR 全文（可编辑复制）",
        "ocr_studio.raw.pages_heading": "分页 Vision OCR 指标",
        "ocr_studio.raw.page_metrics": "第 %lld 页 · %lld 行 · 置信度 %lld%%",
        "ocr_studio.qa.heading": "基于 OCR 文本的文档追问",
        "ocr_studio.qa.quick_prompts": "快捷追问",
        "ocr_studio.qa.placeholder": "追问金额、截止日期、合同条款或单据差异…",
        "ocr_studio.qa.thinking": "正在核对 OCR 原文依据…",
        "ocr_studio.qa.evidence": "OCR 原文摘录",
        "ocr_studio.qa.empty": "围绕已识别的 OCR 文本直接提问，回答将严格依据原文生成。",

        "ocr_studio.footer.privacy_note": "Apple Vision OCR 全程在 Mac 本机离线完成，隐私可控。",
        "ocr_studio.toast.segment_copied": "已复制该段双语对照文本。",
        "ocr_studio.toast.ocr_copied": "已复制修复后的 OCR 文本。",
        "ocr_studio.toast.markdown_copied": "已复制双语对照 Markdown 报告。",
        "ocr_studio.toast.reply_ready": "已在写信窗口生成跨语种回复草稿。",
        "ocr_studio.error.download_failed": "加载附件内容失败：%@",
        "ocr_studio.error.ai_failed": "AI 翻译失败：%@",
        "ocr_studio.error.qa_failed": "追问请求失败：%@",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let lower = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        return lower.hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        if resolved == "zh-Hans", let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: resolvedLocaleCode(from: localeCode)), arguments: args)
    }
}
