# Ticket: ZIP Archive AI Bilingual Manifest, Deliverable Audit & Cross-Language Reply Studio

- **Ticket ID**: `ai-zip-archive-bilingual-manifest-and-reply-studio-01`
- **Spec**: `docs/specs/ai-zip-archive-bilingual-manifest-and-reply-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Owned Paths (Strict — Do Not Touch Files Outside This List)
- `apple/Sources/PlumeAttachmentsKit/ZipArchiveAiModels.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/ZipArchiveAiEngine.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/ZipArchiveAiL10n.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/ZipArchiveInspectorSheetView.swift` (modify — keep strictly `<= 720` lines)
- `apple/Sources/PlumeAttachmentsUI/Views/ZipArchiveInspectorSheetView+AiManifest.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/ZipArchiveAiManifestDrawerView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/ZipArchiveAiReplySheetView.swift` (new)

## Fast Zero-Compile Delivery Rules (Mandatory)
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`！**
- 编译、测试、行数红线检查与实景 UI/AI 验收统一延迟到每 3 轮的集中验收轮。
- 请专注交付**零语法错误、Swift 6 严格并发安全（`Sendable` / `@MainActor`）、完整功能、无占位 stub** 的生产代码；用 `wc -l` 确认每个生产文件 `<= 800` 行，并静态核对 EN / ZH-Hans L10n 字典键 100% 一致。
- 严禁写入任何真实 API Key 或外部依赖。

## Implementation Steps

### Step 1: Domain Models, Pure Engine & L10n (`PlumeAttachmentsKit`)
1. Inspect `ZipArchiveInspectorModels.swift`, `ZipArchiveInspectorEngine.swift` (especially `makeDemoArchive()`), `NestedEmlAiEngine.swift` (for battle-tested `[SEG N]`, FNV-1a cache, and JSON recovery conventions), `PlumeModels/TranslationSupport.swift`, and `PlumeModels/TranslationGlossaryModels.swift`.
2. Create `ZipArchiveAiModels.swift` (`public` + `Sendable` + `Codable` where cached):
   - `ZipAiDrawerTab`: `.audit`, `.bilingual`
   - `ZipAiExtractionGuidance`: `.safeAll`, `.selectiveSafeOnly`, `.quarantineReject`
   - `ZipAiCategoryRollup`: `id`, `categoryName`, `fileCount`, `summary`
   - `ZipAiFindingInsight`: `id`, `entryId: Int?`, `entryPath`, `severity: ZipRiskSeverity`, `plainExplanation`, `recommendedAction`
   - `ZipAiDeliverableCheck`: `id`, `label`, `status` (`.present`, `.missingSuspected`, `.needsReview`), `note`, `matchedEntryId: Int?`
   - `ZipAiManifestBrief`: `packageType`, `headline`, `summary`, `extractionGuidance: ZipAiExtractionGuidance`, `guidanceRationale`, `detectedSourceLanguage`, `categories: [ZipAiCategoryRollup]`, `riskInsights: [ZipAiFindingInsight]`, `deliverableChecks: [ZipAiDeliverableCheck]`, `generatedAt: Date`, `fromCache: Bool`
   - `ZipAiFilenameTranslation`: `targetLanguage`, `translatedPathsByEntryId: [Int: String]`, `glossaryTermsApplied: Int`, `generatedAt: Date`, `fromCache: Bool`
   - `ZipAiReplyIntent`: `.confirmReceipt`, `.requestMissing`, `.flagUnsafeReupload`, `.clarifyVersion`
   - `ZipAiReplyTone`: `.diplomatic`, `.direct`, `.complianceStrict`
   - `ZipAiFactGuardResult` (`verifiedTokens`, `missingTokens`, `isAllVerified`)
   - `ZipAiReplyDraft`: `targetLanguage`, `recipientEmail`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `factGuard: ZipAiFactGuardResult`
3. Create `ZipArchiveAiEngine.swift`:
   - Stable FNV-1a 64-bit hash over `report.filename` + entries (`entryPath`, `uncompressedSize`, `crc32`, `findings`) for cache keys `zip_ai_trans:<hash>:<lang>:<glossaryFp>` and `zip_ai_brief:<hash>:<lang>` with 24h TTL envelope.
   - Path/filename segment translation builder using `[SEG N]` (max 80 entries), stripping/restoring extensions cleanly or instructing model to preserve `.ext` + glossary terms from `TranslationGlossaryEntry`, plus resilient `[SEG N]` parser.
   - Compact manifest + parent email context prompt builder for `ZipAiManifestBrief` (Responses API JSON output + tolerant fence/brace parser) and `ZipAiReplyDraft` (with Back-Translation).
   - `verifyManifestFactGuard(draftText:archiveFilename:citedPaths:entryCount:)`: verifies archive filename and selected entry leaf names appear accurately in the generated reply.
   - `exportBilingualManifestMarkdown(report:translation:brief:localeCode:)`: clean Markdown report combining original path, translated path, size, risk verdict, and executive summary.
   - Deterministic `heuristicBrief(report:subject:localeCode:)` fallback + realistic `--demo` offline EN & ZH-Hans data tailored to `ZipArchiveInspectorEngine.makeDemoArchive()` entries.
