# Ticket: ai-observability-persistence-and-cost-studio-01

## Goal
Resolve cleanup item `[35]` by adding bounded SQLite persistence for AI telemetry traces across daemon restarts (`plume-store` + `plume-ai` + `plume-daemon`) and a configurable per-scenario $/1M input/output token cost estimation table in the AI Routing & Observability Studio (`PlumeProductivityKit` + `PlumeProductivityUI`).

## Spec Reference
- `docs/specs/ai-observability-persistence-and-cost-studio.md`

## Owned Paths (Strictly Stay Within These Paths)
- `crates/plume-ai/src/observability.rs`
- `crates/plume-ai/src/lib.rs`
- `crates/plume-store/src/schema.rs`
- `crates/plume-store/src/ops/ai_telemetry.rs` *(new)*
- `crates/plume-store/src/ops/mod.rs`
- `crates/plume-store/src/ai_telemetry.rs` *(new)*
- `crates/plume-store/src/lib.rs`
- `crates/plume-daemon/src/lib.rs`
- `crates/plume-daemon/src/rpc/ai_observability.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `apple/Sources/PlumeProductivityKit/AiCostEstimationEngine.swift` *(new)*
- `apple/Sources/PlumeProductivityKit/AiRoutingObservabilityL10n.swift`
- `apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView+CostEstimation.swift` *(new)*
- `apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView.swift`
- `apple/Sources/PlumeProductivityUI/Views/AiObservabilitySettingsCardView.swift`

## Implementation Checklist

### 1. SQLite Telemetry Table & Store Operations
1. In `crates/plume-store/src/schema.rs`:
   - Add `CREATE TABLE IF NOT EXISTS ai_telemetry_traces (...)` and `CREATE INDEX IF NOT EXISTS idx_ai_telemetry_traces_ts ON ai_telemetry_traces(timestamp_ts DESC);` to `SCHEMA_SQL`.
   - Record schema version `15` idempotently (`INSERT OR IGNORE INTO schema_version(version) VALUES (15)`) in `migrate`.
2. Create `crates/plume-store/src/ops/ai_telemetry.rs` (`#![forbid(unsafe_code)]`):
   - Define `pub struct StoredAiTelemetryTrace` mirroring `AiTelemetryEntry` fields with `scenario: plume_core::AiScenario`.
   - Implement `parse_ai_scenario(raw: &str) -> AiScenario` (case-insensitive fallback to `AiScenario::General`).
   - Implement `insert_ai_telemetry_trace(conn: &Connection, trace: &StoredAiTelemetryTrace, max_rows: usize) -> StoreResult<()>` (`INSERT OR REPLACE` + prune oldest rows beyond `max_rows.max(1)`).
   - Implement `list_ai_telemetry_traces(conn: &Connection, limit: usize) -> StoreResult<Vec<StoredAiTelemetryTrace>>` (newest first).
   - Implement `clear_ai_telemetry_traces(conn: &Connection) -> StoreResult<usize>`.
3. Export `mod ai_telemetry; pub use ai_telemetry::*;` in `crates/plume-store/src/ops/mod.rs`.
4. Create `crates/plume-store/src/ai_telemetry.rs` with `impl Store` async wrappers:
   - `pub async fn insert_ai_telemetry_trace(&self, trace: StoredAiTelemetryTrace, max_rows: usize) -> StoreResult<()>`
   - `pub async fn list_ai_telemetry_traces(&self, limit: usize) -> StoreResult<Vec<StoredAiTelemetryTrace>>`
   - `pub async fn clear_ai_telemetry_traces(&self) -> StoreResult<usize>`
   - Wire `mod ai_telemetry;` and `pub use ops::StoredAiTelemetryTrace;` in `crates/plume-store/src/lib.rs` (keeping `lib.rs` <= 765 lines).

### 2. Telemetry Persistence Hook & Daemon Startup Hydration
1. In `crates/plume-ai/src/observability.rs`:
   - Add `pub type AiTelemetrySink = Arc<dyn Fn(&AiTelemetryEntry) + Send + Sync>;`.
   - Add `pub fn set_ai_telemetry_sink(sink: Option<AiTelemetrySink>)` and `pub fn hydrate_ai_telemetry(entries: Vec<AiTelemetryEntry>)`.
   - In `record_ai_telemetry`, clone the registered sink (if any) and invoke it on `&entry` AFTER releasing `telemetry_buffer()` lock so deadlocks cannot occur.
   - Re-export `AiTelemetrySink`, `set_ai_telemetry_sink`, `hydrate_ai_telemetry` in `crates/plume-ai/src/lib.rs`.
