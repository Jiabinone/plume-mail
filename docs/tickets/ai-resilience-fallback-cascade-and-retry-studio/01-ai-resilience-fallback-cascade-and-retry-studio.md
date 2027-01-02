# Ticket: ai-resilience-fallback-cascade-and-retry-studio-01

## Objective
Implement end-to-end AI multi-provider fallback cascade, bounded transient `429/5xx` exponential backoff retry, and process-wide circuit-breaker health observability across `plume-core`, `plume-ai`, `plume-protocol`, `plume-daemon`, `PlumeModels`, `PlumeClient`, `PlumeProductivityKit`, `PlumeProductivityUI`, and `SettingsView+AI.swift`.

## Fast Zero-Compile Mode Notice (STRICT)
- **DO NOT write unit tests** in Rust or Swift.
- **DO NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` (batch verification happens in the dedicated verification round).
- Focus strictly on clean, type-safe, warning-free production code, keeping every single file **≤ 800 lines**, with full EN/ZH localization parity and `--demo` fixtures.
- **NEVER write any real API key** into source files, specs, or defaults.

## Owned Paths (Do Not Edit Outside These Paths)
- `crates/plume-core/src/types/ai_fallback.rs` (new)
- `crates/plume-core/src/types/ai.rs`
- `crates/plume-core/src/types/mod.rs`
- `crates/plume-ai/src/resilience.rs` (new)
- `crates/plume-ai/src/lib.rs`
- `crates/plume-ai/src/providers.rs`
- `crates/plume-protocol/src/ai_resilience.rs` (new)
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-protocol/src/params.rs`
- `crates/plume-daemon/src/rpc/ai_resilience.rs` (new)
- `crates/plume-daemon/src/rpc/accounts.rs`
- `crates/plume-daemon/src/rpc/ai_actions.rs`
- `crates/plume-daemon/src/rpc/ai_polish_translate.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `apple/Sources/PlumeModels/AiResilienceModels.swift` (new)
- `apple/Sources/PlumeModels/Models+AI.swift`
- `apple/Sources/PlumeClient/PlumeClient+AiResilience.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiResilienceEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiResilienceL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiResilienceSettingsCardView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiResilienceStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`

## Implementation Tasks

### 1. Rust Core Types (`plume-core`)
- Create `crates/plume-core/src/types/ai_fallback.rs` defining `AiFallbackConfig` (`Debug, Clone, PartialEq, Eq, Serialize, Deserialize`) with defaults:
  - `enabled: bool` (`false`)
  - `backend: AiBackend` (`Api`)
  - `api_protocol: OpenAiProtocol` (`Auto`)
  - `base_url: String` (`""`)
  - `model: String` (`""`)
  - `api_key_vault_id: Option<String>` (`None`)
  - `cli_preset: AiCliPreset` (`Agy`)
  - `cli_protocol: AiCliProtocol` (`AcpFirst`)
  - `cli_command: String` (`""`)
  - `cli_model: String` (`""`)
  - `max_retries: u8` (default `1`, helper clamps to `0..=3`)
  - `circuit_breaker_threshold: u8` (default `3`, helper clamps to `2..=10`)
  - `circuit_cooldown_secs: u64` (default `60`, helper clamps to `15..=600`)
  - Helper `pub fn is_configured(&self) -> bool` and `pub fn to_ai_config(&self, primary: &AiConfig) -> AiConfig`.
- Re-export `ai_fallback::*` from `crates/plume-core/src/types/mod.rs`.
- Add `#[serde(default)] pub fallback: AiFallbackConfig` to `AiConfig` in `crates/plume-core/src/types/ai.rs` (also initialize `fallback: AiFallbackConfig::default()` in `Default::default()`).

### 2. Rust AI Resilience Engine (`plume-ai`)
- Create `crates/plume-ai/src/resilience.rs` (`#![forbid(unsafe_code)]` compliant):
  - `CircuitState` enum (`Closed`, `Open`, `HalfOpen`), `AiResilienceEvent`, `AiResilienceSnapshot`.
  - Global `OnceLock<RwLock<AiCircuitTracker>>` storing primary failure count, circuit open deadline (`Instant` + unix timestamp), total retries, total failovers, last error (truncated ≤ 180 chars), and last 12 resilience events (`VecDeque`).
  - `is_transient_error(err: &CoreError) -> bool`: detects `CoreError::Network`, HTTP `429`, `500`, `502`, `503`, `504`, `timeout`, `timed out`, `rate limit`, `overloaded`, `temporarily unavailable`, `connection reset`.
  - `pub fn resilience_snapshot(config: &AiConfig) -> AiResilienceSnapshot` and `pub fn reset_circuit()`.
  - `pub(crate) async fn execute_with_resilience(...)` called from `AiClient::complete_with_meta`:
    1. If circuit is `Open` (cooldown still active) AND fallback is configured → skip primary directly, invoke fallback backend, record `failover` event and telemetry with `|fallback` protocol suffix.
    2. Otherwise execute primary with up to `max_retries` transient retries (backoff `350ms`, `900ms`, `1800ms`), recording retry count & event on each retry.
    3. On primary success → reset consecutive failures & close circuit.
    4. On primary final failure → increment consecutive failures (opening circuit if `>= threshold`). If fallback is configured, execute fallback once (`build_fallback_client()`), record failover event + telemetry (`<proto>|fallback`), and return fallback output if successful.
