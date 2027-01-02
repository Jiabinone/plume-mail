import Foundation

/// Self-contained English and Simplified Chinese localization dictionary for
/// Outbound Link AI Bilingual Destination Auditor & Safe-Click Clearance Studio.
public enum LinkInspectorAiL10n: Sendable {
    public static let enTable: [String: String] = [
        "link_ai.pill.title": "AI Audit",
        "link_ai.pill.help": "Toggle AI bilingual link clearance & parameter privacy drawer",

        "link_ai.drawer.title": "AI Link Clearance",
        "link_ai.drawer.subtitle": "Zero-network destination & param audit",
        "link_ai.drawer.risky_count": "%lld flagged",
        "link_ai.drawer.exposure_count": "%lld param leaks",
        "link_ai.drawer.no_red_flags": "No structural red flags detected locally",
        "link_ai.drawer.open_studio": "Open AI Link Auditor",
        "link_ai.drawer.hide": "Hide",

        "link_ai.sheet.title": "AI Outbound Link Clearance Studio",
        "link_ai.sheet.subtitle": "Bilingual destination forensics, parameter leak decoder & safe sender verification",
        "link_ai.sheet.privacy_badge": "Zero-Network Audit (Never Pings URLs)",
        "link_ai.sheet.close": "Close",
        "link_ai.sheet.target_lang": "Audit Lang",
        "link_ai.sheet.bilingual_toggle": "Side-by-Side Bilingual",
        "link_ai.sheet.refresh": "Run Live AI",
        "link_ai.sheet.refreshing": "Auditing…",
        "link_ai.sheet.copy_report": "Copy MD Report",
        "link_ai.sheet.copied_report": "Report Copied",
        "link_ai.sheet.stats_line": "%lld audited · %lld flagged · %lld param exposures",
        "link_ai.sheet.sender_label": "Sender: %@",
        "link_ai.sheet.ai_disabled_notice": "Live AI is disabled in Settings. Showing zero-network local forensics.",
        "link_ai.sheet.open_ai_settings": "AI Settings",
        "link_ai.sheet.filter_all": "All (%lld)",
        "link_ai.sheet.filter_flagged": "Flagged (%lld)",

        "link_ai.badge.cached": "Cached 6h",
        "link_ai.badge.demo": "Demo",
        "link_ai.badge.heuristic": "Local Forensics",
        "link_ai.badge.live": "Live AI",

        "link_ai.verdict.safe": "Safe to Open",
        "link_ai.verdict.verify_first": "Verify First",
        "link_ai.verdict.suspicious": "Suspicious",
        "link_ai.verdict.do_not_click": "Do Not Click",

        "link_ai.verdict_detail.safe": "Destination matches expected domain with no deceptive redirects.",
        "link_ai.verdict_detail.verify_first": "Uses third-party redirect, tracking tokens, or sensitive action paths.",
        "link_ai.verdict_detail.suspicious": "Sender mismatch, insecure transport, or hidden redirect target detected.",
        "link_ai.verdict_detail.do_not_click": "High-confidence spoofed anchor, homograph host, or risky credential lure.",

        "link_ai.pii.email_hash_or_literal": "Email / Identity Hash",
        "link_ai.pii.campaign_tracker": "Campaign Tracker",
        "link_ai.pii.session_or_auth_token": "Session / Auth Token",
        "link_ai.pii.nested_redirect": "Nested Redirect",
        "link_ai.pii.user_identifier": "User Identifier",

        "link_ai.card.anchor_label": "Anchor",
        "link_ai.card.target_label": "Destination",
        "link_ai.card.defanged_tag": "Defanged",
        "link_ai.card.sender_mismatch": "Sender ≠ Host",
        "link_ai.card.intent_label": "Destination & Intent",
        "link_ai.card.bilingual_counterpart": "Bilingual Counterpart",
        "link_ai.card.alignment_label": "Anchor vs. Target Check",
        "link_ai.card.params_label": "Query Parameters & Privacy",
        "link_ai.card.safe_action_label": "Safe Alternative",
        "link_ai.card.nested_redirect_badge": "Redirects → %@",
        "link_ai.card.sensitive_path_badge": "Sensitive Path: %@",
        "link_ai.card.copy_clean": "Copy Clean URL",
        "link_ai.card.copy_defanged": "Copy Defanged",
        "link_ai.card.copied": "Copied",
        "link_ai.guard.unlock_copy": "Unlock Risky Copy",
        "link_ai.guard.confirm_copy": "Confirm Copy Risky URL",
        "link_ai.guard.do_not_click_note": "Direct URL copy locked for Do Not Click links. Copy defanged reference or verify first.",

        "link_ai.reply.header": "Cross-Language Sender Verification Lab",
        "link_ai.reply.subtitle": "Out-of-band link confirmation with auto-defanged URLs (hxxps://)",
        "link_ai.reply.tone_label": "Tone",
        "link_ai.reply.lang_label": "Sender Lang",
        "link_ai.reply.lang_auto": "Auto (%@)",
        "link_ai.reply.glossary_badge": "%lld glossary terms",
        "link_ai.reply.generate": "Draft Verification",
        "link_ai.reply.regenerate": "Regenerate",
        "link_ai.reply.generating": "Drafting…",
        "link_ai.reply.subject_label": "Subject",
        "link_ai.reply.body_label": "Verification Draft (Defanged URLs)",
        "link_ai.reply.back_translation_label": "Back-Translation (%@)",
        "link_ai.reply.copy": "Copy Reply",
        "link_ai.reply.copied": "Reply Copied",
        "link_ai.reply.open_compose": "Open in Compose",

        "link_ai.tone.polite_vendor_check": "Polite Vendor Check",
        "link_ai.tone.security_escalation": "Security Escalation",
        "link_ai.tone.concise_confirm": "Concise Confirm",

        "link_ai.fact_guard.passed": "Fact Guard Passed · URLs Defanged",
        "link_ai.fact_guard.warning": "Fact Guard: %lld check(s)",
        "link_ai.fact_guard.unredacted_url": "Auto-defanged raw URLs",
        "link_ai.fact_guard.missing_tokens": "Missing refs: %@",
        "link_ai.fact_guard.glossary_ok": "%lld glossary intact",
        "link_ai.fact_guard.currency_shift": "Currency shift: %@",

        "link_ai.state.empty_links": "No outbound HTTP(S) links were found in this message.",
        "link_ai.state.error_prefix": "AI fallback: %@",
    ]

