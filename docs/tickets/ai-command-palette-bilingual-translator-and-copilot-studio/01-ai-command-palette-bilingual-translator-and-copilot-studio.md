# Ticket: Command Palette (`Cmd+K`) Instant Bilingual AI Translator Studio (`ai-command-palette-bilingual-translator-and-copilot-studio-01`)

## Objective
Add a keyboard-first **Instant Bilingual AI Translator & Glossary-Locked Quick Rewrite** mode (`.aiTranslate` scope, `tr:` / `tr->ja` / `翻译:`) right inside `CommandPaletteView` (`Cmd+K`), wired to `store.client.aiTranslateText` with `TranslationGlossaryStore` glossary injection, tone switching, back-translation check, Fact Guard, SQLite KV caching, selected-email quick translate, and 1-click Compose handoff.

## Owned Paths (Strictly Stay Within)
- `docs/specs/ai-command-palette-bilingual-translator-and-copilot-studio.md`
- `docs/tickets/ai-command-palette-bilingual-translator-and-copilot-studio/01-ai-command-palette-bilingual-translator-and-copilot-studio.md`
- `apple/Sources/PlumeTriageKit/CommandPaletteJumpModels.swift`
- `apple/Sources/PlumeTriageKit/CommandPaletteJumpL10n.swift`
- `apple/Sources/PlumeTriageKit/CommandPaletteAiTranslatorModels.swift` (new)
- `apple/Sources/PlumeTriageKit/CommandPaletteAiTranslatorEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/CommandPaletteAiTranslatorL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/CommandPaletteAiTranslatorCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/CommandPaletteView.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+LiveJump.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+AiTranslator.swift` (new)

## Implementation Checklist
1. **Scope Extension & AI Translator Engine (`PlumeTriageKit`)**:
   - In `CommandPaletteJumpModels.swift` (currently 231 lines, keep ≤ 300 lines):
     - Add `case aiTranslate` to `CommandPaletteScope` with `prefix` returning `"tr:"`.
     - In `CommandPaletteParsedQuery.parse(_:)`, detect prefixes `tr:`, `tr `, `tr->` (case-insensitive) and `翻译:`, `翻译：` / `翻译 ` (setting `scope = .aiTranslate` and preserving any `->xx` tag or clean term for the translator parser) while ensuring normal words like `"track"` or `"travel"` stay in `.all`!
     - Update `applyingScope(_:to:)` cleanly for `.aiTranslate`.
   - In `CommandPaletteJumpL10n.swift`: add symmetric EN/ZH keys (`palette.scope.ai_translate`, `palette.empty.ai_translate`).
   - Create `CommandPaletteAiTranslatorModels.swift` (`public`, `Sendable`, `Codable`, `Equatable`):
     - `CommandPaletteAiTone`: `.executive`, `.natural`, `.diplomatic`, `.concise` (with RPC tone directive string & SF symbol).
     - `CommandPaletteAiParsedInput`: `explicitTarget: TranslationTargetLanguage?`, `text: String`.
     - `CommandPaletteAiTranslationResult`: `sourceText`, `detectedSourceLanguage`, `targetLanguage`, `tone`, `translatedText`, `backTranslation: String?`, `matchedGlossaryTerms: [String]`, `missingFactTokens: [String]`, `usedLiveAi: Bool`, `fromCache: Bool`, `generatedAt: Date`.
     - `CommandPaletteAiCacheEnvelope` (24h / 86,400s TTL).
   - Create `CommandPaletteAiTranslatorEngine.swift`:
     - `parseTranslatorInput(_ rawTerm: String) -> CommandPaletteAiParsedInput` supporting `->en`, `->zh`, `->zh-Hans`, `->ja`, `->ko`, `->fr`, `->de`, `->es` (and `ja:`, `en:`, etc.).
     - `detectSourceLanguage(for text: String) -> TranslationTargetLanguage` and `defaultTargetLanguage(forSource:uiLocale:) -> TranslationTargetLanguage`.
     - `matchingGlossaryTerms(in text: String, entries: [TranslationGlossaryEntry]) -> [String]` matching enabled glossary entries case-insensitively.
     - `verifyFactGuard(source:translated:) -> [String]` checking URLs, emails, ISO/slash dates, currency tokens, and multi-digit numbers.
     - `cacheKey(text:targetLanguage:tone:glossaryFingerprint:)` using FNV-1a (`palette_tr_v1:<hash>`).
     - `demoTranslate(text:targetLanguage:tone:matchedGlossary:)` returning crisp, idiomatic demo translations for `--demo` / offline fallback (plus curated demo sample phrases when user clicks a sample chip).
   - Create `CommandPaletteAiTranslatorL10n.swift` with complete symmetric EN / ZH-Hans keys.
