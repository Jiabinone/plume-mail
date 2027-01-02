import Foundation

/// Symmetric EN and ZH-Hans localization table for the Reader AI Bilingual Executive Forward
/// & Stakeholder Handoff Studio.
public enum ReaderBilingualForwardL10n {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static var englishKeys: Set<String> { Set(en.keys) }
    public static var chineseKeys: Set<String> { Set(zhHans.keys) }

    private static let en: [String: String] = [
        "bilingual_forward.trigger.help": "AI Bilingual Executive Forward & Handoff Studio",

        "bilingual_forward.sheet.title": "AI Bilingual Executive Forward Studio",
        "bilingual_forward.sheet.subtitle": "Distill a foreign-language email into an audience-tailored executive brief with bilingual excerpts, glossary notes, and Fact Guard.",
        "bilingual_forward.sheet.close": "Done",

        "bilingual_forward.badge.ai_source": "AI · %@",
        "bilingual_forward.badge.ai_with_latency": "AI · %@ · %dms",
        "bilingual_forward.badge.demo_offline": "Demo / Offline",
        "bilingual_forward.badge.local_endpoint": "Local AI (%@)",
        "bilingual_forward.badge.cloud_endpoint": "Cloud AI (%@)",
        "bilingual_forward.badge.source_lang": "Source: %@",
        "bilingual_forward.badge.recommended": "Recommended",

        "bilingual_forward.audience.label": "Audience",
        "bilingual_forward.audience.executive": "Executive",
        "bilingual_forward.audience.financeLegal": "Finance / Legal",
        "bilingual_forward.audience.engineeringOps": "Engineering / Ops",
        "bilingual_forward.audience.externalPartner": "External Partner",

        "bilingual_forward.intent.label": "Intent",
        "bilingual_forward.intent.blufDigest": "BLUF Digest",
        "bilingual_forward.intent.decisionRequest": "Decision Ask",
        "bilingual_forward.intent.actionAssignment": "Action Handoff",
        "bilingual_forward.intent.fyiContext": "FYI Context",

        "bilingual_forward.lang.target": "Brief Language",
        "bilingual_forward.note.placeholder": "Optional forwarder note (e.g. Ask CFO if we can approve $18k by Friday)…",

        "bilingual_forward.action.generate": "Generate Brief",
        "bilingual_forward.action.regenerate": "Regenerate",
        "bilingual_forward.action.generating": "Synthesizing…",
        "bilingual_forward.action.copy_markdown": "Copy Markdown",
        "bilingual_forward.action.copy_plain": "Copy Plain Text",
        "bilingual_forward.action.copied": "Copied",
        "bilingual_forward.action.open_compose": "Open in Forward Compose",

        "bilingual_forward.severity.high": "High Risk",
        "bilingual_forward.severity.medium": "Watchout",
        "bilingual_forward.severity.info": "Note",

        "bilingual_forward.fact_kind.currency": "Amount",
        "bilingual_forward.fact_kind.percentage": "Percent",
        "bilingual_forward.fact_kind.date": "Date",
        "bilingual_forward.fact_kind.identifier": "ID",

        "bilingual_forward.card.exec_title": "Executive BLUF & Decision Ask",
        "bilingual_forward.card.subject_label": "Suggested Forward Subject",
        "bilingual_forward.card.takeaways_title": "Grounded Key Takeaways",
        "bilingual_forward.card.decision_ask": "Decision / Handoff Ask",
        "bilingual_forward.card.owner_label": "Owner",
        "bilingual_forward.card.deadline_label": "Deadline",

        "bilingual_forward.card.fact_guard_title": "Fact & Number Guard",
        "bilingual_forward.card.fact_guard_clean": "All %d key figures, dates & IDs preserved",
        "bilingual_forward.card.fact_guard_partial": "%d/%d source tokens verified (%d missing)",
        "bilingual_forward.card.fact_guard_none": "No numeric, date, or ID tokens detected in source",
        "bilingual_forward.card.fact_guard_show_details": "Inspect Tokens",

        "bilingual_forward.card.excerpts_title": "Bilingual Grounded Excerpts",
        "bilingual_forward.card.excerpts_subtitle": "Key clauses from the original email paired with translated executive equivalents.",
        "bilingual_forward.card.excerpt_original": "Source Quote",
        "bilingual_forward.card.excerpt_translated": "Target Translation",

        "bilingual_forward.card.risks_glossary_title": "Risks, Open Questions & Glossary",
        "bilingual_forward.card.risks_section": "Caveats & Risks",
        "bilingual_forward.card.glossary_section": "Preserved Domain Terms",

        "bilingual_forward.card.preview_title": "Assembled Forward Email Preview",
        "bilingual_forward.card.preview_subtitle": "Toggle sections below before opening in Forward Compose or copying.",
        "bilingual_forward.toggle.excerpts": "Bilingual Excerpts",
        "bilingual_forward.toggle.glossary": "Glossary Footnotes",
        "bilingual_forward.toggle.original": "Original Email",

        "bilingual_forward.banner.demo": "Demo / Offline mode active: showing a locally synthesized bilingual executive forward brief. Enable AI in Settings for live model synthesis.",
        "bilingual_forward.banner.ai_disabled": "AI is disabled in Settings. Showing an offline deterministic executive brief — enable AI to synthesize with your configured model.",
        "bilingual_forward.banner.cloud_blocked": "Local-Only Privacy Guard is active while endpoint (%@) is a cloud host. Using local offline synthesis so no email data leaves your Mac.",
        "bilingual_forward.banner.local_notice": "Synthesized locally via endpoint %@.",
        "bilingual_forward.banner.cloud_notice": "Live synthesis sends trimmed message excerpts to %@.",
        "bilingual_forward.banner.ai_failed": "AI synthesis failed and fell back to local brief: %@",
        "bilingual_forward.banner.settings": "AI Settings",

        "bilingual_forward.loading.title": "Preparing Bilingual Executive Forward Brief…",
        "bilingual_forward.loading.subtitle": "Distilling key figures, translating grounded quotes, aligning glossary terms, and running Fact Guard.",

        "bilingual_forward.toast.copied_markdown": "Copied Markdown executive forward brief",
        "bilingual_forward.toast.copied_plain": "Copied plain-text forward brief",
        "bilingual_forward.toast.opened_compose": "Pre-filled bilingual executive brief in Forward Compose",
        "bilingual_forward.footer.hint": "Switch audience, intent, or toggles anytime before opening Compose.",
    ]

