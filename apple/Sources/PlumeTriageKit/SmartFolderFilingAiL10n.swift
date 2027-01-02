import Foundation

/// Symmetric English and Simplified Chinese localization dictionary for
/// AI Smart Folder Filing & Cross-Language Taxonomy Advisor Studio.
public enum SmartFolderFilingAiL10n: Sendable {
    public static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let table = resolvedLocaleCode(from: localeCode) == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    public static let enTable: [String: String] = [
        // Toolbar Trigger
        "folder_ai.button.help": "AI Smart Folder Filing & Cross-Language Advisor",
        "folder_ai.button.accessibility": "Open AI Smart Folder Filing Advisor Studio",

        // Modes
        "folder_ai.mode.current_message": "Current Message",
        "folder_ai.mode.inbox_batch": "Inbox Batch Filing",

        // Sources
        "folder_ai.source.live_ai": "Live AI",
        "folder_ai.source.local_fallback": "Local Matcher",
        "folder_ai.source.demo": "Demo",

        // Header & Controls
        "folder_ai.studio.title": "AI Smart Folder Filing Advisor",
        "folder_ai.studio.subtitle": "Cross-language folder routing, missing taxonomy gaps & one-click filing rules",
        "folder_ai.studio.refresh": "Re-analyze",
        "folder_ai.studio.close": "Done",
        "folder_ai.studio.source_lang": "Detected: %@",
        "folder_ai.studio.folders_pool": "%lld target folders",
        "folder_ai.studio.latency_ms": "%lld ms",
        "folder_ai.studio.bilingual_toggle": "Show Both EN / 中文",
        "folder_ai.studio.loading": "Matching cross-language semantics against your folders…",
        "folder_ai.studio.ai_off_hint": "AI is disabled in Settings — using deterministic multilingual taxonomy matching.",
        "folder_ai.studio.ai_fallback_hint": "Live AI unavailable (%@) — fell back to local cross-language matcher.",
        "folder_ai.studio.open_ai_settings": "AI Settings…",
        "folder_ai.studio.footer_live": "Powered by Plume Responses API with strict candidate-folder verification",
        "folder_ai.studio.footer_demo": "Demo mode: cross-language folder routing & auto-rule studio preview",
        "folder_ai.studio.footer_local": "Local mode: enable AI in Settings for live deep semantic folder routing",

        // Recommendations Section
        "folder_ai.recs.title": "Top-3 Recommended Target Folders",
        "folder_ai.recs.empty": "No folder recommendations available for this message.",
        "folder_ai.recs.rank": "#%lld",
        "folder_ai.recs.confidence": "%lld%% match",
        "folder_ai.recs.move_now": "Move Now",
        "folder_ai.recs.moving": "Moving…",
        "folder_ai.recs.moved": "Moved",
        "folder_ai.recs.current_folder": "Already in %@",

        // Missing Folder Gap Card
        "folder_ai.gap.title": "Missing Taxonomy Gap Suggestion",
        "folder_ai.gap.badge": "Suggested New Folder",
        "folder_ai.gap.parent": "Parent: %@",
        "folder_ai.gap.copy_path": "Copy Path",

        // Auto-Rule Card
        "folder_ai.rule.title": "One-Click Auto-Filing Rule",
        "folder_ai.rule.badge": "Mail Rule Draft",
        "folder_ai.rule.when_domain": "Domain = %@",
        "folder_ai.rule.when_subject": "Subject ~ \"%@\"",
        "folder_ai.rule.then_move": "Move → %@",
        "folder_ai.rule.create": "Create Auto-Filing Rule",
        "folder_ai.rule.saving": "Saving…",
        "folder_ai.rule.saved": "Rule Saved",

        // Batch Tab
        "folder_ai.batch.title": "Inbox Cross-Language Pre-Filing (Up to 8 Messages)",
        "folder_ai.batch.subtitle": "Review predicted folders, toggle checkboxes, and batch move in one click.",
        "folder_ai.batch.loading": "Scanning inbox messages across languages…",
        "folder_ai.batch.empty": "No eligible inbox messages to pre-file.",
        "folder_ai.batch.select_all": "Select All",
        "folder_ai.batch.deselect_all": "Clear Selection",
        "folder_ai.batch.selected_count": "%lld selected",
        "folder_ai.batch.applied_badge": "Filed",
        "folder_ai.batch.move_selected": "Move Selected (%lld)",
        "folder_ai.batch.moving": "Filing…",
        "folder_ai.batch.rescan": "Rescan Inbox",

        // Toasts & Errors
        "folder_ai.toast.moved_one": "Moved message to \"%@\"",
        "folder_ai.toast.copied_path": "Copied suggested path \"%@\"",
        "folder_ai.toast.rule_saved": "Created auto-filing rule \"%@\"",
        "folder_ai.toast.batch_moved": "Filed %lld message(s) into %lld folder(s)",
        "folder_ai.error.rule_save": "Could not save rule: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar Trigger
        "folder_ai.button.help": "AI 智能文件夹归档与跨语种路由顾问",
        "folder_ai.button.accessibility": "打开 AI 智能文件夹归档顾问工作室",

        // Modes
        "folder_ai.mode.current_message": "当前邮件归档",
        "folder_ai.mode.inbox_batch": "收件箱批量预分拣",

        // Sources
        "folder_ai.source.live_ai": "实时 AI",
        "folder_ai.source.local_fallback": "本地匹配",
        "folder_ai.source.demo": "演示",

        // Header & Controls
        "folder_ai.studio.title": "AI 智能文件夹归档顾问",
        "folder_ai.studio.subtitle": "跨语种目录路由、缺失目录建议与一键自动归档规则工作室",
        "folder_ai.studio.refresh": "重新分析",
        "folder_ai.studio.close": "完成",
        "folder_ai.studio.source_lang": "检测语种：%@",
        "folder_ai.studio.folders_pool": "%lld 个候选目录",
        "folder_ai.studio.latency_ms": "%lld ms",
        "folder_ai.studio.bilingual_toggle": "同时展示 EN / 中文",
        "folder_ai.studio.loading": "正在跨语种匹配邮件语义与目标文件夹…",
        "folder_ai.studio.ai_off_hint": "设置中未开启 AI — 当前使用确定性多语种目录语义匹配。",
        "folder_ai.studio.ai_fallback_hint": "实时 AI 暂不可用（%@）— 已回退到本地跨语种匹配引擎。",
        "folder_ai.studio.open_ai_settings": "AI 设置…",
        "folder_ai.studio.footer_live": "由 Plume Responses API 驱动，并严格校验目标路径避免目录幻觉",
        "folder_ai.studio.footer_demo": "演示模式：展示跨语种智能目录推荐与一键归档规则生成",
        "folder_ai.studio.footer_local": "本地模式：在设置中启用 AI 即可获得实时深度语义路由",

        // Recommendations Section
        "folder_ai.recs.title": "Top-3 推荐目标文件夹",
        "folder_ai.recs.empty": "暂无适用于当前邮件的文件夹推荐。",
        "folder_ai.recs.rank": "#%lld",
        "folder_ai.recs.confidence": "%lld%% 匹配",
        "folder_ai.recs.move_now": "立即移入",
        "folder_ai.recs.moving": "移入中…",
        "folder_ai.recs.moved": "已移入",
        "folder_ai.recs.current_folder": "已在 %@ 中",

        // Missing Folder Gap Card
        "folder_ai.gap.title": "缺失目录建议",
        "folder_ai.gap.badge": "建议新建子目录",
        "folder_ai.gap.parent": "父目录：%@",
        "folder_ai.gap.copy_path": "复制路径",

        // Auto-Rule Card
        "folder_ai.rule.title": "一键固化为自动归档规则",
        "folder_ai.rule.badge": "规则草案",
        "folder_ai.rule.when_domain": "域名 = %@",
        "folder_ai.rule.when_subject": "主题包含 \"%@\"",
        "folder_ai.rule.then_move": "移至 → %@",
        "folder_ai.rule.create": "一键创建归档规则",
        "folder_ai.rule.saving": "保存中…",
        "folder_ai.rule.saved": "规则已保存",

        // Batch Tab
        "folder_ai.batch.title": "收件箱跨语种批量预分拣（最多 8 封）",
        "folder_ai.batch.subtitle": "核对 AI 预测目录与理由，勾选后按目标文件夹分组一键批量移入。",
        "folder_ai.batch.loading": "正在跨语种扫描收件箱邮件…",
        "folder_ai.batch.empty": "当前没有可预分拣的收件箱邮件。",
        "folder_ai.batch.select_all": "全选",
        "folder_ai.batch.deselect_all": "取消全选",
        "folder_ai.batch.selected_count": "已选 %lld 封",
        "folder_ai.batch.applied_badge": "已归档",
        "folder_ai.batch.move_selected": "批量移入已选 (%lld)",
        "folder_ai.batch.moving": "归档中…",
        "folder_ai.batch.rescan": "重新扫描",

        // Toasts & Errors
        "folder_ai.toast.moved_one": "已将邮件移入「%@」",
        "folder_ai.toast.copied_path": "已复制建议目录路径「%@」",
        "folder_ai.toast.rule_saved": "已创建自动归档规则「%@」",
        "folder_ai.toast.batch_moved": "已将 %lld 封邮件批量归档至 %lld 个目录",
        "folder_ai.error.rule_save": "保存规则失败：%@",
    ]
}
