import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// Structured Entity AI Bilingual Decoder & Cross-Language Concierge Studio (`entity_ai.*`).
public enum StructuredEntityAiL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? zhHansTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: resolvedLocaleCode(from: localeCode)), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Card Footer Entrypoints
        "entity_ai.card.decode_btn": "AI Bilingual Decode",
        "entity_ai.card.hide_btn": "Hide AI Decode",
        "entity_ai.card.studio_btn": "Action Studio",
        "entity_ai.card.fact_guard_short": "%lld/%lld Locked",
        "entity_ai.card.decode_help": "Decode foreign clauses, hidden deadlines, and locked numeric facts with AI",
        "entity_ai.card.studio_help": "Open full bilingual clause decoder and cross-language concierge studio",

        // Risk Levels
        "entity_ai.risk.clear": "Clear · No Urgency",
        "entity_ai.risk.attention": "Attention · Check Terms",
        "entity_ai.risk.urgent": "Urgent · Deadline Near",

        // Source Badges
        "entity_ai.source.live_ai": "Live AI",
        "entity_ai.source.cached": "Cached",
        "entity_ai.source.demo_fixture": "Demo",
        "entity_ai.source.heuristic": "Local Heuristic",

        // Action Intents — Bill
        "entity_ai.intent.request_vat_invoice": "Request VAT / Tax Invoice",
        "entity_ai.intent.request_vat_invoice.desc": "Ask billing for an itemized VAT/tax receipt with your company tax ID",
        "entity_ai.intent.dispute_or_clarify_charge": "Clarify / Dispute Charge",
        "entity_ai.intent.dispute_or_clarify_charge.desc": "Verify line items, currency, or due date before settlement",
        "entity_ai.intent.expense_handover_brief": "Finance Handover Brief",
        "entity_ai.intent.expense_handover_brief.desc": "Summarize amount, invoice #, and tax deadline for accounting",

        // Action Intents — Parcel
        "entity_ai.intent.customs_or_delivery_inquiry": "Customs / Delivery Inquiry",
        "entity_ai.intent.customs_or_delivery_inquiry.desc": "Ask the carrier about customs clearance, ID docs, or delivery slot",
        "entity_ai.intent.report_delay_or_missing": "Report Delay / Exception",
        "entity_ai.intent.report_delay_or_missing.desc": "Escalate stalled transit or missed ETA with locked tracking #",
        "entity_ai.intent.recipient_handover_brief": "Recipient Handover Sync",
        "entity_ai.intent.recipient_handover_brief.desc": "Share tracking #, carrier, and ETA with teammate or reception",

        // Action Intents — Travel
        "entity_ai.intent.confirm_checkin_and_baggage": "Confirm Check-in & Baggage",
        "entity_ai.intent.confirm_checkin_and_baggage.desc": "Verify terminal, bag-drop cutoff, and carry-on allowance by PNR",
        "entity_ai.intent.request_reschedule_or_refund": "Reschedule / Refund Request",
        "entity_ai.intent.request_reschedule_or_refund.desc": "Request itinerary change or fee waiver quoting flight/train & PNR",
        "entity_ai.intent.itinerary_team_brief": "Team Itinerary Brief",
        "entity_ai.intent.itinerary_team_brief.desc": "Send clean bilingual arrival & schedule notice to your team",

        // Inline Drawer
        "entity_ai.drawer.title": "AI Bilingual Clause Decoder",
        "entity_ai.drawer.bilingual_toggle": "Bilingual",
        "entity_ai.drawer.refresh": "Refresh",
        "entity_ai.drawer.copy_md": "Copy MD",
        "entity_ai.drawer.open_studio": "Full Action Studio",
        "entity_ai.drawer.loading": "Decoding foreign clauses and locking numeric facts…",
        "entity_ai.drawer.disabled_hint": "AI is in local deterministic decode mode. Enable AI in Settings for live translation.",
        "entity_ai.drawer.open_settings": "AI Settings",
        "entity_ai.drawer.summary_heading": "Bilingual Summary",
        "entity_ai.drawer.fields_heading": "Bilingual Field Matrix",
        "entity_ai.drawer.catches_heading": "Hidden Deadlines & Clauses",
        "entity_ai.drawer.next_steps_heading": "Recommended Next Steps",
        "entity_ai.drawer.fact_guard_ok": "Fact-Guard: %lld/%lld numbers & codes locked intact",
        "entity_ai.drawer.fact_guard_warn": "Fact-Guard: %lld/%lld locked (%lld missing)",
        "entity_ai.drawer.toast_copied_md": "Copied bilingual decode Markdown",
        "entity_ai.drawer.toast_copied_val": "Copied %@",

        // Studio Sheet
        "entity_ai.studio.title": "Bilingual Decoder & Concierge Studio",
        "entity_ai.studio.subtitle": "Decode foreign clauses, lock critical numbers, and draft cross-language messages",
        "entity_ai.studio.close": "Done",
        "entity_ai.studio.left_title": "Clause Matrix & Risk Audit",
        "entity_ai.studio.right_title": "Cross-Language Action Concierge",
        "entity_ai.studio.intent_label": "Action Intent",
        "entity_ai.studio.target_lang_label": "Draft Language",
        "entity_ai.studio.auto_vendor_lang": "Vendor Lang (%@)",
        "entity_ai.studio.regenerate_ai": "AI Polish / Refresh",
        "entity_ai.studio.to_label": "To",
        "entity_ai.studio.to_placeholder": "support@provider.com or teammate",
        "entity_ai.studio.note_label": "Extra Note",
        "entity_ai.studio.note_placeholder": "Optional context (company tax ID, preferred slot, seat or invoice note)…",
        "entity_ai.studio.subject_label": "Subject",
        "entity_ai.studio.body_label": "Target Language Draft",
        "entity_ai.studio.back_translation_title": "Mother-Tongue Back-Translation (%@)",
        "entity_ai.studio.back_translation_verify": "Re-verify",
        "entity_ai.studio.back_translation_loading": "Verifying meaning in your mother tongue…",
        "entity_ai.studio.fact_guard_title": "Fact-Guard Anchor Verification",
        "entity_ai.studio.fact_guard_all_ok": "%lld/%lld locked facts intact in draft",
        "entity_ai.studio.fact_guard_missing": "%lld locked fact(s) missing from draft",
        "entity_ai.studio.fact_guard_empty": "No locked numeric anchors detected",
        "entity_ai.studio.insert_missing": "Insert Missing Facts",
        "entity_ai.studio.copy_bilingual": "Copy Bilingual",
        "entity_ai.studio.copy_target": "Copy Target Draft",
        "entity_ai.studio.copied": "Copied",
        "entity_ai.studio.open_compose": "Open in Compose",
        "entity_ai.studio.generating": "Generating cross-language concierge draft and verifying locked facts…",
        "entity_ai.studio.toast_copied_bilingual": "Copied target draft + mother-tongue verification",
        "entity_ai.studio.toast_copied_target": "Copied target-language draft",
        "entity_ai.studio.toast_inserted_missing": "Inserted missing locked facts into draft",
        "entity_ai.studio.toast_compose_ready": "Cross-language draft loaded in Compose",

        // Markdown Export
        "entity_ai.md.title": "Plume Mail · Structured Entity Bilingual Decode",
        "entity_ai.md.source_to_target": "Language Pair",
        "entity_ai.md.risk": "Risk Assessment",
        "entity_ai.md.summary": "Bilingual Summary",
        "entity_ai.md.fields": "Decoded Fields",
        "entity_ai.md.catches": "Hidden Clauses & Deadlines",
        "entity_ai.md.next_steps": "Recommended Actions",
        "entity_ai.md.fact_guard": "Fact-Guard Verification",
        "entity_ai.md.draft": "Cross-Language Concierge Draft",
    ]

    public static let zhHansTable: [String: String] = [
        // Card Footer Entrypoints
        "entity_ai.card.decode_btn": "AI 双语解码",
        "entity_ai.card.hide_btn": "收起 AI 解码",
        "entity_ai.card.studio_btn": "行动工作室",
        "entity_ai.card.fact_guard_short": "%lld/%lld 锚点锁定",
        "entity_ai.card.decode_help": "用 AI 双语解码外语条款、隐性截止日并锁定关键编号与金额",
        "entity_ai.card.studio_help": "打开完整双语条款解码与跨语言客服行动工作室",

        // Risk Levels
        "entity_ai.risk.clear": "低风险 · 状态正常",
        "entity_ai.risk.attention": "需留意 · 核对条款",
        "entity_ai.risk.urgent": "紧急 · 临近截止",

        // Source Badges
        "entity_ai.source.live_ai": "实时 AI",
        "entity_ai.source.cached": "已缓存",
        "entity_ai.source.demo_fixture": "演示样例",
        "entity_ai.source.heuristic": "本地解码",

        // Action Intents — Bill
        "entity_ai.intent.request_vat_invoice": "补开 VAT / 税务发票",
        "entity_ai.intent.request_vat_invoice.desc": "向商户账单部门申请开具含企业税号与明细的正式税务发票",
        "entity_ai.intent.dispute_or_clarify_charge": "账单核对 / 争议质询",
        "entity_ai.intent.dispute_or_clarify_charge.desc": "付款前核实扣费明细、币种汇率或账单截止日",
        "entity_ai.intent.expense_handover_brief": "财务报销交接简报",
        "entity_ai.intent.expense_handover_brief.desc": "整理金额、发票号与税票时限，一键同步财务团队",

        // Action Intents — Parcel
        "entity_ai.intent.customs_or_delivery_inquiry": "清关 / 派送进度查询",
        "entity_ai.intent.customs_or_delivery_inquiry.desc": "向承运商询问跨境清关状态、证件补充或预约派送时段",
        "entity_ai.intent.report_delay_or_missing": "延误催单 / 异常申诉",
        "entity_ai.intent.report_delay_or_missing.desc": "锁定运单号向客服升级轨迹停滞或超时未送达问题",
        "entity_ai.intent.recipient_handover_brief": "收件人与前台同步",
        "entity_ai.intent.recipient_handover_brief.desc": "将承运商、运单号与预计送达时间双语同步给代收人",

        // Action Intents — Travel
        "entity_ai.intent.confirm_checkin_and_baggage": "值机截载与行李确认",
        "entity_ai.intent.confirm_checkin_and_baggage.desc": "凭 PNR 确认航站楼、托运截载时间与免费行李额",
        "entity_ai.intent.request_reschedule_or_refund": "改签 / 退票政策申请",
        "entity_ai.intent.request_reschedule_or_refund.desc": "引用车次/航班号与 PNR 申请行程变更或退改费减免",
        "entity_ai.intent.itinerary_team_brief": "团队行程同步简报",
        "entity_ai.intent.itinerary_team_brief.desc": "向同行同事或接机团队发送清晰的双语出发/到达简报",

        // Inline Drawer
        "entity_ai.drawer.title": "AI 双语条款解码",
        "entity_ai.drawer.bilingual_toggle": "双语对照",
        "entity_ai.drawer.refresh": "刷新",
        "entity_ai.drawer.copy_md": "复制 MD",
        "entity_ai.drawer.open_studio": "打开完整工作室",
        "entity_ai.drawer.loading": "正在解码外语条款并锁定关键编号与金额…",
        "entity_ai.drawer.disabled_hint": "当前为本地确定性双语解码；在设置中开启 AI 可获得实时大模型深度译文。",
        "entity_ai.drawer.open_settings": "AI 设置",
        "entity_ai.drawer.summary_heading": "双语摘要",
        "entity_ai.drawer.fields_heading": "双语字段对照",
        "entity_ai.drawer.catches_heading": "隐性截止日与条款提醒",
        "entity_ai.drawer.next_steps_heading": "建议下一步",
        "entity_ai.drawer.fact_guard_ok": "Fact-Guard 核验：%lld/%lld 关键编号与金额已锁定保真",
        "entity_ai.drawer.fact_guard_warn": "Fact-Guard 核验：%lld/%lld 已锁定（%lld 项缺失）",
        "entity_ai.drawer.toast_copied_md": "已复制双语解码 Markdown 报告",
        "entity_ai.drawer.toast_copied_val": "已复制 %@",

        // Studio Sheet
        "entity_ai.studio.title": "双语条款解码与跨语言行动工作室",
        "entity_ai.studio.subtitle": "外语条款逐项解码 · 关键编号 Fact-Guard 锁定 · 母语回译核验 · 一键转入写信窗",
        "entity_ai.studio.close": "完成",
        "entity_ai.studio.left_title": "双语字段矩阵与隐性条款核查",
        "entity_ai.studio.right_title": "跨语言客服 / 交接行动生成器",
        "entity_ai.studio.intent_label": "行动意图",
        "entity_ai.studio.target_lang_label": "发送语种",
        "entity_ai.studio.auto_vendor_lang": "对方语种 (%@)",
        "entity_ai.studio.regenerate_ai": "AI 实时润色",
        "entity_ai.studio.to_label": "收件人",
        "entity_ai.studio.to_placeholder": "support@provider.com 或内部同事邮箱",
        "entity_ai.studio.note_label": "补充说明",
        "entity_ai.studio.note_placeholder": "可选补充（公司税号、期望派送时段、座位或报销备注）…",
        "entity_ai.studio.subject_label": "邮件主题",
        "entity_ai.studio.body_label": "目标语正文（可编辑）",
        "entity_ai.studio.back_translation_title": "母语回译核验 (%@)",
        "entity_ai.studio.back_translation_verify": "重新核验",
        "entity_ai.studio.back_translation_loading": "正在用您的母语回译核验语义…",
        "entity_ai.studio.fact_guard_title": "Fact-Guard 锚点保真核验",
        "entity_ai.studio.fact_guard_all_ok": "草稿已完整保留 %lld/%lld 个锁定锚点",
        "entity_ai.studio.fact_guard_missing": "草稿缺少 %lld 个关键编号或金额锚点",
        "entity_ai.studio.fact_guard_empty": "当前实体暂无强制锁定锚点",
        "entity_ai.studio.insert_missing": "一键补全缺失锚点",
        "entity_ai.studio.copy_bilingual": "复制双语核验稿",
        "entity_ai.studio.copy_target": "复制目标语正文",
        "entity_ai.studio.copied": "已复制",
        "entity_ai.studio.open_compose": "一键打开写信窗",
        "entity_ai.studio.generating": "正在生成跨语言行动草稿并核验关键事实锚点…",
        "entity_ai.studio.toast_copied_bilingual": "已复制目标语正文与母语回译核验稿",
        "entity_ai.studio.toast_copied_target": "已复制目标语邮件正文",
        "entity_ai.studio.toast_inserted_missing": "已将缺失的关键编号与金额补全至正文",
        "entity_ai.studio.toast_compose_ready": "跨语言草稿已填入写信窗",

        // Markdown Export
        "entity_ai.md.title": "Plume Mail · 结构化实体 AI 双语解码报告",
        "entity_ai.md.source_to_target": "语言方向",
        "entity_ai.md.risk": "风险评估",
        "entity_ai.md.summary": "双语摘要",
        "entity_ai.md.fields": "字段对照",
        "entity_ai.md.catches": "隐性条款与截止提醒",
        "entity_ai.md.next_steps": "建议行动",
        "entity_ai.md.fact_guard": "Fact-Guard 保真核验",
        "entity_ai.md.draft": "跨语言行动草稿",
    ]
}
