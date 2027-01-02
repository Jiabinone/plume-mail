# Compose Bilingual Reply-Coverage & Question-Answer Auditor Studio

## Problem & Product Value
One of the most frequent and costly errors in cross-language business email is **missing a subtle question, condition, or deliverable request buried inside a long foreign-language email**—or replying with a conflicting date, currency, or figure when drafting across languages (e.g., reading an English/Japanese partner email with 4–6 embedded questions and drafting a reply in Chinese or English).

This feature adds a **Compose Bilingual Reply-Coverage & Question-Answer Auditor Studio** right inside the Compose footer toolbar (`ComposeWindowView+Toolbar.swift`). Before hitting Send, the user gets an instant structured checklist of every question and request from the parent email (shown with Original + User-Language translation), audited live against their current draft—flagging `Covered`, `Partial`, `Missing`, and `Fact Conflict` items, with **one-click AI Bilingual Missing-Answer Insertion** directly into the compose editor.

## Architecture & Module Boundaries
- **`PlumeComposeKit` (`public` APIs, depends only on `PlumeModels`)**:
  - `ComposeReplyCoverageAiModels.swift`:
    - `ReplyCoverageStatus`: `.covered`, `.partial`, `.missing`, `.conflict`, `.deferred` (user-marked intentional deferral).
    - `ReplyParentAskCategory`: `.question`, `.actionRequest`, `.deadlineOrSchedule`, `.pricingOrTerms`, `.confirmation`.
    - `ReplyFactMismatch`: deterministic or AI-detected cross-language mismatch (`kind`: `.date` / `.amount` / `.quantity` / `.identifier`, `parentValue: String`, `draftValue: String`, `explanation: String`).
    - `ReplyCoverageItem`: `id`, `index`, `category`, `status`, `parentOriginalQuote: String`, `parentTranslatedAsk: String`, `draftEvidenceExcerpt: String?`, `gapExplanation: String`, `factMismatches: [ReplyFactMismatch]`, `suggestedAnswerTarget: String?`, `suggestedAnswerBackTranslation: String?`.
    - `ReplyCoverageAuditReport`: `coverageScore: Int` (0–100), `parentLanguage: String`, `draftLanguage: String`, `targetReplyLanguage: TranslationTargetLanguage`, `executiveVerdict: String`, `items: [ReplyCoverageItem]`, `deterministicMismatchCount: Int`, `source: ReplyCoverageSource` (`.ai`, `.localHeuristic`, `.demo`).
    - `ReplyMissingAnswerDraft`: generated bilingual answer block (`targetLanguageText: String`, `backTranslationText: String`, `registerNote: String`, `preservedFacts: [String]`, `coveredItemIds: [String]`).
  - `ComposeReplyCoverageAiL10n.swift`:
    - Full EN (`en`) and Simplified Chinese (`zh-Hans`) localization tables with 100% key parity for toolbar button, coverage badge, popover drawer, full studio sheet, status pills, fact mismatch warnings, deferral notes, and accessibility labels.
  - `ComposeReplyCoverageAiEngine.swift`:
    - `extractParentContext(selectedDetail: MessageDetail?, draftBody: String, draftSubject: String) -> (subject: String, body: String)?`: resolves parent email body from `store.selectedDetail` (when replying/matching thread) or falls back cleanly to quoted `> ` / `On ... wrote:` blocks inside the compose body; strips signature noise cleanly.
    - `localHeuristicAudit(parentBody: String, draftBody: String, targetLanguage: TranslationTargetLanguage, localeCode: String) -> ReplyCoverageAuditReport`: instant offline question-mark / imperative-clause extractor + deterministic numeric/date/currency discrepancy detector (`¥`, `$`, `€`, `%`, ISO/month dates, Net-XX terms) so users get zero-latency baseline checks and deterministic fact safety.
    - `buildAuditPrompt(parentSubject: String, parentBody: String, draftSubject: String, draftBody: String, userLocaleCode: String, targetReplyLanguage: TranslationTargetLanguage, glossary: [TranslationGlossaryItem]) -> (system: String, user: String)`: structured JSON prompt instructing the model to decompose all distinct asks in the parent email, translate each into the user's language, classify coverage against the draft (supporting cross-language matching!), identify contradictions, and draft crisp candidate answers.
    - `buildMissingAnswerPrompt(items: [ReplyCoverageItem], draftBody: String, targetLanguage: TranslationTargetLanguage, register: ComposeCulturalRegister, userLocaleCode: String, glossary: [TranslationGlossaryItem], isDeferral: Bool) -> (system: String, user: String)`: generates a ready-to-insert polite answer (or polite deferral note) matching the draft's tone & cultural register in the recipient's language + faithful back-translation in the user's language.
    - `parseAuditResponse(...) -> ReplyCoverageAuditReport` & `parseMissingAnswerResponse(...) -> ReplyMissingAnswerDraft`: tolerant JSON parsing with markdown-fence stripping + deterministic fact-mismatch merging.
    - `demoAuditReport(...)` & `demoMissingAnswerDraft(...)`: rich cross-language demo audit (4 items: 1 Covered, 1 Partial, 1 Missing, 1 Date/Amount Conflict across EN/JA/ZH) so `--demo` showcases the full interactive workflow without network credentials.
