# AI Bilingual Deliverability Coach, Spam-Trigger Rewriter & Cross-Language Compliance Studio

## 1. Background & Problem Statement
Plume Mail's Compose toolbar features a real-time local **Deliverability & Spam Radar** (`ComposeDeliverabilityEngine` + `ComposeDeliverabilityPopoverView`) that scores outgoing drafts and flags spam triggers (ALL-CAPS subjects, excessive punctuation, promotional keywords, risky/shortener URLs, link-only bodies). While it offers a deterministic 1-click "Normalize Subject" fix, cross-language users writing cold outreach, vendor escalations, invoice reminders, or executive pitches in a second language still struggle to:
- Understand *why* specific phrasing triggers enterprise spam filters or feels culturally pushy/phishy to native recipients;
- Rewrite both subject and body into natural, spam-safe prose without accidentally altering prices, dates, invoice IDs, or URLs;
- Verify in their native language via back-translation that the softened rewrite preserved their exact ask.

## 2. Product Goals
Extend the Compose Deliverability Radar with an **AI Bilingual Deliverability Coach Studio** powered by Responses API:
1. **Compact AI Coach Entry in `ComposeDeliverabilityPopoverView`**: Add an Atelier-styled **AI Deliverability Coach** strip/button inside the existing popover (and quick preview of projected improvement) without bloating the Compose toolbar.
2. **Bilingual Trigger & Cultural-Tone Diagnosis (`ComposeDeliverabilityAiCoachSheetView`)**: Explain every local `ComposeDeliverabilitySignal` plus cross-cultural phishing/bluntness risks in the user's interface language (`en` / `zh-Hans`), highlighting exact risky phrases and why gateways penalize them.
3. **Spam-Safe Multi-Variant Rewrite Generator**: Generate 3 spam-safe Subject + Body rewrite variants (`Warm & Human`, `Concise Executive`, `Low-Friction Follow-Up`) in either the draft's detected language or any of 7 target languages (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`), preserving user signatures cleanly.
4. **Honest Deterministic Before → After Score Delta**: Run `ComposeDeliverabilityEngine.analyze(subject:body:)` on every AI-generated variant to display the verified real score jump (e.g., `52 Risky → 96 Clean (+44)` and remaining signal count).
5. **Factual Preservation Guard & Mother-Tongue Back-Translation**: Extract all numbers, currencies, dates, URLs, emails, and reference IDs from the original draft and verify every token survived in the selected rewrite; provide 1-click / automatic mother-tongue back-translation (`ai.translate_text`) when the rewrite language differs from the user's UI language.
6. **1-Click Apply Rewrite with Instant Undo**: Apply the chosen variant's subject and body into `store.composeState` (preserving signature via `ComposeSignatureHelper.splitBodyAndSignature`) while keeping a reversible Undo snapshot.

## 3. Architecture & Module Ownership
Pure-Swift models, prompt engineering, tolerant JSON parsing, factual guard, score-delta evaluator, and L10n live in `PlumeComposeKit`; popover extension and 820×600 coach modal live in `PlumeComposeUI`; `PlumeApp` wires minimal state/sheet presentation in `ComposeWindowView.swift` (keeping it strictly ≤ 800 lines) and apply/undo helpers in `ComposeWindowView+EditorAndActions.swift`.

### 3.1 `PlumeComposeKit`
- `ComposeDeliverabilityAiModels.swift`:
  - `DeliverabilityRewriteStyle`: `.warmHuman`, `.conciseExecutive`, `.lowFrictionFollowUp` (`CaseIterable`, `Identifiable`, `Codable`, `Sendable`).
  - `DeliverabilityAiFinding`: `id`, `category`, `severity` (`ComposeDeliverabilitySeverity`), `riskySnippet`, `bilingualExplanation`, `remediationTip`.
  - `DeliverabilityFactCheckItem`: `id`, `token`, `kind` (`amount`, `date`, `url`, `email`, `identifier`, `number`), `preserved: Bool`.
  - `DeliverabilityRewriteVariant`: `id`, `style`, `subject`, `body`, `rationale`, `targetLanguageCode`, `backTranslationSubject`, `backTranslationBody`, `postRewriteReport: ComposeDeliverabilityReport`, `scoreDelta: Int`, `factChecks: [DeliverabilityFactCheckItem]`.
  - `DeliverabilityCoachReport`: `originalReport`, `overallDiagnosis`, `detectedDraftLanguage`, `findings`, `variants`, `sourceMode` (`ai` / `heuristic` / `demo`), `generatedAt`.
  - `DeliverabilityCoachCacheEnvelope`: 12-hour TTL SQLite KV cache wrapper (`deliverability_ai_v1:<lang>:<fp>`).
