# Spec: AI Multilingual Mail Merge Localization & Cultural Verification Studio

## 1. Problem & Opportunity
`ComposeMailMergeSheetView` lets cross-border founders, account managers, and operations teams send personalized batch emails from CSV/TSV tables or Contacts with `{{placeholder}}` variables, pacing, and outbox recovery. However, international recipient lists routinely span multiple languages (English, Simplified Chinese, Japanese, Korean, German, French, Spanish), and today Mail Merge can only dispatch a single monolingual template to every recipient. Manually translating templates outside the app risks breaking `{{variable}}` syntax, introducing tone mismatches across cultures, or omitting critical dates/prices/terms.

This feature adds an **AI Multilingual Localization & Verification Studio** directly into `ComposeMailMergeSheetView`, backed by `Responses API (/responses)` (`store.client.aiDraftReply` / `store.client.aiTranslateText`), `TranslationGlossaryStore`, SQLite KV caching (`translation.cache_get` / `translation.cache_set`), deterministic `{{placeholder}}` integrity verification, and per-recipient localized preview & dispatch.

## 2. User Experience & Functional Scope

### 2.1 Automatic & Overridable Per-Recipient Language Assignment
- **Language Detection Cascade** (`MailMergeAiEngine.resolveRecipientLanguage`):
  1. Manual per-recipient override (`recipientLanguageOverrides[recipient.id]`).
  2. Explicit CSV column if present (`language`, `lang`, `locale`, `preferred_language`, `语言` — normalized to `MailMergeAiLanguage`: `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`).
  3. Deterministic heuristic from recipient email TLD & display name (`.jp`/Kana→`ja`, `.kr`/Hangul→`ko`, `.cn`/`.tw`/`.hk`/Hanzi→`zh-Hans`, `.de`/`.at`/`.ch`→`de`, `.fr`→`fr`, `.es`→`es`), falling back to detected source template language (`EmailTranslationHelper.detectSourceLanguageIdentifier` or `en`).
- **Multilingual Mode Toggle & Header Entry**:
  - Header bar gains a compact ✨ **AI Multilingual** pill button (with active localized-language count badge, e.g. `3 langs`) opening `ComposeMailMergeAiStudioSheetView` (820×600), plus a quick toggle to enable/disable per-recipient localized rendering when variants are ready.
  - A **"Load Multilingual Demo"** button (or enhanced demo sample option) seeds a realistic 4-recipient international list (`en`, `zh-Hans`, `ja`, `de`) with `name`, `company`, `plan`, `renewal_date`, `language` columns so users can experience multi-language mail merge immediately in `--demo`.

### 2.2 AI Multilingual Localization Studio (`ComposeMailMergeAiStudioSheetView`)
1. **Top Controls**:
   - Cultural Tone picker (`MailMergeAiTone`: `executive`, `warm`, `concise`, `formal`).
   - Source language badge + detected recipient language chips (showing recipient count per language, e.g. `EN · 2`, `日本語 · 1`, `Deutsch · 1`, `中文 · 1`).
   - **Localize All Languages** button (generates/refreshes variants for every non-source target language in the recipient batch) + **Apply & Enable Multilingual Merge** primary button.
   - Active Glossary count badge (`TranslationGlossaryStore.shared.enabledCount`).
2. **Per-Language Variant Inspector & Verification**:
   - Language selector rail on the left listing each target language in the batch with status badge (`Ready`, `Cached`, `Placeholder Warning`, `Generating`, `Source`).
   - Right dual-pane workspace for the selected language:
     - **Localized Template Editor (Editable)**: Subject & Body text editors prefilled by AI so the sender can fine-tune wording before batch send.
     - **Back-Translation Verification Pane**: Translates the localized subject & body back into the user's UI language (`ai.translate_text`) so the sender can audit nuance and intent before sending to foreign clients.
     - **Deterministic `{{placeholder}}` Integrity Audit Pill**: Extracts every `{{variable}}` from the source template (`MailMergeEngine.extractPlaceholders`) and verifies 100% verbatim preservation in the localized variant — flagging any missing/translated placeholder with a one-click **Auto-Repair / Re-Localize** action.
     - **Per-Recipient Language Overrides Drawer/List**: Compact list of recipients showing detected language with an inline Menu to override any individual recipient's target language.