- **`PlumeComposeUI` (`package` views)**:
  - `ComposeReplyCoverageAiButtonView.swift`:
    - Self-contained toolbar capsule/icon button mounted in `ComposeWindowView+Toolbar.swift` (`secondaryActionButtons`). Automatically shows a subtle semantic badge when an audit has missing/conflict items (`Missing N` / `100%`) and opens `ComposeReplyCoverageAiDrawerView` as a crisp popover, with a button to expand into `ComposeReplyCoverageAiStudioSheetView`.
  - `ComposeReplyCoverageAiDrawerView.swift`:
    - Compact popover (`~440px` wide) displaying Coverage Score ring, Parent vs Draft language badges, filter pills (`All` / `Gaps` / `Conflicts`), per-question bilingual cards (Original + User-Language translation + Coverage Status + Gap/Mismatch callout), one-click **"Insert Missing Answer"**, **"Mark Deferred"**, and **"Open Full Auditor Studio"**.
  - `ComposeReplyCoverageAiStudioSheetView.swift`:
    - Full-width 2-pane Studio Sheet (`~920×620`):
      - Left pane: Parent Email Ask Checklist with coverage progress bar, deterministic Fact-Conflict banner, target reply language + cultural register selector, and multi-select checkboxes for missing/partial asks.
      - Right pane: Selected item deep comparison (Parent Original Quote vs User Translation vs Draft Evidence vs Fact Mismatches) + **Bilingual Missing-Answer Generator** showing Target-Language Snippet alongside User-Language Back-Translation, glossary compliance pill, **"Insert into Draft"** (appends cleanly to `store.composeState.body` & fires `onDraftMutated()`), **"Insert Polite Deferral"**, and **"Copy Bilingual"**.
- **`PlumeApp` (minimal hook)**:
  - `ComposeWindowView+Toolbar.swift` (~8 lines): instantiate `ComposeReplyCoverageAiButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `secondaryActionButtons(tier:)`. Does NOT touch `ComposeWindowView.swift`, `ComposeWindowView+Polish.swift`, `ComposeWatermarkPopoverView.swift`, or `ComposeAttachmentBudgetBarView.swift`.

## Real AI & Privacy Contract
- Live mode uses `store.client.aiCompleteText(system:..., prompt:..., scenario: "analysis", outputLanguage:..., responseFormat: "json", glossary: glossaryParams)` for auditing and `scenario: "compose"` for generating bilingual missing-answer insertions, leveraging Responses API (`/responses`), scenario routing, and observability.
- Deterministic local number/date/currency checker always runs alongside AI output so numerical contradictions are caught reliably.
- Zero third-party Swift packages; zero `unsafe` code; zero overlap with in-flight Polish or Watermark compose tickets.
