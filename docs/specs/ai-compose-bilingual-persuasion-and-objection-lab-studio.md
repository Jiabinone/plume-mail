# Compose AI Cross-Language Persuasion, Reader-Persona Simulator & Objection-Preemption Lab

## Background & Problem
When authoring high-stakes cross-language emails (executive escalations, enterprise sales proposals, procurement/vendor negotiations, project delay notices, or cross-border partnerships), correct grammar and polite wording are not enough. Writers routinely fail because their core ask is buried, their claims lack decision-ready proof, or they miss the **specific objections a recipient in another business culture and role** (e.g., a Japanese enterprise stakeholder, a German procurement buyer, or a busy US VP) will raise upon first glance.

## Goals
1. **Local Deterministic Persuasion & Ask-Clarity Pre-Scan (`PlumeComposeKit`)**:
   - Analyze the editable draft (excluding trailing signature via `ComposeSignatureHelper.splitBodyAndSignature`) with zero latency:
     - **Ask Position Score**: detects whether the concrete request / CTA appears in the opening vs buried at the bottom or missing.
     - **Hedging vs. Bluntness Balance**: flags weak apologetic fillers (`"sorry to bother"`, `"just checking"`, `"随便看看"`) or abrupt imperatives lacking rationale.
     - **Evidence & Specificity Signals**: checks for concrete dates, numbers, owners, and clear next-step options.
     - **Estimated Recipient Skim Time** (seconds) and detected draft language.
2. **Real AI Reader-Persona Simulation & Objection-Preemption Engine (`PlumeClient.aiCompleteText`)**:
   - Let the author choose:
     - **Recipient Persona & Cultural Lens** (5 presets): `busyExecutive` (Busy VP / Exec), `procurementLegal` (Procurement / Legal Reviewer), `eastAsianEnterprise` (Japanese / Korean Enterprise Stakeholder), `dachDirectBuyer` (DACH / European Direct Buyer), `engineeringLead` (Technical / Engineering Lead).
     - **Target Language**: `auto` (match draft/recipient) or explicit target language (`en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`).
   - Invoke `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` with `scenario: "compose"`, `responseFormat: "json"`, and `TranslationGlossaryStore.shared.rpcGlossaryParams` to return:
     - **Simulated First-Impression Verdict**: 0–100 persuasion readiness score, predicted reply likelihood (`high` / `medium` / `low`), and bilingual "Recipient's Inner Monologue" (what the recipient thinks in the first 10 seconds).
     - **Top 3 Predicted Objections**: each with severity (`high` / `medium` / `low`), cultural/role root cause (in user's language), and a **Selectable Preemption Clause** written idiomatically in the target language + native back-translation.
     - **Strengthened Full Draft + Back-Translation Verification**: a complete upgraded target-language email (preserving all facts, dates, amounts, and glossary terms) with a clear native-language back-translation so the writer verifies exact meaning before applying.
3. **One-Click Apply with Signature Preservation & Undo (`PlumeComposeUI` + `ComposeWindowView+EditorAndActions.swift`)**:
   - Mount a sleek compact trigger pill (`ComposePersuasionLabButtonView`) right in the compose body studio header row inside `ComposeWindowView+EditorAndActions.swift` (zero overlap with `ComposeWindowView+Toolbar.swift`!).
   - Allow either **Insert Selected Preemption Clauses** or **Apply Full Strengthened Draft** directly into the compose editor while strictly preserving the user's trailing signature block, with one-click **Undo** back to the exact pre-apply draft snapshot.
   - Include a rich `--demo` interactive preset & simulation fallback so users can experience the full persona simulator even without an API key, while real AI calls execute whenever AI is configured.

## Architecture & Module Boundaries
- **`PlumeComposeKit`** (depends only on `PlumeModels`):
  - `ComposePersuasionLabModels.swift`: `ComposeReaderPersona`, `PersuasionObjectionSeverity`, `ComposePersuasionLocalMetrics`, `PredictedRecipientObjection`, `ComposePersuasionLabReport`, `ComposePersuasionApplyUndoSnapshot`.
  - `ComposePersuasionLabL10n.swift`: 100% symmetric EN & `zh-Hans` string tables.
  - `ComposePersuasionLabEngine.swift`: Local deterministic pre-scanner, AI prompt builder, resilient JSON parser (strips fences / tolerates partial fields), clause assembly helper (`mergeSelectedClauses(into:clauses:)`), and rich persona-specific `--demo` fallback generator.
- **`PlumeComposeUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`):
  - `ComposePersuasionLabButtonView.swift`: Compact Atelier pill button mounted beside `ComposeBulletsArchitectTriggerBarView` inside `ComposeWindowView+EditorAndActions.swift`, presenting the studio sheet with `.plumeThemeScope()`.
  - `ComposePersuasionLabCardsView.swift`: Persona verdict banner, interactive objection cards with toggle-to-include checkboxes and bilingual preemption previews, and side-by-side strengthened draft vs back-translation card.
  - `ComposePersuasionLabStudioSheetView.swift`: Full sheet managing persona/language pickers, local metrics strip, live `aiCompleteText` simulation with task cancellation, selective clause insertion, full draft apply, and one-click undo.
- **`PlumeApp`**:
  - `ComposeWindowView+EditorAndActions.swift`: Minimal (~18-line) integration inside `composeBodyStudio` wiring `ComposePersuasionLabButtonView` plus `applyPersuasionLabBody(_:subject:)` preserving signature via `ComposeSignatureHelper`.

## Non-Goals & Constraints
- Do NOT touch `ComposeWindowView+Toolbar.swift` or `ComposeWindowView.swift`.
- Zero third-party dependencies; Swift 6 strict concurrency (`package` access, `Sendable`).
- Every Swift file strictly ≤ 800 lines.
