# Ticket 01: Streaming Translation Live Responses API Reasoning Trace & Glossary Fidelity Telemetry

## Objective
Upgrade Plume Mail's flagship streaming translation pipeline (`ai.translate_stream`) across Rust (`plume-ai`, `plume-daemon`) and SwiftUI (`PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`, `PlumeApp`) so it streams live Responses API reasoning traces (`kind: "translate_reasoning"`), measures TTFT/elapsed latency, audits Terminology Glossary hit/preservation fidelity deterministically, and presents a sleek collapsible Atelier telemetry & reasoning bar in the Reader.

## Fast-Dev Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` (compilation and verification happen in the scheduled batch QA round).
- Focus on writing complete, cleanly structured, compilable production code with zero placeholders/stubs, `#![forbid(unsafe_code)]`, zero third-party Swift packages, EN/ZH L10n symmetry, `--demo` support, and every file strictly ≤ 800 lines.

## Owned Paths (Do NOT edit outside this list)
- `crates/plume-ai/src/translation.rs`
- `crates/plume-daemon/src/rpc/ai_translate_stream.rs`
- `apple/Sources/PlumeAppCore/State/TranslationStreamReasoningHub.swift` (new)
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
- `apple/Sources/PlumeAppCore/State/AppStore+TranslationStream.swift`
- `apple/Sources/PlumeReaderKit/TranslationStreamFidelityModels.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationStreamFidelityEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/TranslationStreamFidelityL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationStreamReasoningBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`

## Implementation Plan

### 1. Rust `crates/plume-ai/src/translation.rs`
- Add `TranslationReasoningStreamOutput`:
  ```rust
  #[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
  pub struct TranslationReasoningStreamOutput {
      pub translated_subject: String,
      pub translated_body: String,
      pub reasoning_trace: String,
  }
  ```
- Refactor prompt construction into a private helper `build_translation_prompts(subject, body, target_language, tone, glossary) -> (String, String)`.
- Add `pub async fn translate_stream_with_reasoning<FText, FReasoning>(&self, subject, body, target_language, tone, glossary, mut on_delta: FText, mut on_reasoning: FReasoning) -> Result<TranslationReasoningStreamOutput>` calling `self.complete_with_reasoning_stream(&system, &prompt, &mut on_delta, &mut on_reasoning).await?`, then parsing `out.text` via `parse_streaming_translation_output(&out.text, subject)` and returning `out.reasoning`.
- Keep `translate_stream(...)` delegating cleanly to `translate_stream_with_reasoning(..., on_delta, |_| {})` so all existing callers continue compiling unchanged.

### 2. Rust `crates/plume-daemon/src/rpc/ai_translate_stream.rs`
- In the real AI branch (`if settings.ai.enabled`):
  - Call `client.translate_stream_with_reasoning(...)`.
  - In `on_delta`, continue sending `DaemonEvent::AiStreamDelta { kind: "translate".to_owned(), ... }`.
  - In `on_reasoning`, guard with `canceled_reasoning.load(Ordering::Relaxed)` and send `DaemonEvent::AiStreamDelta { stream_id, message_id, kind: "translate_reasoning".to_owned(), delta }`.
- In the `--demo` streaming branch:
  - Add a compact helper `build_demo_translation_reasoning(target_language: &str, tone: &str, glossary: &[TranslationGlossaryParam]) -> String` producing a concise, realistic reasoning trace in the target language / bilingual style (mentioning detected register, segment alignment, and how many glossary rules are locked).
  - Stream 2–4 short `kind: "translate_reasoning"` deltas first (respecting `canceled_bg` and `DEMO_AI_STREAM_CHUNK_DELAY_MS`), then stream the existing `"translate"` segment deltas.
- Keep file ≤ 620 lines.

