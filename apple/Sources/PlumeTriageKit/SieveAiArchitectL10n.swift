import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI RFC 5228 Sieve Bilingual Architect, Logic Auditor & Cross-Server Migration Studio.
public enum SieveAiArchitectL10n: Sendable {
    public static func isChineseLocale(_ localeCode: String) -> Bool {
        localeCode.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasPrefix("zh")
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let table = isChineseLocale(localeCode) ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Studio header triggers
        "sieve.ai.entry.audit": "AI Audit",
        "sieve.ai.entry.audit_help": "Inspect active Sieve script for RFC 5228 pitfalls, server compatibility, and bilingual explanations",
        "sieve.ai.entry.architect": "AI Architect",
        "sieve.ai.entry.architect_help": "Generate RFC 5228 Sieve scripts from natural language and create bilingual IT migration handoffs",

        // Target servers
        "sieve.ai.server.label": "Target Server",
        "sieve.ai.server.generic": "Generic RFC 5228",
        "sieve.ai.server.fastmail": "Fastmail",
        "sieve.ai.server.dovecot": "Dovecot / Pigeonhole",
        "sieve.ai.server.proton": "Proton Mail",
        "sieve.ai.server.cyrus": "Cyrus IMAP",
        "sieve.ai.server.note.generic": "Core RFC 5228 extensions (`fileinto`, `envelope`, `comparator-i;ascii-casemap`).",
        "sieve.ai.server.note.fastmail": "Supports `fileinto`, `imap4flags`, `copy`, `relational`, `vacation`, `variables`, `body`.",
        "sieve.ai.server.note.dovecot": "Full Pigeonhole suite including `fileinto`, `imap4flags`, `copy`, `regex`, `date`, `variables`.",
        "sieve.ai.server.note.proton": "Supports `fileinto`, `imap4flags`, `relational`, `variables`, `extlists`; disallows `redirect`/`vacation`/`reject`.",
        "sieve.ai.server.note.cyrus": "Supports `fileinto`, `imap4flags`, `copy`, `relational`, `reject`, `vacation`, `regex`.",

        // Auditor drawer
        "sieve.ai.drawer.title": "AI Sieve Logic Auditor & Bilingual Explainer",
        "sieve.ai.drawer.source.export": "Source: Export Script",
        "sieve.ai.drawer.source.import": "Source: Import Script",
        "sieve.ai.drawer.collapse": "Collapse",
        "sieve.ai.drawer.refresh": "Re-Audit",
        "sieve.ai.drawer.bilingual_toggle": "EN / 中文",
        "sieve.ai.drawer.loading": "Auditing RFC 5228 capabilities, stop-shadowing chains, and server portability…",
        "sieve.ai.drawer.empty_script": "Select rules in Export or paste a Sieve script in Import to run an AI compatibility & logic audit.",
        "sieve.ai.drawer.grade_prefix": "Grade %@",
        "sieve.ai.drawer.badge.cached": "Cached",
        "sieve.ai.drawer.badge.heuristic": "Static Audit",
        "sieve.ai.drawer.badge.live": "AI Audit",
        "sieve.ai.drawer.ai_disabled_hint": "Cloud AI is off — showing deterministic RFC 5228 pitfall scan. Enable AI in Settings for deep bilingual reasoning.",
        "sieve.ai.drawer.ai_disabled_cta": "AI Settings",
        "sieve.ai.drawer.summary_header": "Policy Summary",
        "sieve.ai.drawer.findings_header": "Compatibility & Pitfall Radar (%lld)",
        "sieve.ai.drawer.findings_clean": "No RFC 5228 hazards or server incompatibility pitfalls found for %@.",
        "sieve.ai.drawer.rules_header": "Rule-by-Rule Bilingual Breakdown (%lld)",
        "sieve.ai.drawer.load_rewritten": "Load Cleaned Script into Import Tab",
        "sieve.ai.drawer.loaded_toast": "Loaded cleaned Sieve script into Import Tab for live rule preview.",

        // Pitfall severities & categories
        "sieve.ai.severity.critical": "Critical",
        "sieve.ai.severity.warning": "Warning",
        "sieve.ai.severity.tip": "Tip",
        "sieve.ai.category.missing_require": "Missing Require",
        "sieve.ai.category.stop_shadowing": "Stop Shadowing",
        "sieve.ai.category.redirect_loop": "Redirect Loop",
        "sieve.ai.category.server_capability": "Server Dialect",
        "sieve.ai.category.case_sensitivity": "Case Sensitivity",
        "sieve.ai.category.general": "RFC 5228",

        // Architect sheet
        "sieve.ai.architect.title": "AI RFC 5228 Sieve Architect & Migration Studio",
        "sieve.ai.architect.subtitle": "Describe multilingual mail routing in plain words, verify identifiers, preview Plume importability, and send bilingual IT handoffs.",
        "sieve.ai.architect.close": "Close",
        "sieve.ai.architect.prompt_header": "Routing Policy (Any Language)",
        "sieve.ai.architect.prompt_placeholder": "e.g. Route emails from @stripe.com or subject containing Invoice / 請求書 / 发票 to Finance/Invoices, star them, and stop…",
        "sieve.ai.architect.presets_header": "Cross-Border Presets",
        "sieve.ai.architect.compile_btn": "Compile to Sieve",
        "sieve.ai.architect.compiling": "Compiling…",
        "sieve.ai.architect.ai_disabled_note": "AI is off — using deterministic Sieve synthesizer. Enable AI in Settings for open-ended natural language.",
        "sieve.ai.architect.tab.script": "RFC 5228 Script & Guards",
        "sieve.ai.architect.tab.handoff": "Bilingual Admin Handoff",
        "sieve.ai.architect.empty_right_title": "Ready to Synthesize Portable RFC 5228 Sieve",
        "sieve.ai.architect.empty_right_desc": "Choose a preset or describe your routing policy on the left, then click Compile to Sieve.",
        "sieve.ai.architect.parser_preview_header": "Plume SieveRulesParser Compatibility",
        "sieve.ai.architect.parser_exact": "%lld Exact",
        "sieve.ai.architect.parser_partial": "%lld Partial",
        "sieve.ai.architect.parser_skipped": "%lld Skipped",
        "sieve.ai.architect.parser_none": "0 Rules Parsed",
        "sieve.ai.architect.script_header": "Generated RFC 5228 Script",
        "sieve.ai.architect.annotations_header": "Line-by-Line Bilingual Annotations",
        "sieve.ai.architect.fact_guard_header": "Identifier & Mailbox Fact Guard",
        "sieve.ai.architect.fact_guard_ok": "All %lld/%lld prompt identifiers preserved intact",
        "sieve.ai.architect.fact_guard_warn": "%lld/%lld identifiers matched — verify missing tokens below",
        "sieve.ai.architect.fact_guard_empty": "No explicit email, @domain, folder, or header tokens detected in prompt.",
        "sieve.ai.fact.kind.email": "Email",
        "sieve.ai.fact.kind.domain": "Domain",
        "sieve.ai.fact.kind.folder": "Folder",
        "sieve.ai.fact.kind.header": "Header",
        "sieve.ai.fact.kind.keyword": "Token",
        "sieve.ai.architect.copy_script": "Copy Script",
        "sieve.ai.architect.copied_script": "Copied",
        "sieve.ai.architect.load_import": "Load into Import Tab",
        "sieve.ai.architect.loaded_import_toast": "Loaded AI-generated Sieve script into Import Tab.",

        // Bilingual Admin Handoff panel
        "sieve.ai.handoff.lang_label": "Handoff Language",
        "sieve.ai.handoff.generate_btn": "Generate Handoff",
        "sieve.ai.handoff.generating": "Drafting Handoff…",
        "sieve.ai.handoff.subject_label": "Email Subject",
        "sieve.ai.handoff.body_label": "Migration Note Body",
        "sieve.ai.handoff.back_trans_header": "Live Back-Translation Verification",
        "sieve.ai.handoff.back_trans_btn": "Verify Back-Translation",
        "sieve.ai.handoff.back_trans_loading": "Verifying…",
        "sieve.ai.handoff.copy_handoff": "Copy Handoff",
        "sieve.ai.handoff.copied_handoff": "Copied",
        "sieve.ai.handoff.open_compose": "Open Handoff in Compose",
        "sieve.ai.handoff.empty_desc": "Compile a Sieve script first to draft a bilingual migration handoff email for your mail admin.",

        // Presets
        "sieve.ai.preset.invoices.title": "Overseas Invoices",
        "sieve.ai.preset.invoices.prompt": "Move emails from @stripe.com or billing@aws.amazon.com with subject containing \"Invoice\", \"Receipt\", \"請求書\", or \"发票\" into folder \"Finance/Invoices\", flag as starred, and stop processing.",
        "sieve.ai.preset.vip.title": "VIP Bilingual Escalation",
        "sieve.ai.preset.vip.prompt": "If sender is ceo@acme-global.com or subject contains \"Urgent\", \"緊急\", or \"加急\", file into \"VIP/Escalations\", mark as flagged, and keep a copy in Inbox.",
        "sieve.ai.preset.newsletter.title": "Newsletter Auto-Filing",
        "sieve.ai.preset.newsletter.prompt": "When List-Unsubscribe header exists or subject contains \"Newsletter\" or \"Weekly Digest\", mark as read and move to \"Newsletters/Digest\".",
        "sieve.ai.preset.security.title": "Security Alerts",
        "sieve.ai.preset.security.prompt": "Route security alerts from security@github.com or with X-Security-Alert header and subject containing \"2FA\" or \"Login Alert\" to \"Security/Alerts\", mark flagged, and stop."
    ]

