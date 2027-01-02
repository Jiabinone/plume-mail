import Foundation
import PlumeModels

/// Symmetric English and Simplified Chinese localization table for the
/// Translation Memory, Cache Audit & Auto-Translation Policy Hub.
public enum TranslationMemoryAiL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        let lower = localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    public static func kindLabel(_ kind: String, localeCode: String) -> String {
        switch kind {
        case "reader": string("kind.reader", localeCode: localeCode)
        case "stream": string("kind.stream", localeCode: localeCode)
        case "list_row": string("kind.list_row", localeCode: localeCode)
        default: string("kind.all", localeCode: localeCode)
        }
    }

    public static func languageLabel(_ code: String, localeCode: String) -> String {
        let norm = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if norm.isEmpty || norm == "unknown" {
            return string("lang.unknown", localeCode: localeCode)
        }
        if norm == "all" {
            return string("filter.all_languages", localeCode: localeCode)
        }
        let target = TranslationTargetLanguage.from(code: norm)
        let lower = norm.lowercased()
        if lower.hasPrefix("zh") || lower.hasPrefix("en") || lower.hasPrefix("ja")
            || lower.hasPrefix("ko") || lower.hasPrefix("fr") || lower.hasPrefix("de")
            || lower.hasPrefix("es")
        {
            return target.nativeName
        }
        return norm.uppercased()
    }

    public static func actionLabel(_ action: TranslationPolicyAction, localeCode: String) -> String {
        switch action {
        case .autoTranslate: string("policy.action.auto", localeCode: localeCode)
        case .neverTranslate: string("policy.action.never", localeCode: localeCode)
        }
    }

    public static func toneLabel(_ tone: TranslationPolicyTone, localeCode: String) -> String {
        string("policy.tone.\(tone.rawValue)", localeCode: localeCode)
    }

    public static func scopeLabel(_ scope: TranslationPolicyMatchScope, localeCode: String) -> String {
        string("policy.scope.\(scope.rawValue)", localeCode: localeCode)
    }

    public static func displayModeLabel(_ mode: String, localeCode: String) -> String {
        switch mode.lowercased() {
        case "bilingual": string("policy.mode.bilingual", localeCode: localeCode)
        case "translated": string("policy.mode.translated", localeCode: localeCode)
        case "original": string("policy.mode.original", localeCode: localeCode)
        default: mode
        }
    }

    public static func severityLabel(_ severity: TranslationDriftSeverity, localeCode: String) -> String {
        string("audit.severity.\(severity.rawValue)", localeCode: localeCode)
    }

    public static func formatRelativeTime(timestamp: Int64, localeCode: String, now: Int64 = Int64(Date().timeIntervalSince1970)) -> String {
        let delta = max(0, now - timestamp)
        if delta < 60 {
            return string("time.just_now", localeCode: localeCode)
        } else if delta < 3_600 {
            return format("time.minutes_ago", localeCode: localeCode, Int64(delta / 60))
        } else if delta < 86_400 {
            return format("time.hours_ago", localeCode: localeCode, Int64(delta / 3_600))
        } else {
            return format("time.days_ago", localeCode: localeCode, Int64(delta / 86_400))
        }
    }

    public static let enTable: [String: String] = [
        // Settings Card
        "card.title": "Translation Memory & Auto-Translate Policy Hub",
        "card.footer": "Inspect cached bilingual translations in SQLite, compile natural-language domain rules with AI, and audit terminology drift against your glossary.",
        "card.badge.demo": "Demo Sample",
        "card.badge.languages": "%1$lld languages",
        "card.kpi.entries": "Cached Entries",
        "card.kpi.entries_sub": "%1$lld reader · %2$lld stream · %3$lld list",
        "card.kpi.footprint": "Cache Footprint",
        "card.kpi.footprint_sub": "%1$lld target languages",
        "card.kpi.policies": "Active Policies",
        "card.kpi.policies_sub": "%1$lld domain · %2$lld sender",
        "card.action.open_hub": "Open Translation Memory & Policy Hub",
        "card.action.open_audit": "Audit Drift",
        "card.action.refresh": "Refresh Translation Memory",

        // Studio Sheet Chrome
        "hub.title": "Translation Memory & Policy Hub",
        "hub.subtitle": "Multilingual cache inspection, AI natural-language policies, and glossary drift audit",
        "hub.tab.memory": "Memory",
        "hub.tab.policies": "Policies",
        "hub.tab.audit": "Consistency Audit",
        "hub.done": "Done",
        "hub.demo_banner": "Displaying --demo multilingual translation memory samples. Deletions and policy edits stay isolated from real data.",

        // Kind & Filter Labels
        "kind.all": "All",
        "kind.reader": "Reader",
        "kind.stream": "Stream",
        "kind.list_row": "List Row",
        "lang.unknown": "Unknown",
        "filter.all_languages": "All Languages",
        "filter.search_placeholder": "Search cache key, subject, or translated text…",

        // Memory Tab
        "memory.stats_summary": "%1$lld entries · %2$@ · %3$lld languages",
        "memory.purge_menu": "Purge",
        "memory.purge_7d": "Older than 7 days",
        "memory.purge_30d": "Older than 30 days",
        "memory.purge_current_lang": "Current language filter",
        "memory.purge_all": "Clear all translation cache",
        "memory.export_menu": "Export",
        "memory.export.copy_tsv": "Copy as TSV",
        "memory.export.copy_json": "Copy as JSON",
        "memory.export.save_tsv": "Save TSV File…",
        "memory.export.save_json": "Save JSON File…",
        "memory.entry.expand": "Inspect",
        "memory.entry.collapse": "Hide",
        "memory.entry.delete": "Delete cache entry",
        "memory.entry.no_subject": "(No translated subject)",
        "memory.entry.cache_key": "Cache Key",
        "memory.empty.title": "No cached translations",
        "memory.empty.subtitle": "Translate an email in the reader or inbox list to populate local SQLite translation memory.",
        "memory.empty.filtered": "No cached entries match your active search or filters.",
        "memory.status.deleted": "Deleted %1$lld cache entry (%2$@ freed)",
        "memory.status.purged": "Purged %1$lld cache entries (%2$@ freed)",
        "memory.status.nothing_purged": "No cache entries matched the purge criteria",
        "memory.status.copied_tsv": "Copied %1$lld entries as TSV",
        "memory.status.copied_json": "Copied %1$lld entries as JSON",
        "memory.status.saved_file": "Exported %1$lld entries to %2$@",

        // Policies Tab
        "policy.compiler.title": "AI Natural-Language Policy Compiler",
        "policy.compiler.subtitle": "Describe domain or sender rules in plain language; AI compiles them into structured translation policies.",
        "policy.compiler.placeholder": "e.g., Auto bilingual-translate Japanese and German partners into formal Chinese; never translate @plume.dev",
        "policy.compiler.compile": "Compile Policy",
        "policy.compiler.compiling": "Compiling…",
        "policy.compiler.example_1": "JP & DE partners → formal Chinese bilingual; never @plume.dev",
        "policy.compiler.example_2": "French design studios → concise Chinese; internal @acme.io never translate",
        "policy.compiler.preview_title": "Compiled Policy Preview",
        "policy.compiler.apply_selected": "Apply %1$lld Rules",
        "policy.compiler.discard": "Discard",
        "policy.compiler.badge_live": "Responses API",
        "policy.compiler.badge_demo": "Demo Parser",
        "policy.compiler.badge_replace": "Updates existing",
        "policy.compiler.applied": "Applied %1$lld translation policy rule(s)",
        "policy.manual.title": "Add Domain or Sender Policy",
        "policy.manual.pattern_placeholder": "Domain (e.g. *.co.jp) or sender email",
        "policy.manual.add": "Add Rule",
        "policy.rules.title": "Domain & Rule Matrix (%1$lld)",
        "policy.rules.empty": "No custom domain translation rules yet. Compile one with AI or add a pattern above.",
        "policy.overrides.title": "Daemon Sender Overrides (%1$lld)",
        "policy.overrides.empty": "No per-sender translation overrides saved in SQLite yet.",
        "policy.overrides.remove": "Remove sender override",
        "policy.overrides.removed": "Removed sender override for %1$@",
        "policy.scope.domain": "Domain",
        "policy.scope.sender": "Sender",
        "policy.action.auto": "Auto Translate",
        "policy.action.never": "Never Translate",
        "policy.tone.natural": "Natural",
        "policy.tone.business_formal": "Formal Business",
        "policy.tone.concise": "Concise",
        "policy.tone.technical": "Technical",
        "policy.mode.bilingual": "Bilingual",
        "policy.mode.translated": "Translated",
        "policy.mode.original": "Original",

        // Audit Tab / Drawer
        "audit.title": "AI Terminology Consistency & Drift Auditor",
        "audit.subtitle": "Scan cached translations against your glossary to spot conflicting translations and invalidate stale cache.",
        "audit.run": "Run Consistency Audit",
        "audit.rerun": "Re-run Audit",
        "audit.running": "Auditing cache memory…",
        "audit.glossary_count": "Glossary: %1$lld active terms",
        "audit.score_label": "Consistency Score",
        "audit.scanned_badge": "Scanned %1$lld entries",
        "audit.badge.live": "AI Audited",
        "audit.badge.demo": "Demo Audit",
        "audit.drift.section": "Detected Terminology Drift (%1$lld)",
        "audit.drift.variants": "Conflicting variants:",
        "audit.drift.recommended": "Recommended standard:",
        "audit.drift.affected_keys": "Affects %1$lld cached entry(s)",
        "audit.drift.lock_and_invalidate": "Lock Term & Clear Stale Cache",
        "audit.drift.locked": "Locked & Cleared",
        "audit.drift.status_locked": "Locked \"%1$@\" in glossary and invalidated %2$lld cached entry(s)",
        "audit.candidates.section": "Suggested Glossary Additions (%1$lld)",
        "audit.candidates.occurrences": "%1$lld× seen",
        "audit.candidates.add": "Add to Glossary",
        "audit.candidates.added": "In Glossary",
        "audit.candidates.status_added": "Added \"%1$@\" to Translation Glossary",
        "audit.empty.idle_title": "Ready to audit translation consistency",
        "audit.empty.idle_subtitle": "Click \"Run Consistency Audit\" to detect conflicting terminology across cached emails and lock canonical terms.",
        "audit.empty.clean_title": "Terminology is consistent",
        "audit.empty.clean_subtitle": "No conflicting term translations were detected across the scanned memory entries.",
        "audit.severity.high": "High Drift",
        "audit.severity.medium": "Medium",
        "audit.severity.low": "Minor",
        "audit.error.ai_disabled": "Enable AI Assistant in Settings -> AI to run live audits, or test in --demo mode.",
        "policy.error.ai_disabled": "Enable AI Assistant in Settings -> AI to compile policies with AI, or test in --demo mode.",

        // Relative Time
        "time.just_now": "just now",
        "time.minutes_ago": "%1$lldm ago",
        "time.hours_ago": "%1$lldh ago",
        "time.days_ago": "%1$lldd ago",
    ]

    public static let zhHansTable: [String: String] = [
        // Settings Card
        "card.title": "翻译记忆库与自动翻译策略中心",
        "card.footer": "查看 SQLite 已缓存的双语翻译记忆、用自然语言由 AI 编译域名策略，并审计历史译文与术语词库的漂移冲突。",
        "card.badge.demo": "演示样本",
        "card.badge.languages": "%1$lld 种语种",
        "card.kpi.entries": "已缓存记忆",
        "card.kpi.entries_sub": "阅读 %1$lld · 流式 %2$lld · 列表 %3$lld",
        "card.kpi.footprint": "本地占用体积",
        "card.kpi.footprint_sub": "覆盖 %1$lld 种目标语种",
        "card.kpi.policies": "活跃翻译策略",
        "card.kpi.policies_sub": "域名 %1$lld · 发件人 %2$lld",
        "card.action.open_hub": "打开翻译记忆与策略中心",
        "card.action.open_audit": "术语漂移审计",
        "card.action.refresh": "刷新翻译记忆统计",

        // Studio Sheet Chrome
        "hub.title": "翻译记忆与策略中心",
        "hub.subtitle": "多语种缓存审计、AI 自然语言策略编译与术语一致性闭环",
        "hub.tab.memory": "翻译记忆库",
        "hub.tab.policies": "自动翻译策略",
        "hub.tab.audit": "AI 术语审计",
        "hub.done": "完成",
        "hub.demo_banner": "当前展示 --demo 多语种翻译记忆演示样本；删除缓存与策略修改均隔离运行，不影响真实偏好。",

        // Kind & Filter Labels
        "kind.all": "全部",
        "kind.reader": "阅读器",
        "kind.stream": "流式翻译",
        "kind.list_row": "列表行",
        "lang.unknown": "未标注",
        "filter.all_languages": "全部语种",
        "filter.search_placeholder": "搜索缓存键、主题或译文片段…",

        // Memory Tab
        "memory.stats_summary": "共 %1$lld 条 · 占用 %2$@ · %3$lld 种语种",
        "memory.purge_menu": "精细清理",
        "memory.purge_7d": "清理 7 天前缓存",
        "memory.purge_30d": "清理 30 天前缓存",
        "memory.purge_current_lang": "清理当前筛选语种",
        "memory.purge_all": "清空全部翻译缓存",
        "memory.export_menu": "导出记忆",
        "memory.export.copy_tsv": "复制为 TSV",
        "memory.export.copy_json": "复制为 JSON",
        "memory.export.save_tsv": "导出 TSV 文件…",
        "memory.export.save_json": "导出 JSON 文件…",
        "memory.entry.expand": "展开",
        "memory.entry.collapse": "收起",
        "memory.entry.delete": "删除该条缓存",
        "memory.entry.no_subject": "（无翻译主题）",
        "memory.entry.cache_key": "缓存键",
        "memory.empty.title": "暂无翻译缓存记忆",
        "memory.empty.subtitle": "在阅读器或收件箱列表执行一次翻译后，本地 SQLite 翻译记忆将自动汇总于此。",
        "memory.empty.filtered": "当前搜索词或筛选条件下没有匹配的翻译记忆。",
        "memory.status.deleted": "已删除 %1$lld 条缓存（释放 %2$@）",
        "memory.status.purged": "已清理 %1$lld 条翻译缓存（释放 %2$@）",
        "memory.status.nothing_purged": "没有符合当前清理条件的翻译缓存",
        "memory.status.copied_tsv": "已复制 %1$lld 条记忆为 TSV",
        "memory.status.copied_json": "已复制 %1$lld 条记忆为 JSON",
        "memory.status.saved_file": "已导出 %1$lld 条记忆至 %2$@",

        // Policies Tab
        "policy.compiler.title": "AI 自然语言策略编译器",
        "policy.compiler.subtitle": "用自然语言描述翻译偏好，AI 自动编译为结构化域名/发件人规则供预览应用。",
        "policy.compiler.placeholder": "例如：日本和德国合作方的邮件自动双语翻译成中文且偏正式商务，内部 @plume.dev 域名永远不自动翻译",
        "policy.compiler.compile": "AI 编译策略",
        "policy.compiler.compiling": "正在编译…",
        "policy.compiler.example_1": "日本和德国合作方邮件自动双语译为正式中文；内部 @plume.dev 永不翻译",
        "policy.compiler.example_2": "法国设计工作室邮件精简译成中文；内部 @acme.io 域名保持原文",
        "policy.compiler.preview_title": "编译规则预览",
        "policy.compiler.apply_selected": "应用 %1$lld 条规则",
        "policy.compiler.discard": "放弃",
        "policy.compiler.badge_live": "Responses API",
        "policy.compiler.badge_demo": "演示解析器",
        "policy.compiler.badge_replace": "覆盖已有规则",
        "policy.compiler.applied": "已应用 %1$lld 条自动翻译策略",
        "policy.manual.title": "手动新增域名或发件人策略",
        "policy.manual.pattern_placeholder": "输入域名（如 *.co.jp）或发件人邮箱",
        "policy.manual.add": "添加规则",
        "policy.rules.title": "域名与规则矩阵（%1$lld）",
        "policy.rules.empty": "暂未配置域名级自动翻译规则，可通过上方 AI 自然语言编译或手动添加。",
        "policy.overrides.title": "发件人级偏好覆盖（%1$lld）",
        "policy.overrides.empty": "SQLite 中暂无发件人级翻译偏好覆盖。",
        "policy.overrides.remove": "移除该发件人覆盖",
        "policy.overrides.removed": "已移除 %1$@ 的发件人翻译覆盖",
        "policy.scope.domain": "域名",
        "policy.scope.sender": "发件人",
        "policy.action.auto": "自动翻译",
        "policy.action.never": "永不翻译",
        "policy.tone.natural": "自然流畅",
        "policy.tone.business_formal": "正式商务",
        "policy.tone.concise": "精炼直达",
        "policy.tone.technical": "专业技术",
        "policy.mode.bilingual": "双语对照",
        "policy.mode.translated": "仅看译文",
        "policy.mode.original": "保持原文",

        // Audit Tab / Drawer
        "audit.title": "AI 术语一致性与翻译漂移审计器",
        "audit.subtitle": "交叉扫描历史翻译记忆与术语词库，识别同一专有名词的多译法漂移并一键失效旧缓存。",
        "audit.run": "开始术语一致性审计",
        "audit.rerun": "重新审计",
        "audit.running": "正在扫描翻译记忆…",
        "audit.glossary_count": "术语库：%1$lld 条已启用",
        "audit.score_label": "一致性健康分",
        "audit.scanned_badge": "已扫描 %1$lld 条记忆",
        "audit.badge.live": "AI 实时审计",
        "audit.badge.demo": "演示审计",
        "audit.drift.section": "发现的术语漂移（%1$lld）",
        "audit.drift.variants": "冲突译法：",
        "audit.drift.recommended": "建议标准译法：",
        "audit.drift.affected_keys": "涉及 %1$lld 条历史缓存",
        "audit.drift.lock_and_invalidate": "锁定术语并清除漂移缓存",
        "audit.drift.locked": "已锁定并清除",
        "audit.drift.status_locked": "已将「%1$@」锁定至术语库并清除 %2$lld 条漂移缓存",
        "audit.candidates.section": "建议收录的新术语（%1$lld）",
        "audit.candidates.occurrences": "出现 %1$lld 次",
        "audit.candidates.add": "加入术语库",
        "audit.candidates.added": "已收录",
        "audit.candidates.status_added": "已将「%1$@」加入翻译术语库",
        "audit.empty.idle_title": "准备开始翻译一致性审计",
        "audit.empty.idle_subtitle": "点击「开始术语一致性审计」，扫描缓存译文中的专有名词漂移并一键固化至术语库。",
        "audit.empty.clean_title": "术语译法高度一致",
        "audit.empty.clean_subtitle": "在已扫描的翻译记忆中未发现明显的专有名词译法冲突。",
        "audit.severity.high": "高风险漂移",
        "audit.severity.medium": "中等漂移",
        "audit.severity.low": "轻微差异",
        "audit.error.ai_disabled": "请在「设置 -> AI」启用 AI 助手以执行实时审计，或在 --demo 模式下体验。",
        "policy.error.ai_disabled": "请在「设置 -> AI」启用 AI 助手以使用自然语言编译，或在 --demo 模式下体验。",

        // Relative Time
        "time.just_now": "刚刚",
        "time.minutes_ago": "%1$lld 分钟前",
        "time.hours_ago": "%1$lld 小时前",
        "time.days_ago": "%1$lld 天前",
    ]
}
