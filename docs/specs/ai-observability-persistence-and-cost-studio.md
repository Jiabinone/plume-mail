# Spec: AI Telemetry SQLite Persistence & Per-Scenario Cost Estimation Studio

## Background & Goals
Following the delivery of `ai-routing-and-observability-studio-01`, item `[35]` in `CLOSING_CLEANUP_QUEUE` identifies two high-leverage gaps that turn the AI Observability Studio from a transient session monitor into a durable, cost-aware control plane for Responses API (`/responses`), Chat Completions, and CLI AI workloads:

1. **SQLite Telemetry Persistence Across Daemon Restarts**: `crates/plume-ai/src/observability.rs` currently buffers up to 120 `AiTelemetryEntry` records only in a process-local in-memory `VecDeque`, so every daemon restart wipes trace history and token counters.
2. **Per-Scenario Token Cost Estimation & Configurable Rate Card**: `AiRoutingAndObservabilitySheetView` and `AiObservabilitySettingsCardView` display input/output/reasoning token totals, but users running multi-scenario model routing (e.g., `deepseek-v4.1-flash` for translation, `o4-mini` for analysis, `gpt-4o` for compose) cannot estimate USD spend per scenario or customize $/1M input/output pricing for their own endpoint or model tier.

## Functional Design

### 1. SQLite Persistence for AI Telemetry Traces (Rust: `plume-ai`, `plume-store`, `plume-daemon`)
- **`crates/plume-store/src/schema.rs`**:
  - Add `ai_telemetry_traces` table to `SCHEMA_SQL` (`CREATE TABLE IF NOT EXISTS ai_telemetry_traces (...)`) with columns:
    - `id TEXT PRIMARY KEY`
    - `timestamp_ts INTEGER NOT NULL`
    - `scenario TEXT NOT NULL`
    - `model TEXT NOT NULL`
    - `protocol TEXT NOT NULL`
    - `sse_fallback INTEGER NOT NULL DEFAULT 0`
    - `reasoning_chunks INTEGER NOT NULL DEFAULT 0`
    - `latency_ms INTEGER NOT NULL DEFAULT 0`
    - `input_tokens INTEGER`
    - `output_tokens INTEGER`
    - `reasoning_tokens INTEGER`
    - `ok INTEGER NOT NULL DEFAULT 1`
    - `error_summary TEXT`
  - Add `CREATE INDEX IF NOT EXISTS idx_ai_telemetry_traces_ts ON ai_telemetry_traces(timestamp_ts DESC);`.
  - Add idempotent `INSERT OR IGNORE INTO schema_version(version) VALUES (15)` in `migrate`.
- **`crates/plume-store/src/ops/ai_telemetry.rs`** *(new file)*, **`crates/plume-store/src/ops/mod.rs`**, **`crates/plume-store/src/ai_telemetry.rs`** *(new file)*, **`crates/plume-store/src/lib.rs`**:
  - Define `pub struct StoredAiTelemetryTrace` (using `plume_core::AiScenario`, zero circular dependency on `plume-ai`).
  - Implement in `ops/ai_telemetry.rs`:
    - `insert_ai_telemetry_trace(conn: &Connection, trace: &StoredAiTelemetryTrace, max_rows: usize) -> StoreResult<()>`: `INSERT OR REPLACE` followed by pruning oldest rows beyond `max_rows` (default `200`) so the table stays strictly bounded.
    - `list_ai_telemetry_traces(conn: &Connection, limit: usize) -> StoreResult<Vec<StoredAiTelemetryTrace>>`: returns up to `limit` newest traces ordered by `timestamp_ts DESC, rowid DESC`.
    - `clear_ai_telemetry_traces(conn: &Connection) -> StoreResult<usize>`: deletes all rows and returns removed row count.
  - Expose async wrappers on `Store` inside sibling file `crates/plume-store/src/ai_telemetry.rs` (`impl Store { ... }`), wired via `mod ai_telemetry;` in `crates/plume-store/src/lib.rs` (keeping `lib.rs` well under 800 lines).
