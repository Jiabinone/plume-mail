import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization table for
/// the Privacy & Cloud-Translation Data-Boundary AI Auditor & Sender Policy Guard Studio.
public enum PrivacyTranslationGuardL10n: Sendable {
    public static let enTable: [String: String] = [
        "ptg.card.section_title": "AI Translation Privacy & Sender Guard",
        "ptg.card.section_footer": "Audits whether sensitive domains, compose drafts, or tracker-heavy image whitelists cross into cloud translation or remote telemetry.",
        "ptg.card.title": "Cloud-Translation Data Boundary",
        "ptg.card.subtitle_risks": "%lld boundary risk(s) detected across sender translation & image policies.",
        "ptg.card.subtitle_clean": "Sensitive domains and compose translation are protected within local boundaries.",
        "ptg.card.score_badge": "%lld/100 · %@",
        "ptg.card.pill.confidential_cloud": "%lld Confidential Cloud",
        "ptg.card.pill.tracker_whitelist": "%lld Tracker Whitelist",
        "ptg.card.pill.compose_local_on": "Compose Local-Only: On",
        "ptg.card.pill.compose_local_off": "Compose Local-Only: Off",
        "ptg.card.open_studio": "Open AI Boundary Auditor",
        "ptg.card.demo_badge": "Demo Sample",

        "ptg.severity.high": "High Risk",
        "ptg.severity.medium": "Medium",
        "ptg.severity.low": "Low",

        "ptg.tier.strong": "Strong",
        "ptg.tier.moderate": "Moderate",
        "ptg.tier.attention": "Attention",

        "ptg.risk_kind.confidential_cloud_auto_translate": "Confidential Cloud Auto-Translate",
        "ptg.risk_kind.compose_cloud_exposure": "Compose Cloud Exposure",
        "ptg.risk_kind.tracker_trusted_image_sender": "Tracker Image Whitelist",
        "ptg.risk_kind.global_auto_translate_unguarded": "Unguarded Global Auto-Translate",

        "ptg.action.pin_on_device_system_translation": "Switch to On-Device",
        "ptg.action.disable_auto_translate": "Never Auto-Translate",
        "ptg.action.enable_compose_local_only": "Enable Compose Local-Only",
        "ptg.action.revoke_trusted_sender": "Revoke Image Whitelist",

        "ptg.domain_cat.finance": "Finance / Banking",
        "ptg.domain_cat.legal": "Legal / NDA",
        "ptg.domain_cat.hr_payroll": "HR / Payroll",
        "ptg.domain_cat.healthcare": "Healthcare",
        "ptg.domain_cat.security_auth": "Security / Auth",
        "ptg.domain_cat.marketing_tracker": "Marketing / Tracker",
        "ptg.domain_cat.general": "General",

        "ptg.studio.title": "Privacy & Translation Boundary Auditor",
        "ptg.studio.subtitle": "Enforce local-only translation boundaries for sensitive domains and sanitize sender image policies",
        "ptg.studio.close": "Close",
        "ptg.studio.tab.radar": "Boundary Risk Radar",
        "ptg.studio.tab.audit": "AI Bilingual Audit",
        "ptg.studio.tab.brief": "Bilingual Policy Brief",

        "ptg.radar.score_title": "Translation Privacy Guard Score",
        "ptg.radar.cloud_active": "Cloud AI: %@",
        "ptg.radar.cloud_off": "Cloud AI: Local / Off",
        "ptg.radar.global_auto_on": "Global Auto-Translate: On",
        "ptg.radar.global_auto_off": "Global Auto-Translate: Off",
        "ptg.radar.guarded_count": "%lld Guarded Sender(s)",
        "ptg.radar.apply_all": "Apply All Recommended Guards (%lld)",
        "ptg.radar.applying_all": "Hardening…",
        "ptg.radar.rescan": "Rescan",
        "ptg.radar.all_clear_title": "All Data Boundaries Hardened",
        "ptg.radar.all_clear_desc": "No sensitive senders are routed to cloud auto-translation, compose is protected, and no marketing trackers sit in your image whitelist.",
        "ptg.radar.target_global": "Global Translation Policy",
        "ptg.radar.target_compose": "Compose Window Translation",
        "ptg.radar.action_done": "Hardened",
        "ptg.radar.secondary_never": "Never Translate",

        "ptg.audit.zero_body_badge": "Zero-Body Telemetry · Redacted Policy Metadata Only",
        "ptg.audit.zero_body_desc": "Email bodies, subjects, and local-part addresses are never sent to AI — only domain categories and policy flags.",
        "ptg.audit.run_button": "Run AI Bilingual Boundary Audit",
        "ptg.audit.rerun_button": "Re-run AI Audit",
        "ptg.audit.running": "Auditing redacted translation & sender policy boundaries…",
        "ptg.audit.ai_off_banner": "Cloud AI is disabled — showing deterministic policy analysis. Enable AI in Settings → AI for live model synthesis.",
        "ptg.audit.open_ai_settings": "AI Settings",
        "ptg.audit.badge_live": "Live AI",
        "ptg.audit.badge_demo": "Demo Sample",
        "ptg.audit.badge_local": "Local Analyzer",
        "ptg.audit.headline_zh": "中文审计结论",
        "ptg.audit.headline_en": "English Assessment",
        "ptg.audit.recs_title": "Prioritized Hardening Actions (%lld)",
        "ptg.audit.empty_prompt": "Click “Run AI Bilingual Boundary Audit” to generate a zero-body executive compliance assessment and action plan.",

        "ptg.brief.lang.zh": "中文",
        "ptg.brief.lang.en": "English",
        "ptg.brief.lang.bilingual": "Bilingual",
        "ptg.brief.copy": "Copy Policy Brief",
        "ptg.brief.copied": "Copied",
        "ptg.brief.hint": "Shareable internal data-boundary policy memo covering local-only domains, cloud-allowed scope, and compose safeguards.",
    ]

