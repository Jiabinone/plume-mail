# AI Triage Sprint Copilot: Real-Time Priority Scoring, Bilingual TL;DR & One-Key Smart Actions

## 1. Problem & Goal
Plume Mail's Speed-Triage Sprint (`⇧⌘I`, `TriageSprintSheetView`) offers a fast keyboard-driven Inbox Zero deck, but currently shows raw untranslated email content with zero AI prioritization, zero cross-language digest, and no action recommendation. When users triage an inbox mixed with English, Japanese, German, and Chinese threads, they must stop and decode every card manually.

This feature transforms the Speed-Triage Deck into an **AI Triage Sprint Copilot** powered by the Responses API (`store.client.aiDraftReply`) and SQLite persistence (`translation.cache_get`/`set`):
1. **Real-Time Per-Card AI Intelligence + Lookahead Prefetch**: analyzes the current card AND silently prefetches the next card so advancing cards feels instantaneous.
2. **Bilingual Subject Translation + Executive TL;DR**: automatically detects foreign-language emails and renders a crisp translated subject subtitle + 1–2 sentence executive TL;DR in the user's preferred language.
3. **Priority Score (0–100) + Recommended Single Best Action + Smart Labels**: computes urgency tier (`critical`, `actionToday`, `fyi`, `lowNoise`), suggests one concrete best action (`reply`, `snooze`, `archive`, `star`, `markNeedsReply`, `markRead`) with a concise rationale, and proposes 1–2 smart label chips matching existing Plume labels (1-click apply).
4. **One-Key Execution (`G`) & AI Priority Queue Sorting**: press `G` (or click "Accept AI Advice") to immediately execute the recommended action (including opening Compose pre-seeded with AI cross-language reply intent for `reply`), and toggle **AI Priority First** sorting to bubble critical emails to the front of the remaining queue.

## 2. Architecture & Implementation Details

### 2.1 Triage AI Domain (`PlumeTriageKit`)
- `TriageSprintAiModels.swift`:
  - `TriageSprintUrgencyTier`: `critical`, `actionToday`, `fyi`, `lowNoise`.
  - `TriageSprintRecommendedAction`: `reply`, `snooze`, `archive`, `star`, `markNeedsReply`, `markRead`.
  - `TriageSprintSortMode`: `chronological`, `aiPriority`.
  - `TriageSprintAiAdvice` (Codable, Sendable, Equatable): `messageId`, `priorityScore: Int` (0..100), `urgencyTier`, `detectedLanguage: String`, `translatedSubject: String?`, `bilingualTldr: String`, `recommendedAction`, `actionRationale: String`, `suggestedSnoozePreset: TriageSprintSnoozePreset?`, `suggestedReplyIntent: String?`, `suggestedLabels: [String]`, `isDemoFallback: Bool`.
  - `TriageSprintAiLoadState`: `idle`, `loading`, `ready(TriageSprintAiAdvice)`, `failed(String)`.
- `TriageSprintAiEngine.swift`:
  - `cacheKey(messageId:outputLanguage:)` -> `"ai_sprint_triage:\(messageId):\(normalizedLang)"`.
  - `buildTriagePrompt(message:bodyText:existingLabelNames:isVip:outputLanguage:localeCode:)`: strict JSON prompt instructing Responses API to score priority 0–100, translate subject if foreign, produce concise TL;DR in output language, choose the best action + brief rationale, and pick up to 2 matching labels from `existingLabelNames` (or concise new tags).
  - `parseAdvice(raw:message:outputLanguage:)`: resilient JSON extractor (code-fence stripping + outermost `{...}` parsing + score clamping `0...100` + safe defaults).
  - `heuristicSeedScore(for message:isVip:)`: instant local baseline score (VIP boost, `needsReply` boost, unread/recency, promotions/newsletter downgrade) used before remote AI finishes so AI Priority Sort works immediately and refines dynamically as AI scores arrive.
  - `demoAdvice(for message:bodyText:existingLabelNames:isVip:outputLanguage:localeCode:)`: deterministic, high-signal `--demo` offline advice generator (including foreign subject translations for EN/JA/ZH demo messages) so `--demo` sprints are immediately impressive offline.
- `TriageSprintAiL10n.swift`: full symmetric EN / `zh-Hans` strings.
- `TriageSprintEngine.swift`: add `public mutating func reorderRemaining(by scores: [String: Int])` on `TriageSprintSession` so already-processed cards before `currentIndex` remain untouched while remaining cards from `currentIndex` onward re-sort by score descending (tie-breaking by `receivedAtTs` descending).

### 2.2 Native SwiftUI Copilot UI (`PlumeTriageUI`)
- `TriageSprintAiCopilotStripView.swift`:
  - Compact Atelier glass strip rendered inside `TriageSprintDeckCardView` above the scrollable body:
    - Top row: Priority score pill (`92` with semantic color tint), Urgency badge, detected language badge, Refresh icon button.
    - Body: Bilingual executive TL;DR (2–3 lines max) + concise AI rationale.
    - Action & labels row: 1-click suggested label pills (matched against `store.labels` for instant apply, showing checkmark when applied) + prominent **"Accept AI Action (G)"** pill button showing the exact recommended action (e.g., `"Reply Now"`, `"Snooze · Tomorrow 9:00"`, `"Archive"`, `"Star"`).
    - Graceful loading shimmer/spinner and non-blocking error banner with Retry.
- `TriageSprintDeckCardView.swift`:
  - Add optional `aiState: TriageSprintAiLoadState`, `appliedLabelIds`, `availableLabels`, `onAcceptAiAction`, `onApplySuggestedLabel`, `onRefreshAi` parameters (with sensible defaults so call sites stay clean).
  - Render translated subject line directly beneath original subject when `advice.translatedSubject` differs from `message.subject`.
  - Embed `TriageSprintAiCopilotStripView` between the header divider and `scrollableBody`.
- `TriageSprintSheetView.swift`:
  - Add header controls: compact AI Copilot ON/OFF pill toggle (defaults ON when AI is enabled or in `--demo` mode) and Sort Mode toggle (`Chronological` / `AI Priority`).
  - Maintain `aiStatesByMessageId: [String: TriageSprintAiLoadState]` and `aiPrefetchTasks`.
  - On current card change (`.task(id: session.currentMessage?.id)`), analyze current card and silently prefetch `session.nextMessage` (hitting SQLite cache first, then `store.client.aiDraftReply`, or demo engine in `--demo`).
  - Wire keyboard shortcut `G` in `installKeyMonitor()` to trigger `handleAcceptAiRecommendation()` (executes `archive`, `markRead`, `snooze` with suggested preset, `star`, `markNeedsReply` via `store.toggleNeedsReply`, or opens Compose with AI reply draft via `store.startAiDraftReplyStream(detail:instruction:)` for `reply`!).
  - Wire 1-click suggested label chip application via `store.setMessageLabels(...)` (matching existing label by case-insensitive name, or creating/applying smoothly).

## 3. Redlines & Constraints
- Zero third-party Swift packages; all modified and created files strictly ≤ 800 lines (`TriageSprintSheetView.swift` is 578 lines — keep total lines ≤ 740).
- Fast development mode: do NOT write or run unit tests; validate with `check-file-lines.sh` and fast Swift compilation.