### 2.3 Per-Recipient Localized Preview & Outbox Dispatch
- When `isMultilingualMergeEnabled` is active and `localizedVariants[recipientLang]` exists:
  - `renderedMessages` in `ComposeMailMergeSheetView` renders each recipient using their resolved language's `(subject, body)` variant (interpolating their CSV fields via `MailMergeEngine.renderTemplate`), while source-language recipients continue using the compose draft template directly.
  - The preview pane displays a compact language badge (`JA · 日本語` / `DE · Deutsch` / etc.) next to the recipient's email address so the sender can step through recipients and see each person's exact localized email.
  - Clicking **Queue Batch** dispatches every recipient's localized subject & body through the existing `send.enqueue` pipeline without changing outbox idempotency or pacing semantics.

### 2.4 Real AI Execution, SQLite Cache & `--demo` Mode
- **Live AI (`store.settings.ai.enabled == true`)**:
  - Builds a token-budgeted localization prompt preserving all `{{placeholder}}` tokens verbatim, applying `TranslationGlossaryStore.shared.enabledEntries`, and matching the chosen `MailMergeAiTone`.
  - Invokes `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: lang.rpcLanguageCode)` when an anchor message exists in `store.messages`, or falls back cleanly to `store.client.aiTranslateText(subject: ..., body: ..., targetLanguage: lang.rpcLanguageCode)` when the mailbox is empty.
  - Back-translation calls `store.client.aiTranslateText` into the user's UI language.
  - Caches variants in SQLite via `store.client.getTranslationCache` / `setTranslationCache` under key `mailmerge_ai:<templateHash>:<lang>:<tone>:<glossaryFp>` (ignoring demo-flagged cache entries when live AI is enabled).
- **Demo Mode (`store.isDemoMode || store.launchDemoMode` when live AI is disabled)**:
  - Deterministic, natural localized templates in `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es` preserving every `{{placeholder}}` from the active compose template, plus realistic back-translations in EN and `zh-Hans`.
- **AI Disabled (non-demo)**:
  - Clean empty-state card inside `ComposeMailMergeAiStudioSheetView` with an **"Open AI Settings"** button (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## 3. Architecture & File Layout
- `apple/Sources/PlumeComposeKit/MailMergeAiModels.swift` (new): Public `Sendable`/`Codable` models (`MailMergeAiLanguage`, `MailMergeAiTone`, `MailMergePlaceholderAudit`, `MailMergeLocalizedVariant`, `MailMergeAiBatchPlan`).
- `apple/Sources/PlumeComposeKit/MailMergeAiL10n.swift` (new): Complete EN & `zh-Hans` localization dictionary (`merge_ai.*`) with exact 1:1 key parity.
- `apple/Sources/PlumeComposeKit/MailMergeAiEngine.swift` (new): Recipient language detector, cache key/fingerprint helpers, Responses API prompt builder, resilient JSON parser, `{{placeholder}}` integrity auditor, localized batch renderer (`renderMultilingualBatch`), multilingual demo CSV preset, and deterministic `--demo` variant & back-translation generator.
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeSheetView+Actions.swift` (new): Extracted file/demo/contact/enqueue action helpers & status views from `ComposeMailMergeSheetView.swift` so the main sheet drops from 800 lines to ~640 lines before AI wiring.
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeSheetView+AiLocalization.swift` (new): AI localization orchestration, SQLite cache hydration/persistence, per-recipient language resolution, and multilingual demo loader.
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView.swift` (new): 820×600 Atelier studio sheet for tone selection, multi-language variant generation, editable localized template + back-translation verification panes, placeholder audit pill, and per-recipient language overrides.
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeSheetView.swift` (edit): Remove extracted action helpers (moved to `+Actions.swift`), add AI multilingual `@State` properties, header ✨ AI Multilingual button & status badge, localized preview language pill, `.sheet(isPresented: $showAiLocalizationStudio)`, and localized variant dispatch in `renderedMessages`.

## 4. Constraints & Non-Goals
- Zero third-party Swift dependencies.
- Keep every modified and new `.swift` file strictly ≤ 800 lines (target ≤ 760 lines).
- Do not touch `PlumeModels`, `PlumeAppCore`, `PlumeApp`, `ReplyTemplates*`, or Rust files.
- Never write real API keys in code or documentation.