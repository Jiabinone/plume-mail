import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// AI Service Footprint Privacy Risk Auditor & Bilingual DSAR Studio.
public enum ServiceFootprintAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "footprint_ai.header.audit_button": "AI Risk Audit",
        "footprint_ai.header.audit_button_help": "Run or toggle AI privacy exposure audit across your registered services",
        "footprint_ai.row.dsar_button": "AI DSAR",
        "footprint_ai.row.dsar_help": "Draft a cross-language deletion, export, or migration legal request",

        "footprint_ai.risk.critical": "Critical Risk",
        "footprint_ai.risk.high": "High Risk",
        "footprint_ai.risk.moderate": "Moderate",
        "footprint_ai.risk.low": "Low Risk",

        "footprint_ai.jurisdiction.auto": "Auto Detect",
        "footprint_ai.jurisdiction.gdpr": "EU/UK GDPR",
        "footprint_ai.jurisdiction.ccpa": "California CCPA",
        "footprint_ai.jurisdiction.pipl": "China PIPL",
        "footprint_ai.jurisdiction.appi": "Japan APPI",
        "footprint_ai.jurisdiction.general": "Standard Privacy",

        "footprint_ai.jurisdiction.auto.citation": "Auto-selected statutory privacy framework",
        "footprint_ai.jurisdiction.gdpr.citation": "GDPR Art. 15 / 17 / 20 / 21",
        "footprint_ai.jurisdiction.ccpa.citation": "CCPA/CPRA §1798.105 / §1798.110",
        "footprint_ai.jurisdiction.pipl.citation": "PRC PIPL Art. 45 / 47",
        "footprint_ai.jurisdiction.appi.citation": "Japan APPI Art. 33 / 34 / 35",
        "footprint_ai.jurisdiction.general.citation": "Standard Account & Data Request",

        "footprint_ai.dsar_kind.erasure_deletion": "Account Erasure",
        "footprint_ai.dsar_kind.data_portability": "Data Export",
        "footprint_ai.dsar_kind.marketing_opt_out": "Opt-Out",
        "footprint_ai.dsar_kind.alias_migration": "Alias Migration",

        "footprint_ai.dsar_kind.erasure_deletion.desc": "Request full account closure and personal data erasure",
        "footprint_ai.dsar_kind.data_portability.desc": "Request machine-readable copy of stored personal data",
        "footprint_ai.dsar_kind.marketing_opt_out.desc": "Withdraw consent for marketing, profiling, and data sharing",
        "footprint_ai.dsar_kind.alias_migration.desc": "Request security verification and registered email update",

        "footprint_ai.filter.all": "All Risk Levels",
        "footprint_ai.filter.critical_high": "Critical / High (%lld)",

        "footprint_ai.card.title": "AI Privacy Risk Auditor",
        "footprint_ai.card.score_badge": "Exposure %lld/100",
        "footprint_ai.card.badge_live": "Live AI",
        "footprint_ai.card.badge_demo": "Demo",
        "footprint_ai.card.badge_cached": "Cached",
        "footprint_ai.card.badge_heuristic": "Local Heuristic",
        "footprint_ai.card.badge_ai_off": "AI Off",
        "footprint_ai.card.loading": "Auditing service exposure, alias concentration, and statutory jurisdictions…",
        "footprint_ai.card.refresh_help": "Re-run AI privacy risk audit",
        "footprint_ai.card.copy_markdown": "Copy Audit Brief",
        "footprint_ai.card.collapse_help": "Hide AI Risk Auditor",
        "footprint_ai.card.ai_off_title": "AI Risk Auditor is in local scoring mode",
        "footprint_ai.card.ai_off_desc": "Enable AI in Settings to prioritize dormant high-risk accounts and infer regional privacy laws.",
        "footprint_ai.card.open_settings": "AI Settings",
        "footprint_ai.card.retry": "Retry Audit",
        "footprint_ai.card.batch_button": "Apply AI Plan (%lld)",
        "footprint_ai.card.batch_title": "Confirm Status Updates",
        "footprint_ai.card.batch_desc": "Mark %lld service(s) as Close and %lld service(s) as Migrate. No external emails are sent automatically.",
        "footprint_ai.card.batch_confirm": "Confirm Apply",
        "footprint_ai.card.batch_cancel": "Cancel",

        "footprint_ai.feedback.audit_copied": "Copied AI Privacy Risk Audit brief (%lld services)",
        "footprint_ai.feedback.batch_applied": "Updated %lld service statuses from AI recommendations",
        "footprint_ai.feedback.dsar_copied": "Copied formal DSAR letter for %@",

        "footprint_ai.md.title": "Plume Mail AI Privacy Exposure Audit",
        "footprint_ai.md.score": "Overall Exposure Score: %lld / 100",
        "footprint_ai.md.brief": "Executive Brief",
        "footprint_ai.md.services": "Service Risk Assessments",

        "footprint_ai.dsar.title": "Bilingual DSAR & Deletion Studio",
        "footprint_ai.dsar.subtitle": "%@ · %@",
        "footprint_ai.dsar.close": "Done",
        "footprint_ai.dsar.jurisdiction_label": "Framework",
        "footprint_ai.dsar.language_label": "Vendor Language",
        "footprint_ai.dsar.alias_label": "Registered Email",
        "footprint_ai.dsar.recipient_label": "Recipient",
        "footprint_ai.dsar.recipient_placeholder": "privacy@domain.com",
        "footprint_ai.dsar.note_placeholder": "Optional extra context (e.g. account ID or order ref)…",
        "footprint_ai.dsar.generate": "Draft Letter",
        "footprint_ai.dsar.regenerate": "Regenerate",
        "footprint_ai.dsar.generating": "Drafting statutory request & verifying back-translation…",
        "footprint_ai.dsar.left_pane_title": "Formal Legal Letter (%@)",
        "footprint_ai.dsar.right_pane_title": "Back-Translation Verification (%@)",
        "footprint_ai.dsar.subject_label": "Subject",
        "footprint_ai.dsar.body_label": "Letter Body",
        "footprint_ai.dsar.fact_verified": "Identity Facts Verified (%@)",
        "footprint_ai.dsar.fact_missing": "Missing fact: %@",
        "footprint_ai.dsar.fact_insert": "Insert Missing",
        "footprint_ai.dsar.verify_back_translation": "Re-verify Back-Translation",
        "footprint_ai.dsar.verifying": "Verifying…",
        "footprint_ai.dsar.back_translation_unavailable": "Click Re-verify Back-Translation or enable AI in Settings to translate edits into your language.",
        "footprint_ai.dsar.ai_off_banner": "Live AI drafting is disabled — showing statutory template. Enable AI in Settings for tailored vendor letters.",
        "footprint_ai.dsar.footer_safety": "Review recipient & account facts before sending — Plume never sends legal requests automatically.",
        "footprint_ai.dsar.copy_letter": "Copy Formal Letter",
        "footprint_ai.dsar.open_compose": "Open in Compose",
        "footprint_ai.dsar.unknown_alias": "your-registered-email@example.com",
    ]

    public static let zhHansTable: [String: String] = [
        "footprint_ai.header.audit_button": "AI 风险审计",
        "footprint_ai.header.audit_button_help": "运行或展开 AI 服务暴露面与隐私风险审计",
        "footprint_ai.row.dsar_button": "AI 维权函",
        "footprint_ai.row.dsar_help": "起草跨语言注销删号、数据导出或别名换绑正式法务邮件",

        "footprint_ai.risk.critical": "极高风险",
        "footprint_ai.risk.high": "高风险",
        "footprint_ai.risk.moderate": "中等风险",
        "footprint_ai.risk.low": "低风险",

        "footprint_ai.jurisdiction.auto": "自动识别法域",
        "footprint_ai.jurisdiction.gdpr": "欧盟/英国 GDPR",
        "footprint_ai.jurisdiction.ccpa": "加州 CCPA",
        "footprint_ai.jurisdiction.pipl": "中国个人信息保护法",
        "footprint_ai.jurisdiction.appi": "日本 APPI",
        "footprint_ai.jurisdiction.general": "通用隐私合规",

        "footprint_ai.jurisdiction.auto.citation": "自动匹配适用隐私法规",
        "footprint_ai.jurisdiction.gdpr.citation": "GDPR 第 15 / 17 / 20 / 21 条",
        "footprint_ai.jurisdiction.ccpa.citation": "CCPA/CPRA §1798.105 / §1798.110",
        "footprint_ai.jurisdiction.pipl.citation": "《个人信息保护法》第 45 / 47 条",
        "footprint_ai.jurisdiction.appi.citation": "日本 APPI 第 33 / 34 / 35 条",
        "footprint_ai.jurisdiction.general.citation": "通用账号注销与数据合规请求",

        "footprint_ai.dsar_kind.erasure_deletion": "销号与删除",
        "footprint_ai.dsar_kind.data_portability": "数据导出",
        "footprint_ai.dsar_kind.marketing_opt_out": "撤回营销授权",
        "footprint_ai.dsar_kind.alias_migration": "邮箱换绑",

        "footprint_ai.dsar_kind.erasure_deletion.desc": "正式请求注销账号并彻底删除个人数据",
        "footprint_ai.dsar_kind.data_portability.desc": "依据法定访问权与可携权申请导出全部个人数据",
        "footprint_ai.dsar_kind.marketing_opt_out.desc": "撤回营销推送、画像分析及第三方数据共享同意",
        "footprint_ai.dsar_kind.alias_migration.desc": "向平台客服申请安全核验与注册邮箱换绑",

        "footprint_ai.filter.all": "全部风险等级",
        "footprint_ai.filter.critical_high": "极高 / 高风险（%lld）",

        "footprint_ai.card.title": "AI 隐私暴露与风险审计师",
        "footprint_ai.card.score_badge": "暴露指数 %lld/100",
        "footprint_ai.card.badge_live": "实时 AI",
        "footprint_ai.card.badge_demo": "演示",
        "footprint_ai.card.badge_cached": "已缓存",
        "footprint_ai.card.badge_heuristic": "本地评估",
        "footprint_ai.card.badge_ai_off": "AI 未开启",
        "footprint_ai.card.loading": "正在评估账号暴露面、别名复用度与适用隐私法域…",
        "footprint_ai.card.refresh_help": "重新运行 AI 隐私风险审计",
        "footprint_ai.card.copy_markdown": "复制审计简报",
        "footprint_ai.card.collapse_help": "收起 AI 风险审计卡片",
        "footprint_ai.card.ai_off_title": "当前使用本地风险启发式评分",
        "footprint_ai.card.ai_off_desc": "在设置中启用 AI，即可深度分析高危沉睡账号优先级并自动匹配国际隐私法域。",
        "footprint_ai.card.open_settings": "AI 设置",
        "footprint_ai.card.retry": "重试审计",
        "footprint_ai.card.batch_button": "应用 AI 建议（%lld）",
        "footprint_ai.card.batch_title": "确认批量状态标记",
        "footprint_ai.card.batch_desc": "将 %lld 个服务标记为「计划注销」，%lld 个服务标记为「待迁移」。此操作仅更新本地状态，不会自动发送邮件。",
        "footprint_ai.card.batch_confirm": "确认标记",
        "footprint_ai.card.batch_cancel": "取消",

        "footprint_ai.feedback.audit_copied": "已复制 AI 隐私风险审计简报（%lld 个服务）",
        "footprint_ai.feedback.batch_applied": "已按 AI 建议更新 %lld 个服务的处置状态",
        "footprint_ai.feedback.dsar_copied": "已复制发往 %@ 的正式法务请求函",

        "footprint_ai.md.title": "Plume Mail AI 隐私暴露面审计报告",
        "footprint_ai.md.score": "综合暴露风险指数：%lld / 100",
        "footprint_ai.md.brief": "总体风险简报",
        "footprint_ai.md.services": "分服务风险评估",

        "footprint_ai.dsar.title": "双语 DSAR 法务维权与销号函工作台",
        "footprint_ai.dsar.subtitle": "%@ · %@",
        "footprint_ai.dsar.close": "完成",
        "footprint_ai.dsar.jurisdiction_label": "适用法规",
        "footprint_ai.dsar.language_label": "对方语言",
        "footprint_ai.dsar.alias_label": "注册邮箱",
        "footprint_ai.dsar.recipient_label": "收件邮箱",
        "footprint_ai.dsar.recipient_placeholder": "privacy@domain.com",
        "footprint_ai.dsar.note_placeholder": "可选补充说明（如用户名、订单号或辅助核验信息）…",
        "footprint_ai.dsar.generate": "生成维权函",
        "footprint_ai.dsar.regenerate": "重新生成",
        "footprint_ai.dsar.generating": "正在起草正式法务请求函并执行回译校验…",
        "footprint_ai.dsar.left_pane_title": "外发正式法务函（%@）",
        "footprint_ai.dsar.right_pane_title": "母语回译核验（%@）",
        "footprint_ai.dsar.subject_label": "邮件主题",
        "footprint_ai.dsar.body_label": "正文内容",
        "footprint_ai.dsar.fact_verified": "身份要素已核验（%@）",
        "footprint_ai.dsar.fact_missing": "缺少关键要素：%@",
        "footprint_ai.dsar.fact_insert": "一键补全要素",
        "footprint_ai.dsar.verify_back_translation": "刷新回译校验",
        "footprint_ai.dsar.verifying": "回译中…",
        "footprint_ai.dsar.back_translation_unavailable": "点击「刷新回译校验」或在设置中启用 AI，即可将修改后的外发函实时回译为中文核对。",
        "footprint_ai.dsar.ai_off_banner": "实时 AI 尚未开启 — 当前展示本地法定模板。开启 AI 后可根据具体厂商与补充信息定制法务措辞。",
        "footprint_ai.dsar.footer_safety": "发送前请人工核对收件地址与注册邮箱 — Plume 绝不会自动外发法务邮件。",
        "footprint_ai.dsar.copy_letter": "复制正式法务函",
        "footprint_ai.dsar.open_compose": "在写信窗口中打开",
        "footprint_ai.dsar.unknown_alias": "your-registered-email@example.com",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        if let value = enTable[key] {
            return value
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        return String(format: string(key, localeCode: localeCode), locale: locale, arguments: arguments)
    }
}
