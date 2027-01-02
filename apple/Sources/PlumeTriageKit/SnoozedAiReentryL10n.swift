import Foundation

/// Symmetric English and Simplified Chinese localization dictionary for the
/// Snoozed Queue AI Wake-Up Strategist & Bilingual Re-Entry Studio.
public enum SnoozedAiReentryL10n: Sendable {
    public static let enTable: [String: String] = [
        "snoozed_ai.trigger.title": "AI Re-Entry",
        "snoozed_ai.trigger.drift_badge": "%lld Drift",
        "snoozed_ai.trigger.help": "Audit snooze drift and draft bilingual re-entry replies",

        "snoozed_ai.drawer.title": "AI Wake-Up Strategist",
        "snoozed_ai.drawer.demo_badge": "Demo",
        "snoozed_ai.drawer.local_badge": "Local",
        "snoozed_ai.drawer.live_badge": "Live AI",
        "snoozed_ai.drawer.drift_count": "%lld drift risks",
        "snoozed_ai.drawer.no_drift": "Queue aligned",
        "snoozed_ai.drawer.open_studio": "Open AI Studio",
        "snoozed_ai.drawer.wake_now": "Wake Now",
        "snoozed_ai.drawer.apply_wake": "Apply Wake",
        "snoozed_ai.drawer.refresh": "Re-audit queue",
        "snoozed_ai.drawer.hide": "Collapse AI drawer",
        "snoozed_ai.drawer.top_urgent": "Priority Check",
        "snoozed_ai.drawer.glossary_badge": "Glossary %lld",

        "snoozed_ai.studio.title": "AI Snoozed Re-Entry Studio",
        "snoozed_ai.studio.subtitle": "Snooze-drift audit, bilingual context brief & cross-language restart",
        "snoozed_ai.studio.left_title": "Queue Wake-Up Audit",
        "snoozed_ai.studio.right_title": "Bilingual Re-Entry & Reply",
        "snoozed_ai.studio.filter_all": "All",
        "snoozed_ai.studio.no_items": "No snoozed messages match this verdict.",
        "snoozed_ai.studio.select_prompt": "Select a snoozed message on the left to inspect its brief and draft a cross-language restart reply.",
        "snoozed_ai.studio.current_wake": "Current",
        "snoozed_ai.studio.suggested_wake": "Suggested",
        "snoozed_ai.studio.deadline_label": "Due",
        "snoozed_ai.studio.confidence": "%lld%% conf.",
        "snoozed_ai.studio.loading_audit": "Auditing snoozed deadlines and wake timing…",
        "snoozed_ai.studio.loading_draft": "Synthesizing bilingual brief and reply…",
        "snoozed_ai.studio.refresh_help": "Refresh AI analysis (bypass cache)",
        "snoozed_ai.studio.close": "Close",
        "snoozed_ai.studio.drift_alert": "%lld message(s) snoozed past or too close to embedded deadlines",

        "snoozed_ai.verdict.wake_early": "Wake Early",
        "snoozed_ai.verdict.on_track": "On Track",
        "snoozed_ai.verdict.safe_to_defer": "Safe to Defer",

        "snoozed_ai.brief.title": "Bilingual Re-Entry Brief",
        "snoozed_ai.brief.why_snoozed": "Why Snoozed / Original Ask",
        "snoozed_ai.brief.key_facts": "Key Facts & Deadlines",
        "snoozed_ai.brief.next_step": "Suggested Next Step",
        "snoozed_ai.brief.mode.bilingual": "Bilingual",
        "snoozed_ai.brief.mode.translated": "Translated",
        "snoozed_ai.brief.glossary_badge": "Glossary: %lld",
        "snoozed_ai.brief.fact_guard.clean": "Fact Guard %lld/%lld",
        "snoozed_ai.brief.fact_guard.warning": "Check %lld token(s): %@",
        "snoozed_ai.brief.fact_guard.none": "Fact Guard Clean",

        "snoozed_ai.composer.title": "Cross-Language Restart Reply",
        "snoozed_ai.composer.target_lang": "Reply Language",
        "snoozed_ai.composer.intent": "Intent",
        "snoozed_ai.composer.tone": "Tone",
        "snoozed_ai.composer.generate": "Generate",
        "snoozed_ai.composer.regenerate": "Regenerate",
        "snoozed_ai.composer.cancel": "Cancel",
        "snoozed_ai.composer.subject_label": "Subject",
        "snoozed_ai.composer.draft_label": "Target Draft (Editable)",
        "snoozed_ai.composer.back_translation_label": "Back-Translation",
        "snoozed_ai.composer.sync_back_translation": "Sync Back-Translation",
        "snoozed_ai.composer.back_translation_hint": "Verify nuance before sending",

        "snoozed_ai.intent.pick_back_up": "Pick Back Up",
        "snoozed_ai.intent.confirm_deliverable": "Confirm Deliverable",
        "snoozed_ai.intent.polite_extension": "Polite Extension",
        "snoozed_ai.intent.close_loop": "Close Loop",

        "snoozed_ai.tone.executive": "Executive",
        "snoozed_ai.tone.warm": "Warm",
        "snoozed_ai.tone.diplomatic": "Diplomatic",

        "snoozed_ai.action.compose_and_wake": "Open in Compose & Wake",
        "snoozed_ai.action.open_compose": "Open in Compose",
        "snoozed_ai.action.copy_bilingual": "Copy Bilingual",
        "snoozed_ai.action.apply_suggested_wake": "Apply Suggested Wake",
        "snoozed_ai.action.wake_now": "Wake Now",

        "snoozed_ai.toast.copied": "Copied bilingual brief & draft",
        "snoozed_ai.toast.wake_applied": "Updated wake time",
        "snoozed_ai.toast.woken_now": "Woken and returned to Inbox",
        "snoozed_ai.toast.back_translated": "Back-translation synced",

        "snoozed_ai.hint.badge": "AI Smart-Wake",
        "snoozed_ai.hint.loading": "Checking deadlines & sender timezone…",
        "snoozed_ai.hint.deadline_driven": "Deadline-Aware",
        "snoozed_ai.hint.timezone_aligned": "Timezone-Aligned",
        "snoozed_ai.hint.apply": "Apply",
        "snoozed_ai.hint.refresh": "Refresh Smart-Wake suggestion",
        "snoozed_ai.hint.demo_tag": "Demo",
    ]

