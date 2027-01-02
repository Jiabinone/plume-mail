# Multi-Scenario AI Routing & Responses API Observability Studio

## 1. Problem & Goal
Plume Mail currently binds all AI and translation features to a single global `AiConfig` (`model`, `reasoning_effort`, `output_language`) with a hardcoded `0.2` temperature, and `crates/plume-ai/src/{providers,streaming}.rs` discards parsed Responses API telemetry (`protocol`, `sse_fallback`, `latency_ms`, `input_tokens`, `output_tokens`, `reasoning_tokens`, `reasoning_chunks`) into `tracing::debug!` logs.

Power users running modern OpenAI Responses API models (e.g., `deepseek-v4.1-flash`, reasoning models, fast translation models) across bilingual workflows need:
1. **Multi-Scenario AI Routing**: independently tune model, temperature, reasoning effort, and output language across 4 distinct scenarios (`translation`, `analysis`, `compose`, `triage`) while defaulting seamlessly to global `AiConfig` settings.
2. **Real-Time Responses API Observability**: inspect actual protocol usage (`responses` vs `chat_completions` vs `cli`), SSE fallback status, token consumption (input / output / reasoning), reasoning chunk counts, latency distribution, success rate, and recent per-call traces directly inside **Settings → AI**.

## 2. Architecture & Data Model

### 2.1 Rust Core (`crates/plume-core/src/types/ai.rs`)
- Add `AiScenario` enum (`snake_case`): `Translation`, `Analysis`, `Compose`, `Triage`, `General`.
- Add `AiScenarioRoute` struct (all optional overrides with `#[serde(default)]`):
  - `enabled: bool` (when `false`, inherits global `AiConfig` verbatim)
  - `model: Option<String>`
  - `reasoning_effort: Option<ReasoningEffort>`
  - `temperature: Option<f32>` (clamped to `0.0..=1.5` when sent)
  - `output_language: Option<String>`
- Add `AiScenarioRoutes` struct (`#[derive(Default, Clone, Debug, PartialEq, Serialize, Deserialize)]`) with fields `translation`, `analysis`, `compose`, `triage: AiScenarioRoute`.
- Add `#[serde(default)] pub scenario_routes: AiScenarioRoutes` to `AiConfig` (100% backward-compatible with existing SQLite settings JSON).
- Add `AiConfig::resolved_for_scenario(&self, scenario: AiScenario) -> (AiConfig, Option<f32>)` returning an effective `AiConfig` with scenario overrides applied (ignoring empty strings) plus optional temperature override.

### 2.2 Rust AI Telemetry Collector (`crates/plume-ai/src/observability.rs`, `#![forbid(unsafe_code)]`)
- Thread-safe bounded ring buffer (`OnceLock<Mutex<VecDeque<AiTelemetryEntry>>>`, capacity 120) storing:
  - `id: String`, `timestamp_ts: i64`, `scenario: AiScenario`, `model: String`, `protocol: String` (`responses`, `responses_stream`, `chat_completions`, `chat_completions_stream`, `cli`), `sse_fallback: bool`, `reasoning_chunks: u64`, `latency_ms: u64`, `input_tokens: Option<u64>`, `output_tokens: Option<u64>`, `reasoning_tokens: Option<u64>`, `ok: bool`, `error_summary: Option<String>`.
- `AiClient` carries `scenario: AiScenario` (default `General`) and `temperature_override: Option<f32>`, plus `AiClient::for_scenario(config: &AiConfig, api_key: Option<SecretValue>, scenario: AiScenario) -> Result<Self>`.
- `providers.rs` and `streaming.rs`:
  - Apply `self.temperature_override` (when not a reasoning model and reasoning effort is unset) on Chat Completions, and send `temperature` on Responses API only when explicitly overridden and not a reasoning model.
  - Record both successful and failed requests into `observability::record_ai_telemetry(...)` alongside existing `tracing::debug!`.
- Wire `AiClient::for_scenario(...)` in `ai_actions.rs`, `ai_polish_translate.rs`, `ai_stream.rs`, and `ai_translate_stream.rs` (`Translation` for translate/translate_text/translate_stream; `Analysis` for summarize/extract_todos/summarize_stream; `Compose` for draft_reply/draft_reply_stream/polish_text_stream; `Triage` for classify_message/digest_subscriptions).

