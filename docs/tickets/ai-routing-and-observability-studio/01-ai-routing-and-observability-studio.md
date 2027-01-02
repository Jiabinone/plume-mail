# Ticket: Multi-Scenario AI Routing & Responses API Observability Studio (`ai-routing-and-observability-studio-01`)

## Objective
Build end-to-end **Multi-Scenario AI Routing** (per-scenario model, temperature, reasoning effort, and output language overrides across Translation / Analysis / Compose / Triage) and a **Responses API Token & Latency Observability Studio** spanning `plume-core`, `plume-ai`, `plume-protocol`, `plume-daemon`, `PlumeModels`, `PlumeClient`, `PlumeProductivityKit`, `PlumeProductivityUI`, and `SettingsView+AI.swift`.

## Strict Guardrails
- **Owned paths ONLY** (do NOT edit `crates/plume-protocol/src/params.rs`, `crates/plume-ai/src/briefing.rs`, `crates/plume-ai/src/rules_search.rs`, or any file outside `owned_paths`).
- **Fast dev mode**: Do **NOT** write unit tests and do **NOT** run `cargo test` or `swift test`. Focus 100% on production quality, clean architecture, EN/ZH copy symmetry, and `--demo` richness.
- **Line limits**: Every modified or created `.rs`/`.swift` file MUST remain **≤ 800 lines** (`SettingsView+AI.swift` is currently 745 lines — keep additions ≤ 15 lines).
- **Security**: Never hardcode any real API key or private relay URL anywhere in code or demo fixtures. Keep `#![forbid(unsafe_code)]` intact.

## Implementation Plan

### 1. Rust Core & Scenario Routing (`crates/plume-core/src/types/ai.rs`)
- Define `AiScenario` (`Translation`, `Analysis`, `Compose`, `Triage`, `General`), `AiScenarioRoute` (`enabled`, `model`, `reasoning_effort`, `temperature`, `output_language`), and `AiScenarioRoutes`.
- Add `#[serde(default)] pub scenario_routes: AiScenarioRoutes` to `AiConfig` (preserve `Default` and `PartialEq` — note `f32` does not impl `Eq`, so either store `temperature_tenths: Option<u8>` e.g. `0..=15` representing `0.0..=1.5` so `AiConfig` retains `Eq`, OR store `Option<u8>` `temperature_percent` `0..=150`! **Recommended**: store `temperature_x100: Option<u16>` clamped `0..=150` with helper `pub fn temperature_f32(&self) -> Option<f32>` so `AiConfig` preserves `#[derive(PartialEq, Eq)]` cleanly without breaking any existing `Eq` bounds!).
- Add `AiConfig::resolved_for_scenario(&self, scenario: AiScenario) -> (AiConfig, Option<f32>)`.

### 2. Rust AI Telemetry Ring Buffer (`crates/plume-ai/src/{observability.rs,lib.rs,providers.rs,streaming.rs}`)
- Create `crates/plume-ai/src/observability.rs`:
  - `AiTelemetryEntry` struct (`id`, `timestamp_ts`, `scenario`, `model`, `protocol`, `sse_fallback`, `reasoning_chunks`, `latency_ms`, `input_tokens`, `output_tokens`, `reasoning_tokens`, `ok`, `error_summary`).
  - Bounded `OnceLock<Mutex<VecDeque<AiTelemetryEntry>>>` (max 120 entries).
  - Public helpers `record_ai_telemetry(...)`, `telemetry_entries(limit: usize) -> Vec<AiTelemetryEntry>`, `clear_ai_telemetry() -> usize`.
- Update `AiClient` in `crates/plume-ai/src/lib.rs`:
  - Add `pub(crate) scenario: AiScenario` and `pub(crate) temperature_override: Option<f32>`.
  - Keep `AiClient::new(config, api_key)` backward-compatible (`General`, `None`) and add `AiClient::for_scenario(config: &AiConfig, api_key: Option<SecretValue>, scenario: AiScenario) -> Result<Self>`.
