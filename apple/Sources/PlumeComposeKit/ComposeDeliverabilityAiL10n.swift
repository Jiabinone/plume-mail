import Foundation
import PlumeModels

public enum ComposeDeliverabilityAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Popover CTA Strip
        "deliverability_ai.popover.cta_title": "AI Bilingual Deliverability Coach",
        "deliverability_ai.popover.cta_subtitle_risky": "Explain spam triggers in %@ & rewrite into 3 inbox-safe variants with back-translation.",
        "deliverability_ai.popover.cta_subtitle_clean": "Polish cross-cultural tone, verify key facts, or translate into 7 languages.",
        "deliverability_ai.popover.cta_button_risky": "Open AI Coach & Rewriter",
        "deliverability_ai.popover.cta_button_clean": "Tone & Bilingual Coach",

        // Sheet Header & Controls
        "deliverability_ai.sheet.title": "AI Deliverability Coach & Bilingual Rewriter",
        "deliverability_ai.sheet.subtitle": "Spam-trigger diagnosis, deterministic score verification, fact guard & mother-tongue back-translation",
        "deliverability_ai.sheet.original_score": "Original %lld",
        "deliverability_ai.sheet.target_lang": "Rewrite Language",
        "deliverability_ai.sheet.analyze_button": "Analyze & Rewrite",
        "deliverability_ai.sheet.regenerate_button": "Regenerate",
        "deliverability_ai.sheet.analyzing": "Analyzing…",
        "deliverability_ai.sheet.done": "Done",

        // Target Languages & Styles
        "deliverability_ai.lang.auto": "Auto (Draft Language)",
        "deliverability_ai.style.warm_human.title": "Warm & Human",
        "deliverability_ai.style.warm_human.subtitle": "Natural, collaborative phrasing that avoids robotic sales pressure",
        "deliverability_ai.style.concise_executive.title": "Concise Executive",
        "deliverability_ai.style.concise_executive.subtitle": "Crisp, high-signal structure built for busy decision makers",
        "deliverability_ai.style.low_friction_follow_up.title": "Low-Friction Follow-Up",
        "deliverability_ai.style.low_friction_follow_up.subtitle": "Polite, zero-pressure cadence ideal for cold outreach or reminders",

        // Fact Kinds
        "deliverability_ai.fact_kind.amount": "Amount",
        "deliverability_ai.fact_kind.date": "Date/Time",
        "deliverability_ai.fact_kind.url": "URL",
        "deliverability_ai.fact_kind.email": "Email",
        "deliverability_ai.fact_kind.identifier": "Ref ID",
        "deliverability_ai.fact_kind.number": "Number",

        // Source & Status Badges
        "deliverability_ai.badge.local_ai": "Local AI · %@",
        "deliverability_ai.badge.cloud_ai": "Cloud AI · %@",
        "deliverability_ai.badge.demo": "Demo Showcase",
        "deliverability_ai.badge.heuristic": "Offline Cleanup",
        "deliverability_ai.badge.cached": "Cached",

        // AI Disabled / Privacy / Empty States
        "deliverability_ai.disabled.title": "AI Provider Not Enabled — Showing Offline Deterministic Cleanup",
        "deliverability_ai.disabled.subtitle": "Configure a local or cloud Responses API provider in Settings → AI for bilingual cultural diagnosis and native-quality rewrites.",
        "deliverability_ai.privacy.blocked_title": "Local-Only Privacy Guard Active — Cloud AI Blocked",
        "deliverability_ai.privacy.blocked_subtitle": "Compose local-only protection is enabled while your AI endpoint is remote. Switch to a local endpoint or adjust privacy in Settings → AI.",
        "deliverability_ai.disabled.open_settings": "Open AI Settings",
        "deliverability_ai.empty.title": "Draft is empty",
        "deliverability_ai.empty.subtitle": "Write a subject or message body first, or load the risky demo draft to test spam-trigger rewriting.",
        "deliverability_ai.empty.load_demo": "Load Risky Demo Draft",
        "deliverability_ai.loading": "Running bilingual spam-trigger diagnosis and scoring 3 rewrite variants…",

        // Diagnosis Section
        "deliverability_ai.diagnosis.title": "Bilingual Trigger & Tone Diagnosis",
        "deliverability_ai.diagnosis.detected_lang": "Detected: %@",
        "deliverability_ai.diagnosis.findings_count": "%lld findings",
        "deliverability_ai.diagnosis.zero_findings": "No spam triggers",
        "deliverability_ai.diagnosis.tip_prefix": "Fix: %@",

        // Variant Selector & Score Delta
        "deliverability_ai.variants.section_title": "Spam-Safe Rewrite Variants (Scored by Local Radar)",
        "deliverability_ai.variants.remaining_signals": "%lld signals left",
        "deliverability_ai.variants.zero_signals": "0 signals · Clean",
        "deliverability_ai.variants.delta_fmt": "%lld → %lld (%@%lld)",

        // Preview Workspace
        "deliverability_ai.preview.subject_label": "Rewritten Subject",
        "deliverability_ai.preview.body_label": "Rewritten Body (Signature Preserved on Apply)",
        "deliverability_ai.preview.rationale_prefix": "Why this works: %@",

        // Fact Preservation Guard
        "deliverability_ai.facts.title": "Fact Preservation Guard",
        "deliverability_ai.facts.none": "No numeric/URL/ID tokens in original draft",
        "deliverability_ai.facts.all_pass": "%lld / %lld facts preserved",
        "deliverability_ai.facts.missing_warn": "%lld missing: %@",

        // Short-Link Remediation Helper
        "deliverability_ai.shortlink.title": "Replace Short Link",
        "deliverability_ai.shortlink.subtitle": "Swap this URL shortener for your canonical primary domain to clear the remaining spam-filter penalty.",
        "deliverability_ai.shortlink.placeholder": "https://docs.your-domain.com/path",
        "deliverability_ai.shortlink.apply": "Replace",

        // Mother-Tongue Back-Translation
        "deliverability_ai.back_translation.title": "Mother-Tongue Back-Translation",
        "deliverability_ai.back_translation.refresh": "Refresh Back-Translation",
        "deliverability_ai.back_translation.refreshing": "Translating…",
        "deliverability_ai.back_translation.empty": "Click Refresh Back-Translation to verify exact meaning and politeness in your UI language.",
        "deliverability_ai.back_translation.same_lang_note": "Rewrite matches your UI language (%@). You can still run back-translation or apply directly.",

        // Footer Actions
        "deliverability_ai.footer.signature_note": "Trailing signature is preserved automatically; 1-click Undo remains available.",
        "deliverability_ai.action.copy": "Copy Rewrite",
        "deliverability_ai.action.copied": "Copied",
        "deliverability_ai.action.apply": "Apply Subject + Body",
        "deliverability_ai.action.undo": "Undo Last AI Rewrite",
        "deliverability_ai.error.prefix": "Coach request failed: %@",
    ]

    public static let zhHansTable: [String: String] = [
        // Popover CTA Strip
        "deliverability_ai.popover.cta_title": "AI 投递率双语教练",
        "deliverability_ai.popover.cta_subtitle_risky": "用%@解读触发原因，一键生成 3 种高进箱率重写并附母语回译核验。",
        "deliverability_ai.popover.cta_subtitle_clean": "进一步润色跨文化语气、核验关键事实，或安全改写为 7 种商务语言。",
        "deliverability_ai.popover.cta_button_risky": "打开 AI 教练与反垃圾重写",
        "deliverability_ai.popover.cta_button_clean": "双语语气教练与改写",

        // Sheet Header & Controls
        "deliverability_ai.sheet.title": "AI 投递率双语教练与反垃圾重写工作室",
        "deliverability_ai.sheet.subtitle": "触发词双语诊断、本地雷达真实评分对比、关键事实防丢失守卫与母语回译核验",
        "deliverability_ai.sheet.original_score": "原文 %lld 分",
        "deliverability_ai.sheet.target_lang": "输出语言",
        "deliverability_ai.sheet.analyze_button": "诊断并生成改写",
        "deliverability_ai.sheet.regenerate_button": "重新生成",
        "deliverability_ai.sheet.analyzing": "诊断中…",
        "deliverability_ai.sheet.done": "完成",

        // Target Languages & Styles
        "deliverability_ai.lang.auto": "自动（保持草稿语种）",
        "deliverability_ai.style.warm_human.title": "温和自然",
        "deliverability_ai.style.warm_human.subtitle": "有人情味的平等协作口吻，消除生硬推销与压迫感",
        "deliverability_ai.style.concise_executive.title": "高管精简",
        "deliverability_ai.style.concise_executive.subtitle": "直击重点、高信息密度，便于决策者快速浏览拍板",
        "deliverability_ai.style.low_friction_follow_up.title": "低压力跟进",
        "deliverability_ai.style.low_friction_follow_up.subtitle": "礼貌留有余地的跟进节奏，适合陌生开发信或账单提醒",

        // Fact Kinds
        "deliverability_ai.fact_kind.amount": "金额/比例",
        "deliverability_ai.fact_kind.date": "日期/时间",
        "deliverability_ai.fact_kind.url": "链接",
        "deliverability_ai.fact_kind.email": "邮箱",
        "deliverability_ai.fact_kind.identifier": "编号/单号",
        "deliverability_ai.fact_kind.number": "数值",

        // Source & Status Badges
        "deliverability_ai.badge.local_ai": "本地 AI · %@",
        "deliverability_ai.badge.cloud_ai": "云端 AI · %@",
        "deliverability_ai.badge.demo": "演示模式",
        "deliverability_ai.badge.heuristic": "离线规则清理",
        "deliverability_ai.badge.cached": "已缓存",

        // AI Disabled / Privacy / Empty States
        "deliverability_ai.disabled.title": "未启用 AI 服务 — 当前展示本地确定性降噪改写",
        "deliverability_ai.disabled.subtitle": "在「设置 → AI」配置本地或云端 Responses API 后，可获得双语文化诊断与母语级反垃圾重写。",
        "deliverability_ai.privacy.blocked_title": "已开启仅本地隐私保护 — 已拦截云端 AI 外发",
        "deliverability_ai.privacy.blocked_subtitle": "当前写信启用了仅本地模式且配置为远端端点。请在「设置 → AI」切换为本地模型端点后再调用。",
        "deliverability_ai.disabled.open_settings": "打开 AI 设置",
        "deliverability_ai.empty.title": "草稿内容为空",
        "deliverability_ai.empty.subtitle": "请先输入主题或正文，或载入包含典型垃圾词的演示草稿进行测试。",
        "deliverability_ai.empty.load_demo": "载入高风险演示草稿",
        "deliverability_ai.loading": "正在执行双语反垃圾诊断并计算 3 种改写方案的真实雷达评分…",

        // Diagnosis Section
        "deliverability_ai.diagnosis.title": "双语触发词与跨文化语气诊断",
        "deliverability_ai.diagnosis.detected_lang": "识别语种：%@",
        "deliverability_ai.diagnosis.findings_count": "检出 %lld 项",
        "deliverability_ai.diagnosis.zero_findings": "无高危触发词",
        "deliverability_ai.diagnosis.tip_prefix": "建议：%@",

        // Variant Selector & Score Delta
        "deliverability_ai.variants.section_title": "反垃圾安全改写方案（由本地雷达实测评分）",
        "deliverability_ai.variants.remaining_signals": "剩余 %lld 项信号",
        "deliverability_ai.variants.zero_signals": "0 项风险 · 送达良好",
        "deliverability_ai.variants.delta_fmt": "%lld → %lld (%@%lld)",

        // Preview Workspace
        "deliverability_ai.preview.subject_label": "改写后主题",
        "deliverability_ai.preview.body_label": "改写后正文（应用时自动保留邮件签名）",
        "deliverability_ai.preview.rationale_prefix": "改写思路：%@",

        // Fact Preservation Guard
        "deliverability_ai.facts.title": "关键事实防丢失守卫",
        "deliverability_ai.facts.none": "原草稿中未提取到金额、日期、链接或编号",
        "deliverability_ai.facts.all_pass": "%lld / %lld 项事实完整保留",
        "deliverability_ai.facts.missing_warn": "缺失 %lld 项：%@",

        // Short-Link Remediation Helper
        "deliverability_ai.shortlink.title": "替换短链接",
        "deliverability_ai.shortlink.subtitle": "将短链替换为官方主域名完整链接，可立即消除剩余反垃圾扣分。",
        "deliverability_ai.shortlink.placeholder": "粘贴主域名完整链接，如 https://docs.your-domain.com/...",
        "deliverability_ai.shortlink.apply": "立即替换",

        // Mother-Tongue Back-Translation
        "deliverability_ai.back_translation.title": "母语回译核验",
        "deliverability_ai.back_translation.refresh": "刷新回译",
        "deliverability_ai.back_translation.refreshing": "回译中…",
        "deliverability_ai.back_translation.empty": "点击「刷新回译」将改写结果译回界面语言，核对诉求与礼貌度是否走样。",
        "deliverability_ai.back_translation.same_lang_note": "改写语种与当前界面语言（%@）一致，可直接应用或按需手动回译核验。",

        // Footer Actions
        "deliverability_ai.footer.signature_note": "应用改写时将自动保留末尾签名，并支持一键撤销。",
        "deliverability_ai.action.copy": "复制改写",
        "deliverability_ai.action.copied": "已复制",
        "deliverability_ai.action.apply": "应用主题与正文",
        "deliverability_ai.action.undo": "撤销上次 AI 改写",
        "deliverability_ai.error.prefix": "教练请求失败：%@",
    ]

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
