import Foundation

/// Complete English and Simplified Chinese localization tables for
/// AI Background Pre-Translation & Smart Triage Autopilot + Daily Budget Guard Studio.
public enum AiAutopilotStudioL10n: Sendable {
    public static let enTable: [String: String] = [
        // Settings Card
        "card.title": "AI Background Autopilot & Budget Guard",
        "card.footer": "Silently pre-translates unread foreign mail into local SQLite cache and triages new inbox messages within strict daily call/token caps and domain privacy exclusions.",
        "card.badge.demo": "Demo Autopilot",
        "card.action.open_studio": "Open Autopilot & Budget Studio",
        "card.action.run_now": "Run Cycle",
        "card.action.running": "Running…",
        "card.action.refresh": "Refresh autopilot & budget status",
        "card.gauge.calls": "Daily AI Calls",
        "card.gauge.tokens": "Daily Token Budget",
        "card.kpi.warmed": "Warmed Today",
        "card.kpi.pending": "Pending Queue",
        "card.kpi.privacy": "Privacy Skipped",
        "card.run_notice": "Autopilot cycle completed: %1$lld warmed, %2$lld classified.",
        "card.run_capped": "Autopilot halted: daily AI budget cap reached.",
        "card.run_idle": "No eligible unread candidates to process right now.",

        // Status & Budget Health
        "status.active": "Autopilot On",
        "status.standby": "Paused",
        "status.budget_capped": "Budget Capped",
        "budget.health.healthy": "Within Budget",
        "budget.health.caution": "Near Cap",
        "budget.health.capped": "Cap Reached",
        "budget.remaining_calls": "%1$lld calls left",
        "budget.remaining_tokens": "%1$@ tokens left",

        // Studio Sheet Chrome
        "sheet.title": "AI Autopilot & Daily Budget Guard Studio",
        "sheet.subtitle": "Pre-warm foreign email translations, automate inbox triage, and enforce hard daily call/token limits",
        "sheet.done": "Done",
        "sheet.demo_banner": "Demo mode active: showing 4 multilingual candidates (JA/DE/FR/EN) with privacy exclusion and live budget gauges. Click Run Cycle Now to warm cache entries without spending real quota.",

        // Dashboard Section
        "dashboard.section_title": "Today's Budget Guard & Queue Overview",
        "dashboard.calls_value": "%1$lld / %2$lld calls",
        "dashboard.tokens_value": "%1$@ / %2$@ tokens",
        "dashboard.last_run": "Last run %1$@",
        "dashboard.never_run": "No cycle run today",

        // Policy Section
        "policy.section_title": "Autopilot Rules & Daily Budget Caps",
        "policy.enable": "Enable Background AI Autopilot",
        "policy.pretranslate": "Pre-translate Unread Foreign Emails",
        "policy.auto_classify": "Auto-classify Uncategorized Inbox Mail",
        "policy.vip_primary_only": "VIP & Primary Mail Only (Skip Promotions)",
        "policy.daily_call_cap": "Daily Call Cap",
        "policy.daily_call_cap_hint": "Hard daemon circuit-stop once today's total AI calls hit this ceiling",
        "policy.daily_call_value": "%1$lld / day",
        "policy.daily_token_cap": "Daily Token Cap",
        "policy.daily_token_cap_hint": "Stops background autopilot immediately when cumulative daily tokens reach cap",
        "policy.daily_token_value": "%1$@ / day",
        "policy.max_per_tick": "Per-Cycle Batch Throttle",
        "policy.max_per_tick_hint": "Maximum emails processed per maintenance tick to keep latency gentle",
        "policy.max_per_tick_value": "%1$lld / tick",
        "policy.excluded_domains": "Excluded Sensitive Sender Domains",
        "policy.excluded_domains_hint": "Emails from these domains (and subdomains) are strictly skipped by background AI",
        "policy.excluded_placeholder": "e.g. bank.example.com or legal.internal",
        "policy.excluded_add": "Add Domain",
        "policy.excluded_empty": "No excluded domains configured yet.",
        "policy.excluded_invalid": "Enter a valid domain such as legal.internal or bank.example.com.",

        // Tabs & Workspace Actions
        "tab.dry_run": "Zero-Cost Dry-Run (%1$lld)",
        "tab.timeline": "Activity Timeline (%1$lld)",
        "workspace.action.run_now": "Run Cycle Now",
        "workspace.action.running": "Running Cycle…",
        "workspace.action.refresh_dry_run": "Refresh Dry-Run",
        "workspace.action.clear_log": "Clear Log",
        "workspace.action.clearing": "Clearing…",
        "workspace.dry_run_summary": "%1$lld eligible · est. %2$@ tokens (0 tokens spent on preview)",
        "workspace.dry_run_empty": "No unread inbox candidates matched the current autopilot filters.",
        "workspace.timeline_empty": "No background autopilot runs recorded yet.",
        "workspace.log_cleared": "Cleared %1$lld autopilot activity entries.",
        "workspace.est_tokens": "~%1$@ tok",

        // Candidate Status Badges
        "candidate.status.eligible_translate": "Ready · Translate",
        "candidate.status.eligible_classify": "Ready · Triage",
        "candidate.status.skipped_cached": "Cached · Skip",
        "candidate.status.skipped_same_language": "Same Lang · Skip",
        "candidate.status.skipped_excluded_domain": "Privacy · Skip",
        "candidate.status.skipped_budget_cap": "Budget Capped",

        // Run Entry Actions & Outcomes
        "run.action.pretranslate": "Pre-Translate",
        "run.action.classify": "Smart Triage",
        "run.action.skip": "Guard Skip",
        "run.outcome.warmed": "Warmed",
        "run.outcome.classified": "Classified",
        "run.outcome.skipped": "Skipped",
        "run.outcome.budget_capped": "Budget Cap",
        "run.outcome.error": "Error",

        // Footer
        "footer.status.unsaved": "Unsaved autopilot & budget changes",
        "footer.status.saved": "Autopilot & budget policy saved to daemon",
        "footer.status.ready": "Budget caps are enforced locally by the Rust daemon",
        "footer.action.save": "Save Autopilot Policy",
        "footer.action.saving": "Saving…",
        "footer.save_failed": "Failed to save autopilot policy: %1$@",

        // Time Helpers
        "time.just_now": "just now",
        "time.secs_ago": "%1$llds ago",
        "time.mins_ago": "%1$lldm ago",
        "time.hours_ago": "%1$lldh ago",
    ]

