# AI Provider & Translation Fidelity Live Benchmark Lab (Rust + SwiftUI)

## Overview
Plume Mail supports OpenAI **Responses API (`/responses`)**, **Chat Completions (`/chat/completions`)**, multiple upstream models, `reasoning_effort` levels (`low`/`medium`/`high`), and strict Translation Glossary rules—yet `Settings -> AI` currently only offers a single blind `ping -> OK` connection test. Users have no way to empirically measure **Time-to-First-Token (TTFT)**, **streaming throughput (chars/sec)**, **Glossary Term Locking compliance**, or **Numeric/Date Fact Preservation** when comparing two protocols, models, or reasoning levels.

This feature delivers a full-stack Rust (`plume-protocol` + `plume-daemon`) and SwiftUI (`PlumeClient` + `PlumeProductivityKit` + `PlumeProductivityUI` + `SettingsView+AI.swift`) **AI Provider & Translation Fidelity Live Benchmark Lab** that runs non-destructive streaming probes without overwriting saved settings, scores Preset A vs Preset B side-by-side, and lets users apply the winning protocol/model/reasoning configuration in one click.

## User Stories
- As a user configuring `Settings -> AI`, I can see a compact **AI Benchmark & Fidelity Lab** card showing my last benchmark winner, TTFT, glossary adherence, and fact fidelity—and launch the full side-by-side Benchmark Lab.
- As an AI power user, I can pit **Preset A vs Preset B** (e.g., `Responses API` vs `Chat Completions`, `reasoning_effort: low` vs `medium`, or two fetched models) against built-in cross-language email test suites (SaaS Contract EN→ZH, Japanese Executive Schedule JA→EN, European Invoice DE→ZH) or a custom snippet.
- As a translator/executive, I get objective Rust-measured **TTFT (ms)**, **total latency (ms)**, **chars/sec**, **Glossary Lock Score (0-100%)**, and **Fact Preservation Score (0-100%)**, plus side-by-side translated outputs with matched/missed terms highlighted.
- As a busy user, I can click **Apply Winner to AI Settings** to adopt the winning protocol/model/reasoning level (marking Settings dirty so I can review and save) or copy the structured Markdown/JSON benchmark report.

## Architecture & Module Placement
### 1. Rust Protocol & Daemon RPC (`#![forbid(unsafe_code)]`)
- **`crates/plume-protocol/src/ai_benchmark.rs`** (new) & re-export in **`crates/plume-protocol/src/lib.rs`**:
  - `AiBenchmarkProbeParams`:
    - `config_override: Option<AiConfig>` (optional unsaved Settings AI draft; falls back to stored settings)
    - `api_key_plaintext: Option<String>` (optional unsaved draft key; falls back to vault key without saving)
    - `protocol_override: Option<OpenAiProtocol>`
    - `model_override: Option<String>`
    - `reasoning_effort_override: Option<ReasoningEffort>`
    - `temperature_override: Option<f32>`
    - `target_language: String`
    - `tone: Option<String>`
    - `sample_subject: String`
    - `sample_body: String`
    - `glossary: Vec<TranslationGlossaryParam>`
    - `expected_facts: Vec<String>`
  - `AiBenchmarkProbeResult`:
    - `ok: bool`, `error: Option<String>`, `is_demo_simulated: bool`
    - `protocol_used: String`, `model_used: String`, `reasoning_effort: String`
    - `ttft_ms: u64`, `total_latency_ms: u64`, `output_chars: u64`, `chars_per_sec: f64`
    - `translated_subject: String`, `translated_body: String`
    - `glossary_total: u32`, `glossary_matched: u32`, `glossary_score_pct: u8`, `matched_terms: Vec<String>`, `missed_terms: Vec<String>`
    - `facts_total: u32`, `facts_preserved: u32`, `facts_score_pct: u8`, `missing_facts: Vec<String>`
    - `overall_score: u8`