    public static let zhHansTable: [String: String] = [
        "link_ai.pill.title": "AI 鉴证",
        "link_ai.pill.help": "展开或收起 AI 双语外链安全核验与参数隐私抽屉",

        "link_ai.drawer.title": "AI 外链安全核验",
        "link_ai.drawer.subtitle": "零联网目的地鉴证与参数解码",
        "link_ai.drawer.risky_count": "%lld 项告警",
        "link_ai.drawer.exposure_count": "%lld 处参数泄露",
        "link_ai.drawer.no_red_flags": "本地结构检查未发现高危异常",
        "link_ai.drawer.open_studio": "打开 AI 外链鉴证室",
        "link_ai.drawer.hide": "收起",

        "link_ai.sheet.title": "外链 AI 双语目的地鉴证与安全核验室",
        "link_ai.sheet.subtitle": "双语目的地意图解读、追踪/隐私参数解码及跨语言发件人安全核验",
        "link_ai.sheet.privacy_badge": "零联网鉴证（绝不主动访问外链）",
        "link_ai.sheet.close": "关闭",
        "link_ai.sheet.target_lang": "鉴证语言",
        "link_ai.sheet.bilingual_toggle": "双语对照",
        "link_ai.sheet.refresh": "运行实时 AI",
        "link_ai.sheet.refreshing": "鉴证中…",
        "link_ai.sheet.copy_report": "复制 MD 报告",
        "link_ai.sheet.copied_report": "已复制报告",
        "link_ai.sheet.stats_line": "已审计 %lld 条 · 告警 %lld 条 · 参数暴露 %lld 处",
        "link_ai.sheet.sender_label": "发件人：%@",
        "link_ai.sheet.ai_disabled_notice": "设置中尚未开启实时 AI，当前展示零联网本地取证结果。",
        "link_ai.sheet.open_ai_settings": "AI 设置",
        "link_ai.sheet.filter_all": "全部 (%lld)",
        "link_ai.sheet.filter_flagged": "异常告警 (%lld)",

        "link_ai.badge.cached": "缓存 6h",
        "link_ai.badge.demo": "演示",
        "link_ai.badge.heuristic": "本地取证",
        "link_ai.badge.live": "实时 AI",

        "link_ai.verdict.safe": "可安全打开",
        "link_ai.verdict.verify_first": "建议先核实",
        "link_ai.verdict.suspicious": "高度可疑",
        "link_ai.verdict.do_not_click": "禁止点击",

        "link_ai.verdict_detail.safe": "目标域名与预期一致，未发现欺骗性重定向或敏感风险。",
        "link_ai.verdict_detail.verify_first": "包含第三方跳转、身份追踪参数或敏感操作路径。",
        "link_ai.verdict_detail.suspicious": "存在发件域名不匹配、明文传输或隐藏跳转目标。",
        "link_ai.verdict_detail.do_not_click": "高度疑似锚文本域名伪装、同形异义域名或高危凭据钓鱼。",

        "link_ai.pii.email_hash_or_literal": "邮箱 / 身份哈希",
        "link_ai.pii.campaign_tracker": "营销归因追踪",
        "link_ai.pii.session_or_auth_token": "会话 / 鉴权令牌",
        "link_ai.pii.nested_redirect": "嵌套重定向",
        "link_ai.pii.user_identifier": "用户身份标识",

        "link_ai.card.anchor_label": "锚文本",
        "link_ai.card.target_label": "真实目的地",
        "link_ai.card.defanged_tag": "已脱敏防误点",
        "link_ai.card.sender_mismatch": "发件域 ≠ 目标域",
        "link_ai.card.intent_label": "目的地与意图解析",
        "link_ai.card.bilingual_counterpart": "双语对照译文",
        "link_ai.card.alignment_label": "锚文本与目标一致性",
        "link_ai.card.params_label": "查询参数与隐私暴露",
        "link_ai.card.safe_action_label": "安全替代建议",
        "link_ai.card.nested_redirect_badge": "嵌套跳转 → %@",
        "link_ai.card.sensitive_path_badge": "敏感路径：%@",
        "link_ai.card.copy_clean": "复制净化链接",
        "link_ai.card.copy_defanged": "复制防误点链接",
        "link_ai.card.copied": "已复制",
        "link_ai.guard.unlock_copy": "解锁高危复制",
        "link_ai.guard.confirm_copy": "确认复制高危链接",
        "link_ai.guard.do_not_click_note": "“禁止点击”链接默认锁定直链复制；可复制脱敏引用或先向发件人核实。",

        "link_ai.reply.header": "跨语言发件人安全核验回复工坊",
        "link_ai.reply.subtitle": "向发件人带外核实链接真伪，高危 URL 自动脱敏（hxxps://）绝不回传可点击毒链",
        "link_ai.reply.tone_label": "语气",
        "link_ai.reply.lang_label": "发件人语言",
        "link_ai.reply.lang_auto": "自动 (%@)",
        "link_ai.reply.glossary_badge": "术语表 %lld 条",
        "link_ai.reply.generate": "生成核验草稿",
        "link_ai.reply.regenerate": "重新生成",
        "link_ai.reply.generating": "起草中…",
        "link_ai.reply.subject_label": "邮件主题",
        "link_ai.reply.body_label": "核验回复正文（链接已脱敏）",
        "link_ai.reply.back_translation_label": "母语回译核对（%@）",
        "link_ai.reply.copy": "复制核验回复",
        "link_ai.reply.copied": "已复制回复",
        "link_ai.reply.open_compose": "在写信窗口打开",

        "link_ai.tone.polite_vendor_check": "礼貌向供应商核实",
        "link_ai.tone.security_escalation": "安全升级询问",
        "link_ai.tone.concise_confirm": "简明快速确认",

        "link_ai.fact_guard.passed": "事实守卫通过 · 链接已安全脱敏",
        "link_ai.fact_guard.warning": "事实守卫：%lld 项提示",
        "link_ai.fact_guard.unredacted_url": "已自动脱敏原始链接",
        "link_ai.fact_guard.missing_tokens": "缺失参考标识：%@",
        "link_ai.fact_guard.glossary_ok": "%lld 条术语已对齐",
        "link_ai.fact_guard.currency_shift": "币种变化：%@",

        "link_ai.state.empty_links": "当前邮件中未检测到 HTTP(S) 外链。",
        "link_ai.state.error_prefix": "AI 已回退本地分析：%@",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        let pattern = string(key, localeCode: localeCode)
        return String(format: pattern, locale: locale, arguments: args)
    }
}
