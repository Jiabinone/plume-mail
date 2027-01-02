import Foundation

/// Complete English (`en`) and Simplified Chinese (`zh-Hans`) localization dictionary
/// for the Focus Mode AI Bilingual Policy Architect, Breakthrough Simulator & Status Composer Studio.
public enum FocusPolicyAiL10n: Sendable {
    public static let en: [String: String] = [
        // Provenance badges
        "focus_policy_ai.source.ai": "Live AI",
        "focus_policy_ai.source.local": "Local Scan",
        "focus_policy_ai.source.demo": "Demo",

        // Studio tabs
        "focus_policy_ai.tab.architect": "Policy Architect",
        "focus_policy_ai.tab.simulator": "Breakthrough Simulator",
        "focus_policy_ai.tab.status": "Bilingual Status",

        // Personas
        "focus_policy_ai.persona.deep_coding.title": "Deep Coding",
        "focus_policy_ai.persona.deep_coding.subtitle": "90m zero-noise · Prod outages only",
        "focus_policy_ai.persona.deep_coding.prompt": "Deep coding sprint for 90 minutes. Mute newsletters, marketing, and FYI threads. Enable quiet hours 21:30–08:30, keep OTP and VIP breakthroughs on, and flag any production outage or Sev-1 incident in any language.",
        "focus_policy_ai.persona.cross_border_deal_sprint.title": "Cross-Border Deal",
        "focus_policy_ai.persona.cross_border_deal_sprint.subtitle": "50m sprint · Contracts & wire approvals",
        "focus_policy_ai.persona.cross_border_deal_sprint.prompt": "Cross-border closing sprint: quiet hours 20:00–08:00 and quiet weekends, hide unread badges, allow VIP & OTP, and always break through for Tokyo or Berlin contract deadlines, redlines, and urgent finance approvals across EN/JA/DE/ZH.",
        "focus_policy_ai.persona.after_hours_timezone_shield.title": "After-Hours Shield",
        "focus_policy_ai.persona.after_hours_timezone_shield.subtitle": "20:00–08:00 + weekends · Urgent only",
        "focus_policy_ai.persona.after_hours_timezone_shield.prompt": "Protect evenings after 20:00 until 08:00 and all day on weekends. Suppress routine updates and digests, hide unread badges, keep OTP and VIP breakthroughs enabled for urgent executive or incident escalations.",
        "focus_policy_ai.persona.travel_low_bandwidth.title": "Travel Shield",
        "focus_policy_ai.persona.travel_low_bandwidth.subtitle": "Flight/transit · Boarding, OTP & VIP",
        "focus_policy_ai.persona.travel_low_bandwidth.prompt": "Traveling across timezones with low bandwidth: quiet hours 22:00–07:30, hide unread badges, allow OTP and VIP senders, and let flight gate changes, hotel check-in codes, or urgent client escalations break through.",

        // Decisions
        "focus_policy_ai.decision.break_through": "Break Through",
        "focus_policy_ai.decision.edge_case_alert": "Edge-Case Risk",
        "focus_policy_ai.decision.hold_safely": "Held Safely",

        // Popover entry strip
        "focus_policy_ai.entry.title": "AI Policy Architect",
        "focus_policy_ai.entry.subtitle": "Compile NL focus rules, test foreign breakthrough risk & draft status",
        "focus_policy_ai.entry.risk_pill": "%lld Risk",
        "focus_policy_ai.entry.safe_pill": "Audited",
        "focus_policy_ai.entry.quick_drawer": "Quick Compile",
        "focus_policy_ai.entry.hide_drawer": "Hide Quick",
        "focus_policy_ai.entry.open_studio": "Open AI Studio",
        "focus_policy_ai.entry.undo_active": "Undo AI Policy",

        // Inline popover quick drawer
        "focus_policy_ai.drawer.title": "Quick Policy & Breakthrough Check",
        "focus_policy_ai.drawer.persona_label": "1-TAP PERSONA COMPILE",
        "focus_policy_ai.drawer.compiling": "Compiling Focus policy…",
        "focus_policy_ai.drawer.preview_quiet": "Quiet %@",
        "focus_policy_ai.drawer.preview_quiet_off": "Quiet Off",
        "focus_policy_ai.drawer.preview_weekends": "Weekends",
        "focus_policy_ai.drawer.preview_vip": "VIP On",
        "focus_policy_ai.drawer.preview_otp": "OTP On",
        "focus_policy_ai.drawer.preview_badges": "Hide Badges",
        "focus_policy_ai.drawer.apply": "Apply Policy",
        "focus_policy_ai.drawer.applied": "Applied",
        "focus_policy_ai.drawer.undo": "Revert",
        "focus_policy_ai.drawer.risk_line": "%lld non-VIP urgent foreign thread(s) would be held by static rules",
        "focus_policy_ai.drawer.safe_line": "No missed urgent breakthroughs across %lld recent messages",
        "focus_policy_ai.drawer.inspect_sim": "Inspect",
        "focus_policy_ai.drawer.open_status": "Status Notice",

        // Studio chrome
        "focus_policy_ai.studio.title": "Focus Mode AI Policy Studio",
        "focus_policy_ai.studio.subtitle": "Design semantic focus schedules, simulate cross-language breakthroughs, and compose timezone-safe return notices.",
        "focus_policy_ai.studio.ai_off_banner": "AI is disabled in Settings — showing fast local heuristic analysis. Enable AI for full cross-language synthesis.",
        "focus_policy_ai.studio.open_ai_settings": "AI Settings",
        "focus_policy_ai.studio.close": "Done",
        "focus_policy_ai.studio.focus_active": "Focus Active",
        "focus_policy_ai.studio.focus_idle": "Focus Ready",

        // Tab 1: Policy Architect
        "focus_policy_ai.architect.goal_label": "DESCRIBE YOUR FOCUS POLICY (EN / 中文 / 日本語)",
        "focus_policy_ai.architect.goal_placeholder": "e.g., Block newsletters after 20:00 and all weekend, but always break through for Tokyo contract deadlines or production outages...",
        "focus_policy_ai.architect.compile_cta": "Compile Policy",
        "focus_policy_ai.architect.compiling": "Compiling…",
        "focus_policy_ai.architect.diff_header": "COMPILED SCHEDULE & TOGGLE DIFF",
        "focus_policy_ai.architect.diff_current": "Current",
        "focus_policy_ai.architect.diff_proposed": "Proposed",
        "focus_policy_ai.architect.diff_unchanged": "Unchanged",
        "focus_policy_ai.architect.diff_changed": "Updated",
        "focus_policy_ai.architect.row.quiet_hours": "Daily Quiet Hours",
        "focus_policy_ai.architect.row.weekends": "Weekend All-Day Quiet",
        "focus_policy_ai.architect.row.vip": "VIP Breakthrough",
        "focus_policy_ai.architect.row.otp": "OTP Breakthrough",
        "focus_policy_ai.architect.row.badges": "Hide Unread Badges",
        "focus_policy_ai.architect.row.preset": "Recommended Session",
        "focus_policy_ai.architect.semantic_header": "SEMANTIC TOPIC RULES",
        "focus_policy_ai.architect.rule.breakthrough": "Break Through",
        "focus_policy_ai.architect.rule.suppress": "Suppress",
        "focus_policy_ai.architect.warnings_header": "POLICY RISK GUARDRAILS",
        "focus_policy_ai.architect.apply_btn": "Apply Policy to Focus Mode",
        "focus_policy_ai.architect.apply_and_start": "Apply & Start %@",
        "focus_policy_ai.architect.revert_btn": "Revert Previous Config",
        "focus_policy_ai.architect.undo_banner": "Policy applied. You can restore your previous Focus configuration anytime.",
        "focus_policy_ai.architect.state_on": "On",
        "focus_policy_ai.architect.state_off": "Off",
        "focus_policy_ai.architect.toast_applied": "Applied AI Focus policy",
        "focus_policy_ai.architect.toast_reverted": "Reverted to previous Focus config",

        // Tab 2: Breakthrough Simulator
        "focus_policy_ai.sim.target_lang": "Briefing Language",
        "focus_policy_ai.sim.run_audit": "Run AI Audit",
        "focus_policy_ai.sim.auditing": "Auditing…",
        "focus_policy_ai.sim.kpi.audited": "Audited",
        "focus_policy_ai.sim.kpi.breakthrough": "Break Through",
        "focus_policy_ai.sim.kpi.edge_risk": "Edge-Case Alerts",
        "focus_policy_ai.sim.kpi.held": "Held Safely",
        "focus_policy_ai.sim.filter.all": "All (%lld)",
        "focus_policy_ai.sim.filter.edge": "Edge-Case Alerts (%lld)",
        "focus_policy_ai.sim.filter.breakthrough": "Break Through (%lld)",
        "focus_policy_ai.sim.filter.held": "Held Safely (%lld)",
        "focus_policy_ai.sim.static_miss_badge": "Static rules would hold!",
        "focus_policy_ai.sim.urgency_label": "Urgency %lld",
        "focus_policy_ai.sim.promote_vip": "Promote to VIP",
        "focus_policy_ai.sim.vip_active": "VIP Active",
        "focus_policy_ai.sim.open_message": "Open Mail",
        "focus_policy_ai.sim.empty_filter": "No messages match this filter.",
        "focus_policy_ai.sim.toast_vip_promoted": "Promoted %@ to VIP for Focus breakthrough",

        // Tab 3: Bilingual Status Composer
        "focus_policy_ai.status.target_lang": "Recipient Language",
        "focus_policy_ai.status.session_preset": "Focus Duration",
        "focus_policy_ai.status.return_window": "Return Window",
        "focus_policy_ai.status.custom_note": "Optional Context Note",
        "focus_policy_ai.status.custom_note_placeholder": "e.g., Call me for Sev-1 incidents or urgent Q3 signing",
        "focus_policy_ai.status.generate_cta": "Compose Notice",
        "focus_policy_ai.status.generating": "Composing…",
        "focus_policy_ai.status.guard_passed": "Time-Fact Guard Passed",
        "focus_policy_ai.status.guard_warning": "Verify Timezone & Return Time",
        "focus_policy_ai.status.preserved_tokens": "Preserved:",
        "focus_policy_ai.status.email_section": "EMAIL AUTO-HOLD NOTICE",
        "focus_policy_ai.status.chat_section": "CHAT / SLACK STATUS LINE",
        "focus_policy_ai.status.target_col": "Target (%@)",
        "focus_policy_ai.status.back_col": "Back-Translation Check",
        "focus_policy_ai.status.copy_email": "Copy Email Notice",
        "focus_policy_ai.status.copy_chat": "Copy Status",
        "focus_policy_ai.status.draft_reply": "Draft Reply with Notice",
        "focus_policy_ai.status.copied_toast": "Copied bilingual notice to clipboard",
        "focus_policy_ai.status.draft_subject": "In Focus Mode — Back at %@",
    ]