- Update `crates/plume-ai/src/lib.rs`:
  - Add `pub(crate) fallback_api_key: Option<SecretValue>` on `AiClient` (default `None` in `with_scenario`), `pub fn with_fallback_key(mut self, key: Option<SecretValue>) -> Self`, `pub fn build_fallback_client(&self) -> Result<Option<Self>>`.
  - Expose `pub use resilience::{AiResilienceEvent, AiResilienceSnapshot, CircuitState, reset_circuit, resilience_snapshot};`.
  - Route `complete_with_meta` through `resilience::execute_with_resilience` (avoiding infinite recursion by setting `fallback.enabled = false` on the constructed fallback `AiClient`).
  - Keep `crates/plume-ai/src/providers.rs` cleanly under 700 lines (expose `complete_primary_once` helper if needed).

### 3. Protocol & Daemon RPC (`plume-protocol` & `plume-daemon`)
- Create `crates/plume-protocol/src/ai_resilience.rs` with `AiResilienceEventDto`, `AiResilienceStatusResult`, `AiTestFallbackParams`, `AiResetCircuitResult`, and re-export from `crates/plume-protocol/src/lib.rs`.
- Add `#[serde(default)] pub ai_fallback_api_key_plaintext: Option<String>` to `UpdateSettingsParams` in `crates/plume-protocol/src/params.rs`.
- Update `crates/plume-daemon/src/rpc/accounts.rs` (`update_settings`): if `ai_fallback_api_key_plaintext` is non-empty, store in `state.vault` under `"ai_fallback_api_key"` and set `p.settings.ai.fallback.api_key_vault_id = Some("ai_fallback_api_key".to_owned())`; otherwise preserve existing `existing.ai.fallback.api_key_vault_id` when omitted.
- Create `crates/plume-daemon/src/rpc/ai_resilience.rs` implementing:
  - `ai.resilience_status`: returns live `plume_ai::resilience_snapshot(&settings.ai)` mapped to `AiResilienceStatusResult` (in `demo_mode`, returns rich realistic status when no live calls have run yet).
  - `ai.test_fallback`: constructs an `AiClient` from `fallback.to_ai_config(&primary)` with draft or vault fallback key, runs `test_connection()` (in `demo_mode` without live API config returns a simulated success `AiTestResult` with latency).
  - `ai.reset_circuit`: calls `plume_ai::reset_circuit()` and returns updated status.
- Wire `"ai.resilience_status" | "ai.test_fallback" | "ai.reset_circuit"` in `crates/plume-daemon/src/rpc/mod.rs`.
- Attach `.with_fallback_key(fallback_key)` when building `AiClient` in `crates/plume-daemon/src/rpc/ai_actions.rs` and `crates/plume-daemon/src/rpc/ai_polish_translate.rs`.

### 4. Apple Swift Models, Client & Native UI
- Create `apple/Sources/PlumeModels/AiResilienceModels.swift`: `AiFallbackConfig`, `AiCircuitHealthState`, `AiResilienceEvent`, `AiResilienceStatus`.
- Update `apple/Sources/PlumeModels/Models+AI.swift`: add `public var fallback: AiFallbackConfig` to `AiConfig` with default `AiFallbackConfig()` in `init` and `decodeIfPresent(AiFallbackConfig.self, forKey: .fallback) ?? AiFallbackConfig()` in `init(from:)` (keep file < 770 lines).
- Create `apple/Sources/PlumeClient/PlumeClient+AiResilience.swift`:
  - `aiResilienceStatus() async throws -> AiResilienceStatus`
  - `aiTestFallback(config: AiConfig, fallbackApiKeyPlaintext: String?) async throws -> AiTestResult`
  - `aiResetCircuit() async throws -> AiResilienceStatus`
  - `updateSettings(_ settings: AppSettings, aiApiKey: String?, aiFallbackApiKey: String?) async throws -> AppSettings`
- Create `apple/Sources/PlumeProductivityKit/AiResilienceL10n.swift` (complete symmetric EN & ZH-Hans keys) and `apple/Sources/PlumeProductivityKit/AiResilienceEngine.swift` (presets: Local Ollama, Local CLI Agent, Secondary Responses API, OpenRouter; demo status fixture & simulated failover drill helper).
- Create `apple/Sources/PlumeProductivityUI/Views/AiResilienceSettingsCardView.swift` (compact Atelier settings card showing live circuit badge, fallback target summary, retry/failover KPIs, and button opening the Studio sheet) and `apple/Sources/PlumeProductivityUI/Views/AiResilienceStudioSheetView.swift` (full configuration, preset quick-fill, live test probe, circuit breaker controls, recent resilience timeline, and Save button).
- Mount `AiResilienceSettingsCardView(store: store, onMutate: { markDirty() })` in `apple/Sources/PlumeApp/Views/SettingsView+AI.swift` right after `AiBenchmarkSettingsCardView` (keep `SettingsView+AI.swift` ≤ 775 lines).

## Acceptance Criteria
1. All new and modified Rust/Swift files compile cleanly with `#![forbid(unsafe_code)]`, zero third-party Swift packages, and every file strictly ≤ 800 lines.
2. `AiConfig` JSON deserialization remains 100% backward-compatible when `fallback` is absent.
3. Transient primary failures retry up to `max_retries`, trip circuit after threshold, and automatically fail over to the configured backup backend/model while tagging telemetry `|fallback`.
4. Settings -> AI (`--open-settings ai`) cleanly renders `AiResilienceSettingsCardView` and opens `AiResilienceStudioSheetView` in both EN and ZH-Hans (and `--demo` mode) with zero truncated labels or fake buttons.
