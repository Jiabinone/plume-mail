import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for the
/// AI Notification Rules Bilingual Noise Auditor & NL Matrix Architect Studio.
public enum NotificationRulesAiL10n {
    public static let en: [String: String] = [
        // Entry points (General Card & Studio Header)
        "notif_ai.entry.calm_pill": "Calm %lld/100",
        "notif_ai.entry.auditor_toggle": "AI Noise Auditor",
        "notif_ai.entry.auditor_help": "Inspect noise fatigue, lock-screen OTP leaks, and 1-click hardening patches",
        "notif_ai.entry.architect_button": "AI Matrix Studio…",
        "notif_ai.entry.architect_help": "Open AI NL Matrix Architect, Bilingual Auditor, and Alert Policy Brief",

        // Severities & Finding Kinds
        "notif_ai.severity.calm": "Calm",
        "notif_ai.severity.caution": "Caution",
        "notif_ai.severity.noisy_or_leaky": "Noisy / Leaky",
        "notif_ai.finding_kind.noisy_marketing": "Noisy Marketing",
        "notif_ai.finding_kind.lock_screen_otp": "Lock-Screen Leak",
        "notif_ai.finding_kind.vip_silenced": "VIP Suppressed",
        "notif_ai.finding_kind.primary_muted": "Primary Muted",
        "notif_ai.finding_kind.disabled_clutter": "Paused Clutter",
        "notif_ai.finding_kind.contradictory_sender": "Rule Conflict",

        // Patch Actions
        "notif_ai.patch.silence_marketing": "Silence Promos & Newsletters",
        "notif_ai.patch.harden_privacy": "Redact Lock-Screen Body",
        "notif_ai.patch.restore_vip": "Restore VIP Sound",
        "notif_ai.patch.promote_account_vip": "Allow Primary & VIP on Account",
        "notif_ai.patch.prune_disabled": "Prune Paused Exceptions",

        // Inline Drawer
        "notif_ai.drawer.title": "AI Noise & Privacy Auditor",
        "notif_ai.drawer.score_badge": "Calm %lld/100",
        "notif_ai.drawer.badge.live": "Live AI",
        "notif_ai.drawer.badge.cached": "Cached",
        "notif_ai.drawer.badge.demo": "Demo Studio",
        "notif_ai.drawer.badge.local": "Local Audit",
        "notif_ai.drawer.refresh": "Re-audit Matrix",
        "notif_ai.drawer.collapse": "Collapse",
        "notif_ai.drawer.auditing": "Auditing notification matrix…",
        "notif_ai.drawer.audible_count": "%lld Audible",
        "notif_ai.drawer.silenced_count": "%lld Silenced",
        "notif_ai.drawer.exceptions_count": "%lld Exceptions",
        "notif_ai.drawer.open_studio": "Open AI Matrix Architect",
        "notif_ai.drawer.apply_safe_patch": "Apply Safe Patch",
        "notif_ai.drawer.undo_patch": "Undo",
        "notif_ai.drawer.patch_applied": "Applied safe patch: %@",
        "notif_ai.drawer.patch_undone": "Reverted last AI patch.",
        "notif_ai.drawer.calm_ok": "All clear — low noise and lock-screen privacy is guarded.",
        "notif_ai.drawer.ai_disabled_hint": "AI Assistant is off; showing local deterministic audit. Enable AI in Settings → AI for bilingual LLM reasoning.",
        "notif_ai.drawer.ai_disabled_cta": "AI Settings",

        // 840x600 Studio Sheet
        "notif_ai.sheet.title": "AI Notification Matrix Architect",
        "notif_ai.sheet.subtitle": "Compile bilingual natural-language alert goals into matrix rules, audit noise & lock-screen leaks, and export policy briefs.",
        "notif_ai.sheet.close": "Done",
        "notif_ai.sheet.glossary_badge": "%lld Glossary Locked",
        "notif_ai.sheet.tab.compiler": "NL → Bilingual Matrix",
        "notif_ai.sheet.tab.auditor": "Bilingual Noise Auditor",
        "notif_ai.sheet.tab.brief": "Bilingual Policy Brief",

        // Tab 1: NL Matrix Compiler
        "notif_ai.compiler.prompt_label": "DESCRIBE YOUR ALERT & PRIVACY GOAL (EN / 中文)",
        "notif_ai.compiler.prompt_placeholder": "e.g. Ring only for VIPs and @stripe.com billing alerts, silence newsletters & promos, and hide lock-screen snippets…",
        "notif_ai.compiler.presets_label": "Quick Bilingual Presets",
        "notif_ai.compiler.compile_button": "Compile Matrix Patch",
        "notif_ai.compiler.compiling": "Compiling…",
        "notif_ai.compiler.empty_preview": "Enter an English or Chinese alert policy above (or pick a quick preset) to preview category, privacy, account, and sender diffs.",
        "notif_ai.compiler.diff_header": "PROPOSED MATRIX DIFF PREVIEW",
        "notif_ai.compiler.diff_empty": "Your current matrix already matches every rule in this intent.",
        "notif_ai.compiler.diff_categories": "Category Modes",
        "notif_ai.compiler.diff_privacy": "Lock-Screen Privacy",
        "notif_ai.compiler.diff_accounts": "Account Overrides",
        "notif_ai.compiler.diff_senders": "Sender / Domain Exceptions",
        "notif_ai.compiler.explanation_header": "BILINGUAL EXPLANATION & IMPACT",
        "notif_ai.compiler.lang_zh": "中文政策解读",
        "notif_ai.compiler.lang_en": "English Rationale",
        "notif_ai.compiler.warnings_header": "Safety & Conflict Notes",
        "notif_ai.compiler.fact_guard_header": "FACT GUARD VERIFICATION",
        "notif_ai.compiler.fact_guard_pass": "Fact Guard: %lld/%lld Verified",
        "notif_ai.compiler.fact_guard_warn": "Fact Guard: %lld/%lld Matched",
        "notif_ai.compiler.apply_button": "Apply Patch to Matrix",
        "notif_ai.compiler.applied_banner": "Matrix updated with compiled rules and re-audited.",

        // Fact Guard Labels
        "notif_ai.fact.pattern": "Sender",
        "notif_ai.fact.category": "Category",
        "notif_ai.fact.privacy": "Privacy",
        "notif_ai.fact.vip": "VIP",

        // Curated Presets
        "notif_ai.preset.deep_focus.title": "Deep Focus VIP-Only",
        "notif_ai.preset.deep_focus.prompt": "Only ring for VIP Senders and OTP codes; silence Primary, Updates, Newsletters, and Promotions; hide body text on lock screen.",
        "notif_ai.preset.privacy_hardened.title": "Privacy-Hardened Lock Screen",
        "notif_ai.preset.privacy_hardened.prompt": "Keep Primary, VIP, and OTP audible, silence Promotions and Newsletters, and switch lock-screen privacy to Sender + Subject to prevent OTP shoulder-surfing.",
        "notif_ai.preset.finance_guard.title": "Finance & @stripe.com Guard",
        "notif_ai.preset.finance_guard.prompt": "Always notify for @stripe.com and VIP Senders, silence Newsletters and Promotions, and keep lock-screen snippets hidden.",
        "notif_ai.preset.calm_zero_promo.title": "Calm Zero-Promo Inbox",
        "notif_ai.preset.calm_zero_promo.prompt": "Mute Promotions, Newsletters, and @promo.example; keep Primary & VIP on Banner + Sound and Updates silent.",

        // Tab 2: Bilingual Auditor
        "notif_ai.auditor.score_title": "Matrix Calm Score",
        "notif_ai.auditor.refresh": "Re-run Bilingual Audit",
        "notif_ai.auditor.empty": "Zero noise or privacy issues detected. Your notification matrix is calm and privacy-hardened.",
        "notif_ai.auditor.patch_applied_hint": "Applied “%@” — Calm Score updated to %lld/100.",

        // Tab 3: Bilingual Policy Brief
        "notif_ai.brief.title": "BILINGUAL NOTIFICATION HYGIENE POLICY BRIEF (ZH / EN)",
        "notif_ai.brief.subtitle": "Ready to share with teammates or save as a personal focus & privacy SOP.",
        "notif_ai.brief.copy": "Copy Markdown Brief",
        "notif_ai.brief.copied": "Copied",
    ]

