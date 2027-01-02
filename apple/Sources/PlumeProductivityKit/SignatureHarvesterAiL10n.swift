import Foundation
import PlumeModels

/// Strictly aligned EN / ZH-Hans localization tables for AI Multilingual Signature Harvester,
/// Cultural Title Normalizer & Bilingual CRM Outreach Studio (`sig_ai.*`).
public enum SignatureHarvesterAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "sig_ai.trigger.button": "AI CRM Studio",
        "sig_ai.trigger.help": "AI multilingual signature parser, title normalizer & bilingual intro studio",
        "sig_ai.row.inspect_help": "Inspect with AI Bilingual CRM Studio",

        "sig_ai.drawer.title": "AI Multilingual Signature Radar",
        "sig_ai.drawer.subtitle": "Cross-cultural title normalization, IANA timezone & CRM delta discovery",
        "sig_ai.drawer.open_studio": "Open Bilingual CRM Studio",
        "sig_ai.drawer.deep_parse": "AI Parse Top %lld",
        "sig_ai.drawer.parsing": "Parsing %1$lld/%2$lld…",
        "sig_ai.drawer.refresh": "Refresh Audit",
        "sig_ai.drawer.kpi.multilingual": "%lld Multilingual",
        "sig_ai.drawer.kpi.enrichable": "%lld Enrichable",
        "sig_ai.drawer.kpi.exec": "%lld Exec/Dir",
        "sig_ai.drawer.top_candidate": "Priority Candidate: %@",
        "sig_ai.drawer.inspect_top": "Inspect",
        "sig_ai.drawer.empty": "Scan or add contacts to inspect multilingual signatures.",

        "sig_ai.studio.title": "AI Bilingual Signature & CRM Studio",
        "sig_ai.studio.subtitle": "Multilingual parsing, cultural title standardization & culturally calibrated outreach",
        "sig_ai.studio.close": "Done",
        "sig_ai.studio.search_placeholder": "Filter contacts…",
        "sig_ai.studio.tab.parser": "AI Bilingual Parser",
        "sig_ai.studio.tab.delta": "CRM Delta & Enrich",
        "sig_ai.studio.tab.intro": "Bilingual Intro Studio",

        "sig_ai.badge.demo": "Demo",
        "sig_ai.badge.cached": "Cached (6h)",
        "sig_ai.badge.live": "Live AI",
        "sig_ai.badge.heuristic": "Local",
        "sig_ai.badge.enriched": "AI Ready",
        "sig_ai.badge.applied": "CRM Applied",

        "sig_ai.seniority.executive": "Executive",
        "sig_ai.seniority.director": "Director",
        "sig_ai.seniority.manager": "Manager",
        "sig_ai.seniority.specialist": "Specialist",
        "sig_ai.seniority.unknown": "General",

        "sig_ai.formality.formal": "Formal / Honorific",
        "sig_ai.formality.business": "Business",
        "sig_ai.formality.casual": "Peer Casual",

        "sig_ai.purpose.save_contact": "Save Contact & Intro",
        "sig_ai.purpose.post_meeting": "Post-Meeting Follow-Up",
        "sig_ai.purpose.role_update": "Role Update Congrats",

        "sig_ai.delta.new_title": "New Title",
        "sig_ai.delta.role_changed": "Role Update",
        "sig_ai.delta.company_changed": "Company Update",
        "sig_ai.delta.new_phone": "New Phone",
        "sig_ai.delta.new_handle": "New Handle",
        "sig_ai.delta.timezone_discovered": "Timezone",

        "sig_ai.parser.raw_signature": "Source Signature Snippet",
        "sig_ai.parser.refresh": "Refresh AI Parse",
        "sig_ai.parser.parsing": "Analyzing multilingual signature…",
        "sig_ai.parser.native_name": "Native Name",
        "sig_ai.parser.romanized_name": "Romanized / EN Name",
        "sig_ai.parser.original_title": "Original Title",
        "sig_ai.parser.title_zh": "Standardized ZH Title",
        "sig_ai.parser.title_en": "Standardized EN Title",
        "sig_ai.parser.org_dept": "Organization & Department",
        "sig_ai.parser.location_tz": "Office & Live Local Clock",
        "sig_ai.parser.handles": "Phones & Messaging Handles",
        "sig_ai.parser.etiquette": "Detected Language & Honorific",
        "sig_ai.parser.summary": "Bilingual CRM Summary",
        "sig_ai.parser.glossary_locked": "Glossary Locked",
        "sig_ai.parser.reasoning": "AI Parsing Reasoning",
        "sig_ai.parser.open_settings": "AI Settings",
        "sig_ai.parser.disabled_hint": "Live AI is disabled; showing deterministic local normalization.",

        "sig_ai.delta.section_title": "Before / After CRM Diff",
        "sig_ai.delta.col_field": "Field",
        "sig_ai.delta.col_before": "Current Record",
        "sig_ai.delta.col_after": "AI Proposed",
        "sig_ai.delta.empty_value": "—",
        "sig_ai.delta.no_changes": "Existing contact fields already match the normalized AI profile.",
        "sig_ai.delta.apply_button": "Apply AI Enrichment to Contact",
        "sig_ai.delta.applied_button": "Enrichment Applied to CRM",
        "sig_ai.delta.copy_markdown": "Copy Bilingual CRM Card (Markdown)",

        "sig_ai.guard.title": "Fact Guard",
        "sig_ai.guard.verified": "Verified · %lld tokens preserved",
        "sig_ai.guard.review": "Review Diff · %1$lld missing / %2$lld unverified",
        "sig_ai.guard.none": "No rigid numeric/handle tokens checked",

        "sig_ai.intro.lang_label": "Target Language",
        "sig_ai.intro.purpose_label": "Purpose",
        "sig_ai.intro.formality_label": "Register",
        "sig_ai.intro.regenerate": "Regenerate",
        "sig_ai.intro.generating": "Composing culturally calibrated intro…",
        "sig_ai.intro.draft_pane": "Target Draft (%@)",
        "sig_ai.intro.back_pane": "Mother-Tongue Verification (%@)",
        "sig_ai.intro.subject": "Subject",
        "sig_ai.intro.body": "Message Body",
        "sig_ai.intro.cultural_notes": "Cultural Etiquette Tips",
        "sig_ai.intro.open_compose": "Open in Compose",
        "sig_ai.intro.copy_draft": "Copy Intro",

        "sig_ai.field.display_name": "Display Name",
        "sig_ai.field.job_title": "Job Title",
        "sig_ai.field.company": "Company",
        "sig_ai.field.phone": "Direct Phone",
        "sig_ai.field.wechat": "WeChat",
        "sig_ai.field.handle": "Messaging Handle",
        "sig_ai.field.timezone": "Office / Timezone",

        "sig_ai.toast.applied": "Applied AI bilingual enrichment for %@ and updated Contacts.",
        "sig_ai.toast.markdown_copied": "Copied bilingual CRM Markdown card for %@.",
        "sig_ai.toast.intro_copied": "Copied bilingual intro draft to clipboard.",
        "sig_ai.toast.opened_compose": "Opened bilingual intro in Compose.",
        "sig_ai.toast.batch_parsed": "AI deep-parsed %lld top multilingual signatures.",
        "sig_ai.error.parse_failed": "AI signature parse failed: %@",
        "sig_ai.error.intro_failed": "AI intro generation failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "sig_ai.trigger.button": "AI 名片工作室",
        "sig_ai.trigger.help": "AI 多语种签名解析、跨文化职衔标准化与双语破冰建联工作室",
        "sig_ai.row.inspect_help": "在 AI 双语 CRM 工作室中深度解析",

        "sig_ai.drawer.title": "AI 多语种签名雷达",
        "sig_ai.drawer.subtitle": "跨文化职衔标准化、IANA 时区推演与 CRM 增量发现",
        "sig_ai.drawer.open_studio": "打开双语 CRM 工作室",
        "sig_ai.drawer.deep_parse": "AI 深析前 %lld 位",
        "sig_ai.drawer.parsing": "正在解析 %1$lld/%2$lld…",
        "sig_ai.drawer.refresh": "刷新洞察",
        "sig_ai.drawer.kpi.multilingual": "%lld 位多语种",
        "sig_ai.drawer.kpi.enrichable": "%lld 位可补全",
        "sig_ai.drawer.kpi.exec": "%lld 位高管/总监",
        "sig_ai.drawer.top_candidate": "优先建议深析：%@",
        "sig_ai.drawer.inspect_top": "立即解析",
        "sig_ai.drawer.empty": "扫描邮件正文或载入名片后，即可查看多语种签名洞察。",

        "sig_ai.studio.title": "AI 多语种名片与双语建联工作室",
        "sig_ai.studio.subtitle": "多语种深度解析、跨文化职衔标准化与得体母语破冰邮件生成",
        "sig_ai.studio.close": "完成",
        "sig_ai.studio.search_placeholder": "筛选联系人…",
        "sig_ai.studio.tab.parser": "AI 双语解析",
        "sig_ai.studio.tab.delta": "CRM 差异与落库",
        "sig_ai.studio.tab.intro": "双语破冰建联",

        "sig_ai.badge.demo": "演示",
        "sig_ai.badge.cached": "缓存 (6h)",
        "sig_ai.badge.live": "实时 AI",
        "sig_ai.badge.heuristic": "本地解析",
        "sig_ai.badge.enriched": "AI 已解析",
        "sig_ai.badge.applied": "已同步通讯录",

        "sig_ai.seniority.executive": "高管/CXO",
        "sig_ai.seniority.director": "总监/VP",
        "sig_ai.seniority.manager": "经理/主管",
        "sig_ai.seniority.specialist": "专业骨干",
        "sig_ai.seniority.unknown": "常规职级",

        "sig_ai.formality.formal": "敬语/正式商务",
        "sig_ai.formality.business": "标准商务",
        "sig_ai.formality.casual": "轻松同侪",

        "sig_ai.purpose.save_contact": "名片留存与破冰问候",
        "sig_ai.purpose.post_meeting": "会后致谢与跟进",
        "sig_ai.purpose.role_update": "履新祝贺与建联",

        "sig_ai.delta.new_title": "新增职衔",
        "sig_ai.delta.role_changed": "职衔更新",
        "sig_ai.delta.company_changed": "公司更新",
        "sig_ai.delta.new_phone": "新增电话",
        "sig_ai.delta.new_handle": "新增社交账号",
        "sig_ai.delta.timezone_discovered": "识别时区",

        "sig_ai.parser.raw_signature": "原始邮件签名片段",
        "sig_ai.parser.refresh": "重新 AI 解析",
        "sig_ai.parser.parsing": "正在深度解析多语种签名…",
        "sig_ai.parser.native_name": "母语姓名",
        "sig_ai.parser.romanized_name": "罗马音 / 英文名",
        "sig_ai.parser.original_title": "原始职衔",
        "sig_ai.parser.title_zh": "中文标准职衔",
        "sig_ai.parser.title_en": "英文标准职衔",
        "sig_ai.parser.org_dept": "机构与翻译部门",
        "sig_ai.parser.location_tz": "办公地点与实时当地时间",
        "sig_ai.parser.handles": "直线电话与即时通讯",
        "sig_ai.parser.etiquette": "识别语种与建议敬称",
        "sig_ai.parser.summary": "双语 CRM 摘要",
        "sig_ai.parser.glossary_locked": "术语表锁定",
        "sig_ai.parser.reasoning": "AI 解析依据",
        "sig_ai.parser.open_settings": "AI 设置",
        "sig_ai.parser.disabled_hint": "实时 AI 未开启，当前展示确定性本地标准化结果。",

        "sig_ai.delta.section_title": "CRM 变更前后对比",
        "sig_ai.delta.col_field": "字段",
        "sig_ai.delta.col_before": "当前档案",
        "sig_ai.delta.col_after": "AI 建议补全",
        "sig_ai.delta.empty_value": "—",
        "sig_ai.delta.no_changes": "当前联系人字段已与 AI 标准化档案一致。",
        "sig_ai.delta.apply_button": "一键应用 AI 补全并同步通讯录",
        "sig_ai.delta.applied_button": "已应用至通讯录",
        "sig_ai.delta.copy_markdown": "复制双语 CRM 卡片 (Markdown)",

        "sig_ai.guard.title": "事实护栏",
        "sig_ai.guard.verified": "已校验 · %lld 项关键凭据完整保留",
        "sig_ai.guard.review": "请核对差异 · 缺失 %1$lld / 待核 %2$lld",
        "sig_ai.guard.none": "未检测到需强校验的电话或账号凭据",

        "sig_ai.intro.lang_label": "目标语言",
        "sig_ai.intro.purpose_label": "建联场景",
        "sig_ai.intro.formality_label": "礼仪语域",
        "sig_ai.intro.regenerate": "重新生成",
        "sig_ai.intro.generating": "正在生成跨文化校准的破冰邮件…",
        "sig_ai.intro.draft_pane": "目标语言草稿 (%@)",
        "sig_ai.intro.back_pane": "母语回译核验 (%@)",
        "sig_ai.intro.subject": "邮件主题",
        "sig_ai.intro.body": "邮件正文",
        "sig_ai.intro.cultural_notes": "跨文化礼仪提示",
        "sig_ai.intro.open_compose": "带入写信窗口",
        "sig_ai.intro.copy_draft": "复制双语草稿",

        "sig_ai.field.display_name": "显示名称",
        "sig_ai.field.job_title": "职位头衔",
        "sig_ai.field.company": "所属公司",
        "sig_ai.field.phone": "直线电话",
        "sig_ai.field.wechat": "微信号",
        "sig_ai.field.handle": "社交账号",
        "sig_ai.field.timezone": "办公地 / 时区",

        "sig_ai.toast.applied": "已为 %@ 应用 AI 双语补全并更新通讯录。",
        "sig_ai.toast.markdown_copied": "已复制 %@ 的双语 CRM Markdown 名片。",
        "sig_ai.toast.intro_copied": "已复制双语破冰建联草稿。",
        "sig_ai.toast.opened_compose": "已将双语建联邮件填入写信窗口。",
        "sig_ai.toast.batch_parsed": "已完成前 %lld 位多语种联系人的 AI 深度解析。",
        "sig_ai.error.parse_failed": "AI 签名解析失败：%@",
        "sig_ai.error.intro_failed": "AI 破冰邮件生成失败：%@",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
