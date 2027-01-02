import Foundation

/// Complete English and Simplified Chinese localization tables for
/// AI Multi-Provider Fallback Cascade, Transient Retry & Circuit-Breaker Studio.
public enum AiResilienceL10n: Sendable {
    public static let enTable: [String: String] = [
        // Settings Card
        "card.title": "AI Resilience & Fallback Cascade",
        "card.footer": "Automatically retries transient 429/5xx bursts with exponential backoff, protects against provider outages with a circuit breaker, and fails over to a secondary API or local CLI.",
        "card.badge.demo": "Demo Telemetry",
        "card.action.open_studio": "Open Resilience Studio",
        "card.action.reset_circuit": "Reset Circuit",
        "card.action.refresh": "Refresh circuit status",
        "card.kpi.circuit": "Primary Circuit",
        "card.kpi.fallback": "Fallback Target",
        "card.kpi.retries": "Transient Retries",
        "card.kpi.failovers": "Failovers",
        "card.kpi.failures_sub": "%1$lld/%2$lld failures",
        "card.kpi.cooldown_sub": "Cooldown %1$@",
        "card.kpi.retry_budget_sub": "Budget %1$lldx · backoff",
        "card.kpi.fallback_active": "Active · %1$@",
        "card.kpi.fallback_standby": "Standby",
        "card.kpi.fallback_unconfigured": "Not Configured",
        "card.kpi.last_failover_sub": "Last %1$@",
        "card.kpi.ready_sub": "Auto-failover ready",

        // Health States
        "health.healthy": "Healthy",
        "health.degraded": "Degraded",
        "health.failover_active": "Failover Active",
        "circuit.closed": "Closed",
        "circuit.open": "Open",
        "circuit.half_open": "Half-Open",

        // Studio Sheet Chrome
        "sheet.title": "AI Resilience & Circuit-Breaker Studio",
        "sheet.subtitle": "Configure transient 429/5xx retry backoff, circuit breaker thresholds, and secondary failover cascade",
        "sheet.done": "Done",
        "sheet.demo_banner": "Demo mode active: telemetry displays simulated resilience counters and you can run an interactive 429 failover drill below without calling live APIs.",

        // Policy Section
        "policy.section_title": "Retry Budget & Circuit Breaker",
        "policy.max_retries": "Transient Retries (429 / 5xx)",
        "policy.max_retries_hint": "Backoff schedule: 350ms → 900ms → 1800ms with jitter",
        "policy.retries_value": "%1$lldx",
        "policy.threshold": "Circuit Trip Threshold",
        "policy.threshold_hint": "Open circuit after consecutive primary failures",
        "policy.threshold_value": "%1$lld failures",
        "policy.cooldown": "Circuit Cooldown Window",
        "policy.cooldown_hint": "Skip primary while open, then probe recovery in half-open state",

        // Fallback Provider Section
        "fallback.section_title": "Secondary Fallback Provider",
        "fallback.enable": "Enable Automatic Failover Cascade",
        "fallback.presets_label": "Quick Presets",
        "fallback.preset.local_ollama.title": "Local Ollama",
        "fallback.preset.local_ollama.subtitle": "127.0.0.1:11434 · zero key",
        "fallback.preset.local_cli.title": "Local CLI Agent",
        "fallback.preset.local_cli.subtitle": "ACP-first · offline ready",
        "fallback.preset.secondary_responses.title": "Secondary Responses API",
        "fallback.preset.secondary_responses.subtitle": "OpenAI /v1/responses",
        "fallback.preset.open_router.title": "OpenRouter Relay",
        "fallback.preset.open_router.subtitle": "Multi-model cloud backup",
        "fallback.backend": "Fallback Backend",
        "fallback.backend.api": "API Endpoint",
        "fallback.backend.cli": "Local CLI",
        "fallback.protocol": "API Protocol",
        "fallback.base_url": "Base URL",
        "fallback.base_url_placeholder": "http://127.0.0.1:11434/v1",
        "fallback.model": "Model ID",
        "fallback.model_placeholder": "e.g. qwen2.5:14b or gpt-4.1-mini",
        "fallback.api_key": "Fallback API Key",
        "fallback.api_key_placeholder": "Optional (stored in encrypted vault)",
        "fallback.api_key_stored": "Stored in Vault",
        "fallback.cli_preset": "CLI Preset",
        "fallback.cli_protocol": "CLI Protocol",
        "fallback.cli_model": "CLI Model",
        "fallback.cli_model_placeholder": "Optional model override",
        "fallback.cli_command": "Custom CLI Command",
        "fallback.cli_command_placeholder": "e.g. /usr/local/bin/my-agent --prompt",
        "fallback.action.test": "Test Fallback",
        "fallback.action.testing": "Testing Fallback…",
        "fallback.test_ok": "Fallback reachable: %1$@ (%2$lld ms)",
        "fallback.test_failed": "Fallback probe failed: %1$@",

        // Telemetry & Events Section
        "telemetry.section_title": "Live Circuit Health & Resilience Timeline",
        "telemetry.action.reset": "Reset Circuit",
        "telemetry.action.resetting": "Resetting…",
        "telemetry.action.drill": "Simulate 429 Failover Drill",
        "telemetry.action.refresh": "Refresh",
        "telemetry.reset_done": "Primary circuit reset to Closed.",
        "telemetry.drill_done": "Simulated HTTP 429 burst: circuit opened and traffic routed to fallback.",
        "telemetry.last_error": "Last primary error: %1$@",
        "telemetry.empty": "No transient retries or failovers recorded yet. Your primary AI endpoint is operating cleanly.",

        // Event Kinds
        "event.retry": "Retry",
        "event.failover": "Failover",
        "event.failover_failed": "Fallback Failed",
        "event.circuit_open": "Circuit Open",
        "event.circuit_half_open": "Half-Open",
        "event.circuit_closed": "Circuit Reset",
        "event.primary_recovered": "Recovered",

        // Footer
        "footer.status.unsaved": "Unsaved resilience policy changes",
        "footer.status.saved": "Resilience policy saved to daemon",
        "footer.status.ready": "Fallback API keys stay encrypted in daemon vault",
        "footer.action.save": "Save Resilience Policy",
        "footer.action.saving": "Saving…",
        "footer.save_failed": "Failed to save resilience policy: %1$@",

        // Time Helpers
        "time.just_now": "just now",
        "time.secs_ago": "%1$llds ago",
        "time.mins_ago": "%1$lldm ago",
        "time.hours_ago": "%1$lldh ago",
        "time.secs_short": "%1$llds",
        "time.mins_short": "%1$lldm",
    ]