    public static let zhHans: [String: String] = [
        // Entry points (General Card & Studio Header)
        "notif_ai.entry.calm_pill": "宁静度 %lld/100",
        "notif_ai.entry.auditor_toggle": "AI 降噪审计",
        "notif_ai.entry.auditor_help": "检查营销打扰、锁屏验证码泄露与一键安全加固补丁",
        "notif_ai.entry.architect_button": "AI 规则工作室…",
        "notif_ai.entry.architect_help": "打开跨语言自然语言规则编译器、双语审计官与策略简报",

        // Severities & Finding Kinds
        "notif_ai.severity.calm": "宁静安全",
        "notif_ai.severity.caution": "建议优化",
        "notif_ai.severity.noisy_or_leaky": "高频打扰 / 泄密风险",
        "notif_ai.finding_kind.noisy_marketing": "营销打扰",
        "notif_ai.finding_kind.lock_screen_otp": "锁屏泄露风险",
        "notif_ai.finding_kind.vip_silenced": "VIP 被拦截",
        "notif_ai.finding_kind.primary_muted": "主收件箱静音",
        "notif_ai.finding_kind.disabled_clutter": "停用规则冗余",
        "notif_ai.finding_kind.contradictory_sender": "例外冲突",

        // Patch Actions
        "notif_ai.patch.silence_marketing": "一键静音促销与简报",
        "notif_ai.patch.harden_privacy": "开启锁屏正文脱敏",
        "notif_ai.patch.restore_vip": "恢复 VIP 响铃提醒",
        "notif_ai.patch.promote_account_vip": "恢复账号重要与 VIP 提醒",
        "notif_ai.patch.prune_disabled": "清理已暂停例外规则",

        // Inline Drawer
        "notif_ai.drawer.title": "AI 降噪与锁屏隐私审计官",
        "notif_ai.drawer.score_badge": "宁静度 %lld/100",
        "notif_ai.drawer.badge.live": "实时 AI",
        "notif_ai.drawer.badge.cached": "已缓存",
        "notif_ai.drawer.badge.demo": "演示工坊",
        "notif_ai.drawer.badge.local": "本地审计",
        "notif_ai.drawer.refresh": "重新审计矩阵",
        "notif_ai.drawer.collapse": "收起",
        "notif_ai.drawer.auditing": "正在审计通知规则矩阵…",
        "notif_ai.drawer.audible_count": "%lld 类响铃",
        "notif_ai.drawer.silenced_count": "%lld 类关闭",
        "notif_ai.drawer.exceptions_count": "%lld 条例外",
        "notif_ai.drawer.open_studio": "打开 AI 规则工作室",
        "notif_ai.drawer.apply_safe_patch": "一键加固",
        "notif_ai.drawer.undo_patch": "撤销",
        "notif_ai.drawer.patch_applied": "已应用加固补丁：%@",
        "notif_ai.drawer.patch_undone": "已撤销上一次 AI 补丁。",
        "notif_ai.drawer.calm_ok": "矩阵状态良好：低打扰且锁屏隐私已受保护。",
        "notif_ai.drawer.ai_disabled_hint": "AI 助手尚未开启，当前展示本地确定性审计。前往 设置 → AI 开启后可获得双语大模型解读。",
        "notif_ai.drawer.ai_disabled_cta": "AI 设置",

        // 840x600 Studio Sheet
        "notif_ai.sheet.title": "AI 通知矩阵架构工作室",
        "notif_ai.sheet.subtitle": "用中文或英文自然语言直接生成通知矩阵补丁、审计降噪盲区与锁屏隐私，并导出双语策略简报。",
        "notif_ai.sheet.close": "完成",
        "notif_ai.sheet.glossary_badge": "已锁定 %lld 条术语",
        "notif_ai.sheet.tab.compiler": "自然语言 → 双语矩阵",
        "notif_ai.sheet.tab.auditor": "双语降噪审计官",
        "notif_ai.sheet.tab.brief": "双语策略简报",

        // Tab 1: NL Matrix Compiler
        "notif_ai.compiler.prompt_label": "用中文或英文描述你的提醒与隐私目标",
        "notif_ai.compiler.prompt_placeholder": "例如：只对 VIP 客户和 @stripe.com 账单邮件响铃，新闻通讯和促销彻底静音，锁屏不显示正文以防偷窥…",
        "notif_ai.compiler.presets_label": "精选双语场景预设",
        "notif_ai.compiler.compile_button": "编译矩阵补丁",
        "notif_ai.compiler.compiling": "正在编译…",
        "notif_ai.compiler.empty_preview": "在上方输入中文或英文通知需求（或点击下方预设），即可预览分类、锁屏隐私、账号与发件人差异。",
        "notif_ai.compiler.diff_header": "矩阵变更差异预览",
        "notif_ai.compiler.diff_empty": "当前通知规则矩阵已完全符合该意图，无需变更。",
        "notif_ai.compiler.diff_categories": "分类提醒变更",
        "notif_ai.compiler.diff_privacy": "锁屏隐私级别",
        "notif_ai.compiler.diff_accounts": "账号覆盖变更",
        "notif_ai.compiler.diff_senders": "发件人与域名例外",
        "notif_ai.compiler.explanation_header": "中英双语说明与影响评估",
        "notif_ai.compiler.lang_zh": "中文策略解读",
        "notif_ai.compiler.lang_en": "English Rationale",
        "notif_ai.compiler.warnings_header": "安全护栏与冲突提示",
        "notif_ai.compiler.fact_guard_header": "事实核验（FACT GUARD）",
        "notif_ai.compiler.fact_guard_pass": "Fact Guard：%lld/%lld 全部核验通过",
        "notif_ai.compiler.fact_guard_warn": "Fact Guard：%lld/%lld 项核验匹配",
        "notif_ai.compiler.apply_button": "一键应用补丁到矩阵",
        "notif_ai.compiler.applied_banner": "补丁已写入通知矩阵并完成重新审计。",

        // Fact Guard Labels
        "notif_ai.fact.pattern": "发件规则",
        "notif_ai.fact.category": "分类",
        "notif_ai.fact.privacy": "锁屏隐私",
        "notif_ai.fact.vip": "VIP",

        // Curated Presets
        "notif_ai.preset.deep_focus.title": "深度专注 · 仅限 VIP",
        "notif_ai.preset.deep_focus.prompt": "只对 VIP 发件人和验证码响铃；重要收件箱、动态通知、订阅简报和推广促销全部静音；锁屏隐藏正文内容。",
        "notif_ai.preset.privacy_hardened.title": "防偷窥 · 锁屏脱敏强化",
        "notif_ai.preset.privacy_hardened.prompt": "保持重要收件箱、VIP 与验证码响铃，关闭促销和订阅简报通知，并将锁屏隐私设为仅发件人与主题以防验证码泄露。",
        "notif_ai.preset.finance_guard.title": "财务账单 · @stripe.com 放行",
        "notif_ai.preset.finance_guard.prompt": "只对 VIP 客户和 @stripe.com 账单邮件响铃，新闻通讯和促销彻底静音，锁屏不显示正文以防偷窥。",
        "notif_ai.preset.calm_zero_promo.title": "零营销 · 宁静收件箱",
        "notif_ai.preset.calm_zero_promo.prompt": "彻底静音推广促销、订阅简报和 @promo.example；保留重要收件箱与 VIP 响铃，动态通知改为静默横幅。",

        // Tab 2: Bilingual Auditor
        "notif_ai.auditor.score_title": "矩阵宁静度评分",
        "notif_ai.auditor.refresh": "重新运行双语审计",
        "notif_ai.auditor.empty": "未检测到高频打扰或锁屏隐私盲区，当前通知规则矩阵处于理想宁静状态。",
        "notif_ai.auditor.patch_applied_hint": "已应用「%@」— 宁静度已更新为 %lld/100。",

        // Tab 3: Bilingual Policy Brief
        "notif_ai.brief.title": "中英双语通知卫生规范简报 (ZH / EN)",
        "notif_ai.brief.subtitle": "支持一键复制 Markdown 简报，用于团队同步或个人专注力基线存档。",
        "notif_ai.brief.copy": "复制 Markdown 简报",
        "notif_ai.brief.copied": "已复制",
    ]

    public static var allKeys: Set<String> {
        Set(en.keys)
    }

    public static func isChineseLocale(_ localeCode: String) -> Bool {
        resolvedLocaleCode(from: localeCode) == "zh-Hans"
    }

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
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        format(key, localeCode: localeCode, arguments: args)
    }

    public static func format(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: arguments)
    }
}
