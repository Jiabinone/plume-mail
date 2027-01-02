# Ticket: AI Triage Sprint Copilot & Bilingual Digest (`ai-triage-sprint-copilot-and-bilingual-digest-01`)

## Objective
Upgrade Plume Mail's Speed-Triage Sprint (`⇧⌘I`) with an **AI Triage Sprint Copilot** delivering real-time + lookahead-prefetched priority scoring (0–100), bilingual subject translation & executive TL;DR, smart label suggestions, single best action recommendations executable with one key (`G`), and an **AI Priority First** queue sort toggle.

## Strict Guardrails
- **Owned paths ONLY** (do NOT edit any file outside `owned_paths`, including Rust files or `MessageListView+Toolbar.swift`).
- **Module boundaries**: `PlumeTriageKit` depends only on `PlumeModels`; `PlumeTriageUI` depends only on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`.
- **Fast dev mode**: Do **NOT** write unit tests and do **NOT** run `cargo test` or `swift test`.
- **Line limits**: Every modified or created `.swift` file MUST remain **≤ 800 lines** (`TriageSprintSheetView.swift` is 578 lines — keep final size ≤ 750 lines; keep `TriageSprintDeckCardView.swift` ≤ 380 lines).
- **Security**: Never hardcode API keys or private endpoints.

## Implementation Plan

### 1. Triage AI Models, Engine, L10n & Queue Reorder (`apple/Sources/PlumeTriageKit/`)
- Create `TriageSprintAiModels.swift`:
  - `TriageSprintUrgencyTier` (`critical`, `actionToday`, `fyi`, `lowNoise`) with localized titles & SF Symbols.
  - `TriageSprintRecommendedAction` (`reply`, `snooze`, `archive`, `star`, `markNeedsReply`, `markRead`) with localized action titles & SF Symbols.
  - `TriageSprintSortMode` (`chronological`, `aiPriority`).
  - `TriageSprintAiAdvice` (Codable, Sendable, Equatable): `messageId`, `priorityScore`, `urgencyTier`, `detectedLanguage`, `translatedSubject`, `bilingualTldr`, `recommendedAction`, `actionRationale`, `suggestedSnoozePreset`, `suggestedReplyIntent`, `suggestedLabels`, `isDemoFallback`.
  - `TriageSprintAiLoadState` (`idle`, `loading`, `ready(TriageSprintAiAdvice)`, `failed(String)`).
- Create `TriageSprintAiEngine.swift`:
  - `cacheKey(messageId:outputLanguage:)` -> `"ai_sprint_triage:\(messageId):\(normalizedLang)"`.
  - `buildTriagePrompt(message:bodyText:existingLabelNames:isVip:outputLanguage:localeCode:)` requesting strict JSON output matching `TriageSprintAiAdvice` fields.
  - `parseAdvice(raw:message:outputLanguage:)` with resilient code-fence stripping, `{...}` extraction, `0...100` clamping, and safe fallback defaults.
  - `heuristicSeedScore(for message:isVip:) -> Int` so AI Priority sorting immediately ranks VIP / needs-reply / urgent unread emails above promotions/newsletters while live AI scores stream in.
  - `demoAdvice(for message:bodyText:existingLabelNames:isVip:outputLanguage:localeCode:)` providing rich bilingual EN/ZH/JA offline demo advice.
- Create `TriageSprintAiL10n.swift`: symmetric EN & `zh-Hans` strings for all Copilot badges, actions, sort toggles, tooltips, and feedback toasts.
- Update `TriageSprintEngine.swift`:
  - Add `public mutating func reorderRemaining(by scores: [String: Int])` on `TriageSprintSession` preserving `queue[0..<currentIndex]` and sorting `queue[currentIndex...]` by `(scores[msg.id] ?? 0, msg.receivedAtTs)` descending.

### 2. Copilot Strip & Card Integration (`apple/Sources/PlumeTriageUI/Views/`)
- Create `TriageSprintAiCopilotStripView.swift`:
  - Clean, compact Atelier glass strip inside the deck card:
    - Shows Priority Score badge (`0–100`) + Urgency tier pill + detected language tag + Refresh button.
    - Shows Bilingual Executive TL;DR + concise action rationale.
    - Shows clickable suggested label chips (matching `availableLabels` with applied checkmark state) and prominent **"Accept AI Advice (G)"** pill button (`PlumePressButtonStyle`) displaying the recommended action label.
    - Shows compact loading state and non-blocking error state with Retry.
- Update `TriageSprintDeckCardView.swift`:
  - Accept `aiCopilotEnabled: Bool`, `aiState: TriageSprintAiLoadState`, `availableLabels: [MailLabel]`, `onAcceptAiAction: (TriageSprintAiAdvice) -> Void`, `onApplySuggestedLabel: (String) -> Void`, `onRefreshAi: () -> Void`.
  - When `aiState` is `.ready(let advice)` and `advice.translatedSubject` is non-empty and distinct from `message.subject`, display a crisp bilingual translated subject subtitle directly under the original subject.
  - Render `TriageSprintAiCopilotStripView` right below the header divider when `aiCopilotEnabled` is true.

### 3. Sprint Sheet Orchestration, Prefetch & One-Key Execution (`apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView.swift`)
- Add compact header controls for **AI Copilot toggle** (default ON when `store.settings.ai.enabled || store.isDemoMode || store.launchDemoMode`) and **Sort Mode pill** (`Chronological` / `AI Priority`).
- Add `aiStatesByMessageId: [String: TriageSprintAiLoadState]` state and async loader `ensureAiAdvice(for message: MessageSummary, forceRefresh: Bool)`:
  1. Checks in-memory state and SQLite cache (`store.client.getTranslationCache(key:)`).
  2. Loads preview body if needed; if `store.settings.ai.enabled`, calls `store.client.aiDraftReply(messageId:instruction:outputLanguage:)`, parses via `TriageSprintAiEngine.parseAdvice`, persists to SQLite via `store.client.setTranslationCache`.
  3. If AI disabled and demo mode active, computes deterministic `TriageSprintAiEngine.demoAdvice`.
  4. Automatically prefetches `session.nextMessage` right after current card resolves.
- When **AI Priority** sort mode is enabled, compute combined score map (AI advice score if ready, else `heuristicSeedScore`) and invoke `session.reorderRemaining(by:)`.
- Wire `G` key in `installKeyMonitor()` and the button callback to `handleAcceptAiRecommendation(_ advice: TriageSprintAiAdvice)`:
  - `.archive` -> `performDeckAction(.archive)`
  - `.markRead` -> `performDeckAction(.markRead)`
  - `.snooze` -> `performSnooze(preset: advice.suggestedSnoozePreset ?? .tomorrowNineAm)`
  - `.star` -> `handleToggleStar()`
  - `.markNeedsReply` -> `store.toggleNeedsReply(current)` + advance/feedback
  - `.reply` -> loads detail, opens Compose window, and triggers `store.startAiDraftReplyStream(detail: detail, instruction: advice.suggestedReplyIntent)` (or `store.prepareReply` fallback if AI disabled in demo)!
- Wire `handleApplySuggestedLabel(_ name: String)`: finds matching `MailLabel` in `store.labels` (case-insensitive) and applies it to the current message via `store.setMessageLabels` (updating feedback toast cleanly).

## Verification (Fast Dev Mode — No Tests)
1. `bash scripts/check-file-lines.sh` (all modified/created files ≤ 800 lines)
2. `swift build --package-path apple --disable-index-store -debug-info-format none`
