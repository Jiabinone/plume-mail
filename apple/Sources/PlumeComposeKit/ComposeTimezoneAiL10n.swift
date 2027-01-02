import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for the
/// Compose Recipient Timezone AI Cross-Cultural Etiquette & Bilingual Send-Window Studio.
public enum ComposeTimezoneAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "tz_ai.trigger.label": "AI Etiquette",
        "tz_ai.trigger.active_label": "AI Etiquette · %@",
        "tz_ai.trigger.help": "Open AI cross-cultural timing strategy and bilingual courtesy note advisor",

        "tz_ai.lang.auto": "Auto (Audience)",

        "tz_ai.tone.warm_respectful": "Warm & Respectful",
        "tz_ai.tone.executive_brief": "Executive Brief",
        "tz_ai.tone.urgent_escalation": "Urgent Escalation",

        "tz_ai.placement.prepend_opening": "Prepend Opening",
        "tz_ai.placement.append_closing": "Append Closing",

        "tz_ai.verdict.send_now_friendly": "Send Now · Friendly",
        "tz_ai.verdict.schedule_local_morning": "Schedule Morning",
        "tz_ai.verdict.weekend_caution": "Weekend Caution",
        "tz_ai.verdict.multi_region_overlap": "Multi-Region Split",

        "tz_ai.drawer.title": "Cross-Timezone AI Etiquette",
        "tz_ai.drawer.bilingual_toggle": "Back-Translation",
        "tz_ai.drawer.open_studio": "Full Studio",
        "tz_ai.drawer.collapse_help": "Collapse AI etiquette drawer",
        "tz_ai.drawer.recommended_window": "Best Window",
        "tz_ai.drawer.schedule_now": "Schedule Send",
        "tz_ai.drawer.send_now_ok": "Send Now",
        "tz_ai.drawer.coverage_fmt": "%lld/%lld in work hours",
        "tz_ai.drawer.courtesy_preview": "Courtesy Note",
        "tz_ai.drawer.back_translation_label": "Verification Back-Translation",
        "tz_ai.drawer.insert_opening": "Insert Opening",
        "tz_ai.drawer.insert_closing": "Append Closing",
        "tz_ai.drawer.inserted_feedback": "Inserted",
        "tz_ai.drawer.urgent_badge": "Urgent Signal",
        "tz_ai.drawer.mode_live": "Live AI",
        "tz_ai.drawer.mode_offline": "Local Heuristic",
        "tz_ai.drawer.refresh": "Refresh",

        "tz_ai.fact_guard.clean": "Fact Guard · All %lld TZ/time anchors locked",
        "tz_ai.fact_guard.drift_fmt": "Fact Guard · Check anchors: %@",
        "tz_ai.fact_guard.empty": "Fact Guard · No external TZ anchors",

        "tz_ai.studio.title": "Cross-Cultural Etiquette & Send-Window Studio",
        "tz_ai.studio.subtitle": "Bilingual timing strategy, regional etiquette brief & signature-safe courtesy insertion",
        "tz_ai.studio.demo_pill": "Load Demo Regions",
        "tz_ai.studio.demo_pill_help": "Load Tokyo, London, and San Francisco demo recipients",
        "tz_ai.studio.audience_summary_fmt": "%lld regions · Primary audience: %@",
        "tz_ai.studio.empty_title": "No Cross-Timezone Recipients Yet",
        "tz_ai.studio.empty_hint": "Add recipients with cross-timezone domains or click Load Demo Regions to preview Tokyo, London, and San Francisco timing.",
        "tz_ai.studio.controls.language": "Language",
        "tz_ai.studio.controls.tone": "Tone",
        "tz_ai.studio.controls.placement": "Placement",
        "tz_ai.studio.windows_header": "Recommended Send Windows",
        "tz_ai.studio.culture_header": "Regional Etiquette Briefs",
        "tz_ai.studio.typical_window_fmt": "Work Hours: %@",
        "tz_ai.studio.badge.recommended": "Best",
        "tz_ai.studio.badge.immediate": "Now",
        "tz_ai.studio.apply_window": "Schedule This Window",
        "tz_ai.studio.note_header": "Bilingual Courtesy Note",
        "tz_ai.studio.target_pane": "Target Language Draft",
        "tz_ai.studio.back_pane": "Native Back-Translation Check",
        "tz_ai.studio.rewrite_ai": "AI Rewrite",
        "tz_ai.studio.rewriting": "Polishing…",
        "tz_ai.studio.privacy_blocked": "Local-only translation privacy mode is enabled; using verified local heuristic.",
        "tz_ai.studio.ai_off_hint": "Live AI disabled · Using deterministic local cross-cultural templates.",
        "tz_ai.studio.open_ai_settings": "AI Settings",
        "tz_ai.studio.copy_bilingual": "Copy Bilingual Check",
        "tz_ai.studio.copied": "Copied",
        "tz_ai.studio.insert_draft": "Insert into Draft (Keep Signature)",
        "tz_ai.studio.close": "Close",
    ]

    public static let zhHansTable: [String: String] = [
        "tz_ai.trigger.label": "AI 礼仪与时机",
        "tz_ai.trigger.active_label": "AI 礼仪 · %@",
        "tz_ai.trigger.help": "展开 AI 跨文化发信时机策略与双语礼貌措辞顾问",

        "tz_ai.lang.auto": "自动（按受众）",

        "tz_ai.tone.warm_respectful": "礼貌周到",
        "tz_ai.tone.executive_brief": "高管简明",
        "tz_ai.tone.urgent_escalation": "紧急说明",

        "tz_ai.placement.prepend_opening": "插入段首",
        "tz_ai.placement.append_closing": "附于文末",

        "tz_ai.verdict.send_now_friendly": "适合立即发送",
        "tz_ai.verdict.schedule_local_morning": "建议排程明早",
        "tz_ai.verdict.weekend_caution": "周末静默提醒",
        "tz_ai.verdict.multi_region_overlap": "多区错峰权衡",

        "tz_ai.drawer.title": "跨时区 AI 礼仪与发信顾问",
        "tz_ai.drawer.bilingual_toggle": "双语回译核验",
        "tz_ai.drawer.open_studio": "完整礼仪工作室",
        "tz_ai.drawer.collapse_help": "收起跨时区 AI 礼仪抽屉",
        "tz_ai.drawer.recommended_window": "首选发信窗",
        "tz_ai.drawer.schedule_now": "设为定时发送",
        "tz_ai.drawer.send_now_ok": "立即发送",
        "tz_ai.drawer.coverage_fmt": "覆盖 %lld/%lld 位工作时段",
        "tz_ai.drawer.courtesy_preview": "礼貌致意措辞",
        "tz_ai.drawer.back_translation_label": "母语回译核验",
        "tz_ai.drawer.insert_opening": "插入段首",
        "tz_ai.drawer.insert_closing": "附于文末",
        "tz_ai.drawer.inserted_feedback": "已写入草稿",
        "tz_ai.drawer.urgent_badge": "检测到紧急信号",
        "tz_ai.drawer.mode_live": "实时 AI",
        "tz_ai.drawer.mode_offline": "本地策略引擎",
        "tz_ai.drawer.refresh": "刷新重写",

        "tz_ai.fact_guard.clean": "Fact-Guard · 全部 %lld 项时区/时间锚点已锁定",
        "tz_ai.fact_guard.drift_fmt": "Fact-Guard · 请核对锚点：%@",
        "tz_ai.fact_guard.empty": "Fact-Guard · 暂无跨时区时间锚点",

        "tz_ai.studio.title": "跨时区礼仪 AI 双语发信策略工作室",
        "tz_ai.studio.subtitle": "多区域文化简报、黄金发信窗口排程与签名无损双语礼貌措辞",
        "tz_ai.studio.demo_pill": "加载跨区示例",
        "tz_ai.studio.demo_pill_help": "一键加载东京、伦敦、旧金山跨时区示例收件人",
        "tz_ai.studio.audience_summary_fmt": "共 %lld 个时区 · 推断主受众语种：%@",
        "tz_ai.studio.empty_title": "暂未检测到跨时区收件人",
        "tz_ai.studio.empty_hint": "请先添加跨时区收件人邮箱，或点击「加载跨区示例」预览东京、伦敦、旧金山跨文化发信方案。",
        "tz_ai.studio.controls.language": "目标语种",
        "tz_ai.studio.controls.tone": "沟通语气",
        "tz_ai.studio.controls.placement": "插入位置",
        "tz_ai.studio.windows_header": "推荐发信窗口对比",
        "tz_ai.studio.culture_header": "收件人区域文化礼仪简报",
        "tz_ai.studio.typical_window_fmt": "常见工作窗：%@",
        "tz_ai.studio.badge.recommended": "首选",
        "tz_ai.studio.badge.immediate": "立即",
        "tz_ai.studio.apply_window": "设为定时发送",
        "tz_ai.studio.note_header": "双语礼貌措辞与回译核验",
        "tz_ai.studio.target_pane": "目标语礼貌措辞（可直接编辑）",
        "tz_ai.studio.back_pane": "母语回译语义核验",
        "tz_ai.studio.rewrite_ai": "AI 实时重写",
        "tz_ai.studio.rewriting": "重写中…",
        "tz_ai.studio.privacy_blocked": "已开启仅本地翻译隐私锁，当前使用经过校验的本地策略引擎。",
        "tz_ai.studio.ai_off_hint": "未启用实时 AI · 当前使用确定性跨文化模板。",
        "tz_ai.studio.open_ai_settings": "AI 设置",
        "tz_ai.studio.copy_bilingual": "复制双语核验稿",
        "tz_ai.studio.copied": "已复制",
        "tz_ai.studio.insert_draft": "一键插入草稿（保留签名）",
        "tz_ai.studio.close": "关闭",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en_US_POSIX")
        return String(format: template, locale: locale, arguments: arguments)
    }
}
