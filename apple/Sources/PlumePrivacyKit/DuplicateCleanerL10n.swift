import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Local Duplicate Message Detector & Safe Cleanup card.
public enum DuplicateCleanerL10n: Sendable {
    public static let enTable: [String: String] = [
        "duplicates.title": "Duplicate Message Cleaner",
        "duplicates.subtitle": "Detect duplicate copies across folders and safely remove redundant local entries. At least one canonical copy per message is always preserved.",
        "duplicates.action.scan": "Scan",
        "duplicates.action.clean_all": "Clean Redundant Copies",
        "duplicates.action.cleaning": "Cleaning…",
        "duplicates.action.clean_group": "Clean",
        "duplicates.action.cancel": "Cancel",
        "duplicates.action.retry": "Retry",
        "duplicates.kpi.groups": "Duplicate Groups",
        "duplicates.kpi.redundant": "Redundant Copies",
        "duplicates.kpi.reclaimable": "Reclaimable",
        "duplicates.badge.keep": "Keep",
        "duplicates.badge.remove": "Remove",
        "duplicates.badge.copies": "%lld copies",
        "duplicates.confirm.title": "Clean Redundant Duplicate Copies?",
        "duplicates.confirm.message": "This will remove %lld redundant local copies (%@) while preserving the canonical copy of every email in your highest-priority folder.",
        "duplicates.confirm.action": "Clean Redundant Copies",
        "duplicates.loading": "Scanning local mailbox for duplicate messages…",
        "duplicates.empty": "No duplicate messages found. Your local mailbox index is clean.",
        "duplicates.error.load_failed": "Could not scan local duplicate messages.",
        "duplicates.feedback.cleaned": "Removed %lld redundant copies and reclaimed %@.",
        "duplicates.feedback.cleaned_with_skipped": "Removed %lld redundant copies (%@). Protected %lld last-copy item(s).",
        "duplicates.feedback.nothing_removed": "No redundant copies were removed. All remaining copies are protected.",
        "duplicates.feedback.error": "Duplicate cleanup failed: %@",
        "duplicates.no_subject": "(No Subject)",
    ]

    public static let zhHansTable: [String: String] = [
        "duplicates.title": "重复邮件检测与清理",
        "duplicates.subtitle": "扫描跨文件夹的本地重复邮件副本并安全去重。系统内置末份保护机制，始终为每封邮件保留至少一份主副本。",
        "duplicates.action.scan": "重新扫描",
        "duplicates.action.clean_all": "清理冗余副本",
        "duplicates.action.cleaning": "清理中…",
        "duplicates.action.clean_group": "清理",
        "duplicates.action.cancel": "取消",
        "duplicates.action.retry": "重试",
        "duplicates.kpi.groups": "重复邮件组",
        "duplicates.kpi.redundant": "冗余副本数",
        "duplicates.kpi.reclaimable": "可释放空间",
        "duplicates.badge.keep": "保留",
        "duplicates.badge.remove": "移除",
        "duplicates.badge.copies": "%lld 份副本",
        "duplicates.confirm.title": "确认清理本地冗余重复邮件？",
        "duplicates.confirm.message": "将移除 %lld 份本地冗余副本（共 %@），并自动保留每封邮件位于最高优先级文件夹的主副本。",
        "duplicates.confirm.action": "清理冗余副本",
        "duplicates.loading": "正在扫描本地重复邮件…",
        "duplicates.empty": "未发现重复邮件，本地邮件索引非常干净。",
        "duplicates.error.load_failed": "无法扫描本地重复邮件。",
        "duplicates.feedback.cleaned": "已移除 %lld 份冗余副本，释放 %@ 本地空间。",
        "duplicates.feedback.cleaned_with_skipped": "已移除 %lld 份冗余副本（%@），已受末份保护跳过 %lld 份。",
        "duplicates.feedback.nothing_removed": "未移除任何副本，所有剩余邮件均受末份保护。",
        "duplicates.feedback.error": "清理重复邮件失败：%@",
        "duplicates.no_subject": "（无主题）",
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