- Update `providers.rs` & `streaming.rs`:
  - Apply `self.temperature_override` when not a reasoning model and `reasoning_effort` is unset.
  - Record telemetry entries on both `Ok` and `Err` paths across `complete_chat_completions`, `complete_responses`, `complete_chat_completions_stream`, and `complete_responses_stream` (sanitizing error strings to max 200 chars and never leaking headers/keys).

### 3. Protocol & Daemon RPC (`crates/plume-protocol/src/{ai_observability.rs,lib.rs}`, `crates/plume-daemon/src/rpc/{ai_observability.rs,mod.rs,ai_actions.rs,ai_polish_translate.rs,ai_stream.rs,ai_translate_stream.rs}`)
- Create `crates/plume-protocol/src/ai_observability.rs` and export from `crates/plume-protocol/src/lib.rs`.
- Create `crates/plume-daemon/src/rpc/ai_observability.rs` handling:
  - `ai.telemetry_summary`: aggregates totals, averages, p95 latency, per-scenario rollups, and recent records; if `state.config.demo_mode` is true and live buffer is empty, synthesizes 6 realistic demo entries across `translation`, `analysis`, `compose`, `triage` with `is_demo_seeded: true`.
  - `ai.telemetry_clear`: clears ring buffer and returns `{ cleared }`.
- Wire both methods in `crates/plume-daemon/src/rpc/mod.rs`.
- Switch `AiClient::new(...)` to `AiClient::for_scenario(...)` with appropriate `AiScenario` in `ai_actions.rs`, `ai_polish_translate.rs`, `ai_stream.rs`, and `ai_translate_stream.rs` (keeping `ai.test` / `ai.list_models` on `AiClient::new`).

### 4. Swift Models, Client & Native macOS Studio UI
- `apple/Sources/PlumeModels/Models+AI.swift`: add `AiScenario`, `AiScenarioRoute` (using `temperatureX100: UInt16?` matching `temperature_x100`), `AiScenarioRoutes`, and `scenarioRoutes` on `AiConfig` with backward-compatible `init(from:)` defaulting to `AiScenarioRoutes()`.
- `apple/Sources/PlumeModels/AiObservabilityModels.swift`: add `AiTelemetryRecord`, `AiTelemetryScenarioStat`, `AiTelemetrySummaryResult`, `AiTelemetryClearResult`.
- `apple/Sources/PlumeClient/PlumeClient+AiObservability.swift`: add `aiTelemetrySummary(limit: Int = 50)` and `aiTelemetryClear()`.
- `apple/Sources/PlumeProductivityKit/AiRoutingObservabilityEngine.swift` & `AiRoutingObservabilityL10n.swift`:
  - Preset generators (`applyRecommendedPreset(for:)`), formatting helpers (`formatTokens`, `formatLatency`, `formatSuccessRate`), trace filter logic, JSON report serializer, and complete EN/ZH strings.
- `apple/Sources/PlumeProductivityUI/Views/AiObservabilitySettingsCardView.swift`:
  - Compact Atelier settings card rendered inside `SettingsView+AI.swift` showing protocol pill, calls/tokens/avg-latency KPIs, active scenario override count, refresh button, and "Open Routing & Telemetry Studio" button presenting `AiRoutingAndObservabilitySheetView`.
- `apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView.swift`:
  - Polished 780×580 macOS native sheet with segmented tabs (`Scenario Routing` / `Telemetry & Trace`), responsive controls, dark/light palette compliance (`@Environment(\.plumePalette)`), and direct save action calling `store.client.updateSettings(store.settings, aiApiKey: nil)`.
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`:
  - Embed `AiObservabilitySettingsCardView(store: store, fetchedModels: fetchedModels, onMutateRouting: { markDirty() })` right below the Translation Engine section card.

## Verification (Fast Dev Mode — No Tests)
1. `bash scripts/check-file-lines.sh` (all modified/created files ≤ 800 lines)
2. `cargo check --workspace`
3. `swift build --package-path apple --disable-index-store -debug-info-format none`
