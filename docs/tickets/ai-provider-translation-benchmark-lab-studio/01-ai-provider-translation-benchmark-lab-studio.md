# Ticket: AI Provider & Translation Fidelity Live Benchmark Lab (Rust + SwiftUI)

## Objective
Implement the full-stack Rust (`ai.benchmark_probe`) + SwiftUI (`Settings -> AI`) AI Provider & Translation Fidelity Live Benchmark Lab as specified in `docs/specs/ai-provider-translation-benchmark-lab-studio.md`.

## Strict Execution Mode (Fast Zero-Compile Dev Round)
- **DO NOT write unit tests** in this round.
- **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this round.
- Focus 100% on writing clean, Rust `#![forbid(unsafe_code)]` & Swift 6 (`Sendable` + `package` access) compilable production code, keeping every file strictly `<= 800` lines, maintaining complete EN/ZH localization parity, and providing high-craft `--demo` support.

## Owned Paths (Do NOT touch files outside this list)
- `crates/plume-protocol/src/ai_benchmark.rs` (new)
- `crates/plume-protocol/src/lib.rs` (edit — declare `mod ai_benchmark; pub use ai_benchmark::*;`)
- `crates/plume-daemon/src/rpc/ai_benchmark.rs` (new)
- `crates/plume-daemon/src/rpc/mod.rs` (edit — declare `mod ai_benchmark;` and dispatch `"ai.benchmark_probe"`)
- `apple/Sources/PlumeClient/PlumeClient+AiBenchmark.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiBenchmarkLabModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiBenchmarkLabL10n.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiBenchmarkLabEngine.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiBenchmarkSettingsCardView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiBenchmarkLabSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift` (edit — embed `AiBenchmarkSettingsCardView`, keep total file <= 775 lines)

## Implementation Steps
1. **Rust Protocol (`crates/plume-protocol/src/ai_benchmark.rs` & `lib.rs`)**:
   - Define `AiBenchmarkProbeParams` and `AiBenchmarkProbeResult` with `Serialize, Deserialize, Debug, Clone` (use existing `plume_core::{AiConfig, OpenAiProtocol, ReasoningEffort}` and `crate::TranslationGlossaryParam`).
   - Re-export from `crates/plume-protocol/src/lib.rs`.
2. **Rust Daemon RPC (`crates/plume-daemon/src/rpc/ai_benchmark.rs` & `mod.rs`)**:
   - Implement `pub(super) async fn handle_ai_benchmark_probe(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse`.
   - Resolve `effective_cfg` from `p.config_override` or `state.store.get_settings().await.unwrap_or_default().ai`; apply optional overrides (`protocol_override`, `model_override`, `reasoning_effort_override`, `temperature_override`).
   - Resolve `api_key`: use non-empty `p.api_key_plaintext` (wrapped in `SecretString::new(...)` if `AiClient::new` takes `Option<SecretString>` — verify exact signature in `crates/plume-ai/src/lib.rs` before coding!), otherwise look up `effective_cfg.api_key_vault_id` in `state.vault`.
   - When `effective_cfg.enabled`: construct `AiClient::new(&effective_cfg, api_key)`, start `Instant::now()`, call `client.translate_stream(...)` recording `first_delta_ms` on first non-empty delta, compute `total_latency_ms`, `output_chars`, `chars_per_sec`, evaluate `glossary` adherence & `expected_facts` preservation, and compute `overall_score`.
   - When `!effective_cfg.enabled && state.config.demo_mode`: return deterministic realistic simulated metrics differentiating `protocol_override` (`responses` vs `chat_completions`) and `reasoning_effort_override` (`low` vs `medium` vs `high`) with `is_demo_simulated: true`.
   - Wire `"ai.benchmark_probe"` in `crates/plume-daemon/src/rpc/mod.rs`.
3. **Swift Client (`apple/Sources/PlumeClient/PlumeClient+AiBenchmark.swift`)**:
   - Define `public struct AiBenchmarkProbeResult: Decodable, Sendable, Equatable` matching the Rust snake_case JSON fields (via `CodingKeys`).
   - Add `public func aiBenchmarkProbe(...) async throws -> AiBenchmarkProbeResult` on `PlumeAPIClient`.
4. **Swift Kit (`PlumeProductivityKit`)**:
   - `AiBenchmarkLabModels.swift`: Define `AiBenchmarkSuitePreset` (3 multilingual business email fixtures + `.custom`), `AiBenchmarkArmConfig`, `AiBenchmarkWinner`, `AiBenchmarkComparisonSummary`, and `AiBenchmarkSnapshotStore` (caches last run summary for the Settings card).
   - `AiBenchmarkLabL10n.swift`: Full EN & `zh-Hans` strings with strict key parity.
   - `AiBenchmarkLabEngine.swift`: Provide built-in suites with glossary items & expected facts, comparison/winner scoring, and Markdown report generator.
5. **Swift UI (`PlumeProductivityUI` & `SettingsView+AI.swift`)**:
   - `AiBenchmarkSettingsCardView.swift`: Compact `SettingsSectionCard` showing last winner / TTFT / Glossary & Fact fidelity KPIs, plus **Open Benchmark Lab** button presenting `AiBenchmarkLabSheetView`.
   - `AiBenchmarkLabSheetView.swift`: 820x620 side-by-side A/B Lab sheet with suite picker, Arm A & Arm B protocol/model/reasoning controls, live **Run A/B Benchmark** execution calling `store.client.aiBenchmarkProbe(...)`, comparative TTFT/TPS/Glossary/Fact metric bars, translated subject+body preview with matched/missed term pills, **Apply Winner to AI Settings** CTA, and **Copy Report** action.
   - `SettingsView+AI.swift`: Insert `AiBenchmarkSettingsCardView(...)` inside `SettingsScrollContainer` right after `AiObservabilitySettingsCardView` (~8 lines added; verify file stays well under 800 lines).

## Done Criteria
- `Settings -> AI` displays the AI Benchmark & Fidelity Lab card cleanly in both light and dark modes (EN & ZH).
- Running A/B Benchmark invokes the real Rust `ai.benchmark_probe` RPC (measuring real TTFT & throughput on configured Responses/Chat endpoints, or deterministic simulated probes in `--demo` mode), renders side-by-side fidelity scores and outputs, and can apply the winning config directly into Settings.
- Zero changes outside `owned_paths`, zero `unsafe` Rust, zero third-party packages, zero real API keys.
