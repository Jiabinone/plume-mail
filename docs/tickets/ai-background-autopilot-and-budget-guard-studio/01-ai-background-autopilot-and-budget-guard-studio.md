# Ticket: AI Background Pre-Translation & Smart Triage Autopilot + Daily Budget Guard Studio (`ai-background-autopilot-and-budget-guard-studio-01`)

> **极速零编译开发模式声明**：本轮为非验收轮，**严禁编写单元测试、严禁运行 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`**。请专注编写高内聚、一次可编译的生产代码，严格控制每个单文件 ≤ 800 行，保证 EN/ZH 双语键 100% 对称与 `--demo` 开箱即用演示体验。

## 1. 目标与边界
实现端到端 Rust Daemon + SwiftUI 的「AI 后台预翻译与智能分拣自动驾驶及每日预算护栏工作室」，严格限定在以下 `owned_paths` 内改动：
- Rust Core:
  - 新建 `crates/plume-core/src/types/ai_autopilot.rs`
  - 修改 `crates/plume-core/src/types/ai.rs`（为 `AiConfig` 新增 `#[serde(default)] pub autopilot: AiAutopilotConfig` 及 `Default` 初始化）
  - 修改 `crates/plume-core/src/types/mod.rs`（导出 `ai_autopilot`）
- Rust Protocol:
  - 新建 `crates/plume-protocol/src/ai_autopilot.rs`
  - 修改 `crates/plume-protocol/src/lib.rs`（导出 `ai_autopilot::*`）
- Rust Daemon:
  - 新建 `crates/plume-daemon/src/ai_autopilot.rs`
  - 新建 `crates/plume-daemon/src/rpc/ai_autopilot.rs`
  - 修改 `crates/plume-daemon/src/rpc/mod.rs`（注册 `ai.autopilot_status` / `ai.autopilot_dry_run` / `ai.autopilot_run_now` / `ai.autopilot_reset_log`）
  - 修改 `crates/plume-daemon/src/lib.rs`（声明 `pub mod ai_autopilot;`）
  - 修改 `crates/plume-daemon/src/scheduler.rs`（在 `process_maintenance_tick` 末尾仅增加 ≤ 4 行调用 `crate::ai_autopilot::process_autopilot_tick(state).await;`）
- Swift Models & Client:
  - 新建 `apple/Sources/PlumeModels/AiAutopilotModels.swift`
  - 修改 `apple/Sources/PlumeModels/Models+AI.swift`（在 `AiConfig` 中新增 `public var autopilot: AiAutopilotConfig`，含向后兼容 `decodeIfPresent` 默认值）
  - 新建 `apple/Sources/PlumeClient/PlumeClient+AiAutopilot.swift`
- Swift Productivity Kit & UI & App Wiring:
  - 新建 `apple/Sources/PlumeProductivityKit/AiAutopilotStudioEngine.swift`
  - 新建 `apple/Sources/PlumeProductivityKit/AiAutopilotStudioL10n.swift`
  - 新建 `apple/Sources/PlumeProductivityUI/Views/AiAutopilotSettingsCardView.swift`
  - 新建 `apple/Sources/PlumeProductivityUI/Views/AiAutopilotStudioSheetView.swift`
  - 修改 `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`（在 `AiResilienceSettingsCardView` 下方增加 ≤ 5 行挂载 `AiAutopilotSettingsCardView(store: store, onMutate: { markDirty() })`）

## 2. 详细实现要点

### 2.1 Rust Core (`crates/plume-core/src/types/ai_autopilot.rs`)
- 定义 `AiAutopilotConfig`（`Debug, Clone, PartialEq, Eq, Serialize, Deserialize`），字段均配 `#[serde(default = "...")]`：
  - `enabled: bool` (`false`)
  - `pretranslate_foreign: bool` (`true`)
  - `auto_classify_inbox: bool` (`true`)
  - `vip_and_primary_only: bool` (`true`)
  - `excluded_sender_domains: Vec<String>` (`Vec::new()`)
  - `daily_call_cap: u32` (`40`)
  - `daily_token_cap: u64` (`120_000`)
  - `max_per_tick: u8` (`3`)
- 提供 `sanitized()` 钳制范围（`daily_call_cap.clamp(1, 500)`、`daily_token_cap.clamp(5_000, 5_000_000)`、`max_per_tick.clamp(1, 10)`、域名小写去重去空）。

