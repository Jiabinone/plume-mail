import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Image EXIF & Visual Privacy AI Bilingual Auditor & Safe-Share Clearance Studio.
public enum ImageExifAiAuditorL10n: Sendable {
    public static let enTable: [String: String] = [
        "image_exif_ai.header.toggle": "AI Privacy Audit",
        "image_exif_ai.header.toggle_help": "Open Image EXIF AI Privacy Auditor, Bilingual Tag Translator & Safe-Share Clearance Studio",

        "image_exif_ai.drawer.title": "EXIF AI Privacy Auditor",
        "image_exif_ai.drawer.language_label": "Target output language",
        "image_exif_ai.drawer.refresh_help": "Re-run EXIF AI analysis (bypass cache)",
        "image_exif_ai.drawer.close_help": "Collapse AI Privacy Auditor drawer",
        "image_exif_ai.drawer.zero_pixel_badge": "Zero-Pixel Metadata Only",

        "image_exif_ai.tab.audit": "Privacy Audit",
        "image_exif_ai.tab.bilingual_tags": "Bilingual Tags",

        "image_exif_ai.badge.cached": "Cached",
        "image_exif_ai.badge.demo": "Demo",
        "image_exif_ai.badge.local": "Local Heuristic",
        "image_exif_ai.badge.live": "Live AI",

        "image_exif_ai.ai_disabled.banner": "Cloud AI is off — showing deterministic local EXIF privacy diagnostics. Enable Cloud AI in Settings for live bilingual risk narration & tag translation.",
        "image_exif_ai.ai_disabled.open_settings": "Open AI Settings…",

        "image_exif_ai.verdict.clear_to_share": "Clear to Share",
        "image_exif_ai.verdict.scrub_before_external_share": "Scrub Before External Share",
        "image_exif_ai.verdict.high_risk_hold": "High-Risk Hold",

        "image_exif_ai.severity.low": "Low",
        "image_exif_ai.severity.medium": "Medium",
        "image_exif_ai.severity.high": "High",

        "image_exif_ai.vector.geolocation_gps": "GPS & Geolocation",
        "image_exif_ai.vector.device_fingerprint": "Device & Lens Fingerprint",
        "image_exif_ai.vector.editing_trail": "Editing Software Trail",
        "image_exif_ai.vector.iptc_xmp_text": "IPTC / XMP Attribution",
        "image_exif_ai.vector.timestamp_timezone": "Capture Time & Timezone",

        "image_exif_ai.audit.loading": "Auditing EXIF, GPS & XMP metadata…",
        "image_exif_ai.audit.empty": "Run zero-pixel AI privacy diagnostics on this image's GPS, device serials, timestamps, and IPTC/XMP tags.",
        "image_exif_ai.audit.run_now": "Run EXIF AI Audit",
        "image_exif_ai.audit.retry": "Retry",
        "image_exif_ai.audit.score_label": "EXIF Exposure Score",
        "image_exif_ai.audit.score_value": "%lld/100",
        "image_exif_ai.audit.summary_heading": "Geolocation & OPSEC Diagnosis",
        "image_exif_ai.audit.preset_heading": "AI Recommended Scrub Preset",
        "image_exif_ai.audit.apply_preset": "Apply AI Scrub Preset",
        "image_exif_ai.audit.preset_applied": "Preset Applied",
        "image_exif_ai.audit.undo_preset": "Undo",
        "image_exif_ai.audit.findings_heading": "Leak Vectors (%lld)",
        "image_exif_ai.audit.findings_empty": "No residual EXIF, GPS, or serial fingerprint exposures remain.",

        "image_exif_ai.bilingual.loading": "Translating IPTC / XMP / EXIF tags…",
        "image_exif_ai.bilingual.empty": "Translate descriptive IPTC, XMP, and EXIF captions, copyright notices, and creator tags side-by-side.",
        "image_exif_ai.bilingual.run_now": "Translate Image Tags",
        "image_exif_ai.bilingual.none_found": "No translatable IPTC, XMP, or descriptive EXIF tags were found in this image.",
        "image_exif_ai.bilingual.glossary_badge": "%lld glossary rule(s)",
        "image_exif_ai.bilingual.original_label": "Original",
        "image_exif_ai.bilingual.translated_label": "Translated (%@)",
        "image_exif_ai.bilingual.sensitive_tag": "Sensitive",
        "image_exif_ai.bilingual.copy_item": "Copy bilingual tag pair",

        "image_exif_ai.footer.copy_markdown": "Copy Audit Markdown",
        "image_exif_ai.footer.clearance_studio": "Clearance Studio…",
        "image_exif_ai.feedback.applied_preset": "Applied AI recommended EXIF scrub preset",
        "image_exif_ai.feedback.undone_preset": "Restored previous EXIF scrub settings",
        "image_exif_ai.feedback.copied_markdown": "Copied Bilingual EXIF Privacy Audit Markdown to clipboard",
        "image_exif_ai.feedback.copied_tag": "Copied bilingual tag pair to clipboard",
        "image_exif_ai.error.generic": "EXIF AI Privacy Auditor failed: %@",

        "image_exif_ai.clearance.title": "Safe-Share Clearance & Cover-Note Studio",
        "image_exif_ai.clearance.subtitle": "Cross-language photo clearance memos with live back-translation & GPS/serial Fact Guard",
        "image_exif_ai.clearance.close": "Close",
        "image_exif_ai.clearance.audience_heading": "Recipient Audience",
        "image_exif_ai.clearance.audience.external_client": "External Client",
        "image_exif_ai.clearance.audience.external_client.desc": "Polite delivery note confirming sanitized photo & stripped EXIF/GPS",
        "image_exif_ai.clearance.audience.legal_compliance": "Legal & Compliance",
        "image_exif_ai.clearance.audience.legal_compliance.desc": "Formal clearance attestation citing dimensions, GPS status & tag count",
        "image_exif_ai.clearance.audience.press_media": "Press & Media",
        "image_exif_ai.clearance.audience.press_media.desc": "Share press-ready visual confirming credit attribution without device/GPS leaks",
        "image_exif_ai.clearance.audience.internal_team": "Internal Team",
        "image_exif_ai.clearance.audience.internal_team.desc": "Internal security & ops handoff summarizing EXIF risk audit",

        "image_exif_ai.clearance.language_heading": "Recipient Language",
        "image_exif_ai.clearance.instruction_heading": "Additional Instructions (Optional)",
        "image_exif_ai.clearance.instruction_placeholder": "e.g. Confirm bridge site survey milestone or NDA project code…",
        "image_exif_ai.clearance.generate": "Generate Clearance Notice",
        "image_exif_ai.clearance.regenerate": "Regenerate Notice",
        "image_exif_ai.clearance.generating": "Drafting clearance memo & verifying Fact Guard…",

        "image_exif_ai.clearance.draft_heading": "Clearance Draft (%@)",
        "image_exif_ai.clearance.recipient_label": "Recipient",
        "image_exif_ai.clearance.recipient_placeholder": "partner@client.com (optional)",
        "image_exif_ai.clearance.subject_label": "Subject",
        "image_exif_ai.clearance.body_label": "Notice Body",
        "image_exif_ai.clearance.back_heading": "Back-Translation Verification (%@)",
        "image_exif_ai.clearance.back_hint": "Verify exact meaning before sending",

        "image_exif_ai.clearance.guard_heading": "Photo Fact Guard & Zero-Leak Check",
        "image_exif_ai.clearance.guard_clean": "Verified Clean",
        "image_exif_ai.clearance.guard_attention": "Review Warnings",
        "image_exif_ai.clearance.guard_preserved": "Verified: %@",
        "image_exif_ai.clearance.guard_missing": "Missing: %@",
        "image_exif_ai.clearance.guard_leaked": "GPS / Serial Leak: %@",
        "image_exif_ai.clearance.guard_external_safe": "Zero raw GPS coordinates or serials leaked",

        "image_exif_ai.clearance.copy_markdown": "Copy Markdown Report",
        "image_exif_ai.clearance.copy_notice": "Copy Notice",
        "image_exif_ai.clearance.open_compose": "Scrub & Open Clean Draft in Compose",
        "image_exif_ai.clearance.copied_notice": "Copied clearance notice to clipboard",
        "image_exif_ai.clearance.copied_markdown": "Copied Markdown clearance report to clipboard",
        "image_exif_ai.clearance.toast_compose": "Attached clean scrubbed image & loaded clearance draft into Compose",

        "image_exif_ai.report.title": "AI Bilingual Image EXIF & Visual Privacy Clearance Report",
        "image_exif_ai.report.verdict": "Privacy Verdict",
        "image_exif_ai.report.score": "Exposure Score",
        "image_exif_ai.report.summary": "Executive Diagnosis",
        "image_exif_ai.report.findings": "Diagnosed Leak Vectors",
        "image_exif_ai.report.bilingual": "Bilingual IPTC / XMP / EXIF Tags",
        "image_exif_ai.report.scrub_delta": "Scrub Verification",
    ]

