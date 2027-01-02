# Reader AI Bilingual Decision Matrix & Weighted Trade-Off Studio

## Problem
Cross-language power users and decision-makers frequently receive long foreign-language or multi-party email threads containing competing vendor quotes, technical proposals, partnership tiers, travel itineraries, or hiring/candidate options. Existing reader tools handle HTML tables (`EmailTableExtractor`), past decisions (`ThreadBrief`), or plain-language simplification, but none extract competing proposals scattered across prose/threads into an **interactive weighted bilingual decision matrix** with missing-information gap detection and one-click cross-language decision/clarification replies.

## Goals
1. **Multi-Option Bilingual Extraction**: Automatically extract competing options/proposals from the current email and loaded thread (`store.threadMessages`), producing bilingual titles, concise summaries, source evidence quotes, headline cost/timeline tags, pros/cons, and hidden risk flags.
2. **Structured Criteria & Live Local Weight Re-Scoring**: Score each option across core decision criteria (e.g., Cost/Value, Timeline/Speed, Scope/Capability, Risk/Compliance) with bilingual cell explanations and interactive priority weight sliders (`0–100`) that recompute composite rankings and the recommended winner instantaneously on-device without extra AI calls.
3. **Missing-Info Gap Detector**: Highlight comparison blind spots where an option omitted critical terms (SLA, tax/currency, lock-in period, delivery milestone) so users never pick an incomplete quote.
4. **Cross-Language Decision & Clarification Reply Handoff**: Offer one-click handoff into Compose (`store.prepareReply` + pre-filled subject/body + `onOpenCompose()`) in either the sender's language or parallel bilingual format (`Target + User Language`) to:
   - Announce the selected winning option with rationale and next steps; or
   - Send a concise bulleted clarification request covering all missing matrix cells.
5. **Real AI + Rich `--demo` Fallback**: Use `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` (`scenario: "analysis"`, `responseFormat: "json"`, forwarding `TranslationGlossaryStore.shared` terms) when AI is enabled, with a deterministic, realistic cross-language demo matrix when AI is disabled or in `--demo` mode.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (pure Swift, zero third-party deps, depends only on `PlumeModels`):
  - `ReaderDecisionMatrixModels.swift`: Data models (`DecisionCriterionKey`, `DecisionWeightProfile`, `DecisionOptionCell`, `DecisionOptionItem`, `DecisionMissingGap`, `DecisionReplyPreset`, `ReaderDecisionMatrixReport`, `DecisionRankedOption`).
  - `ReaderDecisionMatrixL10n.swift`: Complete symmetric EN & ZH-Hans localization table (`ReaderDecisionMatrixL10n.string(_:localeCode:)` / `format(_:localeCode:_:)`).
  - `ReaderDecisionMatrixEngine.swift`: Prompt builder, tolerant JSON parser (fence-stripping + partial recovery), deterministic local weighted-score calculator (`rankOptions(report:weights:)`), Compose draft builder (winner announcement & gap clarification in target or bilingual mode), and deterministic `--demo` report generator.
- **`PlumeReaderUI`** (SwiftUI views using `PlumeAppCore` palette/metrics/motion):
  - `ReaderDecisionMatrixButtonView.swift`: Compact Atelier toolbar icon button (`scale.3d`) hosting `.sheet` for `ReaderDecisionMatrixStudioSheetView`.
  - `ReaderDecisionMatrixCardsView.swift`: Reusable subviews for interactive weight sliders bar, ranked option scorecard cards (with winner badge, score bar, pros/cons, source quote disclosure), bilingual comparison matrix grid, and missing-info gap checklist.
  - `ReaderDecisionMatrixStudioSheetView.swift`: Full sheet layout with target language picker, live AI / Demo badge, Refresh button, tabs/sections (Scorecard & Matrix / Missing Gaps / Reply Composer), interactive weight presets (Balanced / Cost-First / Speed-First / Low-Risk), and one-click Open in Compose & Copy Markdown Matrix actions.
- **`PlumeApp`**:
  - `MessageDetailView+Toolbar.swift`: Mount `ReaderDecisionMatrixButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })` in `detailActionSharing(_:)`.

## Non-Goals & Constraints
- No third-party Swift packages.
- Every Swift file strictly ≤ 800 lines.
- Never write real API keys or secrets into source or docs.
- Never touch `MessageDetailView+Translation.swift` or other in-flight files.
