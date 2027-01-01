import Foundation

/// Self-contained English and Simplified Chinese localization table for the
/// SQLite FTS5 Search Index Health & Safe Rebuild Studio.
public enum SearchIndexHealthL10n: Sendable {
    public static let enTable: [String: String] = [
        "fts_health.entry.card_title": "Search Index Health",
        "fts_health.entry.title": "SQLite FTS5 Index",
        "fts_health.entry.summary": "%lld/%lld indexed · %@ · Tokenizer: %@",
        "fts_health.entry.loading": "Checking search index status…",
        "fts_health.entry.error": "Unable to read index diagnostics.",
        "fts_health.entry.open_button": "Search Index Health…",

        "fts_health.sheet.title": "Search Index Health Studio",
        "fts_health.sheet.subtitle": "Diagnose SQLite FTS5 coverage, shadow tables, and safely rebuild without deleting mail.",
        "fts_health.sheet.refresh": "Refresh",
        "fts_health.sheet.close": "Close",
        "fts_health.sheet.loading": "Inspecting FTS5 search index…",
        "fts_health.sheet.retry": "Retry",

        "fts_health.status.healthy": "Healthy",
        "fts_health.status.drift": "Drift Detected",
        "fts_health.status.corrupt": "Integrity Error",
        "fts_health.status.healthy_desc": "All messages are indexed and synchronized with the local search table.",
        "fts_health.status.drift_desc": "Some rows are missing or orphaned. Run Rebuild Index to restore full consistency.",
        "fts_health.status.corrupt_desc": "SQLite FTS5 integrity check reported an internal inconsistency. Rebuild Index is recommended.",
        "fts_health.status.tokenizer_badge": "Tokenizer: %@",
        "fts_health.status.checked_at": "Checked %@",
        "fts_health.status.integrity_pass": "Integrity check passed",
        "fts_health.status.integrity_fail": "Integrity check failed: %@",
        "fts_health.status.integrity_not_run": "Integrity check not run yet",

        "fts_health.kpi.messages": "Messages",
        "fts_health.kpi.indexed": "Indexed",
        "fts_health.kpi.missing": "Missing",
        "fts_health.kpi.orphans": "Orphans",
        "fts_health.kpi.size": "FTS Size",

        "fts_health.accounts.title": "Per-Account Coverage",
        "fts_health.accounts.empty": "No accounts configured yet.",
        "fts_health.accounts.meta": "%lld/%lld indexed · %lld bodies cached",
        "fts_health.accounts.missing_badge": "%lld missing",

        "fts_health.shadow.title": "Shadow Tables",
        "fts_health.shadow.empty": "No FTS5 shadow tables reported.",
        "fts_health.shadow.unavailable_short": "Unavailable",
        "fts_health.shadow.dbstat_notice": "Exact byte sizes require SQLite dbstat support, which is unavailable in this build. Row counts and integrity checks remain fully accurate.",

        "fts_health.action.integrity_check": "Integrity Check",
        "fts_health.action.optimize": "Optimize Segments",
        "fts_health.action.rebuild": "Rebuild Index",
        "fts_health.action.copy_report": "Copy Report",
        "fts_health.action.copied": "Copied",
        "fts_health.action.running": "Running…",
        "fts_health.action.cancel": "Cancel",

        "fts_health.confirm.rebuild_title": "Rebuild Local FTS5 Search Index?",
        "fts_health.confirm.rebuild_message": "This atomically clears and repopulates messages_fts from your local messages and cached bodies inside a single SQLite transaction. No emails are deleted.",
        "fts_health.confirm.rebuild_action": "Rebuild Index",

        "fts_health.result.success": "%@ completed in %lld ms · Drift %lld → %lld",
        "fts_health.result.failure": "%@ failed after %lld ms: %@",
        "fts_health.result.generic_error": "Maintenance failed: %@",
        "fts_health.result.no_detail": "Unknown error",
    ]

    public static let zhHansTable: [String: String] = [
        "fts_health.entry.card_title": "搜索索引健康",
        "fts_health.entry.title": "SQLite FTS5 索引",
        "fts_health.entry.summary": "已索引 %lld/%lld · %@ · 分词器：%@",
        "fts_health.entry.loading": "正在检查搜索索引状态…",
        "fts_health.entry.error": "无法读取索引诊断信息。",
        "fts_health.entry.open_button": "搜索索引健康…",

        "fts_health.sheet.title": "搜索索引健康工坊",
        "fts_health.sheet.subtitle": "诊断 SQLite FTS5 覆盖率与影子表占用，在不删除邮件的前提下安全检查、优化与重建。",
        "fts_health.sheet.refresh": "刷新",
        "fts_health.sheet.close": "关闭",
        "fts_health.sheet.loading": "正在检查 FTS5 搜索索引…",
        "fts_health.sheet.retry": "重试",

        "fts_health.status.healthy": "健康",
        "fts_health.status.drift": "存在漂移",
        "fts_health.status.corrupt": "完整性异常",
        "fts_health.status.healthy_desc": "所有本地邮件均已与全文搜索表保持同步。",
        "fts_health.status.drift_desc": "检测到漏索引或孤儿索引行，建议执行「重建索引」恢复完全一致。",
        "fts_health.status.corrupt_desc": "SQLite FTS5 完整性检查发现内部不一致，建议立即执行「重建索引」。",
        "fts_health.status.tokenizer_badge": "分词器：%@",
        "fts_health.status.checked_at": "检查于 %@",
        "fts_health.status.integrity_pass": "完整性检查已通过",
        "fts_health.status.integrity_fail": "完整性检查失败：%@",
        "fts_health.status.integrity_not_run": "尚未执行完整性检查",

        "fts_health.kpi.messages": "总邮件",
        "fts_health.kpi.indexed": "已索引",
        "fts_health.kpi.missing": "漏索引",
        "fts_health.kpi.orphans": "孤儿项",
        "fts_health.kpi.size": "FTS 占用",

        "fts_health.accounts.title": "按账户索引覆盖率",
        "fts_health.accounts.empty": "暂未配置邮箱账户。",
        "fts_health.accounts.meta": "已索引 %lld/%lld · 已缓存正文 %lld",
        "fts_health.accounts.missing_badge": "缺失 %lld",

        "fts_health.shadow.title": "影子表结构明细",
        "fts_health.shadow.empty": "未发现 FTS5 影子表。",
        "fts_health.shadow.unavailable_short": "不可用",
        "fts_health.shadow.dbstat_notice": "当前 SQLite 构建未启用 dbstat，暂无法读取影子表精确字节占用；行数漂移与完整性检查不受影响。",

        "fts_health.action.integrity_check": "完整性检查",
        "fts_health.action.optimize": "优化分段",
        "fts_health.action.rebuild": "重建索引",
        "fts_health.action.copy_report": "复制报告",
        "fts_health.action.copied": "已复制",
        "fts_health.action.running": "执行中…",
        "fts_health.action.cancel": "取消",

        "fts_health.confirm.rebuild_title": "确认重建本地 FTS5 搜索索引？",
        "fts_health.confirm.rebuild_message": "将在单个 SQLite 事务内基于本地 messages 与 message_bodies 原子性重建 messages_fts。不会删除任何邮件数据，失败时自动回滚。",
        "fts_health.confirm.rebuild_action": "重建索引",

        "fts_health.result.success": "%@已完成（%lld 毫秒）· 漂移 %lld → %lld",
        "fts_health.result.failure": "%@失败（%lld 毫秒）：%@",
        "fts_health.result.generic_error": "维护操作失败：%@",
        "fts_health.result.no_detail": "未知错误",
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
