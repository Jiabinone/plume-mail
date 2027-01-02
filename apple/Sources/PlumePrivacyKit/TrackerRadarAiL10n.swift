import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for
/// AI Tracker Surveillance Bilingual Auditor & Cross-Language Privacy Opt-Out Studio.
public enum TrackerRadarAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Header & Drawer Triggers
        "tracker_ai.header.auditor_button": "AI Auditor",
        "tracker_ai.header.auditor_help": "Run bilingual AI surveillance risk audit and policy recommendations",
        "tracker_ai.header.optout_button": "Opt-Out Studio",
        "tracker_ai.header.optout_help": "Draft cross-language GDPR / CCPA / PIPL anti-tracking objection notices",
        "tracker_ai.row.quick_optout": "Opt-Out",
        "tracker_ai.row.quick_optout_help": "Draft privacy opt-out notice for this tracker host",

        // Drawer Chrome
        "tracker_ai.drawer.title": "AI Surveillance Auditor",
        "tracker_ai.drawer.badge.cached": "Cached",
        "tracker_ai.drawer.badge.demo": "Demo Audit",
        "tracker_ai.drawer.badge.live": "Live AI",
        "tracker_ai.drawer.badge.heuristic": "Local Heuristic",
        "tracker_ai.drawer.bilingual_toggle": "EN / 中文",
        "tracker_ai.drawer.bilingual_help": "Toggle companion bilingual summary",
        "tracker_ai.drawer.analyze": "Run Audit",
        "tracker_ai.drawer.refresh": "Re-Audit",
        "tracker_ai.drawer.copy_brief": "Copy Brief",
        "tracker_ai.drawer.collapse": "Collapse AI Auditor",
        "tracker_ai.drawer.loading": "Auditing surveillance pixels & profiling vectors…",
        "tracker_ai.drawer.empty": "Click Run Audit to analyze intercepted pixel domains and generate policy recommendations.",
        "tracker_ai.drawer.no_hosts": "No intercepted tracker hosts to audit yet.",
        "tracker_ai.drawer.error_prefix": "Live AI unavailable (%@); showing local forensic fallback.",
        "tracker_ai.drawer.disabled_title": "Cloud AI Disabled — Local Forensic Heuristic Active",
        "tracker_ai.drawer.disabled_body": "Deterministic surveillance scoring and offline opt-out templates work locally. Enable AI in Settings for adaptive multi-language drafting.",
        "tracker_ai.drawer.open_settings": "Settings → AI",

        // Drawer Content Sections
        "tracker_ai.drawer.risk_score_label": "Risk %lld/100",
        "tracker_ai.drawer.bilingual_label": "Bilingual Companion Brief",
        "tracker_ai.drawer.vectors_heading": "Detected Profiling Vectors",
        "tracker_ai.drawer.vector_hits": "%lld hits",
        "tracker_ai.drawer.recommendations_heading": "Policy Recommendations",
        "tracker_ai.drawer.apply_all_blocks": "Block All High-Risk (%lld)",
        "tracker_ai.drawer.apply_policy": "Apply %@",
        "tracker_ai.drawer.policy_applied": "Applied",
        "tracker_ai.drawer.draft_optout": "Draft Opt-Out",
        "tracker_ai.drawer.actions_heading": "Priority Actions",
        "tracker_ai.drawer.toast_copied": "Copied AI surveillance audit brief",
        "tracker_ai.drawer.batch_applied": "Applied %lld high-risk domain block policies",
        "tracker_ai.drawer.batch_none": "All recommended high-risk blocks are already applied",

        // Frameworks
        "tracker_ai.framework.gdpr_art_21_objection": "GDPR Art. 21 Objection",
        "tracker_ai.framework.gdpr_art_21_objection.desc": "Formal EU Art. 21(2) right to object to direct marketing & behavioral pixel profiling.",
        "tracker_ai.framework.ccpa_cpra_opt_out": "CCPA / CPRA Opt-Out",
        "tracker_ai.framework.ccpa_cpra_opt_out.desc": "California Civil Code §1798.120 Do-Not-Sell/Share & cross-context ad-tracking opt-out.",
        "tracker_ai.framework.pipl_consent_withdrawal": "PIPL Consent Withdrawal",
        "tracker_ai.framework.pipl_consent_withdrawal.desc": "PRC PIPL Art. 15/24 withdrawal of automated profiling & read-receipt tracking consent.",
        "tracker_ai.framework.polite_tracking_removal": "Polite Opt-Out",
        "tracker_ai.framework.polite_tracking_removal.desc": "Courteous request to disable open-rate pixels and click-tracking telemetry.",

        // Opt-Out Studio
        "tracker_ai.studio.title": "Cross-Language Privacy Opt-Out Studio",
        "tracker_ai.studio.subtitle": "Draft legally grounded tracking-objection notices with live back-translation & Evidence Fact Guard",
        "tracker_ai.studio.close": "Close",
        "tracker_ai.studio.host_label": "Target Tracker",
        "tracker_ai.studio.framework_label": "Framework",
        "tracker_ai.studio.language_label": "Draft Language",
        "tracker_ai.studio.recipient_label": "Privacy Contact",
        "tracker_ai.studio.note_placeholder": "Optional context (e.g. account email or request plain-text updates only)…",
        "tracker_ai.studio.generate": "Generate Notice",
        "tracker_ai.studio.regenerate": "Regenerate",
        "tracker_ai.studio.refresh_back": "Refresh Back-Translation",
        "tracker_ai.studio.generating": "Drafting privacy objection notice…",
        "tracker_ai.studio.draft_pane": "Target Notice",
        "tracker_ai.studio.back_pane": "Back-Translation Verification",
        "tracker_ai.studio.subject_label": "Subject",
        "tracker_ai.studio.body_label": "Body",
        "tracker_ai.studio.back_loading": "Verifying meaning via back-translation…",
        "tracker_ai.studio.back_same_lang": "Draft language matches your UI language (%@); no separate back-translation needed.",
        "tracker_ai.studio.back_empty": "Generate a draft or click Refresh Back-Translation to inspect the meaning in your UI language.",
        "tracker_ai.studio.host_hits": "%lld blocked hits · %lld msgs",
        "tracker_ai.studio.badge.cached": "Cached",
        "tracker_ai.studio.badge.demo": "Demo Template",
        "tracker_ai.studio.badge.live": "Live AI",
        "tracker_ai.studio.badge.heuristic": "Local Template",
        "tracker_ai.studio.ai_off_banner": "Cloud AI is off — using verified offline legal template. Enable AI in Settings for custom LLM phrasing.",
        "tracker_ai.studio.empty_hosts_title": "No Tracker Hosts Available",
        "tracker_ai.studio.empty_hosts_body": "Blocked pixel hosts from your inbox will appear here so you can generate targeted privacy opt-out notices.",

        // Evidence Fact Guard & Footer Actions
        "tracker_ai.guard.verified": "Evidence Guard Verified · Host, Vendor & Hit Count Preserved",
        "tracker_ai.guard.warning_prefix": "Evidence Guard: %@",
        "tracker_ai.guard.missing_host": "missing host %@",
        "tracker_ai.guard.missing_vendor": "missing vendor %@",
        "tracker_ai.guard.missing_count": "missing hit count %lld",
        "tracker_ai.studio.copy_all": "Copy Subject & Body",
        "tracker_ai.studio.copied_all": "Copied",
        "tracker_ai.studio.open_compose": "Open in Compose",
        "tracker_ai.studio.toast_copied": "Copied privacy opt-out notice",
        "tracker_ai.studio.toast_compose_ready": "Opt-out notice loaded into Compose",
    ]

    public static let zhHansTable: [String: String] = [
        // Header & Drawer Triggers
        "tracker_ai.header.auditor_button": "AI 隐私审计",
        "tracker_ai.header.auditor_help": "运行双语 AI 追踪监控风险审计与策略建议",
        "tracker_ai.header.optout_button": "退订/异议工坊",
        "tracker_ai.header.optout_help": "起草跨语言 GDPR / CCPA / PIPL 反追踪异议函",
        "tracker_ai.row.quick_optout": "退订/异议",
        "tracker_ai.row.quick_optout_help": "针对该追踪域名一键起草隐私退订/异议函",

        // Drawer Chrome
        "tracker_ai.drawer.title": "AI 追踪监控取证审计",
        "tracker_ai.drawer.badge.cached": "已缓存",
        "tracker_ai.drawer.badge.demo": "演示审计",
        "tracker_ai.drawer.badge.live": "实时 AI",
        "tracker_ai.drawer.badge.heuristic": "本地启发式",
        "tracker_ai.drawer.bilingual_toggle": "中 / EN",
        "tracker_ai.drawer.bilingual_help": "切换中英双语对照摘要",
        "tracker_ai.drawer.analyze": "开始审计",
        "tracker_ai.drawer.refresh": "重新审计",
        "tracker_ai.drawer.copy_brief": "复制简报",
        "tracker_ai.drawer.collapse": "收起 AI 审计",
        "tracker_ai.drawer.loading": "正在审计追踪像素与行为画像向量…",
        "tracker_ai.drawer.empty": "点击「开始审计」以分析已拦截的追踪域名并生成治理建议。",
        "tracker_ai.drawer.no_hosts": "暂无可审计的已拦截追踪域名。",
        "tracker_ai.drawer.error_prefix": "实时 AI 暂不可用（%@）；已切换为本地取证启发式结果。",
        "tracker_ai.drawer.disabled_title": "云端 AI 未开启 — 已启用本地取证启发式审计",
        "tracker_ai.drawer.disabled_body": "确定性风险评分与离线异议函模板可在本地运行。在设置中开启 AI 可获得自适应跨语言起草。",
        "tracker_ai.drawer.open_settings": "前往设置 → AI",

        // Drawer Content Sections
        "tracker_ai.drawer.risk_score_label": "监控风险 %lld/100",
        "tracker_ai.drawer.bilingual_label": "双语对照摘要",
        "tracker_ai.drawer.vectors_heading": "识别出的行为画像向量",
        "tracker_ai.drawer.vector_hits": "%lld 次拦截",
        "tracker_ai.drawer.recommendations_heading": "一键域名策略建议",
        "tracker_ai.drawer.apply_all_blocks": "一键拦截全部高危 (%lld)",
        "tracker_ai.drawer.apply_policy": "设为%@",
        "tracker_ai.drawer.policy_applied": "已生效",
        "tracker_ai.drawer.draft_optout": "起草异议函",
        "tracker_ai.drawer.actions_heading": "优先治理动作",
        "tracker_ai.drawer.toast_copied": "已复制 AI 追踪监控审计简报",
        "tracker_ai.drawer.batch_applied": "已批量应用 %lld 条高危追踪域名拦截策略",
        "tracker_ai.drawer.batch_none": "推荐的高危拦截策略均已处于生效状态",

        // Frameworks
        "tracker_ai.framework.gdpr_art_21_objection": "GDPR 第21条异议",
        "tracker_ai.framework.gdpr_art_21_objection.desc": "依据欧盟 GDPR 第21(2)条正式反对直接营销与行为像素画像。",
        "tracker_ai.framework.ccpa_cpra_opt_out": "CCPA / CPRA 退出声明",
        "tracker_ai.framework.ccpa_cpra_opt_out.desc": "依据加州民法典 §1798.120 要求停止跨场景广告追踪与数据共享。",
        "tracker_ai.framework.pipl_consent_withdrawal": "PIPL 撤回同意",
        "tracker_ai.framework.pipl_consent_withdrawal.desc": "依据《个人信息保护法》第15/24条撤回自动化画像与已读追踪授权。",
        "tracker_ai.framework.polite_tracking_removal": "礼貌停用请求",
        "tracker_ai.framework.polite_tracking_removal.desc": "礼貌沟通发件方移除邮件打开追踪像素与点击遥测。",

        // Opt-Out Studio
        "tracker_ai.studio.title": "跨语言隐私异议与反追踪工坊",
        "tracker_ai.studio.subtitle": "生成具备法律依据的跨语言追踪异议函，支持实时回译核验与事实守卫校验",
        "tracker_ai.studio.close": "关闭",
        "tracker_ai.studio.host_label": "目标追踪域名",
        "tracker_ai.studio.framework_label": "合规框架",
        "tracker_ai.studio.language_label": "目标语言",
        "tracker_ai.studio.recipient_label": "隐私联系邮箱",
        "tracker_ai.studio.note_placeholder": "可选补充说明（如关联账户邮箱或仅保留纯文本通知）…",
        "tracker_ai.studio.generate": "生成异议函",
        "tracker_ai.studio.regenerate": "重新生成",
        "tracker_ai.studio.refresh_back": "刷新回译核验",
        "tracker_ai.studio.generating": "正在起草隐私异议通知…",
        "tracker_ai.studio.draft_pane": "目标语言异议函",
        "tracker_ai.studio.back_pane": "母语回译核验",
        "tracker_ai.studio.subject_label": "主题",
        "tracker_ai.studio.body_label": "正文",
        "tracker_ai.studio.back_loading": "正在执行回译核验…",
        "tracker_ai.studio.back_same_lang": "当前草稿语言与界面语言（%@）一致，无需额外回译。",
        "tracker_ai.studio.back_empty": "生成草稿或点击「刷新回译核验」以核对跨语言法律表述。",
        "tracker_ai.studio.host_hits": "拦截 %lld 次 · %lld 封邮件",
        "tracker_ai.studio.badge.cached": "已缓存",
        "tracker_ai.studio.badge.demo": "演示模板",
        "tracker_ai.studio.badge.live": "实时 AI",
        "tracker_ai.studio.badge.heuristic": "本地模板",
        "tracker_ai.studio.ai_off_banner": "云端 AI 未开启 — 正在使用经过校验的离线合规模板；开启 AI 可获取自适应润色。",
        "tracker_ai.studio.empty_hosts_title": "暂无可用追踪域名",
        "tracker_ai.studio.empty_hosts_body": "收件箱中拦截到的追踪像素域名将显示在此处，供您定向生成隐私异议函。",

        // Evidence Fact Guard & Footer Actions
        "tracker_ai.guard.verified": "事实守卫已校验 · 域名、厂商与拦截次数完整保留",
        "tracker_ai.guard.warning_prefix": "事实守卫提示：%@",
        "tracker_ai.guard.missing_host": "缺少域名 %@",
        "tracker_ai.guard.missing_vendor": "缺少厂商 %@",
        "tracker_ai.guard.missing_count": "缺少拦截次数 %lld",
        "tracker_ai.studio.copy_all": "复制主题与正文",
        "tracker_ai.studio.copied_all": "已复制",
        "tracker_ai.studio.open_compose": "在写信中打开",
        "tracker_ai.studio.toast_copied": "已复制隐私异议函主题与正文",
        "tracker_ai.studio.toast_compose_ready": "已将隐私异议函载入写信窗口",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en_US")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
