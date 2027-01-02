# Spec: AI Bilingual Email Playbooks & Streaming Chains Forward Hardening

## Overview
Perform targeted forward fixes and end-to-end UX/reliability hardening on `ai-bilingual-email-playbooks-and-streaming-chains-studio-01` (resolving SEVERE QA #14 follow-up item `[3]`):
1. Fix the Compose handoff bug where clicking "Send to Compose" from an email (`detail != nil`) populated `store.composeState` via `expandQuickReplyToCompose` without actually opening the `"compose"` window.
2. Eliminate stream-ownership races in `AiEmailPlaybooksStudioSheetView.startChain` by binding each step poll loop to the exact `activeStreamId` created by `hub.start(...)`.
3. Add a dedicated, deterministic bilingual `--demo` streaming fallback engine (`AiEmailPlaybookDemoStreamer`) so running any 1–4 step playbook (including Human-in-the-Loop edited intermediate steps!) in `--demo` mode when AI is disabled or offline streams realistic reasoning traces, step outputs, TTFT/throughput telemetry, and glossary hit counts without failing on live RPC.
4. Localize the hardcoded English telemetry labels (`Time`, `Speed`, `TTFT`) in `AiEmailPlaybookStepCardView` with 100% EN / ZH-Hans parity.

## Detailed Design

### 1. Deterministic Bilingual Demo Streamer (`PlumeProductivityKit/AiEmailPlaybookDemoStreamer.swift`)
- New sibling file in `PlumeProductivityKit` (keeps `AiEmailPlaybookEngine.swift` completely untouched and below its line budget).
- Public struct `AiPlaybookDemoStepStreamPayload: Sendable`:
  - `let reasoningChunks: [String]`
  - `let outputChunks: [String]`
  - `let simulatedTtftMs: Int`
  - `let glossaryHitCount: Int`
- Public enum `AiEmailPlaybookDemoStreamer: Sendable`:
  - `public static func buildPayload(playbook: AiEmailPlaybook, step: AiEmailPlaybookStep, stepIndex: Int, context: AiPlaybookEmailContext, priorOutputs: [String], localeCode: String, enabledGlossaryCount: Int) -> AiPlaybookDemoStepStreamPayload`
  - Generates rich, context-aware EN / ZH-Hans output grounded in `context.subject`, `context.senderDisplay`, `context.senderLanguageName`, and `priorOutputs.last` (so Human-in-the-Loop edits to Step 1 visibly flow into Step 2 and Step 3!).
  - When `step.isReplyDraftStep` is true, produces a ready-to-send reply body plus `---` back-translation divider so `AiEmailPlaybookEngine.extractFinalReplyBody(...)` immediately enables the "Send to Compose" button.
  - Splits reasoning and answer text into crisp streaming chunks suitable for progressive UI updates (with zero sleep delay when `reduceMotion` is enabled).

### 2. Compose Window Handoff, Stream Ownership & Demo Fallback (`PlumeProductivityUI/Views/AiEmailPlaybooksStudioSheetView.swift`)
- Keep file strictly ≤ 780 lines (currently 697 lines).
- Add `@Environment(\.openWindow) private var openWindow` and `@Environment(\.accessibilityReduceMotion) private var reduceMotion`.
- **Fix `sendFinalResultToCompose()`**:
  - When `let detail`: call `store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: replyBody)`, then call `openWindow(id: "compose")` (and `store.onRestoreComposeWindow?()` if registered) before dismissing.
  - When `detail == nil`: after preparing `store.composeState`, call `openWindow(id: "compose")` in addition to `store.onRestoreComposeWindow?()` so Settings-launched Playbooks also reliably surface the Compose window.
- **Fix stream ownership in `startChain(...)`**:
  - Define `let shouldRunLocalDemo = isDemoActive && (!store.settings.ai.enabled || !store.isConnected)`.
  - For live mode: after `hub.start(...)` returns `true`, capture `let ownedStreamId = hub.activeStreamId`. Poll `while hub.isStreaming && hub.activeStreamId == ownedStreamId && !Task.isCancelled`. If `hub.activeStreamId != ownedStreamId && hub.isStreaming`, treat the step as `.canceled` instead of copying another feature's stream!
  - If `!started && isDemoActive`, gracefully fall back to `runDemoStep(...)` rather than failing the chain in demo mode.
  - Implement compact helper `private func runDemoStep(...) async -> Bool` that streams `AiEmailPlaybookDemoStreamer.buildPayload(...)` into `stepStates[step.id]` with live `isReasoningActive`, `ttftMs`, `elapsedMs`, `charsPerSecond`, `glossaryInjectedCount`, and instant `Task.isCancelled` cancellation.
- **Ensure `isDemoActive` checks CLI flag consistently**:
  - `private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }`.

### 3. Localized Telemetry Chips (`PlumeProductivityKit/AiEmailPlaybookL10n.swift` & `PlumeProductivityUI/Views/AiEmailPlaybookStepCardView.swift`)
- Add 3 symmetric EN / ZH-Hans keys to `AiEmailPlaybookL10n.swift`:
  - `"step.telemetry.ttft"` (`"TTFT"` / `"首字"`)
  - `"step.telemetry.time"` (`"Time"` / `"耗时"`)
  - `"step.telemetry.speed"` (`"Speed"` / `"速率"`)
- Replace hardcoded `"TTFT"`, `"Time"`, and `"Speed"` in `AiEmailPlaybookStepCardView.telemetryStrip` with `t("step.telemetry.ttft")`, `t("step.telemetry.time")`, and `t("step.telemetry.speed")`.

## Constraints
- Zero third-party Swift dependencies; keep every file ≤ 800 lines.
- Do NOT touch `MessageDetailToolbarClusterViews.swift` or `AiCustomPromptsSettingsCardView.swift`.
