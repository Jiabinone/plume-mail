# Ticket: ai-workspace-spaces-bilingual-architect-studio-01

## Goal
Build the **AI Bilingual Workspace Space Architect, Cross-Language Policy & Handover Brief Studio** in `PlumeTriageKit` and `PlumeTriageUI`, integrated cleanly into `WorkspaceSpaceStudioSheetView`.

## Strict Fast-Dev Constraints (MUST FOLLOW)
- **极速零编译模式**：严禁编写单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- 专注一次写出高质量、可编译的 Swift 6 生产代码；严禁引入第三方依赖；严禁留假按钮或占位 stub。
- **严守单文件 ≤ 800 行红线**：`WorkspaceSpaceStudioSheetView.swift` 当前已有 **772 行**！编辑时请把 `runExportPanel()` 与 `runImportPanel()` 一并搬迁到 `WorkspaceSpaceStudioSheetView+AiArchitect.swift`（或保持净增量严格 ≤ 15 行），确保 `WorkspaceSpaceStudioSheetView.swift` 最终行数严格 **≤ 760 行**。

## Owned Paths
- `apple/Sources/PlumeTriageKit/WorkspaceSpaceAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/WorkspaceSpaceAiL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/WorkspaceSpaceLanguagePolicyStore.swift` (new)
- `apple/Sources/PlumeTriageKit/WorkspaceSpaceAiEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/WorkspaceSpaceStudioSheetView.swift` (edit, keep ≤ 760 lines)
- `apple/Sources/PlumeTriageUI/Views/WorkspaceSpaceStudioSheetView+AiArchitect.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/WorkspaceSpaceAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/WorkspaceSpaceAiArchitectSheetView.swift` (new)
- `docs/specs/ai-workspace-spaces-bilingual-architect-studio.md` (already written by coordinator)
- `docs/tickets/ai-workspace-spaces-bilingual-architect-studio/01-ai-workspace-spaces-bilingual-architect-studio.md` (already written by coordinator)

## Implementation Plan

### 1. Models, L10n & Policy Store (`PlumeTriageKit`)
- Create `WorkspaceSpaceAiModels.swift` (`public`, `Sendable`, `Codable`, `Equatable`):
  - `WorkspaceSpaceReplyTone`: `.executive`, `.formal`, `.warm`, `.concise`
  - `WorkspaceSpaceLanguagePolicy`: `spaceId`, `defaultTargetLanguage`, `preferredReplyTone`, `autoTranslateListPreviews: Bool`, `glossaryDomainTag: String`, `bilingualNameEn: String`, `bilingualNameZh: String`, `updatedAtTs: Int64`
  - `WorkspaceSpaceAuditSeverity`: `.high`, `.medium`, `.info`
  - `WorkspaceSpaceAuditKind`: `.unassignedAccount`, `.personalWorkMix`, `.emptySpace`, `.duplicateCoverage`, `.missingLanguagePolicy`
  - `WorkspaceSpaceAuditFinding`: `id`, `kind`, `severity`, `spaceId: String?`, `accountId: String?`, `title`, `detail`, `recommendedActionLabel`
  - `WorkspaceSpaceAuditReport`: `hygieneScore: Int`, `totalSpaces: Int`, `coveredAccountCount: Int`, `totalAccountCount: Int`, `policyConfiguredCount: Int`, `findings: [WorkspaceSpaceAuditFinding]`, `summaryText: String`
  - `WorkspaceSpaceAiBlueprint`: `nameEn`, `nameZh`, `iconName`, `colorHex`, `matchedAccountIds: [String]`, `unmatchedAccountHints: [String]`, `focusQuietHint: Bool`, `defaultSignatureHint: String?`, `policy: WorkspaceSpaceLanguagePolicy`, `rationaleTarget: String`, `rationaleBackTranslation: String`, `reasoningTrace: String?`, `isDemoFallback: Bool`
  - `WorkspaceSpaceHandoverBrief`: `targetLanguage`, `briefTargetMarkdown`, `briefBackTranslationMarkdown`, `reasoningTrace: String?`, `verifiedSpaceCount: Int`, `verifiedAccountCount: Int`, `isDemoFallback: Bool`
- Create `WorkspaceSpaceAiL10n.swift`:
  - Full `en` and `zh-Hans` string tables with 100% key parity (header buttons, audit findings, policy badges, quick-start prompts, architect sheet tabs, apply feedback, and demo copy).
- Create `WorkspaceSpaceLanguagePolicyStore.swift`:
  - `@MainActor @Observable public final class WorkspaceSpaceLanguagePolicyStore` with `.shared` singleton, injectable `UserDefaults`, and strict `--demo` in-memory isolation (`syncDemoPolicies(isDemo:spaces:localeCode:)`).
  - CRUD: `policy(for spaceId: String) -> WorkspaceSpaceLanguagePolicy?`, `upsert(_ policy: WorkspaceSpaceLanguagePolicy)`, `remove(spaceId: String)`.

