# AI Semantic PII Redaction Advisor & Safe Bilingual Forward Studio

## 1. Problem & Opportunity
Plume Mail's `MessageRedactionSheetView` currently relies solely on deterministic regex rules in `MessageRedactionEngine` (`PlumeModels`) to mask emails, phone numbers, payment cards, government IDs, OTP codes, IP addresses, and API tokens. While fast and offline, regex cannot catch **semantic confidentiality leaks** that cause real business and compliance incidents when forwarding or sharing emails:
- Internal pricing concessions, margins, contract caps, or unannounced discounts
- Customer / partner / acquisition target names and internal project codenames
- HR / compensation / medical / performance-review details
- Legal admissions, NDA clauses, or liability acknowledgments
- Non-ASCII / foreign-language personal details (addresses, titles, bank descriptions)

Furthermore, redacting raw text in a foreign-language thread leaves `[REDACTED:...]` "Swiss cheese" that is still in the wrong language when forwarding key facts to an external client, legal counsel, or executive team in another language.

## 2. Product Goals
1. **AI Semantic Confidentiality Scanner**: Layer an opt-in, Responses API-backed semantic redaction scan on top of `MessageRedactionEngine` without modifying `PlumeModels`. Detect semantic risk spans with exact substring quotes, category (`commercialPricing`, `clientIdentity`, `internalCodename`, `hrCompensation`, `legalNda`, `foreignPii`), severity (`high`/`medium`/`low`), suggested semantic mask tag (`[REDACTED:PRICING]`, `[REDACTED:CLIENT]`, etc.), and concise explanation in the user's preferred language.
2. **Non-Destructive Hybrid Redaction Merge**: Merge active AI semantic spans with regex `RedactionFinding` spans into a unified live preview, Markdown copy/export, and standard Safe Forward. Regex findings retain precedence on overlapping spans; AI semantic spans render with a distinct AI accent tint (`palette.accentAi` / `palette.accentAiSoft`) so users can clearly tell deterministic masks from AI semantic masks and toggle each AI finding individually or batch-accept High Risk / All.
3. **AI Safe Bilingual Executive Forwarder**: Provide a dedicated "AI Safe Bilingual Forward" studio sheet (`MessageRedactionSafeForwardSheetView`) that converts the already-redacted message into a clean, readable, zero-leak executive handoff in any target language (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), tailored by audience preset (`externalClient`, `legalCompliance`, `executiveBrief`, `partnerHandoff`), preserving `TranslationGlossaryStore` terminology, with:
   - **Zero-Leak Audit Guard**: Locally verifies that zero active redacted literal strings (both regex-masked values and enabled AI semantic spans, length ≥ 3) survived into the generated forward subject or body; flags any leaked token with one-click auto-scrub.
   - **Back-Translation Verification**: Translates the generated target-language forward back into the user's UI language (`store.client.aiTranslateText` or demo fixture) so cross-language users can audit every sentence before injecting into Compose via `openComposeWindow()`.
4. **SQLite Persistence & Zero-Friction Demo**: Cache AI semantic scan results via `translation.cache_get` / `translation.cache_set` (`redact_ai:<messageId>:<contentHash>:<lang>:<glossaryFp>`), and provide realistic EN/ZH `--demo` offline fixtures so the entire workflow shines even when AI is unconfigured in demo mode.

## 3. Architecture & File Layout
All new code stays strictly inside `PlumeReaderKit` and `PlumeReaderUI`, respecting the 800-line file limit and Swift 6 concurrency:

- `apple/Sources/PlumeReaderKit/MessageRedactionAiModels.swift`
  - `SemanticRedactionCategory` (`commercialPricing`, `clientIdentity`, `internalCodename`, `hrCompensation`, `legalNda`, `foreignPii`) with `tagToken`, `systemImage`, localized title.
  - `SemanticRedactionSeverity` (`high`, `medium`, `low`).
  - `SemanticRedactionFinding` (`id`, `target: RedactionTarget`, `category`, `severity`, `quote`, `replacementTag`, `reason`, `utf16Start`, `utf16Length`, `isHeuristicFallback`).
  - `SemanticRedactionReport` (`messageId`, `targetLanguage`, `overallRisk`, `executiveSummary`, `findings: [SemanticRedactionFinding]`, `fromCache`, `isDemo`, `generatedAtTs`).
  - `SafeForwardAudience` (`externalClient`, `legalCompliance`, `executiveBrief`, `partnerHandoff`).
  - `SafeBilingualForwardDraft` (`subject`, `body`, `targetLanguage`, `audience`, `backTranslationSubject`, `backTranslationBody`, `leakedTokens: [String]`, `glossaryAppliedCount`, `isDemo`).
  - `CombinedRedactionSegment` (`id`, `text`, `isRedacted`, `isSemanticAi`, `regexFinding`, `semanticFinding`).