- `ComposeDeliverabilityAiEngine.swift`:
  - `buildCoachPrompt(subject:editableBody:report:targetLanguage:uiLocale:)` & FNV-1a cache key generator.
  - `parseCoachResponse(_:originalSubject:originalBody:originalReport:targetLanguage:uiLocale:)`: fence-tolerant JSON parser that runs `ComposeDeliverabilityEngine.analyze` on every parsed variant to compute authentic `postRewriteReport` & `scoreDelta`, plus runs `verifyFactPreservation`.
  - `verifyFactPreservation(originalSubject:originalBody:rewrittenSubject:rewrittenBody:)`: pure-Swift regex extractor + normalized matcher for currency amounts, dates, URLs, emails, alphanumeric reference codes, and numbers.
  - `heuristicCoachReport(subject:editableBody:report:targetLanguage:uiLocale:)`: deterministic offline cleanup (normalizing ALL-CAPS, stripping exclamation clusters, softening urgent trigger words, preserving facts & links) for AI-disabled fallback.
  - `demoCoachReport(subject:editableBody:report:targetLanguage:uiLocale:)`: rich bilingual `--demo` showcase report with realistic `Risky -> Clean` score jumps across all 3 rewrite styles + back-translations.
- `ComposeDeliverabilityAiL10n.swift`:
  - 100% symmetric `en` and `zh-Hans` dictionary (`deliverability_ai.*`).

### 3.2 `PlumeComposeUI` & `PlumeApp`
- `ComposeDeliverabilityPopoverView.swift` & `ComposeDeliverabilityPopoverView+AiCoach.swift`:
  - Thread optional `onOpenAiCoach: (() -> Void)? = nil` through `ComposeDeliverabilityPillButton` and `ComposeDeliverabilityPopoverView`.
  - Render a compact **AI Deliverability Coach** CTA card inside the popover (accented in `palette.accentAi` when `report.grade != .clean`, subtle secondary pill when clean) that dismisses/triggers the full Coach Sheet.
- `ComposeDeliverabilityAiCoachSheetView.swift`:
  - 820×600 Plume Atelier sheet:
    - Header with original score pill, Target Language selector (`Auto` + 7 languages), AI source/privacy badge (`Local AI` / `Cloud AI` / `Demo`), and `Analyze & Rewrite` / `Regenerate` button.
    - Top diagnosis strip with collapsible bilingual risk findings (`riskySnippet` → `bilingualExplanation` + `remediationTip`).
    - 3-style variant selector (`Warm & Human` | `Concise Executive` | `Low-Friction Follow-Up`), each showing live verified **Before → After Score Badge** (e.g. `54 → 96 (+42)`).
    - Main preview workspace: editable/copyable Subject & Body card, **Fact Preservation Guard** token pills (green check / amber missing warning), and collapsible **Mother-Tongue Back-Translation** panel (auto-generated or on-demand via `ai.translate_text`).
    - Footer with `Copy Rewrite`, `Apply Subject + Body to Draft`, and `Undo Last AI Rewrite` (when a rewrite was applied).
- `ComposeMarkdownToolbarView.swift`:
  - Pass optional `onOpenDeliverabilityAiCoach: (() -> Void)? = nil` into `ComposeDeliverabilityPillButton`.
- `ComposeWindowView.swift` & `ComposeWindowView+EditorAndActions.swift`:
  - Add minimal state (`@State var showDeliverabilityAiCoach = false`, `@State var deliverabilityRewriteSnapshot: ComposeDeliverabilityRewriteSnapshot? = nil`) and `.sheet(isPresented: $showDeliverabilityAiCoach)` calling a helper in `ComposeWindowView+EditorAndActions.swift` to keep `ComposeWindowView.swift` well under 800 lines.
  - Apply helper preserves signature via `ComposeSignatureHelper.splitBodyAndSignature` and triggers `draftSaved = false; scheduleDraftAutosave()`.

## 4. Privacy, Caching & Demo Isolation
- `--demo` runs completely offline with rich localized demo coaching and never mutates real SQLite cache or `UserDefaults`.
- Live AI uses Responses API (`store.client.aiDraftReply` anchored to reply target / first mailbox message, with `store.client.aiTranslateText` for cross-language back-translation and anchor-free fallback) with 12h SQLite KV cache (`getTranslationCache` / `setTranslationCache`).
- When AI is disabled outside `--demo`, shows deterministic heuristic cleanup variants with live score delta plus an inline **Open AI Settings** button.

## 5. File-Size & Quality Constraints
- Keep `ComposeWindowView.swift` strictly **≤ 785 lines** and every other file strictly **≤ 800 lines** (target ≤ 720 lines).
- Zero third-party Swift packages; Swift 6 strict concurrency; 100% EN/zh-Hans L10n parity.
