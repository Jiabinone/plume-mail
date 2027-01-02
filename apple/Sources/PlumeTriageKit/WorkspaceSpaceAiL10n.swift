import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// AI Bilingual Workspace Space Architect, Cross-Language Policy & Handover Brief Studio.
public enum WorkspaceSpaceAiL10n: Sendable {
    public static func isChineseLocale(_ localeCode: String) -> Bool {
        localeCode.lowercased().hasPrefix("zh")
    }

    public static let enTable: [String: String] = [
        // Entry & Drawer
        "spaces_ai.header.button": "AI Architect",
        "spaces_ai.header.button_help": "Open AI Workspace Space Architect & Bilingual Handover Brief Studio",
        "spaces_ai.header.radar": "AI Hygiene",
        "spaces_ai.header.radar_help": "Toggle inline Cross-Space Hygiene & Policy Radar",

        // Inline Drawer
        "spaces_ai.drawer.eyebrow": "Cross-Space AI Hygiene Radar",
        "spaces_ai.drawer.score_badge": "Hygiene %lld/100",
        "spaces_ai.drawer.unassigned_pill": "%lld unassigned",
        "spaces_ai.drawer.mix_pill": "%lld mix risk",
        "spaces_ai.drawer.policy_gap_pill": "%lld missing policy",
        "spaces_ai.drawer.healthy_pill": "All accounts & policies aligned",
        "spaces_ai.drawer.open_studio": "Open AI Architect",
        "spaces_ai.drawer.collapse": "Collapse",
        "spaces_ai.drawer.no_findings": "Every account is assigned with clean domain boundaries and cross-language policies.",

        // Policy Banner inside Selected Space Editor
        "spaces_ai.policy.section_title": "Cross-Language Policy & Bilingual Identity",
        "spaces_ai.policy.badge_configured": "Policy Active",
        "spaces_ai.policy.badge_missing": "Default Pending",
        "spaces_ai.policy.apply_recommended": "Apply Recommended Policy",
        "spaces_ai.policy.field_target_lang": "Default Translation Target",
        "spaces_ai.policy.field_reply_tone": "Preferred Reply Tone",
        "spaces_ai.policy.field_auto_preview": "Auto-Translate List Previews",
        "spaces_ai.policy.field_auto_preview_desc": "Automatically translate incoming subject/snippet previews when browsing this space.",
        "spaces_ai.policy.field_glossary": "Glossary Domain",
        "spaces_ai.policy.field_bilingual_en": "English Name",
        "spaces_ai.policy.field_bilingual_zh": "Chinese Name",
        "spaces_ai.policy.field_bilingual_placeholder_en": "e.g. APAC Client Desk",
        "spaces_ai.policy.field_bilingual_placeholder_zh": "e.g. 亚太客户服务台",
        "spaces_ai.policy.lang_auto": "Auto-Detect",

        // Glossary Tags
        "spaces_ai.glossary.general": "General",
        "spaces_ai.glossary.apac_client": "APAC Client",
        "spaces_ai.glossary.legal_saas": "Legal & SaaS",
        "spaces_ai.glossary.finance": "Finance",
        "spaces_ai.glossary.engineering": "Engineering",
        "spaces_ai.glossary.personal": "Personal",

        // Reply Tones
        "spaces_ai.tone.executive": "Executive",
        "spaces_ai.tone.formal": "Formal",
        "spaces_ai.tone.warm": "Warm",
        "spaces_ai.tone.concise": "Concise",
        "spaces_ai.tone.executive.hint": "Decisive, strategic, crisp bottom-line first.",
        "spaces_ai.tone.formal.hint": "Polite honorifics and structured corporate phrasing.",
        "spaces_ai.tone.warm.hint": "Friendly, approachable, relationship-first phrasing.",
        "spaces_ai.tone.concise.hint": "Short bullet points with zero fluff.",

        // Severities
        "spaces_ai.severity.high": "High",
        "spaces_ai.severity.medium": "Medium",
        "spaces_ai.severity.info": "Info",

        // Audit Strings
        "spaces_ai.audit.summary_clean": "Portfolio score %lld/100 · %lld spaces covering %lld/%lld accounts (%lld policies active).",
        "spaces_ai.audit.summary_issues": "Portfolio score %lld/100 · %lld findings across %lld spaces (%lld/%lld accounts covered).",
        "spaces_ai.audit.unassigned.title": "Unassigned account: %@",
        "spaces_ai.audit.unassigned.detail_existing": "%@ is not part of any Workspace Space. Suggest adding it to \"%@\".",
        "spaces_ai.audit.unassigned.detail_new": "%@ is not part of any Workspace Space. Create a dedicated space to avoid blind spots.",
        "spaces_ai.audit.unassigned.action_assign": "Assign to Space",
        "spaces_ai.audit.unassigned.action_create": "Create Space",
        "spaces_ai.audit.mix.title": "Personal & corporate domain mix in \"%@\"",
        "spaces_ai.audit.mix.detail": "Combines personal freemail with corporate domains while Focus Quiet Hint is off.",
        "spaces_ai.audit.mix.action": "Enable Quiet Focus",
        "spaces_ai.audit.empty.title": "Empty space: \"%@\"",
        "spaces_ai.audit.empty.detail": "Has 0 assigned mail accounts, so switching to it falls back to all accounts.",
        "spaces_ai.audit.empty.action": "Select Space",
        "spaces_ai.audit.dup.title": "Overlapping member set in \"%@\"",
        "spaces_ai.audit.dup.detail": "Shares the exact same account membership as \"%@\".",
        "spaces_ai.audit.dup.action": "Inspect",
        "spaces_ai.audit.policy.title": "No language policy for \"%@\"",
        "spaces_ai.audit.policy.detail": "Configure target translation language, reply tone, and glossary domain.",
        "spaces_ai.audit.policy.action": "Apply Policy",

        // Architect Sheet Chrome
        "spaces_ai.sheet.title": "AI Bilingual Workspace Architect",
        "spaces_ai.sheet.subtitle": "Compile natural-language workspace rules, audit cross-space hygiene, and export EN/ZH handover briefs.",
        "spaces_ai.sheet.tab.architect": "NL Space Architect",
        "spaces_ai.sheet.tab.brief": "Audit & Handover Brief",
        "spaces_ai.sheet.close": "Close",
        "spaces_ai.sheet.mode_demo": "Demo Mode",
        "spaces_ai.sheet.mode_live": "Live AI",
        "spaces_ai.sheet.mode_local": "Local Engine",
        "spaces_ai.sheet.mode_cached": "6h Cache",
        "spaces_ai.sheet.ai_disabled_note": "Live AI is disabled in Settings. Using deterministic local compiler; enable AI for Responses API streaming.",
        "spaces_ai.sheet.open_ai_settings": "AI Settings…",

        // Tab 1: NL Space Architect
        "spaces_ai.arch.prompt_header": "Describe Your Ideal Workspace Space",
        "spaces_ai.arch.prompt_placeholder": "e.g. Put my corporate email and Tokyo client accounts into an APAC Client Desk space, default to Simplified Chinese, formal tone, auto-translate previews, quiet focus on…",
        "spaces_ai.arch.templates_header": "Quick-Start Bilingual Templates",
        "spaces_ai.arch.target_lang": "Blueprint Language",
        "spaces_ai.arch.compile_btn": "Compile Space Blueprint",
        "spaces_ai.arch.compiling": "Streaming Blueprint…",
        "spaces_ai.arch.refresh_btn": "Recompile",
        "spaces_ai.arch.thinking_toggle": "Model Reasoning Trace (<thinking>)",
        "spaces_ai.arch.streaming_live": "Streaming live blueprint tokens…",
        "spaces_ai.arch.preview_header": "Grounded Space Blueprint",
        "spaces_ai.arch.bilingual_names": "EN: %@ · ZH: %@",
        "spaces_ai.arch.matched_accounts": "Matched Real Accounts (%lld)",
        "spaces_ai.arch.no_matched_accounts": "No exact account match yet — you can adjust members after creation.",
        "spaces_ai.arch.unmatched_hints": "Unmatched hints: %@",
        "spaces_ai.arch.policy_summary": "Policy: %@ · %@ · %@",
        "spaces_ai.arch.auto_preview_on": "Auto-translate previews ON",
        "spaces_ai.arch.auto_preview_off": "Auto-translate previews OFF",
        "spaces_ai.arch.quiet_on": "Quiet Focus ON",
        "spaces_ai.arch.quiet_off": "Quiet Focus OFF",
        "spaces_ai.arch.rationale_header": "Architectural Rationale & Back-Translation",
        "spaces_ai.arch.show_back_translation": "Show Back-Translation",
        "spaces_ai.arch.apply_btn": "Create Space & Apply Policy",
        "spaces_ai.arch.empty_hint": "Enter a natural-language prompt or click a template above to compile a Workspace Space and its cross-language policy.",

        // Quick-Start Templates
        "spaces_ai.template.apac_client_desk.title": "APAC Client Desk",
        "spaces_ai.template.apac_client_desk.prompt": "Group my work and client-facing accounts into an APAC Client Desk space, default target language Simplified Chinese, formal honorific tone, Legal & SaaS glossary, auto-translate list previews ON.",
        "spaces_ai.template.executive_focus.title": "Executive Focus",
        "spaces_ai.template.executive_focus.prompt": "Create an Executive Focus space for primary corporate accounts in English with executive tone, Finance glossary, Quiet Focus ON, and crisp bottom-line signature note.",
        "spaces_ai.template.eu_vendor_ops.title": "EU Vendor Ops",
        "spaces_ai.template.eu_vendor_ops.prompt": "Put operations, billing, and vendor accounts into an EU Vendor Ops space, auto-detect language, concise tone, Finance glossary, auto-translate list previews ON, Quiet Focus ON.",
        "spaces_ai.template.personal_work_split.title": "Personal / Work Split",
        "spaces_ai.template.personal_work_split.prompt": "Isolate personal freemail accounts (Gmail, iCloud, QQ, Outlook) into a Personal Sanctuary space in Simplified Chinese with warm tone, Quiet Focus ON, and no work notifications.",

        // Tab 2: Audit & Handover Brief
        "spaces_ai.brief.audit_header": "Cross-Space Portfolio Audit",
        "spaces_ai.brief.checklist_empty": "Zero hygiene issues detected across your workspace portfolio.",
        "spaces_ai.brief.handbook_header": "Bilingual Workspace Operating Brief",
        "spaces_ai.brief.target_lang": "Primary Language",
        "spaces_ai.brief.generate_btn": "Generate Brief",
        "spaces_ai.brief.generating": "Streaming Brief…",
        "spaces_ai.brief.copy_md": "Copy Markdown Brief",
        "spaces_ai.brief.copied_toast": "Copied bilingual Markdown brief to clipboard",
        "spaces_ai.brief.verified_badge": "Grounded: %lld spaces · %lld accounts",
        "spaces_ai.brief.primary_col": "Primary Brief",
        "spaces_ai.brief.back_col": "Bilingual Verification",

        // Studio Feedback
        "spaces_ai.feedback.blueprint_applied": "Created \"%@\" with cross-language policy",
        "spaces_ai.feedback.policy_saved": "Updated cross-language policy for \"%@\"",
        "spaces_ai.feedback.account_assigned": "Assigned account to \"%@\"",
        "spaces_ai.feedback.quiet_enabled": "Enabled Focus Quiet Hint for \"%@\"",
        "spaces_ai.feedback.space_created_for_account": "Created isolated space \"%@\"",
    ]

