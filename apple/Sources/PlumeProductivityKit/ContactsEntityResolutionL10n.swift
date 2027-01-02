import Foundation

/// 100% key-symmetric English and Simplified Chinese localization table
/// for Contacts AI Cross-Language Entity Resolution, Transliteration Deduplication & Safe Merge Studio.
public enum ContactsEntityResolutionL10n: Sendable {
    public static let en: [String: String] = [
        // Header button trigger
        "cer.trigger.button": "Dedup AI",
        "cer.trigger.help": "Cross-Language Entity Resolution, Transliteration Deduplication & Safe Merge Studio",

        // Studio header & toolbar
        "cer.studio.title": "Cross-Language Contact Dedup & Safe Merge Studio",
        "cer.studio.subtitle": "CJK/Latin transliteration matching, +alias folding & homonym trap protection",
        "cer.studio.close": "Done",
        "cer.studio.reaudit": "AI Re-Audit",
        "cer.studio.reauditing": "Auditing...",
        "cer.studio.language_label": "Explanation",

        // Status & privacy banners
        "cer.banner.demo": "Demo Mode: showing representative CJK/Latin transliteration, umlaut +alias, and homonym trap clusters.",
        "cer.banner.local_only": "Local-Only Privacy Guard active: cloud AI calls are skipped; using deterministic Foundation transliteration & safety rules.",
        "cer.banner.ai_disabled": "AI Assistant is disabled: using deterministic cross-script matching & safe merge rules.",
        "cer.banner.ai_live": "Audited via AI (%@) · %lld ms",
        "cer.banner.ai_local": "Audited locally via deterministic cross-script engine",

        // Metrics strip
        "cer.metric.total": "Candidate Clusters",
        "cer.metric.safe": "Safe to Merge",
        "cer.metric.check": "Needs Check",
        "cer.metric.homonym": "Homonym Traps",
        "cer.metric.merged": "Merged Session",

        // Verdict filter pills
        "cer.filter.all": "All (%lld)",
        "cer.filter.safe": "Safe to Merge (%lld)",
        "cer.filter.check": "Needs Check (%lld)",
        "cer.filter.homonym": "Homonym Warning (%lld)",

        // Verdicts
        "cer.verdict.confirmed_same_person": "Safe to Merge",
        "cer.verdict.likely_alias_or_move": "Needs Check",
        "cer.verdict.distinct_homonym": "Homonym Trap",

        // Signals
        "cer.signal.transliteration_match": "Transliteration",
        "cer.signal.plus_alias_variant": "+Alias",
        "cer.signal.diacritic_or_order_flip": "Diacritic / Order",
        "cer.signal.domain_sibling_overlap": "Sibling Domain",
        "cer.signal.homonym_risk": "Homonym Risk",

        // Cluster card
        "cer.card.demo_badge": "Demo Sample",
        "cer.card.confidence": "%lld%% confidence",
        "cer.card.vip_badge": "VIP",
        "cer.card.pinned_badge": "Pinned",
        "cer.card.interactions": "%lld emails",
        "cer.card.canonical_label": "Canonical Display Name",
        "cer.card.primary_label": "Primary Email",
        "cer.card.aliases_preserved": "Aliases consolidated: %@",
        "cer.card.vip_inherit_note": "VIP status will be inherited by primary email",
        "cer.card.homonym_warning_box": "Homonym Safety Guard: merging is blocked by default to prevent collapsing two different people.",
        "cer.card.verification_preview": "Verification Draft Preview",

        // Actions
        "cer.action.merge_safely": "Merge Safely",
        "cer.action.mark_distinct": "Mark Distinct",
        "cer.action.draft_check_email": "Draft Check Email",
        "cer.action.copy_check_note": "Copy Check Note",
        "cer.action.undo_merge": "Undo Last Merge",

        // Undo banner
        "cer.undo.banner_title": "Merged into %@ (%@)",
        "cer.undo.banner_subtitle": "%lld duplicate record(s) consolidated safely. You can revert this merge anytime.",

        // Empty states & feedback
        "cer.empty.title": "No Duplicate Clusters Found",
        "cer.empty.subtitle": "All contacts in your directory appear cleanly separated across scripts and domains.",
        "cer.empty.filtered_title": "No Clusters in This Filter",
        "cer.empty.filtered_subtitle": "Switch to another verdict filter above to review remaining clusters.",
        "cer.feedback.merged": "Merged %lld record(s) into %@.",
        "cer.feedback.undone": "Restored %@ and %lld prior contact record(s).",
        "cer.feedback.marked_distinct": "Marked %@ as distinct people — excluded from future scans.",
        "cer.feedback.copied_note": "Verification note copied to clipboard.",
        "cer.feedback.opened_compose": "Opened verification check email in Compose.",
        "cer.error.ai_failed": "AI audit fallback active: %@",
    ]

