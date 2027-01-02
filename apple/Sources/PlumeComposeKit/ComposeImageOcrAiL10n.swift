import Foundation
import PlumeModels

/// Symmetric English and Simplified Chinese localization table for
/// Compose Image Attachment Vision OCR Leak Guard & AI Bilingual Clearance Studio.
public enum ComposeImageOcrAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "ocr_ai.severity.safe": "Safe",
        "ocr_ai.severity.caution": "Caution",
        "ocr_ai.severity.high_risk": "High Risk",

        "ocr_ai.category.credential": "Credentials / Token",
        "ocr_ai.category.pii": "Personal Info (PII)",
        "ocr_ai.category.financial": "Financial / NDA",
        "ocr_ai.category.internal_url": "Internal URL",
        "ocr_ai.category.confidential": "Confidential",
        "ocr_ai.category.other": "Other Risk",

        "ocr_ai.lang.auto": "Auto Target",

        "ocr_ai.drawer.title": "Vision OCR Leak Guard",
        "ocr_ai.drawer.badge": "On-Device",
        "ocr_ai.drawer.demo_tag": "Demo OCR",
        "ocr_ai.drawer.scanning": "Scanning image pixels on-device…",
        "ocr_ai.drawer.no_text": "No readable text detected in %lld image(s)",
        "ocr_ai.drawer.lines_summary": "%lld OCR lines · %lld finding(s)",
        "ocr_ai.drawer.lines_clean": "%lld OCR lines · No pixel leaks detected",
        "ocr_ai.drawer.run_guard": "Run OCR + AI Guard",
        "ocr_ai.drawer.running_ai": "Auditing…",
        "ocr_ai.drawer.open_studio": "Open Full Studio",
        "ocr_ai.drawer.ai_ready": "AI Clearance ready · %lld checklist item(s)",

        "ocr_ai.studio.title": "Visual OCR Leak Guard & Bilingual Studio",
        "ocr_ai.studio.subtitle": "On-device Apple Vision text scan · Only extracted OCR text is audited, never raw pixels",
        "ocr_ai.studio.done": "Done",
        "ocr_ai.studio.attachment_picker": "Image",
        "ocr_ai.studio.target_lang": "Target Language",
        "ocr_ai.studio.rescan_audit": "Re-Scan & Audit",
        "ocr_ai.studio.auditing": "Auditing…",
        "ocr_ai.studio.translate_lines": "Translate OCR Lines",
        "ocr_ai.studio.translating": "Translating…",

        "ocr_ai.provenance.ai": "AI Audited · %@",
        "ocr_ai.provenance.local": "Local AI · %@",
        "ocr_ai.provenance.demo": "Demo Fixture",
        "ocr_ai.provenance.offline": "On-Device Scan",

        "ocr_ai.banner.privacy_title": "Local-Only Privacy Mode Active",
        "ocr_ai.banner.privacy_subtitle": "Cloud AI calls are paused for external endpoints. Showing on-device Vision OCR & deterministic leak scan.",
        "ocr_ai.banner.disabled_title": "AI Provider Not Enabled",
        "ocr_ai.banner.disabled_subtitle": "On-device Vision OCR and secret detection remain active; enable AI in Settings for semantic NDA clearance & translation.",
        "ocr_ai.banner.open_settings": "AI Settings",

        "ocr_ai.section.verdict": "Visual Privacy Verdict",
        "ocr_ai.section.findings": "Detected Visual Leak Findings (%lld)",
        "ocr_ai.section.findings_clean": "No sensitive secrets, PII, or internal URLs spotted in extracted pixels.",
        "ocr_ai.section.transcript": "Bilingual OCR Transcript (%lld lines)",
        "ocr_ai.section.transcript_empty": "No legible text was recognized inside this image.",
        "ocr_ai.section.checklist": "Pre-Send Redaction Checklist",
        "ocr_ai.section.cover_note": "Bilingual Safe-Send Cover Note",

        "ocr_ai.transcript.original_col": "Original OCR Line",
        "ocr_ai.transcript.translated_col": "Translated (%@)",
        "ocr_ai.transcript.translate_hint": "Click “Translate OCR Lines” to inspect foreign-language screenshot text side-by-side (Glossary applied).",
        "ocr_ai.transcript.line_prefix": "L%lld",
        "ocr_ai.transcript.glossary_badge": "Glossary · %lld active",

        "ocr_ai.cover.subject_hint": "Suggested Context Line",
        "ocr_ai.cover.target_label": "Recipient Cover Note (%@)",
        "ocr_ai.cover.back_label": "Back-Translation Verification",
        "ocr_ai.cover.copy": "Copy Cover Note",
        "ocr_ai.cover.copied": "Copied",
        "ocr_ai.cover.insert": "Insert into Draft",

        "ocr_ai.finding.line_fmt": "Line %lld",
        "ocr_ai.finding.action_prefix": "Redaction: ",

        "ocr_ai.scan.cred.explanation": "Possible API token, secret, or credential string visible in screenshot pixels.",
        "ocr_ai.scan.cred.action": "Blur or crop out this credential line and rotate the token if already exposed.",
        "ocr_ai.scan.pii_email.explanation": "Email address or personal contact detail exposed in image text.",
        "ocr_ai.scan.pii_email.action": "Mask personal email addresses unless required for the recipient.",
        "ocr_ai.scan.pii_phone.explanation": "Phone number or personal identifier detected in screenshot text.",
        "ocr_ai.scan.pii_phone.action": "Redact personal phone numbers or ID digits before attaching.",
        "ocr_ai.scan.pii_id.explanation": "Government ID, passport, or tax identifier keywords detected in screenshot.",
        "ocr_ai.scan.pii_id.action": "Crop or solidly blackout identity numbers before external delivery.",
        "ocr_ai.scan.financial.explanation": "Internal financial metrics, card/IBAN numbers, or NDA markers found in image.",
        "ocr_ai.scan.financial.action": "Verify recipient clearance or mask sensitive figures and NDA labels.",
        "ocr_ai.scan.internal_url.explanation": "Staging, localhost, or private-network URL exposed in screenshot.",
        "ocr_ai.scan.internal_url.action": "Mask internal hostnames/ports when sending outside the engineering team.",

        "ocr_ai.fallback.summary_high": "High-risk visual content detected in %@ (%lld finding(s)). Mask flagged credentials or personal data before sending.",
        "ocr_ai.fallback.summary_caution": "Review %lld visual caution item(s) in %@ (internal metrics, URLs, or foreign UI labels) before sending externally.",
        "ocr_ai.fallback.summary_safe": "On-device Vision OCR scanned %lld line(s) in %@ with no obvious secret or PII leaks.",
        "ocr_ai.fallback.checklist_high": "Blur or crop all flagged secret/credential lines in the screenshot",
        "ocr_ai.fallback.checklist_scrub": "Strip EXIF/GPS metadata alongside pixel redaction",
        "ocr_ai.fallback.checklist_verify": "Double-check translated foreign-language labels match email context",
        "ocr_ai.fallback.cover_subject": "Cleared visual attachment context: %@",
        "ocr_ai.error_fmt": "AI audit fallback used: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "ocr_ai.severity.safe": "安全",
        "ocr_ai.severity.caution": "需留意",
        "ocr_ai.severity.high_risk": "高风险",

        "ocr_ai.category.credential": "密钥 / 凭据",
        "ocr_ai.category.pii": "个人隐私 (PII)",
        "ocr_ai.category.financial": "财务 / 保密数据",
        "ocr_ai.category.internal_url": "内网 / 测试地址",
        "ocr_ai.category.confidential": "机密标记",
        "ocr_ai.category.other": "其他风险",

        "ocr_ai.lang.auto": "自动目标语言",

        "ocr_ai.drawer.title": "Vision OCR 泄密守卫",
        "ocr_ai.drawer.badge": "端侧识别",
        "ocr_ai.drawer.demo_tag": "演示 OCR",
        "ocr_ai.drawer.scanning": "正在端侧识别图片文字…",
        "ocr_ai.drawer.no_text": "%lld 张图片未检测到可读文字",
        "ocr_ai.drawer.lines_summary": "识别 %lld 行文字 · 发现 %lld 项风险",
        "ocr_ai.drawer.lines_clean": "识别 %lld 行文字 · 未检出像素泄密",
        "ocr_ai.drawer.run_guard": "OCR + AI 审查",
        "ocr_ai.drawer.running_ai": "审查中…",
        "ocr_ai.drawer.open_studio": "打开双语清关工作室",
        "ocr_ai.drawer.ai_ready": "AI 清关报告就绪 · %lld 项核对建议",

        "ocr_ai.studio.title": "截图 Vision OCR 泄密守卫与双语清关工作室",
        "ocr_ai.studio.subtitle": "Apple Vision 端侧文字提取 · 仅向 AI 发送脱敏后的 OCR 文本，绝不上传原始图片像素",
        "ocr_ai.studio.done": "完成",
        "ocr_ai.studio.attachment_picker": "图片附件",
        "ocr_ai.studio.target_lang": "目标语言",
        "ocr_ai.studio.rescan_audit": "重新扫描并审查",
        "ocr_ai.studio.auditing": "审查中…",
        "ocr_ai.studio.translate_lines": "翻译 OCR 文本行",
        "ocr_ai.studio.translating": "翻译中…",

        "ocr_ai.provenance.ai": "AI 审查 · %@",
        "ocr_ai.provenance.local": "本地 AI · %@",
        "ocr_ai.provenance.demo": "演示数据",
        "ocr_ai.provenance.offline": "端侧扫描",

        "ocr_ai.banner.privacy_title": "已开启仅本地隐私模式",
        "ocr_ai.banner.privacy_subtitle": "已拦截向外部云端 AI 发送内容，当前仅运行端侧 Vision OCR 与确定性泄密扫描。",
        "ocr_ai.banner.disabled_title": "尚未启用 AI 模型服务",
        "ocr_ai.banner.disabled_subtitle": "端侧 Vision OCR 与正则泄密扫描仍正常工作；在设置中启用 AI 后可获得语义级 NDA 审计与双语翻译。",
        "ocr_ai.banner.open_settings": "AI 设置",

        "ocr_ai.section.verdict": "视觉隐私清关结论",
        "ocr_ai.section.findings": "检出的画面泄密风险 (%lld)",
        "ocr_ai.section.findings_clean": "在提取的图片文字中未发现明显的密钥、个人隐私或内网地址。",
        "ocr_ai.section.transcript": "双语 OCR 逐行对照 (%lld 行)",
        "ocr_ai.section.transcript_empty": "未能从该图片中识别出可读文字。",
        "ocr_ai.section.checklist": "发送前遮盖与清关核对清单",
        "ocr_ai.section.cover_note": "双语安全附言 (Safe-Send Cover Note)",

        "ocr_ai.transcript.original_col": "原始 OCR 文本",
        "ocr_ai.transcript.translated_col": "译文对照 (%@)",
        "ocr_ai.transcript.translate_hint": "点击「翻译 OCR 文本行」可并排核对截图中的外语文字（自动套用术语词库）。",
        "ocr_ai.transcript.line_prefix": "第%lld行",
        "ocr_ai.transcript.glossary_badge": "术语词库 · %lld 条生效",

        "ocr_ai.cover.subject_hint": "建议附言主题提示",
        "ocr_ai.cover.target_label": "发给收件人的附言 (%@)",
        "ocr_ai.cover.back_label": "回译核验",
        "ocr_ai.cover.copy": "复制附言",
        "ocr_ai.cover.copied": "已复制",
        "ocr_ai.cover.insert": "插入草稿正文",

        "ocr_ai.finding.line_fmt": "第 %lld 行",
        "ocr_ai.finding.action_prefix": "建议处理：",

        "ocr_ai.scan.cred.explanation": "截图画面中疑似包含 API Token、密钥或明文凭据。",
        "ocr_ai.scan.cred.action": "发送前请涂黑或裁剪该凭据行，若曾外泄请立即轮换密钥。",
        "ocr_ai.scan.pii_email.explanation": "图片文字中包含邮箱地址或个人联系信息。",
        "ocr_ai.scan.pii_email.action": "如非收件人必需，建议对个人邮箱地址打码遮盖。",
        "ocr_ai.scan.pii_phone.explanation": "图片文字中检测到电话号码或个人标识数字。",
        "ocr_ai.scan.pii_phone.action": "外发前请遮盖个人手机号或证件号码。",
        "ocr_ai.scan.pii_id.explanation": "图片中出现身份证、护照或税号等个人身份关键词。",
        "ocr_ai.scan.pii_id.action": "外发外部收件人前务必完整涂黑证件号区域。",
        "ocr_ai.scan.financial.explanation": "截图包含内部财务营收、银行卡/IBAN 或 NDA 保密标记。",
        "ocr_ai.scan.financial.action": "请确认收件人具备查阅权限，或遮盖敏感金额与保密标识。",
        "ocr_ai.scan.internal_url.explanation": "截图暴露了 staging 测试环境、localhost 或内网地址。",
        "ocr_ai.scan.internal_url.action": "发送给外部合作方前请遮盖内网域名与端口。",

        "ocr_ai.fallback.summary_high": "在 %@ 中检测到高风险画面内容（%lld 项）。请先遮盖密钥或个人隐私后再发送。",
        "ocr_ai.fallback.summary_caution": "在 %@ 中发现 %lld 项需留意内容（内部指标、内网链接或外语界面），建议外发前核对。",
        "ocr_ai.fallback.summary_safe": "端侧 Vision OCR 已扫描 %@（共 %lld 行文字），未发现明显密钥或隐私泄密。",
        "ocr_ai.fallback.checklist_high": "在截图中涂黑或裁剪所有标红的密钥/凭据行",
        "ocr_ai.fallback.checklist_scrub": "配合抹除图片 EXIF/GPS 元数据实现双重脱敏",
        "ocr_ai.fallback.checklist_verify": "核对截图外语文本的译文与邮件正文表述一致",
        "ocr_ai.fallback.cover_subject": "已脱敏图片附件说明：%@",
        "ocr_ai.error_fmt": "已自动回退为端侧安全评估：%@",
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
