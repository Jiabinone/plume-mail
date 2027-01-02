# Ticket: cleanup-ai-bilingual-email-playbooks-forward-hardening-01

## Goal
Resolve SEVERE QA #14 cleanup item `[3]` by forward-hardening `ai-bilingual-email-playbooks-and-streaming-chains-studio-01` across `PlumeProductivityKit` and `PlumeProductivityUI`.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeProductivityKit/AiEmailPlaybookDemoStreamer.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiEmailPlaybookL10n.swift` (modify)
- `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybooksStudioSheetView.swift` (modify)
- `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybookStepCardView.swift` (modify)

Do NOT touch `AiEmailPlaybookEngine.swift`, `MessageDetailToolbarClusterViews.swift`, `AiCustomPromptsSettingsCardView.swift`, or any file outside `owned_paths`.

## Implementation Tasks
1. **Create `apple/Sources/PlumeProductivityKit/AiEmailPlaybookDemoStreamer.swift`**:
   - Define `public struct AiPlaybookDemoStepStreamPayload: Sendable` with `reasoningChunks: [String]`, `outputChunks: [String]`, `simulatedTtftMs: Int`, and `glossaryHitCount: Int`.
   - Define `public enum AiEmailPlaybookDemoStreamer: Sendable` with `public static func buildPayload(playbook: AiEmailPlaybook, step: AiEmailPlaybookStep, stepIndex: Int, context: AiPlaybookEmailContext, priorOutputs: [String], localeCode: String, enabledGlossaryCount: Int) -> AiPlaybookDemoStepStreamPayload`.
   - Generate realistic bilingual EN / ZH-Hans reasoning and step outputs grounded in `context` (`senderDisplay`, `subject`, `senderLanguageName`) and incorporating any non-empty `priorOutputs.last` excerpt so Human-in-the-Loop edits visibly propagate into subsequent steps.
   - For `step.isReplyDraftStep == true`, emit a clean reply draft followed by `\n\n---\n` and a brief back-translation note so `AiEmailPlaybookEngine.extractFinalReplyBody(...)` extracts the reply body cleanly for Compose handoff.
   - Chunk reasoning and output strings cleanly (e.g., 14–22 char segments) for smooth streaming. Keep file ~180–240 lines.

2. **Add localized telemetry keys to `apple/Sources/PlumeProductivityKit/AiEmailPlaybookL10n.swift`**:
   - Add symmetric EN and ZH-Hans keys:
     - `"step.telemetry.ttft"`: `"TTFT"` / `"首字"`
     - `"step.telemetry.time"`: `"Time"` / `"耗时"`
     - `"step.telemetry.speed"`: `"Speed"` / `"速率"`
   - Verify 100% EN / ZH-Hans key parity.

3. **Use localized telemetry labels in `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybookStepCardView.swift`**:
   - Replace hardcoded `"TTFT"`, `"Time"`, and `"Speed"` in `telemetryStrip` with `t("step.telemetry.ttft")`, `t("step.telemetry.time")`, and `t("step.telemetry.speed")`.

4. **Fix Compose handoff, stream ownership, and `--demo` fallback in `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybooksStudioSheetView.swift`** (keep ≤ 780 lines):
   - Add `@Environment(\.openWindow) private var openWindow` and `@Environment(\.accessibilityReduceMotion) private var reduceMotion`.
   - Update `isDemoActive` to `store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")`.
   - In `sendFinalResultToCompose()`:
     - When `let detail`: call `store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: replyBody)`, then call `openWindow(id: "compose")` (and `store.onRestoreComposeWindow?()`).
     - When `detail == nil`: after setting `store.composeState`, also call `openWindow(id: "compose")` alongside `store.onRestoreComposeWindow?()`.
   - In `startChain(playbook:startIndex:onlySingleStep:)`:
     - If `isDemoActive && (!store.settings.ai.enabled || !store.isConnected)`, execute the step through a compact `runDemoStep(...)` helper powered by `AiEmailPlaybookDemoStreamer` (streaming `reasoningText`, `isReasoningActive`, `outputText`, `ttftMs`, `elapsedMs`, `charsPerSecond`, `glossaryInjectedCount`, respecting `reduceMotion` and `Task.isCancelled`).
     - In live mode, capture `let ownedStreamId = hub.activeStreamId` immediately after `hub.start(...)` succeeds.
     - If `!started && isDemoActive`, fall back to `runDemoStep(...)` cleanly instead of failing.
     - Poll `while hub.isStreaming && hub.activeStreamId == ownedStreamId && !Task.isCancelled`. If the hub was preempted by a different stream (`ownedStreamId != nil && hub.activeStreamId != ownedStreamId && hub.isStreaming`), mark the step `.canceled` and abort the remaining queued steps cleanly instead of reading another view's stream output.

## Fast Zero-Compile Mode Rules (Mandatory)
- **Do NOT write unit tests** in this round.
- **Do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this non-QA round.
- Carefully verify Swift syntax, `PlumeProductivityKit` imports, `@MainActor` isolation, `Sendable` conformance, EN/ZH key parity, and line counts (every file strictly ≤ 800 lines) before committing.
