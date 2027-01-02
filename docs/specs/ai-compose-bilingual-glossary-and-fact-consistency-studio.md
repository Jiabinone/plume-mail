# Compose AI Glossary Compliance, Source-Thread Fact Reconciliation & Bilingual Consistency Studio

## Problem
When composing or replying to cross-language business emails, the most embarrassing and costly pre-send errors are silent consistency failures:
1. **Glossary Violations & Term Drift**: Translating a product name, feature, or contractual term differently across the Subject and Body—or violating the user's locked Translation Glossary (`TranslationGlossaryStore`).
2. **Draft-vs-Original Fact Mismatches**: Accidentally mistyping a price, currency, percentage, deadline date, invoice/PO number, or stakeholder name compared against the incoming email being replied to (`store.selectedDetail`).
3. **Cross-Language Style & Convention Drift**: Mixing US/UK English spelling (`optimize`/`optimise`), mixing Chinese `您`/`你` or Japanese `です・ます`/`だ・である` registers in the same email, or using unexpanded internal acronyms for external recipients.

Existing compose tools check question coverage (`ComposeReplyCoverageAi`), legal over-promises (`ComposeCommitmentGate`), or L1 interference (`ComposeNativeProofreader`), but none reconcile **locked glossary compliance + source-email numerical/entity facts + intra-draft cross-language convention consistency** in one unified pre-send audit loop.

## Goals
1. **Hybrid Deterministic + AI Audit Engine**:
   - **Local Pre-Check Pass**: Immediately scans `store.composeState.subject` & `body` against `TranslationGlossaryStore.shared` entries (detecting unapplied locked targets or inconsistent surface forms), extracts numbers/currencies/dates/IDs from the draft vs `store.selectedDetail` (when replying) to flag silent discrepancies, and detects obvious mixed conventions (e.g., mixed `您`/`你`, mixed US/UK pairs).
   - **Deep AI Audit Pass**: Calls `store.client.aiCompleteText(system:prompt:scenario:"compose",outputLanguage:...,responseFormat:"json",glossary:...)` to verify semantic term alignment, cross-language number/unit equivalences (e.g., `¥100万` vs `1,000,000 JPY`), date/weekday consistency, and register uniformity, producing bilingual explanations and drop-in replacement spans.
2. **Structured Categorized Findings & Selective/Full Fix**:
   - Categories: `glossaryDrift`, `factMismatch`, `conventionDrift`, `acronymClarity`.
   - Each finding displays severity (`high` / `medium` / `low`), target location (`subject` / `body`), `foundSnippet` -> `suggestedReplacement`, optional `sourceEvidence` (from replied-to email or glossary entry), and bilingual rationale.
   - Support **1-Click Apply Finding**, **Apply All Safe Fixes** (to Subject & Body with automatic `onDraftMutated()` callback), **Ignore/Dismiss**, and **1-Click Lock Term to Glossary** (`TranslationGlossaryStore.shared.upsert(...)`) for newly discovered domain terms!
3. **Rich `--demo` & Offline Experience**:
   - When AI is disabled or running in `--demo`, combine real local deterministic checks on the current draft with a realistic cross-language demo audit dataset when the draft is blank or short, so QA and users immediately see the complete workflow.

## Architecture & Module Boundaries
- **`PlumeComposeKit`** (pure Swift, depends only on `PlumeModels`):
  - `ComposeConsistencyAuditModels.swift`: Findings, categories, severities, glossary compliance summary, fact-reconciliation pairs, audit report, and suggested glossary lock candidates.
  - `ComposeConsistencyAuditL10n.swift`: Complete symmetric EN & ZH-Hans localization strings.
  - `ComposeConsistencyAuditEngine.swift`: Local deterministic scanner (glossary drift + number/currency/ID comparison against source message + US/UK & `您`/`你` convention detector), AI JSON prompt builder, tolerant JSON decoder, safe snippet-replacement engine (`applyFinding` / `applyAllFindings`), and deterministic `--demo` report builder.
- **`PlumeComposeUI`** (SwiftUI views using `PlumeAppCore` palette/metrics/motion):
  - `ComposeConsistencyAuditButtonView.swift`: Compact compose footer secondary toolbar button (`checkmark.seal.text.page` / `checklist.checked`) matching sibling buttons (`ComposeCommitmentGateButtonView`, `ComposeNativeProofreaderButtonView`) and presenting `ComposeConsistencyAuditStudioSheetView`.
  - `ComposeConsistencyAuditCardsView.swift`: Health score banner (0–100 consistency score + counts by category), filter pills, individual finding cards with red/green inline diff pill (`found` -> `suggested`), source-email evidence callout, Apply / Dismiss buttons, and Lock-to-Glossary card strip.
  - `ComposeConsistencyAuditStudioSheetView.swift`: Full studio sheet (`minWidth: 760, idealWidth: 860, minHeight: 560, idealHeight: 660`) with Live AI / Local+Demo badge, Re-Audit action, category filter tabs, findings list, Suggested Glossary Lock section, and bottom sticky bar (`Apply All Fixes`, `Copy Audit Summary`, `Close`).
- **`PlumeApp`**:
  - `ComposeWindowView+Toolbar.swift`: Add `ComposeConsistencyAuditButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` in `secondaryActionButtons(tier:)`.

## Non-Goals & Constraints
- No third-party Swift packages.
- Every Swift file strictly ≤ 800 lines.
- Never write real API keys or secrets.
- Never touch `ComposeWindowView+Polish.swift` or `ComposeWindowView+HonorificsAi.swift` (in-flight).
