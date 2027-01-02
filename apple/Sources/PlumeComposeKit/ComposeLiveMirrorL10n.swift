import Foundation
import PlumeModels

/// Self-contained EN / ZH-Hans localization dictionary for the
/// Compose Live Bilingual Mirror-Draft & Paragraph-Lock Studio.
public enum ComposeLiveMirrorL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar button
        "mirror.toolbar.label": "Mirror Studio",
        "mirror.toolbar.help": "Live Bilingual Mirror-Draft & Paragraph-Lock Studio",
        "mirror.toolbar.accessibility": "Open Live Bilingual Mirror-Draft Studio",
        "mirror.toolbar.badge_locked_fmt": "%lld Locked",
        "mirror.toolbar.badge_dirty_fmt": "%lld Dirty",

        // Sheet header & status pills
        "mirror.sheet.title": "Live Bilingual Mirror-Draft Studio",
        "mirror.sheet.subtitle": "Edit native paragraphs on the left and incrementally sync unlocked target paragraphs on the right",
        "mirror.sheet.done": "Done",
        "mirror.badge.live_local_fmt": "Local AI · %@",
        "mirror.badge.live_cloud_fmt": "Cloud AI · %@",
        "mirror.badge.demo": "Demo Mode",
        "mirror.badge.ai_off": "AI Disabled",
        "mirror.badge.voice_fmt": "Voice DNA · %@",
        "mirror.badge.glossary_fmt": "%lld Glossary Terms",
        "mirror.badge.glossary_none": "No Glossary Locks",

        // Controls
        "mirror.controls.target_lang": "Target Language",
        "mirror.controls.register": "Register",
        "mirror.controls.auto_sync": "Auto-Sync (1.4s)",
        "mirror.controls.sync_subject": "Sync Subject",
        "mirror.controls.sync_dirty_fmt": "Sync Dirty (%lld)",
        "mirror.controls.sync_all_clean": "All Synced",
        "mirror.controls.syncing": "Syncing...",
        "mirror.controls.reseed": "Reload Draft",
        "mirror.controls.reseed_help": "Re-seed paragraphs from the current Compose draft",

        // Register options
        "mirror.register.business_neutral.title": "Business Neutral",
        "mirror.register.business_neutral.subtitle": "Clear, natural, international office tone",
        "mirror.register.executive_concise.title": "Executive Concise",
        "mirror.register.executive_concise.subtitle": "Crisp decision-first phrasing with tight word count",
        "mirror.register.warm_collaborative.title": "Warm Collaborative",
        "mirror.register.warm_collaborative.subtitle": "Friendly, partnership-oriented phrasing for teammates and clients",
        "mirror.register.formal_diplomatic.title": "Formal / Honorific",
        "mirror.register.formal_diplomatic.subtitle": "Applies local Keigo (様), Sie/Vous, and formal diplomatic courtesy",

        // Apply modes
        "mirror.apply_mode.target_only.title": "Target Only",
        "mirror.apply_mode.target_only.desc": "Replace compose draft with the polished target-language text",
        "mirror.apply_mode.bilingual_stacked.title": "Bilingual Stacked",
        "mirror.apply_mode.bilingual_stacked.desc": "Target-language body first, divider, then native reference below",
        "mirror.apply_mode.bilingual_interleaved.title": "Interleaved Pairs",
        "mirror.apply_mode.bilingual_interleaved.desc": "Alternating target and native paragraph pairs",

        // Paragraph states
        "mirror.state.idle": "Idle",
        "mirror.state.synced": "Synced",
        "mirror.state.dirty": "Dirty",
        "mirror.state.translating": "Syncing",
        "mirror.state.locked": "Locked",
        "mirror.state.manual_override": "Manual Edit",
        "mirror.state.error": "Sync Error",

        // Fidelity summary strip
        "mirror.strip.dirty_fmt": "%lld Dirty",
        "mirror.strip.clean": "0 Dirty",
        "mirror.strip.locked_fmt": "%lld Locked",
        "mirror.strip.glossary_hits_fmt": "%lld Glossary Hits",
        "mirror.strip.glossary_missing_fmt": "%lld Glossary Drift",
        "mirror.strip.fact_pass": "Fact Guard OK",
        "mirror.strip.fact_warn_fmt": "%lld Fact Warnings",
        "mirror.strip.last_synced_fmt": "Synced %@",

        // Subject row
        "mirror.subject.label": "Subject",
        "mirror.subject.source_placeholder": "Native email subject...",
        "mirror.subject.target_placeholder": "Translated subject will appear here...",

        // Paragraph row
        "mirror.row.native_header": "Native Draft",
        "mirror.row.target_header": "Target Mirror",
        "mirror.row.native_placeholder": "Write or refine this paragraph in your native language...",
        "mirror.row.target_placeholder": "Target translation will sync here, or type to hand-tune...",
        "mirror.row.locked_hint": "Locked · Preserved during Sync Dirty",
        "mirror.row.manual_lock_prompt": "Lock Edit",
        "mirror.row.manual_lock_help": "Lock this hand-edited paragraph so future syncs won't overwrite it",
        "mirror.row.retranslate_help": "Re-translate only this paragraph",
        "mirror.row.lock_help": "Lock paragraph against AI overwrites",
        "mirror.row.unlock_help": "Unlock paragraph so edits sync on next update",
        "mirror.row.delete_help": "Delete paragraph",
        "mirror.row.add_paragraph": "Add Paragraph",
        "mirror.row.glossary_hit_fmt": "Glossary: %@",
        "mirror.row.glossary_miss_fmt": "Missing Glossary: %@",
        "mirror.row.fact_warn_missing_fmt": "Check number/date/fact in target: %@",
        "mirror.row.fact_badge_fmt": "%lld Check(s)",

        // Banners & errors
        "mirror.banner.privacy_blocked": "Cloud AI requests are blocked by Privacy Settings (Local-Only Compose Translation is enabled). Switch to a local endpoint or disable Local-Only to sync with AI.",
        "mirror.banner.ai_disabled": "AI Assistant is disabled in Settings. Enable AI to run live incremental sync, or use Demo Mode.",
        "mirror.banner.nothing_dirty": "All unlocked paragraphs are already synced.",
        "mirror.error.sync_failed_fmt": "Sync failed: %@",

        // Footer
        "mirror.footer.apply_mode": "Commit Layout",
        "mirror.footer.copy_markdown": "Copy Bilingual Markdown",
        "mirror.footer.copied": "Copied",
        "mirror.footer.apply_draft": "Apply to Draft",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar button
        "mirror.toolbar.label": "双栏镜像",
        "mirror.toolbar.help": "写信母语↔外语双栏实时镜像起草与段落锁定工作室",
        "mirror.toolbar.accessibility": "打开双栏实时镜像起草工作室",
        "mirror.toolbar.badge_locked_fmt": "%lld 段已锁",
        "mirror.toolbar.badge_dirty_fmt": "%lld 待同步",

        // Sheet header & status pills
        "mirror.sheet.title": "双栏实时镜像起草工作室",
        "mirror.sheet.subtitle": "左侧母语按段微调，右侧外语增量实时镜像；已锁定段落永不被覆盖",
        "mirror.sheet.done": "完成",
        "mirror.badge.live_local_fmt": "本地 AI · %@",
        "mirror.badge.live_cloud_fmt": "云端 AI · %@",
        "mirror.badge.demo": "演示模式",
        "mirror.badge.ai_off": "AI 未开启",
        "mirror.badge.voice_fmt": "文风 DNA · %@",
        "mirror.badge.glossary_fmt": "%lld 条锁定术语",
        "mirror.badge.glossary_none": "无术语锁定",

        // Controls
        "mirror.controls.target_lang": "目标语种",
        "mirror.controls.register": "商务语域",
        "mirror.controls.auto_sync": "自动同步 (1.4秒)",
        "mirror.controls.sync_subject": "同步主题",
        "mirror.controls.sync_dirty_fmt": "仅同步变更 (%lld)",
        "mirror.controls.sync_all_clean": "已全部同步",
        "mirror.controls.syncing": "同步中...",
        "mirror.controls.reseed": "重载草稿",
        "mirror.controls.reseed_help": "从当前写信正文重新分段载入",

        // Register options
        "mirror.register.business_neutral.title": "标准商务",
        "mirror.register.business_neutral.subtitle": "清晰自然的跨国商务通用表达",
        "mirror.register.executive_concise.title": "高管精炼",
        "mirror.register.executive_concise.subtitle": "结论先行、用词克制的高管沟通风格",
        "mirror.register.warm_collaborative.title": "温和协作",
        "mirror.register.warm_collaborative.subtitle": "友好诚恳，适合团队协同与长期合作伙伴",
        "mirror.register.formal_diplomatic.title": "正式敬语",
        "mirror.register.formal_diplomatic.subtitle": "严格匹配日语敬语 (様)、德法尊称 (Sie/Vous) 与外交礼仪",

        // Apply modes
        "mirror.apply_mode.target_only.title": "仅用外语译文",
        "mirror.apply_mode.target_only.desc": "用右侧打磨后的外语镜像正文替换写信草稿",
        "mirror.apply_mode.bilingual_stacked.title": "双语上下对照",
        "mirror.apply_mode.bilingual_stacked.desc": "外语正文置顶，分隔线下方附母语参考全文",
        "mirror.apply_mode.bilingual_interleaved.title": "逐段双语对照",
        "mirror.apply_mode.bilingual_interleaved.desc": "外语与母语按段落逐一交替排版",

        // Paragraph states
        "mirror.state.idle": "待输入",
        "mirror.state.synced": "已同步",
        "mirror.state.dirty": "有改动",
        "mirror.state.translating": "同步中",
        "mirror.state.locked": "已锁定",
        "mirror.state.manual_override": "手动精修",
        "mirror.state.error": "同步失败",

        // Fidelity summary strip
        "mirror.strip.dirty_fmt": "%lld 段待同步",
        "mirror.strip.clean": "0 待同步",
        "mirror.strip.locked_fmt": "%lld 段已锁定",
        "mirror.strip.glossary_hits_fmt": "命中术语 %lld 处",
        "mirror.strip.glossary_missing_fmt": "术语漏用 %lld 处",
        "mirror.strip.fact_pass": "数字/日期校验通过",
        "mirror.strip.fact_warn_fmt": "%lld 处数字/事实提醒",
        "mirror.strip.last_synced_fmt": "上次同步 %@",

        // Subject row
        "mirror.subject.label": "邮件主题",
        "mirror.subject.source_placeholder": "输入母语邮件主题...",
        "mirror.subject.target_placeholder": "目标语种主题将同步至此...",

        // Paragraph row
        "mirror.row.native_header": "母语原稿",
        "mirror.row.target_header": "外语镜像",
        "mirror.row.native_placeholder": "在此用母语撰写或修改本段内容...",
        "mirror.row.target_placeholder": "目标语种译文将同步至此，也可直接手动微调...",
        "mirror.row.locked_hint": "已锁定 · 批量同步时将原样保留",
        "mirror.row.manual_lock_prompt": "锁定精修",
        "mirror.row.manual_lock_help": "锁定此段手动修改，防止后续同步覆盖",
        "mirror.row.retranslate_help": "仅重新翻译当前段落",
        "mirror.row.lock_help": "锁定段落防止被 AI 同步覆盖",
        "mirror.row.unlock_help": "解锁段落以允许后续增量同步",
        "mirror.row.delete_help": "删除当前段落",
        "mirror.row.add_paragraph": "新增段落",
        "mirror.row.glossary_hit_fmt": "术语命中：%@",
        "mirror.row.glossary_miss_fmt": "未命中术语：%@",
        "mirror.row.fact_warn_missing_fmt": "请核对译文中的数字/日期/事实项：%@",
        "mirror.row.fact_badge_fmt": "%lld 项核对",

        // Banners & errors
        "mirror.banner.privacy_blocked": "隐私设置已开启「仅本地写信翻译」，已阻止云端 AI 请求。请切换至本地模型或关闭该限制。",
        "mirror.banner.ai_disabled": "设置中的 AI 助手尚未启用。请先开启 AI，或在演示模式下体验增量镜像同步。",
        "mirror.banner.nothing_dirty": "所有未锁定段落均已是最新同步状态。",
        "mirror.error.sync_failed_fmt": "镜像同步失败：%@",

        // Footer
        "mirror.footer.apply_mode": "回填方式",
        "mirror.footer.copy_markdown": "复制双语 Markdown",
        "mirror.footer.copied": "已复制",
        "mirror.footer.apply_draft": "应用到草稿",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