    public static let zhHans: [String: String] = [
        // Header button trigger
        "cer.trigger.button": "AI 消歧去重",
        "cer.trigger.help": "打开通讯录跨语种实体消歧、音译去重与安全合并 AI 工作室",

        // Studio header & toolbar
        "cer.studio.title": "通讯录跨语种消歧与安全合并工作室",
        "cer.studio.subtitle": "中日韩/拉丁音译匹配、+别名折叠与同名同姓误合防线",
        "cer.studio.close": "完成",
        "cer.studio.reaudit": "AI 复核",
        "cer.studio.reauditing": "复核中...",
        "cer.studio.language_label": "说明语言",

        // Status & privacy banners
        "cer.banner.demo": "演示模式：展示中英拼音、日文罗马音、德语变音/+别名，以及同名误合陷阱示例簇。",
        "cer.banner.local_only": "已启用仅本机隐私保护：跳过云端 AI 请求，使用本机音译引擎与安全规则研判。",
        "cer.banner.ai_disabled": "AI 助手未开启：当前使用本机跨语种音译引擎与安全合并规则。",
        "cer.banner.ai_live": "已完成 AI 复核（%@）· %lld ms",
        "cer.banner.ai_local": "已通过本机跨语种确定性引擎完成核验",

        // Metrics strip
        "cer.metric.total": "候选重复簇",
        "cer.metric.safe": "可安全合并",
        "cer.metric.check": "需发信确认",
        "cer.metric.homonym": "同名陷阱拦截",
        "cer.metric.merged": "本次已合并",

        // Verdict filter pills
        "cer.filter.all": "全部 (%lld)",
        "cer.filter.safe": "安全合并 (%lld)",
        "cer.filter.check": "需确认 (%lld)",
        "cer.filter.homonym": "同名预警 (%lld)",

        // Verdicts
        "cer.verdict.confirmed_same_person": "确认同一人",
        "cer.verdict.likely_alias_or_move": "疑似换域/别名",
        "cer.verdict.distinct_homonym": "同名不同人陷阱",

        // Signals
        "cer.signal.transliteration_match": "跨语种音译",
        "cer.signal.plus_alias_variant": "+别名变体",
        "cer.signal.diacritic_or_order_flip": "变音/姓名序",
        "cer.signal.domain_sibling_overlap": "关联企业域",
        "cer.signal.homonym_risk": "同名风险",

        // Cluster card
        "cer.card.demo_badge": "演示样本",
        "cer.card.confidence": "置信度 %lld%%",
        "cer.card.vip_badge": "VIP",
        "cer.card.pinned_badge": "已置顶",
        "cer.card.interactions": "%lld 封往来",
        "cer.card.canonical_label": "合并后标准姓名",
        "cer.card.primary_label": "主保留邮箱",
        "cer.card.aliases_preserved": "将折叠关联邮箱：%@",
        "cer.card.vip_inherit_note": "主邮箱将自动继承 VIP 身份",
        "cer.card.homonym_warning_box": "同名误合防线：默认禁止直接合并，防止把两位不同部门或机构的人误并为一。",
        "cer.card.verification_preview": "双语确认信预览",

        // Actions
        "cer.action.merge_safely": "安全合并",
        "cer.action.mark_distinct": "标记为不同人",
        "cer.action.draft_check_email": "起草确认邮件",
        "cer.action.copy_check_note": "复制确认话术",
        "cer.action.undo_merge": "撤销上次合并",

        // Undo banner
        "cer.undo.banner_title": "已安全合并至 %@（%@）",
        "cer.undo.banner_subtitle": "已折叠 %lld 条重复记录，随时可点击撤销还原合并前状态。",

        // Empty states & feedback
        "cer.empty.title": "未发现跨语种重复联系人",
        "cer.empty.subtitle": "当前通讯录各语种姓名与域名实体边界清晰，无需合并处理。",
        "cer.empty.filtered_title": "当前筛选条件下无候选簇",
        "cer.empty.filtered_subtitle": "可切换上方其他研判状态标签继续核对。",
        "cer.feedback.merged": "已将 %lld 条记录安全合并至 %@。",
        "cer.feedback.undone": "已撤销合并，还原 %@ 及 %lld 条原联系人记录。",
        "cer.feedback.marked_distinct": "已将 %@ 标记为不同人，后续扫描将自动跳过。",
        "cer.feedback.copied_note": "已复制双语确认话术到剪贴板。",
        "cer.feedback.opened_compose": "已在写信窗口打开邮箱确认邮件草稿。",
        "cer.error.ai_failed": "AI 复核已回退本机研判：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHans[key] {
            return value
        }
        return en[key] ?? zhHans[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