### 3. Swift `PlumeAppCore` Hub & Event Routing
- Create `apple/Sources/PlumeAppCore/State/TranslationStreamReasoningHub.swift`:
  - `package struct TranslationMessageStreamTelemetry: Equatable, Sendable` storing:
    - `streamId: String?`
    - `reasoningText: String`
    - `isReasoningActive: Bool`
    - `isStreamingText: Bool`
    - `startedAt: Date?`
    - `reasoningEndedAt: Date?`
    - `firstTextDeltaAt: Date?`
    - `completedAt: Date?`
    - `ttftMs: Int?`
    - `reasoningElapsedMs: Int`
    - `totalElapsedMs: Int`
    - `chunkCount: Int`
    - Computed helpers: `hasReasoning`, `hasTiming`, `liveReasoningElapsedMs(now:)`.
  - `@Observable @MainActor package final class TranslationStreamReasoningHub` (`package static let shared = TranslationStreamReasoningHub()`):
    - `package var telemetryByMessageId: [String: TranslationMessageStreamTelemetry] = [:]`
    - Methods: `beginTranslation(messageId:chunkCount:)`, `bindStream(streamId:messageId:)`, `appendReasoning(streamId:messageId:delta:)`, `markTextDelta(streamId:messageId:)`, `finishTranslation(messageId:)`, `cancelTranslation(messageId:)`, `state(for messageId: String) -> TranslationMessageStreamTelemetry?`.
- Update `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`:
  - In `case .aiStreamDelta(let streamId, let messageId, let kind, let delta)`:
    - Add `else if kind == "translate_reasoning"` verifying `activeTranslateStreamId == streamId, selectedMessageId == messageId` and forwarding to `TranslationStreamReasoningHub.shared.appendReasoning(streamId: streamId, messageId: messageId, delta: delta)`.
- Update `apple/Sources/PlumeAppCore/State/AppStore+TranslationStream.swift`:
  - Call `TranslationStreamReasoningHub.shared.beginTranslation(messageId: detail.summary.id, chunkCount: chunks.count)` in `startStreamingAiTranslation`.
  - Call `TranslationStreamReasoningHub.shared.bindStream(streamId: streamId, messageId: ctx.messageId)` in `launchNextTranslateStreamChunk`.
  - Call `TranslationStreamReasoningHub.shared.markTextDelta(streamId: streamId, messageId: messageId)` on the first text delta in `handleTranslateStreamDelta`.
  - Call `TranslationStreamReasoningHub.shared.finishTranslation(messageId: context.messageId)` in `finalizeCompletedTranslateStream`, and `cancelTranslation` in `cancelActiveTranslateStream` / failure path.

### 4. Swift `PlumeReaderKit` Fidelity Engine & L10n
- Create `apple/Sources/PlumeReaderKit/TranslationStreamFidelityModels.swift`:
  - `package enum GlossaryTermAuditStatus: String, Sendable, Equatable { case verified, drifted }`
  - `package struct GlossaryTermAuditEntry: Identifiable, Equatable, Sendable` (`id`, `source`, `expectedDisplay`, `preserveOriginal`, `status`, `note`)
  - `package struct TranslationGlossaryFidelityAudit: Equatable, Sendable` (`entries: [GlossaryTermAuditEntry]`, `verifiedCount`, `driftedCount`, `matchedCount`, `allVerified`).
- Create `apple/Sources/PlumeReaderKit/TranslationStreamFidelityEngine.swift`:
  - `package enum TranslationStreamFidelityEngine`:
    - `package static func audit(detail: MessageDetail, translation: EmailTranslationResult?, glossaryEntries: [TranslationGlossaryEntry]) -> TranslationGlossaryFidelityAudit`:
      - Build source corpus from `detail.summary.subject`, `detail.bodyText`, and HTML-stripped `detail.bodyHtml` (or `translation.paragraphs.map(\.original)`).
      - Build translated corpus from `translation.translatedSubject`, `translation.paragraphs.map(\.translated)`, and HTML-stripped `translation.translatedHtml`.
      - For each enabled glossary entry whose `source` appears case-insensitively in the source corpus:
        - If `preserveOriginal` or `target` is empty: check whether `source` appears in translated corpus (case-sensitive preferred, case-insensitive fallback for non-acronym words).
        - Otherwise: check whether `target` appears case-insensitively in translated corpus.
        - Emit `.verified` or `.drifted`.
    - `package static func formatDurationMs(_ ms: Int) -> String` (e.g. `420ms` or `1.4s`).
