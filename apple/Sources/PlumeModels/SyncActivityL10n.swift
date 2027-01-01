import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// Multi-Protocol Sync Activity Log & Scrubbed Diagnostics Console.
public enum SyncActivityL10n: Sendable {
    public static let enTable: [String: String] = [
        "sync_activity.entry.card_title": "Sync Activity Log",
        "sync_activity.entry.title": "Multi-Protocol Timeline",
        "sync_activity.entry.open_button": "Open Activity Log",
        "sync_activity.entry.loading": "Loading sync activity timeline…",
        "sync_activity.entry.error": "Unable to load sync activity log.",
        "sync_activity.entry.empty": "No sync lifecycle events recorded yet.",
        "sync_activity.entry.summary": "%lld events · Latest: %@ (%@)",
        "sync_activity.entry.pill_ok": "%lld OK",
        "sync_activity.entry.pill_warn": "%lld Warn",
        "sync_activity.entry.pill_err": "%lld Err",

        "sync_activity.sheet.title": "Sync Activity Log Studio",
        "sync_activity.sheet.subtitle": "Chronological multi-protocol lifecycle timeline with credential-scrubbed diagnostic export.",
        "sync_activity.sheet.refresh": "Refresh",
        "sync_activity.sheet.close": "Close",
        "sync_activity.sheet.loading": "Loading sync activity events…",
        "sync_activity.sheet.retry": "Retry",
        "sync_activity.sheet.empty_title": "No matching events",
        "sync_activity.sheet.empty_desc": "Sync transitions will appear here automatically as accounts connect, idle, retry, or fail.",

        "sync_activity.kpi.events": "Events",
        "sync_activity.kpi.succeeded": "Succeeded",
        "sync_activity.kpi.warnings": "Warnings",
        "sync_activity.kpi.errors": "Errors",
        "sync_activity.kpi.avg_duration": "Avg Duration",

        "sync_activity.filter.account": "Account",
        "sync_activity.filter.all_accounts": "All Accounts",
        "sync_activity.filter.severity": "Severity",
        "sync_activity.filter.all_levels": "All",

        "sync_activity.level.info": "Info",
        "sync_activity.level.warn": "Warn",
        "sync_activity.level.error": "Error",

        "sync_activity.kind.started": "Sync Started",
        "sync_activity.kind.succeeded": "Sync Succeeded",
        "sync_activity.kind.idle_entered": "IDLE Active",
        "sync_activity.kind.backoff": "Backoff Retry",
        "sync_activity.kind.error": "Sync Error",

        "sync_activity.row.backoff_pill": "Retry in %llds",
        "sync_activity.row.consecutive_errors": "#%lld",
        "sync_activity.row.scrubbed_badge": "Scrubbed",

        "sync_activity.action.clear": "Clear Log",
        "sync_activity.action.copy_markdown": "Copy Diagnostic Markdown",
        "sync_activity.action.copied": "Copied Markdown",
        "sync_activity.action.cancel": "Cancel",

        "sync_activity.confirm.clear_title": "Clear Sync Activity Log?",
        "sync_activity.confirm.clear_all_message": "This clears the in-memory diagnostic timeline for all accounts. No emails or account settings are affected.",
        "sync_activity.confirm.clear_account_message": "This clears the in-memory diagnostic timeline for %@. No emails or account settings are affected.",
        "sync_activity.confirm.clear_action": "Clear Log",

        "sync_activity.result.cleared": "Cleared %lld log event(s).",
        "sync_activity.result.error": "Action failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "sync_activity.entry.card_title": "同步活动日志",
        "sync_activity.entry.title": "多协议同步时间线",
        "sync_activity.entry.open_button": "打开活动日志",
        "sync_activity.entry.loading": "正在加载同步活动时间线…",
        "sync_activity.entry.error": "无法读取同步活动日志。",
        "sync_activity.entry.empty": "暂未记录到同步生命周期事件。",
        "sync_activity.entry.summary": "共 %lld 条事件 · 最近：%@（%@）",
        "sync_activity.entry.pill_ok": "%lld 成功",
        "sync_activity.entry.pill_warn": "%lld 警告",
        "sync_activity.entry.pill_err": "%lld 错误",

        "sync_activity.sheet.title": "同步活动日志控制台",
        "sync_activity.sheet.subtitle": "按时间倒序追踪多协议同步生命周期，支持自动脱敏的诊断日志导出。",
        "sync_activity.sheet.refresh": "刷新",
        "sync_activity.sheet.close": "关闭",
        "sync_activity.sheet.loading": "正在加载同步活动事件…",
        "sync_activity.sheet.retry": "重试",
        "sync_activity.sheet.empty_title": "暂无匹配事件",
        "sync_activity.sheet.empty_desc": "账户开始同步、进入 IDLE、触发退避或报错时会自动记录在此处。",

        "sync_activity.kpi.events": "事件数",
        "sync_activity.kpi.succeeded": "成功次数",
        "sync_activity.kpi.warnings": "退避警告",
        "sync_activity.kpi.errors": "错误次数",
        "sync_activity.kpi.avg_duration": "平均耗时",

        "sync_activity.filter.account": "账户",
        "sync_activity.filter.all_accounts": "全部账户",
        "sync_activity.filter.severity": "级别",
        "sync_activity.filter.all_levels": "全部",

        "sync_activity.level.info": "信息",
        "sync_activity.level.warn": "警告",
        "sync_activity.level.error": "错误",

        "sync_activity.kind.started": "开始同步",
        "sync_activity.kind.succeeded": "同步成功",
        "sync_activity.kind.idle_entered": "进入 IDLE",
        "sync_activity.kind.backoff": "退避重试",
        "sync_activity.kind.error": "同步错误",

        "sync_activity.row.backoff_pill": "%lld 秒后重试",
        "sync_activity.row.consecutive_errors": "第 %lld 次",
        "sync_activity.row.scrubbed_badge": "已脱敏",

        "sync_activity.action.clear": "清空日志",
        "sync_activity.action.copy_markdown": "复制脱敏诊断 Markdown",
        "sync_activity.action.copied": "已复制 Markdown",
        "sync_activity.action.cancel": "取消",

        "sync_activity.confirm.clear_title": "确认清空同步活动日志？",
        "sync_activity.confirm.clear_all_message": "将清空所有账户的内存诊断时间线。不会影响任何邮件或账户配置。",
        "sync_activity.confirm.clear_account_message": "将清空「%@」的内存诊断时间线。不会影响任何邮件或账户配置。",
        "sync_activity.confirm.clear_action": "清空日志",

        "sync_activity.result.cleared": "已清空 %lld 条日志事件。",
        "sync_activity.result.error": "操作失败：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }
}
