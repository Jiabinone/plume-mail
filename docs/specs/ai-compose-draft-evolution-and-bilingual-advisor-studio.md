# 草稿历史 AI 语义演进对比、语气校准与双语定稿合成工作室（Compose Draft Evolution AI Semantic Diff & Bilingual Advisor Studio）

## Background & Problem
`ComposeDraftHistoryPopoverView` tracks auto and manual draft checkpoints in `DraftVersionHistoryStore` and shows a raw word-level inline diff (`DraftDiffEngine`) with restore support. When drafting high-stakes cross-border emails (negotiations, executive updates, incident escalations, client proposals), writers iterate through multiple checkpoints and struggle with:
1. Understanding **semantic and tone shifts** between an earlier draft snapshot and the current draft (raw red/green diffs obscure whether the message became too blunt, too tentative, or shifted cultural register).
2. Catching **accidentally dropped facts or commitments** (e.g., removing a deadline, currency amount, SKU, link, or deliverable guarantee while rewriting a paragraph).
3. Merging the strongest parts of an older checkpoint with the current draft and localizing the finalized version into the recipient's language (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) with Back-Translation verification—without risking losing their current text.

## Goals
1. **Inline AI Evolution Entry & Quick Audit (`ComposeDraftHistoryPopoverView` + `+AiAdvisor.swift`)**:
   - Adds a compact ✨ **AI Evolution & Merge** button in `ComposeDraftHistoryPopoverView`'s header/inspector action strip (keeping `ComposeDraftHistoryPopoverView.swift` ≤ 720 lines by housing orchestration in `ComposeDraftHistoryPopoverView+AiAdvisor.swift`).
   - Launches a dedicated `780×560` **`ComposeDraftAiEvolutionSheetView`** comparing the currently selected `DraftSnapshot` against the live `store.composeState` (`subject` + `body`).
2. **Semantic Evolution Audit & Dropped-Fact Guard (Responses API + SQLite KV Cache)**:
   - Calls Plume's real Responses API (`store.client.aiDraftReply` anchored to `store.composeState.inReplyTo` or latest mailbox message ID, with graceful `store.client.aiTranslateText` fallback if the mailbox has zero anchor messages) using strict JSON output and FNV-1a SQLite KV cache (`draft_evo_ai:<hash>:<uiLocale>`, 24h TTL).
   - Displays:
     - **Bilingual Semantic Change Summary**: explains conceptually what improved, what got softened/hardened, and what risks were introduced.
     - **Tone & Diplomacy Shift Radar**: structured before → after comparison across Directness, Warmth, Formality, and Clarity (`higher` / `steady` / `lower`) with cultural coaching tailored to cross-border email etiquette.
     - **Deterministic Dropped-Fact & Commitment Guard**: extracts numbers, currency amounts, percentages, dates, URLs, emails, and commitment tokens from the older snapshot vs current draft (`DraftEvolutionAiEngine.auditFactDrift(snapshot:currentSubject:currentBody:)`) and surfaces every dropped or altered item as clickable restoration chips.
3. **One-Click AI Best-of-Both Synthesis, Multilingual Localization & Back-Translation Verification**:
   - Users pick a synthesis goal (`restoreDroppedFacts`, `executiveConcise`, `diplomaticSoften`, `mergeBestAndLocalize`) and target language (`TranslationTargetLanguage`: `zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`).
   - Generates a synthesized subject + body preserving all verified facts (with automatic custom glossary term guidance from `TranslationGlossaryStore.shared` when present) and runs automatic **Back-Translation Verification** (`store.client.aiTranslateText` back into the user's UI language) plus deterministic Fact Guard check.
   - **Zero-Loss Reversible Apply**: clicking **Apply to Draft** automatically records a `.beforeRestore` checkpoint of the user's live draft into `historyStore` BEFORE updating `store.composeState.subject` and `store.composeState.body` and invoking `onRestored()`, guaranteeing 1-click undo from the history timeline!
4. **Offline `--demo` & AI-Disabled Graceful Degradation**:
   - In `--demo` mode, generates realistic EN/ZH-Hans (and sample JA/DE/FR/KO/ES) semantic evolution audits, tone shift meters, dropped-fact alerts, and synthesized bilingual drafts with back-translation completely offline.
   - Outside `--demo` when cloud AI is disabled (`!store.settings.ai.enabled`), still runs the full deterministic Dropped-Fact & Commitment Guard + structural change breakdown locally alongside a clear Settings → AI CTA.

## Architecture & Module Boundaries
- **`PlumeComposeKit` (Pure Swift, `public`, `Sendable`)**:
  - `DraftEvolutionAiModels.swift`: `DraftToneAxis`, `DraftToneShiftDirection`, `DraftToneShiftMetric`, `DraftFactDriftKind`, `DraftFactDriftItem`, `DraftSynthesisGoal`, `DraftEvolutionAuditReport`, `DraftEvolutionSynthesisResult`, `DraftEvolutionCacheEnvelope`.
  - `DraftEvolutionAiEngine.swift`: FNV-1a 64-bit stable cache key generator, deterministic `auditFactDrift(oldSubject:oldBody:newSubject:newBody:)` (currencies, numbers, dates, URLs, email addresses, obligation markers), Responses API JSON prompt builders (Semantic Evolution Audit & Best-of-Both Bilingual Synthesis with glossary rules), resilient JSON/fence parser, deterministic local heuristic audit fallback, and rich `--demo` fixtures.
  - `DraftEvolutionAiL10n.swift`: Complete `en` and `zh-Hans` localized strings with 100% key parity.
- **`PlumeComposeUI` (SwiftUI, `package`)**:
  - `ComposeDraftHistoryPopoverView.swift`: Minimal additions (~25–35 lines; currently 658 lines → stays ≤ 700 lines): add `@State` for `showAiEvolutionSheet`, ✨ **AI Evolution** trigger button in the inspector toolbar/header, and `.sheet(isPresented: $showAiEvolutionSheet)` presenting `ComposeDraftAiEvolutionSheetView`.
  - `ComposeDraftHistoryPopoverView+AiAdvisor.swift`: Anchor message resolution helper, SQLite KV cache read/write (`store.client.getTranslationCache` / `setTranslationCache`), live Responses API calls (`aiDraftReply` with `aiTranslateText` fallback), back-translation verification, `--demo` branch, and safe pre-checkpoint Apply handler.
  - `ComposeDraftAiEvolutionSheetView.swift`: Dedicated `780×560` Atelier sheet with two clear workspaces (`Semantic Audit & Drift` and `Bilingual Synthesis & Back-Translation`), Tone Shift badges, Dropped-Fact Guard chips, goal & target-language pickers, editable synthesized subject/body preview, side-by-side back-translation verification, and reversible Apply to Draft CTA.

## Constraints & Redlines
- Zero third-party Swift packages; pure SwiftUI + Foundation.
- Every `.swift` file ≤ 800 lines; strict Swift 6 concurrency (`Sendable`, `@MainActor`).
- Explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`); zero edits to `PlumeApp` required.
- Zero hardcoded API keys or secrets.
- Full EN & ZH-Hans parity, Light/Dark Atelier theme compliance (`@Environment(\.plumePalette)`), and `accessibilityReduceMotion` support via `PlumeMotion`.