- Create `apple/Sources/PlumeReaderKit/TranslationStreamFidelityL10n.swift`:
  - Symmetric EN / ZH-Hans dictionary with `package static func string(_ key: String, localeCode: String) -> String` and `format(...)` covering:
    - Live thinking label, completed thinking summary, TTFT label, glossary verified badge, glossary drift badge, expand/collapse reasoning, copy reasoning trace, copied confirmation, force re-translate button, term status pills, section headings.

### 5. Swift `PlumeReaderUI` View & `MessageDetailView` Mount
- Create `apple/Sources/PlumeReaderUI/Views/TranslationStreamReasoningBarView.swift`:
  - `@MainActor package struct TranslationStreamReasoningBarView: View` receiving `store: AppStore`, `detail: MessageDetail`, `translation: EmailTranslationResult?`, `onForceGlossaryRetranslate: () -> Void`.
  - Reads `TranslationStreamReasoningHub.shared.state(for: detail.summary.id)` and computes `TranslationStreamFidelityEngine.audit(...)` against `TranslationGlossaryStore.shared.entries`.
  - Renders nothing (`EmptyView`) when `!hasReasoning && audit.matchedCount == 0 && !(telemetry?.isReasoningActive ?? false)`.
  - Compact Atelier glass strip (`PlumeGlassCard`, `elevation: .flat`, subtle AI/success/warning accent bar):
    - Top summary row (wraps cleanly via `PlumeFlowLayout` or `HStack` + `Spacer`):
      - Thinking pill (animated spinner while `isReasoningActive`, sparkles/brain icon once done + duration & optional TTFT badge);
      - Glossary Fidelity pill (`Glossary 3/3 Verified` or `Glossary 2/3 · 1 Drift`);
      - Expand/collapse chevron toggle;
      - If `audit.driftedCount > 0` and not currently streaming: compact **"Re-translate"** action button calling `onForceGlossaryRetranslate()`.
    - Expandable detail drawer (collapsible, default collapsed unless actively streaming reasoning):
      - Responses API Reasoning Trace scrollable box (max height ~130pt, `.textSelection(.enabled)`, copy button);
      - Glossary Term Verification chip grid showing each matched term (`source → expected`) with green checkmark or amber drift warning icon.
- Update `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`:
  - Add `func translationReasoningTelemetryBanner(_ detail: MessageDetail) -> some View` instantiating `TranslationStreamReasoningBarView` with `onForceGlossaryRetranslate` calling `store.requestTranslation(for: detail, target: store.activeTranslationTarget, engine: .ai, forceRefresh: true)`.
- Update `apple/Sources/PlumeApp/Views/MessageDetailView.swift`:
  - Mount `translationReasoningTelemetryBanner(detail)` directly beneath `translationErrorBanner` inside `if store.showTranslationBar` (keep change ≤ 6 lines so `MessageDetailView.swift` stays ~757 lines < 800).

## Acceptance Criteria
1. Real Responses API (`deepseek-v4.1-flash` / `/responses`) and `--demo` translations both emit live `translate_reasoning` deltas that render smoothly in the Reader's collapsible reasoning bar without disrupting segment streaming.
2. Glossary fidelity audit accurately reflects matched vs drifted terms from `TranslationGlossaryStore` and supports 1-click force re-translation.
3. All EN and ZH strings are localized symmetrically; dark and light themes follow Atelier tokens (`plumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion`).
4. Every touched or created file stays strictly ≤ 800 lines, `#![forbid(unsafe_code)]` is respected, and zero third-party packages are introduced.
