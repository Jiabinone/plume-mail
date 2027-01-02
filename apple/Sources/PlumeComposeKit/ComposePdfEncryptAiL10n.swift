import Foundation
import PlumeModels

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Compose Encrypted PDF AI Bilingual Cover-Note, Zero-Leak Passcode Handover & Sensitivity Studio.
public enum ComposePdfEncryptAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "pdf_ai.tier.contract_nda": "Contract & NDA",
        "pdf_ai.tier.financial_tax": "Financial & Tax",
        "pdf_ai.tier.hr_payroll": "HR & Payroll",
        "pdf_ai.tier.board_strategy": "Board & Strategy",
        "pdf_ai.tier.general_confidential": "Confidential Doc",

        "pdf_ai.channel.sms": "SMS",
        "pdf_ai.channel.whatsapp": "WhatsApp",
        "pdf_ai.channel.wechat": "WeChat",
        "pdf_ai.channel.slack": "Slack",
        "pdf_ai.channel.signal": "Signal",

        "pdf_ai.channel.sms_expiry": "Ask recipient to delete the SMS after unlocking.",
        "pdf_ai.channel.whatsapp_expiry": "Consider Disappearing Messages (24h) before sending.",
        "pdf_ai.channel.wechat_expiry": "Remind recipient not to forward the passcode in group chats.",
        "pdf_ai.channel.slack_expiry": "Send via 1:1 DM only and remove the message after confirmation.",
        "pdf_ai.channel.signal_expiry": "Enable Signal disappearing timer (5m–1h) for zero retention.",

        "pdf_ai.register.executive": "Executive",
        "pdf_ai.register.polite_business": "Polite Business",
        "pdf_ai.register.concise": "Concise",

        "pdf_ai.guard.verified": "Zero-Leak Verified",
        "pdf_ai.guard.sanitized": "Leak Guard Sanitized",
        "pdf_ai.guard.draft_leak_warning": "%lld password leak match(es) detected in draft — remove before sending.",
        "pdf_ai.guard.placeholder_leak": "Template placeholder leaked into cover-note and was scrubbed.",
        "pdf_ai.guard.detail_clean": "Verified that no active PDF password or >=5-char fragment appears in the email cover-note.",
        "pdf_ai.guard.detail_flagged": "Zero-Leak Guard redacted %lld sensitive fragment(s) from the generated cover-note.",

        "pdf_ai.drawer.title": "AI Cover-Note & Handover",
        "pdf_ai.drawer.badge": "AI",
        "pdf_ai.drawer.subtitle_ready": "Sensitivity policy & bilingual cover-note ready.",
        "pdf_ai.drawer.subtitle_prompt": "Audit sensitivity, generate a bilingual unlock note, and prepare an out-of-band passcode card.",
        "pdf_ai.drawer.risk_score_fmt": "Risk %lld/100",
        "pdf_ai.drawer.perm_locked_summary": "Lock Print & Copy",
        "pdf_ai.drawer.perm_open_summary": "Allow Print · Lock Copy",
        "pdf_ai.drawer.generate": "Audit & Cover-Note",
        "pdf_ai.drawer.generating": "Auditing…",
        "pdf_ai.drawer.open_studio": "Handover Studio",
        "pdf_ai.drawer.cover_preview": "Cover-Note Preview",
        "pdf_ai.drawer.insert_draft": "Insert into Draft",
        "pdf_ai.drawer.inserted": "Inserted",
        "pdf_ai.drawer.copy_cover": "Copy Note",
        "pdf_ai.drawer.copied": "Copied",

        "pdf_ai.studio.title": "PDF Security & Bilingual Handover Studio",
        "pdf_ai.studio.subtitle": "Sensitivity audit, zero-leak cover-note, and separate-channel passcode handover",
        "pdf_ai.studio.done": "Done",
        "pdf_ai.studio.attachment_picker": "PDF File",
        "pdf_ai.studio.target_lang": "Recipient Language",
        "pdf_ai.studio.register_picker": "Tone",
        "pdf_ai.studio.reaudit": "Re-Audit",
        "pdf_ai.studio.auditing": "Auditing…",

        "pdf_ai.provenance.ai": "AI · %@",
        "pdf_ai.provenance.local": "Local AI · %@",
        "pdf_ai.provenance.demo": "Demo Studio",
        "pdf_ai.provenance.offline": "Offline Policy",

        "pdf_ai.banner.privacy_title": "Local-Only Privacy Mode Active",
        "pdf_ai.banner.privacy_subtitle": "Cloud AI calls are blocked; using deterministic offline policy and bilingual templates.",
        "pdf_ai.banner.disabled_title": "AI Provider Not Configured",
        "pdf_ai.banner.disabled_subtitle": "Configure an AI model in Settings to customize cover-notes live; deterministic bilingual templates remain available.",
        "pdf_ai.error_fmt": "AI handover audit fallback used: %@",

        "pdf_ai.tab.audit": "Sensitivity & Policy",
        "pdf_ai.tab.cover_note": "Bilingual Cover-Note",
        "pdf_ai.tab.handover": "Passcode Handover",

        "pdf_ai.audit.classification": "Document Sensitivity Classification",
        "pdf_ai.audit.risk_score_fmt": "Exposure Risk %lld / 100",
        "pdf_ai.audit.permissions_title": "PDF Permission Policy Recommendation",
        "pdf_ai.audit.current_label": "Current",
        "pdf_ai.audit.recommended_label": "Recommended",
        "pdf_ai.audit.print_allow": "Print Allowed",
        "pdf_ai.audit.print_lock": "Print Locked",
        "pdf_ai.audit.copy_allow": "Copy Allowed",
        "pdf_ai.audit.copy_lock": "Copy Locked",
        "pdf_ai.audit.apply_permissions": "Apply Recommended Permissions",
        "pdf_ai.audit.permissions_applied": "Applied",
        "pdf_ai.audit.permissions_aligned": "Matches Recommended Policy",
        "pdf_ai.audit.checklist_title": "Pre-Send Security Checklist",
        "pdf_ai.audit.zero_password_cloud_note": "Zero-Password Guarantee: Plaintext PDF passwords are never sent to AI prompts; handover cards substitute {{PASSCODE}} strictly on-device.",

        "pdf_ai.cover.header": "Recipient-Language Email Cover-Note",
        "pdf_ai.cover.target_lang_fmt": "Target: %@",
        "pdf_ai.cover.back_toggle": "Back-Translation Verification",
        "pdf_ai.cover.back_title": "Back-Translation in Your Language",
        "pdf_ai.cover.glossary_title": "Glossary Lock",
        "pdf_ai.cover.glossary_empty": "No glossary terms matched in this cover-note.",
        "pdf_ai.cover.copy": "Copy Cover-Note",
        "pdf_ai.cover.copied": "Cover-Note Copied",
        "pdf_ai.cover.insert": "Insert into Draft",
        "pdf_ai.cover.inserted": "Inserted into Draft",

        "pdf_ai.handover.channel_title": "Out-of-Band Handover Channel",
        "pdf_ai.handover.password_status_set": "Local PDF password ready — substituted on-device only.",
        "pdf_ai.handover.password_status_missing": "No PDF password set yet. Generate one below or in the popover before copying.",
        "pdf_ai.handover.generate_passphrase": "Generate Passphrase",
        "pdf_ai.handover.reveal_password": "Reveal Passcode",
        "pdf_ai.handover.hide_password": "Mask Passcode",
        "pdf_ai.handover.target_preview": "Message for Recipient",
        "pdf_ai.handover.back_preview": "Back-Translation Check",
        "pdf_ai.handover.missing_placeholder": "[SET PDF PASSWORD FIRST]",
        "pdf_ai.handover.copy_message": "Copy Handover Message",
        "pdf_ai.handover.copied_message": "Handover Message Copied",
        "pdf_ai.handover.expiry_label": "Channel Hygiene",

        "pdf_ai.fallback.risk_summary_fmt": "\"%@\" is classified as %@. Send the PDF by email and transmit the unlock passcode exclusively through a separate channel.",
        "pdf_ai.fallback.policy_strict": "Restrict both printing and text extraction to prevent unauthorized redistribution of confidential records.",
        "pdf_ai.fallback.policy_print_only": "Permit printing for review/signing while locking content copying to preserve document integrity.",
        "pdf_ai.fallback.checklist_oob": "Confirm the passcode is delivered only via your chosen out-of-band channel, never in this email thread.",
        "pdf_ai.fallback.checklist_unlock": "Verify the cover-note explains how to open the encrypted PDF in macOS Preview, Adobe Reader, or iOS Files.",
        "pdf_ai.fallback.checklist_verify": "Re-check the Zero-Leak Guard banner before hitting Send.",
        "pdf_ai.feedback.permissions_updated": "Recommended print/copy policy applied.",
    ]

    public static let zhHansTable: [String: String] = [
        "pdf_ai.tier.contract_nda": "合同与保密协议",
        "pdf_ai.tier.financial_tax": "财务与税务文件",
        "pdf_ai.tier.hr_payroll": "人事与薪酬",
        "pdf_ai.tier.board_strategy": "董事会与战略",
        "pdf_ai.tier.general_confidential": "普通机密文档",

        "pdf_ai.channel.sms": "短信",
        "pdf_ai.channel.whatsapp": "WhatsApp",
        "pdf_ai.channel.wechat": "微信",
        "pdf_ai.channel.slack": "Slack",
        "pdf_ai.channel.signal": "Signal",

        "pdf_ai.channel.sms_expiry": "建议提示收件人在解锁 PDF 后删除该条短信。",
        "pdf_ai.channel.whatsapp_expiry": "发送前建议开启 24 小时阅后即焚（Disappearing Messages）。",
        "pdf_ai.channel.wechat_expiry": "请单独私信发送，并提醒收件人勿转发至群聊。",
        "pdf_ai.channel.slack_expiry": "仅通过 1 对 1 私聊发送，对方确认解锁后可撤回消息。",
        "pdf_ai.channel.signal_expiry": "建议开启 Signal 定时销毁（5 分钟–1 小时）实现零留存。",

        "pdf_ai.register.executive": "高管正式",
        "pdf_ai.register.polite_business": "礼貌商务",
        "pdf_ai.register.concise": "简明扼要",

        "pdf_ai.guard.verified": "零泄密已校验",
        "pdf_ai.guard.sanitized": "护栏已自动脱敏",
        "pdf_ai.guard.draft_leak_warning": "检测到草稿中有 %lld 处密码外泄风险，发送前请务必移除。",
        "pdf_ai.guard.placeholder_leak": "模板占位符意外出现在说明正文中，已自动清理。",
        "pdf_ai.guard.detail_clean": "已核验邮件安全说明正文不包含当前 PDF 密码及任何 ≥5 位的敏感子串。",
        "pdf_ai.guard.detail_flagged": "零泄密护栏已拦截并替换 %lld 处敏感口令片段。",

        "pdf_ai.drawer.title": "AI 双语安全说明与口令交接",
        "pdf_ai.drawer.badge": "AI",
        "pdf_ai.drawer.subtitle_ready": "敏感度策略与双语安全说明已就绪。",
        "pdf_ai.drawer.subtitle_prompt": "评估文档敏感度、生成对方母语解锁说明，并制备带外口令交接卡。",
        "pdf_ai.drawer.risk_score_fmt": "风险 %lld/100",
        "pdf_ai.drawer.perm_locked_summary": "禁打印·禁复制",
        "pdf_ai.drawer.perm_open_summary": "允许打印·禁复制",
        "pdf_ai.drawer.generate": "审计并生成说明",
        "pdf_ai.drawer.generating": "审计中…",
        "pdf_ai.drawer.open_studio": "打开交接工作室",
        "pdf_ai.drawer.cover_preview": "安全说明预览",
        "pdf_ai.drawer.insert_draft": "插入邮件草稿",
        "pdf_ai.drawer.inserted": "已插入",
        "pdf_ai.drawer.copy_cover": "复制说明",
        "pdf_ai.drawer.copied": "已复制",

        "pdf_ai.studio.title": "加密 PDF AI 双语说明与零泄密交接工作室",
        "pdf_ai.studio.subtitle": "敏感度分级权限建议、双语解锁回译核验与带外口令交接卡",
        "pdf_ai.studio.done": "完成",
        "pdf_ai.studio.attachment_picker": "PDF 附件",
        "pdf_ai.studio.target_lang": "收件人语言",
        "pdf_ai.studio.register_picker": "语气风格",
        "pdf_ai.studio.reaudit": "重新审计",
        "pdf_ai.studio.auditing": "审计中…",

        "pdf_ai.provenance.ai": "AI · %@",
        "pdf_ai.provenance.local": "本地 AI · %@",
        "pdf_ai.provenance.demo": "演示工作室",
        "pdf_ai.provenance.offline": "离线策略",

        "pdf_ai.banner.privacy_title": "已开启纯本地隐私模式",
        "pdf_ai.banner.privacy_subtitle": "已拦截云端 AI 请求，当前使用本地确定性策略与双语安全模板。",
        "pdf_ai.banner.disabled_title": "尚未配置 AI 服务",
        "pdf_ai.banner.disabled_subtitle": "可在设置中配置模型以启用实时定制润色；离线双语安全模板仍可直接使用。",
        "pdf_ai.error_fmt": "已回退至本地双语模板：%@",

        "pdf_ai.tab.audit": "敏感度与权限审计",
        "pdf_ai.tab.cover_note": "双语安全说明",
        "pdf_ai.tab.handover": "带外口令交接",

        "pdf_ai.audit.classification": "文档敏感度分级",
        "pdf_ai.audit.risk_score_fmt": "外泄风险 %lld / 100",
        "pdf_ai.audit.permissions_title": "PDF 权限锁推荐策略",
        "pdf_ai.audit.current_label": "当前设置",
        "pdf_ai.audit.recommended_label": "建议策略",
        "pdf_ai.audit.print_allow": "允许打印",
        "pdf_ai.audit.print_lock": "禁止打印",
        "pdf_ai.audit.copy_allow": "允许复制",
        "pdf_ai.audit.copy_lock": "禁止复制",
        "pdf_ai.audit.apply_permissions": "一键应用推荐权限",
        "pdf_ai.audit.permissions_applied": "已应用",
        "pdf_ai.audit.permissions_aligned": "已符合推荐权限",
        "pdf_ai.audit.checklist_title": "发前安全核查清单",
        "pdf_ai.audit.zero_password_cloud_note": "零口令上云保障：PDF 明文密码绝不进入任何 AI 提示词；口令交接卡仅使用 {{PASSCODE}} 占位符并在本机安全替换。",

        "pdf_ai.cover.header": "收件人母语邮件安全说明",
        "pdf_ai.cover.target_lang_fmt": "目标语言：%@",
        "pdf_ai.cover.back_toggle": "母语回译核验",
        "pdf_ai.cover.back_title": "中文回译对照（确认语气与指引准确）",
        "pdf_ai.cover.glossary_title": "术语表锁定",
        "pdf_ai.cover.glossary_empty": "本次安全说明未命中已启用的术语词条。",
        "pdf_ai.cover.copy": "复制安全说明",
        "pdf_ai.cover.copied": "已复制说明",
        "pdf_ai.cover.insert": "插入邮件草稿",
        "pdf_ai.cover.inserted": "已插入草稿",

        "pdf_ai.handover.channel_title": "带外口令交接渠道",
        "pdf_ai.handover.password_status_set": "本机 PDF 密码已就绪——仅在本地替换填充。",
        "pdf_ai.handover.password_status_missing": "尚未设置 PDF 密码。可先在下方或弹窗中生成密码后再复制。",
        "pdf_ai.handover.generate_passphrase": "生成随机口令",
        "pdf_ai.handover.reveal_password": "显示真实口令",
        "pdf_ai.handover.hide_password": "掩码隐藏口令",
        "pdf_ai.handover.target_preview": "发送给收件人的口令消息",
        "pdf_ai.handover.back_preview": "己方语言回译核对",
        "pdf_ai.handover.missing_placeholder": "[请先设置 PDF 打开密码]",
        "pdf_ai.handover.copy_message": "复制口令交接消息",
        "pdf_ai.handover.copied_message": "已复制交接消息",
        "pdf_ai.handover.expiry_label": "渠道阅后清理提示",

        "pdf_ai.fallback.risk_summary_fmt": "《%@》被判定为「%@」。请通过邮件发送加密附件，并严格经由独立带外渠道传递解锁口令。",
        "pdf_ai.fallback.policy_strict": "建议同时锁定打印与文本复制权限，防止敏感薪资或董事会文件被二次提取转发。",
        "pdf_ai.fallback.policy_print_only": "建议保留打印权限以便审阅或签署，同时锁定内容复制以保护文档完整度。",
        "pdf_ai.fallback.checklist_oob": "确认解锁口令仅通过选定的带外渠道单独发送，绝不出现在邮件主题或正文中。",
        "pdf_ai.fallback.checklist_unlock": "核实安全说明已清晰指引收件人在 macOS 预览、Adobe Reader 或 iOS 文件中解锁查看。",
        "pdf_ai.fallback.checklist_verify": "发送邮件前再次确认零泄密护栏为绿色通过状态。",
        "pdf_ai.feedback.permissions_updated": "已应用推荐的打印/复制权限策略。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = AppLanguage.from(code: localeCode) == .zhHans
            ? Locale(identifier: "zh_Hans")
            : Locale(identifier: "en_US_POSIX")
        return String(format: template, locale: locale, arguments: args)
    }
}