- `apple/Sources/PlumeReaderKit/MessageRedactionAiL10n.swift`
  - Self-contained EN / `zh-Hans` dictionary (`redact_ai.*`) with exact 1:1 key parity.
- `apple/Sources/PlumeReaderKit/MessageRedactionAiEngine.swift`
  - Deterministic cache key builder (FNV-1a 64-bit hash of subject+body + targetLanguage + glossary fingerprint).
  - Prompt builder for semantic scan (structured JSON schema requesting exact verbatim substrings + category + severity + replacementTag + localized reason, instructing preservation of `TranslationGlossaryStore` entries) and tolerant JSON parser (strips markdown code fences, extracts first `{...}` block, locates exact/case-insensitive UTF-16 ranges in subject/body, deduplicates against regex findings).
  - Pure hybrid merge helpers: `buildCombinedPreviewSegments(...)`, `applyCombinedRedaction(...)`, `renderCombinedMarkdown(...)`, `renderCombinedSafeForward(...)`.
  - Safe Bilingual Forward prompt builder, response parser, local zero-leak verifier (`verifyZeroLeakage(subject:body:sensitiveLiterals:)` + `autoScrubLeaks(...)`), and rich EN/ZH `--demo` + local heuristic fallback generators.
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionSheetView.swift`
  - Minimal surgical hooks (target ≤ 765 lines): add AI advisor `@State` properties, header ✨ "AI Semantic Audit" trigger, inline `aiAdvisorCardSlot` above `previewCard`, route `attributedPreview`, `buildRedactedMarkdown`, `performSafeForward` through combined regex + active AI findings, add "AI Bilingual Forward" CTA in footer, and attach `.sheet(isPresented: $showSafeForwardSheet)`.
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionSheetView+AiAdvisor.swift`
  - All AI scan RPC orchestration (`store.client.aiDraftReply` using `detail.summary.id` as anchor + SQLite `getTranslationCache`/`setTranslationCache`), active semantic finding toggle/batch helpers, combined preview `AttributedString` renderer (with distinct `palette.accentAi` / `palette.accentAiSoft` styling for semantic masks), and safe-forward compose injection.
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionAiAdvisorCardView.swift`
  - Compact collapsible Atelier card showing overall risk badge, bilingual summary, "Accept High Risk" / "Accept All" / "Clear AI Masks" batch chips, per-finding toggle rows with category badge, severity dot, quoted span, and localized rationale, plus AI-disabled Settings CTA when outside `--demo`.
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionSafeForwardSheetView.swift`
  - Dedicated 780×580 studio sheet for generating a sanitized bilingual executive forward: target language picker, audience preset chips, optional native-language instructions, live side-by-side Target Language Forward + Back-Translation Verification panes, Zero-Leak Audit Guard badge (with 1-click "Auto-Scrub" if any active secret survived), Copy Markdown, and "Open in Compose" (`store.prepareForward` + `openComposeWindow()`).

## 4. Real AI & Demo Contract
- **Real AI (`store.settings.ai.enabled == true`)**: Calls `store.client.aiDraftReply(messageId: detail.summary.id, instruction: prompt, outputLanguage: ...)` (routed through Plume Daemon Responses API `/responses`) and `store.client.aiTranslateText(subject:body:targetLanguage:)` for back-translation. Respects active `TranslationGlossaryStore.shared.enabledEntries`.
- **Demo Mode (`store.isDemoMode || store.launchDemoMode`)**: When AI is disabled, immediately produces realistic bilingual semantic findings matched against the actual email text (plus contextual demo spans if the email is brief) and realistic bilingual safe-forward + back-translation drafts. When AI is enabled in `--demo`, calls real AI first and falls back cleanly on error.
- **AI Disabled (non-demo)**: Runs a lightweight local semantic heuristic scanner (commercial currency/discount/NDA/confidentiality keyword phrases) and displays an inline "Configure AI" button opening Settings -> AI.