2. **Inline Palette Translator Card (`PlumeTriageUI`)**:
   - Create `CommandPaletteAiTranslatorCardView.swift` (`package struct`, strictly ≤ 620 lines):
     - Compact Atelier inline workspace fitting cleanly inside the `CommandPaletteView` floating glass container (`maxHeight` bounded cleanly with `ScrollView` for long snippets).
     - Top bar: 7-language target pill strip + 4 `CommandPaletteAiTone` chips + live/cached/demo status badge.
     - Quick-Start strip when input is empty: 1-click **"Translate Selected Email"** button (when a message is selected, showing its subject preview) + 2 clickable bilingual example chips (`"Tomorrow 10:00 AM contract sign-off ($18,500)"`, `"请确认本周五前完成合规审计"`).
     - Output panel: Translated text with monospaced/clean readability, matched glossary lock badges, Fact Guard pill (green verified or amber missing-token list), optional expandable/inline **Back-Translation Confidence** strip with 1-click "Verify Back-Translation" trigger.
     - Action footer: `Copy Translation` (with animated checkmark feedback), `Copy Bilingual Pair`, `Swap`, and `Send to Compose` button.
3. **Command Palette Wiring (`PlumeApp`)**:
   - In `CommandPaletteView+Items.swift` (currently 732 lines — keep strictly ≤ 745 lines!):
     - Add `case .aiTranslate: return []` in the `switch parsed.scope` block so it remains exhaustive.
   - In `CommandPaletteView+LiveJump.swift` (currently 251 lines — keep strictly ≤ 265 lines!):
     - Add `case .aiTranslate:` in `emptyStateMessage(for:localeCode:)` so it remains exhaustive.
   - In `CommandPaletteView.swift` (currently 497 lines — keep strictly ≤ 565 lines!):
     - Add `@State` properties for translator target language override, tone, active result, loading/error state, back-translation loading, and debounce task (canceling cleanly in `onDisappear`).
     - Add `(.aiTranslate, "palette.scope.ai_translate")` to `scopeChipStrip`.
     - When `parsed.scope == .aiTranslate`, render `commandPaletteAiTranslatorPanel(term: parsed.term, localeCode: localeCode)` instead of the standard empty/results list, and route `onSubmit` to trigger immediate translation (bypassing debounce).
   - Create `CommandPaletteView+AiTranslator.swift`:
     - Wires `CommandPaletteAiTranslatorCardView` to `store.client.aiTranslateText(subject: "", body: text, targetLanguage: target.aiLanguageCode, tone: tone.rpcDirective, glossary: glossaryParams)` (reading `TranslationGlossaryStore.shared`), SQLite KV cache (`getTranslationCache`/`setTranslationCache`, strictly skipped when `isPaletteDemoMode` or `forceRefresh`), back-translation verification call, Selected-Email quick translate (`store.selectedMessageDetail` / `store.selectedMessages.first`), Swap action (replaces query with `tr->prevSource <translatedText>`), Copy / Copy Bilingual, and `Send to Compose` (prefills `store.composeState.body`, closes palette, calls `openWindow(id: "compose")`).

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Carefully self-check Swift 6 syntax, exhaustive switches on `CommandPaletteScope`, `public` / `package` / `internal` visibility, explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`, `PlumeTriageUI`), symmetric EN/ZH L10n keys, and ensure every `.swift` file stays strictly **≤ 800 lines**.
- Do not add boilerplate `deferred_notes`.
