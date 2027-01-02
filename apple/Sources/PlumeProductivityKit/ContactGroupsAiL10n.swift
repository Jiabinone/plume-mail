import Foundation

/// Self-contained English & Simplified Chinese localization table (100% key parity)
/// for Contact Groups AI Architect, Audience Audit, and Bilingual Broadcast Studio.
public enum ContactGroupsAiL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static let enTable: [String: String] = [
        // Trigger & Drawer
        "groups_ai.trigger.button": "AI Group Studio",
        "groups_ai.trigger.help": "Open Cross-Language Audience Audit & Bilingual Broadcast Studio",
        "groups_ai.row.broadcast_help": "Draft bilingual group broadcast with AI",
        "groups_ai.drawer.title": "Audience & BCC Privacy Radar",
        "groups_ai.drawer.subtitle": "Real-time cross-language distribution & external leak hygiene across @groups",
        "groups_ai.drawer.score_badge": "Score %lld/100",
        "groups_ai.drawer.kpi.groups": "%lld groups",
        "groups_ai.drawer.kpi.exposed": "%lld BCC risk",
        "groups_ai.drawer.kpi.mixed": "%lld mixed-lang",
        "groups_ai.drawer.open_studio": "Open AI Group Studio",
        "groups_ai.drawer.collapse": "Collapse radar",
        "groups_ai.drawer.healthy": "All groups pass external BCC privacy & audience hygiene checks.",
        "groups_ai.drawer.fix_bcc": "Switch to BCC",
        "groups_ai.drawer.broadcast_cta": "Broadcast",
        "groups_ai.drawer.more_findings": "+%lld more findings in full audit",

        // Audit Severities & Findings
        "groups_ai.severity.high": "High",
        "groups_ai.severity.medium": "Medium",
        "groups_ai.severity.info": "Info",
        "groups_ai.audit.summary_empty": "Create your first @group or launch AI Architect to assemble a grounded distribution list.",
        "groups_ai.audit.summary_format": "%1$lld groups (%2$lld members): %3$lld external To/CC privacy alerts, %4$lld mixed-language audiences.",
        "groups_ai.finding.external_exposed.title": "Multi-domain addresses exposed in %@",
        "groups_ai.finding.external_exposed.detail": "%lld distinct domains default to %@; switch to BCC to prevent exposing partner addresses.",
        "groups_ai.finding.mixed_lang.title": "Mixed-language audience (%@)",
        "groups_ai.finding.mixed_lang.detail": "Detected %@ across members — consider a Dual-Language EN+ZH broadcast.",
        "groups_ai.finding.oversized.title": "Large distribution list (%lld members)",
        "groups_ai.finding.oversized.detail": "Consider splitting or verifying recipients before sending an unsegmented broadcast.",
        "groups_ai.finding.single.title": "Single-member group",
        "groups_ai.finding.single.detail": "Only %lld member configured; add teammates or use direct autocomplete.",
        "groups_ai.finding.missing_names.title": "Missing display names (%lld)",
        "groups_ai.finding.missing_names.detail": "Adding display names improves personalized salutations and language inference.",

        // Feedback Toasts
        "groups_ai.toast.switched_bcc": "Switched @%@ default role to BCC for external privacy.",
        "groups_ai.toast.group_saved": "Created @%@ with %lld grounded contacts.",
        "groups_ai.toast.broadcast_composed": "Loaded bilingual announcement for @%@ into Compose.",
        "groups_ai.toast.copied_markdown": "Copied Markdown broadcast brief to clipboard.",
        "groups_ai.toast.copied_plain": "Copied plain text announcement to clipboard.",

        // Quick-Start Prompts
        "groups_ai.quick.apac.title": "APAC Partners",
        "groups_ai.quick.apac.prompt": "Build an APAC partners & localization group including Tokyo, Chinese, and regional studio contacts using safe BCC.",
        "groups_ai.quick.exec.title": "Executive / VIP Circle",
        "groups_ai.quick.exec.prompt": "Assemble a core leadership and pinned VIP update circle for weekly strategic syncs.",
        "groups_ai.quick.vendors.title": "External Vendor BCC",
        "groups_ai.quick.vendors.prompt": "Create a privacy-safe BCC list of external partner and vendor domains for product announcements.",
        "groups_ai.quick.eng.title": "Engineering Leads",
        "groups_ai.quick.eng.prompt": "Group engineering, partner dev, and technical contacts for release & API milestone notices.",

        // Studio Sheet Header & Tabs
        "groups_ai.studio.title": "AI Contact Group Architect & Broadcast Studio",
        "groups_ai.studio.subtitle": "Grounded @group assembly, BCC privacy guardrails, and verified bilingual announcements",
        "groups_ai.studio.close": "Done",
        "groups_ai.studio.tab.architect": "Smart Group Architect",
        "groups_ai.studio.tab.broadcast": "Bilingual Broadcast",

        // Badges
        "groups_ai.badge.demo": "Demo Mode",
        "groups_ai.badge.cached": "6h Cached",
        "groups_ai.badge.live": "Live AI",
        "groups_ai.badge.offline": "Local Grounded",
        "groups_ai.badge.thinking": "AI Reasoning Trace",
        "groups_ai.badge.ai_disabled_hint": "AI provider is off in Settings — using local deterministic grounding & bilingual templates.",
        "groups_ai.action.open_ai_settings": "AI Settings",

        // Tab 1: Architect
        "groups_ai.arch.prompt_label": "Describe the distribution group you want to build",
        "groups_ai.arch.prompt_placeholder": "e.g. APAC partners across Tokyo and Horizon AI with BCC privacy protection…",
        "groups_ai.arch.quick_label": "Quick-Start Templates",
        "groups_ai.arch.generate": "Architect Group",
        "groups_ai.arch.regenerate": "Re-Architect",
        "groups_ai.arch.cancel": "Stop",
        "groups_ai.arch.streaming": "Architecting group from %lld local contacts…",
        "groups_ai.arch.empty_title": "Natural-Language @group Architect",
        "groups_ai.arch.empty_subtitle": "Describe who should receive updates or pick a quick template above. Every address is strictly verified against your local contacts.",
        "groups_ai.arch.grounding_clean": "Zero-Hallucination Guard: %lld grounded · 0 dropped",
        "groups_ai.arch.grounding_dropped": "Zero-Hallucination Guard: %1$lld grounded · %2$lld unverified dropped",
        "groups_ai.arch.field_name": "Group Name",
        "groups_ai.arch.field_handle": "@handle",
        "groups_ai.arch.field_role": "Recommended Field",
        "groups_ai.arch.bcc_safe_note": "Auto-selected BCC for multi-domain external privacy",
        "groups_ai.arch.members_label": "Grounded Members (%lld)",
        "groups_ai.arch.no_members_warning": "No matching contacts were found for this prompt. Try broadening your criteria.",
        "groups_ai.arch.rationale_label": "Architect Rationale & Back-Translation",
        "groups_ai.arch.save_group": "Save @group",
        "groups_ai.arch.saved_badge": "Saved as @%@",
        "groups_ai.arch.broadcast_now": "Draft Broadcast to @%@",

        // Tab 2: Broadcast
        "groups_ai.bcast.group_label": "Target @group",
        "groups_ai.bcast.no_groups": "No @groups yet — use Smart Group Architect to create one first.",
        "groups_ai.bcast.create_first": "Open Architect",
        "groups_ai.bcast.format_label": "Format",
        "groups_ai.bcast.lang_label": "Target Language",
        "groups_ai.bcast.tone_label": "Tone",
        "groups_ai.bcast.glossary_badge": "%lld Glossary Terms",
        "groups_ai.bcast.topic_label": "Announcement Topic & Key Facts (dates, metrics, URLs, version IDs)",
        "groups_ai.bcast.topic_placeholder": "e.g. Plume Mail v2.4 launch on 2027-01-15 with 99.95% SLA and Responses API support…",
        "groups_ai.bcast.generate": "Draft Broadcast",
        "groups_ai.bcast.regenerate": "Regenerate",
        "groups_ai.bcast.streaming": "Streaming culturally calibrated announcement…",
        "groups_ai.bcast.bcc_privacy_ok": "BCC Privacy Safe · %lld recipients hidden",
        "groups_ai.bcast.bcc_privacy_warn": "External multi-domain list defaults to %@ — consider switching to BCC before sending",
        "groups_ai.bcast.subject_label": "Subject (Editable)",
        "groups_ai.bcast.body_label": "Announcement Body (Editable)",
        "groups_ai.bcast.back_pane_title": "Back-Translation Check (%@)",
        "groups_ai.bcast.fact_guard_title": "Fact & Handle Guard",
        "groups_ai.bcast.fact_guard_ok": "All numbers, dates & references verified",
        "groups_ai.bcast.fact_guard_warn": "%lld token(s) missing from draft:",
        "groups_ai.bcast.reinsert_missing": "Append Missing",
        "groups_ai.bcast.copy_md": "Copy Markdown",
        "groups_ai.bcast.copy_text": "Copy Plain Text",
        "groups_ai.bcast.compose_cta": "Compose to Group with Draft",

        // Formats & Tones
        "groups_ai.format.dualLanguage": "Dual-Language (EN + ZH)",
        "groups_ai.format.dualLanguage.desc": "Side-by-side bilingual sections in one unified announcement.",
        "groups_ai.format.targetWithBackTranslation": "Target + Back-Translation",
        "groups_ai.format.targetWithBackTranslation.desc": "Clean target-language draft with sender-language verification.",
        "groups_ai.format.localizedSingle": "Single Localized Edition",
        "groups_ai.format.localizedSingle.desc": "Idiomatic single-language edition tailored to audience mix.",
        "groups_ai.tone.executive": "Executive",
        "groups_ai.tone.partnerWarm": "Partner Warm",
        "groups_ai.tone.formalNotice": "Formal Notice",
        "groups_ai.tone.conciseUpdate": "Concise Update",
    ]

    public static let zhHansTable: [String: String] = [
        // Trigger & Drawer
        "groups_ai.trigger.button": "AI 群组工作室",
        "groups_ai.trigger.help": "打开跨语言受众巡检与多语种公告工作室",
        "groups_ai.row.broadcast_help": "使用 AI 为该群组撰写多语种公告",
        "groups_ai.drawer.title": "受众语种与 BCC 隐私雷达",
        "groups_ai.drawer.subtitle": "实时巡检 @group 跨语言分布与外部收件人隐私暴露风险",
        "groups_ai.drawer.score_badge": "健康分 %lld/100",
        "groups_ai.drawer.kpi.groups": "%lld 个群组",
        "groups_ai.drawer.kpi.exposed": "%lld 项密送风险",
        "groups_ai.drawer.kpi.mixed": "%lld 个混语群组",
        "groups_ai.drawer.open_studio": "打开 AI 群组工作室",
        "groups_ai.drawer.collapse": "收起雷达",
        "groups_ai.drawer.healthy": "所有群组均已通过外部 BCC 隐私与跨语言受众巡检。",
        "groups_ai.drawer.fix_bcc": "一键改密送",
        "groups_ai.drawer.broadcast_cta": "群发公告",
        "groups_ai.drawer.more_findings": "另有 %lld 项巡检提示可在工作室查看",

        // Audit Severities & Findings
        "groups_ai.severity.high": "高风险",
        "groups_ai.severity.medium": "中风险",
        "groups_ai.severity.info": "提示",
        "groups_ai.audit.summary_empty": "新建首个 @group 群组，或启动 AI 分群架构师从本地通讯录一键建群。",
        "groups_ai.audit.summary_format": "共 %1$lld 个群组（%2$lld 位成员）：%3$lld 项外部 To/CC 隐私风险，%4$lld 个跨语言混合受众群组。",
        "groups_ai.finding.external_exposed.title": "多域外部邮箱在 %@ 栏暴露",
        "groups_ai.finding.external_exposed.detail": "包含 %lld 个不同域名且默认使用 %@；建议改用密送（BCC）防止互见通讯地址。",
        "groups_ai.finding.mixed_lang.title": "跨语言混合受众（%@）",
        "groups_ai.finding.mixed_lang.detail": "成员语种包含 %@，建议采用「英中双语并行」或针对性多语种公告。",
        "groups_ai.finding.oversized.title": "群组规模偏大（%lld 位成员）",
        "groups_ai.finding.oversized.detail": "建议拆分受众或在群发前确认收件范围与密送保护。",
        "groups_ai.finding.single.title": "单成员精简群组",
        "groups_ai.finding.single.detail": "当前仅 %lld 位成员，可补充协作成员或直接通过联系人自动补全发送。",
        "groups_ai.finding.missing_names.title": "部分成员缺少显示名称（%lld 位）",
        "groups_ai.finding.missing_names.detail": "补充显示名称有助于提升敬语称谓与语种推断准确度。",

        // Feedback Toasts
        "groups_ai.toast.switched_bcc": "已将 @%@ 默认发件字段切换为密送（BCC）以保护隐私。",
        "groups_ai.toast.group_saved": "已创建 @%@（含 %lld 位本地核验联系人）。",
        "groups_ai.toast.broadcast_composed": "已将 @%@ 的多语种公告与收件人填入写信窗口。",
        "groups_ai.toast.copied_markdown": "已复制 Markdown 双语公告简报至剪贴板。",
        "groups_ai.toast.copied_plain": "已复制纯文本公告至剪贴板。",

        // Quick-Start Prompts
        "groups_ai.quick.apac.title": "亚太合作伙伴",
        "groups_ai.quick.apac.prompt": "从通讯录筛选东京、中文区与核心工作室的亚太合作伙伴，并默认启用 BCC 密送保护。",
        "groups_ai.quick.exec.title": "高管 / VIP 圈",
        "groups_ai.quick.exec.prompt": "汇总置顶 VIP 与核心决策联系人，用于每周战略进展同步。",
        "groups_ai.quick.vendors.title": "外部供应商密送组",
        "groups_ai.quick.vendors.prompt": "整理外部合作方与供应商域名联系人，自动配置密送（BCC）用于产品通知。",
        "groups_ai.quick.eng.title": "工程研发负责人",
        "groups_ai.quick.eng.prompt": "聚合工程团队与外部技术联调联系人，用于版本发布与 API 里程碑通知。",

        // Studio Sheet Header & Tabs
        "groups_ai.studio.title": "联系人群组 AI 分群架构师与多语种公告工作室",
        "groups_ai.studio.subtitle": "本地联系人零幻觉分群、BCC 隐私护栏与多语种双语回译公告",
        "groups_ai.studio.close": "完成",
        "groups_ai.studio.tab.architect": "智能分群架构师",
        "groups_ai.studio.tab.broadcast": "多语种群发公告",

        // Badges
        "groups_ai.badge.demo": "演示模式",
        "groups_ai.badge.cached": "6 小时缓存",
        "groups_ai.badge.live": "实时 AI",
        "groups_ai.badge.offline": "本地精准匹配",
        "groups_ai.badge.thinking": "AI 推理过程",
        "groups_ai.badge.ai_disabled_hint": "设置中未开启 AI 服务 — 已自动切换为本地零幻觉匹配与多语种模板。",
        "groups_ai.action.open_ai_settings": "AI 设置",

        // Tab 1: Architect
        "groups_ai.arch.prompt_label": "描述你想创建的收件人群组目标",
        "groups_ai.arch.prompt_placeholder": "例如：筛选亚太合作伙伴与东京联络人，并默认使用 BCC 保护彼此邮箱…",
        "groups_ai.arch.quick_label": "快速场景模板",
        "groups_ai.arch.generate": "生成群组方案",
        "groups_ai.arch.regenerate": "重新生成",
        "groups_ai.arch.cancel": "停止",
        "groups_ai.arch.streaming": "正在从 %lld 位本地联系人中流式构建群组…",
        "groups_ai.arch.empty_title": "自然语言智能分群架构师",
        "groups_ai.arch.empty_subtitle": "用中文或英文描述受众特征，或点击上方场景模板；所有成员邮箱均严格校验自本地通讯录，杜绝模型幻觉。",
        "groups_ai.arch.grounding_clean": "零幻觉核验：%lld 位已核验 · 0 位拦截",
        "groups_ai.arch.grounding_dropped": "零幻觉核验：%1$lld 位已核验 · 已拦截 %2$lld 位未匹配邮箱",
        "groups_ai.arch.field_name": "群组名称",
        "groups_ai.arch.field_handle": "@快捷代号",
        "groups_ai.arch.field_role": "推荐收件字段",
        "groups_ai.arch.bcc_safe_note": "检测到多域外部受众，已自动推荐密送（BCC）",
        "groups_ai.arch.members_label": "已核验成员（%lld 位）",
        "groups_ai.arch.no_members_warning": "未从本地通讯录匹配到符合条件的联系人，请尝试放宽筛选描述。",
        "groups_ai.arch.rationale_label": "分群策略说明与回译摘要",
        "groups_ai.arch.save_group": "一键保存群组",
        "groups_ai.arch.saved_badge": "已保存为 @%@",
        "groups_ai.arch.broadcast_now": "立即给 @%@ 写公告",

        // Tab 2: Broadcast
        "groups_ai.bcast.group_label": "目标群组",
        "groups_ai.bcast.no_groups": "暂无群组 — 请先在「智能分群架构师」中创建一个群组。",
        "groups_ai.bcast.create_first": "前往智能分群",
        "groups_ai.bcast.format_label": "公告格式",
        "groups_ai.bcast.lang_label": "目标语种",
        "groups_ai.bcast.tone_label": "语气风格",
        "groups_ai.bcast.glossary_badge": "术语表已启用 %lld 条",
        "groups_ai.bcast.topic_label": "公告主题与核心事实（日期、指标、链接、版本号等）",
        "groups_ai.bcast.topic_placeholder": "例如：Plume Mail v2.4 将于 2027-01-15 发布，SLA 达 99.95% 并支持 Responses API…",
        "groups_ai.bcast.generate": "生成多语种公告",
        "groups_ai.bcast.regenerate": "重新撰写",
        "groups_ai.bcast.streaming": "正在流式撰写多语种群发公告…",
        "groups_ai.bcast.bcc_privacy_ok": "BCC 密送安全 · %lld 位收件人互不可见",
        "groups_ai.bcast.bcc_privacy_warn": "外部多域群组当前默认为 %@，群发前建议先切换至 BCC 密送",
        "groups_ai.bcast.subject_label": "邮件主题（可编辑）",
        "groups_ai.bcast.body_label": "公告正文（可编辑）",
        "groups_ai.bcast.back_pane_title": "母语回译核验（%@）",
        "groups_ai.bcast.fact_guard_title": "事实与代号守卫",
        "groups_ai.bcast.fact_guard_ok": "全部数字、日期与关键引用均已完整保留",
        "groups_ai.bcast.fact_guard_warn": "草稿中遗漏 %lld 项关键要素：",
        "groups_ai.bcast.reinsert_missing": "补全遗漏要素",
        "groups_ai.bcast.copy_md": "复制 Markdown",
        "groups_ai.bcast.copy_text": "复制纯文本",
        "groups_ai.bcast.compose_cta": "一键带草稿群发",

        // Formats & Tones
        "groups_ai.format.dualLanguage": "英中双语并行 (EN + ZH)",
        "groups_ai.format.dualLanguage.desc": "同一封邮件内分段呈现双语正文，适合跨语言受众。",
        "groups_ai.format.targetWithBackTranslation": "目标语种 + 母语回译",
        "groups_ai.format.targetWithBackTranslation.desc": "正文使用目标语言，右侧提供母语回译以便发送前复核。",
        "groups_ai.format.localizedSingle": "单语本地化版本",
        "groups_ai.format.localizedSingle.desc": "贴合受众语境的单语地道表达。",
        "groups_ai.tone.executive": "高管汇报",
        "groups_ai.tone.partnerWarm": "温和协同",
        "groups_ai.tone.formalNotice": "正式通告",
        "groups_ai.tone.conciseUpdate": "精简速报",
    ]

    public static var allKeys: Set<String> { Set(enTable.keys) }

    public static func string(_ key: String, localeCode: String) -> String {
        if resolvedLocaleCode(from: localeCode) == "zh-Hans", let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
