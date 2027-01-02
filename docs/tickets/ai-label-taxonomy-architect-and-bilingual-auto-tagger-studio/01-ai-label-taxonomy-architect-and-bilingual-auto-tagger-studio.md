# Ticket: ai-label-taxonomy-architect-and-bilingual-auto-tagger-studio-01

## Goal
Upgrade `LabelManagerStudioSheetView` with an **AI Cross-Language Label Taxonomy Architect Drawer** (semantic cross-language duplicate merge detection, missing label recommendations, and 7-language bilingual gloss/normalization) plus an **AI Inbox Auto-Tagger Preview & Batch Apply Studio** that safely applies selected tags via `store.batchSetMessageLabels`.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeTriageKit/LabelAiTaxonomyModels.swift` (new)
- `apple/Sources/PlumeTriageKit/LabelAiTaxonomyEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/LabelAiTaxonomyL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/LabelManagerStudioSheetView.swift` (edit — minimal ~30-line hook ONLY; currently 736 lines, MUST stay <= 780 lines!)
- `apple/Sources/PlumeTriageUI/Views/LabelManagerStudioSheetView+AiTaxonomy.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/LabelAiArchitectDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/LabelAiAutoTaggerSheetView.swift` (new)

## Implementation Requirements

### 1. Domain Models & Engine (`PlumeTriageKit`)
- Create `LabelAiTaxonomyModels.swift` (`public` + `Sendable` + `Codable`):
  - `LabelAiDrawerTab` (`taxonomy`, `bilingual`).
  - `LabelAiSemanticMergeProposal` (`id`, `sourceLabelIds: [String]`, `targetLabelId: String`, `rationale: String`, `confidence: Int`).
  - `LabelAiSuggestedNewLabel` (`id`, `name: String`, `color: String`, `rationale: String`, `sampleMessageCount: Int`).
  - `LabelAiTaxonomyAudit` (`healthScore: Int`, `executiveSummary: String`, `mergeProposals: [LabelAiSemanticMergeProposal]`, `suggestedLabels: [LabelAiSuggestedNewLabel]`, `targetLanguage: String`, `generatedAt: Date`, `isDemo: Bool`, `isHeuristic: Bool`, `fromCache: Bool`).
  - `LabelAiBilingualEntry` (`id`, `labelId: String`, `originalName: String`, `color: String`, `messageCount: Int64`, `translatedGloss: String`, `standardizedName: String`, `needsNormalization: Bool`).
  - `LabelAiBilingualGlossReport`.
  - `LabelAiAutoTagScope` (`unlabeledFirst`, `allRecent`).
  - `LabelAiAutoTagProposal` (`id`, `messageId: String`, `subject: String`, `senderDisplay: String`, `existingLabelIds: [String]`, `recommendedLabelIds: [String]`, `confidence: Int`, `rationale: String`, `detectedLanguageCode: String`).
  - `LabelAiAutoTagBatchReport`.
- Create `LabelAiTaxonomyEngine.swift`:
  - Deterministic FNV-1a cache keys (`label_ai_tax:<hash>:<lang>`, `label_ai_gloss:<hash>:<lang>`) + 6-hour TTL JSON envelope.
  - Responses API prompt builders for:
    - Taxonomy Audit JSON (serializing `store.labels` + up to 20 recent `MessageSummary` subjects/senders/existing labels).
    - Bilingual `[SEG N]` batch gloss & standardized naming (integrating `TranslationGlossaryStore.shared` active terms; tolerant `[SEG N]` parser).
    - Inbox Auto-Tagger JSON (serializing exact `labelId -> name` catalog + candidate messages).
  - Strict post-parse validators:
    - Drop any merge proposal referencing unknown label IDs or empty `sourceLabelIds` or `source == target`.
    - Drop any auto-tag `recommendedLabelIds` not in `store.labels` or already attached to that message.
  - `groupAssignmentsByLabelId(_ proposals: [LabelAiAutoTagProposal]) -> [(labelId: String, messageIds: [String])]` for clean `store.batchSetMessageLabels` execution.
  - Rich deterministic EN/ZH-Hans `demoTaxonomyAudit`, `demoBilingualGloss`, `demoAutoTagBatch`, local heuristic fallbacks (cross-language keyword/synonym matching for common pairs like Invoice/发票, Urgent/紧急, Travel/差旅, Legal/法务, Finance/财务, VIP/重点), and `exportBilingualTaxonomyMarkdown`.
- Create `LabelAiTaxonomyL10n.swift`:
  - 100% symmetric EN and `zh-Hans` tables under `labels_ai.*`.

### 2. SwiftUI Integration (`PlumeTriageUI`)
- In `LabelManagerStudioSheetView.swift` (**STRICTLY <= 780 lines**):
  - Make `MergeSheetContext`, `mergeSheetState`, `palette`, `reduceMotion`, `locale` accessible to extension in `LabelManagerStudioSheetView+AiTaxonomy.swift` (`internal`).
  - Add `@Environment(\.openSettings) var openSettings` and minimal internal `@State` properties (`showAiDrawer`, `aiDrawerTab`, `aiTargetLanguage`, `aiTaxonomyAudit`, `aiBilingualGloss`, `isRunningAiTaxonomy`, `isRunningAiBilingual`, `aiErrorMessage`, `showAiAutoTaggerSheet`, `aiTaxonomyTask`, `aiBilingualTask`).
  - Add `aiTaxonomyToggleButton` in `headerBar`, wrap main `VStack` in an `HStack(spacing: 0)` that mounts trailing `aiTaxonomyDrawerPane` when `showAiDrawer` is true (expanding sheet frame width from `780` to `1100`), attach `.sheet(isPresented: $showAiAutoTaggerSheet) { aiAutoTaggerSheetContent }`, and cancel tasks on `onDisappear`.
- In `LabelManagerStudioSheetView+AiTaxonomy.swift`:
  - Implement `toggleAiDrawer`, `runAiTaxonomyAudit(forceRefresh:)`, `runAiBilingualGloss(forceRefresh:)`, `openMergeFromAiProposal(_:)` (populates `mergeSheetState` directly!), `createSuggestedLabel(_:)` (validates with `MailLabel.isValidName` and calls `store.upsertLabel`), `applyStandardizedLabelName(labelId:newName:)` (calls `store.upsertLabel`), `copyBilingualTaxonomyMarkdown()`, and `openAiSettings()`.
  - Anchor live `aiDraftReply` to `store.messages.first?.id` (gracefully merging local heuristic when mailbox is empty). Never write SQLite cache when `isDemoActive`.
- In `LabelAiArchitectDrawerView.swift`:
  - Plume Atelier 320pt trailing pane: 7-language target menu, Refresh/Close, `Taxonomy | Bilingual` segmented bar, Health Score + Summary card, Cross-Language Merge Proposal cards with **Merge...** action, Suggested New Label cards with **Create** action (disabled/checked if label name already exists), Bilingual Gloss cards showing color dot + original name -> translated gloss + optional **Rename** button, AI-disabled CTA card, and sticky footer (**Copy Guide** + **Auto-Tag Inbox**).
- In `LabelAiAutoTaggerSheetView.swift`:
  - Dedicated `840×600` sheet: scope switcher (`Unlabeled First` / `All Recent`), rationale language picker, Refresh button, bulk selection controls (`Select ≥ 80%`, `Select All`, `Clear`), scrollable proposal rows with selection checkbox, sender/subject, recommended colored label chips, confidence badge, bilingual rationale, and sticky footer **Apply Selected Tags (N)** calling `store.batchSetMessageLabels(messageIds:addLabelIds:removeLabelIds:)` per grouped label ID with completion toast/banner.

## Fast-Dev Zero-Compile Mode Constraints (MANDATORY)
- **DO NOT** write unit tests, **DO NOT** run `swift test` / `cargo test`, **DO NOT** run `swift build` / `cargo check`, and **DO NOT** run `scripts/check-file-lines.sh`.
- Self-verify every file is `<= 800` lines (`wc -l`) — especially `LabelManagerStudioSheetView.swift <= 780` lines — every EN & `zh-Hans` L10n key is 100% symmetric, all Swift 6 types/imports/access modifiers are strictly compile-clean, and no API keys or placeholders exist.
- Commit cleanly on your branch and deliver.
