# Spec: AI Cross-Language Label Taxonomy Architect, Bilingual Normalizer & Inbox Auto-Tagger Studio

## 1. Background & User Problem
`LabelManagerStudioSheetView` provides CRUD, drag-to-reorder, exact/near-duplicate string detection, empty-label cleanup, merge dialogs, and JSON import/export for custom labels. However, bilingual and international email users still hit three major pain points:
1. **Cross-Language Semantic Duplicates**: Local string similarity catches `Invoice` vs `Invoices`, but completely misses cross-language duplicates like `Invoices` vs `发票/报销`, `Urgent` vs `紧急待办`, or `Travel` vs `差旅`.
2. **Inconsistent Multilingual Naming**: Over time, labels drift into a mix of English, Chinese, Japanese, and abbreviations. Teams and bilingual users lack an easy way to inspect a clean bilingual gloss of their taxonomy or standardize label names consistently.
3. **Manual Retroactive Tagging**: Creating a clean label taxonomy still leaves recent unlabeled/inbox emails untagged; users have to classify and tag multilingual emails one by one.

## 2. Goals & Non-Goals
### Goals
- Add a slide-in **AI Taxonomy Architect Drawer** (`LabelAiArchitectDrawerView`) to `LabelManagerStudioSheetView` with two tabs:
  - **Taxonomy (`taxonomy`)**: Uses Responses API (`aiDraftReply` + SQLite KV cache `label_ai_tax:<hash>:<lang>`, 6h TTL) to audit `store.labels` alongside recent `store.messages` subjects/senders. Produces:
    - Taxonomy Health Score (`0–100`) & Executive Summary;
    - **Cross-Language Semantic Merge Suggestions**: pairs/clusters of semantically equivalent labels across languages with recommended surviving label and **One-Click Open Merge** (directly opens `LabelManagerStudioSheetView`'s existing `mergeSheetState` pre-populated with `sourceIds` and `targetId`!);
    - **Recommended Missing Labels**: high-value labels inferred from unlabeled recent messages (name, color token, bilingual purpose) with **One-Click Create Label** (calls `store.upsertLabel`).
  - **Bilingual (`bilingual`)**: Batch `[SEG N]` translation & naming normalization (`aiTranslateText` + `TranslationGlossaryStore.shared`) for all current labels across all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`). Shows each label's original name, translated gloss, and optional standardized concise name with **One-Click Rename** (calls `store.upsertLabel`) and **Copy Bilingual Taxonomy Guide (Markdown)**.
- Add an **AI Inbox Auto-Tagger Preview & Batch Apply Studio** (`LabelAiAutoTaggerSheetView`):
  - Evaluates recent inbox messages (`store.messages`, up to 18 items, prioritizing unlabeled messages) against `store.labels` via Responses API (with deterministic `--demo` and heuristic keyword fallbacks).
  - Displays each message's sender, subject, existing labels, AI-recommended label chip(s) (strictly validated against existing `store.labels` IDs — zero hallucinated IDs!), bilingual rationale, and confidence badge (`0–100%`).
  - Interactive review controls: **Select High-Confidence (≥ 80%)**, **Select All**, **Clear**, per-row toggle, and **Apply Selected Tags** — executing real batched label updates via `store.batchSetMessageLabels(messageIds:addLabelIds:removeLabelIds:)` grouped by label ID and refreshing labels/messages!
- Keep `LabelManagerStudioSheetView.swift` strictly `<= 780` lines (it is currently 736 lines, so only minimal ~25-line hook additions in the main file; all logic and subviews go in new sibling files!).

### Non-Goals
- No third-party Swift dependencies, no Rust backend modifications, and no changes to `LabelManagerEngine` or `AppStore+LabelManager.swift`.

## 3. Architecture & Module Ownership
### `PlumeTriageKit` (depends only on `PlumeModels`)
- `LabelAiTaxonomyModels.swift`:
  - `LabelAiDrawerTab` (`taxonomy`, `bilingual`)
  - `LabelAiSemanticMergeProposal` (`id`, `sourceLabelIds`, `targetLabelId`, `rationale`, `confidence: Int`)
  - `LabelAiSuggestedNewLabel` (`id`, `name`, `color`, `rationale`, `sampleMessageCount: Int`)
  - `LabelAiTaxonomyAudit` (`healthScore: Int`, `executiveSummary`, `mergeProposals`, `suggestedLabels`, `targetLanguage`, `generatedAt`, `isDemo`, `isHeuristic`, `fromCache`)
  - `LabelAiBilingualEntry` (`id`, `labelId`, `originalName`, `color`, `messageCount`, `translatedGloss`, `standardizedName`, `needsNormalization: Bool`)
  - `LabelAiBilingualGlossReport`
  - `LabelAiAutoTagProposal` (`id`, `messageId`, `subject`, `senderDisplay`, `existingLabelIds`, `recommendedLabelIds`, `confidence: Int`, `rationale`, `detectedLanguageCode`)
  - `LabelAiAutoTagBatchReport`
- `LabelAiTaxonomyEngine.swift`:
  - Deterministic FNV-1a cache keys (`label_ai_tax:<hash>:<lang>`, `label_ai_gloss:<hash>:<lang>`) + 6h TTL JSON envelope
  - Prompt builders for Taxonomy Audit JSON, `[SEG N]` Bilingual Label Gloss batch translation (integrating `TranslationGlossaryStore.shared`), and Batch Auto-Tagger JSON (passing exact `labelId -> name` catalog so IDs are verified strictly against `store.labels`)
  - Fault-tolerant JSON fence stripper & decoder + strict ID validator (`validatedMergeProposals`, `validatedAutoTagProposals` stripping any hallucinated/deleted label IDs or already-applied label IDs)
  - Batch grouping helper (`groupAssignmentsByLabelId(_ proposals: [LabelAiAutoTagProposal]) -> [(labelId: String, messageIds: [String])]`)
  - Rich deterministic EN/ZH-Hans `demoTaxonomyAudit`, `demoBilingualGloss`, `demoAutoTagBatch`, local heuristic fallbacks, and `exportBilingualTaxonomyMarkdown`.
- `LabelAiTaxonomyL10n.swift`:
  - Complete symmetric EN / `zh-Hans` string tables (`labels_ai.*`).

### `PlumeTriageUI`
- `LabelManagerStudioSheetView.swift`:
  - Minimal hook (~25–30 lines max, staying strictly `<= 775` lines): change `private` to internal where needed for extension access (`mergeSheetState`, `locale`, `store`, `palette`, `reduceMotion`), add `@Environment(\.openSettings) var openSettings`, AI drawer/sheet `@State` properties, header `aiTaxonomyToggleButton`, trailing `aiTaxonomyDrawerPane` inside an `HStack` with dynamic width (`showAiDrawer ? 1100 : 780`), `.sheet(isPresented: $showAiAutoTaggerSheet)`, and `onDisappear` task cancellation.
- `LabelManagerStudioSheetView+AiTaxonomy.swift`:
  - Orchestration: SQLite KV cache lookup/save, live Responses API calls (`aiDraftReply` / `aiTranslateText`), `openMergeFromAiProposal(_:)`, `createSuggestedLabel(_:)`, `applyStandardizedLabelName(labelId:newName:)`, `copyBilingualTaxonomyMarkdown()`, and `openAiSettings()`.
- `LabelAiArchitectDrawerView.swift`:
  - Plume Atelier 320pt trailing drawer: target language menu (7 languages), Refresh/Close, `Taxonomy | Bilingual` segmented bar, Health Score + Summary card, Cross-Language Semantic Merge cards with **Merge...** button, Suggested New Label cards with **Create** button, Bilingual Label Gloss cards with **Apply Name** button, AI-disabled CTA banner, and sticky footer (**Copy Guide** + **Auto-Tag Inbox**).
- `LabelAiAutoTaggerSheetView.swift`:
  - Clean `840×600` sheet: target rationale language picker, scope filter (`Unlabeled First` / `All Recent`), Run/Refresh button, bulk selection bar (`Select ≥ 80%`, `Select All`, `Clear`), scrollable proposal rows with checkbox, message sender/subject, colored label chips (using `MailLabel.color`), confidence pill, bilingual rationale, and bottom **Apply Selected Tags (N)** button invoking `store.batchSetMessageLabels(...)` with progress & success feedback!

## 4. File Size & Concurrency Compliance
- **CRITICAL**: `LabelManagerStudioSheetView.swift` is currently 736 lines — keep edits minimal (~25–35 lines) so it stays strictly `<= 780` lines!
- Every new file strictly `<= 800` lines; Swift 6 strict concurrency; zero third-party packages; explicit module imports.