- **`crates/plume-ai/src/observability.rs`** & **`crates/plume-ai/src/lib.rs`**:
  - Add `pub type AiTelemetrySink = Arc<dyn Fn(&AiTelemetryEntry) + Send + Sync>;` stored in a `OnceLock<Mutex<Option<AiTelemetrySink>>>`.
  - Add `pub fn set_ai_telemetry_sink(sink: Option<AiTelemetrySink>)`: registers/clears an optional persistence sink invoked with `&entry` whenever `record_ai_telemetry` records a new entry (called after releasing the buffer mutex to prevent lock ordering issues).
  - Add `pub fn hydrate_ai_telemetry(entries: Vec<AiTelemetryEntry>)`: loads persisted traces on daemon startup into the ring buffer in chronological order (oldest first, capped to `MAX_AI_TELEMETRY_ENTRIES = 120`, deduplicating by `id`) without re-invoking the persistence sink.
  - Re-export `AiTelemetrySink`, `set_ai_telemetry_sink`, and `hydrate_ai_telemetry` from `crates/plume-ai/src/lib.rs`.
- **`crates/plume-daemon/src/lib.rs`**, **`crates/plume-daemon/src/rpc/ai_observability.rs`**, **`crates/plume-daemon/src/rpc/mod.rs`**:
  - In `run_daemon` (right after `Store::open_without_backfill` when `!config.demo_mode`, or for any non-demo store; in `--demo` mode keep demo-seeded fallback pristine and avoid polluting real data):
    - Load persisted traces via `store.list_ai_telemetry_traces(plume_ai::MAX_AI_TELEMETRY_ENTRIES).await` and call `plume_ai::hydrate_ai_telemetry(...)` (mapping `StoredAiTelemetryTrace -> AiTelemetryEntry`).
    - Register a persistence sink via `plume_ai::set_ai_telemetry_sink(Some(Arc::new(move |entry| { ... })))` that clones a `Store` handle and spawns a fire-and-forget `tokio::spawn` calling `store_clone.insert_ai_telemetry_trace(mapped, 200).await` (checking `tokio::runtime::Handle::try_current()` so non-runtime callers never panic).
  - Update `handle_ai_telemetry_clear(state: &Arc<DaemonState>, id: String)` in `crates/plume-daemon/src/rpc/ai_observability.rs` and its call site in `crates/plume-daemon/src/rpc/mod.rs`:
    - Clear the in-memory ring buffer (`clear_ai_telemetry()`) and delete persisted SQLite rows (`state.store.clear_ai_telemetry_traces().await.unwrap_or(0)`), returning `cleared = mem_cleared.max(db_cleared)`.

### 2. Per-Scenario Cost Estimation Engine & Rate Card UI (Swift: `PlumeProductivityKit`, `PlumeProductivityUI`)
- **`apple/Sources/PlumeProductivityKit/AiCostEstimationEngine.swift`** *(new file)*:
  - Define `public struct AiScenarioPricingRate: Codable, Sendable, Equatable` (`inputUsdPer1M: Double`, `outputUsdPer1M: Double`).
  - Define `public struct AiModelPricingPreset: Sendable, Equatable` with curated default $/1M token estimates (clearly labelled as estimates) covering common models:
    - `deepseek-v4.1-flash` (`$0.14` / `$0.28`), `deepseek-reasoner` / `deepseek-r1` (`$0.55` / `$2.19`), `deepseek-chat` (`$0.27` / `$1.10`)
    - `gpt-4o-mini` (`$0.15` / `$0.60`), `gpt-4o` (`$2.50` / `$10.00`), `o4-mini` / `o3-mini` (`$1.10` / `$4.40`), `gpt-5` (`$1.25` / `$10.00`)
    - `claude-sonnet` (`$3.00` / `$15.00`), `claude-haiku` (`$0.80` / `$4.00`)
    - `gemini-2.5-flash` / `flash` (`$0.15` / `$0.60`), `gemini-2.5-pro` (`$1.25` / `$10.00`)
    - Fallback default (`$0.50` / `$1.50`), and `$0.00` for local CLI/Ollama/localhost-like zero-cost patterns when explicitly matched or set to 0.
  - Define `public struct AiPricingPreferences: Codable, Sendable, Equatable`:
    - `public var scenarioOverrides: [String: AiScenarioPricingRate]` keyed by `AiScenario.rawValue` (empty means automatic model-matched defaults).
    - Persistence helpers `load(isDemo: Bool)` / `save(_:isDemo: Bool)` backed by `UserDefaults.standard` key `"plume.ai.scenarioPricingOverrides.v1"` — strictly skipping `UserDefaults` writes when `isDemo == true` so `--demo` never mutates real preferences.
  - Define `public struct AiScenarioCostRow: Sendable, Equatable, Identifiable` (`scenario`, `calls`, `inputTokens`, `outputTokens`, `reasoningTokens`, `estimatedUsd`, `effectiveInputPer1M`, `effectiveOutputPer1M`, `hasCustomOverride`) and `public struct AiCostSummary: Sendable, Equatable` (`totalEstimatedUsd`, `rows: [AiScenarioCostRow]`, `pricedRecordCount`, `unpricedRecordCount`).
  - Implement `AiCostEstimationEngine.estimateCost(summary: AiTelemetrySummaryResult, pricing: AiPricingPreferences) -> AiCostSummary`:
    - Computes cost per `AiTelemetryRecord`: if `pricing.scenarioOverrides[record.scenario.rawValue]` exists, uses that override rate; otherwise matches `record.model` case-insensitively against the default model pricing table.
    - Bills `inputTokens` at `inputUsdPer1M` and `(outputTokens + reasoningTokens)` at `outputUsdPer1M` (with safe nil handling when token usage is absent, counting records with no token counts under `unpricedRecordCount`).
    - Aggregates per-scenario rows in canonical `AiScenario` order (`translation`, `analysis`, `compose`, `triage`, `general`) plus `totalEstimatedUsd`.
  - Provide currency formatter `AiCostEstimationEngine.formatUsd(_ amount: Double) -> String` (`"$0.00"` when 0, `"<$0.0001"` when `0 < amount < 0.0001`, `"$0.0042"` when `< 0.01`, `"$0.123"` when `< 1.0`, `"$1.42"` when `>= 1.0`).