### 2.2 Rust Protocol (`crates/plume-protocol/src/ai_autopilot.rs`)
- 定义前后端严格对齐的 `snake_case` DTO：
  - `AiAutopilotCandidateStatus`（`eligible_translate` / `eligible_classify` / `skipped_cached` / `skipped_same_language` / `skipped_excluded_domain` / `skipped_budget_cap`）
  - `AiAutopilotCandidateItem`（`message_id`, `subject`, `sender_address`, `sender_domain`, `detected_language`, `target_language`, `status`, `estimated_tokens`, `reason`）
  - `AiAutopilotRunEntry`（`id`, `timestamp_ts`, `message_id`, `subject`, `sender_domain`, `detected_language`, `target_language`, `action`, `outcome`, `tokens_used`, `latency_ms`, `reason`）
  - `AiAutopilotBudgetSnapshot`（`calls_today`, `daily_call_cap`, `tokens_today`, `daily_token_cap`, `budget_exhausted`, `remaining_calls`, `remaining_tokens`）
  - `AiAutopilotStatusResult`（`config`, `budget`, `pending_candidate_count`, `warmed_today`, `skipped_privacy_today`, `last_run_ts`, `recent_runs`, `is_demo`）
  - `AiAutopilotDryRunResult`（`budget`, `candidates`, `eligible_count`, `estimated_total_tokens`, `is_demo`）
  - `AiAutopilotRunNowParams`（`#[serde(default)] pub max_items: Option<u8>`）
  - `AiAutopilotRunNowResult`（`processed_count`, `warmed_count`, `classified_count`, `skipped_count`, `budget_capped`, `entries`, `status`）

### 2.3 Rust Daemon (`crates/plume-daemon/src/ai_autopilot.rs` & `rpc/ai_autopilot.rs`)
- **并发与安全**：严格 `#![forbid(unsafe_code)]`，使用 `OnceLock<Mutex<AutopilotRuntimeState>>` 保存最近 40 条运行日志、今日计数及最后运行时间戳，并带简单防重入锁避免维护 tick 与手动 `run_now` 并发重叠。
- **预算统计**：直接汇总 `plume_ai::observability::snapshot_ai_telemetry()`（或当日 `timestamp_ts >= start_of_utc_day` 条目）叠加当前运行时统计，计算 `calls_today` 与 `tokens_today`。
- **真实执行链路**：
  - 使用 `state.store` 读取近期收件箱未读邮件，结合轻量本地语言探测（识别 `zh` / `ja` / `ko` / `de` / `fr` / `es` / `en`）与 `settings.ai.target_language` 对比。
  - 若需预翻译且预算未耗尽：检查 `ai_cache` 是否已有译文；若无，则使用 `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Translation)` + `with_fallback_key(...)` 执行翻译（尽量匹配 SQLite glossary 术语提示），完成后以 `ai_cache` 持久化并记录 `AiAutopilotRunEntry`。
  - 若需智能分拣且预算未耗尽：使用 `AiScenario::Triage` 分类并写回结果。
- **`--demo` 模式**：`state.config.demo_mode` 为真时返回 4 条丰富的多语种演示候选（如东京采购合同 `ja`、柏林安全合规通告 `de`、巴黎客户续约 `fr`、内部保密法务域 `legal.internal` 触发隐私跳过），`run_now` 可真实推进缓存预热条目与预算计数器，确保视觉与交互验收立即可见。

### 2.4 Swift Models / Client / ProductivityKit / ProductivityUI
- **`AiAutopilotModels.swift`**：与 Rust DTO 字段 `CodingKeys` 100% 一致（全部 `Sendable, Codable, Equatable`）。
- **`PlumeClient+AiAutopilot.swift`**：封装 4 个 RPC 调用：`aiAutopilotStatus()`, `aiAutopilotDryRun()`, `aiAutopilotRunNow(maxItems:)`, `aiAutopilotResetLog()`。
- **`AiAutopilotStudioEngine.swift` & `AiAutopilotStudioL10n.swift`**：
  - 预算健康等级（`healthy` / `caution` / `capped`）、百分比格式化、排除域名校验与去重、本地 `--demo` 兜底展示、完整 EN/ZH 双语词典（无硬编码裸字符串）。
- **`AiAutopilotSettingsCardView.swift`**（`package struct`，参考 `AiResilienceSettingsCardView` 视觉规范）：
  - 展示状态徽章、今日调用/Token 双预算条、已预热计数、“打开自动驾驶工作室”主按钮与“立即试跑”快捷入口。
- **`AiAutopilotStudioSheetView.swift`**（宽度约 760–820pt，Atelier 质感卡片布局）：
  - 顶部双预算进度仪表盘 + 状态胶囊；
  - 策略控制区（自动驾驶开关、外语预翻译、自动分拣、仅 VIP/Primary、每日调用/Token 上限与单轮批大小、敏感排除域名芯片输入与移除）；
  - Tab/分段切换：「零成本 Dry-Run 候选预演」与「近期自动驾驶运行日志」，顶部配“刷新预演”“立即执行一轮”“清空日志”操作按钮。

## 3. 代码质量自查清单（零编译模式）
- [ ] Rust 与 Swift 全部 `CodingKeys` / `serde(rename_all = "snake_case")` 逐字段严格对齐，且 `AiConfig.autopilot` 前后兼容旧配置文件。
- [ ] 不存在任何 `unsafe` 代码、第三方依赖或 `@_exported import`。
- [ ] 每个新建/修改文件均严格 ≤ 800 行（`SettingsView+AI.swift` 增量 ≤ 5 行，`scheduler.rs` 增量 ≤ 4 行）。
- [ ] `AiAutopilotStudioL10n.swift` 中 `en` 与 `zh-Hans` 所有键 100% 对称。
- [ ] `--demo` 模式下打开 `--open-settings ai` 即可看到卡片与完整工作室演示数据。
