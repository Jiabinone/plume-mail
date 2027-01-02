# Spec: AI Thread Timeline Bilingual Narrative Arc, Inflection Radar & Catch-Up Studio

## 1. Problem & Product Value
When cross-border teams exchange 5–20+ messages across English, Chinese, Japanese, German, or French, `ThreadTimelineView` currently lists raw chronological message cards with heuristic metrics (`ThreadTimelineInsightsEngine`). Users opening a long international thread still must click through every turn manually to answer three critical questions:
1. **How did we get here?** What is the chronological narrative arc from initial proposal to current state?
2. **Where did the thread turn or stall?** Which exact turn introduced a scope change, price concession, blocker, escalation, or multi-day silence?
3. **How do I brief a new stakeholder who speaks another language?** Writing an accurate bilingual catch-up memo to CC a colleague or executive takes 10+ minutes and risks dropping dates/amounts.

This feature differs cleanly from `ThreadBriefSheetView` (static decision/Q&A extraction) and `ThreadCaseFileSheetView` (formal dossier export) by focusing on the **chronological turn-by-turn narrative evolution, inflection-point radar, and latecomer bilingual onboarding handoff** directly anchored in `ThreadTimelineView`.

## 2. Architecture & Module Boundaries
- **Pure Domain Kit (`PlumeReaderKit`)** — Foundation + `NaturalLanguage` + `PlumeModels` only, zero third-party deps, strict Swift 6 `Sendable`:
  - `ThreadTimelineAiArcModels.swift`:
    - `ThreadTurnStance`: `.proposal`, `.counter`, `.approval`, `.blocker`, `.escalation`, `.update`, `.question` (each with SF Symbol, severity/tone token, EN/ZH localized label).
    - `ThreadInflectionKind`: `.scopeShift`, `.pricingOrTerms`, `.deadlineMove`, `.silenceGap`, `.languageSwitch`, `.escalation`.
    - `ThreadArcTargetLanguage`: `.auto`, `.en`, `.zhHans`, `.ja`, `.ko`, `.de`, `.fr`, `.es` (mapped to `TranslationTargetLanguage`).
    - `ThreadArcTurnNode`: `messageId`, `turnIndex`, `senderDisplay`, `senderAddress`, `dateTs`, `gapHoursFromPrevious`, `detectedLanguage`, `stance`, `translatedSummary`, `originalExcerpt`, `isInflectionPoint`, `inflectionNote`.
    - `ThreadArcChapter`: `id`, `title`, `turnRangeLabel`, `summary`, `keyFactAnchor`, `stance`.
    - `ThreadArcInflectionPoint`: `id`, `messageId`, `turnIndex`, `kind`, `headline`, `detail`, `preservedFacts: [String]`.
    - `ThreadArcFactGuardReport`: `preservedTokens`, `missingTokens`, `isVerified` (checks numeric amounts, currencies, ISO/calendar dates, and order/ticket IDs from source turns against generated catch-up text).
    - `ThreadArcCatchUpMemo`: `targetLanguage`, `targetText`, `backTranslationText`, `glossaryAppliedCount`, `factGuard: ThreadArcFactGuardReport`.
    - `ThreadTimelineAiArcReport`: `threadKey`, `generatedAtTs`, `targetLanguage`, `detectedLanguages`, `overallMomentum` (`.progressing`, `.stalled`, `.escalated`, `.resolved`), `headline`, `chapters`, `turnNodes`, `inflections`, `catchUpMemo`, `usedLiveAi`, `fromCache`, `isDemo`, `glossaryAppliedCount`.
  - `ThreadTimelineAiArcEngine.swift`:
    - **Deterministic Local Structural Analyzer (`analyzeLocally`)**: Builds an instant zero-latency baseline from `[MessageSummary]` + hydrated `[String: String]` bodies using `NLLanguageRecognizer` / `EmailTranslationHelper`, response-gap detection (`>= 24h` / `>= 72h` silence), stance keyword heuristics (EN/ZH/JA/DE), language-switch detection, and numeric/date/currency fact extraction.
    - **Live AI Prompt & Structured Parser**:
      - `buildBatchPrompt` / `buildTranslationPayload` / `buildCatchUpInstruction`: Constructs compact grounded context capped per turn so long threads stay within prompt budget while preserving dates, amounts, and sender attributions.
      - `parseStructuredArcResponse` & `mergeLiveSynthesis`: Parses live AI responses from `ai.batch_analyze` + `ai.translate_text` (with active `TranslationGlossaryParam` terms locked!) into `ThreadTimelineAiArcReport` with graceful fallback to local analysis if parsing fails.
    - **Fact Guard (`verifyFactPreservation`)**: Extracts currencies/numbers/dates/IDs from source turns and verifies preservation in translated summaries and the catch-up memo.
    - **SQLite Cache Key (`cacheKey`)**: Deterministic key `thread_timeline_arc:v1:<threadFingerprint>:<targetLang>:<glossaryHash>`.
    - **Markdown Export (`exportBilingualCatchUpMarkdown`)**: Formats either Target-Only or Dual-Language (`Target + Native Verification`) handoff memo ready for clipboard or Compose.
    - **Rich `--demo` Fixtures (`demoReport`)**: Multi-language 5-turn international thread arc (Tokyo supplier `JA` + Frankfurt procurement `DE/EN` + Shanghai PM `ZH`) with chapters, inflection radar (price concession + 52h customs silence + final sign-off), stance badges, and bilingual catch-up memo in both `en` and `zh-Hans`.
  - `ThreadTimelineAiArcL10n.swift`: Complete EN / `zh-Hans` localization dictionary (`thread.arc.*`), 100% key parity.

