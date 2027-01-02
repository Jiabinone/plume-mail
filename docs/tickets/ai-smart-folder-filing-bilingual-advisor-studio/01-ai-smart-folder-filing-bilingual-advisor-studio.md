# Ticket 01: AI Smart Folder Filing & Cross-Language Taxonomy Advisor Studio

- **ID**: `ai-smart-folder-filing-bilingual-advisor-studio-01`
- **Spec**: `docs/specs/ai-smart-folder-filing-bilingual-advisor-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths
- `apple/Sources/PlumeTriageKit/SmartFolderFilingAiModels.swift`
- `apple/Sources/PlumeTriageKit/SmartFolderFilingAiL10n.swift`
- `apple/Sources/PlumeTriageKit/SmartFolderFilingAiEngine.swift`
- `apple/Sources/PlumeTriageUI/Views/SmartFolderFilingAiButtonView.swift`
- `apple/Sources/PlumeTriageUI/Views/SmartFolderFilingAiStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`

## Implementation Checklist
1. **Models (`SmartFolderFilingAiModels.swift`)**:
   - Define `SmartFolderFilingMode`, `SmartFolderCandidate`, `SmartFolderRecommendation`, `SmartFolderMissingGapProposal`, `SmartFolderAutoRuleDraft`, `SmartFolderFilingReport`, `SmartFolderBatchFilingItem`, and `SmartFolderFilingSource` (`public`, `Sendable`, `Codable`, `Identifiable`, `Equatable`).
   - Implement `SmartFolderAutoRuleDraft.toMailRule(accountId:)` constructing a valid `MailRule` with `.fromDomain`/`.subject` `RuleCondition`s and `RuleAction(kind: .moveToFolder, value: targetFolderPath)`.
2. **Localization (`SmartFolderFilingAiL10n.swift`)**:
   - Implement complete symmetric `en` and `zh-Hans` dictionaries (`public enum SmartFolderFilingAiL10n`) with `string(_:localeCode:)` and `format(_:localeCode:_:)`.
3. **AI & Heuristic Engine (`SmartFolderFilingAiEngine.swift`)**:
   - Build candidate folder list from `[FolderInfo]` (filtering by `accountId`, excluding Trash/Spam/Drafts as primary targets unless explicitly matched; injecting realistic multilingual enterprise folders in `--demo` mode when real folders are minimal).
   - Provide `buildSingleFilingPrompt(...)`, `parseSingleFilingResponse(...)`, `buildBatchFilingPrompt(...)`, `parseBatchFilingResponse(...)` with strict JSON fence stripping and candidate-path validation so AI cannot hallucinate nonexistent target paths.
   - Provide deterministic multilingual local fallback (`fallbackSingleReport` / `fallbackBatchItems`) + rich `--demo` bilingual fixture.
4. **UI Trigger & Studio Sheet (`PlumeTriageUI/Views/`)**:
   - `SmartFolderFilingAiButtonView.swift`: `package struct SmartFolderFilingAiButtonView` wrapping `PlumeIconButton(systemImage: "folder.badge.gearshape", ...)` and presenting `SmartFolderFilingAiStudioSheetView`.
   - `SmartFolderFilingAiStudioSheetView.swift`: Atelier-styled `780×580` sheet calling `store.client.aiCompleteText(system:prompt:scenario:"triage", outputLanguage:..., responseFormat:"json")` with loading/error/fallback states, Top-3 recommendation cards + one-click `store.moveMessages([detail.summary], toFolder:)`, missing-folder proposal card, one-click `store.saveMailRule(draft.toMailRule(...))` auto-rule card, and Batch Inbox Filing tab with checkboxes + grouped `store.moveMessages(..., toFolder:)`.
5. **Minimal Mount (`MessageDetailView+Toolbar.swift`)**:
   - Import `PlumeTriageUI` (if not already imported) and mount `SmartFolderFilingAiButtonView(store: store, detail: detail)` inside `detailActionOrganization(_ detail: MessageDetail)` for non-draft messages (≤ 15 lines added).

## Zero-Compile Fast Mode Rules (Mandatory)
- **严禁编写单元测试文件**，**严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
- 确保所有 Swift 6 语法、模块 `import`、`package`/`public` 权限修饰符与现有 `AppStore` / `PlumeModels` API 100% 精确对齐，单文件严格 ≤ 800 行，所有文案 EN/ZH 100% 对称，`--demo` 模式下点击即可立即可视化体验。
