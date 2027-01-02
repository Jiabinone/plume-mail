import Foundation
import PlumeModels

/// Symmetric EN + ZH-Hans localization tables for the Compose Identity & External Audience
/// AI Bilingual Persona/Leak-Guard Studio (`identity_ai.*` keys).
public enum ComposeIdentityAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Trigger & Risk Levels
        "identity_ai.trigger.label": "AI Guard",
        "identity_ai.trigger.score_fmt": "AI Guard · %lld",
        "identity_ai.trigger.help": "Open AI Identity & External Audience Leak-Guard Studio",
        "identity_ai.risk.safe": "Low Risk",
        "identity_ai.risk.caution": "Caution",
        "identity_ai.risk.high_risk": "High Risk",

        // Tones
        "identity_ai.tone.diplomatic_executive": "Diplomatic",
        "identity_ai.tone.concise_partner": "Concise Partner",
        "identity_ai.tone.formal_compliance": "Compliance",

        // Disclosure Styles
        "identity_ai.notice_style.concise_routing.title": "Concise Routing",
        "identity_ai.notice_style.concise_routing.subtitle": "Brief bilingual note flagging external partner Cc.",
        "identity_ai.notice_style.formal_external_boundary.title": "Formal Boundary",
        "identity_ai.notice_style.formal_external_boundary.subtitle": "Clear reminder to keep internal remarks separate.",
        "identity_ai.notice_style.confidential_partner.title": "Confidential Partner",
        "identity_ai.notice_style.confidential_partner.subtitle": "Partner-scoped confidentiality & sharing notice.",

        // Inline Drawer
        "identity_ai.drawer.title": "AI Audience & Leak Guard",
        "identity_ai.drawer.score_fmt": "Safety %lld/100",
        "identity_ai.drawer.ext_domains_fmt": "%lld external domain(s)",
        "identity_ai.drawer.no_findings": "Audience and draft look clean for external delivery.",
        "identity_ai.drawer.switch_account": "Switch Account",
        "identity_ai.drawer.open_studio": "Open AI Audience Guard",
        "identity_ai.drawer.collapse_help": "Collapse AI Audience Guard drawer",

        // Studio Sheet Header & Tabs
        "identity_ai.sheet.title": "AI Identity & Audience Leak-Guard Studio",
        "identity_ai.sheet.subtitle": "Audit sender persona, scrub internal remarks for external domains, and prepend bilingual disclosure headers.",
        "identity_ai.tab.radar": "Risk Radar",
        "identity_ai.tab.rewrite": "Safe Rewrite",
        "identity_ai.tab.disclosure": "Bilingual Notice",
        "identity_ai.badge.live": "Live AI",
        "identity_ai.badge.demo": "Demo",
        "identity_ai.badge.local": "Local Guard",
        "identity_ai.badge.cached": "Cached",
        "identity_ai.badge.glossary_fmt": "Glossary · %lld",

        // Privacy & AI Status Banners
        "identity_ai.privacy.blocked_title": "Local-Only AI Privacy Mode Active",
        "identity_ai.privacy.blocked_subtitle": "Cloud AI calls are blocked by Compose Privacy Mode. Switch to a local endpoint or disable local-only restriction in AI Settings.",
        "identity_ai.disabled.title": "Live AI is not enabled",
        "identity_ai.disabled.subtitle": "Showing deterministic leak checks and bilingual templates. Enable AI in Settings for contextual rewriting.",
        "identity_ai.open_settings": "AI Settings",

        // Tab 1: Risk Radar
        "identity_ai.radar.score_title": "Audience Safety Score",
        "identity_ai.radar.lang_pair_fmt": "Draft: %@ → Suggested: %@",
        "identity_ai.radar.matrix_title": "Identity & Recipient Domain Matrix",
        "identity_ai.radar.from_label": "From Identity",
        "identity_ai.radar.internal_label": "Internal Domain",
        "identity_ai.radar.external_label": "External Domains",
        "identity_ai.radar.none": "None",
        "identity_ai.radar.findings_title": "Leak & Persona Findings",
        "identity_ai.radar.no_findings": "No identity mismatch, internal jargon, or pricing leak markers detected in the current draft.",
        "identity_ai.radar.excerpt_label": "Matched excerpt:",
        "identity_ai.radar.switch_btn_fmt": "Switch From to %@ (%@)",
        "identity_ai.radar.load_demo": "Load Cross-Org Leak Demo",
        "identity_ai.radar.go_rewrite": "Sanitize in Safe Rewrite",

        // Tab 2: External-Safe Bilingual Rewrite
        "identity_ai.rewrite.target_lang": "Target Language",
        "identity_ai.rewrite.tone": "Register",
        "identity_ai.rewrite.generate": "Sanitize & Rewrite",
        "identity_ai.rewrite.generating": "Sanitizing…",
        "identity_ai.rewrite.refresh": "Regenerate",
        "identity_ai.rewrite.fact_guard_title": "Fact & Domain Integrity Guard",
        "identity_ai.rewrite.fact_guard_clean_fmt": "Verified · %lld / %lld facts & domains intact",
        "identity_ai.rewrite.fact_guard_drift_fmt": "Review needed · missing tokens: %@",
        "identity_ai.rewrite.removed_title": "Removed / Neutralized Internal Leaks",
        "identity_ai.rewrite.removed_empty": "No internal leak markers had to be removed; wording was polished for external recipients.",
        "identity_ai.rewrite.body_label": "External-Safe Draft Preview (Editable)",
        "identity_ai.rewrite.reasoning_label": "Persona & Safety Rationale",
        "identity_ai.rewrite.back_translation_title": "Native Back-Translation Verification",
        "identity_ai.rewrite.back_translation_subtitle": "Verify exact nuance and commitment scope before replacing your draft.",
        "identity_ai.rewrite.empty_draft_hint": "Your draft body is empty. Write a draft or load the cross-org demo sample to test external-safe sanitization.",
        "identity_ai.rewrite.replace_btn": "Replace Draft Body",
        "identity_ai.rewrite.replaced_toast": "Draft body replaced",

        // Tab 3: Bilingual External Disclosure & Routing Note
        "identity_ai.disclosure.style_label": "Disclosure Style",
        "identity_ai.disclosure.target_lang": "Partner Language",
        "identity_ai.disclosure.generate": "Generate Notice",
        "identity_ai.disclosure.generating": "Drafting…",
        "identity_ai.disclosure.preview_label": "Bilingual External Disclosure Header (Editable)",
        "identity_ai.disclosure.back_translation_title": "Back-Translation Check",
        "identity_ai.disclosure.prepend_btn": "Prepend to Draft",
        "identity_ai.disclosure.prepended_toast": "Prepended to draft",

        // Footer & Errors
        "identity_ai.footer.copy": "Copy",
        "identity_ai.footer.copied": "Copied",
        "identity_ai.footer.close": "Close",
        "identity_ai.error.request_fmt": "AI request failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Trigger & Risk Levels
        "identity_ai.trigger.label": "AI 护盾",
        "identity_ai.trigger.score_fmt": "AI 护盾 · %lld",
        "identity_ai.trigger.help": "打开 AI 发件身份与跨组织受众防泄密工作室",
        "identity_ai.risk.safe": "低风险",
        "identity_ai.risk.caution": "需留意",
        "identity_ai.risk.high_risk": "高风险",

        // Tones
        "identity_ai.tone.diplomatic_executive": "外交高管",
        "identity_ai.tone.concise_partner": "精炼协作",
        "identity_ai.tone.formal_compliance": "正式合规",

        // Disclosure Styles
        "identity_ai.notice_style.concise_routing.title": "精简抄送提示",
        "identity_ai.notice_style.concise_routing.subtitle": "简短双语提示，标明外部合作方已加入沟通。",
        "identity_ai.notice_style.formal_external_boundary.title": "正式外部边界",
        "identity_ai.notice_style.formal_external_boundary.subtitle": "明确提醒内外部沟通边界，避免内部备注外流。",
        "identity_ai.notice_style.confidential_partner.title": "保密合作声明",
        "identity_ai.notice_style.confidential_partner.subtitle": "面向外部合作方的信息保密与共享范围声明。",

        // Inline Drawer
        "identity_ai.drawer.title": "AI 受众与防泄密护盾",
        "identity_ai.drawer.score_fmt": "安全分 %lld/100",
        "identity_ai.drawer.ext_domains_fmt": "%lld 个外部域名",
        "identity_ai.drawer.no_findings": "当前发件身份与草稿内容均适合直接对外部受众发送。",
        "identity_ai.drawer.switch_account": "切换账号",
        "identity_ai.drawer.open_studio": "打开 AI 受众护盾",
        "identity_ai.drawer.collapse_help": "收起 AI 受众护盾面板",

        // Studio Sheet Header & Tabs
        "identity_ai.sheet.title": "AI 发件身份与跨组织受众防泄密工作室",
        "identity_ai.sheet.subtitle": "核查发件人身份、脱敏内部敏感表述，并一键插入双语外部受众提示头。",
        "identity_ai.tab.radar": "风险雷达",
        "identity_ai.tab.rewrite": "脱敏重写",
        "identity_ai.tab.disclosure": "双语提示头",
        "identity_ai.badge.live": "实时 AI",
        "identity_ai.badge.demo": "演示模式",
        "identity_ai.badge.local": "本地护盾",
        "identity_ai.badge.cached": "已缓存",
        "identity_ai.badge.glossary_fmt": "术语库 · %lld",

        // Privacy & AI Status Banners
        "identity_ai.privacy.blocked_title": "已开启仅本地 AI 隐私保护",
        "identity_ai.privacy.blocked_subtitle": "当前隐私设置阻止了云端 AI 请求。请切换至本地模型端点或在 AI 设置中调整策略。",
        "identity_ai.disabled.title": "尚未启用实时 AI",
        "identity_ai.disabled.subtitle": "当前提供确定性泄密扫描与双语模板；在设置中开启 AI 后可解锁上下文智能脱敏改写。",
        "identity_ai.open_settings": "AI 设置",

        // Tab 1: Risk Radar
        "identity_ai.radar.score_title": "受众安全评分",
        "identity_ai.radar.lang_pair_fmt": "草稿语种：%@ → 建议语种：%@",
        "identity_ai.radar.matrix_title": "发件身份与收件域名矩阵",
        "identity_ai.radar.from_label": "当前发件身份",
        "identity_ai.radar.internal_label": "组织内部域",
        "identity_ai.radar.external_label": "外部组织域",
        "identity_ai.radar.none": "无",
        "identity_ai.radar.findings_title": "泄密与语态风险诊断",
        "identity_ai.radar.no_findings": "未在当前草稿中检测到发件域错配、内部术语或底价泄密风险。",
        "identity_ai.radar.excerpt_label": "命中片段：",
        "identity_ai.radar.switch_btn_fmt": "切换发件身份为 %@（%@）",
        "identity_ai.radar.load_demo": "加载跨组织防泄密演示草稿",
        "identity_ai.radar.go_rewrite": "前往脱敏重写",

        // Tab 2: External-Safe Bilingual Rewrite
        "identity_ai.rewrite.target_lang": "目标语种",
        "identity_ai.rewrite.tone": "对外语域",
        "identity_ai.rewrite.generate": "智能脱敏改写",
        "identity_ai.rewrite.generating": "正在脱敏改写…",
        "identity_ai.rewrite.refresh": "重新生成",
        "identity_ai.rewrite.fact_guard_title": "事实与域名守卫",
        "identity_ai.rewrite.fact_guard_clean_fmt": "核验通过 · %lld / %lld 项关键数字/日期/域名完整保留",
        "identity_ai.rewrite.fact_guard_drift_fmt": "请复核 · 缺失标记：%@",
        "identity_ai.rewrite.removed_title": "已移除 / 脱敏的内部敏感表述",
        "identity_ai.rewrite.removed_empty": "未检测到需剔除的内部敏感词，已按对外协作口吻优化表达。",
        "identity_ai.rewrite.body_label": "对外安全版正文预览（可编辑）",
        "identity_ai.rewrite.reasoning_label": "身份适配与脱敏说明",
        "identity_ai.rewrite.back_translation_title": "母语回译核验",
        "identity_ai.rewrite.back_translation_subtitle": "替换正文前，快速复核对外承诺、边界与语气是否准确。",
        "identity_ai.rewrite.empty_draft_hint": "当前草稿正文为空。请先输入内容，或点击加载跨组织防泄密演示草稿体验脱敏改写。",
        "identity_ai.rewrite.replace_btn": "替换草稿正文",
        "identity_ai.rewrite.replaced_toast": "已替换草稿正文",

        // Tab 3: Bilingual External Disclosure & Routing Note
        "identity_ai.disclosure.style_label": "提示头风格",
        "identity_ai.disclosure.target_lang": "对方语言",
        "identity_ai.disclosure.generate": "生成双语提示头",
        "identity_ai.disclosure.generating": "正在生成…",
        "identity_ai.disclosure.preview_label": "双语外部受众提示头（可编辑）",
        "identity_ai.disclosure.back_translation_title": "回译核验",
        "identity_ai.disclosure.prepend_btn": "插入草稿开头",
        "identity_ai.disclosure.prepended_toast": "已插入草稿开头",

        // Footer & Errors
        "identity_ai.footer.copy": "复制",
        "identity_ai.footer.copied": "已复制",
        "identity_ai.footer.close": "关闭",
        "identity_ai.error.request_fmt": "AI 请求失败：%@",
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
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        return String(format: template, locale: Locale(identifier: isZh ? "zh_Hans" : "en"), arguments: arguments)
    }
}