- **Reader UI (`PlumeReaderUI`)** — SwiftUI + `PlumeAppCore` + `PlumeReaderKit`, zero changes to `PlumeApp`:
  - `ThreadTimelineView.swift` (minimal hook ≤ 14 lines added; keep total well under 800 lines):
    - Adds `@State var showAiArcSheet: Bool = false` and `@State var aiArcAutoRefreshToken: Int = 0`.
    - Mounts compact `aiArcInlineStrip` inside the expanded timeline (right above `expandedTimelineList`) and `.sheet(isPresented: $showAiArcSheet)` via `ThreadTimelineView+AiArc.swift`.
    - Resets `showAiArcSheet = false` inside `onChange(of: threadIdentitySignature)`.
  - `ThreadTimelineView+AiArc.swift`:
    - Bridges `store` (`orderedMessages`, `store.selectedDetail`, `store.effectiveLocaleCode`, `store.isDemoMode || store.launchDemoMode`, `store.openThreadMessage(id:)`, Compose draft handoff) into `ThreadTimelineAiArcDrawerView` and `ThreadTimelineAiArcSheetView`.
  - `ThreadTimelineAiArcDrawerView.swift`:
    - Compact single-row/collapsible Atelier inline strip inside expanded `ThreadTimelineView`:
      - Shows detected language pills (e.g., `EN · JA · ZH`), overall momentum badge (`Progressing` / `Stalled` / `Escalated` / `Resolved`), inflection-point count badge, quick jump pills to the top 1–2 inflection turns, and an **"AI Bilingual Arc"** button opening `ThreadTimelineAiArcSheetView`.
  - `ThreadTimelineAiArcSheetView.swift`:
    - Atelier studio sheet (`840×620`) with 3 clean tabs:
      1. **Narrative Arc & Chapters**: Overall momentum banner, detected languages, glossary-locked count badge, 3–5 chronological chapters with turn-range pills and preserved fact anchors, plus turn-by-turn bilingual micro-cards (target summary + expandable original quote + stance badge + latency gap + 1-click **"Jump to Turn"** button that selects the message in `store`).
      2. **Inflection & Bottleneck Radar**: Focused list of detected turning points (Scope Shift, Terms/Pricing, Deadline Move, Silence Gap, Language Switch, Escalation) with severity pills, preserved-fact chips, and 1-click jump to that turn.
      3. **Latecomer Bilingual Catch-Up Memo**: Target language selector (`EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`), glossary-lock indicator, Fact Guard verification pill, side-by-side **Target Memo** + **Native Back-Translation Verification**, and 1-click actions: **Copy Target**, **Copy Bilingual**, and **Open in Compose (CC Handoff)** (opens Compose via `store.beginNewCompose(...)` or pre-filled draft handoff).
    - **Live AI Pipeline**:
      - Checks SQLite cache via `store.client.getTranslationCache(key:)`.
      - Hydrates sibling message bodies locally via `store.client.readMessage(id:allowRemote:false)` (capped to latest 12 turns for speed).
      - Calls `store.client.aiBatchAnalyze(messageIds:mode:outputLanguage:uiLocale:forceRefresh:)` to synthesize cross-turn arc & stance findings, followed by `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` for glossary-locked bilingual catch-up memo + native back-translation verification, then persists via `store.client.setTranslationCache(key:contentJson:)`.
      - Supports **Refresh Live AI** button, cancellation on dismiss/thread switch, and instant `--demo` mode with zero network errors.

## 3. Hard Redlines & Constraints
- Zero third-party Swift dependencies.
- Every `.swift` file strictly ≤ 800 lines (`ThreadTimelineView.swift` stays ~700 lines).
- Complete EN / `zh-Hans` bilingual key parity in `ThreadTimelineAiArcL10n.swift`.
- No fake buttons, no hardcoded API keys, strict Swift 6 concurrency (`Sendable`, `@MainActor`).
