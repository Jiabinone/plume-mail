# Attachment Version Diff AI Semantic Redline & Bilingual Sign-Off Studio

## 1. Problem & Opportunity
`AttachmentVersionDiffSheetView` currently displays raw line-by-line or CSV cell diffs between two attachment versions (e.g., `SOW_v1.pdf` vs `SOW_v2.pdf`, `MSA_Draft_v1.docx` vs `v2.docx`, or pricing sheets). When reviewing cross-border contracts, statements of work, pricing revisions, or technical specs, raw textual diffs force users to manually scan dozens of hunks to spot commercial/legal traps (fee hikes, payment-term extensions, liability cap reductions, slipped deadlines) and then draft a culturally calibrated approval or pushback email in the counterparty's language.

This feature embeds an **AI Semantic Redline Auditor & Bilingual Sign-Off Studio** directly into `AttachmentVersionDiffSheetView`, powered by Plume Mail's Responses API (`/responses`) RPCs and SQLite cache (`translation.cache_get` / `translation.cache_set`), with full offline `--demo` parity.

## 2. Core User Capabilities
1. **AI Semantic Change Impact & Risk Audit (Inline Collapsible Drawer)**:
   - Triggered from a compact Atelier button in `AttachmentVersionDiffSheetView` header (`AI Redline` / `AI 语义红线`).
   - Supports choosing output/briefing language across all 7 `TranslationTargetLanguage` values (`zhHans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), defaulting to the current UI language.
   - Produces a structured `AttachmentDiffAiReport`:
     - Overall Risk Verdict (`low` / `medium` / `high` / `critical`) + executive bilingual headline & 2–4 sentence plain-language summary.
     - **Commercial & Numeric Delta Strip**: Structured list of detected amount/percentage/date/term changes (`label`, `beforeValue`, `afterValue`, `deltaNote`, `impactLevel`), e.g. `$12,000 → $14,800 (+23.3%)`, `Net 30 → Net 60`.
     - **Semantic Clause/Row Changes**: Categorized (`pricing`, `liability`, `deadline`, `scope`, `compliance`, `editorial`) with severity badge, original vs. revised excerpt, bilingual plain-language explanation, recommended action, and an interactive **Jump to Hunk / Row** button that moves `activeHunkCursor` (or switches to CSV table mode) in the parent diff sheet.
     - **SQLite Persistent Cache**: Keyed by `att_vdiff_ai:<olderId>:<newerId>:<targetLang>:<hunkSignature>` via `store.client.getTranslationCache` / `setTranslationCache`, with one-click Refresh to force re-analysis.
2. **Cross-Language Sign-Off & Pushback Reply Studio (Dedicated Sheet)**:
   - Launchable directly from the AI Redline Drawer (`Draft Bilingual Sign-Off` / `生成跨语种签署回复`).
   - Supports 4 negotiation/response intents:
     - `approveAsRevised` (Approve & Proceed)
     - `requestEdits` (Push Back on Selected High-Risk Clauses)
     - `askClarification` (Request Clarification on Ambiguous Changes)
     - `internalEscalation` (Bilingual Executive Brief for Internal Legal/Finance)
   - Allows selecting specific semantic change items to cite, choosing recipient target language (7 `TranslationTargetLanguage` options, auto-detecting counterparty language from the attachment/subject), and picking tone (`formal`, `collaborative`, `firm`, `concise`).
   - Generates:
     - **Target-Language Subject & Body** (ready to send in counterparty's language),
     - **Native-Language Back-Translation** (side-by-side verification so the user knows the exact nuance before sending),
     - **Factual Preservation Guard** (deterministic check verifying all numbers, currency amounts, percentages, dates, and version identifiers present in the selected changes/draft survive accurately with preserved vs. review-needed badges).
   - One-click actions: **Open in Compose** (uses `store.prepareReply` if `newer.messageId` resolves via `store.client.getMessage`, otherwise `store.prepareNewCompose()`, applying `ComposeSignatureHelper.applyInitialSignature` and `store.composeState.suggestedTranslateLanguage`), **Copy Bilingual Redline Markdown**, and **Copy Email Draft**.

## 3. Architecture & File Hygiene
- **Zero Rust / Zero PlumeAppCore changes**:
  - Live AI calls use `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` anchored on `newer.messageId` (or `store.messages.first?.id`) with strict JSON prompt formatting, gracefully falling back to `store.client.aiTranslateText(subject:body:targetLanguage:)` when no message anchor exists or when translating summaries/back-translations.
  - Strictly respects the `PlumeAttachmentsKit` (`PlumeModels`) and `PlumeAttachmentsUI` (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeAttachmentsKit`) dependency graph.
- **File-size redline compliance (`<= 800` lines)**:
  - `AttachmentVersionDiffSheetView.swift` is currently 792 lines. To keep it safely below 800 lines (~730–755 lines), relocate pure styling helpers (`statBadge`, `csvStatusBadge`, `feedbackBanner`, `gutterSymbol`, `gutterColor`, `rowBackground`, `leftCellBackground`, `rightCellBackground`) into `AttachmentVersionDiffSheetView+AiRedline.swift` while adding minimal `@State` hooks, the header AI button, drawer mount, and sign-off `.sheet`.
  - Every new file stays strictly under 750 lines.
- **Offline `--demo` & AI-Disabled Behavior**:
  - In `--demo` mode, `AttachmentDiffAiEngine.demoReport(...)` and `AttachmentDiffAiEngine.demoSignOffDraft(...)` return rich, realistic bilingual redline reports and cross-language sign-off/pushback drafts tailored to the active demo pair (contract SOW/pricing CSV).
  - Outside `--demo` mode when `!store.settings.ai.enabled`, display a clean local heuristic summary + an inline CTA button setting `store.selectedSettingsTab = .ai` so users are never stuck on a dead button.

## 4. Localization & Visual Craft
- Complete EN / ZH-Hans key parity in `AttachmentDiffAiL10n.swift` (zero missing keys, zero hardcoded user-facing strings).
- Native macOS Atelier aesthetic matching `PlumePalette`, `PlumeTypography`, `PlumeMetrics`, adaptive Light/Dark surfaces, reduced-motion transitions (`PlumeMotion.adaptive`), monospaced digits for numeric deltas, and keyboard-accessible controls.