    public static let zhHansTable: [String: String] = [
        // Studio header triggers
        "sieve.ai.entry.audit": "AI 审计",
        "sieve.ai.entry.audit_help": "检测当前 Sieve 脚本的 RFC 5228 陷阱、服务器兼容性并生成双语解释",
        "sieve.ai.entry.architect": "AI 架构师",
        "sieve.ai.entry.architect_help": "用自然语言生成可移植的 RFC 5228 Sieve 脚本并起草双语 IT 迁移交接信",

        // Target servers
        "sieve.ai.server.label": "目标服务器",
        "sieve.ai.server.generic": "通用 RFC 5228",
        "sieve.ai.server.fastmail": "Fastmail",
        "sieve.ai.server.dovecot": "Dovecot / Pigeonhole",
        "sieve.ai.server.proton": "Proton Mail",
        "sieve.ai.server.cyrus": "Cyrus IMAP",
        "sieve.ai.server.note.generic": "核心 RFC 5228 扩展（`fileinto`、`envelope`、`comparator-i;ascii-casemap`）。",
        "sieve.ai.server.note.fastmail": "支持 `fileinto`、`imap4flags`、`copy`、`relational`、`vacation`、`variables`、`body`。",
        "sieve.ai.server.note.dovecot": "完整 Pigeonhole 扩展集，含 `fileinto`、`imap4flags`、`copy`、`regex`、`date`、`variables`。",
        "sieve.ai.server.note.proton": "支持 `fileinto`、`imap4flags`、`relational`、`variables`、`extlists`；禁用 `redirect`/`vacation`/`reject`。",
        "sieve.ai.server.note.cyrus": "支持 `fileinto`、`imap4flags`、`copy`、`relational`、`reject`、`vacation`、`regex`。",

        // Auditor drawer
        "sieve.ai.drawer.title": "AI Sieve 逻辑审计与双语解释器",
        "sieve.ai.drawer.source.export": "审计源：导出脚本",
        "sieve.ai.drawer.source.import": "审计源：导入脚本",
        "sieve.ai.drawer.collapse": "收起",
        "sieve.ai.drawer.refresh": "重新审计",
        "sieve.ai.drawer.bilingual_toggle": "中 / EN",
        "sieve.ai.drawer.loading": "正在审计 RFC 5228 扩展声明、stop 遮蔽链与跨服兼容性…",
        "sieve.ai.drawer.empty_script": "请先在「导出」选择规则或在「导入」粘贴 Sieve 脚本，再执行 AI 逻辑与兼容性审计。",
        "sieve.ai.drawer.grade_prefix": "%@ 级",
        "sieve.ai.drawer.badge.cached": "已缓存",
        "sieve.ai.drawer.badge.heuristic": "静态审计",
        "sieve.ai.drawer.badge.live": "AI 审计",
        "sieve.ai.drawer.ai_disabled_hint": "云端 AI 当前关闭 — 正在展示确定性 RFC 5228 陷阱扫描。在设置开启 AI 可获得深度双语推理。",
        "sieve.ai.drawer.ai_disabled_cta": "AI 设置",
        "sieve.ai.drawer.summary_header": "策略总览",
        "sieve.ai.drawer.findings_header": "兼容性与陷阱雷达 (%lld)",
        "sieve.ai.drawer.findings_clean": "针对 %@ 未发现 RFC 5228 隐患或服务器扩展不兼容问题。",
        "sieve.ai.drawer.rules_header": "逐条规则双语拆解 (%lld)",
        "sieve.ai.drawer.load_rewritten": "将修复后脚本载入「导入」页签",
        "sieve.ai.drawer.loaded_toast": "已将修复后的 Sieve 脚本载入「导入」页签并实时预览。",

        // Pitfall severities & categories
        "sieve.ai.severity.critical": "严重",
        "sieve.ai.severity.warning": "警告",
        "sieve.ai.severity.tip": "建议",
        "sieve.ai.category.missing_require": "缺少 Require",
        "sieve.ai.category.stop_shadowing": "Stop 遮蔽",
        "sieve.ai.category.redirect_loop": "转发环路",
        "sieve.ai.category.server_capability": "服务器方言",
        "sieve.ai.category.case_sensitivity": "大小写敏感",
        "sieve.ai.category.general": "RFC 5228",

        // Architect sheet
        "sieve.ai.architect.title": "AI RFC 5228 Sieve 架构师与跨服迁移工作台",
        "sieve.ai.architect.subtitle": "用自然语言描述多语种路由需求，校验关键标识符、实时预览可导入性并发送双语 IT 迁移交接信。",
        "sieve.ai.architect.close": "关闭",
        "sieve.ai.architect.prompt_header": "路由策略描述（支持任意语言）",
        "sieve.ai.architect.prompt_placeholder": "例如：把来自 @stripe.com 或主题包含 Invoice / 請求書 / 发票 的邮件移到 \"Finance/Invoices\"、加星并停止后续规则…",
        "sieve.ai.architect.presets_header": "跨境预设模板",
        "sieve.ai.architect.compile_btn": "编译为 Sieve",
        "sieve.ai.architect.compiling": "编译中…",
        "sieve.ai.architect.ai_disabled_note": "AI 当前关闭 — 使用本地确定性 Sieve 合成器。在设置中开启 AI 可支持任意复杂自然语言。",
        "sieve.ai.architect.tab.script": "RFC 5228 脚本与校验",
        "sieve.ai.architect.tab.handoff": "双语 IT 迁移交接",
        "sieve.ai.architect.empty_right_title": "准备合成可移植 RFC 5228 Sieve",
        "sieve.ai.architect.empty_right_desc": "在左侧选择跨境预设或输入路由策略描述，然后点击「编译为 Sieve」。",
        "sieve.ai.architect.parser_preview_header": "Plume SieveRulesParser 可导入性预览",
        "sieve.ai.architect.parser_exact": "%lld 精确",
        "sieve.ai.architect.parser_partial": "%lld 部分",
        "sieve.ai.architect.parser_skipped": "%lld 跳过",
        "sieve.ai.architect.parser_none": "未解析出规则",
        "sieve.ai.architect.script_header": "生成的 RFC 5228 脚本",
        "sieve.ai.architect.annotations_header": "逐行双语注释说明",
        "sieve.ai.architect.fact_guard_header": "标识符与邮箱路径事实守卫",
        "sieve.ai.architect.fact_guard_ok": "全部 %lld/%lld 处提示词标识符均完整保留",
        "sieve.ai.architect.fact_guard_warn": "已匹配 %lld/%lld 处标识符 — 请核对下方缺失项",
        "sieve.ai.architect.fact_guard_empty": "提示词中未检测到显式邮箱、@域名、引号路径或自定义邮件头。",
        "sieve.ai.fact.kind.email": "邮箱",
        "sieve.ai.fact.kind.domain": "域名",
        "sieve.ai.fact.kind.folder": "文件夹",
        "sieve.ai.fact.kind.header": "邮件头",
        "sieve.ai.fact.kind.keyword": "标识词",
        "sieve.ai.architect.copy_script": "复制脚本",
        "sieve.ai.architect.copied_script": "已复制",
        "sieve.ai.architect.load_import": "载入「导入」页签",
        "sieve.ai.architect.loaded_import_toast": "已将 AI 生成的 Sieve 脚本载入「导入」页签。",

        // Bilingual Admin Handoff panel
        "sieve.ai.handoff.lang_label": "交接语言",
        "sieve.ai.handoff.generate_btn": "生成交接信",
        "sieve.ai.handoff.generating": "正在起草…",
        "sieve.ai.handoff.subject_label": "邮件主题",
        "sieve.ai.handoff.body_label": "迁移说明正文",
        "sieve.ai.handoff.back_trans_header": "实时回译核验",
        "sieve.ai.handoff.back_trans_btn": "回译核验",
        "sieve.ai.handoff.back_trans_loading": "核验中…",
        "sieve.ai.handoff.copy_handoff": "复制交接信",
        "sieve.ai.handoff.copied_handoff": "已复制",
        "sieve.ai.handoff.open_compose": "在写信窗口打开",
        "sieve.ai.handoff.empty_desc": "请先编译生成 Sieve 脚本，即可自动起草发给海外 IT / 邮件管理员的双语迁移交接信。",

        // Presets
        "sieve.ai.preset.invoices.title": "海外发票归档",
        "sieve.ai.preset.invoices.prompt": "将来自 @stripe.com 或 billing@aws.amazon.com 且主题包含 \"Invoice\"、\"Receipt\"、\"請求書\" 或 \"发票\" 的邮件移入 \"Finance/Invoices\" 文件夹，加星标并停止后续处理。",
        "sieve.ai.preset.vip.title": "VIP 双语升级",
        "sieve.ai.preset.vip.prompt": "若发件人为 ceo@acme-global.com 或主题包含 \"Urgent\"、\"緊急\"、\"加急\"，则归入 \"VIP/Escalations\"、加星标并在收件箱保留副本。",
        "sieve.ai.preset.newsletter.title": "订阅周刊自动归档",
        "sieve.ai.preset.newsletter.prompt": "当存在 List-Unsubscribe 邮件头或主题包含 \"Newsletter\"、\"Weekly Digest\" 时，标记为已读并移入 \"Newsletters/Digest\"。",
        "sieve.ai.preset.security.title": "安全告警高优路由",
        "sieve.ai.preset.security.prompt": "将来自 security@github.com 或包含 X-Security-Alert 邮件头且主题含有 \"2FA\" 或 \"Login Alert\" 的安全通知移至 \"Security/Alerts\"，加星标并停止后续规则。"
    ]
}
