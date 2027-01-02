import Foundation
import PlumeModels

/// Symmetric EN / ZH-Hans localization catalog for Compose AI Glossary Compliance,
/// Source-Thread Fact Reconciliation & Bilingual Consistency Studio.
public enum ComposeConsistencyAuditL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar trigger
        "consistency.toolbar.label": "Consistency",
        "consistency.toolbar.help": "Glossary Compliance, Fact Reconciliation & Bilingual Consistency Audit Studio",
        "consistency.toolbar.accessibility": "Open Bilingual Consistency & Fact Audit Studio",
        "consistency.toolbar.badge_fmt": "%lld Issue",
        "consistency.toolbar.badge_plural_fmt": "%lld Issues",

        // Sheet header & status badges
        "consistency.sheet.title": "Glossary, Fact & Bilingual Consistency Studio",
        "consistency.sheet.subtitle": "Audit locked glossary terms, source-thread numbers & dates, and intra-draft register consistency before sending",
        "consistency.sheet.close": "Close",
        "consistency.badge.score_fmt": "Score %lld/100",
        "consistency.badge.live_local_fmt": "Live AI · %@",
        "consistency.badge.live_cloud_fmt": "Live AI · %@",
        "consistency.badge.local_demo": "Local + Demo",
        "consistency.badge.local_scan": "Local Pre-Check",
        "consistency.badge.ai_off": "AI Off",

        // Actions
        "consistency.action.re_audit": "Re-Audit",
        "consistency.action.run_ai": "Run AI Audit",
        "consistency.action.auditing": "Auditing...",
        "consistency.action.apply_fix": "Apply Fix",
        "consistency.action.applied": "Applied",
        "consistency.action.dismiss": "Ignore",
        "consistency.action.dismissed": "Ignored",
        "consistency.action.restore_finding": "Restore",
        "consistency.action.apply_all_fmt": "Apply All Fixes (%lld)",
        "consistency.action.copy_summary": "Copy Audit Summary",
        "consistency.action.copied": "Copied",
        "consistency.action.load_sample": "Load Sample Draft",
        "consistency.action.undo_edits": "Undo Applied Fixes",
        "consistency.action.lock_term": "Lock to Glossary",
        "consistency.action.locked_term": "Locked",
        "consistency.action.open_settings": "Open AI Settings",

        // Categories
        "consistency.category.all": "All",
        "consistency.category.glossaryDrift": "Glossary",
        "consistency.category.factMismatch": "Facts & Numbers",
        "consistency.category.conventionDrift": "Style & Register",
        "consistency.category.acronymClarity": "Acronyms",

        // Severities & Fields
        "consistency.severity.high": "High",
        "consistency.severity.medium": "Medium",
        "consistency.severity.low": "Low",
        "consistency.field.subject": "Subject",
        "consistency.field.body": "Body",

        // Score banner & metrics
        "consistency.banner.score_label": "Consistency",
        "consistency.banner.lang_fmt": "Draft: %@",
        "consistency.banner.glossary_checked_fmt": "%lld Glossary Rules",
        "consistency.banner.fact_checks_fmt": "%lld Fact Checks",
        "consistency.banner.open_issues_fmt": "%lld Open",

        // Finding card labels
        "consistency.finding.source_ai": "AI Audit",
        "consistency.finding.source_local": "Local Check",
        "consistency.finding.found_label": "Found in Draft",
        "consistency.finding.suggested_label": "Suggested Replacement",
        "consistency.finding.evidence_label": "Source Thread / Glossary Evidence",
        "consistency.finding.rationale_label": "Bilingual Audit Rationale",

        // Glossary candidates strip
        "consistency.glossary.section_title": "Suggested Terms to Lock in Glossary",
        "consistency.glossary.section_subtitle": "One-click lock recurring product names or bilingual equivalents into Translation Glossary",
        "consistency.glossary.preserve_original": "Preserve Original",

        // Banners, empty states, errors & toasts
        "consistency.notice.privacy_title": "Cloud AI Blocked by Local-Only Privacy Mode",
        "consistency.notice.privacy_subtitle": "Running zero-latency deterministic glossary & fact checks. Switch to a local AI endpoint or relax Privacy Settings for semantic AI auditing.",
        "consistency.notice.ai_disabled_title": "AI Assistant Is Disabled",
        "consistency.notice.ai_disabled_subtitle": "Showing deterministic local glossary, number, and convention checks. Enable AI in Settings for deep cross-language verification.",
        "consistency.notice.empty_draft": "Your subject and body are empty. Write a draft or click Load Sample Draft to preview consistency auditing.",
        "consistency.error.prefix_fmt": "Consistency AI audit failed: %@",
        "consistency.empty.clean_title": "Draft Is Consistent & Fact-Aligned",
        "consistency.empty.clean_desc": "No glossary violations, numeric mismatches, or style drifts detected across subject and body.",
        "consistency.empty.category_title": "No Findings in This Category",
        "consistency.empty.category_desc": "Switch to All to review findings from other audit categories.",
        "consistency.toast.applied_one": "Applied consistency fix to draft",
        "consistency.toast.applied_all_fmt": "Applied %lld consistency fix(es) to draft",
        "consistency.toast.undone": "Restored draft prior to consistency edits",
        "consistency.toast.locked_term_fmt": "Locked \"%@\" into Translation Glossary",
        "consistency.toast.loaded_sample": "Loaded bilingual sample draft for consistency audit",
        "consistency.toast.copied_summary": "Copied consistency audit summary to clipboard",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar trigger
        "consistency.toolbar.label": "一致性审计",
        "consistency.toolbar.help": "写信术语词库合规、来源邮件数值事实对齐与跨语种一致性 AI 审计工作室",
        "consistency.toolbar.accessibility": "打开写信术语与事实一致性审计工作室",
        "consistency.toolbar.badge_fmt": "%lld 处偏差",
        "consistency.toolbar.badge_plural_fmt": "%lld 处偏差",

        // Sheet header & status badges
        "consistency.sheet.title": "术语词库、数值事实与双语一致性 AI 审计工作室",
        "consistency.sheet.subtitle": "发前核验锁定术语表合规、回复与来信金额/日期/单号对齐，以及草稿内部语体与英式/美式拼写统一",
        "consistency.sheet.close": "关闭",
        "consistency.badge.score_fmt": "一致度 %lld/100",
        "consistency.badge.live_local_fmt": "本地 AI · %@",
        "consistency.badge.live_cloud_fmt": "云端 AI · %@",
        "consistency.badge.local_demo": "本地 + 演示",
        "consistency.badge.local_scan": "本地预检",
        "consistency.badge.ai_off": "AI 未启用",

        // Actions
        "consistency.action.re_audit": "重新审计",
        "consistency.action.run_ai": "运行 AI 深度审计",
        "consistency.action.auditing": "正在审计...",
        "consistency.action.apply_fix": "一键应用修复",
        "consistency.action.applied": "已应用",
        "consistency.action.dismiss": "忽略",
        "consistency.action.dismissed": "已忽略",
        "consistency.action.restore_finding": "恢复",
        "consistency.action.apply_all_fmt": "一键应用全部安全修复 (%lld)",
        "consistency.action.copy_summary": "复制审计摘要",
        "consistency.action.copied": "已复制",
        "consistency.action.load_sample": "载入示例草稿",
        "consistency.action.undo_edits": "撤销已应用修改",
        "consistency.action.lock_term": "锁定到术语库",
        "consistency.action.locked_term": "已锁定",
        "consistency.action.open_settings": "打开 AI 设置",

        // Categories
        "consistency.category.all": "全部",
        "consistency.category.glossaryDrift": "术语词库",
        "consistency.category.factMismatch": "数值与事实",
        "consistency.category.conventionDrift": "语体与拼写",
        "consistency.category.acronymClarity": "缩写释义",

        // Severities & Fields
        "consistency.severity.high": "高风险",
        "consistency.severity.medium": "中风险",
        "consistency.severity.low": "提示",
        "consistency.field.subject": "主题",
        "consistency.field.body": "正文",

        // Score banner & metrics
        "consistency.banner.score_label": "一致度评分",
        "consistency.banner.lang_fmt": "草稿语种：%@",
        "consistency.banner.glossary_checked_fmt": "已检 %lld 条术语",
        "consistency.banner.fact_checks_fmt": "%lld 项事实核对",
        "consistency.banner.open_issues_fmt": "待处理 %lld 项",

        // Finding card labels
        "consistency.finding.source_ai": "AI 深度审计",
        "consistency.finding.source_local": "本地规则核验",
        "consistency.finding.found_label": "草稿当前写法",
        "consistency.finding.suggested_label": "建议统一替换",
        "consistency.finding.evidence_label": "来源邮件 / 术语词库依据",
        "consistency.finding.rationale_label": "双语审计说明",

        // Glossary candidates strip
        "consistency.glossary.section_title": "发现可锁定到术语库的高频专词",
        "consistency.glossary.section_subtitle": "一键写入本地 Translation Glossary，后续翻译与写信自动保持统一",
        "consistency.glossary.preserve_original": "保留原文不译",

        // Banners, empty states, errors & toasts
        "consistency.notice.privacy_title": "仅本地写信隐私模式已拦截云端 AI",
        "consistency.notice.privacy_subtitle": "当前运行零延迟本地术语与数值对齐检测；切换本地 AI 模型或调整隐私设置后可启用深度语义审计。",
        "consistency.notice.ai_disabled_title": "AI 助手未开启",
        "consistency.notice.ai_disabled_subtitle": "当前展示本地确定性术语、数字与拼写检查结果；在设置中开启 AI 后可进行跨语种金额与日期深度核验。",
        "consistency.notice.empty_draft": "主题和正文均为空。请先编写草稿，或点击「载入示例草稿」体验术语与事实一致性审计。",
        "consistency.error.prefix_fmt": "AI 一致性审计失败：%@",
        "consistency.empty.clean_title": "术语与事实高度一致",
        "consistency.empty.clean_desc": "主题、正文与来信上下文之间未检测到术语漂移、数字冲突或语体混用。",
        "consistency.empty.category_title": "该分类下暂无偏差项",
        "consistency.empty.category_desc": "可切回「全部」查看其余维度的审计条目。",
        "consistency.toast.applied_one": "已将该一致性修复应用到写信草稿",
        "consistency.toast.applied_all_fmt": "已将 %lld 处一致性修复应用到草稿",
        "consistency.toast.undone": "已撤销一致性修复并还原草稿",
        "consistency.toast.locked_term_fmt": "已将「%@」锁定到术语词库",
        "consistency.toast.loaded_sample": "已载入含术语漂移与金额偏差的示例草稿",
        "consistency.toast.copied_summary": "已复制一致性审计摘要到剪贴板",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let table = isZh ? zhHansTable : enTable
        if let hit = table[key] {
            return hit
        }
        if let fallback = enTable[key] {
            return fallback
        }
        return key
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