    public static let zhHansTable: [String: String] = [
        // Settings Card
        "card.title": "AI 容灾回退链与熔断保护",
        "card.footer": "遇到 429 限流或 5xx 抖动时自动指数退避重试，连续故障触发熔断保护，并无缝切换到备用 API 或本地 CLI 代理。",
        "card.badge.demo": "演示遥测",
        "card.action.open_studio": "打开容灾工作室",
        "card.action.reset_circuit": "重置熔断器",
        "card.action.refresh": "刷新熔断健康状态",
        "card.kpi.circuit": "主端点熔断状态",
        "card.kpi.fallback": "备用回退目标",
        "card.kpi.retries": "瞬态退避重试",
        "card.kpi.failovers": "容灾切换次数",
        "card.kpi.failures_sub": "连续失败 %1$lld/%2$lld 次",
        "card.kpi.cooldown_sub": "冷却剩余 %1$@",
        "card.kpi.retry_budget_sub": "最多重试 %1$lld 次 · 退避",
        "card.kpi.fallback_active": "已启用 · %1$@",
        "card.kpi.fallback_standby": "待命未开启",
        "card.kpi.fallback_unconfigured": "未配置",
        "card.kpi.last_failover_sub": "最近 %1$@",
        "card.kpi.ready_sub": "自动容灾就绪",

        // Health States
        "health.healthy": "健康",
        "health.degraded": "降级",
        "health.failover_active": "容灾接管中",
        "circuit.closed": "闭合正常",
        "circuit.open": "已熔断",
        "circuit.half_open": "半开探测",

        // Studio Sheet Chrome
        "sheet.title": "AI 多端点容灾与熔断健康工作室",
        "sheet.subtitle": "配置 429/5xx 指数退避重试、主端点熔断阈值与二级备用回退链",
        "sheet.done": "完成",
        "sheet.demo_banner": "演示模式已启用：下方展示模拟的容灾遥测数据，你可以直接点击演练按钮模拟 429 限流熔断与自动切换，无需消耗真实额度。",

        // Policy Section
        "policy.section_title": "退避重试与熔断策略",
        "policy.max_retries": "瞬态故障重试次数（429 / 5xx）",
        "policy.max_retries_hint": "带抖动的指数退避节奏：350ms → 900ms → 1800ms",
        "policy.retries_value": "%1$lld 次",
        "policy.threshold": "熔断触发阈值",
        "policy.threshold_hint": "主端点连续失败达到该次数后自动打开熔断器",
        "policy.threshold_value": "连续 %1$lld 次",
        "policy.cooldown": "熔断冷却时长",
        "policy.cooldown_hint": "冷却期内直连备用端点，到期后进入半开状态探测主端点恢复",

        // Fallback Provider Section
        "fallback.section_title": "二级备用回退端点",
        "fallback.enable": "启用自动容灾回退链",
        "fallback.presets_label": "一键预设模板",
        "fallback.preset.local_ollama.title": "本地 Ollama",
        "fallback.preset.local_ollama.subtitle": "127.0.0.1:11434 · 免密钥",
        "fallback.preset.local_cli.title": "本地 CLI 代理",
        "fallback.preset.local_cli.subtitle": "ACP 优先 · 断网兜底",
        "fallback.preset.secondary_responses.title": "备用 Responses API",
        "fallback.preset.secondary_responses.subtitle": "OpenAI /v1/responses",
        "fallback.preset.open_router.title": "OpenRouter 中继",
        "fallback.preset.open_router.subtitle": "多模型云端容灾",
        "fallback.backend": "备用后端类型",
        "fallback.backend.api": "API 端点",
        "fallback.backend.cli": "本地 CLI",
        "fallback.protocol": "API 协议",
        "fallback.base_url": "接口地址 Base URL",
        "fallback.base_url_placeholder": "http://127.0.0.1:11434/v1",
        "fallback.model": "备用模型 ID",
        "fallback.model_placeholder": "例如 qwen2.5:14b 或 gpt-4.1-mini",
        "fallback.api_key": "备用 API Key",
        "fallback.api_key_placeholder": "可选（加密存入守护进程密钥库）",
        "fallback.api_key_stored": "已加密存储",
        "fallback.cli_preset": "CLI 预设",
        "fallback.cli_protocol": "CLI 协议",
        "fallback.cli_model": "CLI 模型",
        "fallback.cli_model_placeholder": "可选模型覆写",
        "fallback.cli_command": "自定义 CLI 命令",
        "fallback.cli_command_placeholder": "例如 /usr/local/bin/my-agent --prompt",
        "fallback.action.test": "测试备用端点",
        "fallback.action.testing": "正在探测备用端点…",
        "fallback.test_ok": "备用端点连通：%1$@（%2$lld ms）",
        "fallback.test_failed": "备用端点探测失败：%1$@",

        // Telemetry & Events Section
        "telemetry.section_title": "实时熔断健康与容灾时间线",
        "telemetry.action.reset": "重置熔断器",
        "telemetry.action.resetting": "正在重置…",
        "telemetry.action.drill": "模拟 429 容灾演练",
        "telemetry.action.refresh": "刷新",
        "telemetry.reset_done": "主端点熔断器已手动重置为闭合状态。",
        "telemetry.drill_done": "已模拟 HTTP 429 突发限流：熔断器已打开并自动切换至备用端点。",
        "telemetry.last_error": "最近一次主端点错误：%1$@",
        "telemetry.empty": "暂无瞬态重试或容灾切换记录，主 AI 端点运行稳定。",

        // Event Kinds
        "event.retry": "退避重试",
        "event.failover": "容灾切换",
        "event.failover_failed": "备用失败",
        "event.circuit_open": "熔断开启",
        "event.circuit_half_open": "半开探测",
        "event.circuit_closed": "熔断重置",
        "event.primary_recovered": "主端点恢复",

        // Footer
        "footer.status.unsaved": "有未保存的容灾策略改动",
        "footer.status.saved": "容灾策略已保存至守护进程",
        "footer.status.ready": "备用 API Key 仅加密保存在本地密钥库",
        "footer.action.save": "保存容灾策略",
        "footer.action.saving": "正在保存…",
        "footer.save_failed": "保存容灾策略失败：%1$@",

        // Time Helpers
        "time.just_now": "刚刚",
        "time.secs_ago": "%1$lld 秒前",
        "time.mins_ago": "%1$lld 分钟前",
        "time.hours_ago": "%1$lld 小时前",
        "time.secs_short": "%1$lld秒",
        "time.mins_short": "%1$lld分",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }
}
