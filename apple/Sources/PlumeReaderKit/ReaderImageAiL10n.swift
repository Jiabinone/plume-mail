import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Reader Image OCR & AI Bilingual Visual Decoder Studio.
public enum ReaderImageAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "img_ai.trigger.title": "AI Decode",
        "img_ai.trigger.help": "Run local Apple Vision OCR and AI bilingual decoding on this image",

        "img_ai.drawer.title": "Visual Decoder",
        "img_ai.drawer.privacy_badge": "Local Vision OCR · Text-only AI",
        "img_ai.drawer.badge_demo": "Demo",
        "img_ai.drawer.badge_cached": "Cached",
        "img_ai.drawer.regenerate": "Regenerate",
        "img_ai.drawer.regenerate_help": "Re-run AI decoding and translation (bypass 24h cache)",
        "img_ai.drawer.close": "Close Decoder",
        "img_ai.drawer.target_lang_help": "Select target translation language",

        "img_ai.kind.screenshotUi": "UI Screenshot",
        "img_ai.kind.receiptInvoice": "Receipt / Invoice",
        "img_ai.kind.posterFlyer": "Poster / Flyer",
        "img_ai.kind.chartSlide": "Chart / Slide",
        "img_ai.kind.errorLog": "Error / Log",
        "img_ai.kind.documentScan": "Document Scan",
        "img_ai.kind.general": "Visual Image",

        "img_ai.state.running_ocr": "Running on-device Apple Vision OCR…",
        "img_ai.state.running_ai": "Decoding facts & translating blocks…",
        "img_ai.state.empty_ocr_title": "No Readable Text Detected",
        "img_ai.state.empty_ocr_subtitle": "This appears to be a photo without embedded text. If it is a sideways or upside-down scan, rotate the image (R) and rescan.",
        "img_ai.state.rescan_ocr": "Rescan OCR",
        "img_ai.state.ai_disabled_title": "Local OCR Ready · AI Disabled",
        "img_ai.state.ai_disabled_subtitle": "Enable AI in Settings to decode key facts and translate OCR blocks into 7 languages.",
        "img_ai.state.open_ai_settings": "AI Settings…",
        "img_ai.state.error_retry": "Retry Decode",
        "img_ai.state.waiting_image": "Waiting for image to finish loading…",

        "img_ai.section.brief": "Executive Visual Brief",
        "img_ai.section.takeaways": "Key Takeaways",
        "img_ai.section.facts": "Extracted Key Facts",
        "img_ai.section.ocr_blocks": "Segmented OCR & Translation",
        "img_ai.section.raw_ocr": "Local OCR Transcript",

        "img_ai.mode.bilingual": "Bilingual",
        "img_ai.mode.original": "Original",
        "img_ai.mode.translated": "Translated",

        "img_ai.fact_guard.clean": "Fact Guard: %lld token(s) verified",
        "img_ai.fact_guard.warning": "Fact Guard: %lld item(s) to check",
        "img_ai.fact_guard.missing_prefix": "Not echoed: %@",
        "img_ai.fact_guard.invented_prefix": "Unmatched: %@",
        "img_ai.fact.verified_help": "Verified verbatim in local Vision OCR text — click to copy",
        "img_ai.fact.unverified_help": "Inferred from context — verify before quoting; click to copy",

        "img_ai.action.copy_block": "Copy Block",
        "img_ai.action.copy_ocr": "Copy OCR",
        "img_ai.action.copy_markdown": "Copy Markdown",
        "img_ai.action.draft_reply": "Draft Reply",

        "img_ai.feedback.copied_fact": "Copied fact: %@",
        "img_ai.feedback.copied_block": "Copied block #%lld",
        "img_ai.feedback.copied_ocr": "Copied local OCR text",
        "img_ai.feedback.copied_markdown": "Copied bilingual Markdown report",

        "img_ai.reply.title": "Visual Reply Studio",
        "img_ai.reply.subtitle": "Draft a cross-language reply grounded in verified image OCR facts",
        "img_ai.reply.close": "Close",
        "img_ai.reply.intent_label": "Reply Intent",
        "img_ai.reply.tone_label": "Tone",
        "img_ai.reply.lang_label": "Target Language",
        "img_ai.reply.note_label": "Optional Guidance",
        "img_ai.reply.note_placeholder": "e.g., Ask them to resend a clearer crop of line 3…",
        "img_ai.reply.generate": "Generate Draft",
        "img_ai.reply.regenerate": "Regenerate",
        "img_ai.reply.generating": "Drafting image-aware reply & back-translation…",
        "img_ai.reply.subject_label": "Subject",
        "img_ai.reply.body_label": "Reply Body (%@)",
        "img_ai.reply.back_translation_title": "Back-Translation Verification (%@)",
        "img_ai.reply.fact_ok": "OCR Fact Guard: All numbers, dates, and codes match the image",
        "img_ai.reply.fact_warn": "OCR Fact Guard: Verify highlighted numbers/codes before sending",
        "img_ai.reply.copy": "Copy Reply",
        "img_ai.reply.copied": "Copied",
        "img_ai.reply.open_compose": "Open in Compose",
        "img_ai.reply.ai_disabled": "Enable AI in Settings to draft live image-grounded replies.",
        "img_ai.reply.empty_prompt": "Choose an intent and tone, then generate a grounded bilingual reply.",

        "img_ai.reply.intent.acknowledgeConfirm": "Acknowledge & Confirm",
        "img_ai.reply.intent.clarifyDetail": "Clarify Visual Detail",
        "img_ai.reply.intent.reportScreenshotError": "Report Error / Bug",
        "img_ai.reply.intent.shareBilingualSummary": "Share Bilingual Summary",

        "img_ai.reply.tone.warmProfessional": "Warm Professional",
        "img_ai.reply.tone.executiveCrisp": "Executive Crisp",
        "img_ai.reply.tone.technicalConcise": "Technical Concise",
        "img_ai.reply.tone.politeFormal": "Polite Formal",

        "img_ai.export.title": "Visual Decoder Report",
        "img_ai.export.source_image": "Image",
        "img_ai.export.visual_kind": "Category",
        "img_ai.export.summary": "Executive Brief",
        "img_ai.export.facts": "Key Facts",
        "img_ai.export.bilingual_transcript": "Bilingual OCR Transcript",
    ]

    public static let zhHansTable: [String: String] = [
        "img_ai.trigger.title": "AI 图文解码",
        "img_ai.trigger.help": "在本地运行 Apple Vision OCR 并进行 AI 双语解码与事实提取",

        "img_ai.drawer.title": "图文解码台",
        "img_ai.drawer.privacy_badge": "本地 Vision OCR · 仅传文本",
        "img_ai.drawer.badge_demo": "演示",
        "img_ai.drawer.badge_cached": "已缓存",
        "img_ai.drawer.regenerate": "重新解码",
        "img_ai.drawer.regenerate_help": "绕过 24 小时缓存重新生成 AI 解码与双语翻译",
        "img_ai.drawer.close": "关闭解码台",
        "img_ai.drawer.target_lang_help": "选择目标翻译语言",

        "img_ai.kind.screenshotUi": "界面截图",
        "img_ai.kind.receiptInvoice": "票据 / 发票",
        "img_ai.kind.posterFlyer": "海报 / 传单",
        "img_ai.kind.chartSlide": "图表 / 幻灯片",
        "img_ai.kind.errorLog": "报错 / 日志",
        "img_ai.kind.documentScan": "文档扫描件",
        "img_ai.kind.general": "图文图片",

        "img_ai.state.running_ocr": "正在运行本地 Apple Vision OCR…",
        "img_ai.state.running_ai": "正在提炼核心事实并分段双语翻译…",
        "img_ai.state.empty_ocr_title": "未识别到可读文字",
        "img_ai.state.empty_ocr_subtitle": "该图片似乎是不含文字的纯照片。若是横置或倒置扫描件，可先按 R 旋转图片后重新识别。",
        "img_ai.state.rescan_ocr": "重新识别文字",
        "img_ai.state.ai_disabled_title": "本地 OCR 已就绪 · AI 未启用",
        "img_ai.state.ai_disabled_subtitle": "在设置中启用 AI 后，即可提取关键事实并翻译为 7 种语言。",
        "img_ai.state.open_ai_settings": "打开 AI 设置…",
        "img_ai.state.error_retry": "重试解码",
        "img_ai.state.waiting_image": "等待图片加载完成…",

        "img_ai.section.brief": "核心图文摘要",
        "img_ai.section.takeaways": "要点提炼",
        "img_ai.section.facts": "提取关键事实",
        "img_ai.section.ocr_blocks": "分段 OCR 与双语对照",
        "img_ai.section.raw_ocr": "本地 OCR 原文",

        "img_ai.mode.bilingual": "双语",
        "img_ai.mode.original": "原文",
        "img_ai.mode.translated": "译文",

        "img_ai.fact_guard.clean": "事实核验：已校验 %lld 项关键标记",
        "img_ai.fact_guard.warning": "事实核验：%lld 项需人工复核",
        "img_ai.fact_guard.missing_prefix": "摘要未覆盖：%@",
        "img_ai.fact_guard.invented_prefix": "原文未出现：%@",
        "img_ai.fact.verified_help": "已在本地 Vision OCR 原文中精确核验，点击即可复制",
        "img_ai.fact.unverified_help": "由上下文推断，引用前请核对，点击可复制",

        "img_ai.action.copy_block": "复制分段",
        "img_ai.action.copy_ocr": "复制 OCR 原文",
        "img_ai.action.copy_markdown": "复制双语 Markdown",
        "img_ai.action.draft_reply": "生成回复",

        "img_ai.feedback.copied_fact": "已复制事实：%@",
        "img_ai.feedback.copied_block": "已复制第 #%lld 段",
        "img_ai.feedback.copied_ocr": "已复制本地 OCR 原文",
        "img_ai.feedback.copied_markdown": "已复制双语 Markdown 解码报告",

        "img_ai.reply.title": "图文回复工作室",
        "img_ai.reply.subtitle": "基于图片 OCR 核验事实起草跨语言邮件回复",
        "img_ai.reply.close": "关闭",
        "img_ai.reply.intent_label": "回复意图",
        "img_ai.reply.tone_label": "语气风格",
        "img_ai.reply.lang_label": "目标语言",
        "img_ai.reply.note_label": "补充说明（可选）",
        "img_ai.reply.note_placeholder": "例如：请对方补充第 3 行的清晰截图…",
        "img_ai.reply.generate": "生成回复草稿",
        "img_ai.reply.regenerate": "重新生成",
        "img_ai.reply.generating": "正在结合图片事实生成回复与回译核验…",
        "img_ai.reply.subject_label": "邮件主题",
        "img_ai.reply.body_label": "回复正文（%@）",
        "img_ai.reply.back_translation_title": "母语回译核验（%@）",
        "img_ai.reply.fact_ok": "OCR 事实核验通过：所有金额、日期与编号均与图片一致",
        "img_ai.reply.fact_warn": "OCR 事实核验提示：发送前请核对差异编号或数值",
        "img_ai.reply.copy": "复制回复",
        "img_ai.reply.copied": "已复制",
        "img_ai.reply.open_compose": "在写信窗口打开",
        "img_ai.reply.ai_disabled": "启用 AI 设置后即可结合图片内容生成真实跨语言回复。",
        "img_ai.reply.empty_prompt": "选择意图与语气，一键生成基于图片事实的双语回复。",

        "img_ai.reply.intent.acknowledgeConfirm": "确认与回执",
        "img_ai.reply.intent.clarifyDetail": "核实图片细节",
        "img_ai.reply.intent.reportScreenshotError": "反馈报错 / 异常",
        "img_ai.reply.intent.shareBilingualSummary": "分享双语摘要",

        "img_ai.reply.tone.warmProfessional": "温和专业",
        "img_ai.reply.tone.executiveCrisp": "高管精炼",
        "img_ai.reply.tone.technicalConcise": "技术精准",
        "img_ai.reply.tone.politeFormal": "礼貌正式",

        "img_ai.export.title": "图片双语解码报告",
        "img_ai.export.source_image": "图片名称",
        "img_ai.export.visual_kind": "图片类型",
        "img_ai.export.summary": "核心摘要",
        "img_ai.export.facts": "关键事实",
        "img_ai.export.bilingual_transcript": "分段 OCR 与双语对照",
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
