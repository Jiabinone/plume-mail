# AI Reader Bilingual Executive Forward & Stakeholder Handoff Studio

## 1. Problem & Opportunity
Cross-border professionals frequently receive dense foreign-language emails (supplier quotes, legal/compliance notices, incident reports, partner updates) that must be forwarded immediately to an executive, finance lead, legal reviewer, or engineering owner who works in a different language. Clicking standard **Forward** dumps raw untranslated text below a divider without context, forcing the forwarder to manually write an executive summary, translate key clauses, call out exact decisions/deadlines, and double-check that numbers and domain terms were not lost.

## 2. Goals & Non-Goals
### Goals
1. **Audience-Aware Bilingual Forward Package Engine (`PlumeReaderKit`)**:
   - Support 4 recipient audience roles (`executive`, `financeLegal`, `engineeringOps`, `externalPartner`), 4 handoff intents (`blufDigest`, `decisionRequest`, `actionAssignment`, `fyiContext`), and 8 target languages (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`, plus auto-recommended opposite of source language).
   - Call `store.api.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary:...)` with active `TranslationGlossaryStore` entries auto-injected and `localOnly` cloud-privacy gating respected.
   - Generate a structured bilingual forward report containing:
     - Localized `suggestedSubject` (with concise action prefix such as `Fwd: [Decision Needed]` / `Fwd: [需拍板]`),
     - `blufHeadline` and 3–5 grounded `executiveTakeaways` in the target language,
     - `decisionOrAsk` (requested decision, suggested owner, deadline/cutoff in target language),
     - `riskCallouts` (severity-badged caveats/open questions),
     - `bilingualExcerpts` (key source quotes paired with target-language translations and rationale tags),
     - `glossaryFootnotes` (preserved domain terms + target equivalents),
     - `factGuard` deterministic verification report confirming currencies, percentages, dates, and IDs extracted from the source email appear accurately in the generated forward brief.
   - Provide rich, realistic deterministic offline/demo synthesis when AI is unavailable or in `--demo` mode so every control, toggle, preview, and Compose handoff works seamlessly out of the box.
2. **Modular Atelier Studio UI (`PlumeReaderUI`)**:
   - Compact toolbar trigger `ReaderBilingualForwardButtonView` (`arrowshape.turn.up.right.circle` / cached indicator dot) mounted in `MessageDetailView+Toolbar.swift` (`detailActionSharing`).
   - Dedicated `ReaderBilingualForwardStudioSheetView` with:
     - Audience Role pills, Handoff Intent selector, Target Language picker, and optional custom forwarder note input (e.g., "Ask CFO if we can approve $18k by Friday"),
     - Live composable preview toggles (`includeBilingualExcerpts`, `includeGlossaryFootnotes`, `appendOriginalMessage`),
     - Grounded cards (`ReaderBilingualForwardCardsView`): BLUF + Decision/Ask banner, Fact & Number Guard badge strip, Bilingual Excerpt comparison cards, Risk & Glossary footnote cards, and live assembled Forward Email preview,
     - One-click **Open in Forward Compose** (`store.prepareForward(detail: detail)` + inject localized subject & assembled body into `store.composeState` + `onOpenCompose()`), plus **Copy Markdown** and **Copy Plain Text** actions,
     - Session-scoped `ReaderBilingualForwardCache` keyed by `(messageId, audience, intent, targetLanguage)` so reopening is instant.
3. **Full EN/ZH Parity & File-Size Hygiene**:
   - Dedicated `ReaderBilingualForwardL10n` with 100% EN/ZH parity.
   - Every new file ≤ 550 lines; `MessageDetailView+Toolbar.swift` grows by ≤ 10 lines (stays well under 800 lines).

### Non-Goals
- Does not replace PII redaction (`MessageRedactionSheetView`) or modify Rust daemon RPCs.
- Does not add third-party Swift packages.

## 3. Architecture & File Layout
- `apple/Sources/PlumeReaderKit/ReaderBilingualForwardModels.swift`: Enums (`ForwardAudienceRole`, `ForwardHandoffIntent`, `ForwardRiskSeverity`), request/report structs (`ReaderBilingualForwardReport`, `ForwardBilingualExcerpt`, `ForwardGlossaryFootnote`, `ForwardFactGuardReport`, `ForwardFactGuardItem`), and `ReaderBilingualForwardCache`.
- `apple/Sources/PlumeReaderKit/ReaderBilingualForwardL10n.swift`: Complete EN & ZH-Hans lookup dictionary and `format(...)` helper.
- `apple/Sources/PlumeReaderKit/ReaderBilingualForwardEngine.swift`: Source language detection, recommended target language resolver, structured JSON prompt builder, robust fenced/raw JSON parser, deterministic fact-number-date-ID extractor & guard verifier, deterministic offline/demo generator, and Markdown/Plain-Text forward composer.
- `apple/Sources/PlumeReaderUI/Views/ReaderBilingualForwardButtonView.swift`: Toolbar icon button with cached dot & sheet presentation.
- `apple/Sources/PlumeReaderUI/Views/ReaderBilingualForwardCardsView.swift`: Modular cards for BLUF/Ask, Fact Guard, Bilingual Excerpts, Risks/Glossary, and assembled preview.
- `apple/Sources/PlumeReaderUI/Views/ReaderBilingualForwardStudioSheetView.swift`: Full sheet coordinator calling `store.api.aiCompleteText`, handling `localOnly` privacy banner, loading/error states, cancellation on dismiss/change, and Compose handoff.
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`: Mount `ReaderBilingualForwardButtonView` inside `detailActionSharing(_:)` (guarded for non-draft messages).
