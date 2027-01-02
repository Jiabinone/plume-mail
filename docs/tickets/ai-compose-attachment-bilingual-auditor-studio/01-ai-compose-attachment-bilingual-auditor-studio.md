# Ticket: ai-compose-attachment-bilingual-auditor-studio-01

## Goal
Build the **Compose Attachment Package AI Bilingual Pre-Send Auditor, Missing-Reference Guard & Cover-Note Studio** inside `PlumeComposeKit` and `PlumeComposeUI`, wired cleanly into `ComposeAttachmentBudgetBarView` and `ComposeWindowView+Toolbar.swift`.

## Strict Fast-Dev Constraints (MUST FOLLOW)
- **极速零编译模式**：严禁编写单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- 专注一次写出高质量、可直接通过 Swift 6 严格并发编译的生产代码；严禁引入第三方依赖；严禁留假按钮或占位 stub。
- **单文件行数红线 ≤ 800 行**：`ComposeAttachmentBudgetBarView.swift` 当前为 709 行，仅允许做最小接线改动（新增 ≤ 30 行，总行数严控 ≤ 760 行），将所有 AI 视图辅助、状态逻辑与子组件放入新文件 `ComposeAttachmentBudgetBarView+AiAuditor.swift`、`ComposeAttachmentAiDrawerView.swift` 和 `ComposeAttachmentAiStudioSheetView.swift`。

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeAttachmentAiAuditorModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeAttachmentAiAuditorL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeAttachmentAiAuditorEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView.swift` (edit, minimal wiring only)
- `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentBudgetBarView+AiAuditor.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentAiDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeAttachmentAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit, pass `store` & `onInsertCoverNote`)
- `docs/specs/ai-compose-attachment-bilingual-auditor-studio.md` (already written by coordinator)
- `docs/tickets/ai-compose-attachment-bilingual-auditor-studio/01-ai-compose-attachment-bilingual-auditor-studio.md` (already written by coordinator)

## Implementation Plan

### 1. Models & L10n (`PlumeComposeKit`)
- Create `ComposeAttachmentAiAuditorModels.swift` (`public`, `Sendable`, `Codable`, `Equatable`):
  - `ComposeAttachmentAiTone`: `.executive`, `.clientFriendly`, `.legalFormal`, `.concise`
  - `ComposeAttachmentAiFindingSeverity`: `.high`, `.medium`, `.info`
  - `ComposeAttachmentAiFindingKind`: `.missingReference`, `.internalDraftFilename`, `.nonAsciiFilename`, `.sizeLimitRisk`, `.privacyPending`, `.duplicateStem`
  - `ComposeAttachmentAiFinding`: `id`, `kind`, `severity`, `attachmentFilename: String?`, `title`, `detail`, `suggestedFix`
  - `ComposeAttachmentAiFileBrief`: `id`, `originalFilename`, `suggestedInternationalFilename`, `targetSummary`, `backTranslationSummary`, `sizeDisplay`, `securityBadges: [String]`
  - `ComposeAttachmentAiFactGuard`: `expectedCount`, `referencedCount`, `missingFilenames: [String]`, `unmatchedNumbers: [String]`, `isVerified: Bool`
  - `ComposeAttachmentAiAuditReport`: `readinessScore: Int`, `statusBadge: String`, `detectedDraftLanguage: String`, `recommendedTargetLanguage: String`, `findings: [ComposeAttachmentAiFinding]`, `summaryText: String`
  - `ComposeAttachmentAiStudioResult`: `targetLanguage`, `tone`, `coverNoteTarget`, `coverNoteBackTranslation`, `fileBriefs: [ComposeAttachmentAiFileBrief]`, `factGuard: ComposeAttachmentAiFactGuard`, `reasoningTrace: String?`, `glossaryAppliedCount: Int`, `generatedAtTs: Int64`, `isDemoFallback: Bool`
- Create `ComposeAttachmentAiAuditorL10n.swift`:
  - Complete EN (`en`) and Simplified Chinese (`zh-Hans`) lookup dictionaries with 100% key parity for all buttons, pills, severities, tones, drawers, studio sections, tooltips, empty states, and feedback banners.

### 2. Core Engine (`ComposeAttachmentAiAuditorEngine.swift` in `PlumeComposeKit`)
- Implement deterministic pre-send audit (`auditPackage(...) -> ComposeAttachmentAiAuditReport`):
  - Detect draft language via `NaturalLanguage.NLLanguageRecognizer` (fallback heuristic for CJK/ASCII).
  - Scan `composeSubject + "\n" + composeBody` for multilingual attachment cues (`attached`, `attachment`, `enclosed`, `见附件`, `详见附件`, `附件中`, `随信附`, `添付`, `Anhang`, `ci-joint`, `adjunto`) and specific deliverable nouns (`invoice/发票`, `contract/合同`, `quote/报价`, `proposal/方案`, `slide/deck/PPT`, `spreadsheet/表格`) vs. actual attached filenames.
  - Detect internal/unlocalized filenames (`draft`, `final`, `temp`, `copy`, `内部`, `草稿`, `修改`, `副本`, `最终版`) and non-ASCII filenames when target language is English/Latin.
  - Check `budgetReport.tier`, `exceedsStrictProviderAdvisory`, and optional encryption/watermark/EXIF states.
  - Compute deterministic readiness score (`0...100`).
