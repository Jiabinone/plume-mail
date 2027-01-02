import Foundation

/// 100% key-symmetric EN / zh-Hans localization catalog for SQLite Glossary Sync,
/// Daemon Auto-Injection status, CSV/TSV portability, and Live Match Probe.
public enum TranslationGlossarySyncL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static var enKeys: Set<String> { Set(en.keys) }
    public static var zhHansKeys: Set<String> { Set(zhHans.keys) }

    private static let en: [String: String] = [
        // Status & Badges
        "sync.status.idle": "SQLite Sync Ready",
        "sync.status.syncing": "Syncing SQLite…",
        "sync.status.synced": "SQLite Synced · %d rules",
        "sync.status.synced_demo": "Demo SQLite · %d rules",
        "sync.status.offline": "Local Only (Daemon Offline)",
        "sync.status.error": "Sync Error",
        "sync.status.dirty": "Unsynced local edits",
        "sync.status.last_synced": "Synced %@",
        "sync.badge.auto_inject": "Daemon Auto-Inject ON",
        "sync.badge.auto_inject.help": "Persisted SQLite glossary rules are automatically merged into every ai.translate_text call across Swift, CLI, and MCP.",

        // Primary Actions
        "sync.btn.merge": "Sync Now",
        "sync.btn.merge.help": "Bidirectionally merge SQLite daemon rules with local glossary and push unified state",
        "sync.btn.push": "Push",
        "sync.btn.push.help": "Overwrite SQLite daemon glossary with current local rules",
        "sync.btn.csv": "CSV / TSV",
        "sync.btn.csv.help": "Import or export portable spreadsheet terminology tables",
        "sync.btn.csv.import": "Import CSV / TSV File…",
        "sync.btn.csv.export": "Export CSV File…",
        "sync.btn.csv.copy": "Copy CSV to Clipboard",
        "sync.btn.probe": "Match Probe",
        "sync.btn.probe.help": "Inspect which SQLite glossary rules the Rust daemon will auto-inject for a sample text",

        // Feedback & Error Messages
        "sync.feedback.merged": "Synced with SQLite (+%1$d pulled, %2$d updated, %3$d total)",
        "sync.feedback.pushed": "Pushed %d rules to SQLite daemon",
        "sync.feedback.csv_imported": "Imported %1$d %2$@ rules (%3$d skipped)",
        "sync.feedback.csv_exported": "Exported %1$d rules to %2$@",
        "sync.feedback.csv_copied": "Copied %d rules as CSV",
        "sync.error.csv_empty": "No valid glossary rows found in file.",
        "sync.error.io_failed": "File operation failed: %@",
        "sync.error.daemon_offline": "Daemon is offline; using local glossary only.",

        // Live Match Probe Popover
        "probe.title": "Daemon Auto-Injection Probe",
        "probe.subtitle": "Test which SQLite rules match text before calling ai.translate_text.",
        "probe.source.daemon": "SQLite Daemon",
        "probe.source.demo": "Demo SQLite Seed",
        "probe.source.local": "Local Offline Fallback",
        "probe.input.placeholder": "Paste an email subject or paragraph to test glossary matching…",
        "probe.btn.use_email": "Active Email",
        "probe.btn.use_sample": "Sample Text",
        "probe.btn.run": "Run Probe",
        "probe.stats.matched": "Matched: %d",
        "probe.stats.enabled": "Enabled in Store: %d",
        "probe.stats.injected": "Auto-Injected: %d",
        "probe.fallback.notice": "No literal term hit — daemon falls back to top %d active SQLite rules.",
        "probe.empty.title": "No Matching Terms Yet",
        "probe.empty.subtitle": "Enter text containing your glossary terms and click Run Probe.",
        "probe.badge.preserve": "Keep Original",
        "probe.sample_text": "Please review the Plume Mail Responses API migration plan, SLA commitments, NDA addendum, and Q2 Invoice before Friday.",
    ]

    private static let zhHans: [String: String] = [
        // Status & Badges
        "sync.status.idle": "SQLite 同步就绪",
        "sync.status.syncing": "正在同步 SQLite…",
        "sync.status.synced": "SQLite 已同步 · %d 条",
        "sync.status.synced_demo": "演示 SQLite · %d 条",
        "sync.status.offline": "仅本地模式（守护进程离线）",
        "sync.status.error": "同步失败",
        "sync.status.dirty": "有未推送的本地改动",
        "sync.status.last_synced": "同步于 %@",
        "sync.badge.auto_inject": "全端点自动注入已开启",
        "sync.badge.auto_inject.help": "持久化在 SQLite 的术语词库会自动注入 Swift、CLI 与 MCP 的所有 ai.translate_text 请求。",

        // Primary Actions
        "sync.btn.merge": "立即同步",
        "sync.btn.merge.help": "双向合并 SQLite 守护进程与本地词库，并同步最新快照",
        "sync.btn.push": "推送至库",
        "sync.btn.push.help": "将当前本地词库完整覆盖写入 SQLite 守护进程",
        "sync.btn.csv": "CSV / TSV",
        "sync.btn.csv.help": "导入或导出通用表格术语文件（兼容 Excel / Numbers / Notion）",
        "sync.btn.csv.import": "导入 CSV / TSV 文件…",
        "sync.btn.csv.export": "导出 CSV 文件…",
        "sync.btn.csv.copy": "复制 CSV 到剪贴板",
        "sync.btn.probe": "命中探针",
        "sync.btn.probe.help": "实时测试 Rust 守护进程会对指定文本自动注入哪些 SQLite 术语规则",

        // Feedback & Error Messages
        "sync.feedback.merged": "已与 SQLite 同步（拉取 +%1$d、更新 %2$d、共 %3$d 条）",
        "sync.feedback.pushed": "已将 %d 条术语推送至 SQLite 守护进程",
        "sync.feedback.csv_imported": "已导入 %1$d 条 %2$@ 术语（跳过 %3$d 行）",
        "sync.feedback.csv_exported": "已导出 %1$d 条术语至 %2$@",
        "sync.feedback.csv_copied": "已复制 %d 条术语为 CSV",
        "sync.error.csv_empty": "文件中未识别到有效的术语行。",
        "sync.error.io_failed": "文件读写失败：%@",
        "sync.error.daemon_offline": "守护进程未连接，当前仅使用本地词库。",

        // Live Match Probe Popover
        "probe.title": "守护进程自动注入探针",
        "probe.subtitle": "提前验证 ai.translate_text 会命中并注入哪些 SQLite 术语规则。",
        "probe.source.daemon": "SQLite 守护进程",
        "probe.source.demo": "演示 SQLite 词库",
        "probe.source.local": "本地离线回退",
        "probe.input.placeholder": "输入或粘贴邮件主题与正文片段，测试术语自动命中…",
        "probe.btn.use_email": "当前邮件",
        "probe.btn.use_sample": "示例文本",
        "probe.btn.run": "执行探测",
        "probe.stats.matched": "精准命中：%d",
        "probe.stats.enabled": "词库启用：%d",
        "probe.stats.injected": "实际注入：%d",
        "probe.fallback.notice": "未字面命中特定词条，守护进程将自动回退注入前 %d 条已启用规则。",
        "probe.empty.title": "暂无命中的术语规则",
        "probe.empty.subtitle": "输入包含术语的示例文本并点击「执行探测」查看注入明细。",
        "probe.badge.preserve": "保留原文",
        "probe.sample_text": "请在周五前复核 Plume Mail 的 Responses API 迁移方案、SLA 服务承诺、NDA 保密附录与 Q2 Invoice 结算单。",
    ]
}