    private static let zhHans: [String: String] = [
        "bilingual_forward.trigger.help": "阅读器 AI 跨语种高管转发简报与双语批注工作室",

        "bilingual_forward.sheet.title": "AI 跨语种高管转发简报工作室",
        "bilingual_forward.sheet.subtitle": "将外语邮件浓缩为面向指定受众的高管简报，附双语原文对照、术语脚注与数字/日期核验。",
        "bilingual_forward.sheet.close": "完成",

        "bilingual_forward.badge.ai_source": "AI · %@",
        "bilingual_forward.badge.ai_with_latency": "AI · %@ · %dms",
        "bilingual_forward.badge.demo_offline": "演示 / 离线",
        "bilingual_forward.badge.local_endpoint": "本地 AI (%@)",
        "bilingual_forward.badge.cloud_endpoint": "云端 AI (%@)",
        "bilingual_forward.badge.source_lang": "原文: %@",
        "bilingual_forward.badge.recommended": "推荐",

        "bilingual_forward.audience.label": "受众角色",
        "bilingual_forward.audience.executive": "高管决策层",
        "bilingual_forward.audience.financeLegal": "财务 / 法务",
        "bilingual_forward.audience.engineeringOps": "研发 / 运维",
        "bilingual_forward.audience.externalPartner": "外部合作方",

        "bilingual_forward.intent.label": "交接意图",
        "bilingual_forward.intent.blufDigest": "结论速览",
        "bilingual_forward.intent.decisionRequest": "请求拍板",
        "bilingual_forward.intent.actionAssignment": "任务交办",
        "bilingual_forward.intent.fyiContext": "背景知会",

        "bilingual_forward.lang.target": "简报语言",
        "bilingual_forward.note.placeholder": "可选转发批注（例如：请 CFO 确认本周五前能否批 $18k 预算）…",

        "bilingual_forward.action.generate": "生成简报",
        "bilingual_forward.action.regenerate": "重新生成",
        "bilingual_forward.action.generating": "正在生成简报…",
        "bilingual_forward.action.copy_markdown": "复制 Markdown",
        "bilingual_forward.action.copy_plain": "复制纯文本",
        "bilingual_forward.action.copied": "已复制",
        "bilingual_forward.action.open_compose": "在转发窗口中打开",

        "bilingual_forward.severity.high": "高风险",
        "bilingual_forward.severity.medium": "需关注",
        "bilingual_forward.severity.info": "提示",

        "bilingual_forward.fact_kind.currency": "金额",
        "bilingual_forward.fact_kind.percentage": "比例",
        "bilingual_forward.fact_kind.date": "日期",
        "bilingual_forward.fact_kind.identifier": "编号",

        "bilingual_forward.card.exec_title": "高管结论 (BLUF) 与决策请求",
        "bilingual_forward.card.subject_label": "建议转发主题",
        "bilingual_forward.card.takeaways_title": "核心事实要点",
        "bilingual_forward.card.decision_ask": "待拍板 / 交办事项",
        "bilingual_forward.card.owner_label": "建议负责人",
        "bilingual_forward.card.deadline_label": "截止时间",

        "bilingual_forward.card.fact_guard_title": "数字与事实防丢守卫 (Fact Guard)",
        "bilingual_forward.card.fact_guard_clean": "已完整保留全部 %d 项关键金额、日期与编号",
        "bilingual_forward.card.fact_guard_partial": "已核验 %d/%d 项原文关键信息（缺失 %d 项）",
        "bilingual_forward.card.fact_guard_none": "原文未检测到特定金额、日期或单据编号",
        "bilingual_forward.card.fact_guard_show_details": "查看核验明细",

        "bilingual_forward.card.excerpts_title": "双语原文对照摘录",
        "bilingual_forward.card.excerpts_subtitle": "保留原邮件关键条款与引文，并附目标语种精准译文与批注理由。",
        "bilingual_forward.card.excerpt_original": "原文摘录",
        "bilingual_forward.card.excerpt_translated": "目标语译文",

        "bilingual_forward.card.risks_glossary_title": "风险提示与术语脚注",
        "bilingual_forward.card.risks_section": "潜在风险与待澄清项",
        "bilingual_forward.card.glossary_section": "保留专业术语对照",

        "bilingual_forward.card.preview_title": "转发正文实时预览",
        "bilingual_forward.card.preview_subtitle": "可按需开关附加区块，随后一键带入转发撰写窗口或复制。",
        "bilingual_forward.toggle.excerpts": "双语原文摘录",
        "bilingual_forward.toggle.glossary": "术语对照脚注",
        "bilingual_forward.toggle.original": "附带原邮件正文",

        "bilingual_forward.banner.demo": "当前为演示/离线模式：已本地生成跨语种高管转发简报。在设置中启用 AI 后可调用真实模型生成。",
        "bilingual_forward.banner.ai_disabled": "AI 功能当前未启用，以下为本地确定性简报预览；前往设置开启 AI 即可对当前邮件实时提炼。",
        "bilingual_forward.banner.cloud_blocked": "已开启“仅本地翻译隐私保护”，当前端点 (%@) 为云端服务，已自动切换为本地离线简报以防邮件外传。",
        "bilingual_forward.banner.local_notice": "正在通过本地端点 %@ 生成简报。",
        "bilingual_forward.banner.cloud_notice": "实时生成会将精简后的邮件正文发送至云端 %@。",
        "bilingual_forward.banner.ai_failed": "AI 生成失败，已自动回退至本地简报：%@",
        "bilingual_forward.banner.settings": "AI 设置",

        "bilingual_forward.loading.title": "正在提炼双语高管转发简报…",
        "bilingual_forward.loading.subtitle": "正在提取关键金额与截止期、对齐术语表、生成双语摘录并执行数字防丢核验。",

        "bilingual_forward.toast.copied_markdown": "已复制 Markdown 格式高管转发简报",
        "bilingual_forward.toast.copied_plain": "已复制纯文本格式高管转发简报",
        "bilingual_forward.toast.opened_compose": "已将双语高管简报填入转发撰写窗口",
        "bilingual_forward.footer.hint": "打开转发窗口前可随时切换受众、意图或附加区块开关。",
    ]
}