    public static let zhHansTable: [String: String] = [
        "snoozed_ai.trigger.title": "AI 唤醒续谈",
        "snoozed_ai.trigger.drift_badge": "%lld 项漂移",
        "snoozed_ai.trigger.help": "排查稍后提醒时间漂移并生成双语续谈回复",

        "snoozed_ai.drawer.title": "AI 唤醒策略官",
        "snoozed_ai.drawer.demo_badge": "演示",
        "snoozed_ai.drawer.local_badge": "本地引擎",
        "snoozed_ai.drawer.live_badge": "实时 AI",
        "snoozed_ai.drawer.drift_count": "%lld 项漂移风险",
        "snoozed_ai.drawer.no_drift": "唤醒节奏稳妥",
        "snoozed_ai.drawer.open_studio": "打开 AI 工作室",
        "snoozed_ai.drawer.wake_now": "立即唤醒",
        "snoozed_ai.drawer.apply_wake": "采纳建议时间",
        "snoozed_ai.drawer.refresh": "重新审计队列",
        "snoozed_ai.drawer.hide": "收起 AI 抽屉",
        "snoozed_ai.drawer.top_urgent": "优先关注",
        "snoozed_ai.drawer.glossary_badge": "术语库 %lld",

        "snoozed_ai.studio.title": "Snoozed AI 唤醒与双语续谈工作室",
        "snoozed_ai.studio.subtitle": "稍后提醒时间漂移审计、双语前情简报与跨语言重启回复",
        "snoozed_ai.studio.left_title": "队列唤醒审计",
        "snoozed_ai.studio.right_title": "双语续谈简报与回复",
        "snoozed_ai.studio.filter_all": "全部",
        "snoozed_ai.studio.no_items": "当前筛选下暂无稍后提醒邮件。",
        "snoozed_ai.studio.select_prompt": "请在左侧选择一封稍后提醒邮件，查看双语前情简报并撰写跨语言续谈回复。",
        "snoozed_ai.studio.current_wake": "原定",
        "snoozed_ai.studio.suggested_wake": "建议",
        "snoozed_ai.studio.deadline_label": "截止",
        "snoozed_ai.studio.confidence": "置信度 %lld%%",
        "snoozed_ai.studio.loading_audit": "正在审计截止日期与唤醒时间风险…",
        "snoozed_ai.studio.loading_draft": "正在生成双语简报与跨语言回复…",
        "snoozed_ai.studio.refresh_help": "强制刷新 AI 分析（跳过缓存）",
        "snoozed_ai.studio.close": "关闭",
        "snoozed_ai.studio.drift_alert": "检测到 %lld 封邮件的唤醒时间晚于或过于接近正文截止时间",

        "snoozed_ai.verdict.wake_early": "建议提前唤醒",
        "snoozed_ai.verdict.on_track": "节奏稳妥",
        "snoozed_ai.verdict.safe_to_defer": "可安全顺延",

        "snoozed_ai.brief.title": "双语续谈简报",
        "snoozed_ai.brief.why_snoozed": "为何暂缓 / 原邮件诉求",
        "snoozed_ai.brief.key_facts": "关键事实与截止时间",
        "snoozed_ai.brief.next_step": "建议下一步",
        "snoozed_ai.brief.mode.bilingual": "双语对照",
        "snoozed_ai.brief.mode.translated": "仅译文",
        "snoozed_ai.brief.glossary_badge": "术语锁定 %lld",
        "snoozed_ai.brief.fact_guard.clean": "事实校验 %lld/%lld",
        "snoozed_ai.brief.fact_guard.warning": "请核对 %lld 项关键要素：%@",
        "snoozed_ai.brief.fact_guard.none": "事实校验通过",

        "snoozed_ai.composer.title": "跨语言重启回复",
        "snoozed_ai.composer.target_lang": "回复语言",
        "snoozed_ai.composer.intent": "续谈意图",
        "snoozed_ai.composer.tone": "语气",
        "snoozed_ai.composer.generate": "生成",
        "snoozed_ai.composer.regenerate": "重新生成",
        "snoozed_ai.composer.cancel": "取消",
        "snoozed_ai.composer.subject_label": "主题",
        "snoozed_ai.composer.draft_label": "目标语言草稿（可编辑）",
        "snoozed_ai.composer.back_translation_label": "母语回译核验",
        "snoozed_ai.composer.sync_back_translation": "同步回译",
        "snoozed_ai.composer.back_translation_hint": "发送前核对礼貌分寸与语义",

        "snoozed_ai.intent.pick_back_up": "重拾续谈",
        "snoozed_ai.intent.confirm_deliverable": "确认交付",
        "snoozed_ai.intent.polite_extension": "礼貌申请延期",
        "snoozed_ai.intent.close_loop": "礼貌闭环",

        "snoozed_ai.tone.executive": "高管精炼",
        "snoozed_ai.tone.warm": "温和亲切",
        "snoozed_ai.tone.diplomatic": "得体委婉",

        "snoozed_ai.action.compose_and_wake": "在写信中打开并唤醒",
        "snoozed_ai.action.open_compose": "在写信中打开",
        "snoozed_ai.action.copy_bilingual": "复制双语对照",
        "snoozed_ai.action.apply_suggested_wake": "采纳建议唤醒时间",
        "snoozed_ai.action.wake_now": "立即唤醒",

        "snoozed_ai.toast.copied": "已复制双语简报与回复草稿",
        "snoozed_ai.toast.wake_applied": "已更新唤醒时间",
        "snoozed_ai.toast.woken_now": "已唤醒并移回收件箱",
        "snoozed_ai.toast.back_translated": "回译内容已同步",

        "snoozed_ai.hint.badge": "AI 智能唤醒",
        "snoozed_ai.hint.loading": "正在分析截止时间与对方工作时区…",
        "snoozed_ai.hint.deadline_driven": "截止时间驱动",
        "snoozed_ai.hint.timezone_aligned": "时区协同",
        "snoozed_ai.hint.apply": "采纳",
        "snoozed_ai.hint.refresh": "刷新 AI 唤醒建议",
        "snoozed_ai.hint.demo_tag": "演示",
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
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: arguments)
    }
}