    public static let zhHansTable: [String: String] = [
        // Settings Card
        "card.title": "AI 后台预翻译自动驾驶与预算护栏",
        "card.footer": "在每日调用次数与 Token 硬上限护栏内，静默预热外语未读邮件译文至本地 SQLite 缓存并完成智能分拣，严格跳过隐私排除域名。",
        "card.badge.demo": "演示自动驾驶",
        "card.action.open_studio": "打开自动驾驶与预算护栏工作室",
        "card.action.run_now": "立即预热一轮",
        "card.action.running": "预热中…",
        "card.action.refresh": "刷新自动驾驶与预算状态",
        "card.gauge.calls": "今日 AI 调用预算",
        "card.gauge.tokens": "今日 Token 预算",
        "card.kpi.warmed": "今日已预热",
        "card.kpi.pending": "待预热队列",
        "card.kpi.privacy": "隐私域跳过",
        "card.run_notice": "本轮预热完成：已预热 %1$lld 封译文，智能分拣 %2$lld 封。",
        "card.run_capped": "已触发每日 AI 预算熔断上限，自动停止执行。",
        "card.run_idle": "当前没有待处理的未读候选邮件。",

        // Status & Budget Health
        "status.active": "自动驾驶已开启",
        "status.standby": "已暂停",
        "status.budget_capped": "今日预算已熔断",
        "budget.health.healthy": "预算充裕",
        "budget.health.caution": "接近上限",
        "budget.health.capped": "已达硬上限",
        "budget.remaining_calls": "剩余 %1$lld 次",
        "budget.remaining_tokens": "剩余 %1$@ tokens",

        // Studio Sheet Chrome
        "sheet.title": "AI 自动驾驶与每日预算护栏工作室",
        "sheet.subtitle": "静默预热外语邮件译文、自动执行智能分拣，并通过每日调用/Token 硬上限与域名黑名单严控开销与隐私",
        "sheet.done": "完成",
        "sheet.demo_banner": "演示模式已启用：下方展示 4 封日/德/法/英多语种演示候选（含隐私域排除与已缓存跳过）。点击「立即预热一轮」即可实时观察预算进度与日志增长，零真实额度消耗。",

        // Dashboard Section
        "dashboard.section_title": "今日预算护栏与队列总览",
        "dashboard.calls_value": "%1$lld / %2$lld 次",
        "dashboard.tokens_value": "%1$@ / %2$@ tokens",
        "dashboard.last_run": "最近执行 %1$@",
        "dashboard.never_run": "今日尚未执行",

        // Policy Section
        "policy.section_title": "自动驾驶策略与每日预算护栏",
        "policy.enable": "开启后台 AI 自动驾驶",
        "policy.pretranslate": "自动预翻译外语未读邮件（写入本地缓存）",
        "policy.auto_classify": "自动运行收件箱 AI 智能分拣",
        "policy.vip_primary_only": "仅处理 VIP 与聚焦重要邮件（跳过推广群发）",
        "policy.daily_call_cap": "每日 AI 调用次数上限",
        "policy.daily_call_cap_hint": "当日累计调用达到上限后，Daemon 立即熔断停止后台任务",
        "policy.daily_call_value": "%1$lld 次/天",
        "policy.daily_token_cap": "每日 Token 消耗上限",
        "policy.daily_token_cap_hint": "当日累计 Token 触顶后强制停机，绝不超支",
        "policy.daily_token_value": "%1$@ /天",
        "policy.max_per_tick": "单次维护周期批处理上限",
        "policy.max_per_tick_hint": "每轮温和节流处理的最大邮件数，避免瞬时并发突发",
        "policy.max_per_tick_value": "%1$lld 封/轮",
        "policy.excluded_domains": "隐私敏感发件域名排除名单",
        "policy.excluded_domains_hint": "命中以下域名（含子域名）的邮件绝不送入后台 AI 处理",
        "policy.excluded_placeholder": "例如 bank.example.com 或 legal.internal",
        "policy.excluded_add": "添加域名",
        "policy.excluded_empty": "暂未配置隐私排除域名。",
        "policy.excluded_invalid": "请输入有效域名，例如 legal.internal 或 bank.example.com。",

        // Tabs & Workspace Actions
        "tab.dry_run": "零成本 Dry-Run 预演 (%1$lld)",
        "tab.timeline": "近期活动时间线 (%1$lld)",
        "workspace.action.run_now": "立即预热一轮",
        "workspace.action.running": "正在预热…",
        "workspace.action.refresh_dry_run": "刷新预演",
        "workspace.action.clear_log": "清空日志",
        "workspace.action.clearing": "正在清空…",
        "workspace.dry_run_summary": "待处理 %1$lld 封 · 预估 %2$@ tokens（预演本身 0 Token 消耗）",
        "workspace.dry_run_empty": "当前策略下暂无符合条件的未读收件箱候选邮件。",
        "workspace.timeline_empty": "暂无后台自动驾驶运行记录。",
        "workspace.log_cleared": "已清空 %1$lld 条自动驾驶运行日志。",
        "workspace.est_tokens": "约 %1$@ tok",

        // Candidate Status Badges
        "candidate.status.eligible_translate": "待预翻译",
        "candidate.status.eligible_classify": "待智能分拣",
        "candidate.status.skipped_cached": "已缓存跳过",
        "candidate.status.skipped_same_language": "同语种跳过",
        "candidate.status.skipped_excluded_domain": "隐私域排除",
        "candidate.status.skipped_budget_cap": "预算已熔断",

        // Run Entry Actions & Outcomes
        "run.action.pretranslate": "后台预翻译",
        "run.action.classify": "智能分拣",
        "run.action.skip": "护栏跳过",
        "run.outcome.warmed": "已预热",
        "run.outcome.classified": "已分拣",
        "run.outcome.skipped": "已跳过",
        "run.outcome.budget_capped": "预算熔断",
        "run.outcome.error": "执行失败",

        // Footer
        "footer.status.unsaved": "有未保存的自动驾驶与预算护栏改动",
        "footer.status.saved": "自动驾驶与预算护栏策略已保存至守护进程",
        "footer.status.ready": "所有每日预算硬上限均由本地 Rust 守护进程强制执行",
        "footer.action.save": "保存自动驾驶策略",
        "footer.action.saving": "正在保存…",
        "footer.save_failed": "保存自动驾驶策略失败：%1$@",

        // Time Helpers
        "time.just_now": "刚刚",
        "time.secs_ago": "%1$lld 秒前",
        "time.mins_ago": "%1$lld 分钟前",
        "time.hours_ago": "%1$lld 小时前",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }
}
