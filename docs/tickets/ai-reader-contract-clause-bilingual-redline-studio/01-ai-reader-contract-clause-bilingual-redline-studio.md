# Ticket 01: Reader AI Contract & Terms Clause Bilingual Risk Decoder & Redline Negotiation Studio

- **ID**: `ai-reader-contract-clause-bilingual-redline-studio-01`
- **Spec**: `docs/specs/ai-reader-contract-clause-bilingual-redline-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths
- `apple/Sources/PlumeReaderKit/ContractRedlineAiModels.swift`
- `apple/Sources/PlumeReaderKit/ContractRedlineAiL10n.swift`
- `apple/Sources/PlumeReaderKit/ContractRedlineAiEngine.swift`
- `apple/Sources/PlumeReaderUI/Views/ContractRedlineAiBannerView.swift`
- `apple/Sources/PlumeReaderUI/Views/ContractRedlineAiStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift`

## Implementation Checklist
1. **Models (`ContractRedlineAiModels.swift`)**:
   - Define `ContractClauseDimension` (7 cases), `ContractClauseRiskLevel` (4 cases), `ContractNegotiationStance` (3 cases), `ContractFactGuardStatus`, `ContractClauseAiFinding`, `ContractDeadlineMilestone`, `ContractRedlineAiReport`, `ContractCounterProposalDraft`, and `ContractSignalDetection` (`public`, `Sendable`, `Codable`, `Identifiable`, `Equatable`).
2. **Localization (`ContractRedlineAiL10n.swift`)**:
   - Implement symmetric `en` and `zh-Hans` dictionaries covering all banner badges, 7 dimensions, 4 risk levels, 3 stances, fact-guard indicators, counter-proposal actions, legal disclaimer footer, and accessibility labels.
3. **Engine (`ContractRedlineAiEngine.swift`)**:
   - Implement `detectSignal(subject:body:isDemo:)` for zero-noise contract/terms detection (including a rich cross-border SaaS MSA / Auto-Renewal demo trigger & realistic bilingual demo fixture in `--demo` mode).
   - Implement `buildAuditPrompt(...)`, `parseAuditResponse(...)`, deterministic `applyFactGuard(to:sourceText:)` verifying extracted monetary amounts, percentages, and notice-day windows against raw email text, plus `buildCounterProposalPrompt(...)`, `parseCounterProposalResponse(...)`, `buildMarkdownBrief(...)`, and deterministic local fallback methods.
4. **Banner & Studio Sheet (`PlumeReaderUI/Views/`)**:
   - `ContractRedlineAiBannerView.swift`: `package struct ContractRedlineAiBannerView` accepting `store`, `detail`, and `onOpenReplyDraft: (String, String, TranslationTargetLanguage?) -> Void`; renders a sleek compact Atelier pill/banner only when contract signals exist (or demo contract email) and presents `ContractRedlineAiStudioSheetView`.
   - `ContractRedlineAiStudioSheetView.swift`: `860×640` sheet invoking `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")` for clause audit & counter-proposal generation, featuring A–F risk hero, severity/dimension filters, expandable bilingual clause redline cards with fact-guard badges and selection toggles, side-by-side target-language counter-proposal + native back-translation panel, Copy Markdown Brief, and one-click "Open in Reply Composer".
5. **Minimal Mount (`MessageDetailView+Header.swift`)**:
   - Import `PlumeReaderUI` (and `PlumeReaderKit` if needed) and mount `ContractRedlineAiBannerView` at the bottom of `detailHeader(_ detail: MessageDetail)` (non-draft messages only, ≤ 18 lines added), forwarding `onOpenReplyDraft` to `store.prepareReply(detail: detail, replyAll: false)`, setting `store.composeState.subject` / `body` (preserving reply signature via `ComposeSignatureHelper`), and `openWindow(id: "compose")`.

## Zero-Compile Fast Mode Rules (Mandatory)
- **严禁编写单元测试文件**，**严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
- 确保所有 Swift 6 语法、模块 `import`、`package`/`public` 权限修饰符准确无误，单文件严格 ≤ 800 行，EN/ZH 100% 对称，`--demo` 模式下可直接点开完整双语红线工作室。