### 2.3 Protocol & Daemon RPC (`crates/plume-protocol/src/ai_observability.rs`, `crates/plume-daemon/src/rpc/ai_observability.rs`)
- New sibling protocol file `ai_observability.rs` (do NOT touch `params.rs`):
  - `AiTelemetrySummaryParams { limit: Option<usize> }`
  - `AiTelemetryRecord`, `AiTelemetryScenarioStat`, `AiTelemetrySummaryResult` (`total_calls`, `success_calls`, `error_calls`, `responses_calls`, `chat_completions_calls`, `cli_calls`, `total_input_tokens`, `total_output_tokens`, `total_reasoning_tokens`, `avg_latency_ms`, `p95_latency_ms`, `by_scenario`, `recent_records`, `is_demo_seeded`)
  - `AiTelemetryClearResult { cleared: usize }`
- Daemon RPC methods registered in `crates/plume-daemon/src/rpc/mod.rs`:
  - `ai.telemetry_summary`: returns live ring buffer summary; when `state.config.demo_mode` is true and live buffer is empty, returns deterministic realistic `--demo` seeded telemetry records covering Responses API streaming translation, deep analysis, cross-language reply drafting, and triage classification (with `is_demo_seeded: true`) so UI verification works immediately offline.
  - `ai.telemetry_clear`: clears ring buffer and returns count.

### 2.4 Swift Models, Client & Native macOS UI
- `PlumeModels/Models+AI.swift`: add `AiScenario`, `AiScenarioRoute`, `AiScenarioRoutes`, and backward-compatible `scenarioRoutes: AiScenarioRoutes` on `AiConfig`.
- `PlumeModels/AiObservabilityModels.swift`: Codable Swift mirrors of `AiTelemetrySummaryResult`, `AiTelemetryRecord`, `AiTelemetryScenarioStat`, `AiTelemetryClearResult`.
- `PlumeClient/PlumeClient+AiObservability.swift`: `aiTelemetrySummary(limit:)` and `aiTelemetryClear()`.
- `PlumeProductivityKit/AiRoutingObservabilityEngine.swift` & `AiRoutingObservabilityL10n.swift`:
  - Recommended one-click routing profiles ("Precision Bilingual Translation", "Deep Reasoning Analysis", "Natural Cross-Language Compose", "Fast Triage & Digest").
  - Token/latency formatters, scenario & status filters, sanitized JSON export builder, and EN/ZH 100% symmetric copy.
- `PlumeProductivityUI/Views/AiObservabilitySettingsCardView.swift`:
  - Embedded cleanly inside `SettingsView+AI.swift` (minimal diff ≤ 12 lines so `SettingsView+AI.swift` stays well under 800 lines).
  - Displays live Responses API ratio badge, total calls, total tokens (with reasoning token pill), avg latency, active scenario route override count, Refresh button, and **"Open Routing & Telemetry Studio"** button.
- `PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView.swift` (780×580 Atelier Studio Sheet):
  - **Tab 1 — Scenario Routing**: 4 cards (Translation / Analysis / Compose / Triage) with Enable Override toggle, Model field + dropdown from fetched models, Reasoning Effort picker, Temperature slider (`0.0–1.0`), Output Language override picker, and One-Click Recommended Preset buttons. Changes mark Settings dirty or offer Save directly via `store.client.updateSettings`.
  - **Tab 2 — Responses API Telemetry & Trace**: KPI strip (Calls & Success Rate, Total Tokens with Input/Output/Reasoning segmented bar, Avg/P95 Latency, Protocol Mix), Scenario/Status filter pills, scrollable Call Trace rows (scenario badge, model, protocol + SSE fallback badge, token breakdown, reasoning chunks, latency, relative time, expandable error detail), plus Refresh, Copy JSON Report, and Clear Log buttons.

## 3. Redlines & Constraints
- Zero third-party Swift packages; `#![forbid(unsafe_code)]` preserved across all Rust crates.
- All modified and newly created `.rs` / `.swift` files strictly ≤ 800 lines.
- Never hardcode any API key or private endpoint URL in code, presets, or demo seeds.
- Fast development mode: do NOT write or run unit tests; validate with `check-file-lines.sh` and fast Rust/Swift compilation.
