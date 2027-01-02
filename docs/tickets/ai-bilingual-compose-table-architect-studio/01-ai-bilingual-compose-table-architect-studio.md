# Ticket: AI Bilingual Compose Table Architect & Multilingual Localizer Studio

- **ID**: `ai-bilingual-compose-table-architect-studio-01`
- **Spec**: `docs/specs/ai-bilingual-compose-table-architect-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast Zero-Compile Delivery Rules (MUST FOLLOW)
- **Do NOT write unit tests** and **do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. All compilation, file-size redline checks, and UI/Live-AI verification run in the consolidated verification round.
- Focus on clean, Swift 6–compliant, compilable production code:
  - Keep every modified/created file **≤ 800 lines**.
  - Use `public` access in `PlumeComposeKit` and `package` access for cross-module entry points in `PlumeComposeUI` (never add `@_exported import`).
  - Ensure 100% key parity between `en` and `zh-Hans` dictionaries in `ComposeTableAiL10n.swift`.
  - Never include real API keys or secrets.

## Owned Paths (Strict Scope)
- `apple/Sources/PlumeComposeKit/ComposeTableAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeTableAiEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeTableAiL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeTableAiArchitectDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeTableAiLocalizerSheetView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeTableStudioSheetView+AiArchitect.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeTableStudioSheetView.swift` (edit)
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (edit — 1-line `store: store` pass-through only)

## Implementation Checklist
1. **Models (`PlumeComposeKit/ComposeTableAiModels.swift`)**:
   - Define `Sendable`, `Codable`, `Equatable` types:
     - `ComposeTableAiPreset` (`vendorQuote`, `projectMilestones`, `kpiSummary`, `incidentMatrix`) with localized titles and starter prompts.
     - `ComposeTableLocalizationLayout` (`targetOnly`, `bilingualDualHeader`, `bilingualDualCell`).
     - `ComposeTableIntegrityIssue` & `ComposeTableIntegrityReport` (tracks preserved vs missing numeric/currency/date/SKU tokens).
     - `ComposeTableAiSynthesisResult` (`document: ComposeTableDocument`, `executiveTakeaway: String`, `bilingualTakeaway: String?`, `sourceMode: String`, `fromCache: Bool`, `generatedAtIso: String`).
     - `ComposeTableAiLocalizationResult` (`targetLanguage: TranslationTargetLanguage`, `layout: ComposeTableLocalizationLayout`, `localizedDocument: ComposeTableDocument`, `localizedTakeaway: String`, `backTranslatedTakeaway: String?`, `integrityReport: ComposeTableIntegrityReport`, `fromCache: Bool`).
2. **Engine (`PlumeComposeKit/ComposeTableAiEngine.swift`)**:
   - Implement FNV-1a 64-bit cache key hashing (`compose_table_ai:<hash>` and `compose_table_loc:<hash>`).
   - Implement synthesis prompt builder requesting compact JSON (`headers`, `rows`, `alignments`, `show_totals`, `takeaway`, `bilingual_takeaway`) and tolerant parser stripping Markdown code fences and balancing malformed rows to rectangular `ComposeTableDocument`.
   - Implement `[SEG N]` table cell segment serializer/parser that skips pure numeric/currency/date cells from translation while localizing headers and descriptive text cells, then merges according to `ComposeTableLocalizationLayout` (`targetOnly`, `bilingualDualHeader`, `bilingualDualCell`).
   - Implement `verifyNumericAndEntityIntegrity(source:localized:)` verifying currencies, decimals, percentages, ISO dates, and alphanumeric IDs (e.g., `SKU-104`, `Q4`) are preserved.
   - Implement `composeMarkdownWithTakeaway(document:totalsLabel:takeaway:bilingualTakeaway:)` so users can insert the table + optional callout blockquote cleanly into Compose.
   - Implement heuristic fallback (`heuristicSynthesize(from:localeCode:)`) for offline/AI-disabled prose parsing and rich `--demo` fixtures for EN/ZH-Hans plus non-EN target languages.
3. **Localization (`PlumeComposeKit/ComposeTableAiL10n.swift`)**:
   - Provide complete `en` and `zh-Hans` tables with identical key sets covering presets, drawer labels, localizer sheet, integrity guard badges, errors, empty states, and accessibility labels.
4. **UI Integration (`PlumeComposeUI` + `PlumeApp`)**:
   - Update `ComposeTableStudioSheetView.init` to accept `store: AppStore? = nil` (defaulting to `nil` so existing call sites never break).
   - Pass `store: store` in `ComposeWindowView.swift` when presenting `ComposeTableStudioSheetView`.
   - Add two compact Atelier header actions in `ComposeTableStudioSheetView.swift`: **AI Architect** (toggles collapsible `ComposeTableAiArchitectDrawerView`) and **Localize Table** (opens `ComposeTableAiLocalizerSheetView`).
   - In `ComposeTableStudioSheetView+AiArchitect.swift`:
     - Wire SQLite KV cache via `store.client.getTranslationCache(key:)` / `setTranslationCache(key:contentJson:)`.
     - For Live AI: use `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` when a mailbox anchor message ID exists (`store.selectedMessageId ?? store.messages.first?.id`), falling back to `store.client.aiTranslateText(subject:body:targetLanguage:)` when mailbox is empty.
     - Support `--demo` offline mode (`isDemoMode || store?.isDemoMode == true`) with zero network calls, and show a clean Settings → AI CTA when AI is disabled outside demo mode.
   - In `ComposeTableAiLocalizerSheetView.swift`:
     - Allow picking any of the 7 `TranslationTargetLanguage` options and switching layout (`Target Only` / `Dual-Header` / `Dual-Cell`).
     - Show live side-by-side preview (original vs localized), Numeric Integrity Guard pill (green verified vs amber drift warning with details), editable takeaway note, and buttons to **Apply to Grid** or **Insert Localized Table**.

## Acceptance Criteria (Verified in Consolidated Verification Round)
- Every file in `owned_paths` is ≤ 800 lines, Swift 6 `Sendable`-safe, and has 100% EN/ZH-Hans L10n parity.
- In `--demo` mode (EN & ZH-Hans, Light & Dark), opening Compose → Table Studio → AI Architect synthesizes a valid structured table from a preset or custom prompt and applies it cleanly to the editable grid.
- Opening Localize Table translates headers/cells with Dual-Header / Dual-Cell / Target-Only preview, passes Numeric Integrity Guard verification, and inserts Markdown + optional takeaway into Compose.
- When Live AI (`Responses API /responses`) is enabled, synthesis and localization hit the live endpoint, cache results in SQLite KV, and gracefully surface errors or cancel cleanly on dismiss.