    public static let zhHansTable: [String: String] = [
        "ptg.card.section_title": "AI 翻译隐私边界与发件人策略守卫",
        "ptg.card.section_footer": "本地扫描敏感域名是否误入云端自动翻译、写信云译是否未锁本机，以及远程图片白名单是否包含追踪营销域。",
        "ptg.card.title": "云端翻译数据边界",
        "ptg.card.subtitle_risks": "检测到 %lld 项发件人翻译或远程图片边界风险。",
        "ptg.card.subtitle_clean": "敏感域名与写信翻译均已处于本机隔离保护中。",
        "ptg.card.score_badge": "%lld/100 · %@",
        "ptg.card.pill.confidential_cloud": "%lld 项敏感云译",
        "ptg.card.pill.tracker_whitelist": "%lld 项追踪白名单",
        "ptg.card.pill.compose_local_on": "写信仅本机：已开启",
        "ptg.card.pill.compose_local_off": "写信仅本机：未开启",
        "ptg.card.open_studio": "打开 AI 翻译隐私边界审计台",
        "ptg.card.demo_badge": "演示样本",

        "ptg.severity.high": "高风险",
        "ptg.severity.medium": "中风险",
        "ptg.severity.low": "低风险",

        "ptg.tier.strong": "稳健",
        "ptg.tier.moderate": "需留意",
        "ptg.tier.attention": "待加固",

        "ptg.risk_kind.confidential_cloud_auto_translate": "敏感域云端自动翻译",
        "ptg.risk_kind.compose_cloud_exposure": "写信云端翻译暴露",
        "ptg.risk_kind.tracker_trusted_image_sender": "追踪域图片白名单",
        "ptg.risk_kind.global_auto_translate_unguarded": "全局自动翻译缺少敏感域保护",

        "ptg.action.pin_on_device_system_translation": "切换为本机翻译",
        "ptg.action.disable_auto_translate": "设为永不自动翻译",
        "ptg.action.enable_compose_local_only": "开启写信仅本机翻译",
        "ptg.action.revoke_trusted_sender": "撤回远程图片白名单",

        "ptg.domain_cat.finance": "金融 / 账单",
        "ptg.domain_cat.legal": "法务 / 保密协议",
        "ptg.domain_cat.hr_payroll": "人力 / 薪资",
        "ptg.domain_cat.healthcare": "医疗健康",
        "ptg.domain_cat.security_auth": "安全 / 凭据",
        "ptg.domain_cat.marketing_tracker": "营销 / 追踪域",
        "ptg.domain_cat.general": "常规域名",

        "ptg.studio.title": "隐私与云端翻译数据边界审计台",
        "ptg.studio.subtitle": "为敏感域名锁定 Apple 本机翻译边界，清理高追踪风险远程图片白名单",
        "ptg.studio.close": "关闭",
        "ptg.studio.tab.radar": "数据边界风险雷达",
        "ptg.studio.tab.audit": "AI 双语合规审计",
        "ptg.studio.tab.brief": "双语隐私策略备忘",

        "ptg.radar.score_title": "翻译隐私守卫健康分",
        "ptg.radar.cloud_active": "云端 AI：%@",
        "ptg.radar.cloud_off": "云端 AI：本机 / 未启用",
        "ptg.radar.global_auto_on": "全局外语自动翻译：已开启",
        "ptg.radar.global_auto_off": "全局外语自动翻译：已关闭",
        "ptg.radar.guarded_count": "已隔离保护 %lld 位发件人",
        "ptg.radar.apply_all": "一键应用全部推荐加固 (%lld)",
        "ptg.radar.applying_all": "加固中…",
        "ptg.radar.rescan": "重新扫描",
        "ptg.radar.all_clear_title": "数据边界已全面加固",
        "ptg.radar.all_clear_desc": "所有敏感发件人均未接入云端自动翻译，写信已启用本机隔离，且远程图片白名单无高追踪风险域名。",
        "ptg.radar.target_global": "全局翻译策略",
        "ptg.radar.target_compose": "写信窗口翻译",
        "ptg.radar.action_done": "已加固",
        "ptg.radar.secondary_never": "永不自动翻译",

        "ptg.audit.zero_body_badge": "零邮件正文上传 · 仅分析脱敏策略元数据",
        "ptg.audit.zero_body_desc": "绝不向 AI 发送任何邮件正文、主题或完整个人邮箱地址，仅提交脱敏域名类别与策略开关。",
        "ptg.audit.run_button": "运行 AI 双语边界审计",
        "ptg.audit.rerun_button": "重新运行 AI 审计",
        "ptg.audit.running": "正在审计脱敏后的翻译与发件人策略边界…",
        "ptg.audit.ai_off_banner": "未开启云端 AI — 当前展示本地确定性策略分析；前往「设置 → AI」开启后可获实时深度审计。",
        "ptg.audit.open_ai_settings": "AI 设置",
        "ptg.audit.badge_live": "实时 AI",
        "ptg.audit.badge_demo": "演示样本",
        "ptg.audit.badge_local": "本地分析器",
        "ptg.audit.headline_zh": "中文审计结论",
        "ptg.audit.headline_en": "English Assessment",
        "ptg.audit.recs_title": "优先加固行动清单 (%lld)",
        "ptg.audit.empty_prompt": "点击「运行 AI 双语边界审计」，生成零正文上传的中英双语合规评估与策略备忘。",

        "ptg.brief.lang.zh": "中文",
        "ptg.brief.lang.en": "English",
        "ptg.brief.lang.bilingual": "双语对照",
        "ptg.brief.copy": "复制策略备忘录",
        "ptg.brief.copied": "已复制",
        "ptg.brief.hint": "可直接复制分享的团队/个人 AI 翻译数据边界策略备忘录，明确本地隔离域与云端允许范围。",
    ]

    public static var allKeys: [String] {
        Array(enTable.keys).sorted()
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let value = zhHansTable[key] {
            return value
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