- **`apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView+CostEstimation.swift`** *(new file)* & **`AiRoutingAndObservabilitySheetView.swift`**:
  - Relax access level of shared helper properties/methods in `AiRoutingAndObservabilitySheetView.swift` (`palette`, `locale`, `summary`, `t(_:)`, `tf(_:_:)`) from `private` to internal (file-scoped extension visibility in the same module) and add `@State var pricingPrefs: AiPricingPreferences = .init()`, `@State var showPricingEditor: Bool = false`.
  - Load `pricingPrefs = AiPricingPreferences.load(isDemo: store.isDemoMode || store.launchDemoMode)` on `.task`.
  - In `telemetryTabBody`, mount `costEstimationSection` right below the KPI / scenario breakdown strip:
    - Displays total estimated USD spend, a per-scenario cost breakdown table (Scenario, Calls, Input/Output Tokens, Effective $/1M Rate, Estimated USD, and Custom badge if overridden), and a compact toggleable **Configure $/1M Rates** disclosure panel with numeric input fields per scenario (`Input $/1M`, `Output $/1M`) plus **Reset Defaults**.
    - Updating any scenario rate immediately recalculates estimated costs live and saves via `AiPricingPreferences.save(..., isDemo: ...)`.
    - Also includes an explicit, calm disclaimer caption noting costs are local estimates based on token telemetry and configured rates.
- **`apple/Sources/PlumeProductivityUI/Views/AiObservabilitySettingsCardView.swift`**:
  - Compute `costSummary = AiCostEstimationEngine.estimateCost(summary: summary, pricing: pricingPrefs)` (loading `AiPricingPreferences` on `.task` and refreshing when the Studio sheet dismisses).
  - Surface a subtle estimated-spend pill or subtitle alongside the Tokens KPI tile (e.g., `Est. $0.0048`) so users see live spend directly in Settings -> AI (`--open-settings ai`) both in `--demo` (with the 6 demo traces) and live mode.
- **`apple/Sources/PlumeProductivityKit/AiRoutingObservabilityL10n.swift`**:
  - Add 100% EN / ZH-Hans symmetric localization keys for cost card headers, table columns, rate editor controls, custom/auto rate badges, reset button, and disclaimer note.

## Non-Goals & Redlines
- Strictly preserve Rust `#![forbid(unsafe_code)]` across all crates.
- Zero third-party Swift dependencies.
- Never write real `UserDefaults` during `--demo` mode (`isDemo` guard required).
- Keep every modified and new `.rs` and `.swift` file strictly `<= 800` lines (delegate `Store` async methods to `crates/plume-store/src/ai_telemetry.rs` and Sheet cost UI to `AiRoutingAndObservabilitySheetView+CostEstimation.swift`).
- Fast zero-compile development mode: do NOT write unit tests and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