- Implement prompt builder (`buildStudioPrompt(...)`) for `Responses API (/responses)` streaming:
  - Instructs the model to return structured JSON inside a clean block (or resiliently parsed sections) containing `coverNoteTarget`, `coverNoteBackTranslation`, and per-file `suggestedInternationalFilename`, `targetSummary`, `backTranslationSummary`, while preserving active `TranslationGlossaryStore` entries and exact counts/numbers.
- Implement resilient JSON/text parser (`parseStudioResponse(...)`), deterministic Fact Guard (`verifyFactGuard(...)`), FNV-1a 6-hour cache key builder (`cacheKey(...)`), Markdown exporter (`formatMarkdownManifest(...)`), and rich deterministic `--demo` / offline fallback generator (`buildFallbackResult(...)`) that adapts cleanly to both EN and ZH locales and any target language.

### 3. Inline Bar Integration & AI Views (`PlumeComposeUI` + `PlumeApp`)
- Edit `ComposeAttachmentBudgetBarView.swift` (minimal diff, keep ≤ 760 lines):
  - Add optional properties with default `nil` so existing call sites stay source-compatible:
    - `package var store: AppStore? = nil`
    - `package var onInsertCoverNote: ((String) -> Void)? = nil`
  - Change access level of `localeCode`, `isDemoMode`, `effectiveAttachments`, `palette`, `reduceMotion` helpers referenced by the extension from `private` to internal (no line growth).
  - Add `@State var showAiDrawer: Bool = false` and `@State var showAiStudioSheet: Bool = false`.
  - Render `aiAuditorHeaderChip(activeList: activeList, report: report)` inside `headerRowContent`, render `if showAiDrawer { aiAuditorDrawerSection(activeList: activeList, report: report) }` inside `body`, and attach `.sheet(isPresented: $showAiStudioSheet) { aiAuditorStudioSheet(activeList: activeList, report: report) }`.
- Create `ComposeAttachmentBudgetBarView+AiAuditor.swift`:
  - Compact `aiAuditorHeaderChip` capsule (sparkles icon + readiness badge/warning count, responsive for `compact: true/false` in `ViewThatFits`).
  - `aiAuditorDrawerSection` and `aiAuditorStudioSheet` builders.
- Create `ComposeAttachmentAiDrawerView.swift`:
  - Collapsible inline summary strip inside the attachment bar: readiness score pill, top 2–3 multilingual findings with severity colors, quick "Open AI Cover-Note Studio" button, and quick "Insert Quick Manifest" action.
- Create `ComposeAttachmentAiStudioSheetView.swift` (760×580 Atelier sheet):
  - Header with readiness score ring/pill, Demo badge when active, Target Language picker, Tone picker, Glossary Lock toggle, and Regenerate/Cancel Stream buttons.
  - Live streaming preview via `store?.client.aiPolishTextStream(...)` with collapsible `<thinking>` reasoning trace drawer, 6-hour SQLite KV cache lookup/save (`getTranslationCache` / `setTranslationCache`), and automatic fallback when offline or `isDemoMode` without configured API key.
  - Tabbed or split layout showing:
    1. **Pre-Send Audit Findings** (missing references, filename localization advice, size/privacy checks).
    2. **Per-File Bilingual Manifest** (original name → clean international rename suggestion, target-language summary + sender-language back-translation).
    3. **Cover Note & Back-Translation Verification** (side-by-side target language cover note vs. sender back-translation + Fact Guard verification badge).
  - Footer actions: **Insert Target Cover Note into Draft**, **Insert Bilingual Cover Note**, **Copy Markdown Checklist**, and **Done**.
- Edit `ComposeWindowView+Toolbar.swift`:
  - Pass `store: store` and `onInsertCoverNote: { snippet in ... }` into `ComposeAttachmentBudgetBarView(...)` so inserting appends cleanly to `store.composeState.body` with a double newline separator (or sets body if empty).

## Definition of Done
- All new and modified Swift files follow Swift 6 concurrency (`Sendable`, `@MainActor`), zero third-party packages, and explicit module imports (`PlumeModels`, `PlumeAppCore`, `PlumeComposeKit`).
- Every file strictly ≤ 800 lines (`ComposeAttachmentBudgetBarView.swift` ≤ 760 lines).
- EN and ZH-Hans localization keys are 100% symmetric with natural, idiomatic UI copy.
- Works end-to-end both with live Responses API streaming and offline/`--demo` (`PLUME_DEMO_ATTACHMENTS=budget`).
