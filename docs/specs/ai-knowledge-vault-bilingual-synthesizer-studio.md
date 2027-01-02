# AI Knowledge Vault Bilingual Wiki Synthesizer & Frontmatter Architect Studio

## Background & Problem
`KnowledgeVaultExportSheetView` compiles email threads into Obsidian-compatible Markdown notes (`KnowledgeVaultPlan`) and writes them to disk. However, raw email exports remain verbose, noisy, and locked in their original foreign language—forcing cross-language knowledge workers to manually summarize, translate, extract decisions/action items, and craft YAML tags and `[[WikiLinks]]` after exporting.

## Goals
1. **AI Bilingual Wiki Note Synthesizer (Responses API + SQLite Cache)**:
   - Integrates a collapsible `KnowledgeVaultAiSynthesizerDrawerView` inside `KnowledgeVaultExportSheetView` allowing users to enrich either the **currently previewed note** or **all notes in the export plan (batch synthesis, capped cleanly with live progress + cancel)** before copying or exporting to disk.
   - Supports three structured synthesis styles (`KnowledgeVaultAiStyle`):
     - `executiveBilingual`: Bilingual Executive Brief (TL;DR + Key Decisions + Action Items + Bilingual Key Quotes) prepended above the archived raw thread.
     - `studyDigest`: Full Bilingual Study Note (Section-by-section bilingual summary + Domain Glossary table `Source Term | Target Translation | Context` + Key Takeaways).
     - `mocCrossSynthesis`: Vault-wide Map of Content (`index.md`) Bilingual Theme Synthesis connecting recurring topics, stakeholders, risks, and `[[WikiLinks]]` across all exported notes.
   - Supports all 7 `TranslationTargetLanguage` targets (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) plus a toggle for **Auto-Enrich YAML Frontmatter** (adds `ai_summary`, `ai_language`, `ai_tags`, `ai_entities`, `ai_decisions_count` safely into YAML frontmatter while respecting `options.includeFrontmatter` and `options.redactSensitiveData`).
2. **Side-by-Side Raw vs AI-Enriched Preview & Fact Preservation Guard (`KnowledgeVaultAiPreviewSheetView`)**:
   - Inside `KnowledgeVaultExportSheetView`, users can toggle previewing the **Raw Markdown** vs **AI-Enriched Markdown** directly in the right preview pane, OR open `KnowledgeVaultAiPreviewSheetView` (`840×580`) to inspect the AI-extracted structured metadata (tags, `[[WikiLinks]]`, decisions, open tasks, bilingual glossary terms), inspect the **Fact & Link Preservation Guard** (verifies dates, monetary values, IDs, and `plume://` deep links survived intact), edit synthesized tags/summary, and apply them directly to the export plan so **Copy Markdown** and **Export Vault to Folder** write the AI-enriched notes verbatim!
3. **Persistence, `--demo`, & Zero-Regression Privacy**:
   - Persists synthesized note payloads in SQLite KV (`vault_ai_note:<fnv1a>:<lang>:<style>`) via `store.client.getTranslationCache` / `setTranslationCache` so toggling export options or reopening the studio is instant.
   - Strictly respects `options.redactSensitiveData`: PII redaction runs *before* constructing the AI digest prompt so redacted emails never leak raw PII to cloud AI endpoints.
   - Provides deterministic offline `--demo` bilingual wiki synthesis (for EN & ZH-Hans + multi-language demo threads) and graceful AI-disabled fallback with Settings → AI CTA.

## Architecture & Module Boundaries
- **`PlumeReaderKit` (Pure Swift, `public`, `Sendable`)**:
  - `KnowledgeVaultAiModels.swift`: `KnowledgeVaultAiStyle`, `KnowledgeVaultAiGlossaryTerm`, `KnowledgeVaultAiFactGuardReport`, `KnowledgeVaultAiEnrichment`, `KnowledgeVaultAiBatchProgress`, `KnowledgeVaultAiCacheEnvelope`.
  - `KnowledgeVaultAiEngine.swift`: FNV-1a cache key generator, PII-safe compact note digest builder, Responses API strict JSON prompt builder (single note & `index.md` MOC synthesis), tolerant JSON/fence extractor, `mergeEnrichment(into:enrichment:options:localeCode:)` (injects YAML frontmatter fields + clean Markdown callout/decisions/glossary sections without corrupting existing frontmatter or `plume://` links), `verifyFactPreservation(sourceNote:enrichment:)`, heuristic local extractor, and `--demo` fixtures.
  - `KnowledgeVaultAiL10n.swift`: Complete `en` and `zh-Hans` localized string tables with 100% key parity.
- **`PlumeReaderUI` (SwiftUI, `package`)**:
  - `KnowledgeVaultAiSynthesizerDrawerView.swift`: Compact Atelier drawer embedded above/within the right preview pane with style selector, target language menu, frontmatter-tags toggle, **Enrich Selected Note** / **Enrich Vault (Batch)** + Stop button, and Fact Guard summary badge.
  - `KnowledgeVaultAiPreviewSheetView.swift`: Detailed inspection modal (`840×580`) comparing Raw vs AI-Enriched Markdown, structured YAML tags / `[[WikiLinks]]` / glossary editor, Fact Guard verification chips, and Apply / Reset actions.
- **`PlumeApp`**:
  - `KnowledgeVaultExportSheetView.swift`: Minimal additions (`import PlumeReaderUI`, header AI Synthesizer toggle button, active enrichment lookup so preview/copy/export seamlessly use AI-enriched notes when enabled). Keep ≤ 760 lines.
  - `KnowledgeVaultExportSheetView+AiSynthesizer.swift`: Holds AI synthesis state orchestration, single-note and cancellable batch execution, SQLite cache read/write, live `aiDraftReply` / `aiTranslateText` invocation, `--demo` branch, and enriched `KnowledgeVaultPlan` derivation for disk export.

## Constraints & Redlines
- Zero third-party Swift dependencies.
- Every `.swift` file ≤ 800 lines.
- No hardcoded API keys or secrets.
- Full EN & ZH-Hans L10n parity, Light/Dark Atelier theme tokens, and `PlumeMotion` reduced-motion support.
