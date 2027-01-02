import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Compose Attachment Package AI Bilingual Pre-Send Auditor & Cover-Note Studio.
public enum ComposeAttachmentAiAuditorL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header chip
        "attach_ai.chip.title": "AI Audit",
        "attach_ai.chip.compact": "AI",
        "attach_ai.chip.score_fmt": "AI %lld",
        "attach_ai.chip.warnings_fmt": "AI %lld · %lld",
        "attach_ai.chip.help": "Open AI bilingual pre-send attachment audit & cover-note studio",

        // Status & Severity & Finding Kind
        "attach_ai.status.ready": "Ready",
        "attach_ai.status.polish_recommended": "Polish Recommended",
        "attach_ai.status.action_required": "Action Required",
        "attach_ai.severity.high": "High",
        "attach_ai.severity.medium": "Medium",
        "attach_ai.severity.info": "Info",
        "attach_ai.finding_kind.missing_reference": "Missing Ref",
        "attach_ai.finding_kind.internal_draft_filename": "Draft Name",
        "attach_ai.finding_kind.non_ascii_filename": "Filename Locale",
        "attach_ai.finding_kind.size_limit_risk": "Size Risk",
        "attach_ai.finding_kind.privacy_pending": "Privacy Check",
        "attach_ai.finding_kind.duplicate_stem": "Duplicate Stem",

        // Tones & Languages
        "attach_ai.tone.executive": "Executive",
        "attach_ai.tone.client_friendly": "Client-Friendly",
        "attach_ai.tone.legal_formal": "Legal & Formal",
        "attach_ai.tone.concise": "Concise",
        "attach_ai.lang.auto": "Auto (Recommended)",

        // Inline Drawer
        "attach_ai.drawer.title": "AI Pre-Send Package Audit",
        "attach_ai.drawer.badge": "Bilingual Guard",
        "attach_ai.drawer.score_fmt": "Readiness %lld/100",
        "attach_ai.drawer.target_fmt": "Target: %@",
        "attach_ai.drawer.healthy_note": "All attached files match draft references with clean international naming.",
        "attach_ai.drawer.more_findings_fmt": "+%lld more findings in Studio",
        "attach_ai.drawer.quick_insert": "Insert Quick Manifest",
        "attach_ai.drawer.open_studio": "Cover-Note Studio",
        "attach_ai.drawer.open_studio_help": "Open full AI bilingual attachment audit & cover-note studio",
        "attach_ai.drawer.dismiss": "Hide",

        // Studio Sheet Header & Controls
        "attach_ai.sheet.title": "Attachment Bilingual Auditor & Cover-Note Studio",
        "attach_ai.sheet.subtitle": "Pre-send missing-reference guard, filename localization & recipient cover manifest",
        "attach_ai.sheet.done": "Done",
        "attach_ai.sheet.target_lang": "Recipient Language",
        "attach_ai.sheet.resolved_fmt": "Auto → %@",
        "attach_ai.sheet.tone": "Tone",
        "attach_ai.sheet.glossary_toggle": "Glossary Lock",
        "attach_ai.sheet.glossary_fmt": "Glossary (%lld)",
        "attach_ai.sheet.regenerate": "Regenerate",
        "attach_ai.sheet.streaming": "Auditing…",
        "attach_ai.sheet.cancel_stream": "Stop",

        // Provenance Badges
        "attach_ai.badge.live_local_fmt": "Local AI · %@",
        "attach_ai.badge.live_cloud_fmt": "Cloud AI · %@",
        "attach_ai.badge.cached": "Cached 6h",
        "attach_ai.badge.demo": "Demo Synthesis",
        "attach_ai.badge.offline": "Deterministic Synthesis",

        // Banners
        "attach_ai.banner.privacy_title": "Cloud AI paused by Local-Only privacy mode",
        "attach_ai.banner.privacy_subtitle": "Showing deterministic bilingual cover-note synthesis. Configure a local AI endpoint or turn off Local-Only translation to stream live AI.",
        "attach_ai.banner.disabled_title": "AI Assistant is not enabled",
        "attach_ai.banner.disabled_subtitle": "Deterministic audit & cover-note synthesis remain active. Enable AI in Settings for live Responses API generation.",
        "attach_ai.banner.open_settings": "AI Settings",
        "attach_ai.error_fmt": "Streaming fallback applied: %@",

        // Tabs
        "attach_ai.tab.cover_note": "Cover Note & Back-Translation",
        "attach_ai.tab.manifest": "Per-File Manifest",
        "attach_ai.tab.findings": "Pre-Send Audit",

        // Thinking Disclosure
        "attach_ai.thinking.title": "AI Audit Reasoning Trace",
        "attach_ai.thinking.streaming": "Streaming reasoning…",

        // Cover Note & Fact Guard
        "attach_ai.cover.target_title": "Deliverable Cover Note (Target Language)",
        "attach_ai.cover.back_title": "Sender-Language Back-Translation",
        "attach_ai.cover.back_refresh": "Re-verify",
        "attach_ai.cover.back_loading": "Verifying back-translation…",
        "attach_ai.cover.char_fmt": "%lld chars",
        "attach_ai.fact.verified_fmt": "Fact Guard: %lld/%lld files verified",
        "attach_ai.fact.missing_fmt": "Check filenames: %@",
        "attach_ai.fact.count_mismatch_fmt": "Count mismatch (%lld vs %lld)",

        // Manifest Cards
        "attach_ai.manifest.original": "Attached File",
        "attach_ai.manifest.suggested_rename": "Clean International Name",
        "attach_ai.manifest.copy_name": "Copy Name",
        "attach_ai.manifest.target_summary": "Recipient Summary",
        "attach_ai.manifest.back_summary": "Back-Translation",

        // Audit Findings Tab
        "attach_ai.findings.empty_title": "Package looks clean and well-referenced",
        "attach_ai.findings.empty_subtitle": "No missing attachment references, internal draft cues, or naming hazards were detected.",
        "attach_ai.findings.fix_prefix": "Suggested fix: ",

        // Footer Actions
        "attach_ai.footer.copy_target": "Copy Cover Note",
        "attach_ai.footer.copy_markdown": "Copy Markdown Checklist",
        "attach_ai.footer.insert_bilingual": "Insert Bilingual",
        "attach_ai.footer.insert_target": "Insert Cover Note",
        "attach_ai.footer.copied": "Copied",

        // Security Badges
        "attach_ai.sec.encrypted_pdf": "PDF Encrypted",
        "attach_ai.sec.unencrypted_pdf": "Unencrypted PDF",
        "attach_ai.sec.watermarked": "Watermarked",
        "attach_ai.sec.exif_cleaned": "EXIF Cleaned",
        "attach_ai.sec.exif_pending": "EXIF Metadata Present",
        "attach_ai.sec.upload_failed": "Upload Failed",
        "attach_ai.sec.sensitive": "Sensitive File",

        // Deterministic Finding Copy
        "attach_ai.find.missing_deliverable.title_fmt": "Promised %@ appears unattached",
        "attach_ai.find.missing_deliverable.detail_fmt": "Your draft mentions \"%@\", but none of the attached filenames match this deliverable.",
        "attach_ai.find.missing_deliverable.fix_fmt": "Attach the %@ file or remove the reference before sending.",

        "attach_ai.find.missing_intent.title": "Draft mentions attachments, none attached",
        "attach_ai.find.missing_intent.detail": "Attachment cue detected in the message body, yet no valid attachment is ready.",
        "attach_ai.find.missing_intent.fix": "Attach the intended file or wait for pending uploads to finish.",

        "attach_ai.find.count_mismatch.title_fmt": "Body mentions %lld attachments, %lld attached",
        "attach_ai.find.count_mismatch.detail": "Recipient expectations may break if the stated attachment count differs from the actual files.",
        "attach_ai.find.count_mismatch.fix": "Update the file count in your draft or attach the remaining files.",

        "attach_ai.find.upload_failed.title_fmt": "Failed upload: %@",
        "attach_ai.find.upload_failed.detail": "This attachment failed to upload and will not be delivered to the recipient.",
        "attach_ai.find.upload_failed.fix": "Re-attach or clear the failed file before sending.",

        "attach_ai.find.internal_name.title_fmt": "Internal draft cue in \"%@\"",
        "attach_ai.find.internal_name.detail": "Internal words like draft, final, copy, or confidential can confuse clients or expose revision history.",
        "attach_ai.find.internal_name.fix_fmt": "Rename externally to \"%@\".",

        "attach_ai.find.non_ascii.title_fmt": "Non-ASCII filename for Latin-script recipient: %@",
        "attach_ai.find.non_ascii.detail": "Some international gateways mangle non-ASCII filenames or spaces across legacy mail relays.",
        "attach_ai.find.non_ascii.fix_fmt": "Use clean ASCII name \"%@\".",

        "attach_ai.find.duplicate_stem.title_fmt": "Similar or duplicate filename stem: %@",
        "attach_ai.find.duplicate_stem.detail": "Multiple attachments share nearly identical names, making it hard for recipients to know which is authoritative.",
        "attach_ai.find.duplicate_stem.fix": "Remove superseded versions or differentiate the version/purpose clearly.",

        "attach_ai.find.size_exceeded.title": "Package exceeds 25 MB attachment limit",
        "attach_ai.find.size_exceeded.detail": "Most providers reject outbound messages exceeding 25 MB.",
        "attach_ai.find.size_exceeded.fix": "Compress images or split large media files before sending.",

        "attach_ai.find.size_strict.title": "Approaching strict 20 MB corporate relay limit",
        "attach_ai.find.size_strict.detail": "Exchange, iCloud, and enterprise gateways frequently cap inbound attachments at 20 MB.",
        "attach_ai.find.size_strict.fix": "Optimize large images or share oversized videos via cloud link.",

        "attach_ai.find.sensitive.title_fmt": "Sensitive credential or script risk: %@",
        "attach_ai.find.sensitive.detail": "Private keys, env files, or scripts are frequently blocked by security gateways or leak credentials.",
        "attach_ai.find.sensitive.fix": "Remove the credential/script file or transfer via an encrypted vault.",

        "attach_ai.find.exif.title_fmt": "Image contains unstripped EXIF metadata: %@",
        "attach_ai.find.exif.detail": "GPS coordinates, device model, and capture timestamps may be embedded in this photo.",
        "attach_ai.find.exif.fix": "Use the Photo Privacy chip to strip EXIF metadata in one click.",

        "attach_ai.find.unencrypted_pdf.title_fmt": "Confidential PDF is unencrypted: %@",
        "attach_ai.find.unencrypted_pdf.detail": "Subject or filename indicates sensitive content; encrypting with an open password protects against misdelivery.",
        "attach_ai.find.unencrypted_pdf.fix": "Use the Encrypt PDF chip to lock this document before sending.",

        "attach_ai.find.unwatermarked.title_fmt": "External deliverable lacks recipient watermark: %@",
        "attach_ai.find.unwatermarked.detail": "Adding a subtle recipient + date watermark discourages unauthorized forwarding.",
        "attach_ai.find.unwatermarked.fix": "Apply a confidential watermark via the Watermark chip.",

        "attach_ai.audit.summary_ready": "Package verified — deliverables, naming, and security posture look ready.",
        "attach_ai.audit.summary_polish_fmt": "%lld polish recommendations found to improve international clarity.",
        "attach_ai.audit.summary_action_fmt": "%lld high-priority issues require attention before sending."
    ]

    public static let zhHansTable: [String: String] = [
        // Header chip
        "attach_ai.chip.title": "AI 审计",
        "attach_ai.chip.compact": "AI",
        "attach_ai.chip.score_fmt": "AI %lld",
        "attach_ai.chip.warnings_fmt": "AI %lld · %lld",
        "attach_ai.chip.help": "打开写信附件包 AI 双语发前审计与交付说明工作室",

        // Status & Severity & Finding Kind
        "attach_ai.status.ready": "可发送",
        "attach_ai.status.polish_recommended": "建议润色",
        "attach_ai.status.action_required": "需先处理",
        "attach_ai.severity.high": "高风险",
        "attach_ai.severity.medium": "中风险",
        "attach_ai.severity.info": "提示",
        "attach_ai.finding_kind.missing_reference": "疑似漏附",
        "attach_ai.finding_kind.internal_draft_filename": "内部草稿名",
        "attach_ai.finding_kind.non_ascii_filename": "跨语种命名",
        "attach_ai.finding_kind.size_limit_risk": "体积上限",
        "attach_ai.finding_kind.privacy_pending": "安全隐私",
        "attach_ai.finding_kind.duplicate_stem": "重名冲突",

        // Tones & Languages
        "attach_ai.tone.executive": "高管汇报",
        "attach_ai.tone.client_friendly": "客户友好",
        "attach_ai.tone.legal_formal": "法务严谨",
        "attach_ai.tone.concise": "简明直达",
        "attach_ai.lang.auto": "自动推荐",

        // Inline Drawer
        "attach_ai.drawer.title": "AI 发前附件包审计",
        "attach_ai.drawer.badge": "双语风控",
        "attach_ai.drawer.score_fmt": "就绪度 %lld/100",
        "attach_ai.drawer.target_fmt": "目标语种：%@",
        "attach_ai.drawer.healthy_note": "已核对正文附件引用与国际化命名，当前附件包状态健康。",
        "attach_ai.drawer.more_findings_fmt": "工作室中还有 %lld 项审计建议",
        "attach_ai.drawer.quick_insert": "一键插入清单",
        "attach_ai.drawer.open_studio": "交付说明工作室",
        "attach_ai.drawer.open_studio_help": "打开完整 AI 双语附件审计与多语种交付说明工作室",
        "attach_ai.drawer.dismiss": "收起",

        // Studio Sheet Header & Controls
        "attach_ai.sheet.title": "附件包 AI 双语发前审计与交付说明工作室",
        "attach_ai.sheet.subtitle": "漏附/误命名拦截、国际化重命名建议与目标语种交付清单生成",
        "attach_ai.sheet.done": "完成",
        "attach_ai.sheet.target_lang": "收件人语种",
        "attach_ai.sheet.resolved_fmt": "自动 → %@",
        "attach_ai.sheet.tone": "语气",
        "attach_ai.sheet.glossary_toggle": "术语锁定",
        "attach_ai.sheet.glossary_fmt": "术语库 (%lld)",
        "attach_ai.sheet.regenerate": "重新生成",
        "attach_ai.sheet.streaming": "审计中…",
        "attach_ai.sheet.cancel_stream": "停止",

        // Provenance Badges
        "attach_ai.badge.live_local_fmt": "本地 AI · %@",
        "attach_ai.badge.live_cloud_fmt": "云端 AI · %@",
        "attach_ai.badge.cached": "6h 缓存",
        "attach_ai.badge.demo": "演示合成",
        "attach_ai.badge.offline": "本地确定性合成",

        // Banners
        "attach_ai.banner.privacy_title": "“仅本地翻译”隐私模式已拦截云端 AI",
        "attach_ai.banner.privacy_subtitle": "当前使用离线双语交付说明合成。如需实时流式生成，请配置本地 AI 端点或关闭仅本地限制。",
        "attach_ai.banner.disabled_title": "AI 助手尚未启用",
        "attach_ai.banner.disabled_subtitle": "确定性漏附审计与双语模板合成仍可正常使用；在“设置 → AI”启用后可流式调用 Responses API。",
        "attach_ai.banner.open_settings": "AI 设置",
        "attach_ai.error_fmt": "已切换为确定性回退：%@",

        // Tabs
        "attach_ai.tab.cover_note": "交付说明与母语回译",
        "attach_ai.tab.manifest": "逐文件双语清单",
        "attach_ai.tab.findings": "发前风控审计",

        // Thinking Disclosure
        "attach_ai.thinking.title": "AI 审计推理过程",
        "attach_ai.thinking.streaming": "正在实时推理…",

        // Cover Note & Fact Guard
        "attach_ai.cover.target_title": "目标语种交付说明（可编辑）",
        "attach_ai.cover.back_title": "发送者母语回译核验",
        "attach_ai.cover.back_refresh": "重新回译",
        "attach_ai.cover.back_loading": "正在生成回译核验…",
        "attach_ai.cover.char_fmt": "%lld 字",
        "attach_ai.fact.verified_fmt": "事实守卫：已核对 %lld/%lld 个附件",
        "attach_ai.fact.missing_fmt": "请核对文件名：%@",
        "attach_ai.fact.count_mismatch_fmt": "文件数量不一致（%lld vs %lld）",

        // Manifest Cards
        "attach_ai.manifest.original": "当前附件",
        "attach_ai.manifest.suggested_rename": "建议规范英文名",
        "attach_ai.manifest.copy_name": "复制文件名",
        "attach_ai.manifest.target_summary": "收件人语种说明",
        "attach_ai.manifest.back_summary": "母语回译",

        // Audit Findings Tab
        "attach_ai.findings.empty_title": "未发现漏附或高危命名问题",
        "attach_ai.findings.empty_subtitle": "正文承诺交付物、文件名规范性与安全状态均已通过本地预检。",
        "attach_ai.findings.fix_prefix": "修复建议：",

        // Footer Actions
        "attach_ai.footer.copy_target": "复制交付说明",
        "attach_ai.footer.copy_markdown": "复制 Markdown 清单",
        "attach_ai.footer.insert_bilingual": "插入双语对照",
        "attach_ai.footer.insert_target": "插入正文",
        "attach_ai.footer.copied": "已复制",

        // Security Badges
        "attach_ai.sec.encrypted_pdf": "PDF 已加密",
        "attach_ai.sec.unencrypted_pdf": "PDF 未加密",
        "attach_ai.sec.watermarked": "已加水印",
        "attach_ai.sec.exif_cleaned": "EXIF 已擦除",
        "attach_ai.sec.exif_pending": "含 EXIF 元数据",
        "attach_ai.sec.upload_failed": "上传失败",
        "attach_ai.sec.sensitive": "敏感文件",

        // Deterministic Finding Copy
        "attach_ai.find.missing_deliverable.title_fmt": "正文提到的“%@”似乎尚未附带",
        "attach_ai.find.missing_deliverable.detail_fmt": "正文中提及了“%@”，但当前附件文件名均未匹配该交付物。",
        "attach_ai.find.missing_deliverable.fix_fmt": "发送前请补充对应的 %@ 附件或修正正文表述。",

        "attach_ai.find.missing_intent.title": "正文提及附件但当前无可发送附件",
        "attach_ai.find.missing_intent.detail": "系统检测到正文包含“见附件/attached”等提示词，但尚无有效附件就绪。",
        "attach_ai.find.missing_intent.fix": "请添加目标文件或等待上传完成后再发送。",

        "attach_ai.find.count_mismatch.title_fmt": "正文提及 %lld 个附件，实际有效 %lld 个",
        "attach_ai.find.count_mismatch.detail": "正文描述的附件数量与实际附加文件不一致，易导致收件人误解漏发。",
        "attach_ai.find.count_mismatch.fix": "请核对正文中的文件数量或补齐缺失附件。",

        "attach_ai.find.upload_failed.title_fmt": "附件上传失败：%@",
        "attach_ai.find.upload_failed.detail": "该附件上传未成功，收件人将无法收到此文件。",
        "attach_ai.find.upload_failed.fix": "发送前请重新上传或移除失败项。",

        "attach_ai.find.internal_name.title_fmt": "文件名含内部草稿词：%@",
        "attach_ai.find.internal_name.detail": "包含“草稿/修改/内部/最终版/draft/final/confidential”等字样易暴露内部版本或显得不够专业。",
        "attach_ai.find.internal_name.fix_fmt": "建议对外重命名为“%@”。",

        "attach_ai.find.non_ascii.title_fmt": "向拉丁语系收件人发送非 ASCII 文件名：%@",
        "attach_ai.find.non_ascii.detail": "部分海外邮件网关对中文字符或连续空格文件名兼容性较差，可能出现乱码。",
        "attach_ai.find.non_ascii.fix_fmt": "建议改用规范英文命名“%@”。",

        "attach_ai.find.duplicate_stem.title_fmt": "存在重复或高度相似的文件名：%@",
        "attach_ai.find.duplicate_stem.detail": "多个附件主干名相同，收件人难以分辨哪一份是最终交付版本。",
        "attach_ai.find.duplicate_stem.fix": "请删除旧版副本或在文件名中明确区分用途。",

        "attach_ai.find.size_exceeded.title": "附件总体积超出 25 MB 限制",
        "attach_ai.find.size_exceeded.detail": "绝大多数邮件服务商都会直接拒收超过 25 MB 的附件包。",
        "attach_ai.find.size_exceeded.fix": "请压缩图片尺寸或拆分大型媒体文件后再发。",

        "attach_ai.find.size_strict.title": "接近企业邮箱 20 MB 严格上限",
        "attach_ai.find.size_strict.detail": "Exchange、iCloud 与企业网关常在 20 MB 处拦截或退信。",
        "attach_ai.find.size_strict.fix": "建议压缩图片或将大视频改为网盘链接。",

        "attach_ai.find.sensitive.title_fmt": "存在敏感凭据或脚本风险：%@",
        "attach_ai.find.sensitive.detail": "私钥、环境变量或可执行脚本极易被网关拦截，或造成凭据泄露。",
        "attach_ai.find.sensitive.fix": "请移除敏感/脚本文件，改用加密保险库安全传输。",

        "attach_ai.find.exif.title_fmt": "图片仍保留 EXIF 隐私元数据：%@",
        "attach_ai.find.exif.detail": "照片可能内嵌 GPS 坐标、设备型号与拍摄时间。",
        "attach_ai.find.exif.fix": "点击“图片隐私”芯片即可一键擦除敏感元数据。",

        "attach_ai.find.unencrypted_pdf.title_fmt": "疑似敏感 PDF 尚未加密：%@",
        "attach_ai.find.unencrypted_pdf.detail": "主题或文件名涉及合同/报价/机密信息，建议设置打开密码防误发。",
        "attach_ai.find.unencrypted_pdf.fix": "点击“加密 PDF”芯片为文档添加密码保护。",

        "attach_ai.find.unwatermarked.title_fmt": "对外交付文档尚未添加收件人水印：%@",
        "attach_ai.find.unwatermarked.detail": "添加含收件人与日期的轻量水印可有效防止未授权转发。",
        "attach_ai.find.unwatermarked.fix": "点击“水印”芯片快速叠加防泄露水印。",

        "attach_ai.audit.summary_ready": "附件包体检通过：交付物引用、命名规范与安全状态良好。",
        "attach_ai.audit.summary_polish_fmt": "发现 %lld 项命名或跨语种优化建议，润色后更专业。",
        "attach_ai.audit.summary_action_fmt": "检测到 %lld 项高优先级问题，建议处理后再发送。"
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
