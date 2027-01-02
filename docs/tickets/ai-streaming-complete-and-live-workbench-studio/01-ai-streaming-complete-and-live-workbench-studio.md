# Ticket: Rust Responses API Streaming Completion Engine (`ai.complete_text_stream`) & Live Bilingual Reasoning Workbench

- **ID**: `ai-streaming-complete-and-live-workbench-studio-01`
- **Spec**: `docs/specs/ai-streaming-complete-and-live-workbench-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## 极速零编译模式约束（必须严格遵守）
- 本轮为**非验收轮极速零编译模式**：**严禁编写任何单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
- 请务必仔细静态核对 Rust `#![forbid(unsafe_code)]`、trait/类型导入、async move 生命周期与 Swift 6 `Sendable`/`@MainActor` 严格编译正确性，严禁遗留未解析符号或超 800 行文件，严禁写入任何真实 API Key。

## Owned Paths（严禁修改此列表之外的任何文件）
- `crates/plume-protocol/src/ai_complete_stream.rs` (new)
- `crates/plume-protocol/src/lib.rs` (edit: export module & structs)
- `crates/plume-ai/src/complete_stream.rs` (new)
- `crates/plume-ai/src/lib.rs` (edit: register `mod complete_stream;`)
- `crates/plume-daemon/src/rpc/ai_complete_stream.rs` (new)
- `crates/plume-daemon/src/rpc/mod.rs` (edit: register `mod ai_complete_stream;` and `"ai.complete_text_stream"` match arm)
- `apple/Sources/PlumeModels/AiCompleteStreamModels.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+AiCompleteStream.swift` (new)
- `apple/Sources/PlumeAppCore/State/AiCompleteStreamHub.swift` (new)
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift` (edit: dispatch `complete_text` & `complete_text_reasoning` events to `AiCompleteStreamHub.shared`)
- `apple/Sources/PlumeProductivityKit/AiStreamingWorkbenchL10n.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiStreamingWorkbenchEngine.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiStreamingWorkbenchSettingsCardView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiStreamingWorkbenchSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift` (edit: add `AiStreamingWorkbenchSettingsCardView(store: store)` — keep total lines ≤ 775)

## Implementation Plan

### Part 1: Rust Protocol, AI Engine & Daemon RPC (`#![forbid(unsafe_code)]`)
1. **`crates/plume-protocol/src/ai_complete_stream.rs` & `crates/plume-protocol/src/lib.rs`**:
   - Define `AiCompleteTextStreamParams`:
     - `stream_id: Option<String>`
     - `system: Option<String>`
     - `prompt: String`
     - `scenario: Option<AiScenario>`
     - `output_language: Option<String>`
     - `response_format: Option<String>`
     - `glossary: Vec<TranslationGlossaryParam>` (with `#[serde(default)]`)
     - `inject_stored_glossary: Option<bool>` (defaults to `true` in handler)
   - Define `AiCompleteTextStreamResult`:
     - `stream_id: String`
     - `scenario: String`
     - `glossary_injected_count: usize`
     - `is_demo: bool`
   - Re-export both structs from `crates/plume-protocol/src/lib.rs`.
2. **`crates/plume-ai/src/complete_stream.rs` & `crates/plume-ai/src/lib.rs`**:
   - Add `pub async fn complete_text_stream_with_reasoning(&self, system: Option<&str>, prompt: &str, output_language: Option<&str>, response_format: Option<&str>, glossary: &[TranslationGlossaryItem], on_text: &mut (dyn FnMut(String) + Send), on_reasoning: &mut (dyn FnMut(String) + Send)) -> Result<StreamedReasoningOutput>`.
   - Assemble the system prompt identically to `AiClient::complete_text` (custom system fallback, JSON mode instruction when `response_format == "json"`, `output_language` prose instruction, and formatted glossary prompt block if non-empty), truncate user prompt safely to 16,000 chars, and delegate to `self.complete_with_reasoning_stream(&system_prompt, &truncated_prompt, on_text, on_reasoning).await`.
   - Note: check helper visibility in `tasks.rs` vs `complete_stream.rs`; define small clean local helper functions (`build_complete_stream_system_prompt`, `describe_lang_label`) inside `complete_stream.rs` so we do NOT need to touch `tasks.rs`!
