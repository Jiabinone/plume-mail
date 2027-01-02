import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// AI Code & Log Bilingual Debugger & Incident Reply Studio.
public enum CodeInspectorAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "code_ai.header.button": "AI Diagnose",
        "code_ai.header.button_active": "Hide AI",
        "code_ai.header.button_help": "Run bilingual AI root-cause forensic diagnosis on this code or log block",
        "code_ai.header.reply_button": "Incident Reply",
        "code_ai.header.reply_button_help": "Draft a bilingual incident reply with technical fact verification",

        "code_ai.drawer.title": "AI Bilingual Debugger",
        "code_ai.drawer.subtitle": "Root-cause forensics, line jumps & remediation",
        "code_ai.drawer.refresh": "Refresh",
        "code_ai.drawer.refresh_help": "Bypass cache and re-run live AI diagnosis",
        "code_ai.drawer.copy_markdown": "Copy Report",
        "code_ai.drawer.copy_markdown_done": "Report Copied",
        "code_ai.drawer.copy_markdown_help": "Copy a Markdown incident brief with line findings and fix steps",
        "code_ai.drawer.draft_reply": "Draft Incident Reply",
        "code_ai.drawer.loading": "Analyzing snippet & mapping error lines…",
        "code_ai.drawer.empty_title": "Ready to Diagnose",
        "code_ai.drawer.empty_subtitle": "Click Run Diagnosis to pinpoint failing lines, detect leaked secrets, and generate remediation steps.",
        "code_ai.drawer.run_action": "Run Diagnosis",
        "code_ai.drawer.ai_disabled_notice": "AI is disabled in Settings. Showing local heuristic diagnosis.",
        "code_ai.drawer.open_ai_settings": "Open AI Settings",

        "code_ai.badge.cached": "Cached",
        "code_ai.badge.demo": "Demo",
        "code_ai.badge.heuristic": "Heuristic",
        "code_ai.badge.live": "Live AI",

        "code_ai.audience.label": "Depth",
        "code_ai.audience.engineer": "Engineer",
        "code_ai.audience.lead": "Tech Lead",
        "code_ai.audience.client": "Bilingual Update",

        "code_ai.severity.critical": "Critical",
        "code_ai.severity.high": "High",
        "code_ai.severity.medium": "Medium",
        "code_ai.severity.info": "Info",

        "code_ai.category.runtime_exception": "Runtime Exception",
        "code_ai.category.build_ci": "Build / CI",
        "code_ai.category.sql_schema": "SQL / Schema",
        "code_ai.category.api_payload": "API Payload",
        "code_ai.category.git_diff": "Git Diff",
        "code_ai.category.config_secret": "Config / Secret",

        "code_ai.section.root_cause": "Root Cause",
        "code_ai.section.bilingual_toggle": "Compare Counterpart",
        "code_ai.section.secrets": "Secret / PII Exposure Alert",
        "code_ai.section.line_findings": "Pinpointed Lines (%lld)",
        "code_ai.section.jump_hint": "Click to jump",
        "code_ai.section.fix_steps": "Remediation Steps",
        "code_ai.section.glossary": "Technical Glossary",
        "code_ai.fix.copy_cmd": "Copy",
        "code_ai.fix.copied_cmd": "Copied",
        "code_ai.fix.risk_prefix": "Risk: %@",

        "code_ai.reply.title": "Incident Reply & Escalation Studio",
        "code_ai.reply.subtitle": "Bilingual engineering response with technical identifier guard",
        "code_ai.reply.close": "Close",
        "code_ai.reply.intent_label": "Response Intent",
        "code_ai.reply.tone_label": "Tone",
        "code_ai.reply.language_label": "Target Language",
        "code_ai.reply.regenerate": "Regenerate Draft",
        "code_ai.reply.generating": "Drafting bilingual incident reply…",
        "code_ai.reply.subject_label": "Subject",
        "code_ai.reply.body_label": "Localized Reply Draft",
        "code_ai.reply.back_translation_label": "Mother-Tongue Back-Translation",
        "code_ai.reply.back_translation_same_lang": "Draft matches your UI language; no separate back-translation needed.",
        "code_ai.reply.include_appendix": "Append bilingual diagnostic summary",
        "code_ai.reply.copy_draft": "Copy Draft",
        "code_ai.reply.copied_draft": "Copied",
        "code_ai.reply.open_compose": "Open in Compose",
        "code_ai.reply.ai_disabled_banner": "Live AI is off — previewing deterministic template or demo draft.",
        "code_ai.reply.fact_guard_ok": "Technical Fact Guard: all %lld identifiers preserved",
        "code_ai.reply.fact_guard_empty": "Technical Fact Guard: no rigid error codes detected in snippet",
        "code_ai.reply.fact_guard_missing": "Missing %lld technical token(s) in draft:",
        "code_ai.reply.fact_guard_insert": "Insert %@",

        "code_ai.reply.intent.acknowledge_eta": "Acknowledge & ETA",
        "code_ai.reply.intent.request_repro": "Request Repro / Logs",
        "code_ai.reply.intent.root_cause_handoff": "Root-Cause & Fix Handoff",
        "code_ai.reply.intent.escalate_vendor": "Escalate to Vendor / Infra",

        "code_ai.reply.tone.concise": "Concise",
        "code_ai.reply.tone.collaborative": "Collaborative",
        "code_ai.reply.tone.formal": "Formal",
    ]

    public static let zhHansTable: [String: String] = [
        "code_ai.header.button": "AI 诊断",
        "code_ai.header.button_active": "收起 AI",
        "code_ai.header.button_help": "对当前代码或日志块执行双语 AI 根因取证诊断",
        "code_ai.header.reply_button": "事故回复",
        "code_ai.header.reply_button_help": "起草带技术事实校验的双语工程事故回复",

        "code_ai.drawer.title": "AI 双语根因诊断台",
        "code_ai.drawer.subtitle": "异常取证、行号跳转与修复建议",
        "code_ai.drawer.refresh": "重新诊断",
        "code_ai.drawer.refresh_help": "跳过缓存重新调用实时 AI 诊断",
        "code_ai.drawer.copy_markdown": "复制报告",
        "code_ai.drawer.copy_markdown_done": "已复制报告",
        "code_ai.drawer.copy_markdown_help": "复制包含问题行定位与修复步骤的 Markdown 事故简报",
        "code_ai.drawer.draft_reply": "起草事故回复",
        "code_ai.drawer.loading": "正在分析代码片段并定位异常行…",
        "code_ai.drawer.empty_title": "准备就绪",
        "code_ai.drawer.empty_subtitle": "点击「开始诊断」定位报错行、检测敏感凭据泄露并生成修复命令。",
        "code_ai.drawer.run_action": "开始诊断",
        "code_ai.drawer.ai_disabled_notice": "设置中未启用 AI，当前展示本地启发式诊断结果。",
        "code_ai.drawer.open_ai_settings": "打开 AI 设置",

        "code_ai.badge.cached": "已缓存",
        "code_ai.badge.demo": "演示",
        "code_ai.badge.heuristic": "本地分析",
        "code_ai.badge.live": "实时 AI",

        "code_ai.audience.label": "视角",
        "code_ai.audience.engineer": "工程师根因",
        "code_ai.audience.lead": "TL 分诊",
        "code_ai.audience.client": "双语对外同步",

        "code_ai.severity.critical": "严重",
        "code_ai.severity.high": "高危",
        "code_ai.severity.medium": "中危",
        "code_ai.severity.info": "提示",

        "code_ai.category.runtime_exception": "运行时异常",
        "code_ai.category.build_ci": "构建 / CI",
        "code_ai.category.sql_schema": "SQL / 数据库",
        "code_ai.category.api_payload": "API 载荷",
        "code_ai.category.git_diff": "Git 补丁",
        "code_ai.category.config_secret": "配置 / 密钥风险",

        "code_ai.section.root_cause": "根因结论",
        "code_ai.section.bilingual_toggle": "双语对照",
        "code_ai.section.secrets": "敏感凭据 / PII 暴露告警",
        "code_ai.section.line_findings": "问题行定位（%lld）",
        "code_ai.section.jump_hint": "点击跳转",
        "code_ai.section.fix_steps": "修复建议与命令",
        "code_ai.section.glossary": "双语术语释义",
        "code_ai.fix.copy_cmd": "复制",
        "code_ai.fix.copied_cmd": "已复制",
        "code_ai.fix.risk_prefix": "注意：%@",

        "code_ai.reply.title": "双语事故回复与升级工作室",
        "code_ai.reply.subtitle": "跨语言工程回信起草 · 错误码与文件行号防丢失校验",
        "code_ai.reply.close": "关闭",
        "code_ai.reply.intent_label": "回复意图",
        "code_ai.reply.tone_label": "语气风格",
        "code_ai.reply.language_label": "目标语言",
        "code_ai.reply.regenerate": "重新生成",
        "code_ai.reply.generating": "正在起草双语事故回复…",
        "code_ai.reply.subject_label": "邮件主题",
        "code_ai.reply.body_label": "目标语言回信正文",
        "code_ai.reply.back_translation_label": "母语回译核对",
        "code_ai.reply.back_translation_same_lang": "草稿语言与当前界面一致，无需额外回译。",
        "code_ai.reply.include_appendix": "附带双语根因摘要附录",
        "code_ai.reply.copy_draft": "复制草稿",
        "code_ai.reply.copied_draft": "已复制",
        "code_ai.reply.open_compose": "在写信窗口打开",
        "code_ai.reply.ai_disabled_banner": "实时 AI 未开启 — 当前预览离线模板或演示草稿。",
        "code_ai.reply.fact_guard_ok": "技术事实守卫：已完整保留全部 %lld 项关键标识",
        "code_ai.reply.fact_guard_empty": "技术事实守卫：当前片段未提取到硬性错误码或行号",
        "code_ai.reply.fact_guard_missing": "草稿中缺少 %lld 项关键技术标识：",
        "code_ai.reply.fact_guard_insert": "插入 %@",

        "code_ai.reply.intent.acknowledge_eta": "确认受理与 ETA",
        "code_ai.reply.intent.request_repro": "索要复现与日志",
        "code_ai.reply.intent.root_cause_handoff": "根因说明与修复交付",
        "code_ai.reply.intent.escalate_vendor": "升级供应商 / 基础设施",

        "code_ai.reply.tone.concise": "精炼直达",
        "code_ai.reply.tone.collaborative": "协作同步",
        "code_ai.reply.tone.formal": "正式严谨",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: string(key, localeCode: localeCode), locale: locale, arguments: args)
    }
}
