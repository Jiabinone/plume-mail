# Triage, Rules, Saved Views, Labels, Focus & Macros Cleanup Hardening Spec

## Goal
Resolve 8 queued AI & workflow cleanup items exclusively within `PlumeTriageKit` and `PlumeTriageUI`, preserving strict ≤ 800-line file budgets, EN/ZH localization parity, and `--demo` SQLite cache isolation.

## Scope & Functional Requirements

### 1. Triage Sprint Reply Fallback Intent Preservation (`[2]`)
- In `TriageSprintSheetView+AiCopilot.swift` and `TriageSprintSheetView.swift`, when the user accepts an AI `.reply` recommendation while `store.settings.ai.enabled` is false (non-demo mode or local fallback), open compose via `store.prepareReply(...)`, seed the draft header/opener with the accepted `suggestedReplyIntent` as a clean editable starter note (when the body does not already contain it), and display a localized toast clarifying that compose opened with the suggested intent because live AI streaming is disabled.

### 2. Mail Rules Copilot Forward Hardening & Settings QA Hygiene (`[7]`, `[8]`)
- In `RulesAuditorAndSimulatorView+AiCopilot.swift`, fix demo-mode cache leakage: never read from or write to `store.client.getTranslationCache` / `setTranslationCache` when `isDemoActive` is true, ensuring strict isolation between `--demo` runs and live AI sessions.
- In `MailRuleAiCopilotDrawerView.swift`, harden responsive layout wrapping (`PlumeFlowLayout` / `fixedSize(horizontal: true, vertical: false)` on header pills, severity badges, and action buttons) so Settings -> Rules with the expanded AI Copilot drawer renders without text clipping or crowding at default settings widths.
- Verify `MailRuleAiCopilotEngine.swift` forward parsing and fallback stability under both live `Responses API` JSON output and `--demo` rulesets.

### 3. Saved View Architect Manual Keyword Cross-Language Synonym Re-Extraction (`[10]`)
- In `SavedViewAiArchitectCardView.swift` and `SavedViewEditorSheet+AiArchitect.swift`, detect when `draft.query` contains a free-text keyword (via `CrossLanguageSearchEngine.extractPrimaryKeyword(from:)`) that differs from the current AI proposal's keyword or has not been expanded yet.
- Expose a compact "Re-extract Cross-Language Synonyms" button that runs local + live AI (`aiTranslateText` when live AI is enabled) cross-language expansion directly on the user's edited keyword, updates `aiProposal.synonymCandidates`, and lets the user toggle/apply OR-group synonyms into `draft.query` cleanly with Undo support.

### 4. Label Auto-Tagger Short-Lived Per-Scope SQLite KV Caching (`[19]`)
- Add `apple/Sources/PlumeTriageKit/LabelAiTaxonomyEngine+AutoTagCache.swift` providing a 15-minute TTL SQLite KV cache envelope (`autoTagCacheKey(scope:labels:messages:targetLanguage:)`, `encodeAutoTagCache`, `decodeAutoTagCache`).
- In `LabelAiAutoTaggerSheetView.swift`, check SQLite KV cache on initial load / scope switch when `!isDemoActive && !forceRefresh`, display a subtle Cached badge when served from cache, write fresh live AI proposals to cache, and bypass cache on explicit Refresh.

### 5. Label Taxonomy Audit Empty-Mailbox `aiTranslateText` Fallback (`[20]`)
- In `LabelManagerStudioSheetView+AiTaxonomy.swift`, inside `runAiTaxonomyAudit`, when `store.settings.ai.enabled` is true and `messages.first?.id` is nil (empty mailbox), call `store.client.aiTranslateText(subject: "Label Taxonomy Audit", body: prompt, targetLanguage: targetLang.aiLanguageCode)` and parse via `LabelAiTaxonomyEngine.parseTaxonomyAuditResponse(...)` before falling back to local heuristic audit.

### 6. Focus Catch-Up Return-to-Desk Live AI Streaming Preview (`[23]`)
- Add `apple/Sources/PlumeTriageUI/Views/FocusCatchUpAiTriageSheetView+Streaming.swift` so live AI Return-to-Desk reply generation streams token-by-token via `store.client.aiDraftReplyStream(...)` with a live preview banner and Stop/Cancel control.
- Once the stream completes, parse the structured JSON reply + back-translation and run Fact Guard as before; if streaming fails with no output, fall back seamlessly to `store.client.aiDraftReply(...)`.

### 7. Quick Macro Multi-Token Parameter Preservation Guard (`[25]`)
- In `QuickMacroAiEngine.swift`, upgrade `verifyPromptParameters(brief:macro:)` to extract ALL distinct numeric hour tokens, ALL distinct numeric day tokens, and ALL distinct requested label names (using all regex matches + ordered deduplication instead of only the first match), returning individual `QuickMacroParamCheck` items verified against `macro.steps`.

## Constraints
- Pure SwiftUI + Foundation; no third-party dependencies.
- Every `.swift` file must remain strictly ≤ 800 lines.
- All new UI labels/tooltips must have matching EN and ZH-Hans entries in their `*L10n.swift` files.