3. **`crates/plume-daemon/src/rpc/ai_complete_stream.rs` & `crates/plume-daemon/src/rpc/mod.rs`**:
   - Implement `pub(super) async fn handle_ai_complete_text_stream(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse`:
     - Validate `prompt.trim()` non-empty.
     - Resolve `stream_id = super::ai_stream::resolve_stream_id(p.stream_id)`, `scenario = p.scenario.unwrap_or(AiScenario::Analysis)`, `msg_marker = MessageId("ai:complete_stream".to_owned())`.
     - If `p.inject_stored_glossary.unwrap_or(true)`, call `super::ai_glossary::merge_stored_glossary_for_text(state, &p.prompt, p.glossary).await`; otherwise map `p.glossary` directly into `Vec<plume_ai::TranslationGlossaryItem>`. Record `glossary_injected_count = glossary_items.len()`.
     - **Live AI branch (`settings.ai.enabled`)**:
       - Resolve primary & fallback keys (`super::ai_resilience::resolve_fallback_api_key`), construct `AiClient::for_scenario(&settings.ai, api_key, scenario)?.with_fallback_key(fallback_key)`.
       - Cancel any previous stream with the same `stream_id` in `state.active_ai_streams`, register a new `ActiveAiStream` (`run_id`, `canceled: Arc<AtomicBool>`, `abort_handle`), and spawn a background tokio task calling `client.complete_text_stream_with_reasoning(...)`.
       - Inside callbacks, emit `DaemonEvent::AiStreamDelta { stream_id, message_id, kind: "complete_text".into(), delta }` and `kind: "complete_text_reasoning".into()` (only while `!canceled_bg.load(Ordering::Relaxed)`).
       - On success, emit `DaemonEvent::AiStreamCompleted { stream_id, message_id, kind: "complete_text".into(), summary: None, draft_reply: Some(AiDraftReplyResult { subject: String::new(), body: final_text }) }`.
       - On error, emit `DaemonEvent::AiStreamError { stream_id, message_id, kind: "complete_text".into(), error, canceled }`.
       - Clean up `active_ai_streams` entry if `run_id` still matches.
     - **Demo fallback branch (`state.config.demo_mode`)**:
       - Spawn an abortable `ActiveAiStream` task that streams 3–4 short reasoning chunks (`kind: "complete_text_reasoning"`) followed by realistic bilingual/structured answer chunks (`kind: "complete_text"`) using `chunk_text_for_demo` + `DEMO_AI_STREAM_CHUNK_DELAY_MS`, then emits `AiStreamCompleted`.
     - Return `ok_serialized(id, AiCompleteTextStreamResult { stream_id, scenario: scenario_label, glossary_injected_count, is_demo })`.
   - Wire `mod ai_complete_stream;` and `"ai.complete_text_stream" => ai_complete_stream::handle_ai_complete_text_stream(state, &id, req.params).await` in `crates/plume-daemon/src/rpc/mod.rs`.

### Part 2: Swift Models, Client & Reusable Streaming Hub
4. **`apple/Sources/PlumeModels/AiCompleteStreamModels.swift`**:
   - Define `AiCompleteTextStreamResult: Codable, Sendable, Equatable` (`streamId`, `scenario`, `glossaryInjectedCount`, `isDemo` with `CodingKeys` matching snake_case Rust fields).
   - Define `AiStreamingScenarioOption: String, CaseIterable, Identifiable, Sendable` (`translation`, `compose`, `analysis`, `triage`, `general`).
5. **`apple/Sources/PlumeClient/PlumeClient+AiCompleteStream.swift`**:
   - Add `public func aiCompleteTextStream(streamId: String? = nil, system: String? = nil, prompt: String, scenario: String? = "analysis", outputLanguage: String? = nil, responseFormat: String? = nil, glossary: [TranslationGlossaryParam]? = nil, injectStoredGlossary: Bool = true) async throws -> AiCompleteTextStreamResult` calling `"ai.complete_text_stream"`.