### 2. Core Engine (`WorkspaceSpaceAiEngine.swift` in `PlumeTriageKit`)
- `auditPortfolio(spaces:accounts:rollups:policies:localeCode:) -> WorkspaceSpaceAuditReport`:
  - Detects unassigned accounts, personal+corporate domain mix (`gmail.com`, `icloud.com`, `qq.com`, `163.com`, `outlook.com`, `yahoo.com` mixed with custom work domains), empty spaces, duplicate account-set spaces, and spaces missing a `WorkspaceSpaceLanguagePolicy`.
  - Computes Hygiene Score (`0...100`) and concise EN/ZH portfolio summary.
- `buildBlueprintPrompt(userPrompt:accounts:existingSpaces:outputLanguage:localeCode:) -> String`:
  - Feeds real account IDs/emails/names and existing spaces so the AI strictly references real IDs and proposes a complete bilingual blueprint + language policy.
- `parseBlueprintResponse(raw:accounts:localeCode:) -> WorkspaceSpaceAiBlueprint?`:
  - Resiliently parses JSON (with `<thinking>` extraction), validates `matchedAccountIds` strictly against real `accounts` (moving unknown entries to `unmatchedAccountHints`), validates `iconName` / `colorHex` against safe defaults.
- `buildHandoverBriefPrompt(...)` + `parseHandoverBriefResponse(...)` + FNV-1a 6-hour cache keys + deterministic `--demo`/offline fallback generators (`buildFallbackBlueprint(...)`, `buildFallbackHandoverBrief(...)`).
- `quickPromptTemplates(localeCode:) -> [(title: String, prompt: String)]` (4 practical bilingual presets).

### 3. UI Integration (`PlumeTriageUI`)
- Edit `WorkspaceSpaceStudioSheetView.swift` (keep strictly **≤ 760 lines**):
  - Move `runExportPanel()` and `runImportPanel()` to `WorkspaceSpaceStudioSheetView+AiArchitect.swift` (and remove `private` on state/helpers referenced by the extension: `spaceStore`, `localeCode`, `isDemoActive`, `selectedSpaceId`, `selectedSpace`, `rollupItems`, `palette`, `reduceMotion`, `ensureValidSelection()`, `setFeedback(_:isError:)`, `l(_:)`, `lf(_:_:)`).
  - Add `@State var showAiDrawer: Bool = false` and `@State var showAiArchitectSheet: Bool = false`.
  - Add `aiArchitectHeaderButton` in `headerBar`, `if showAiDrawer { aiAuditDrawerSection }` above the split columns, and `.sheet(isPresented: $showAiArchitectSheet) { aiArchitectSheetContent }`, plus sync `WorkspaceSpaceLanguagePolicyStore.shared.syncDemoPolicies(...)` in `.task`.
- Create `WorkspaceSpaceStudioSheetView+AiArchitect.swift`:
  - Contains `aiArchitectHeaderButton`, `aiAuditDrawerSection`, `aiArchitectSheetContent`, `selectedSpaceLanguagePolicyBanner`, `applyAuditQuickFix(_:)`, `applyAiBlueprint(_:)`, and the relocated `runExportPanel()` / `runImportPanel()`.
- Create `WorkspaceSpaceAiDrawerView.swift`:
  - Compact collapsible inline AI hygiene radar banner displaying Hygiene Score badge, unassigned/mix/policy gap counts, top findings with 1-click quick-fix buttons (assign orphan account / apply default bilingual policy), and "Open AI Space Architect" CTA.
- Create `WorkspaceSpaceAiArchitectSheetView.swift` (780×590 Atelier sheet):
  - Segmented 2-mode workbench:
    1. **NL Space Architect**: Prompt editor + 4 one-click bilingual templates + target language selector + streaming output via `store.client.aiPolishTextStream` (with collapsible `<thinking>` reasoning disclosure & 6h SQLite KV cache) → live Blueprint Preview Card (EN/ZH name, icon/color badge, grounded member accounts, per-space translation/tone/glossary policy, bilingual rationale + back-translation) → **1-Click "Create Space & Apply Policy"** button.
    2. **Cross-Space Audit & Bilingual Handover Brief**: Full audit checklist with 1-click fixes + streaming EN/ZH side-by-side Workspace Operating Handbook with **Copy Markdown Brief**.

## Definition of Done
- Compiles cleanly under Swift 6 with zero third-party packages and explicit imports (`PlumeModels`, `PlumeAppCore`, `PlumeClient`, `PlumeTriageKit`).
- Every file strictly ≤ 800 lines (`WorkspaceSpaceStudioSheetView.swift` ≤ 760 lines).
- EN and ZH-Hans localization keys are 100% symmetric.
- `--demo` mode operates purely in memory without touching `UserDefaults`, displaying rich bilingual blueprints, audit findings, and handover briefs immediately.
