import Foundation

/// Complete symmetric English & Simplified Chinese localization table for
/// Thread Participants AI Bilingual Stakeholder Matrix & Targeted Nudge Studio.
public enum ThreadStakeholdersAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "participants.ai_studio.cta": "AI Stakeholder Matrix",
        "participants.ai_studio.cta_help": "Analyze decision roles, bilingual stances, dropped CC alerts, and draft targeted nudges",

        "st_ai.role.decision_maker": "Decision Maker",
        "st_ai.role.approver": "Approver",
        "st_ai.role.blocker": "Blocker",
        "st_ai.role.action_owner": "Action Owner",
        "st_ai.role.observer": "Observer",

        "st_ai.formality.executive": "Executive",
        "st_ai.formality.formal": "Formal",
        "st_ai.formality.neutral": "Neutral",
        "st_ai.formality.collaborative": "Collaborative",

        "st_ai.formality.short.executive": "Exec",
        "st_ai.formality.short.formal": "Formal",
        "st_ai.formality.short.neutral": "Standard",
        "st_ai.formality.short.collaborative": "Warm",

        "st_ai.studio.title": "AI Stakeholder Matrix & Nudge Studio",
        "st_ai.studio.subtitle": "%lld participants · Cross-language role, stance & CC continuity intelligence",
        "st_ai.studio.output_lang": "Brief Output",
        "st_ai.studio.refresh": "Refresh",
        "st_ai.studio.refresh_help": "Bypass 6-hour cache and re-analyze the thread",
        "st_ai.studio.nudge_blockers": "Nudge Blockers & Deciders",
        "st_ai.studio.close": "Done",
        "st_ai.studio.loading": "Hydrating thread & mapping bilingual stakeholders…",
        "st_ai.studio.retry": "Retry Analysis",
        "st_ai.studio.badge.demo": "Demo Scenario",
        "st_ai.studio.badge.live": "Live AI",
        "st_ai.studio.badge.cached": "Cached",
        "st_ai.studio.badge.heuristic": "Local Analysis",
        "st_ai.studio.ai_disabled_notice": "AI is disabled; showing local structural analysis. Enable AI in Settings for live cross-language synthesis.",
        "st_ai.studio.open_ai_settings": "AI Settings…",

        "st_ai.studio.consensus_title": "Thread Consensus & Next Step",
        "st_ai.studio.next_step_prefix": "Recommended Next Step:",
        "st_ai.studio.copy_brief": "Copy Bilingual Brief",
        "st_ai.studio.copied_brief": "Copied Brief",

        "st_ai.studio.dropped_title": "%lld stakeholder(s) dropped from the latest reply",
        "st_ai.studio.dropped_item_meta": "Last active at msg #%lld · %@",
        "st_ai.studio.reloop_cta": "Re-Loop",

        "st_ai.studio.filter.all": "All (%lld)",
        "st_ai.studio.empty_filter": "No stakeholders match this role filter.",

        "st_ai.card.external": "External",
        "st_ai.card.vip": "VIP",
        "st_ai.card.dropped": "Dropped in Latest",
        "st_ai.card.msg_count": "%lld msgs",
        "st_ai.card.open_asks": "Open Asks & Commitments",
        "st_ai.card.draft_nudge": "Draft Nudge",

        "st_ai.dropped.reason_external": "External stakeholder appeared in msg #%lld but is missing from the latest reply's To/CC.",
        "st_ai.dropped.reason_internal": "Participant appeared in msg #%lld and was omitted from the latest reply.",

        "st_ai.nudge.title": "Targeted Cross-Language Nudge",
        "st_ai.nudge.close_drawer": "Hide Nudge Drawer",
        "st_ai.nudge.targets_label": "Recipients (%lld)",
        "st_ai.nudge.intent_label": "Nudge Intent",
        "st_ai.nudge.lang_label": "Target Language",
        "st_ai.nudge.lang_auto_hint": "Matched to %@",
        "st_ai.nudge.restore_cc": "Restore dropped stakeholder(s) in CC (%lld)",
        "st_ai.nudge.glossary_badge": "%lld glossary terms active",
        "st_ai.nudge.note_label": "Custom Instruction (Optional)",
        "st_ai.nudge.note_placeholder": "e.g. Confirm Friday 5pm JST cutoff and keep PO-2027-091 intact…",
        "st_ai.nudge.generate": "Generate Targeted Nudge",
        "st_ai.nudge.regenerate": "Regenerate",
        "st_ai.nudge.generating": "Drafting culturally calibrated nudge…",
        "st_ai.nudge.subject_label": "Subject",
        "st_ai.nudge.body_label": "Message Body (%@)",
        "st_ai.nudge.cultural_note": "Register & Cultural Tip",
        "st_ai.nudge.back_translation_toggle": "Back-Translation Verification (%@)",
        "st_ai.nudge.fact_guard.none": "Fact Guard: No numeric figures, dates, or reference codes required.",
        "st_ai.nudge.fact_guard.clean": "Fact Guard: All %lld key dates, figures, codes & emails preserved.",
        "st_ai.nudge.fact_guard.missing": "Fact Guard Warning — Missing in draft: %@",
        "st_ai.nudge.copy_bilingual": "Copy Bilingual Brief",
        "st_ai.nudge.copied_bilingual": "Copied",
        "st_ai.nudge.open_compose": "Open in Compose",
        "st_ai.nudge.empty_hint": "Choose an intent and target language to generate a language-matched alignment nudge.",
        "st_ai.nudge.ai_disabled": "Enable AI in Settings to draft live responses.",

        "st_ai.nudge.intent.request_decision": "Request Decision",
        "st_ai.nudge.intent.request_decision.desc": "Ask decision maker for clear sign-off",
        "st_ai.nudge.intent.unblock_issue": "Unblock Issue",
        "st_ai.nudge.intent.unblock_issue.desc": "Resolve open risk or blocker",
        "st_ai.nudge.intent.re_loop_dropped": "Re-Loop Dropped",
        "st_ai.nudge.intent.re_loop_dropped.desc": "Bring omitted CC party back in",
        "st_ai.nudge.intent.confirm_ownership": "Confirm Ownership",
        "st_ai.nudge.intent.confirm_ownership.desc": "Lock action owner, dates & figures",
    ]

    public static let zhHansTable: [String: String] = [
        "participants.ai_studio.cta": "AI 干系人双语矩阵",
        "participants.ai_studio.cta_help": "智能识别决策角色、双语立场、遗漏抄送预警并生成跨语种精准催办",

        "st_ai.role.decision_maker": "拍板决策人",
        "st_ai.role.approver": "审批人",
        "st_ai.role.blocker": "阻塞 / 风险方",
        "st_ai.role.action_owner": "执行负责人",
        "st_ai.role.observer": "旁观知会方",

        "st_ai.formality.executive": "高管简练",
        "st_ai.formality.formal": "正式严谨",
        "st_ai.formality.neutral": "标准商务",
        "st_ai.formality.collaborative": "协作亲和",

        "st_ai.formality.short.executive": "高管",
        "st_ai.formality.short.formal": "正式",
        "st_ai.formality.short.neutral": "标准",
        "st_ai.formality.short.collaborative": "协作",

        "st_ai.studio.title": "AI 干系人双语矩阵与精准催办台",
        "st_ai.studio.subtitle": "共 %lld 位参与者 · 跨语种角色识别、立场研判与抄送断链预警",
        "st_ai.studio.output_lang": "简报语言",
        "st_ai.studio.refresh": "刷新分析",
        "st_ai.studio.refresh_help": "跳过 6 小时缓存并重新分析整条邮件线程",
        "st_ai.studio.nudge_blockers": "批量催办决策与阻塞方",
        "st_ai.studio.close": "完成",
        "st_ai.studio.loading": "正在拉取完整线程并构建双语干系人矩阵…",
        "st_ai.studio.retry": "重试分析",
        "st_ai.studio.badge.demo": "演示场景",
        "st_ai.studio.badge.live": "实时 AI",
        "st_ai.studio.badge.cached": "已缓存",
        "st_ai.studio.badge.heuristic": "本地结构分析",
        "st_ai.studio.ai_disabled_notice": "当前未开启 AI，已展示本地结构化分析；前往设置开启 AI 可启用跨语种深度语义研判。",
        "st_ai.studio.open_ai_settings": "AI 设置…",

        "st_ai.studio.consensus_title": "线程共识态势与下一步建议",
        "st_ai.studio.next_step_prefix": "建议下一步：",
        "st_ai.studio.copy_brief": "复制双语简报",
        "st_ai.studio.copied_brief": "已复制简报",

        "st_ai.studio.dropped_title": "检测到 %lld 位关键成员在最新回复中被遗漏抄送",
        "st_ai.studio.dropped_item_meta": "最后活跃于第 %lld 封 · %@",
        "st_ai.studio.reloop_cta": "一键拉回",

        "st_ai.studio.filter.all": "全部 (%lld)",
        "st_ai.studio.empty_filter": "当前角色筛选下暂无干系人。",

        "st_ai.card.external": "外部",
        "st_ai.card.vip": "VIP",
        "st_ai.card.dropped": "最新回复已漏抄",
        "st_ai.card.msg_count": "%lld 封",
        "st_ai.card.open_asks": "待跟进诉求与承诺",
        "st_ai.card.draft_nudge": "定向催办",

        "st_ai.dropped.reason_external": "该外部干系人曾参与第 %lld 封邮件，但在最新一轮收件/抄送列表中缺失。",
        "st_ai.dropped.reason_internal": "该成员曾参与第 %lld 封邮件，但在最新回复中被移除。",

        "st_ai.nudge.title": "跨语种定向催办草稿台",
        "st_ai.nudge.close_drawer": "收起催办抽屉",
        "st_ai.nudge.targets_label": "目标收件人（%lld）",
        "st_ai.nudge.intent_label": "沟通意图",
        "st_ai.nudge.lang_label": "目标语种",
        "st_ai.nudge.lang_auto_hint": "已自动匹配 %@",
        "st_ai.nudge.restore_cc": "在抄送中自动拉回漏抄成员（%lld 人）",
        "st_ai.nudge.glossary_badge": "已注入 %lld 条术语规则",
        "st_ai.nudge.note_label": "补充指令（可选）",
        "st_ai.nudge.note_placeholder": "例如：确认本周五 17:00 JST 截止节点，务必保留 PO-2027-091…",
        "st_ai.nudge.generate": "生成跨语种催办",
        "st_ai.nudge.regenerate": "重新生成",
        "st_ai.nudge.generating": "正在按目标语域与礼仪生成定向催办…",
        "st_ai.nudge.subject_label": "邮件主题",
        "st_ai.nudge.body_label": "邮件正文（%@）",
        "st_ai.nudge.cultural_note": "语域与跨文化提示",
        "st_ai.nudge.back_translation_toggle": "双语回译核验（%@）",
        "st_ai.nudge.fact_guard.none": "事实守卫：当前无需校验金额、日期或合同编号。",
        "st_ai.nudge.fact_guard.clean": "事实守卫：已完整保留全部 %lld 项关键日期、金额、编号与邮箱。",
        "st_ai.nudge.fact_guard.missing": "事实守卫警告 — 草稿缺失关键要素：%@",
        "st_ai.nudge.copy_bilingual": "复制双语对照",
        "st_ai.nudge.copied_bilingual": "已复制",
        "st_ai.nudge.open_compose": "打开写信窗口",
        "st_ai.nudge.empty_hint": "选择沟通意图与目标语种，一键生成贴合对方语域的定向对齐催办。",
        "st_ai.nudge.ai_disabled": "前往设置启用 AI 后即可实时生成定向催办。",

        "st_ai.nudge.intent.request_decision": "请求拍板",
        "st_ai.nudge.intent.request_decision.desc": "向决策人请示明确拍板签字",
        "st_ai.nudge.intent.unblock_issue": "解除阻塞",
        "st_ai.nudge.intent.unblock_issue.desc": "推动化解当前风险与卡点",
        "st_ai.nudge.intent.re_loop_dropped": "拉回漏抄方",
        "st_ai.nudge.intent.re_loop_dropped.desc": "得体同步最新进展并补回抄送",
        "st_ai.nudge.intent.confirm_ownership": "确认权责",
        "st_ai.nudge.intent.confirm_ownership.desc": "锁定交付负责人、日期与金额",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArguments(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArguments(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: arguments)
    }
}
