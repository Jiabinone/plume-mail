import Foundation
import PlumeModels

/// 100% key-aligned English and Simplified Chinese localization table for the
/// AI Offline Queue Bilingual Conflict Strategist & Safe Replay Studio.
public enum OfflineQueueAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Risk Levels
        "oq_ai.risk.safe_to_replay": "Safe to Replay",
        "oq_ai.risk.review_before_replay": "Review First",
        "oq_ai.risk.stale_or_conflict_risk": "Conflict Risk",
        "oq_ai.risk.likely_permanent_failure": "Permanent Failure",

        // Recommended Actions
        "oq_ai.action.retry_now": "Retry Now",
        "oq_ai.action.review_then_retry": "Review Then Retry",
        "oq_ai.action.discard_duplicate_or_stale": "Discard Stale",
        "oq_ai.action.reauth_then_retry": "Re-auth Then Retry",

        // Mutation Kinds & Statuses
        "oq_ai.kind.set_flags": "Flag Update",
        "oq_ai.kind.move_message": "Move Message",
        "oq_ai.kind.delete_message": "Delete Message",
        "oq_ai.kind.set_labels": "Label Update",
        "oq_ai.status.pending": "Pending",
        "oq_ai.status.retrying": "Retrying",
        "oq_ai.status.failed": "Failed",

        // Entry & Drawer
        "oq_ai.entry.button": "AI Queue Audit",
        "oq_ai.entry.button_help": "Audit offline queue conflicts, translate foreign subjects, and orchestrate safe replay",
        "oq_ai.drawer.title": "AI Queue Conflict Strategist",
        "oq_ai.drawer.subtitle": "Bilingual error decoding, irreversible delete protection & safe phased replay",
        "oq_ai.drawer.badge.live": "Live AI",
        "oq_ai.drawer.badge.cached": "Cached · 6h",
        "oq_ai.drawer.badge.demo": "Demo",
        "oq_ai.drawer.badge.local": "Local Rules",
        "oq_ai.drawer.pill.safe": "%lld Safe",
        "oq_ai.drawer.pill.review": "%lld Review",
        "oq_ai.drawer.pill.conflict": "%lld Conflict/Risk",
        "oq_ai.drawer.pill.permanent": "%lld Permanent",
        "oq_ai.drawer.fact_guard.passed": "Fact Guard %lld/%lld · Delete Protected",
        "oq_ai.drawer.fact_guard.warn": "Fact Guard Guarded (%lld)",
        "oq_ai.drawer.phases_title": "Recommended Replay Sequence",
        "oq_ai.drawer.phase_badge": "Phase %lld",
        "oq_ai.drawer.top_findings_title": "Top Risk Findings (Bilingual Decode)",
        "oq_ai.drawer.destructive_tag": "Irreversible Delete",
        "oq_ai.drawer.original_subject": "Original",
        "oq_ai.drawer.translated_subject": "Glossary Locked",
        "oq_ai.drawer.action.replay_safe": "Replay Safe Only (%lld)",
        "oq_ai.drawer.action.replaying": "Replaying Safe Items…",
        "oq_ai.drawer.action.open_studio": "Open Studio",
        "oq_ai.drawer.action.refresh": "Refresh",
        "oq_ai.drawer.action.collapse": "Collapse",
        "oq_ai.drawer.action.expand": "Expand",
        "oq_ai.drawer.loading": "Auditing queued mutations, protocol errors, and destructive risks…",
        "oq_ai.drawer.empty": "No queued or failed offline mutations to audit.",
        "oq_ai.drawer.ai_off_note": "AI is off — showing deterministic protocol & safety classification.",

        // Feedback Toasts / Inline Status
        "oq_ai.feedback.safe_replayed": "Replayed %lld safe item(s); skipped %lld destructive or risky item(s).",
        "oq_ai.feedback.no_safe_items": "No safe-to-replay mutations found in the current queue.",
        "oq_ai.feedback.demo_retry": "Demo mode: simulated safe retry for \"%@\".",
        "oq_ai.feedback.demo_discard": "Demo mode: simulated discard for \"%@\".",

        // Studio Sheet Chrome & Tabs
        "oq_ai.studio.title": "AI Offline Queue Strategist & Safe Replay Studio",
        "oq_ai.studio.subtitle": "Per-item risk triage, glossary-locked subject translation, safe replay & 7-language catch-up notes",
        "oq_ai.studio.close": "Close",
        "oq_ai.studio.tab.triage": "Triage & Safe Replay",
        "oq_ai.studio.tab.reports": "Bilingual Reports & Catch-Up Note",

        // Studio Tab 1: Triage & Safe Replay
        "oq_ai.studio.filter.all": "All (%lld)",
        "oq_ai.studio.filter.safe": "Safe (%lld)",
        "oq_ai.studio.filter.review": "Review (%lld)",
        "oq_ai.studio.filter.conflict": "Conflict (%lld)",
        "oq_ai.studio.filter.permanent": "Permanent (%lld)",
        "oq_ai.studio.attempts": "Attempts %lld/%lld",
        "oq_ai.studio.detail.empty": "Select a queued mutation on the left to inspect its bilingual diagnosis.",
        "oq_ai.studio.detail.destructive_warning": "Irreversible Action Guard: deleteMessage cannot be auto-replayed. Verify in your mailbox before retrying or discarding.",
        "oq_ai.studio.detail.reversibility_safe": "Reversible Metadata Change",
        "oq_ai.studio.detail.reversibility_destructive": "Irreversible Delete Operation",
        "oq_ai.studio.detail.root_cause": "Root-Cause Bilingual Decode",
        "oq_ai.studio.detail.conflict_hint": "Conflict & Replay Guidance",
        "oq_ai.studio.detail.raw_error": "Sanitized Protocol Error",
        "oq_ai.studio.detail.folder": "Folder",
        "oq_ai.studio.detail.retry_item": "Retry Now",
        "oq_ai.studio.detail.discard_item": "Discard Mutation",
        "oq_ai.studio.footer.replay_selected_safe": "Replay Safe Items (%lld)",
        "oq_ai.studio.footer.confirm_replay": "Skip %lld risky/delete item(s) and replay %lld safe item(s)?",
        "oq_ai.studio.footer.confirm_action": "Confirm Safe Replay",
        "oq_ai.studio.footer.cancel": "Cancel",

        // Studio Tab 2: Reports & Catch-Up Note
        "oq_ai.reports.mode.audit_markdown": "Audit Report (Markdown)",
        "oq_ai.reports.mode.catch_up_note": "Catch-Up Note Draft",
        "oq_ai.reports.target_language": "Target Language",
        "oq_ai.reports.user_note": "Context Note (optional)",
        "oq_ai.reports.user_note_placeholder": "e.g. Returning from 14h flight, reviewing pending contract items today…",
        "oq_ai.reports.regenerate": "Regenerate",
        "oq_ai.reports.copy_markdown": "Copy Markdown",
        "oq_ai.reports.copied": "Copied",
        "oq_ai.reports.copy_draft": "Copy Draft",
        "oq_ai.reports.open_compose": "Open in Compose",
        "oq_ai.reports.subject_label": "Subject",
        "oq_ai.reports.body_label": "Message Body",
        "oq_ai.reports.back_translation_title": "Mother-Tongue Back-Translation Check (%@)",
        "oq_ai.reports.generating_draft": "Generating localized catch-up note and mother-tongue back-translation…",
        "oq_ai.reports.toast_copied": "Copied to clipboard",
        "oq_ai.reports.toast_compose_ready": "Catch-up note loaded into Compose",
    ]

    public static let zhHansTable: [String: String] = [
        // Risk Levels
        "oq_ai.risk.safe_to_replay": "可安全回放",
        "oq_ai.risk.review_before_replay": "需先人工复核",
        "oq_ai.risk.stale_or_conflict_risk": "冲突或过期风险",
        "oq_ai.risk.likely_permanent_failure": "疑似永久失败",

        // Recommended Actions
        "oq_ai.action.retry_now": "立即重试",
        "oq_ai.action.review_then_retry": "复核后重试",
        "oq_ai.action.discard_duplicate_or_stale": "丢弃过期项",
        "oq_ai.action.reauth_then_retry": "重授权后重试",

        // Mutation Kinds & Statuses
        "oq_ai.kind.set_flags": "状态标记更新",
        "oq_ai.kind.move_message": "移动邮件",
        "oq_ai.kind.delete_message": "删除邮件",
        "oq_ai.kind.set_labels": "标签更新",
        "oq_ai.status.pending": "待回放",
        "oq_ai.status.retrying": "重试中",
        "oq_ai.status.failed": "已失败",

        // Entry & Drawer
        "oq_ai.entry.button": "AI 队列诊断",
        "oq_ai.entry.button_help": "双语诊断离线变更冲突、锁定术语翻译并编排安全回放顺序",
        "oq_ai.drawer.title": "AI 离线队列双语冲突诊断官",
        "oq_ai.drawer.subtitle": "报错双语解码、高危删除拦截与安全分批回放编排",
        "oq_ai.drawer.badge.live": "实时 AI",
        "oq_ai.drawer.badge.cached": "缓存 · 6h",
        "oq_ai.drawer.badge.demo": "演示数据",
        "oq_ai.drawer.badge.local": "本地规则",
        "oq_ai.drawer.pill.safe": "%lld 可安全回放",
        "oq_ai.drawer.pill.review": "%lld 需复核",
        "oq_ai.drawer.pill.conflict": "%lld 冲突高危",
        "oq_ai.drawer.pill.permanent": "%lld 永久失败",
        "oq_ai.drawer.fact_guard.passed": "事实守卫 %lld/%lld · 删除已保护",
        "oq_ai.drawer.fact_guard.warn": "事实守卫已介入修正 (%lld)",
        "oq_ai.drawer.phases_title": "AI 推荐分阶段回放顺序",
        "oq_ai.drawer.phase_badge": "第 %lld 阶段",
        "oq_ai.drawer.top_findings_title": "高风险条目双语解码（前 3 项）",
        "oq_ai.drawer.destructive_tag": "不可逆删除",
        "oq_ai.drawer.original_subject": "原主题",
        "oq_ai.drawer.translated_subject": "术语锁译文",
        "oq_ai.drawer.action.replay_safe": "仅回放安全项 (%lld)",
        "oq_ai.drawer.action.replaying": "正在回放安全项…",
        "oq_ai.drawer.action.open_studio": "打开完整工作室",
        "oq_ai.drawer.action.refresh": "刷新分析",
        "oq_ai.drawer.action.collapse": "收起",
        "oq_ai.drawer.action.expand": "展开",
        "oq_ai.drawer.loading": "正在分析离线变更队列、协议错误码与不可逆风险…",
        "oq_ai.drawer.empty": "当前没有待诊断或失败的离线变更队列。",
        "oq_ai.drawer.ai_off_note": "AI 未启用，当前展示本地确定性协议解析与安全分级。",

        // Feedback Toasts / Inline Status
        "oq_ai.feedback.safe_replayed": "已回放 %lld 项安全变更，已自动跳过 %lld 项高危或失效变更。",
        "oq_ai.feedback.no_safe_items": "当前队列中没有可自动安全回放的条目。",
        "oq_ai.feedback.demo_retry": "演示模式：已模拟重试「%@」。",
        "oq_ai.feedback.demo_discard": "演示模式：已模拟丢弃「%@」。",

        // Studio Sheet Chrome & Tabs
        "oq_ai.studio.title": "离线变更队列 AI 双语冲突诊断与安全回放工作室",
        "oq_ai.studio.subtitle": "逐条风险分级、术语锁主题译文、安全回放编排与 7 语种断网致歉/排障文稿",
        "oq_ai.studio.close": "关闭",
        "oq_ai.studio.tab.triage": "风险诊断与安全回放",
        "oq_ai.studio.tab.reports": "7 语种报告与断网致歉草稿",

        // Studio Tab 1: Triage & Safe Replay
        "oq_ai.studio.filter.all": "全部 (%lld)",
        "oq_ai.studio.filter.safe": "安全 (%lld)",
        "oq_ai.studio.filter.review": "复核 (%lld)",
        "oq_ai.studio.filter.conflict": "冲突 (%lld)",
        "oq_ai.studio.filter.permanent": "永久失败 (%lld)",
        "oq_ai.studio.attempts": "尝试 %lld/%lld",
        "oq_ai.studio.detail.empty": "请在左侧选择一条离线变更以查看双语诊断详情。",
        "oq_ai.studio.detail.destructive_warning": "不可逆操作守卫：deleteMessage 绝不会加入自动安全回放；请先在邮箱中核对后再手动重试或丢弃。",
        "oq_ai.studio.detail.reversibility_safe": "可逆元数据操作",
        "oq_ai.studio.detail.reversibility_destructive": "不可逆高危删除操作",
        "oq_ai.studio.detail.root_cause": "报错根因双语拆解",
        "oq_ai.studio.detail.conflict_hint": "冲突可能性与回放建议",
        "oq_ai.studio.detail.raw_error": "脱敏协议报错详情",
        "oq_ai.studio.detail.folder": "文件夹",
        "oq_ai.studio.detail.retry_item": "立即重试",
        "oq_ai.studio.detail.discard_item": "丢弃变更",
        "oq_ai.studio.footer.replay_selected_safe": "仅回放安全项 (%lld)",
        "oq_ai.studio.footer.confirm_replay": "跳过 %lld 项高危/删除变更，仅回放 %lld 项安全操作？",
        "oq_ai.studio.footer.confirm_action": "确认安全回放",
        "oq_ai.studio.footer.cancel": "取消",

        // Studio Tab 2: Reports & Catch-Up Note
        "oq_ai.reports.mode.audit_markdown": "队列排障审计报告 (Markdown)",
        "oq_ai.reports.mode.catch_up_note": "断网延迟处理致歉说明",
        "oq_ai.reports.target_language": "目标语言",
        "oq_ai.reports.user_note": "补充说明（可选）",
        "oq_ai.reports.user_note_placeholder": "例如：刚结束跨国航班恢复联机，今日内将逐一处理合同与发票邮件…",
        "oq_ai.reports.regenerate": "重新生成",
        "oq_ai.reports.copy_markdown": "复制 Markdown",
        "oq_ai.reports.copied": "已复制",
        "oq_ai.reports.copy_draft": "复制草稿",
        "oq_ai.reports.open_compose": "填入写信窗口",
        "oq_ai.reports.subject_label": "邮件主题",
        "oq_ai.reports.body_label": "正文内容",
        "oq_ai.reports.back_translation_title": "母语回译核验（%@）",
        "oq_ai.reports.generating_draft": "正在生成多语种断网致歉说明与母语回译核验…",
        "oq_ai.reports.toast_copied": "已复制到剪贴板",
        "oq_ai.reports.toast_compose_ready": "已将断网延迟说明填入写信窗口",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let table = AppLanguage.from(code: localeCode) == .zhHans ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: arguments)
    }
}
