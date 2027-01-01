# Spec: Custom AI Prompt Templates Library & One-Click Action Studio (`ai-custom-prompts-library`)

## 1. Problem Statement
Plume Mail's reading AI capsule currently hardcodes only 3 fixed actions (Summarize, Extract Todos, Draft Reply with a fixed list of short intents). Heavy email users repeatedly run bespoke workflows—such as turning bug/feedback emails into Jira/Linear tickets, drafting polite declines, checking deadlines & owners, writing concise executive briefs, or generating formal Japanese/English responses. Without a customizable, reusable local prompt library supporting variables like `{{sender}}`, `{{subject}}`, `{{date}}`, and `{{output_language}}`, users must retype instructions on every email or copy-paste messages out into external AI tools.

## 2. Solution
Add a local-first, zero-dependency **Custom AI Prompt Templates Library & Action Studio** connecting seamlessly to both `SettingsView+AI.swift` and `MessageDetailView+AI.swift` (using the existing `store.startAiDraftReplyStream(detail:instruction:)` API — zero Rust changes required).

1. **Models (`AiCustomPromptModels.swift`)**:
   - `AiPromptCategory`: `.reply`, `.extract`, `.review`, `.rewrite`, `.custom`.
   - `AiPromptActionMode`:
     - `.draftReply`: interpolates variables and triggers `store.startAiDraftReplyStream(detail:instruction:)` right inside the reader's AI panel.
     - `.copyPrompt`: interpolates variables + compact message excerpt (safe length cap) and copies a ready-to-paste prompt to the system clipboard with toast feedback (great for local/external agent workflows without triggering cloud calls).
   - `AiPromptPlaceholder`: `sender` (`{{sender}}`), `subject` (`{{subject}}`), `date` (`{{date}}`), `outputLanguage` (`{{output_language}}`), `snippet` (`{{snippet}}`).
   - `AiCustomPromptTemplate`: `id`, `name`, `localizedNameKey` (optional for built-ins so dynamic locale switching updates starter names immediately — preventing stale-locale bugs!), `icon`, `category`, `mode`, `instructionTemplate`, `localizedInstructionKey`, `isBuiltIn`, `isPinned`, `usageCount`, `updatedAtTs`.
   - `AiPromptLibraryExportDocument`: `schemaVersion: Int = 1`, `exportedAtTs: Int64`, `templates: [AiCustomPromptTemplate]`.
2. **Engine (`AiCustomPromptEngine.swift`)**:
   - 6 curated built-in starter templates (with dynamic EN/ZH localization keys):
     1. *Executive 3-Bullet Brief* (`copyPrompt`, pinned)
     2. *Polite Decline & Defer* (`draftReply`, pinned)
     3. *Extract Issue / Ticket Fields* (`copyPrompt`, pinned)
     4. *Confirm Next Steps & Deadlines* (`draftReply`)
     5. *Risk & Missing-Info Check* (`copyPrompt`)
     6. *Formal Polite Follow-Up* (`draftReply`)
   - `renderInstruction(template:context:localeCode:maxBodyChars:)`: deterministic placeholder substitution (`{{sender}}`, `{{subject}}`, `{{date}}`, `{{output_language}}`, `{{snippet}}`) with safe truncation (`maxBodyChars = 2400` default) and graceful fallback when fields are empty.
   - `filter(templates:category:query:pinnedOnly:localeCode:)` with pinned-first, usage-weighted sorting.
   - `exportJSON(templates:)` and `importJSON(data:)` with strict schemaVersion check, non-empty validation, control-character sanitization, and 100-template / 512 KiB safety caps.
3. **Persistence & Demo Isolation (`AiCustomPromptStore.swift`)**:
   - `@MainActor @Observable final class AiCustomPromptStore` with `shared` singleton and injectable `UserDefaults`.
   - Strictly isolated in-memory during `--demo` mode (never reads or mutates user `UserDefaults`).
   - Methods: `addCustomTemplate`, `updateTemplate`, `duplicateTemplate`, `deleteCustomTemplate`, `togglePin`, `recordUsage`, `restoreBuiltIns`, `importTemplates(merging:)`, `exportJSONData()`.
4. **Localization (`AiCustomPromptsL10n.swift`)**: 100% EN / ZH-Hans parity for all UI labels, categories, modes, placeholders, built-in template titles/bodies, validation errors, and toasts.
5. **Atelier UI Surfaces**:
   - `AiCustomPromptsStudioSheetView.swift` (760×560): searchable template list with category chips & pinned filter, right-hand editor/detail pane with clickable `{{variable}}` insertion chips, action mode switcher (`Draft Reply` vs `Copy Prompt`), live interpolated preview card (against the currently selected email or a realistic demo sample), inline delete confirmation for custom prompts, JSON Import/Export (`NSOpenPanel`/`NSSavePanel`), and **Restore Built-ins**.
   - `AiCustomPromptsSettingsCardView.swift`: compact card showing total/pinned template counts, top pinned pills, and **Manage Prompts…** button opening `AiCustomPromptsStudioSheetView`. Mounted inside `SettingsView+AI.swift` right before `SettingsFooterBar` (~4 lines added: 741 → ~745 lines, safely under 800).
   - `MessageDetailView+AI.swift` (~22 lines added: 536 → ~558 lines, safely under 800): compact **Prompts ▾** menu button inside `inlineAiCapsule` listing pinned prompts first, then category-grouped prompts, plus **Manage Prompts…** footer entry. Selecting a `.draftReply` prompt sets `store.showAiPanel = true`, records usage, and invokes `store.startAiDraftReplyStream(detail:instruction:)`; selecting a `.copyPrompt` prompt copies the rendered prompt and shows `store.presentToast`.

## 3. Non-Goals
- No third-party Swift packages; zero Rust or RPC changes.
- No edits to `AppStore.swift`, `AppStore+AIAndTranslation.swift`, or locked files.
- No automatic background AI execution without explicit user click.

## 4. Verification
- `apple/Tests/PlumeModelsTests/AiCustomPromptsTests.swift` covering:
  - All 6 built-in templates resolve dynamically in both `en` and `zh-Hans`.
  - Placeholder interpolation (`{{sender}}`, `{{subject}}`, `{{date}}`, `{{output_language}}`, `{{snippet}}`) including empty fields and max-length truncation.
  - Filter/search/pin-first sorting.
  - JSON export/import round-trip, malformed JSON rejection, unsupported schemaVersion rejection, oversized payload rejection.
  - Store CRUD, pin toggle, usage counter, built-in delete protection, restore built-ins, and strict `--demo` memory isolation.
  - 100% EN / ZH-Hans parity in `AiCustomPromptsL10n`.
- `bash scripts/check-file-lines.sh`, `swift test --package-path apple --disable-xctest --filter AiCustomPromptsTests`, and `swift build --package-path apple --disable-index-store` succeed.
