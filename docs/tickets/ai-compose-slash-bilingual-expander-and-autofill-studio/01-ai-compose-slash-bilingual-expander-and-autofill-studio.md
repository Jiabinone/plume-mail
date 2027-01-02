# Ticket 01: Compose /slash AI Bilingual Snippet Expander & Context Variable Auto-Filler Studio

## Goal
Upgrade `ComposeSlashSnippetBarView` with `/ai <intent>` free-form cross-language expansion, AI context-aware `{{variable}}` auto-filling with Fact Guard verification, and a full Bilingual Snippet Expander & Back-Translation Studio backed by real `PlumeAPIClient` AI RPCs + SQLite caching + `--demo` fixtures.

## Owned Paths (Strictly Bounded)
- Create `apple/Sources/PlumeComposeKit/ComposeSlashAiModels.swift`
- Create `apple/Sources/PlumeComposeKit/ComposeSlashAiEngine.swift`
- Create `apple/Sources/PlumeComposeKit/ComposeSlashAiL10n.swift`
- Edit `apple/Sources/PlumeComposeUI/Views/ComposeSlashSnippetBarView.swift` (minimal hook ≤ 25 lines; keep total ≤ 700 lines)
- Create `apple/Sources/PlumeComposeUI/Views/ComposeSlashSnippetBarView+AiExpander.swift`
- Create `apple/Sources/PlumeComposeUI/Views/ComposeSlashAiDrawerView.swift`
- Create `apple/Sources/PlumeComposeUI/Views/ComposeSlashAiExpanderSheetView.swift`
- Edit `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (ONLY add `store: store,` to `ComposeSlashSnippetBarView(...)` call; keep total ≤ 785 lines!)

## Implementation Checklist
1. **Domain Models (`ComposeSlashAiModels.swift`)**:
   - Define `Codable, Sendable, Equatable` types with explicit `public init`: `ComposeSlashAiTone`, `ComposeSlashAiTargetLanguage`, `ComposeSlashAiInsertMode`, `ComposeSlashAiQuery`, `ComposeSlashVariableSuggestion`, `ComposeSlashAiFactGuard`, `ComposeSlashAiExpansionResult`.
2. **Engine (`ComposeSlashAiEngine.swift`)**:
   - `detectTrailingAiQuery(in:signatureBlock:)`: Detects trailing `/ai` or `/ai <intent>` above signature block cleanly without interfering with regular `/template` queries.
   - `applyAiExpansion(in:query:expandedText:signatureBlock:)`: Replaces the `/ai ...` trigger cleanly while preserving body text above and signature below.
   - `detectRecipientLanguage(recipients:replySubject:replyBody:preferredLanguageHint:)`: Uses `NLLanguageRecognizer`, `EmailTranslationHelper`, sender preference hint, and TLD fallback.
   - `suggestVariablesFromContext(keys:templateContext:subject:draftBody:replyBody:)`: Extracts grounded values for placeholders (`recipient_name`, `company`, `deadline`, `amount`, `invoice_id`, `order_id`, `subject`, etc.) with source excerpts & confidence badges.
   - `verifyFacts(sourceTexts:generatedText:)`: Preserves dates, amounts, currencies, percentages, and IDs.
   - `cacheKey(...)`, `formatForInsertion(...)`, and bilingual `demoExpansionResult(...)` / `demoVariableSuggestions(...)`.
3. **Localization (`ComposeSlashAiL10n.swift`)**:
   - Full EN and `zh-Hans` tables (`compose.slash.ai.*`) with strict key parity.
4. **UI & Host Integration (`PlumeComposeUI` + `ComposeWindowView.swift`)**:
   - In `ComposeWindowView.swift`: add `store: store,` when instantiating `ComposeSlashSnippetBarView`.
   - In `ComposeSlashSnippetBarView.swift`: add `package let store: AppStore?` (default `nil` in `init`), `@State` sheet triggers, adjust visibility of shared properties (`palette`, `reduceMotion`, `variableValues`, `studioFields`, `activeSlashQuery`) to `internal` for `+AiExpander.swift`, mount `ComposeSlashAiDrawerView` when `/ai` is active or placeholders exist, add a compact **"AI Bilingual"** button on snippet/variable panels, and attach `.sheet(isPresented: $showAiExpanderSheet)`.
   - In `ComposeSlashSnippetBarView+AiExpander.swift`: wire context gathering from `store?.composeState` & `store?.selectedDetail`, 1-click AI Variable Auto-Fill, and insertion back into `bodyText` (calling `onBodyCommitted()`).
   - In `ComposeSlashAiDrawerView.swift`: compact Atelier inline strip for `/ai` triggers, quick-intent pills, AI Auto-Fill button, and Studio launch.
   - In `ComposeSlashAiExpanderSheetView.swift`: Atelier studio (`780×560`) with Free-Form `/ai` & Saved Snippet tabs, target language/tone/glossary controls, live `store.client.aiTranslateText` / `aiDraftReply` + native back-translation verification + SQLite cache (`getTranslationCache`/`setTranslationCache`), editable target preview, Fact Guard badge, and **Insert Target / Insert Bilingual / Copy** actions.

## Fast Zero-Compile Mode Rules (MANDATORY)
- **DO NOT** write any unit test files in this non-verification round.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Carefully self-check Swift 6 imports, access control, exact `PlumeAPIClient` & `AppStore` signatures, EN/ZH key parity, and keep every file strictly ≤ 800 lines before committing.
