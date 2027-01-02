# Ticket: Sent Reply Radar AI Ghosting Risk Auditor & Bilingual Re-Engagement Studio (`ai-sent-reply-radar-bilingual-strategist-studio-01`)

## Objective
Implement the Sent Reply Radar AI Ghosting Risk Auditor & Bilingual Re-Engagement Studio across `PlumeTriageKit`, `PlumeTriageUI`, and `PlumeApp` (`SentReplyRadarBarView`), bringing live AI unanswered-thread diagnosis and 3-angle cross-language follow-up drafting with back-translation verification to `--view sent`.

## Fast Zero-Compile Mode Notice (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Focus on producing clean, idiomatic, Swift 6 concurrency-safe (`Sendable`, `@MainActor`), directly compilable production code with ≤ 800 lines per file, complete EN/ZH localization parity, and rich `--demo` data.

## Owned Paths (Strict — Do Not Touch Files Outside This List)
1. `apple/Sources/PlumeTriageKit/SentReplyAiStrategistModels.swift` (new)
2. `apple/Sources/PlumeTriageKit/SentReplyAiStrategistL10n.swift` (new)
3. `apple/Sources/PlumeTriageKit/SentReplyAiStrategistEngine.swift` (new)
4. `apple/Sources/PlumeTriageUI/Views/SentReplyAiStrategistDrawerView.swift` (new)
5. `apple/Sources/PlumeTriageUI/Views/SentReplyAiNudgeSheetView.swift` (new)
6. `apple/Sources/PlumeApp/Views/SentReplyRadarBarView.swift` (minimal hook ≤ 25 lines)
7. `apple/Sources/PlumeApp/Views/SentReplyRadarBarView+AiStrategist.swift` (new)
8. `docs/specs/ai-sent-reply-radar-bilingual-strategist-studio.md`
9. `docs/tickets/ai-sent-reply-radar-bilingual-strategist-studio/01-ai-sent-reply-radar-bilingual-strategist-studio.md`

## Implementation Checklist

### 1. `PlumeTriageKit` (depends ONLY on `PlumeModels` & Foundation/`NaturalLanguage`)
- **`SentReplyAiStrategistModels.swift`**:
  - Define `SentGhostingRiskLevel` (`low`, `medium`, `high`, `critical`), `SentStallCause` (`buriedCta`, `decisionBottleneck`, `languageFriction`, `timingSlip`, `missingContext`, `stakeholderAlignment`), `SentFollowUpAngle` (`gentleValueAdd`, `executiveYesNo`, `gracefulCloseLoop`), `SentReplyToneOption` (`formal`, `natural`, `concise`), `SentStructuralSignal`, `SentReplyRiskAssessment`, `SentReplyPortfolioReport`, `SentFactGuardReport`, `SentBilingualNudgeResult`, and `SentReplyAiCacheEnvelope`.
  - All public types must conform to `Sendable` (and `Codable`, `Equatable`, `Identifiable` where appropriate).
- **`SentReplyAiStrategistL10n.swift`**:
  - Implement `SentReplyAiStrategistL10n.string(_:localeCode:)` and `format(_:localeCode:_:)` with 100% EN & ZH-Hans parity for all badges, risk tiers, stall causes, 3 angles, etiquette notes, Fact Guard notices, buttons, and empty/error states.
- **`SentReplyAiStrategistEngine.swift`**:
  - `analyzePortfolioLocally(messages:threadCounts:now:preferredLanguageResolver:localeCode:)` — filters unanswered sent messages (`SentReplyRadarEngine.classify` != `.replied`), detects recipient language via `NLLanguageRecognizer` + `preferredLanguageResolver`, scores wait-hours & structural stall signals (missing question/CTA, >3 questions, weekend send, overdue ≥ 48h / ≥ 120h), and produces an instant deterministic baseline `SentReplyPortfolioReport`.
  - `buildNudgePrompt(message:bodyText:angle:tone:targetLanguage:glossary:uiLocale:)` — constructs structured instruction for live `ai.draft_reply` / `ai.translate_text` using Responses API-friendly clear output format.
  - `verifyFactGuard(sourceText:generatedText:glossary:)` — extracts numbers, currency figures, dates, IDs/tickets, percentages, and active glossary terms from the original sent message and flags any missing or altered tokens.
  - `cacheKey(...)`, `encodeCache(...)`, `decodeCache(...)` using FNV-1a 64-bit hash and 6-hour TTL (`sent_reply_ai_v1:<hex>`), refusing to cache demo or fallback outputs.
  - `demoPortfolioReport(localeCode:)` & `demoNudgeResult(for:angle:targetLanguage:localeCode:)` providing realistic EN / ZH / JA stalled sent-email showcases.
  - `exportMarkdown(report:nudge:localeCode:)` for one-click bilingual briefing copy.