2. In `crates/plume-daemon/src/lib.rs` (`run_daemon`):
   - When `!config.demo_mode`:
     - Hydrate `plume_ai` telemetry from `store.list_ai_telemetry_traces(plume_ai::MAX_AI_TELEMETRY_ENTRIES).await` (converting `StoredAiTelemetryTrace` -> `AiTelemetryEntry`).
     - Register a `plume_ai::set_ai_telemetry_sink` closure holding a cloned `Store` handle that uses `tokio::runtime::Handle::try_current()` to spawn `store_clone.insert_ai_telemetry_trace(trace, 200).await` (logging only at `tracing::debug!` on failure).
3. In `crates/plume-daemon/src/rpc/ai_observability.rs` & `crates/plume-daemon/src/rpc/mod.rs`:
   - Update `handle_ai_telemetry_clear(state: &Arc<DaemonState>, id: String)` and pass `state` from `rpc/mod.rs`.
   - Clear both in-memory ring buffer and SQLite rows (`state.store.clear_ai_telemetry_traces().await.unwrap_or(0)` when `!state.config.demo_mode`), returning `cleared = mem_cleared.max(db_cleared)`.

### 3. Swift Cost Estimation Engine & Studio Rate Card UI
1. Create `apple/Sources/PlumeProductivityKit/AiCostEstimationEngine.swift`:
   - Implement `AiScenarioPricingRate`, `AiPricingPreferences` (with `--demo`-safe `UserDefaults` load/save), `AiScenarioCostRow`, `AiCostSummary`, built-in model $/1M defaults (including `deepseek-v4.1-flash`, `deepseek-reasoner`, `gpt-4o`, `gpt-4o-mini`, `o4-mini`, `gpt-5`, `claude-sonnet`, `gemini-2.5-flash`), `estimateCost(summary:pricing:)`, and `formatUsd(_:)`.
2. Update `apple/Sources/PlumeProductivityKit/AiRoutingObservabilityL10n.swift`:
   - Add symmetric EN and ZH-Hans keys for the cost section title, subtitle/disclaimer, table columns (`Scenario`, `Tokens`, `Rate ($/1M)`, `Est. Cost`), rate editor toggle, `Input $/1M`, `Output $/1M`, `Custom` / `Auto` badges, `Reset Defaults`, and settings card spend badge.
3. Create `apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView+CostEstimation.swift` and update `AiRoutingAndObservabilitySheetView.swift`:
   - Keep `AiRoutingAndObservabilitySheetView.swift` <= 780 lines by placing all cost table and rate editor UI inside `+CostEstimation.swift`.
   - Make shared properties (`palette`, `locale`, `summary`, `t(_:)`, `tf(_:_:)`) internal in `AiRoutingAndObservabilitySheetView.swift` and add `@State var pricingPrefs: AiPricingPreferences = .init()` + `@State var showPricingEditor: Bool = false`.
   - Load `pricingPrefs` on `.task` using `isDemo: store.isDemoMode || store.launchDemoMode`.
   - Mount `costEstimationSection` in `telemetryTabBody` with live per-scenario breakdown and collapsible per-scenario $/1M Input/Output override editor + Reset Defaults button.
4. Update `apple/Sources/PlumeProductivityUI/Views/AiObservabilitySettingsCardView.swift`:
   - Load `pricingPrefs` (`isDemo`-guarded) and refresh on sheet dismiss; show estimated USD spend alongside the Tokens KPI tile (works cleanly with `--demo` seeded traces in `--open-settings ai`).

## Fast Zero-Compile Verification Rules (MANDATORY)
- **DO NOT write unit tests** (`#[test]` / `XCTest` / Swift Testing) and **DO NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` on this non-verification turn.
- Before committing, carefully self-review every modified/created file for:
  1. Valid Rust & Swift 6 syntax, imports, `Sendable`/`package`/`public` access levels, and `#![forbid(unsafe_code)]`.
  2. Strict file-size compliance: every touched/new `.rs` and `.swift` file MUST be `<= 800` lines.
  3. 100% EN / ZH-Hans localization key parity in `AiRoutingObservabilityL10n.swift`.
  4. Zero `UserDefaults` pollution in `--demo` mode and deterministic `--demo` cost rendering in `--open-settings ai`.
