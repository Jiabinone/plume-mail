# AI Background Pre-Translation & Smart Triage Autopilot + Daily Budget Guard Studio

## 1. 背景与痛点
重度跨语言邮件用户每天醒来或同步后，收件箱中常堆积数十封日/德/法/英等外语未读邮件。当前 Plume Mail 已具备按需流式翻译、SQLite 术语词库、AI 场景路由、容灾回退与遥测统计，但仍缺少两项基础设施级能力：
1. **无后台自动驾驶预热**：新外语邮件同步到达后，用户仍需逐封点开等待流式翻译或手动触发批量翻译，无法实现“点开即秒显双语译文、新信自动完成智能分拣”。
2. **无 Daemon 级每日预算硬护栏**：缺少可配置的每日 AI 调用次数上限（`daily_call_cap`）、每日 Token 预算上限（`daily_token_cap`）与敏感域名排除名单，用户不敢放心开启后台自动化。

## 2. 产品目标与核心能力

### 2.1 Rust Core 持久化配置 (`crates/plume-core/src/types/ai_autopilot.rs`)
在 `AiConfig` 中以 `#[serde(default)] pub autopilot: AiAutopilotConfig` 向前兼容挂载，字段包括：
- `enabled: bool`（默认 `false`，零意外消耗）
- `pretranslate_foreign: bool`（默认 `true`：自动预热外语未读邮件译文至 SQLite `ai_cache`）
- `auto_classify_inbox: bool`（默认 `true`：对未分类的近期收件箱邮件自动运行 AI 智能分拣）
- `vip_and_primary_only: bool`（默认 `true`：仅处理 VIP / Primary 重要邮件，屏蔽促销与群发噪音）
- `excluded_sender_domains: Vec<String>`（域名黑名单，如 `bank.example.com`、`legal.internal`，命中即严格跳过后台 AI）
- `daily_call_cap: u32`（默认 `40`，范围 `1..=500`）
- `daily_token_cap: u64`（默认 `120_000`，范围 `5_000..=5_000_000`）
- `max_per_tick: u8`（默认 `3`，范围 `1..=10`，单次维护周期温和节流处理上限）

### 2.2 Rust Daemon 后台引擎与预算守卫 (`crates/plume-daemon/src/ai_autopilot.rs`)
- **低侵入定时挂载**：在 `scheduler.rs` 的 `process_maintenance_tick` 中调用 `crate::ai_autopilot::process_autopilot_tick(state).await`（仅增量 ≤ 4 行）。
- **零成本候选筛选与语种识别**：扫描近期未读收件箱邮件（上限 30 封），基于本地字符脚本/常见词启发式识别源语言，与 `settings.ai.target_language` 比对；跳过同语种邮件、命中 `excluded_sender_domains` 的敏感发件域、以及 `ai_cache` 中已存在译文缓存的邮件。
- **今日预算硬门控**：读取当日 `ai_telemetry` 聚合消耗（`calls_today`、`tokens_today`），一旦任一上限触发立即熔断停止并记录 `budget_capped` 状态，绝不超支。
- **真实 Responses API 闭环**：预翻译复用 `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Translation)` + `with_fallback_key(...)` + SQLite 术语词库匹配自动注入，将译文写入 `ai_cache`（兼容阅读器译文缓存键/翻译记忆库）；智能分拣复用 `AiScenario::Triage` 并回写分类。
- **内存环形运行日志**：保留最近 40 条结构化 `AiAutopilotRunEntry`（`timestamp_ts`、`message_id`、`subject`、`sender_domain`、`detected_language`、`target_language`、`action`、`outcome`、`tokens_used`、`latency_ms`、`reason`）。
- **`--demo` 开箱即用仿真**：在 `--demo` 模式下提供 4 封真实多语种（日语/德语/法语/英语）演示候选、实时预算刻度、零成本 Dry-Run 预演结果（含 1 封命中隐私域名排除、1 封已缓存跳过、2 封待预热）以及点击“立即执行一轮”即可产出真实增量日志与预算进度条变化。

### 2.3 JSON-RPC 协议 (`crates/plume-protocol/src/ai_autopilot.rs` + `crates/plume-daemon/src/rpc/ai_autopilot.rs`)
- `ai.autopilot_status` -> 返回当前配置、今日预算使用与剩余百分比、队列待预热计数、累计预热/跳过计数、最近运行日志。
- `ai.autopilot_dry_run` -> 零 Token 消耗预演当前收件箱候选列表，逐封标注 `eligible_translate` / `eligible_classify` / `skipped_cached` / `skipped_same_language` / `skipped_excluded_domain` / `skipped_budget_cap` 及预估 Token。
- `ai.autopilot_run_now` -> 立即按 `max_per_tick` 与预算护栏执行一轮后台预热/分拣，返回本轮执行摘要与最新状态。
- `ai.autopilot_reset_log` -> 清空自动驾驶活动日志。

### 2.4 SwiftUI Settings 卡片与工作室 (`PlumeProductivityUI` + `SettingsView+AI.swift`)
- **`AiAutopilotSettingsCardView`**：挂载在 `Settings -> AI`（`SettingsView+AI.swift` 仅增加 ≤ 5 行），紧凑展示自动驾驶开关状态徽章、今日调用/Token 双预算进度条、已预热译文数，以及“打开自动驾驶与预算护栏工作室”按钮。
- **`AiAutopilotStudioSheetView`**：
  - 顶部双指标预算仪表盘（今日调用占比、今日 Token 占比、熔断状态灯）。
  - 策略配置区：总开关、外语预翻译开关、智能分拣开关、仅限 VIP/Primary 开关、单轮批大小与每日调用/Token 预算步进调节、敏感隐私排除域名 Tag 增删（变更触发 `onMutate()` 走标准保存链路）。
  - 零成本 Dry-Run 候选预演表：展示待处理与已跳过邮件的原因徽章与预估 Token。
  - 一键“立即预热一轮”按钮（支持真实 AI 端点与 `--demo`）及可清空的近期活动时间线。
- **EN / ZH 双语键 100% 对称**（`AiAutopilotStudioL10n.swift`）。

## 3. 技术与架构红线
- Rust 全程 `#![forbid(unsafe_code)]`，生产路径零 `.unwrap()` / `panic!`。
- Swift 零第三方依赖；`PlumeModels` / `PlumeClient` / `PlumeProductivityKit` / `PlumeProductivityUI` 分层清晰，严禁 `@_exported import`。
- 单文件严格 ≤ 800 行；`SettingsView+AI.swift` 保持 ≤ 775 行。