4. Create `ZipArchiveAiL10n.swift` with 100% EN / ZH-Hans key parity.

### Step 2: Sheet Integration & AI Views (`PlumeAttachmentsUI`)
1. Update `ZipArchiveInspectorSheetView.swift` cleanly (keep strictly `<= 720` lines):
   - Add minimal `@State` hooks (`showAiDrawer`, `aiDrawerTab`, `showInlineBilingualPaths`, `aiTargetLanguage`, `aiBrief`, `aiTranslation`, `isRunningAiBrief`, `isRunningAiTranslation`, `aiErrorMessage`, `selectedFollowUpEntryIds`, `showAiReplySheet`, `aiBriefTask`, `aiTranslationTask`).
   - Add `@Environment(\.accessibilityReduceMotion) private var reduceMotion` and `@Environment(\.openSettings) private var openSettings` (or inside `+AiManifest.swift` helper).
   - In `headerBar`, place `aiManifestToggleButton` right before the close button.
   - In `entryRow(_:)`, when `showInlineBilingualPaths` is true and `aiTranslation?.translatedPathsByEntryId[entry.id]` exists, render a crisp muted translated path subtitle with a tiny `globe` icon directly below `entry.entryPath`.
   - Wrap the main inspector body + trailing `aiManifestDrawerPane(report)` inside an `HStack(spacing: 0)` with animated sheet width `showAiDrawer ? 1060 : 760`, attach `.sheet(isPresented: $showAiReplySheet) { aiReplySheetContent }`, and cancel AI tasks in `onDisappear`.
2. Create `ZipArchiveInspectorSheetView+AiManifest.swift`:
   - `runAiManifestBrief(forceRefresh:)`: uses `--demo` -> SQLite cache -> `store.client.aiDraftReply(messageId: item.messageId, instruction: ..., outputLanguage: ...)` (fallback to `store.messages.first?.id` or `aiTranslateText` / `heuristicBrief`), writing cache only outside demo mode.
   - `runAiFilenameTranslation(forceRefresh:)`: uses `--demo` -> SQLite cache -> `store.client.aiTranslateText` with `[SEG N]` + `TranslationGlossaryStore.shared.enabledEntries` -> enables `showInlineBilingualPaths = true` upon completion.
   - `copyAiBilingualManifest()`, `selectEntryFromAiInsight(_ entryId:)`, and `openAiSettings()`.
3. Create `ZipArchiveAiManifestDrawerView.swift`:
   - 310pt trailing drawer with **Audit** / **Bilingual** tabs, target language selector (`TranslationTargetLanguage.allCases`), cache/demo badge + Refresh button, Extraction Guidance verdict card (`safeAll` green / `selectiveSafeOnly` amber / `quarantineReject` red), Deliverable Category chips, clickable Forensic Risk cards & Completeness Checklist items (clicking focuses `selectedEntryId` in the main list, checkbox toggles inclusion in reply), Copy Bilingual Manifest button, and bottom **Draft Cross-Language Reply** CTA.
4. Create `ZipArchiveAiReplySheetView.swift`:
   - 760×560 sheet pre-seeded with `item.senderEmail`, `item.subject`, and selected risky/missing entries; intent/tone/language pickers; live target-language Subject & Body editor + side-by-side Back-Translation card + live **Manifest Fact Guard** status pill strip + Copy & **Open in Compose** (`store.prepareNewCompose()`, setting `to`, `subject`, `body`, `suggestedTranslateLanguage`).

## Acceptance Criteria (Static & Structural Self-Check Only)
- Every file in `owned_paths` exists, is clean Swift 6 code, and has `<= 800` lines (`wc -l`).
- Zero files modified outside `owned_paths`; zero unit tests added; zero build/test commands run.
- `ZipArchiveAiL10n.swift` has 100% EN / ZH-Hans key parity.
- Works seamlessly in `--demo` (EN & ZH-Hans, Light & Dark) and with live Responses API endpoints via `store.client`.
