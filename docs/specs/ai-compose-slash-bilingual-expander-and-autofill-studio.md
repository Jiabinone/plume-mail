# Spec: Compose /slash AI Bilingual Snippet Expander & Context Variable Auto-Filler Studio

## 1. Problem & Product Value
`ComposeSlashSnippetBarView` already lets users trigger saved snippets by typing `/` and manually fill `{{placeholder}}` fields. However, for cross-language professionals, two major friction points remain every day:
1. **Static single-language snippets**: If a user's saved snippet is in English or Chinese, replying to a Japanese, German, or French counterpart still requires manually translating the expanded snippet and double-checking domain terminology.
2. **Manual `{{variable}}` hunting**: Placeholders like `{{deadline}}`, `{{amount}}`, `{{invoice_id}}`, `{{recipient_name}}`, or `{{deliverable}}` already exist in the compose header or replied-to email, yet the user must switch windows and type them by hand.
3. **No `/ai <shorthand>` native-to-target micro-expander**: Users want to type `/ai 礼貌推迟到周四下午并确认报价$12,500不变` right inline while drafting, instantly expand it into a glossary-locked target-language paragraph with native back-translation verification, and insert it cleanly above the signature block.

## 2. Architecture & Module Boundaries
- **Pure Domain Kit (`PlumeComposeKit`)** — Foundation + `NaturalLanguage` + `PlumeModels` only, zero third-party deps, strict Swift 6 `Sendable`:
  - `ComposeSlashAiModels.swift`:
    - `ComposeSlashAiTone`: `.executive`, `.warm`, `.formal`, `.concise` (mapped to `TranslationTone`).
    - `ComposeSlashAiTargetLanguage`: `.auto`, `.en`, `.zhHans`, `.ja`, `.ko`, `.de`, `.fr`, `.es` (mapped to `TranslationTargetLanguage`).
    - `ComposeSlashAiInsertMode`: `.targetOnly`, `.bilingualStacked` (`Target` + `Native Reference` block).
    - `ComposeSlashAiQuery`: `rawMatchRange`, `intentText`, `isFreeformAiCommand` (detects `/ai` or `/ai <intent>` right before the signature block without breaking normal `/slug` snippet search!).
    - `ComposeSlashVariableSuggestion`: `key`, `suggestedValue`, `sourceExcerpt`, `confidence` (`.high`, `.medium`, `.inferred`), `isFactVerified`.
    - `ComposeSlashAiFactGuard`: `sourceFacts`, `preservedFacts`, `missingFacts`, `isVerified` (protects numbers, currencies, dates, invoice/order IDs, and URLs).
    - `ComposeSlashAiExpansionResult`: `sourceInput`, `targetLanguage`, `tone`, `expandedTargetText`, `backTranslationText`, `variableSuggestions`, `glossaryAppliedCount`, `factGuard`, `usedLiveAi`, `fromCache`, `isDemo`.
  - `ComposeSlashAiEngine.swift`:
    - **Trailing `/ai` Detector (`detectTrailingAiQuery`)**: Cleanly detects `/ai` or `/ai <intent>` at the end of compose text (respecting `signatureBlock` boundary just like `ComposeSnippetEngine.detectTrailingSlashQuery`) and replaces the exact `/ai ...` token on insertion (`applyAiExpansion`).
    - **Recipient Language Auto-Detector (`detectRecipientLanguage`)**: Checks `SenderPreference` language hint (if available), replied-to message snippet/body via `NLLanguageRecognizer` / `EmailTranslationHelper`, and recipient domain TLD hints (`.jp`, `.de`, `.fr`, `.kr`, `.cn`, `.es`).
    - **Context-Aware `{{Variable}}` Extractor (`suggestVariablesFromContext`)**: Deterministically extracts grounded values for common placeholders (`recipient_name`, `sender_name`, `company`, `subject`, `date`, `deadline`, `amount`, `price`, `invoice_id`, `order_id`, `tracking_number`, `topic`) from `ReplyTemplateRenderer.Context`, compose subject/recipients, draft body, and replied-to message body, returning source excerpts and confidence levels.
    - **Fact Guard (`verifyFacts`)**: Compares dates/currencies/numbers/IDs between source prompt + variable values and generated target output.
    - **Insertion Formatter (`formatForInsertion`)**: Formats either `.targetOnly` or `.bilingualStacked` cleanly.
    - **SQLite Cache Key (`cacheKey`)**: `compose_slash_ai:v1:<hash(source+targetLang+tone+glossary)>`.
    - **Rich `--demo` Fixtures (`demoExpansionResult` & `demoVariableSuggestions`)**: Realistic cross-language EN/ZH/JA/DE snippet expansions, variable auto-fill chips with source excerpts, and back-translation verification with zero network calls.
  - `ComposeSlashAiL10n.swift`: Complete EN / `zh-Hans` localization dictionary (`compose.slash.ai.*`), 100% key parity.

