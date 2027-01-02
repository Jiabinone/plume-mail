# AI Multi-Provider Fallback Cascade, Transient Retry & Circuit-Breaker Studio

## 1. Background & Problem
Plume Mail powers 100+ AI and translation features across Responses API (`/responses`), Chat Completions (`/chat/completions`), local Ollama endpoints, and local CLI/ACP agents. In daily real-world usage against cloud relays and OpenAI-compatible gateways, transient HTTP `429` rate limits, `502/503/504` upstream hiccups, and short network outages happen frequently. Currently `crates/plume-ai` performs single-shot calls with no transient backoff retry, no secondary fallback provider cascade, and no circuit-breaker health tracking—causing immediate user-facing failures during bursts or brief provider outages.

## 2. Goals & Non-Goals
### Goals
1. **Backward-Compatible Fallback & Retry Configuration (`plume-core` & `PlumeModels`)**:
   - Add `AiFallbackConfig` (nested under `AiConfig.fallback` with `#[serde(default)]` in Rust and `decodeIfPresent` in Swift so existing `settings.json` files upgrade seamlessly).
   - Support primary→secondary failover across any combination of `Api` (Responses/Chat/Auto, e.g. secondary cloud relay or local Ollama `http://127.0.0.1:11434/v1`) and `Cli` (local `agy`/`codex`/custom CLI agent).
   - Store optional fallback API key securely in the daemon encrypted vault (`ai_fallback_api_key`), never in plaintext settings or logs.
2. **Bounded Transient Retry & Process-Wide Circuit Breaker (`plume-ai`)**:
   - Classify transient errors (`429`, `500`, `502`, `503`, `504`, timeout, connection reset) separately from permanent config/auth errors (`401`, `403`, invalid URL/empty model).
   - Retry transient failures up to `max_retries` (`0..=3`, default `1`) with bounded jittered exponential backoff (`350ms`, `900ms`, `1800ms`).
   - Track primary endpoint health via a lightweight thread-safe `AiCircuitTracker` (`closed` / `open` / `half_open`, `consecutive_failures`, `cooldown_remaining_secs`, `total_retries`, `total_failovers`, `last_error`, `recent_events` ring buffer of 12 events).
   - When primary circuit is `open` and a valid fallback is configured, route directly to fallback with zero wasted wait time; after `circuit_cooldown_secs`, transition to `half_open` to probe primary recovery.
   - Tag telemetry events on fallback with `|fallback` suffix (e.g., `responses|fallback`, `chat_completions|fallback`, `cli|fallback`) so the existing Observability Studio surfaces failover rates automatically.
3. **Daemon RPC Surface (`plume-protocol` & `plume-daemon`)**:
   - `ai.resilience_status` → returns live circuit state, retry/failover counters, fallback configuration summary, and recent resilience events (with realistic mock telemetry in `--demo` mode).
   - `ai.test_fallback` → executes a live connectivity probe against the fallback provider/CLI (accepting unsaved draft config + optional plaintext draft fallback key, or realistic demo probe in `--demo`).
   - `ai.reset_circuit` → resets the primary circuit breaker to `closed` immediately.
   - Extend `UpdateSettingsParams` with optional `ai_fallback_api_key_plaintext` persisted into vault under `"ai_fallback_api_key"`.
   - Attach fallback vault key to `AiClient` via `.with_fallback_key(...)` in `ai_actions.rs` and `ai_polish_translate.rs`.
4. **Native macOS Settings -> AI Resilience Card & Studio (`PlumeProductivityKit` & `PlumeProductivityUI` & `SettingsView+AI`)**:
   - Compact `AiResilienceSettingsCardView` inside Settings -> AI showing live circuit health pill (`Healthy` / `Degraded` / `Failover Active`), active fallback target summary, retry/failover counters, and an "Open Resilience Studio" trigger.
   - Full `AiResilienceStudioSheetView`:
     - Retry budget stepper (`0–3`), circuit-breaker failure threshold (`2–6`), cooldown duration (`30s / 60s / 120s / 300s`).
     - Fallback Provider configurator with 1-click presets (Local Ollama, Local CLI Agent, Secondary Responses API, OpenRouter), backend switch (`API` / `CLI`), protocol selector, Base URL, Model, Keychain API Key field (`SecureField`), "Test Fallback" live probe, and "Save Resilience Policy".
     - Live Circuit Telemetry timeline + "Reset Circuit" + `--demo` interactive failover simulation drill.
   - Full EN & ZH-Hans localization parity.

### Non-Goals
- No third-party Swift packages; no `unsafe` Rust code; no real API keys committed anywhere.
- Do not modify existing streaming SSE parsers beyond reusing existing `AiClient` APIs; keep every source file ≤ 800 lines.

## 3. Architecture & Data Contracts
- `crates/plume-core/src/types/ai_fallback.rs`: `AiFallbackConfig` + `is_configured()` + clamped accessors (`effective_max_retries()`, `effective_threshold()`, `effective_cooldown_secs()`).
- `crates/plume-ai/src/resilience.rs`: `CircuitState`, `AiResilienceEvent`, `AiResilienceSnapshot`, global `OnceLock<RwLock<AiCircuitTracker>>`, `is_transient_error(&CoreError) -> bool`, `resilience_snapshot()`, `reset_circuit()`, `execute_with_resilience(...)`.
- `crates/plume-ai/src/lib.rs`: add `pub(crate) fallback_api_key: Option<SecretValue>` on `AiClient`, `pub fn with_fallback_key(mut self, key: Option<SecretValue>) -> Self`, `pub fn build_fallback_client(&self) -> Result<Option<Self>>`, and route `complete_with_meta` through `resilience::execute_with_resilience`.
- `crates/plume-protocol/src/ai_resilience.rs`: `AiResilienceStatusResult`, `AiResilienceEventDto`, `AiTestFallbackParams`, `AiResetCircuitResult`.
- `crates/plume-daemon/src/rpc/ai_resilience.rs`: handlers for `ai.resilience_status`, `ai.test_fallback`, `ai.reset_circuit`.
- `apple/Sources/PlumeModels/AiResilienceModels.swift`: `AiFallbackConfig`, `AiCircuitHealthState`, `AiResilienceEvent`, `AiResilienceStatus`, `AiFallbackPreset`.
- `apple/Sources/PlumeClient/PlumeClient+AiResilience.swift`: `aiResilienceStatus()`, `aiTestFallback(...)`, `aiResetCircuit()`, `updateSettingsWithFallbackKey(...)`.
- `apple/Sources/PlumeProductivityKit/AiResilienceEngine.swift` & `AiResilienceL10n.swift`: preset builders, health badge logic, demo simulation data, complete EN/ZH strings.
- `apple/Sources/PlumeProductivityUI/Views/AiResilienceSettingsCardView.swift` & `AiResilienceStudioSheetView.swift`: Settings card + interactive Studio sheet.

## 4. Security & Privacy
- Fallback API keys are stored only in `state.vault` (`ai_fallback_api_key`) and masked/cleared immediately in the SwiftUI sheet after save.
- `ai.resilience_status` never returns raw API keys or sensitive email bodies; `last_error` is truncated to ≤ 180 chars.
