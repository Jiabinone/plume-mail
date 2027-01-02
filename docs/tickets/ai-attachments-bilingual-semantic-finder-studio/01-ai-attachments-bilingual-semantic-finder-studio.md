# Ticket: Attachments Hub AI Bilingual Semantic Finder & Grounded Multi-File Q&A Studio

- **ID**: `ai-attachments-bilingual-semantic-finder-studio-01`
- **Spec**: `docs/specs/ai-attachments-bilingual-semantic-finder-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeAttachmentsKit/AttachmentSemanticFinderModels.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/AttachmentSemanticFinderL10n.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/AttachmentSemanticFinderEngine.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentSemanticFinderButtonView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentSemanticFinderCardsView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentSemanticFinderStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+AiSemanticFinder.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift` (modify)

## Fast-Dev Mode Rules (Mandatory)
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收由每 3 轮的验收轮统一集中执行）。
- 严禁写入任何真实 API Key；每个新增/修改的 `.swift` 文件严格保持 **≤ 800 行**（建议单文件 300–650 行），严禁引入第三方依赖，严禁修改 `PlumeModels`、`PlumeAppCore` 或 `AttachmentsHubView+Detail.swift`，严格使用 Swift 6 `package` 访问修饰符与 `Sendable`，保证 EN 与 `zh-Hans` 本地化字典键 100% 对称。

## Implementation Plan

### 1. `PlumeAttachmentsKit` — Models, L10n & Engine
1. **`AttachmentSemanticFinderModels.swift`**:
   - `package struct AttachmentCatalogDigestEntry: Identifiable, Equatable, Codable, Sendable`:
     - `id: String` (attachment ID), `messageId: String`, `filename: String`, `contentType: String`, `category: AttachmentCategory`, `sizeBytes: Int64`, `senderName: String`, `senderAddr: String`, `messageSubject: String`, `excerpt: String`, `isIndexedContent: Bool`.
   - `package struct AttachmentSemanticMatch: Identifiable, Equatable, Codable, Sendable`:
     - `id: String`, `citationIndex: Int`, `attachmentId: String`, `messageId: String`, `filename: String`, `category: AttachmentCategory`, `senderDisplay: String`, `relevanceScore: Int` (`0...100`), `detectedDocLanguage: String`, `matchReasonBilingual: String`, `originalExcerpt: String`, `translatedEvidenceExcerpt: String`, `factBadges: [String]`, `isFromAi: Bool`.
   - `package struct AttachmentSemanticSearchReport: Equatable, Codable, Sendable`:
     - `query: String`, `detectedQueryLanguage: String`, `expandedTerms: [String]`, `directBilingualAnswer: String`, `matches: [AttachmentSemanticMatch]`, `scannedCount: Int`, `indexedCount: Int`, `isAiEnriched: Bool`, `generatedAt: Date`.
   - `package struct AttachmentSemanticStarterPrompt: Identifiable, Equatable, Sendable`: `id`, `icon`, `label`, `query`.
2. **`AttachmentSemanticFinderL10n.swift`**:
   - `package enum AttachmentSemanticFinderL10n` with 100% symmetric `en` and `zh-Hans` string dictionaries (`string(_:localeCode:)` and `format(_:localeCode:_:)`), covering Hub toolbar button, sheet header, query bar placeholder, starter prompts, category filter chips, query expansion chip bar, direct answer card, match card badges (`Relevance`, `Original Excerpt`, `Translated Evidence`, `Select in Hub`, `Copy Brief`), empty states, and `--demo` notice.
3. **`AttachmentSemanticFinderEngine.swift`**:
   - `starterPrompts(localeCode: String) -> [AttachmentSemanticStarterPrompt]`: 4 high-utility multilingual queries (e.g., quotes/invoices with amounts, contracts with renewal/warranty clauses, security/compliance reports, foreign-language specs).
   - `buildCatalogDigest(items: [IndexedAttachmentItem], snippetProvider: (String) -> String?, maxItems: Int = 24) -> [AttachmentCatalogDigestEntry]`: combines attachment metadata with bounded extracted text snippets (`<= 420` chars per item).
   - `demoFallbackCatalog(localeCode: String) -> [AttachmentCatalogDigestEntry]`: supplies realistic multilingual EN/JA/DE/ZH attachment digests when `--demo` catalog is empty or lacks indexed text.
   - `localHybridSearch(query: String, catalog: [AttachmentCatalogDigestEntry], categoryFilter: AttachmentCategory?, localeCode: String) -> AttachmentSemanticSearchReport`:
     - Expands query tokens via a built-in bilingual concept map (EN/ZH/JA terms for invoice/quote/contract/warranty/security/shipping/timeline/budget/tax/NDA).
     - Scores each entry by filename, subject, sender, and excerpt hits, returning ranked `AttachmentSemanticMatch` items immediately with local summary banner.
   - `buildAiPrompt(query: String, catalog: [AttachmentCatalogDigestEntry], localReport: AttachmentSemanticSearchReport, outputLocaleCode: String, glossaryEntries: [TranslationGlossaryEntry]) -> (system: String, user: String)`:
     - Requests strict JSON output (`detectedQueryLanguage`, `expandedTerms`, `directBilingualAnswer`, `matches[]` referencing exact `attachmentId` from the catalog digest).
   - `parseAiResponse(_ rawText: String, query: String, catalog: [AttachmentCatalogDigestEntry], fallback: AttachmentSemanticSearchReport, localeCode: String) -> AttachmentSemanticSearchReport?`:
     - Strips markdown fences, parses outermost `{...}`, validates returned `attachmentId` against catalog (falling back gracefully), sets `isAiEnriched = true`.
   - `buildDemoReport(query: String, catalog: [AttachmentCatalogDigestEntry], localeCode: String) -> AttachmentSemanticSearchReport`:
     - Produces a rich cross-language semantic Q&A report matching actual visible catalog items (or demo fallback catalog) with translated evidence excerpts, fact badges, and `[#1]` / `[#2]` citations.
   - `exportMarkdownBrief(report: AttachmentSemanticSearchReport, localeCode: String) -> String`.

