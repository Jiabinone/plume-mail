import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization catalog for Compose AI Multi-Touch Cross-Language
/// Follow-Up Sequence Architect Studio (`compose_seq.*`).
public enum ComposeFollowUpSequenceL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar button
        "compose_seq.toolbar.label": "Sequence",
        "compose_seq.toolbar.help": "AI Multi-Touch Cross-Language Follow-Up Sequence Architect Studio",
        "compose_seq.toolbar.accessibility": "Open Cross-Language Follow-Up Sequence Studio",

        // Sheet Header & Badges
        "compose_seq.sheet.title": "Cross-Language Follow-Up Sequence Studio",
        "compose_seq.sheet.subtitle": "Architect 3- or 4-step culturally calibrated follow-ups with native back-translation and draft staging",
        "compose_seq.sheet.done": "Done",
        "compose_seq.badge.glossary_fmt": "%lld Glossary",
        "compose_seq.badge.glossary_none": "0 Glossary",
        "compose_seq.badge.live_local_fmt": "Local AI · %@",
        "compose_seq.badge.live_cloud_fmt": "Live AI · %@",
        "compose_seq.badge.demo": "Demo Stream",
        "compose_seq.badge.ai_off": "AI Off",

        // Grounding & Controls
        "compose_seq.grounding.draft_chars_fmt": "Draft: %lld chars",
        "compose_seq.grounding.recipient_fmt": "To: %@",
        "compose_seq.grounding.no_recipient": "No recipient set",
        "compose_seq.grounding.window_fmt": "Window: %@",
        "compose_seq.grounding.load_sample": "Load Sample Draft",
        "compose_seq.controls.goal_label": "Business Scenario",
        "compose_seq.controls.target_lang": "Target Language",
        "compose_seq.controls.curve_label": "Cultural Escalation",
        "compose_seq.controls.cadence_label": "Touch Cadence",

        // Goals
        "compose_seq.goal.partnership_proposal.title": "Proposal / Partnership",
        "compose_seq.goal.partnership_proposal.subtitle": "Value nudge & alignment",
        "compose_seq.goal.vendor_escalation.title": "Vendor / Procurement",
        "compose_seq.goal.vendor_escalation.subtitle": "SLA & milestone chase",
        "compose_seq.goal.executive_decision.title": "Executive Sign-Off",
        "compose_seq.goal.executive_decision.subtitle": "BLUF & quick approval",
        "compose_seq.goal.recruiting_outreach.title": "Global Recruiting",
        "compose_seq.goal.recruiting_outreach.subtitle": "Interview & offer pulse",
        "compose_seq.goal.renewal_confirmation.title": "Renewal / Scope",
        "compose_seq.goal.renewal_confirmation.subtitle": "ROI & contract closure",

        // Curves
        "compose_seq.curve.gentle_deferential.title": "Gentle & Deferential",
        "compose_seq.curve.gentle_deferential.subtitle": "Relationship-first, zero pushiness",
        "compose_seq.curve.balanced_executive.title": "Balanced Executive",
        "compose_seq.curve.balanced_executive.subtitle": "Warm Day +3, clear Day +7",
        "compose_seq.curve.crisp_direct.title": "Crisp & Direct",
        "compose_seq.curve.crisp_direct.subtitle": "Time-saving decision focus",

        // Cadences
        "compose_seq.cadence.three_steps.title": "3 Steps (0 / +3 / +7)",
        "compose_seq.cadence.three_steps.subtitle": "Day 0 → Day +3 → Day +7",
        "compose_seq.cadence.four_steps.title": "4 Steps (0 / +3 / +7 / +12)",
        "compose_seq.cadence.four_steps.subtitle": "Day 0 → +3 → +7 → +12",

        // Pressure Levels
        "compose_seq.pressure.low": "Low Pressure",
        "compose_seq.pressure.moderate": "Balanced Nudge",
        "compose_seq.pressure.firm": "Clear Progression",

        // Streaming & Telemetry
        "compose_seq.action.generate": "Generate Sequence",
        "compose_seq.action.regenerate": "Regenerate Sequence",
        "compose_seq.action.stop": "Stop",
        "compose_seq.action.open_settings": "Open AI Settings",
        "compose_seq.hud.ttft": "TTFT",
        "compose_seq.hud.elapsed": "Elapsed",
        "compose_seq.hud.speed": "Speed",
        "compose_seq.hud.glossary_fmt": "%lld Injected",
        "compose_seq.reasoning.live": "Responses API Reasoning Live...",
        "compose_seq.reasoning.title": "Responses API Reasoning Trace",
        "compose_seq.reasoning.chars_fmt": "%lld chars",
        "compose_seq.reasoning.copy": "Copy Trace",
        "compose_seq.reasoning.copied": "Copied",
        "compose_seq.preview.title": "Streaming Follow-Up Sequence Output",
        "compose_seq.preview.streaming_badge": "Streaming",

        // Fact Guard
        "compose_seq.fact_guard.consistent_fmt": "Fact Guard: All %lld anchor(s) verified across sequence",
        "compose_seq.fact_guard.none": "Fact Guard: No numeric/date anchors detected in Day 0 draft",
        "compose_seq.fact_guard.missing_fmt": "Fact Guard: %lld anchor(s) missing in follow-ups: %@",

        // Step Cards
        "compose_seq.card.step_day0_fmt": "Step %lld · Day 0",
        "compose_seq.card.step_dayn_fmt": "Step %lld · Day +%lld",
        "compose_seq.card.subject_label": "Subject",
        "compose_seq.card.body_label": "Target Language Draft (Editable)",
        "compose_seq.card.back_translation": "Native Back-Translation",
        "compose_seq.card.cultural_tip": "Cultural Etiquette Note",
        "compose_seq.card.apply_step": "Apply to Draft",
        "compose_seq.card.copy_step": "Copy",
        "compose_seq.card.copied_step": "Copied",
        "compose_seq.card.expand": "Expand",
        "compose_seq.card.collapse": "Collapse",

        // Footer Actions & Status
        "compose_seq.action.apply_step1": "Apply Step 1 to Draft",
        "compose_seq.action.save_followup_drafts_fmt": "Save Follow-Up Drafts (Step 2–%lld)",
        "compose_seq.action.saving_drafts": "Saving Drafts...",
        "compose_seq.action.copy_markdown": "Copy Bilingual Playbook",
        "compose_seq.action.copied_markdown": "Playbook Copied",
        "compose_seq.status.ready": "Ready",
        "compose_seq.status.thinking": "Architecting cadence & cultural register...",
        "compose_seq.status.streaming": "Streaming multi-touch sequence...",
        "compose_seq.status.canceled": "Generation stopped",
        "compose_seq.status.completed_fmt": "%lld-step sequence ready",
        "compose_seq.status.applied_step_fmt": "Applied Step %lld to active compose draft",
        "compose_seq.status.saved_drafts_fmt": "Saved %lld follow-up draft(s) to Drafts",
        "compose_seq.toast.applied_step_fmt": "Applied Step %lld (signature preserved)",
        "compose_seq.toast.saved_drafts_fmt": "Saved %lld follow-up draft(s) for Step 2+",
        "compose_seq.toast.copied_markdown": "Copied bilingual follow-up playbook Markdown",
        "compose_seq.toast.loaded_sample": "Loaded cross-border sample draft",

        // Notices & Empty State
        "compose_seq.notice.privacy_title": "Cloud AI Blocked by Local-Only Privacy Mode",
        "compose_seq.notice.privacy_subtitle": "Switch to a local AI endpoint or relax Compose Local-Only privacy settings to stream sequences.",
        "compose_seq.notice.ai_disabled_title": "AI Assistant Is Disabled",
        "compose_seq.notice.ai_disabled_subtitle": "Enable AI in Settings to stream culturally calibrated multi-touch follow-up sequences.",
        "compose_seq.empty.title": "Architect a Cross-Language Follow-Up Cadence",
        "compose_seq.empty.subtitle": "Choose a business scenario, target language, and escalation curve, then generate a 3- or 4-step sequence with native back-translation.",
        "compose_seq.draft_banner.title_fmt": "[Follow-Up Plan · Step %lld · Day +%lld · %@]",
        "compose_seq.markdown.header": "Cross-Language Follow-Up Sequence Playbook",
        "compose_seq.markdown.goal": "Scenario",
        "compose_seq.markdown.language": "Target Language",
        "compose_seq.markdown.curve": "Escalation Curve",
        "compose_seq.markdown.window": "Recommended Delivery Window",
        "compose_seq.markdown.facts": "Fact Guard Anchors",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar button
        "compose_seq.toolbar.label": "跟进序列",
        "compose_seq.toolbar.help": "写信跨语种多触点跟进序列 AI 架构师与双语节奏工作室",
        "compose_seq.toolbar.accessibility": "打开跨语种多触点跟进序列工作室",

        // Sheet Header & Badges
        "compose_seq.sheet.title": "跨语种多触点跟进序列 AI 工作室",
        "compose_seq.sheet.subtitle": "结合文化礼仪递增曲线、母语回译核验与报价/日期事实守卫，一键编排 3 步或 4 步跟进序列",
        "compose_seq.sheet.done": "完成",
        "compose_seq.badge.glossary_fmt": "%lld 条术语",
        "compose_seq.badge.glossary_none": "0 条术语",
        "compose_seq.badge.live_local_fmt": "本地 AI · %@",
        "compose_seq.badge.live_cloud_fmt": "云端 AI · %@",
        "compose_seq.badge.demo": "流式演示",
        "compose_seq.badge.ai_off": "AI 未启用",

        // Grounding & Controls
        "compose_seq.grounding.draft_chars_fmt": "草稿：%lld 字",
        "compose_seq.grounding.recipient_fmt": "收件人：%@",
        "compose_seq.grounding.no_recipient": "暂未填写收件人",
        "compose_seq.grounding.window_fmt": "投递时段：%@",
        "compose_seq.grounding.load_sample": "载入跨国示例草稿",
        "compose_seq.controls.goal_label": "业务场景预设",
        "compose_seq.controls.target_lang": "目标语种",
        "compose_seq.controls.curve_label": "文化礼仪递增曲线",
        "compose_seq.controls.cadence_label": "触点步数与节奏",

        // Goals
        "compose_seq.goal.partnership_proposal.title": "商务合作 / 提案",
        "compose_seq.goal.partnership_proposal.subtitle": "价值补充与协同推进",
        "compose_seq.goal.vendor_escalation.title": "采购 / 供应商催办",
        "compose_seq.goal.vendor_escalation.subtitle": "SLA 与交付节点确认",
        "compose_seq.goal.executive_decision.title": "高管决策请示",
        "compose_seq.goal.executive_decision.subtitle": "结论先行与快速拍板",
        "compose_seq.goal.recruiting_outreach.title": "海外招聘跟进",
        "compose_seq.goal.recruiting_outreach.subtitle": "面试邀约与 Offer 脉冲",
        "compose_seq.goal.renewal_confirmation.title": "客户续约 / 确认",
        "compose_seq.goal.renewal_confirmation.subtitle": "ROI 强化与条款落定",

        // Curves
        "compose_seq.curve.gentle_deferential.title": "柔和谦逊",
        "compose_seq.curve.gentle_deferential.subtitle": "关系优先、零压迫感收口",
        "compose_seq.curve.balanced_executive.title": "平衡专业",
        "compose_seq.curve.balanced_executive.subtitle": "Day +3 轻推，Day +7 破局",
        "compose_seq.curve.crisp_direct.title": "干脆高效",
        "compose_seq.curve.crisp_direct.subtitle": "直奔决策与明确时间线",

        // Cadences
        "compose_seq.cadence.three_steps.title": "3 步（0 / +3 / +7）",
        "compose_seq.cadence.three_steps.subtitle": "Day 0 → Day +3 → Day +7",
        "compose_seq.cadence.four_steps.title": "4 步（0 / +3 / +7 / +12）",
        "compose_seq.cadence.four_steps.subtitle": "Day 0 → +3 → +7 → +12",

        // Pressure Levels
        "compose_seq.pressure.low": "低压力礼貌",
        "compose_seq.pressure.moderate": "适中推进",
        "compose_seq.pressure.firm": "明确拍板",

        // Streaming & Telemetry
        "compose_seq.action.generate": "流式编排跟进序列",
        "compose_seq.action.regenerate": "重新生成序列",
        "compose_seq.action.stop": "停止",
        "compose_seq.action.open_settings": "打开 AI 设置",
        "compose_seq.hud.ttft": "首字延迟",
        "compose_seq.hud.elapsed": "耗时",
        "compose_seq.hud.speed": "速率",
        "compose_seq.hud.glossary_fmt": "已注入 %lld 条",
        "compose_seq.reasoning.live": "Responses API 正在推演序列...",
        "compose_seq.reasoning.title": "Responses API 推理轨迹",
        "compose_seq.reasoning.chars_fmt": "%lld 字",
        "compose_seq.reasoning.copy": "复制轨迹",
        "compose_seq.reasoning.copied": "已复制",
        "compose_seq.preview.title": "实时流式序列预览",
        "compose_seq.preview.streaming_badge": "流式输出中",

        // Fact Guard
        "compose_seq.fact_guard.consistent_fmt": "事实守卫：已核验全部 %lld 项金额/日期/编号在序列中一致保留",
        "compose_seq.fact_guard.none": "事实守卫：Day 0 草稿未检测到数值或日期锚点",
        "compose_seq.fact_guard.missing_fmt": "事实守卫：后续跟进中缺少 %lld 项原草稿锚点：%@",

        // Step Cards
        "compose_seq.card.step_day0_fmt": "第 %lld 步 · Day 0",
        "compose_seq.card.step_dayn_fmt": "第 %lld 步 · Day +%lld",
        "compose_seq.card.subject_label": "邮件主题",
        "compose_seq.card.body_label": "目标语正文（可直接微调）",
        "compose_seq.card.back_translation": "中文回译核验",
        "compose_seq.card.cultural_tip": "跨文化分寸提示",
        "compose_seq.card.apply_step": "应用到当前草稿",
        "compose_seq.card.copy_step": "复制",
        "compose_seq.card.copied_step": "已复制",
        "compose_seq.card.expand": "展开",
        "compose_seq.card.collapse": "收起",

        // Footer Actions & Status
        "compose_seq.action.apply_step1": "应用第 1 步到草稿",
        "compose_seq.action.save_followup_drafts_fmt": "保存后续草稿（Step 2–%lld）",
        "compose_seq.action.saving_drafts": "正在保存草稿...",
        "compose_seq.action.copy_markdown": "复制双语剧本 Markdown",
        "compose_seq.action.copied_markdown": "剧本已复制",
        "compose_seq.status.ready": "就绪",
        "compose_seq.status.thinking": "正在推演文化礼仪与节奏...",
        "compose_seq.status.streaming": "正在流式生成多触点序列...",
        "compose_seq.status.canceled": "已停止生成",
        "compose_seq.status.completed_fmt": "已完成 %lld 步跨语种跟进序列",
        "compose_seq.status.applied_step_fmt": "已将第 %lld 步应用到当前写信草稿",
        "compose_seq.status.saved_drafts_fmt": "已将 %lld 封后续跟进保存至草稿箱",
        "compose_seq.toast.applied_step_fmt": "已应用第 %lld 步到草稿（已保留签名）",
        "compose_seq.toast.saved_drafts_fmt": "已将第 2 步起共 %lld 封跟进保存为本地草稿",
        "compose_seq.toast.copied_markdown": "已复制整套双语跟进剧本 Markdown",
        "compose_seq.toast.loaded_sample": "已载入跨国商务演示草稿",

        // Notices & Empty State
        "compose_seq.notice.privacy_title": "仅本地写信隐私模式已拦截云端 AI",
        "compose_seq.notice.privacy_subtitle": "请切换为本地 AI 端点，或在隐私设置中放宽「仅本地翻译与写信」以流式编排跟进序列。",
        "compose_seq.notice.ai_disabled_title": "AI 助手尚未开启",
        "compose_seq.notice.ai_disabled_subtitle": "请在设置中开启 AI，即可实时流式生成跨语种多触点跟进序列与母语回译。",
        "compose_seq.empty.title": "编排跨语种多触点跟进序列",
        "compose_seq.empty.subtitle": "选择业务场景、目标语种与文化礼仪递增曲线，一键生成 3 步或 4 步跟进邮件、中文回译核验及待发草稿。",
        "compose_seq.draft_banner.title_fmt": "[跟进序列规划 · 第 %lld 步 · Day +%lld · %@]",
        "compose_seq.markdown.header": "跨语种多触点跟进序列双语剧本",
        "compose_seq.markdown.goal": "业务场景",
        "compose_seq.markdown.language": "目标语种",
        "compose_seq.markdown.curve": "礼仪曲线",
        "compose_seq.markdown.window": "建议投递时段",
        "compose_seq.markdown.facts": "事实守卫锚点",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let table = isZh ? zhHansTable : enTable
        if let hit = table[key] {
            return hit
        }
        if let fallback = enTable[key] {
            return fallback
        }
        return key
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
