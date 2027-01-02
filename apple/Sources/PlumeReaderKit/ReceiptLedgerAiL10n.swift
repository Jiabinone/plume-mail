import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// the Receipt & Expense Ledger AI Multi-Currency Auditor & Bilingual Reimbursement Studio.
public enum ReceiptLedgerAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "receipt_ai.trigger.title": "AI Audit",
        "receipt_ai.trigger.help": "Run multi-currency AI receipt audit, category check, and bilingual reimbursement studio",

        "receipt_ai.drawer.title": "AI Multi-Currency Receipt Auditor",
        "receipt_ai.drawer.subtitle": "Detect duplicates, fix misclassified categories, and normalize foreign-language receipts.",
        "receipt_ai.drawer.badge_demo": "Demo",
        "receipt_ai.drawer.badge_cached": "Cached",
        "receipt_ai.drawer.badge_heuristic": "Local Check",
        "receipt_ai.drawer.readiness_label": "Readiness %lld/100",
        "receipt_ai.drawer.lang_label": "Reporting Language",
        "receipt_ai.drawer.run": "Run Audit",
        "receipt_ai.drawer.refresh": "Refresh",
        "receipt_ai.drawer.refresh.help": "Re-run AI multi-currency audit and bypass cached results",
        "receipt_ai.drawer.copy_memo": "Copy Memo",
        "receipt_ai.drawer.draft_reimbursement": "Draft Reimbursement",
        "receipt_ai.drawer.close": "Close",
        "receipt_ai.drawer.loading": "Auditing multi-currency receipts and tax readiness…",
        "receipt_ai.drawer.error_retry": "Retry Audit",
        "receipt_ai.drawer.no_items_title": "No receipts to audit",
        "receipt_ai.drawer.no_items_subtitle": "Adjust your period or category filter to include at least one receipt.",
        "receipt_ai.drawer.empty_title": "Ready to audit filtered receipts",
        "receipt_ai.drawer.empty_subtitle": "Check for duplicates, missing amounts, category fixes, and translated accounting line items.",
        "receipt_ai.drawer.ai_disabled_banner": "AI provider is off — showing deterministic local checks only. Enable AI for full bilingual translation and semantic audit.",
        "receipt_ai.drawer.open_ai_settings": "AI Settings…",

        "receipt_ai.drawer.anomalies_title": "Anomalies & Compliance Flags",
        "receipt_ai.drawer.no_anomalies": "No duplicate charges or missing-amount flags detected in the selected receipts.",
        "receipt_ai.drawer.suggestions_title": "AI Category Suggestions",
        "receipt_ai.drawer.apply_one": "Apply",
        "receipt_ai.drawer.apply_all": "Apply All (%lld)",
        "receipt_ai.drawer.items_title": "Bilingual Normalized Line Items",
        "receipt_ai.drawer.feedback.applied_one": "Updated category for %1$@ to %2$@.",
        "receipt_ai.drawer.feedback.applied_all": "Applied %lld AI category suggestions to ledger.",
        "receipt_ai.drawer.feedback.copied_memo": "Copied bilingual expense audit memo (%lld items) to clipboard.",

        "receipt_ai.severity.warning": "Warning",
        "receipt_ai.severity.attention": "Attention",
        "receipt_ai.severity.info": "Info",

        "receipt_ai.anomaly_kind.possible_duplicate": "Possible Duplicate",
        "receipt_ai.anomaly_kind.missing_amount": "Missing Amount",
        "receipt_ai.anomaly_kind.currency_mismatch": "Currency Check",
        "receipt_ai.anomaly_kind.tax_doc_check": "Tax / VAT Evidence",
        "receipt_ai.anomaly_kind.policy_note": "Policy Note",

        "receipt_ai.purpose.finance_reimbursement": "Finance / HR Claim",
        "receipt_ai.purpose.finance_reimbursement.desc": "Submit employee or founder expense report",
        "receipt_ai.purpose.client_pass_through": "Client Pass-Through",
        "receipt_ai.purpose.client_pass_through.desc": "Bill reimbursable project expenses to client",
        "receipt_ai.purpose.accountant_tax_pack": "Accountant Tax Pack",
        "receipt_ai.purpose.accountant_tax_pack.desc": "Quarterly bookkeeping & VAT summary",

        "receipt_ai.tone.formal": "Formal",
        "receipt_ai.tone.concise": "Concise",
        "receipt_ai.tone.friendly": "Friendly",

        "receipt_ai.studio.title": "Bilingual Reimbursement & Finance Memo Studio",
        "receipt_ai.studio.subtitle": "Draft recipient-language claim emails with native back-translation and multi-currency numeric verification.",
        "receipt_ai.studio.close": "Close",
        "receipt_ai.studio.context_count": "%lld receipts included",
        "receipt_ai.studio.purpose_section": "SUBMISSION TEMPLATE",
        "receipt_ai.studio.lang_section": "RECIPIENT LANGUAGE",
        "receipt_ai.studio.tone_section": "TONE",
        "receipt_ai.studio.recipient_email": "RECIPIENT EMAIL",
        "receipt_ai.studio.recipient_email_placeholder": "finance@company.com (optional)",
        "receipt_ai.studio.recipient_name": "RECIPIENT NAME",
        "receipt_ai.studio.recipient_name_placeholder": "Finance Team / Client Name",
        "receipt_ai.studio.project_code": "COST CENTER / PROJECT CODE",
        "receipt_ai.studio.project_code_placeholder": "e.g. CC-2026-Q1 / ACME-TRIP",
        "receipt_ai.studio.totals_recap": "INCLUDED MULTI-CURRENCY TOTALS",
        "receipt_ai.studio.generate": "Generate Bilingual Claim",
        "receipt_ai.studio.regenerate": "Regenerate Claim",
        "receipt_ai.studio.generating": "Drafting bilingual reimbursement email and verifying currency totals…",
        "receipt_ai.studio.retry": "Retry",
        "receipt_ai.studio.empty_hint": "Choose a template, recipient language, and tone to generate a bilingual reimbursement cover email.",
        "receipt_ai.studio.ai_disabled_notice": "AI provider is off — using local structured template. Enable AI for idiomatic translation.",

        "receipt_ai.studio.subject_label": "EMAIL SUBJECT",
        "receipt_ai.studio.body_label": "EMAIL BODY (%@)",
        "receipt_ai.studio.back_title": "Native Back-Translation Check (%@)",
        "receipt_ai.studio.back_refresh": "Refresh Check",
        "receipt_ai.studio.back_loading": "Generating native back-translation…",
        "receipt_ai.studio.back_empty": "Back-translation preview will appear here after generation.",
        "receipt_ai.studio.guard_title": "Multi-Currency Numeric Fidelity Guard",
        "receipt_ai.studio.guard_ok": "All %lld figures verified",
        "receipt_ai.studio.guard_missing": "%1$lld of %2$lld figures missing",
        "receipt_ai.studio.guard_count_label": "Receipt Count",
        "receipt_ai.studio.guard_total_label": "Total (%@)",

        "receipt_ai.studio.copy_email": "Copy Email",
        "receipt_ai.studio.copied_email": "Copied",
        "receipt_ai.studio.copy_memo": "Copy Bilingual Memo",
        "receipt_ai.studio.copied_memo": "Memo Copied",
        "receipt_ai.studio.open_compose": "Open in Compose",

        "receipt_ai.memo.heading": "# Bilingual Expense Audit & Reimbursement Memo",
        "receipt_ai.memo.summary_heading": "## Executive Summary & Tax Readiness",
        "receipt_ai.memo.readiness_line": "- **Audit Readiness:** %lld / 100",
        "receipt_ai.memo.totals_line": "- **Multi-Currency Totals (%1$lld included):** %2$@",
        "receipt_ai.memo.anomalies_heading": "## Flagged Anomalies & Checks",
        "receipt_ai.memo.items_heading": "## Itemized Normalized Receipts",
        "receipt_ai.memo.col_date": "Date",
        "receipt_ai.memo.col_vendor": "Vendor",
        "receipt_ai.memo.col_desc": "Normalized Description",
        "receipt_ai.memo.col_category": "Category",
        "receipt_ai.memo.col_amount": "Amount",
    ]

    public static let zhHansTable: [String: String] = [
        "receipt_ai.trigger.title": "AI 审计",
        "receipt_ai.trigger.help": "启动多币种票据 AI 审计、分类纠偏与双语报销函工作台",

        "receipt_ai.drawer.title": "AI 多币种票据审计官",
        "receipt_ai.drawer.subtitle": "自动排查重复扣款与缺失金额，纠正错分分类并规整外文票据摘要。",
        "receipt_ai.drawer.badge_demo": "演示",
        "receipt_ai.drawer.badge_cached": "已缓存",
        "receipt_ai.drawer.badge_heuristic": "本地核查",
        "receipt_ai.drawer.readiness_label": "就绪度 %lld/100",
        "receipt_ai.drawer.lang_label": "报告语言",
        "receipt_ai.drawer.run": "开始审计",
        "receipt_ai.drawer.refresh": "刷新",
        "receipt_ai.drawer.refresh.help": "忽略缓存重新执行 AI 多币种审计",
        "receipt_ai.drawer.copy_memo": "复制纪要",
        "receipt_ai.drawer.draft_reimbursement": "生成双语报销函",
        "receipt_ai.drawer.close": "收起",
        "receipt_ai.drawer.loading": "正在审计多币种票据与税务凭证就绪度…",
        "receipt_ai.drawer.error_retry": "重试审计",
        "receipt_ai.drawer.no_items_title": "暂无可审计票据",
        "receipt_ai.drawer.no_items_subtitle": "请调整时间周期或分类筛选条件，至少保留一条票据。",
        "receipt_ai.drawer.empty_title": "准备审计当前筛选票据",
        "receipt_ai.drawer.empty_subtitle": "排查疑似重复扣款、漏填金额、错分分类与外文商户翻译。",
        "receipt_ai.drawer.ai_disabled_banner": "AI 服务未开启 — 当前仅展示本地确定性规则核查。开启 AI 可获得完整双语翻译与语义审计。",
        "receipt_ai.drawer.open_ai_settings": "前往 AI 设置…",

        "receipt_ai.drawer.anomalies_title": "异常与合规提醒",
        "receipt_ai.drawer.no_anomalies": "当前已选票据未检测到疑似重复扣款或缺失金额异常。",
        "receipt_ai.drawer.suggestions_title": "AI 分类改判建议",
        "receipt_ai.drawer.apply_one": "应用",
        "receipt_ai.drawer.apply_all": "全部应用 (%lld)",
        "receipt_ai.drawer.items_title": "双语标准化票据明细",
        "receipt_ai.drawer.feedback.applied_one": "已将 %1$@ 的分类更新为「%2$@」。",
        "receipt_ai.drawer.feedback.applied_all": "已将 %lld 条 AI 分类建议应用到台账。",
        "receipt_ai.drawer.feedback.copied_memo": "已复制双语报销审计纪要（共 %lld 项）到剪贴板。",

        "receipt_ai.severity.warning": "高风险",
        "receipt_ai.severity.attention": "需关注",
        "receipt_ai.severity.info": "提示",

        "receipt_ai.anomaly_kind.possible_duplicate": "疑似重复扣款",
        "receipt_ai.anomaly_kind.missing_amount": "缺失金额",
        "receipt_ai.anomaly_kind.currency_mismatch": "币种核对",
        "receipt_ai.anomaly_kind.tax_doc_check": "税务/发票凭证",
        "receipt_ai.anomaly_kind.policy_note": "合规提示",

        "receipt_ai.purpose.finance_reimbursement": "财务/HR 报销",
        "receipt_ai.purpose.finance_reimbursement.desc": "提交团队或个人垫付报销单",
        "receipt_ai.purpose.client_pass_through": "客户代垫请款",
        "receipt_ai.purpose.client_pass_through.desc": "向客户实报实销项目差旅与工具费",
        "receipt_ai.purpose.accountant_tax_pack": "会计做账/税务包",
        "receipt_ai.purpose.accountant_tax_pack.desc": "季度记账与进项发票汇总说明",

        "receipt_ai.tone.formal": "正式严谨",
        "receipt_ai.tone.concise": "精简直接",
        "receipt_ai.tone.friendly": "温和协作",

        "receipt_ai.studio.title": "双语报销函与财务纪要工作台",
        "receipt_ai.studio.subtitle": "一键生成收件人语言报销函，附带母语回译核验与多币种数字保真校验。",
        "receipt_ai.studio.close": "关闭",
        "receipt_ai.studio.context_count": "已纳入 %lld 张票据",
        "receipt_ai.studio.purpose_section": "报销模板场景",
        "receipt_ai.studio.lang_section": "收件人语言",
        "receipt_ai.studio.tone_section": "沟通语气",
        "receipt_ai.studio.recipient_email": "收件人邮箱",
        "receipt_ai.studio.recipient_email_placeholder": "finance@company.com（可选）",
        "receipt_ai.studio.recipient_name": "收件人称呼",
        "receipt_ai.studio.recipient_name_placeholder": "财务部 / 客户联系人",
        "receipt_ai.studio.project_code": "成本中心 / 项目编号",
        "receipt_ai.studio.project_code_placeholder": "例如 CC-2026-Q1 / ACME-TRIP",
        "receipt_ai.studio.totals_recap": "已纳入多币种合计",
        "receipt_ai.studio.generate": "生成双语报销函",
        "receipt_ai.studio.regenerate": "重新生成",
        "receipt_ai.studio.generating": "正在生成双语报销函并校验多币种数字保真度…",
        "receipt_ai.studio.retry": "重试",
        "receipt_ai.studio.empty_hint": "选择报销模板、收件人语言与语气，即可生成含分币种明细的报销函。",
        "receipt_ai.studio.ai_disabled_notice": "AI 服务未开启 — 当前使用本地结构化模板；开启 AI 可获更地道双语润色。",

        "receipt_ai.studio.subject_label": "邮件主题",
        "receipt_ai.studio.body_label": "邮件正文（%@）",
        "receipt_ai.studio.back_title": "母语回译核验（%@）",
        "receipt_ai.studio.back_refresh": "刷新回译",
        "receipt_ai.studio.back_loading": "正在生成母语回译核验…",
        "receipt_ai.studio.back_empty": "生成报销函后将在此显示母语回译对照。",
        "receipt_ai.studio.guard_title": "多币种数字保真守卫",
        "receipt_ai.studio.guard_ok": "全部 %lld 项数字核验通过",
        "receipt_ai.studio.guard_missing": "%1$lld / %2$lld 项数字待补充",
        "receipt_ai.studio.guard_count_label": "票据数量",
        "receipt_ai.studio.guard_total_label": "合计（%@）",

        "receipt_ai.studio.copy_email": "复制邮件",
        "receipt_ai.studio.copied_email": "已复制",
        "receipt_ai.studio.copy_memo": "复制双语纪要",
        "receipt_ai.studio.copied_memo": "已复制纪要",
        "receipt_ai.studio.open_compose": "在写信窗口打开",

        "receipt_ai.memo.heading": "# 双语票据审计与报销汇总纪要",
        "receipt_ai.memo.summary_heading": "## 审计概览与税务就绪度",
        "receipt_ai.memo.readiness_line": "- **审计就绪评分：** %lld / 100",
        "receipt_ai.memo.totals_line": "- **多币种合计（已纳入 %1$lld 项）：** %2$@",
        "receipt_ai.memo.anomalies_heading": "## 异常与合规提示",
        "receipt_ai.memo.items_heading": "## 标准化票据明细",
        "receipt_ai.memo.col_date": "日期",
        "receipt_ai.memo.col_vendor": "商户",
        "receipt_ai.memo.col_desc": "标准化描述",
        "receipt_ai.memo.col_category": "分类",
        "receipt_ai.memo.col_amount": "金额",
    ]

    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