    public static let zhHansTable: [String: String] = [
        "image_exif_ai.header.toggle": "AI 隐私鉴证",
        "image_exif_ai.header.toggle_help": "打开图片 EXIF 隐私 AI 双语鉴证官、标签翻译与安全外发清关工作室",

        "image_exif_ai.drawer.title": "EXIF AI 隐私鉴证官",
        "image_exif_ai.drawer.language_label": "目标输出语言",
        "image_exif_ai.drawer.refresh_help": "重新运行 EXIF AI 鉴证（跳过缓存）",
        "image_exif_ai.drawer.close_help": "收起 AI 隐私鉴证抽屉",
        "image_exif_ai.drawer.zero_pixel_badge": "零像素外传 · 仅结构化元数据",

        "image_exif_ai.tab.audit": "风险鉴证",
        "image_exif_ai.tab.bilingual_tags": "双语标签",

        "image_exif_ai.badge.cached": "已缓存",
        "image_exif_ai.badge.demo": "演示样本",
        "image_exif_ai.badge.local": "本地启发式",
        "image_exif_ai.badge.live": "云端 AI",

        "image_exif_ai.ai_disabled.banner": "云端 AI 未开启 — 当前显示确定性本地 EXIF 隐私诊断。前往「设置 → AI」启用模型以获取实时双语风险叙事与标签翻译。",
        "image_exif_ai.ai_disabled.open_settings": "打开 AI 设置…",

        "image_exif_ai.verdict.clear_to_share": "可安全外发",
        "image_exif_ai.verdict.scrub_before_external_share": "外发前建议脱敏",
        "image_exif_ai.verdict.high_risk_hold": "高风险暂缓外发",

        "image_exif_ai.severity.low": "低风险",
        "image_exif_ai.severity.medium": "中风险",
        "image_exif_ai.severity.high": "高风险",

        "image_exif_ai.vector.geolocation_gps": "GPS 与地理位置暴露",
        "image_exif_ai.vector.device_fingerprint": "设备与镜头序列指纹",
        "image_exif_ai.vector.editing_trail": "编辑软件与处理轨迹",
        "image_exif_ai.vector.iptc_xmp_text": "IPTC / XMP 文本与署名",
        "image_exif_ai.vector.timestamp_timezone": "拍摄时间与时区关联",

        "image_exif_ai.audit.loading": "正在审计 EXIF、GPS 与 XMP 元数据…",
        "image_exif_ai.audit.empty": "在不上传任何像素的前提下，对图片的 GPS 坐标、设备序列号、时间戳及 IPTC/XMP 标签进行 AI 隐私鉴证。",
        "image_exif_ai.audit.run_now": "运行 EXIF AI 鉴证",
        "image_exif_ai.audit.retry": "重试",
        "image_exif_ai.audit.score_label": "EXIF 风险曝光分",
        "image_exif_ai.audit.score_value": "%lld/100",
        "image_exif_ai.audit.summary_heading": "地理坐标与设备指纹诊断",
        "image_exif_ai.audit.preset_heading": "AI 推荐脱敏预设",
        "image_exif_ai.audit.apply_preset": "一键应用 AI 脱敏预设",
        "image_exif_ai.audit.preset_applied": "预设已应用",
        "image_exif_ai.audit.undo_preset": "撤销",
        "image_exif_ai.audit.findings_heading": "隐私泄露向量（%lld）",
        "image_exif_ai.audit.findings_empty": "未检测到残留的 EXIF、GPS 或设备序列号泄露风险。",

        "image_exif_ai.bilingual.loading": "正在双语翻译 IPTC / XMP / EXIF 标签…",
        "image_exif_ai.bilingual.empty": "并排双语对照翻译外语 IPTC 图说、版权声明、关键词及 EXIF 备注，避免误发内部描述。",
        "image_exif_ai.bilingual.run_now": "双语翻译图片标签",
        "image_exif_ai.bilingual.none_found": "该图片中未包含可翻译的 IPTC、XMP 或描述性 EXIF 标签。",
        "image_exif_ai.bilingual.glossary_badge": "已套用 %lld 条术语",
        "image_exif_ai.bilingual.original_label": "原文",
        "image_exif_ai.bilingual.translated_label": "译文（%@）",
        "image_exif_ai.bilingual.sensitive_tag": "敏感标签",
        "image_exif_ai.bilingual.copy_item": "复制该条双语标签",

        "image_exif_ai.footer.copy_markdown": "复制审计 Markdown",
        "image_exif_ai.footer.clearance_studio": "清关说明工作室…",
        "image_exif_ai.feedback.applied_preset": "已应用 AI 推荐的 EXIF 脱敏预设",
        "image_exif_ai.feedback.undone_preset": "已撤销并恢复先前的 EXIF 脱敏选项",
        "image_exif_ai.feedback.copied_markdown": "已复制双语 EXIF 隐私审计 Markdown 到剪贴板",
        "image_exif_ai.feedback.copied_tag": "已复制双语标签对照到剪贴板",
        "image_exif_ai.error.generic": "EXIF AI 隐私鉴证失败：%@",

        "image_exif_ai.clearance.title": "图片安全外发清关工作室",
        "image_exif_ai.clearance.subtitle": "跨语言外发说明与合规清关函生成，内置母语回译核验及零 GPS/序列号防泄密校验",
        "image_exif_ai.clearance.close": "关闭",
        "image_exif_ai.clearance.audience_heading": "接收对象",
        "image_exif_ai.clearance.audience.external_client": "外部客户",
        "image_exif_ai.clearance.audience.external_client.desc": "礼貌说明图片已完成 EXIF/GPS 隐私脱敏，可安心查收",
        "image_exif_ai.clearance.audience.legal_compliance": "法务与合规",
        "image_exif_ai.clearance.audience.legal_compliance.desc": "正式合规清关证明，精确列明分辨率、GPS 状态与清理标签数",
        "image_exif_ai.clearance.audience.press_media": "媒体与公关",
        "image_exif_ai.clearance.audience.press_media.desc": "提供媒体可用素材说明，保留必要署名同时剥离设备与定位轨迹",
        "image_exif_ai.clearance.audience.internal_team": "内部团队",
        "image_exif_ai.clearance.audience.internal_team.desc": "向内部安全或项目团队同步 EXIF 风险鉴证与脱敏处置摘要",

        "image_exif_ai.clearance.language_heading": "收件人语言",
        "image_exif_ai.clearance.instruction_heading": "补充指令（可选）",
        "image_exif_ai.clearance.instruction_placeholder": "例如：提及跨海大桥现场巡检里程碑或 NDA 编号…",
        "image_exif_ai.clearance.generate": "生成清关说明",
        "image_exif_ai.clearance.regenerate": "重新生成",
        "image_exif_ai.clearance.generating": "正在起草清关说明并执行 Fact Guard 核验…",

        "image_exif_ai.clearance.draft_heading": "外发清关草稿（%@）",
        "image_exif_ai.clearance.recipient_label": "收件人",
        "image_exif_ai.clearance.recipient_placeholder": "partner@client.com（可选）",
        "image_exif_ai.clearance.subject_label": "邮件主题",
        "image_exif_ai.clearance.body_label": "说明正文",
        "image_exif_ai.clearance.back_heading": "母语回译核验（%@）",
        "image_exif_ai.clearance.back_hint": "外发前确认语义与措辞准确无误",

        "image_exif_ai.clearance.guard_heading": "图片事实核验 & 零泄露守卫",
        "image_exif_ai.clearance.guard_clean": "校验通过",
        "image_exif_ai.clearance.guard_attention": "存在告警",
        "image_exif_ai.clearance.guard_preserved": "已核验：%@",
        "image_exif_ai.clearance.guard_missing": "缺失事实：%@",
        "image_exif_ai.clearance.guard_leaked": "坐标/序列号回漏：%@",
        "image_exif_ai.clearance.guard_external_safe": "已确认外发草稿零原始 GPS 坐标或设备序列号回漏",

        "image_exif_ai.clearance.copy_markdown": "复制 Markdown 报告",
        "image_exif_ai.clearance.copy_notice": "复制清关说明",
        "image_exif_ai.clearance.open_compose": "脱敏并转入撰写草稿",
        "image_exif_ai.clearance.copied_notice": "已复制外发清关说明到剪贴板",
        "image_exif_ai.clearance.copied_markdown": "已复制 Markdown 清关报告到剪贴板",
        "image_exif_ai.clearance.toast_compose": "已自动附带脱敏纯净图片并载入清关草稿到撰写窗口",

        "image_exif_ai.report.title": "AI 双语图片 EXIF 与视觉隐私清关报告",
        "image_exif_ai.report.verdict": "隐私结论",
        "image_exif_ai.report.score": "风险曝光分",
        "image_exif_ai.report.summary": "综合风险诊断",
        "image_exif_ai.report.findings": "泄露向量明细",
        "image_exif_ai.report.bilingual": "IPTC / XMP / EXIF 双语标签对照",
        "image_exif_ai.report.scrub_delta": "脱敏复检结果",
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
