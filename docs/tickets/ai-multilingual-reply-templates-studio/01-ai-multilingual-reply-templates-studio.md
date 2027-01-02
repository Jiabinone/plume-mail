# Ticket: ai-multilingual-reply-templates-studio-01

## Goal
Add an **AI Multilingual Reply Templates & Playbook Lab** (`PlumeComposeKit` + `PlumeComposeUI`) directly into `ReplyTemplatesStudioSheetView` so users can generate `/slash` templates from natural language, clone existing templates into localized multilingual variants with guaranteed `{{variable}}` placeholder preservation, and rewrite template tone/brevity via `Responses API (/responses)` or `--demo` mode.

## Spec Reference
- `docs/specs/ai-multilingual-reply-templates-studio.md`

## Owned Paths (Strictly Stay Within These Paths)
- `apple/Sources/PlumeComposeKit/ReplyTemplateAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ReplyTemplateAiEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ReplyTemplateAiL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplatesStudioSheetView.swift` (modify)
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplatesStudioSheetView+Portability.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplatesStudioSheetView+AiMultilingual.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplateAiLabSheetView.swift` (new)

## Zero-Compile Fast Dev Mode Contract (STRICT)
- **DO NOT write unit tests.**
- **DO NOT run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.**
- Compilation, line-count redline enforcement, and live UI/AI QA are batched in the scheduled verification round.
- Carefully self-review all Swift 6 types, `Sendable` conformances, `public`/`package`/`internal` access control, imports, `PlumePalette`/`PlumeTypography`/`PlumeMetrics` symbols, and keep EVERY `.swift` file strictly **≤ 800 lines**.

## Implementation Checklist

1. **Models (`PlumeComposeKit/ReplyTemplateAiModels.swift`)**
   - Define `public` `Sendable` `Codable` models:
     - `ReplyTemplateAiMode`: `generate`, `translateVariant`, `rewriteTone` (`Identifiable`, `CaseIterable`).
     - `ReplyTemplateAiLanguage`: `zhCN = "zh-CN"`, `en = "en"`, `ja = "ja"`, `ko = "ko"`, `de = "de"`, `fr = "fr"`, `es = "es"` with `shortCode` (`zh`, `en`, `ja`, `ko`, `de`, `fr`, `es`) for shortcut suffixing and `defaultTarget(for sourceText:localeCode:)`.
     - `ReplyTemplateAiTone`: `concise`, `diplomatic`, `executive`, `warm`, `support`.
     - `ReplyTemplateVariableAudit`: `expectedVariables: [String]`, `preservedVariables: [String]`, `missingVariables: [String]`, `isFullyPreserved: Bool`.
     - `ReplyTemplateAiGeneratedResult`: `title`, `shortcut`, `category: ReplyTemplateCategory`, `body`, `variables: [String]`, `language: ReplyTemplateAiLanguage`, `tone: ReplyTemplateAiTone`, `isDemoFallback: Bool`.
     - `ReplyTemplateAiVariantResult`: `sourceTitle`, `sourceBody`, `translatedTitle`, `translatedBody`, `suggestedShortcut`, `targetLanguage: ReplyTemplateAiLanguage`, `languageTag: String`, `variableAudit: ReplyTemplateVariableAudit`, `culturalNote: String`, `isDemoFallback: Bool`.
     - `ReplyTemplateAiRewriteResult`: `originalBody`, `rewrittenBody`, `tone: ReplyTemplateAiTone`, `variableAudit: ReplyTemplateVariableAudit`, `deltaCharacters: Int`, `isDemoFallback: Bool`.

2. **Engine (`PlumeComposeKit/ReplyTemplateAiEngine.swift`)**
   - **Variable Token Shield**:
     - `extractVariables(from text: String) -> [String]` matching `\{\{[a-zA-Z0-9_.\-]+\}\}` preserving unique order.
     - `maskVariables(in text: String) -> (masked: String, mapping: [(sentinel: String, original: String)])` replacing each `{{var}}` with `[[VAR_0]]`, `[[VAR_1]]`, ... before translation.
     - `restoreVariables(in text: String, mapping: [(sentinel: String, original: String)]) -> String` restoring every sentinel verbatim (including case-insensitive/spaced resilience like `[[ VAR_0 ]]`).
     - `auditVariables(source: String, output: String) -> ReplyTemplateVariableAudit`.
   - `suggestVariantShortcut(baseShortcut: String, targetLanguage: ReplyTemplateAiLanguage, existing: [ReplyTemplate]) -> String`: strips any prior `-en`/`-zh`/`-ja` suffix, appends `-\(targetLanguage.shortCode)`, and ensures uniqueness via `ReplyTemplatesStudioEngine.sanitizeShortcut`.
   - Prompt builders & resilient JSON parsers:
     - `buildGenerateInstruction(prompt:language:tone:includeVariables:) -> String` & `parseGeneratedResponse(_ raw: String, fallbackPrompt: String, language: ReplyTemplateAiLanguage, tone: ReplyTemplateAiTone) -> ReplyTemplateAiGeneratedResult`.
     - `buildRewriteInstruction(body:tone:variables:) -> String` & `parseRewriteResponse(_ raw: String, originalBody: String, tone: ReplyTemplateAiTone) -> ReplyTemplateAiRewriteResult`.
     - Cache key & JSON codec (`tpl_ai_var:<fingerprint>:<lang>`) for `store.client.getTranslationCache`/`setTranslationCache`.
   - Deterministic `--demo` generators (`demoGenerate`, `demoTranslateVariant`, `demoRewriteTone`) supporting EN, ZH-Hans, JA, KO, DE, FR, ES with strict `{{variable}}` preservation.

3. **Localization (`PlumeComposeKit/ReplyTemplateAiL10n.swift`)**
   - Complete EN and ZH-Hans localization tables with 100% key parity for all 3 modes, tone/language labels, quick-scenario chips, variable integrity status badges, action buttons, AI-disabled guidance, and status toasts.

4. **UI & Line-Count Hygiene (`ReplyTemplatesStudioSheetView.swift`, `+Portability.swift`, `+AiMultilingual.swift`, `ReplyTemplateAiLabSheetView.swift`)**
   - Extract `openExportPanel()`, `openImportPanel()`, and `applyImport(bundle:policy:)` into `ReplyTemplatesStudioSheetView+Portability.swift` (adjusting minimal property access from `private` to `internal` on `ReplyTemplatesStudioSheetView`). Keep `ReplyTemplatesStudioSheetView.swift` strictly **≤ 740 lines**.
   - In `ReplyTemplatesStudioSheetView.swift`:
     - Add `@State var activeAiLabMode: ReplyTemplateAiMode? = nil`.
     - Add compact `AI Lab` pill button in `headerBar` and mount `aiQuickActionsStrip` inside the editor `ScrollView` above `ReplyTemplatesStudioVariableChips`.
     - Attach `.sheet(item: $activeAiLabMode)` presenting `ReplyTemplateAiLabSheetView`.
   - In `ReplyTemplatesStudioSheetView+AiMultilingual.swift`:
     - Implement `aiQuickActionsStrip` (3 crisp action pills: Generate, Clone to Language, Rewrite Tone).
     - Implement callbacks:
       - `applyAiGeneratedTemplate(_ result:loadOnly:)`: populates editor fields or saves immediately via `persistTemplate(...)` + `studioStore.upsertMetadata(...)`.
       - `applyAiVariantTemplate(_ result:saveAsNew:)`: saves as a new linked variant template (inheriting category, favorite, and adding `result.languageTag`) or replaces current draft.
       - `applyAiRewrittenBody(_ body:)`: updates `draftBody` and sets `statusBanner`.
   - In `ReplyTemplateAiLabSheetView.swift`:
     - 780×560 Atelier sheet with 3 segmented mode tabs (`Generate`, `Multilingual Variant`, `Rewrite Tone`).
     - Live AI wiring:
       - Variant Cloner uses `store.client.aiTranslateText` with `maskVariables` -> translate -> `restoreVariables` -> `auditVariables` + SQLite cache (`getTranslationCache`/`setTranslationCache`).
       - Generate & Rewrite use `store.client.aiDraftReply` when `anchorId = store.selectedMessageId ?? store.messages.first?.id` exists, falling back cleanly to `store.client.aiTranslateText` / local scaffold when the mailbox has zero messages.
     - `--demo` offline mode works seamlessly when live AI is disabled; non-demo AI-disabled state shows an "Open AI Settings" button (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## Acceptance Criteria (Verified in Scheduled Verification Round)
- Clean compilation across `PlumeComposeKit`, `PlumeComposeUI`, and `PlumeApp`.
- Every touched/created file ≤ 800 lines; 100% EN/ZH L10n key parity.
- In `--demo --open-settings general`, opening Reply Templates Studio -> `AI Lab` renders cleanly in EN/ZH and Light/Dark across all 3 tabs, preserves `{{variables}}` with integrity badges, and saves multilingual variant templates smoothly.
- With real Responses API enabled, Generate, Multilingual Variant Clone, and Tone Rewrite invoke live endpoints and cache variant translations in SQLite.