- **Compose UI (`PlumeComposeUI`) + 1-Line Prop Pass-Through in `PlumeApp`**:
  - `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`:
    - Pass `store: store` (1 line added -> ~782 lines, well under 800!) into `ComposeSlashSnippetBarView(...)`.
  - `ComposeSlashSnippetBarView.swift` (minimal hook ≤ 24 lines added -> ~696 lines, well under 800):
    - Add optional `package let store: AppStore?` (default `nil` in `init` so existing callers stay 100% source-compatible).
    - Add `@State var showAiExpanderSheet: Bool = false`, `@State var aiExpanderInitialPrompt: String = ""`, `@State var aiExpanderInitialTemplate: ReplyTemplate? = nil`.
    - Extend `hasVisibleStrip` to include `activeAiSlashQuery != nil`.
    - Mount `aiSlashInlineDrawer` (from `+AiExpander.swift`) when `/ai` is typed or inside `variableFillStudioPanel` / `slashSuggestionsPanel` with a compact **"AI Auto-Fill"** button & **"AI Bilingual Expand"** action chip, plus `.sheet(isPresented: $showAiExpanderSheet)`.
  - `ComposeSlashSnippetBarView+AiExpander.swift`:
    - Helper properties (`activeAiSlashQuery`, `replyContextText`, `detectedRecipientLanguage`, `activeGlossaryParams`), 1-click AI Variable Auto-Fill runner (`runAiVariableAutoFill()`), and sheet presentation (`aiExpanderSheet`).
  - `ComposeSlashAiDrawerView.swift`:
    - Sleek inline Atelier command bar shown when user types `/ai ...` or has unresolved `{{placeholders}}`:
      - Displays detected target language pill, quick preset intents (e.g., "Polite Reschedule", "Confirm Quote", "Request Update"), 1-click **"AI Auto-Fill {{Vars}}"** (when placeholders exist), and **"Open Bilingual Expander"** button.
  - `ComposeSlashAiExpanderSheetView.swift`:
    - Atelier studio sheet (`780×560`) with:
      - Source selector: Switch between **Free-Form `/ai` Shorthand** and any **Saved Snippet Template** (with inline `{{variable}}` auto-fill chips & confidence badges).
      - Controls bar: Target language picker (`Auto`, `EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`), Tone picker (`Executive`, `Warm`, `Formal`, `Concise`), Glossary-lock indicator pill, and **Generate / Refresh Live AI** button.
      - Live AI Pipeline:
        - Checks SQLite cache via `store.client.getTranslationCache(key:)`.
        - Calls real `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` (or `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` when replying to a thread message and expanding a free-form `/ai` prompt!) plus automatic native back-translation via `aiTranslateText` when target language differs from UI locale, and caches in SQLite via `setTranslationCache`.
      - Side-by-side Verification Deck: Left card = **Target-Language Output** (editable before insert!), Right card = **Native Back-Translation Verification** + **Fact Guard Pill** (green verified / amber missing token warning).
      - Footer insertion actions: **Insert Target**, **Insert Bilingual Reference**, and **Copy**.

## 3. Hard Redlines & Constraints
- Zero third-party Swift dependencies.
- Keep `ComposeWindowView.swift` ≤ 785 lines and every other `.swift` file ≤ 800 lines.
- Do NOT modify `ComposeQuoteCleanerPopoverView.swift` or any in-flight `ComposeQuoteAi*` files.
- Complete EN / `zh-Hans` key parity in `ComposeSlashAiL10n.swift`.
- Strict Swift 6 concurrency (`Sendable`, `@MainActor`), no fake buttons or hardcoded keys.