6. **`apple/Sources/PlumeAppCore/State/AiCompleteStreamHub.swift` & `AppStore+Events.swift`**:
   - Create `@MainActor @Observable public final class AiCompleteStreamHub` (`public static let shared = AiCompleteStreamHub()`) with:
     - Observable state: `activeStreamId`, `isStreaming`, `isReasoningActive`, `isDemoStream`, `streamedText`, `reasoningText`, `errorMessage`, `glossaryInjectedCount`, `ttftMs: Int?`, `elapsedMs: Int`, `charsPerSecond: Double`, `activeScenario: String`.
     - Lifecycle methods: `start(client:prompt:system:scenario:outputLanguage:responseFormat:glossary:injectStoredGlossary:)`, `cancel(using client: PlumeClient)`, `reset()`.
     - Event handlers: `handleTextDelta(streamId:delta:)`, `handleReasoningDelta(streamId:delta:)`, `handleCompleted(streamId:finalText:)`, `handleError(streamId:error:canceled:)`.
   - Wire `kind == "complete_text"` and `kind == "complete_text_reasoning"` cleanly in `AppStore+Events.swift` under `.aiStreamDelta`, `.aiStreamCompleted`, and `.aiStreamError` (mirroring `AskInboxStreamHub.shared`).

### Part 3: Live Bilingual Streaming Workbench UI (`Settings -> AI`)
7. **`apple/Sources/PlumeProductivityKit/AiStreamingWorkbenchL10n.swift` & `AiStreamingWorkbenchEngine.swift`**:
   - Complete EN & ZH-Hans L10n dictionary.
   - Define 5 curated bilingual workbench presets (`bilingualGlossaryTranslate`, `executiveCrossCulturalRewrite`, `contractPlainBreakdown`, `structuredJsonExtract`, `responsesReasoningProbe`), each with localized title, subtitle, recommended `AiStreamingScenarioOption`, default `system` prompt, sample cross-language `prompt`, and `responseFormat`.
   - Helper `previewMatchedGlossaryTerms(prompt:entries:)` so users see which glossary terms will be auto-injected before clicking Run.
8. **`apple/Sources/PlumeProductivityUI/Views/AiStreamingWorkbenchSettingsCardView.swift` & `AiStreamingWorkbenchSheetView.swift`**:
   - `AiStreamingWorkbenchSettingsCardView`: Compact Atelier `SettingsSectionCard` matching `AiAutopilotSettingsCardView` / `AiBenchmarkSettingsCardView`, showing active API protocol (`Responses` / `Chat` / `Auto`) & model pill plus prominent `Open Streaming Workbench` button hosting `.sheet` for `AiStreamingWorkbenchSheetView`.
   - `AiStreamingWorkbenchSheetView`: Responsive macOS sheet (`minWidth: 820, idealWidth: 920, minHeight: 600, idealHeight: 700`) with:
     - Preset chip bar (5 one-click bilingual presets);
     - Controls strip: Scenario Picker, Output Language Picker, JSON/Text toggle, `Inject SQLite Glossary` toggle with live matched-term count pill;
     - Prompt & collapsible System Prompt editors;
     - Primary `Stream Run` / `Stop` (`ai.cancel_stream`) action bar + Live Telemetry HUD (`TTFT`, `Elapsed`, `Chars/s`, `Glossary Count`, `Live / Demo`);
     - Collapsible **Thinking / Reasoning Trace** card (auto-expands or pulses subtly while `isReasoningActive`, stays collapsible after completion);
     - Live Streaming Output canvas with monospaced option for JSON, `Copy Output`, and `Clear` buttons.
9. **`apple/Sources/PlumeApp/Views/SettingsView+AI.swift`**:
   - Add `AiStreamingWorkbenchSettingsCardView(store: store)` right below `AiAutopilotSettingsCardView(...)` (adding just 1–2 lines; file stays ~774 lines ≤ 800).

## Self-Review Checklist (No Compilation / No Test Commands)
- [ ] All 15 files strictly match `owned_paths`; zero unintended edits.
- [ ] Rust files all carry `#![forbid(unsafe_code)]`, use exact existing `DaemonEvent` / `ActiveAiStream` / `AiClient` signatures, and are ≤ 800 lines.
- [ ] Swift files are all ≤ 800 lines, Swift 6 concurrency-clean (`Sendable` / `@MainActor`), zero third-party deps, explicit imports only.
- [ ] `SettingsView+AI.swift` remains strictly ≤ 800 lines.
- [ ] Complete EN & ZH-Hans L10n symmetry and smooth `--demo` streaming with reasoning deltas.
