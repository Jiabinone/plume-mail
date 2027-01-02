# Ticket: AI Knowledge Vault Bilingual Wiki Synthesizer & Frontmatter Architect Studio

- **ID**: `ai-knowledge-vault-bilingual-synthesizer-studio-01`
- **Spec**: `docs/specs/ai-knowledge-vault-bilingual-synthesizer-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast Zero-Compile Delivery Rules (MUST FOLLOW)
- **Do NOT write unit tests** and **do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. All compilation, file-size redline checks, and UI/Live-AI verification run in the consolidated verification round.
- Focus on clean, Swift 6–compliant, compilable production code:
  - Keep every modified/created file **≤ 800 lines**.
  - Use `public` access in `PlumeReaderKit` and `package` access for cross-module views in `PlumeReaderUI` (never add `@_exported import`).
  - Explicitly `import PlumeReaderUI` in `KnowledgeVaultExportSheetView.swift` and `KnowledgeVaultExportSheetView+AiSynthesizer.swift`.
  - Ensure 100% key parity between `en` and `zh-Hans` in `KnowledgeVaultAiL10n.swift`.
  - Never include real API keys or secrets.

## Owned Paths (Strict Scope)
- `apple/Sources/PlumeReaderKit/KnowledgeVaultAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/KnowledgeVaultAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/KnowledgeVaultAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/KnowledgeVaultAiSynthesizerDrawerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/KnowledgeVaultAiPreviewSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/KnowledgeVaultExportSheetView+AiSynthesizer.swift` (new)
- `apple/Sources/PlumeApp/Views/KnowledgeVaultExportSheetView.swift` (edit)

## Implementation Checklist
1. **Models (`PlumeReaderKit/KnowledgeVaultAiModels.swift`)**:
   - Define `Sendable`, `Codable`, `Equatable` types:
     - `KnowledgeVaultAiStyle`: `executiveBilingual`, `studyDigest`, `mocCrossSynthesis`.
     - `KnowledgeVaultAiGlossaryTerm` (`sourceTerm`, `translatedTerm`, `note`).
     - `KnowledgeVaultAiFactGuardReport` (`checkedTokens`, `missingTokens`, `preservedDeepLinks`, `isVerified`).
     - `KnowledgeVaultAiEnrichment` (`noteRelativePath`, `targetLanguage`, `style`, `bilingualTitle`, `executiveSummary`, `bilingualSummary`, `decisions: [String]`, `actionItems: [String]`, `suggestedTags: [String]`, `suggestedWikiLinks: [String]`, `glossary: [KnowledgeVaultAiGlossaryTerm]`, `bilingualQuotes: [String]`, `factGuard: KnowledgeVaultAiFactGuardReport`, `fromCache: Bool`, `generatedAtIso: String`).
     - `KnowledgeVaultAiBatchProgress` (`completed`, `total`, `currentTitle`, `isRunning`).
2. **Engine (`PlumeReaderKit/KnowledgeVaultAiEngine.swift`)**:
   - Implement FNV-1a 64-bit cache key builder (`vault_ai_note:<hash>:<lang>:<style>`).
   - Build compact, bounded prompt input from `KnowledgeVaultNote` (which ALREADY reflects `options.redactSensitiveData` when enabled, guaranteeing redacted content never leaks raw PII).
   - Build strict JSON prompt for Responses API covering single-note synthesis and `index.md` cross-vault MOC synthesis, plus tolerant JSON/fence extraction with deterministic local fallback (`heuristicEnrich(note:targetLanguage:style:localeCode:)`).
   - Implement `applyEnrichment(to note: KnowledgeVaultNote, enrichment: KnowledgeVaultAiEnrichment, options: KnowledgeVaultOptions, includeFrontmatterTags: Bool, localeCode: String) -> KnowledgeVaultNote`:
     - Safely merges `ai_tags`, `ai_language`, and `ai_summary` into existing YAML frontmatter block (`---\n...\n---`) when `options.includeFrontmatter && includeFrontmatterTags`.
     - Prepends structured Markdown sections (Bilingual Executive Brief, Key Decisions, Action Items, Domain Glossary Markdown table, Semantic `[[WikiLinks]]` / `#tags` strip) ahead of the archived thread body without breaking `plume://` deep links.
   - Implement `effectivePlan(base: KnowledgeVaultPlan, enrichmentsByPath: [String: KnowledgeVaultAiEnrichment], options: KnowledgeVaultOptions, includeFrontmatterTags: Bool, localeCode: String) -> KnowledgeVaultPlan` so preview, Copy Markdown, and `KnowledgeVaultEngine.writeVault` seamlessly emit enriched files with accurate `totalBytes`.
   - Implement `verifyFactPreservation(sourceNote:enrichment:)` checking dates, monetary figures, reference IDs, and `plume://` URLs.
   - Provide rich `--demo` fixtures for EN & ZH-Hans demo notes (including `index.md` MOC synthesis).
3. **Localization (`PlumeReaderKit/KnowledgeVaultAiL10n.swift`)**:
   - Complete `en` and `zh-Hans` tables with 100% key parity.
4. **UI (`PlumeReaderUI` + `PlumeApp`)**:
   - `KnowledgeVaultAiSynthesizerDrawerView.swift`: Compact Atelier drawer with style segmented picker, target language picker (`TranslationTargetLanguage.allCases`), YAML tag enrichment switch, **Enrich Note** button, **Enrich All Notes** batch button with progress/Stop control, Fact Guard chip, and **Inspect & Edit** button opening `KnowledgeVaultAiPreviewSheetView`.
   - `KnowledgeVaultAiPreviewSheetView.swift`: 840×580 studio sheet showing Raw vs AI-Enriched Markdown toggle/comparison, editable summary & tags/wiki-links chips, bilingual glossary table, Fact Guard details, and **Apply to Export** / **Clear AI Enrichment** actions.
   - `KnowledgeVaultExportSheetView.swift` & `KnowledgeVaultExportSheetView+AiSynthesizer.swift`:
     - Add an **AI Wiki Synthesizer** button in `headerBar` (showing an active count badge when notes are enriched).
     - Add a compact `Raw | AI Enriched` toggle in `previewToolbar` when the selected note has an enrichment.
     - Route `effectivePlan` (instead of raw `plan`) to `selectedPreviewFile`, `copySelectedPreview()`, and `chooseFolderAndExport()` when AI enrichment is active.
     - Wire SQLite KV cache (`store.client.getTranslationCache` / `setTranslationCache`), live `store.client.aiDraftReply` (anchored to `note.messageIds.first ?? store.selectedMessageId ?? store.messages.first?.id`) with `aiTranslateText` fallback, `--demo` offline mode, and AI-disabled CTA.

## Acceptance Criteria (Verified in Consolidated Verification Round)
- Every file in `owned_paths` is ≤ 800 lines, Swift 6 `Sendable`-safe, and has 100% EN/ZH-Hans L10n parity.
- In `--demo` mode (EN & ZH-Hans, Light & Dark), opening Knowledge Vault Export Studio → AI Wiki Synthesizer enriches both single notes and the full demo vault (including `index.md` MOC), shows live Raw vs AI-Enriched Markdown preview, preserves YAML frontmatter and `plume://` links, and copies/exports enriched Markdown cleanly.
- In Live AI mode (`Responses API /responses`), synthesis hits the live endpoint, caches in SQLite KV, supports cancelling batch synthesis mid-run, and never leaks redacted PII when `redactSensitiveData` is enabled.
