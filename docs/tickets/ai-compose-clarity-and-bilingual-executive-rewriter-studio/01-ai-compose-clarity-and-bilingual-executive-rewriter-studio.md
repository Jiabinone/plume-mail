# Ticket: Compose Clarity AI Executive Brevity & Bilingual Rewriter Studio (`ai-compose-clarity-and-bilingual-executive-rewriter-studio-01`)

## Objective
Build an end-to-end **Compose Clarity AI Executive Brevity & Cross-Cultural Rewriter Studio** launched from `ComposeClarityPopoverView`, backed by `PlumeComposeKit`, `PlumeComposeUI`, and `PlumeApp`, wired to real Responses API `ai.translate_text` (with structured `tone` and `TranslationGlossaryStore` glossary params) plus SQLite KV cache and rich `--demo` support.

## Owned Paths (Strictly Stay Within)
- `docs/specs/ai-compose-clarity-and-bilingual-executive-rewriter-studio.md`
- `docs/tickets/ai-compose-clarity-and-bilingual-executive-rewriter-studio/01-ai-compose-clarity-and-bilingual-executive-rewriter-studio.md`
- `apple/Sources/PlumeComposeKit/ComposeClarityAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeClarityAiEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeClarityAiL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeClarityPopoverView.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeClarityAiRewriterSheetView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeMarkdownToolbarView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+ClarityAi.swift` (new)

## Implementation Checklist
1. **Core Models & Engine (`PlumeComposeKit`)**:
   - Create `ComposeClarityAiModels.swift` with `public` Sendable/Codable/Equatable types:
     - `ComposeClarityAiPreset`: `.executiveBluf`, `.crossCulturalDiplomacy`, `.plainGlobal`, `.bilingualMirror` (`CaseIterable`, `Identifiable`, SF symbol, tone directive string).
     - `ComposeClarityAiFactGuard`: `preservedCount`, `missingTokens: [String]`, `isClean: Bool`.
     - `ComposeClarityAiRewriteResult`: `preset`, `targetLanguage`, `rewrittenSubject`, `rewrittenBody`, `parallelTranslation: String?`, `backTranslation: String?`, `clarityChanges: [String]`, `jargonNotes: [String]`, `culturalTip: String?`, `factGuard: ComposeClarityAiFactGuard`, `glossaryAppliedCount: Int`, `usedLiveAi: Bool`, `generatedAt: Date`.
     - `ComposeClarityAiCacheEnvelope`: 6-hour (21,600s) TTL Codable wrapper with `isExpired(now:)`.
   - Create `ComposeClarityAiEngine.swift`:
     - `cacheKey(subject:body:preset:targetLanguage:glossaryFingerprint:uiLocale:)` using deterministic FNV-1a hex hash (`clarity_ai_v1:<hash>`).
     - `buildPrompt(subject:body:preset:targetLanguage:report:uiLocale:)` instructing strict JSON output (`rewritten_subject`, `rewritten_body`, `parallel_translation`, `clarity_changes`, `jargon_notes`, `cultural_tip`) while preserving all numeric/currency/date/URL/email tokens and respecting active glossary terms.
     - `parseRewriteResponse(rawText:fallbackSubject:fallbackBody:preset:targetLanguage:glossaryCount:usedLiveAi:)` stripping code fences, parsing JSON (with safe fallback if model emits plain text), and computing `verifyFactGuard(source:rewritten:)`.
     - `verifyFactGuard(source:rewritten:)` checking URLs, email addresses, ISO/slash dates, currency amounts, and multi-digit numbers with word/digit boundary hygiene.
     - `demoRewrite(subject:body:preset:targetLanguage:uiLocale:)` providing idiomatic, realistic executive/diplomatic/plain/bilingual rewrites for `--demo` and offline fallback (including a realistic sample draft when invoked on an empty compose body).
   - Create `ComposeClarityAiL10n.swift` with symmetric `en` and `zh-Hans` dictionaries covering all preset titles/subtitles, KPI delta labels, Fact Guard badges, back-translation strip, actions, and error/empty states.
2. **UI Popover Entry & Rewriter Studio Sheet (`PlumeComposeUI`)**:
   - In `ComposeClarityPopoverView.swift`:
     - Add optional `onOpenAiClarityStudio: (() -> Void)? = nil` to `ComposeClarityPillButton` and `ComposeClarityPopoverView`.
     - Render a clean Atelier CTA button in the popover footer/action area that dismisses the popover and invokes `onOpenAiClarityStudio`. Keep file ≤ 660 lines.
   - In `ComposeMarkdownToolbarView.swift`:
     - Add optional `onOpenAiClarityStudio: (() -> Void)? = nil` parameter (defaulting to `nil` so existing call sites never break) and forward it into `ComposeClarityPillButton`. Keep file ≤ 540 lines.
   - Create `ComposeClarityAiRewriterSheetView.swift` (`package struct`, strictly ≤ 760 lines):
     - Header with title, live/demo badge, active glossary term lock pill, and Close button.
     - Controls bar: 4 `ComposeClarityAiPreset` chips + `TranslationTargetLanguage` picker + Regenerate button (forceRefresh).
     - Before/After Clarity Comparison Strip computing `ComposeClarityEngine.analyze` on original vs rewritten draft (showing grade transition badge, word/CJK % reduction, estimated read-time saved) + Fact Guard verification pill (listing any missing tokens if flagged).
     - Editable Rewritten Subject & Body cards + bulleted Clarity Improvements & Cultural Tip chips.
     - Collapsible/visible Bilingual Parallel Mirror & Back-Translation Verification card with one-click Refresh Back-Translation.
     - Footer actions: `Apply to Draft`, `Insert Bilingual Parallel` (when parallel text exists), `Copy`, and `Undo` (restoring previous subject/body).
3. **App Wiring (`PlumeApp`)**:
   - In `ComposeWindowView.swift` (currently 772 lines — keep strictly ≤ 790 lines!):
     - Add `@State var showClarityAiStudio: Bool = false` and `@State var clarityAiUndoSnapshot: (subject: String, body: String)? = nil`.
     - Pass `onOpenAiClarityStudio: { showClarityAiStudio = true }` to `ComposeMarkdownToolbarView`.
     - Attach `.modifier(ComposeClarityAiSheetModifier(...))` or call `composeClarityAiSheetHost` defined in `ComposeWindowView+ClarityAi.swift`.
   - Create `ComposeWindowView+ClarityAi.swift`:
     - Wires `ComposeClarityAiRewriterSheetView` to `store.composeState`, `TranslationGlossaryStore.shared.rpcGlossaryParams`, `store.client.getTranslationCache` / `setTranslationCache` (strictly skipped when `store.isDemoMode` or `forceRefresh`), `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` for rewrite + optional back-translation pass, and draft Apply / Insert Bilingual / Undo handlers.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Carefully self-check Swift 6 syntax, `public` / `package` / `internal` visibility, explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`, `PlumeComposeUI`), symmetric EN/ZH L10n keys, and ensure every `.swift` file stays strictly **≤ 800 lines**.
- Do not add boilerplate `deferred_notes`.