### 2. `PlumeTriageUI` (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`)
- **`SentReplyAiStrategistDrawerView.swift`** (`package struct`):
  - Compact Atelier glass card strip mounted inside `SentReplyRadarBarView` when expanded: shows unanswered ghosting-risk summary pills (`High/Critical` count, detected languages, top stalled message with root cause & bilingual hint), Refresh Live AI button, and **"Open Bilingual Nudge Studio"** CTA button.
  - Supports instant local baseline display + live AI upgrade via `store.client.aiBatchAnalyze(...)` (up to 12 unanswered sent IDs, mode `"triage"`, output language = UI locale) with SQLite cache lookup/store and graceful fallback.
- **`SentReplyAiNudgeSheetView.swift`** (`package struct`, ~760x600 Atelier sheet):
  - Left/top message selector across unanswered sent messages (pre-selecting `initialMessage` or oldest overdue).
  - Risk & Stall Diagnosis card (Ghosting Risk pill, wait duration, stall cause, structural signals, detected recipient language).
  - Controls bar: 3-Angle segmented pills (`Gentle Value-Add` / `Executive Yes-No` / `Graceful Close-Loop`), Target Language picker (`TranslationTargetLanguage` + Auto-Match Recipient), Tone picker, Active Glossary count badge (reads `TranslationGlossaryStore.shared.entries`).
  - Live AI execution:
    - Hydrates full sent body via `try? await store.client.getMessage(id:)` (falling back to snippet / `--demo` fixture).
    - Calls `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` to generate the angle-specific target-language follow-up, then calls `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` when needed for glossary-locked target translation and **Back-Translation into UI language**.
    - Runs `SentReplyAiStrategistEngine.verifyFactGuard` and renders Fact Guard status pill + Cultural Etiquette coaching banner.
  - Side-by-side **Target-Language Draft** & **Back-Translation Verification** cards with one-click **Open in Compose** (invokes `onOpenDraft(SentNudgeDraft)`), **Copy Bilingual Nudge**, and **Track +3 Days**.

### 3. `PlumeApp` Minimal Wiring
- **`SentReplyRadarBarView.swift`** (currently 570 lines — keep total ≤ 600 lines):
  - Add optional defaulted parameters: `var allSentMessages: [MessageSummary] = []`, `var store: AppStore? = nil`, `var preferredLanguageResolver: ((String) -> String?)? = nil`, `var onOpenAiNudgeDraft: ((SentNudgeDraft) -> Void)? = nil`, plus `@State var showAiStrategistDrawer: Bool = false` and `@State var showAiNudgeSheet: Bool = false` and `@State var aiNudgeFocusMessage: MessageSummary? = nil` (internal access so extension can use them).
  - Mount `aiStrategistTriggerButton` in `actionAndSortRow`, `aiStrategistDrawerSection` below `actionAndSortRow`, and `.sheet(isPresented: $showAiNudgeSheet)` in `body`.
  - In `MessageListView.sentReplyRadarBar`, pass `allSentMessages: store.messages`, `store: store`, `preferredLanguageResolver` (bridging `SenderLanguageProfileStore` from `PlumeProductivityKit` — note: import `PlumeProductivityKit` in `SentReplyRadarBarView+AiStrategist.swift`), and `onOpenAiNudgeDraft` (opens Compose pre-filled with signature and `inReplyTo`).
- **`SentReplyRadarBarView+AiStrategist.swift`**:
  - Implements `aiStrategistTriggerButton`, `aiStrategistDrawerSection`, `aiNudgeSheetContent`, and the `openSentAiNudgeDraft(_:)` helper on `MessageListView`.
  - Note: Do NOT import `PlumeProductivityKit` inside `PlumeTriageKit` or `PlumeTriageUI` (not in their SwiftPM dependencies); resolve sender language hints in `PlumeApp` and pass via closure!

## Verification Criteria (Verified in Next Batch QA Round)
- Clean Swift 6 compilation with zero warnings and zero third-party packages.
- All files strictly ≤ 800 lines.
- Full EN & ZH-Hans localization parity.
- In `--demo --view sent`, AI Strategist pill, inline Ghosting Risk drawer, and 3-angle Bilingual Re-Engagement sheet work seamlessly with zero stub buttons; in live mode, invokes real daemon AI RPCs with Responses API & SQLite KV cache.