### 2. `PlumeAttachmentsUI` — Trigger Button, Cards & Studio Sheet
1. **`AttachmentSemanticFinderButtonView.swift`**:
   - Compact Atelier pill button matching `AttachmentsHubAiCrossDocButton` style (`systemImage: "sparkle.magnifyingglass"`, `palette.accentPrimarySoft` / `palette.accentAiSoft`, `.fixedSize(horizontal: true, vertical: false)`) with localized label and help tooltip.
2. **`AttachmentSemanticFinderCardsView.swift`**:
   - `AttachmentSemanticAnswerCardView`: Atelier `PlumeGlassCard` with AI accent bar displaying `directBilingualAnswer`, `expandedTerms` capsule strip, `Scanned / Indexed` KPI pills, and `Copy Bilingual Brief` button.
   - `AttachmentSemanticMatchCardView`: Atelier `PlumeGlassCard` displaying citation badge `[#1]`, filename, category & doc-language pills, relevance score bar/pill (`0–100%`), bilingual match reason, stacked `Original Excerpt` vs `Translated Evidence` blocks, fact badges, and **`Select in Hub`** primary action button.
3. **`AttachmentSemanticFinderStudioSheetView.swift`**:
   - Modal sheet (`frame(width: 860, height: 620)`) with:
     - Header: title, indexed coverage badge, glossary badge, close button.
     - Search bar: multi-language natural-language `TextField` + **`AI Semantic Find`** submit button (`ProgressView` while running, cancellation on dismiss) + category filter capsules + recent session query pills.
     - Starter prompt strip when no active query yet (clicking any starter immediately populates & runs search).
     - Results area: `AttachmentSemanticAnswerCardView` + scrollable list of `AttachmentSemanticMatchCardView` cards.
     - Real AI path: hydrates catalog via `store.combinedVisibleAttachments()` + `store.attachmentContentRecord(for: item.id)?.text`, ensures `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)`, displays instant `localHybridSearch` baseline, then calls `store.client.aiCompleteText(system: prompt.system, prompt: prompt.user, scenario: "search", outputLanguage: aiLangCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)`. In `--demo` or when `!store.settings.ai.enabled`, serves `buildDemoReport` seamlessly while still allowing real AI when `store.settings.ai.enabled` is true.
     - `onSelectAttachment: (String) -> Void` callback selects the attachment in `AttachmentsHubListView` (`store.selectedAttachmentId = attachmentId`) and dismisses the sheet.

### 3. `PlumeApp` — Clean Integration in `AttachmentsHubView`
1. **`AttachmentsHubView+AiSemanticFinder.swift` (new)**:
   - Mirrors `AttachmentsHubView+AiCrossDoc.swift`, providing `aiSemanticFinderButton` and `aiSemanticFinderStudioSheet` (wiring `onSelectAttachment` to update `store.selectedAttachmentId`, clear blocking filters if needed, and show a subtle confirmation toast).
2. **`AttachmentsHubView.swift` (modify)**:
   - Add `@State var showAiSemanticFinderStudio: Bool = false`.
   - Mount `aiSemanticFinderButton` inside the wrapping `AttachmentFlowLayout` right after `aiCrossDocButton`.
   - Attach `.sheet(isPresented: $showAiSemanticFinderStudio) { aiSemanticFinderStudioSheet }`.
   - Keep `AttachmentsHubView.swift` well under 800 lines (~532 lines).

## Acceptance Criteria (Code-Review Ready; Defer Compile/Test to QA Round)
- All 7 new files + 1 minimally modified file compile cleanly with explicit imports, Swift 6 `package` visibility, `Sendable` types, and ≤ 800 lines per file.
- Zero modifications to `AttachmentsHubView+Detail.swift`, `PlumeModels`, `PlumeAppCore`, or any occupied path.
- EN and `zh-Hans` keys in `AttachmentSemanticFinderL10n` are 100% symmetric with zero hardcoded user-facing strings.
- Real AI path calls `store.client.aiCompleteText(..., scenario: "search", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)` with defensive JSON parsing; `--demo` mode works out-of-the-box under `--view attachments` with instant starter queries and working `Select in Hub` navigation.