    public static let zhHansTable: [String: String] = [
        // Entry & Drawer
        "spaces_ai.header.button": "AI 空间架构师",
        "spaces_ai.header.button_help": "打开工作空间 AI 双语架构师与交接简报工作室",
        "spaces_ai.header.radar": "AI 体检",
        "spaces_ai.header.radar_help": "展开或收起跨空间配置健康度与策略雷达",

        // Inline Drawer
        "spaces_ai.drawer.eyebrow": "跨空间 AI 配置体检雷达",
        "spaces_ai.drawer.score_badge": "健康度 %lld/100",
        "spaces_ai.drawer.unassigned_pill": "%lld 个未归组",
        "spaces_ai.drawer.mix_pill": "%lld 处公私混杂",
        "spaces_ai.drawer.policy_gap_pill": "%lld 项缺策略",
        "spaces_ai.drawer.healthy_pill": "账户归属与双语策略完整",
        "spaces_ai.drawer.open_studio": "打开 AI 架构师",
        "spaces_ai.drawer.collapse": "收起",
        "spaces_ai.drawer.no_findings": "所有邮箱账户均已清晰分组，边界隔离与跨语言策略已就绪。",

        // Policy Banner inside Selected Space Editor
        "spaces_ai.policy.section_title": "跨语言策略与双语标识",
        "spaces_ai.policy.badge_configured": "策略已生效",
        "spaces_ai.policy.badge_missing": "待配置默认策略",
        "spaces_ai.policy.apply_recommended": "一键应用推荐策略",
        "spaces_ai.policy.field_target_lang": "默认目标译文语言",
        "spaces_ai.policy.field_reply_tone": "默认回复语气",
        "spaces_ai.policy.field_auto_preview": "列表摘要自动翻译",
        "spaces_ai.policy.field_auto_preview_desc": "切换到该空间浏览列表时，自动为外语主题与摘要生成译文。",
        "spaces_ai.policy.field_glossary": "专属术语域",
        "spaces_ai.policy.field_bilingual_en": "英文标识",
        "spaces_ai.policy.field_bilingual_zh": "中文标识",
        "spaces_ai.policy.field_bilingual_placeholder_en": "例如：APAC Client Desk",
        "spaces_ai.policy.field_bilingual_placeholder_zh": "例如：亚太客户服务台",
        "spaces_ai.policy.lang_auto": "自动识别",

        // Glossary Tags
        "spaces_ai.glossary.general": "通用商务",
        "spaces_ai.glossary.apac_client": "亚太客户",
        "spaces_ai.glossary.legal_saas": "法务与 SaaS",
        "spaces_ai.glossary.finance": "财务与账单",
        "spaces_ai.glossary.engineering": "研发工程",
        "spaces_ai.glossary.personal": "个人生活",

        // Reply Tones
        "spaces_ai.tone.executive": "高管简报风",
        "spaces_ai.tone.formal": "敬语正式",
        "spaces_ai.tone.warm": "温和亲切",
        "spaces_ai.tone.concise": "极简干练",
        "spaces_ai.tone.executive.hint": "结论前置、果断聚焦核心决策项。",
        "spaces_ai.tone.formal.hint": "礼貌敬语、结构严谨的标准商务措辞。",
        "spaces_ai.tone.warm.hint": "友善自然、重视长期合作关系。",
        "spaces_ai.tone.concise.hint": "要点式直述，零冗余寒暄。",

        // Severities
        "spaces_ai.severity.high": "高风险",
        "spaces_ai.severity.medium": "中风险",
        "spaces_ai.severity.info": "建议",

        // Audit Strings
        "spaces_ai.audit.summary_clean": "组合健康度 %lld/100 · 共 %lld 个空间覆盖 %lld/%lld 个账户（%lld 项策略已配置）。",
        "spaces_ai.audit.summary_issues": "组合健康度 %lld/100 · 发现 %lld 项待优化项（共 %lld 个空间，已覆盖 %lld/%lld 个账户）。",
        "spaces_ai.audit.unassigned.title": "未归组账户：%@",
        "spaces_ai.audit.unassigned.detail_existing": "%@ 尚未归属任何工作空间，建议划入“%@”。",
        "spaces_ai.audit.unassigned.detail_new": "%@ 尚未归属任何工作空间，建议新建独立空间避免漏看。",
        "spaces_ai.audit.unassigned.action_assign": "划入空间",
        "spaces_ai.audit.unassigned.action_create": "新建空间",
        "spaces_ai.audit.mix.title": "“%@”存在个人与企业域混杂",
        "spaces_ai.audit.mix.detail": "该空间同时包含个人免费邮箱与企业域名账户，且未开启专注静音提示。",
        "spaces_ai.audit.mix.action": "开启静音专注",
        "spaces_ai.audit.empty.title": "空空间：“%@”",
        "spaces_ai.audit.empty.detail": "当前未绑定任何邮箱账户，切换时会自动回退显示全部账户。",
        "spaces_ai.audit.empty.action": "定位空间",
        "spaces_ai.audit.dup.title": "成员集合完全重叠：“%@”",
        "spaces_ai.audit.dup.detail": "与空间“%@”包含完全相同的账户成员。",
        "spaces_ai.audit.dup.action": "查看调整",
        "spaces_ai.audit.policy.title": "“%@”尚未配置跨语言策略",
        "spaces_ai.audit.policy.detail": "建议设定默认目标译文语言、回复语气与专属术语域。",
        "spaces_ai.audit.policy.action": "应用推荐策略",

        // Architect Sheet Chrome
        "spaces_ai.sheet.title": "工作空间 AI 双语架构师",
        "spaces_ai.sheet.subtitle": "自然语言编译空间与跨语言策略、组合盲区审计及双语交接简报导出。",
        "spaces_ai.sheet.tab.architect": "自然语言编译空间",
        "spaces_ai.sheet.tab.brief": "体检与双语简报",
        "spaces_ai.sheet.close": "关闭",
        "spaces_ai.sheet.mode_demo": "演示模式",
        "spaces_ai.sheet.mode_live": "实时 AI",
        "spaces_ai.sheet.mode_local": "本地引擎",
        "spaces_ai.sheet.mode_cached": "6小时缓存",
        "spaces_ai.sheet.ai_disabled_note": "设置中尚未启用实时 AI，当前使用确定性本地编译；开启 AI 后可实时流式推理。",
        "spaces_ai.sheet.open_ai_settings": "AI 设置…",

        // Tab 1: NL Space Architect
        "spaces_ai.arch.prompt_header": "用自然语言描述工作空间与语言规则",
        "spaces_ai.arch.prompt_placeholder": "例如：把公司邮箱和东京客户账号划入 APAC 出海空间，默认译为简体中文、敬语正式、开启列表摘要自动翻译、夜间静默…",
        "spaces_ai.arch.templates_header": "双语场景快捷模板",
        "spaces_ai.arch.target_lang": "蓝图语言",
        "spaces_ai.arch.compile_btn": "AI 编译空间蓝图",
        "spaces_ai.arch.compiling": "正在流式编译…",
        "spaces_ai.arch.refresh_btn": "重新编译",
        "spaces_ai.arch.thinking_toggle": "模型推理过程（<thinking>）",
        "spaces_ai.arch.streaming_live": "正在实时接收蓝图推演流…",
        "spaces_ai.arch.preview_header": "账户落地校验蓝图预览",
        "spaces_ai.arch.bilingual_names": "英文：%@ · 中文：%@",
        "spaces_ai.arch.matched_accounts": "已匹配真实账户（%lld）",
        "spaces_ai.arch.no_matched_accounts": "暂未精确匹配账户，创建后可在右侧自由勾选。",
        "spaces_ai.arch.unmatched_hints": "未匹配线索：%@",
        "spaces_ai.arch.policy_summary": "策略：%@ · %@ · %@",
        "spaces_ai.arch.auto_preview_on": "列表自动翻译：开启",
        "spaces_ai.arch.auto_preview_off": "列表自动翻译：关闭",
        "spaces_ai.arch.quiet_on": "专注静默：开启",
        "spaces_ai.arch.quiet_off": "专注静默：关闭",
        "spaces_ai.arch.rationale_header": "架构说明与回译核验",
        "spaces_ai.arch.show_back_translation": "显示回译对照",
        "spaces_ai.arch.apply_btn": "一键创建空间并应用策略",
        "spaces_ai.arch.empty_hint": "输入自然语言规则或点击上方模板，即刻编译包含真实账户与跨语言策略的工作空间。",

        // Quick-Start Templates
        "spaces_ai.template.apac_client_desk.title": "APAC 出海客户台",
        "spaces_ai.template.apac_client_desk.prompt": "把公司工作邮箱与亚太客户往来账号划入 APAC 出海客户台空间，默认译为简体中文、敬语正式语气、法务与 SaaS 术语域，开启列表摘要自动翻译。",
        "spaces_ai.template.executive_focus.title": "高管核心专注",
        "spaces_ai.template.executive_focus.prompt": "为主要企业邮箱建立高管核心专注空间，默认输出英文、高管简报语气、财务术语域，开启专注静音提示与精炼落款备注。",
        "spaces_ai.template.eu_vendor_ops.title": "欧洲供应商运维",
        "spaces_ai.template.eu_vendor_ops.prompt": "把运维账单和供应商邮件归入欧洲供应商运维空间，自动识别语种、极简干练语气、财务术语域，开启列表摘要自动翻译与专注静默。",
        "spaces_ai.template.personal_work_split.title": "公私邮箱彻底隔离",
        "spaces_ai.template.personal_work_split.prompt": "将 Gmail、iCloud、QQ、Outlook 等个人免费邮箱隔离为个人静谧空间，默认简体中文、温和亲切语气、开启专注静默，屏蔽工作打扰。",

        // Tab 2: Audit & Handover Brief
        "spaces_ai.brief.audit_header": "跨空间组合盲区审计",
        "spaces_ai.brief.checklist_empty": "当前工作空间组合零风险，边界与策略均已对齐。",
        "spaces_ai.brief.handbook_header": "双语工作空间运作手册与交接简报",
        "spaces_ai.brief.target_lang": "主简报语言",
        "spaces_ai.brief.generate_btn": "生成交接简报",
        "spaces_ai.brief.generating": "正在生成简报…",
        "spaces_ai.brief.copy_md": "复制 Markdown 简报",
        "spaces_ai.brief.copied_toast": "已复制双语 Markdown 交接简报至剪贴板",
        "spaces_ai.brief.verified_badge": "实据校验：%lld 个空间 · %lld 个账户",
        "spaces_ai.brief.primary_col": "主语言简报",
        "spaces_ai.brief.back_col": "双语对照回译",

        // Studio Feedback
        "spaces_ai.feedback.blueprint_applied": "已创建“%@”并生效跨语言策略",
        "spaces_ai.feedback.policy_saved": "已保存“%@”的跨语言策略",
        "spaces_ai.feedback.account_assigned": "已将账户划入“%@”",
        "spaces_ai.feedback.quiet_enabled": "已为“%@”开启专注静默提示",
        "spaces_ai.feedback.space_created_for_account": "已新建隔离空间“%@”",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        if isChineseLocale(localeCode), let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func languageDisplayName(code: String, localeCode: String) -> String {
        let normalized = WorkspaceSpaceLanguagePolicy.normalizeTargetLanguage(code)
        if normalized == "auto" {
            return string("spaces_ai.policy.lang_auto", localeCode: localeCode)
        }
        switch normalized {
        case "zh-Hans": return "简体中文"
        case "en": return "English"
        case "ja": return "日本語"
        case "ko": return "한국어"
        case "fr": return "Français"
        case "de": return "Deutsch"
        case "es": return "Español"
        default: return normalized
        }
    }

    public static func glossaryTagDisplayName(_ tag: String, localeCode: String) -> String {
        switch tag.lowercased() {
        case "general": return string("spaces_ai.glossary.general", localeCode: localeCode)
        case "apac client": return string("spaces_ai.glossary.apac_client", localeCode: localeCode)
        case "legal & saas": return string("spaces_ai.glossary.legal_saas", localeCode: localeCode)
        case "finance": return string("spaces_ai.glossary.finance", localeCode: localeCode)
        case "engineering": return string("spaces_ai.glossary.engineering", localeCode: localeCode)
        case "personal": return string("spaces_ai.glossary.personal", localeCode: localeCode)
        default: return tag
        }
    }
}