    public static let zhHans: [String: String] = [
        // Provenance badges
        "focus_policy_ai.source.ai": "实时 AI",
        "focus_policy_ai.source.local": "本地预检",
        "focus_policy_ai.source.demo": "演示数据",

        // Studio tabs
        "focus_policy_ai.tab.architect": "策略架构师",
        "focus_policy_ai.tab.simulator": "穿透模拟器",
        "focus_policy_ai.tab.status": "双语状态声明",

        // Personas
        "focus_policy_ai.persona.deep_coding.title": "深度编码",
        "focus_policy_ai.persona.deep_coding.subtitle": "90 分钟静默 · 仅放行线上故障",
        "focus_policy_ai.persona.deep_coding.prompt": "开启 90 分钟深度编码专注。屏蔽周刊、营销与普通抄送邮件；每日 21:30–08:30 免打扰；保留 VIP 与验证码放行，并识别任意语种的线上故障或 Sev-1 告警。",
        "focus_policy_ai.persona.cross_border_deal_sprint.title": "跨境签约冲刺",
        "focus_policy_ai.persona.cross_border_deal_sprint.subtitle": "50 分钟冲刺 · 合同与财务审批穿透",
        "focus_policy_ai.persona.cross_border_deal_sprint.prompt": "跨境交易签约冲刺：20:00–08:00 免打扰且周末全天静默，隐藏未读角标，放行 VIP 与验证码，同时对中/英/日/德语中的东京或柏林合同截止、条款修订与紧急财务审批保持放行预警。",
        "focus_policy_ai.persona.after_hours_timezone_shield.title": "跨时区晚间护盾",
        "focus_policy_ai.persona.after_hours_timezone_shield.subtitle": "20:00–08:00 + 周末 · 仅限紧急升级",
        "focus_policy_ai.persona.after_hours_timezone_shield.prompt": "每天 20:00 至次日 08:00 以及周末全天开启免打扰，隐藏未读角标，屏蔽常规更新与汇总周刊，仅保留 VIP、验证码及高管紧急升级穿透。",
        "focus_policy_ai.persona.travel_low_bandwidth.title": "差旅低带宽护盾",
        "focus_policy_ai.persona.travel_low_bandwidth.subtitle": "航程中 · 放行登机、验证码与 VIP",
        "focus_policy_ai.persona.travel_low_bandwidth.prompt": "跨时区差旅低带宽模式：22:00–07:30 免打扰，隐藏未读角标，放行验证码与 VIP 发件人，重点关注航班变更、酒店入住码及紧急客户升级。",

        // Decisions
        "focus_policy_ai.decision.break_through": "允许穿透",
        "focus_policy_ai.decision.edge_case_alert": "漏放风险",
        "focus_policy_ai.decision.hold_safely": "安全暂存",

        // Popover entry strip
        "focus_policy_ai.entry.title": "AI 专注策略架构师",
        "focus_policy_ai.entry.subtitle": "自然语言编译策略、检测跨语种漏放风险与双语状态声明",
        "focus_policy_ai.entry.risk_pill": "%lld 项风险",
        "focus_policy_ai.entry.safe_pill": "已预检",
        "focus_policy_ai.entry.quick_drawer": "快捷编译",
        "focus_policy_ai.entry.hide_drawer": "收起快捷栏",
        "focus_policy_ai.entry.open_studio": "打开 AI 工作室",
        "focus_policy_ai.entry.undo_active": "撤销 AI 策略",

        // Inline popover quick drawer
        "focus_policy_ai.drawer.title": "快捷策略编译与穿透预检",
        "focus_policy_ai.drawer.persona_label": "一键场景模板编译",
        "focus_policy_ai.drawer.compiling": "正在编译专注策略…",
        "focus_policy_ai.drawer.preview_quiet": "免打扰 %@",
        "focus_policy_ai.drawer.preview_quiet_off": "免打扰关",
        "focus_policy_ai.drawer.preview_weekends": "周末静默",
        "focus_policy_ai.drawer.preview_vip": "VIP 放行",
        "focus_policy_ai.drawer.preview_otp": "OTP 放行",
        "focus_policy_ai.drawer.preview_badges": "隐藏角标",
        "focus_policy_ai.drawer.apply": "应用策略",
        "focus_policy_ai.drawer.applied": "已应用",
        "focus_policy_ai.drawer.undo": "撤销还原",
        "focus_policy_ai.drawer.risk_line": "发现 %lld 封非 VIP 紧急外语邮件可能被静态开关误拦截",
        "focus_policy_ai.drawer.safe_line": "最近 %lld 封邮件预检通过，暂无漏放风险",
        "focus_policy_ai.drawer.inspect_sim": "查看模拟",
        "focus_policy_ai.drawer.open_status": "双语声明",

        // Studio chrome
        "focus_policy_ai.studio.title": "专注模式 AI 双语策略工作室",
        "focus_policy_ai.studio.subtitle": "用自然语言编排免打扰规则、演练跨语种穿透风险，并生成零时区误差的双语状态声明。",
        "focus_policy_ai.studio.ai_off_banner": "设置中尚未开启 AI —— 当前展示本地极速启发式预检；开启 AI 后支持深度跨语种策略编译。",
        "focus_policy_ai.studio.open_ai_settings": "AI 设置",
        "focus_policy_ai.studio.close": "完成",
        "focus_policy_ai.studio.focus_active": "专注生效中",
        "focus_policy_ai.studio.focus_idle": "专注就绪",

        // Tab 1: Policy Architect
        "focus_policy_ai.architect.goal_label": "描述你的专注策略（支持中文 / English / 日本語）",
        "focus_policy_ai.architect.goal_placeholder": "例如：每天 20:00 后和周末全天拦截周刊与普通抄送，但对东京合同截止、线上故障和紧急财务审批始终放行…",
        "focus_policy_ai.architect.compile_cta": "AI 编译策略",
        "focus_policy_ai.architect.compiling": "正在编译…",
        "focus_policy_ai.architect.diff_header": "编译结果与当前配置对比",
        "focus_policy_ai.architect.diff_current": "当前配置",
        "focus_policy_ai.architect.diff_proposed": "建议策略",
        "focus_policy_ai.architect.diff_unchanged": "保持不变",
        "focus_policy_ai.architect.diff_changed": "将更新",
        "focus_policy_ai.architect.row.quiet_hours": "每日免打扰时段",
        "focus_policy_ai.architect.row.weekends": "周末全天免打扰",
        "focus_policy_ai.architect.row.vip": "VIP 发件人放行",
        "focus_policy_ai.architect.row.otp": "验证码 (OTP) 放行",
        "focus_policy_ai.architect.row.badges": "专注时隐藏未读角标",
        "focus_policy_ai.architect.row.preset": "推荐专注时长",
        "focus_policy_ai.architect.semantic_header": "语义主题规则",
        "focus_policy_ai.architect.rule.breakthrough": "强制关注",
        "focus_policy_ai.architect.rule.suppress": "静默屏蔽",
        "focus_policy_ai.architect.warnings_header": "策略护栏与风险提示",
        "focus_policy_ai.architect.apply_btn": "应用到专注模式",
        "focus_policy_ai.architect.apply_and_start": "应用并开启 %@",
        "focus_policy_ai.architect.revert_btn": "恢复原配置",
        "focus_policy_ai.architect.undo_banner": "新专注策略已生效，可随时一键恢复应用前的原始配置。",
        "focus_policy_ai.architect.state_on": "开启",
        "focus_policy_ai.architect.state_off": "关闭",
        "focus_policy_ai.architect.toast_applied": "已应用 AI 专注策略",
        "focus_policy_ai.architect.toast_reverted": "已恢复原专注模式配置",

        // Tab 2: Breakthrough Simulator
        "focus_policy_ai.sim.target_lang": "简报语种",
        "focus_policy_ai.sim.run_audit": "AI 穿透演练",
        "focus_policy_ai.sim.auditing": "演练中…",
        "focus_policy_ai.sim.kpi.audited": "已审计邮件",
        "focus_policy_ai.sim.kpi.breakthrough": "正常穿透",
        "focus_policy_ai.sim.kpi.edge_risk": "漏放预警",
        "focus_policy_ai.sim.kpi.held": "安全暂存",
        "focus_policy_ai.sim.filter.all": "全部 (%lld)",
        "focus_policy_ai.sim.filter.edge": "漏放预警 (%lld)",
        "focus_policy_ai.sim.filter.breakthrough": "允许穿透 (%lld)",
        "focus_policy_ai.sim.filter.held": "安全暂存 (%lld)",
        "focus_policy_ai.sim.static_miss_badge": "静态开关将误拦截！",
        "focus_policy_ai.sim.urgency_label": "紧急度 %lld",
        "focus_policy_ai.sim.promote_vip": "提升为 VIP",
        "focus_policy_ai.sim.vip_active": "已是 VIP",
        "focus_policy_ai.sim.open_message": "打开邮件",
        "focus_policy_ai.sim.empty_filter": "当前筛选条件下暂无邮件。",
        "focus_policy_ai.sim.toast_vip_promoted": "已将 %@ 提升为 VIP，专注期间自动穿透",

        // Tab 3: Bilingual Status Composer
        "focus_policy_ai.status.target_lang": "收件人语种",
        "focus_policy_ai.status.session_preset": "专注时长",
        "focus_policy_ai.status.return_window": "恢复回复时间",
        "focus_policy_ai.status.custom_note": "补充说明（可选）",
        "focus_policy_ai.status.custom_note_placeholder": "例如：如遇 Sev-1 故障或 Q3 紧急签约请直接致电",
        "focus_policy_ai.status.generate_cta": "生成双语声明",
        "focus_policy_ai.status.generating": "生成中…",
        "focus_policy_ai.status.guard_passed": "时间与时区校验通过",
        "focus_policy_ai.status.guard_warning": "请复核时间与时区表达",
        "focus_policy_ai.status.preserved_tokens": "已锁定时间锚点：",
        "focus_policy_ai.status.email_section": "邮件暂缓回复声明",
        "focus_policy_ai.status.chat_section": "即时通讯 / Slack 状态签名",
        "focus_policy_ai.status.target_col": "目标语种（%@）",
        "focus_policy_ai.status.back_col": "母语回译核对",
        "focus_policy_ai.status.copy_email": "复制邮件声明",
        "focus_policy_ai.status.copy_chat": "复制状态签名",
        "focus_policy_ai.status.draft_reply": "带入写信窗口",
        "focus_policy_ai.status.copied_toast": "已复制双语专注声明到剪贴板",
        "focus_policy_ai.status.draft_subject": "专注时段中 — 将于 %@ 恢复回复",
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
        let table = resolved == "zh-Hans" ? zhHans : en
        return table[key] ?? en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let template = string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }
}