- **`crates/plume-daemon/src/rpc/ai_benchmark.rs`** (new) & dispatch route `"ai.benchmark_probe"` in **`crates/plume-daemon/src/rpc/mod.rs`**:
  - Resolves effective `AiConfig` from `config_override` or `state.store.get_settings()`, applies `protocol_override`, `model_override`, `reasoning_effort_override`, `temperature_override`, and resolves API key (plaintext draft -> vault).
  - When AI is enabled (or `config_override` has `enabled: true` and valid endpoint/key): builds `AiClient::new(&effective_cfg, api_key)` and invokes `client.translate_stream(...)` while capturing `first_token_at: Arc<Mutex<Option<Instant>>>` inside the `on_delta` closure to measure true **TTFT (ms)** and **total latency (ms)**!
  - Evaluates deterministic Rust-side **Glossary Adherence** (checks `preserve_original` exact/case-insensitive presence or mapped `target` presence in translated output) and **Fact Preservation** (checks each `expected_facts` token in translated output), then computes weighted `overall_score` (`40%` glossary + `35%` facts + `25%` latency/TTFT speed score).
  - When AI is disabled and `state.config.demo_mode` is true: returns realistic deterministic simulated probe metrics differentiating `responses` vs `chat_completions` and `low` vs `medium` vs `high` reasoning effort so `--open-settings ai` in `--demo` mode works smoothly out of the box!

### 2. Swift Client, Kit & UI
- **`apple/Sources/PlumeClient/PlumeClient+AiBenchmark.swift`** (new):
  - Defines `AiBenchmarkProbeParamsPayload` / `AiBenchmarkProbeResult` (`Decodable`, `Sendable`) and `public func aiBenchmarkProbe(...) async throws -> AiBenchmarkProbeResult` calling `"ai.benchmark_probe"`.
- **`apple/Sources/PlumeProductivityKit/`** (new files):
  - `AiBenchmarkLabModels.swift`: `AiBenchmarkSuitePreset` (3 built-in cross-language email benchmarks: SaaS Contract EN→ZH, Japanese Client Schedule JA→EN, European Invoice DE→ZH + Custom), `AiBenchmarkArmConfig` (protocol, model, reasoningEffort, tone), `AiBenchmarkComparisonSummary` (winner `.armA` / `.armB` / `.tie`, delta TTFT, delta overall score, rationale), and lightweight local `AiBenchmarkHistoryStore` (persists last benchmark summary in `UserDefaults` when not in demo mode).
  - `AiBenchmarkLabL10n.swift`: Full EN & `zh-Hans` localization dictionary with key parity.
  - `AiBenchmarkLabEngine.swift`: Built-in benchmark fixtures with glossary terms & expected facts, winner arbitration (`compare(armA:armB:localeCode:)`), and Markdown/JSON report exporter (`exportMarkdownReport(...)`).
- **`apple/Sources/PlumeProductivityUI/Views/`** (new files):
  - `AiBenchmarkSettingsCardView.swift`: Compact Plume Atelier `SettingsSectionCard` embedded in `SettingsView+AI.swift` showing last winner badge, TTFT & Fidelity KPIs, and **Open Benchmark Lab** / **Quick Run A/B** buttons.
  - `AiBenchmarkLabSheetView.swift`: 820x620 side-by-side A/B Lab sheet:
    - Suite selector (3 built-in multilingual email scenarios + Custom text/glossary input).
    - Side-by-side **Arm A vs Arm B** configuration bars (Protocol: Auto/Responses/Chat, Model picker from `fetchedModels` + free text, Reasoning Effort: Low/Medium/High).
    - **Run A/B Benchmark** button running both probes (sequentially or concurrently with clear live progress) via `store.client.aiBenchmarkProbe(...)`.
    - Visual Metric Comparison Bars (TTFT ms, Total Latency ms, Chars/sec, Glossary Lock %, Fact Preservation %, Overall Score) + Winner Banner.
    - Side-by-side Translated Subject & Body preview cards with matched/missed glossary chips & fact verification pills.
    - Footer actions: **Apply Winner to AI Settings** (updates `store.settings.ai.apiProtocol`, `model`, `reasoningEffort` and invokes `onApplyWinner()` to mark settings dirty) + **Copy Markdown Report**.
- **`apple/Sources/PlumeApp/Views/SettingsView+AI.swift`**:
  - Embed `AiBenchmarkSettingsCardView(store: store, fetchedModels: fetchedModels, draftApiKey: draftApiKey, onApplyWinner: { markDirty() })` cleanly in `AiSettingsTab` (~8 lines added; currently 753 lines -> ~761 lines <= 800!).

## Technical Constraints
- Rust `#![forbid(unsafe_code)]`; zero new Cargo crates or Swift third-party packages.
- Keep `SettingsView+AI.swift`, `crates/plume-daemon/src/rpc/mod.rs`, and `crates/plume-protocol/src/lib.rs` strictly `<= 800` lines.
- Never persist or log plaintext API keys; never write real API keys into any file.
- Full EN & `zh-Hans` parity and deterministic `--demo` support (`--open-settings ai`).
