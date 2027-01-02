# Ticket 01: Structured Entity AI Bilingual Decoder & Cross-Language Concierge Studio

## 目标
基于 [spec](../../specs/ai-structured-entity-bilingual-decoder-and-action-studio.md)，在 `PlumePrivacyKit` 与 `PlumePrivacyUI` 中端到端实现阅读器结构化实体卡片（Bill / Parcel / Travel）的 AI 双语条款解码抽屉与跨语言行动工作室。

## 极速零编译模式约束（必须严格遵守）
- **本票处于非验收轮的极速零编译模式**：**严禁**编写单元测试、**严禁**运行 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`。
- 请专注一次性写出高质量、零语法/类型错误、可直接通过 Swift 6 严格并发编译的生产代码。
- 自觉控制每个新增/修改的 `.swift` 文件严格 **≤ 800 行**（`StructuredEntityCardView.swift` 现有 435 行，改动后保持在 ≤ 500 行）。
- 严禁写入任何真实 API Key，严禁留占位 stub 或假按钮。

## 允许修改与新建的文件（strictly owned_paths）
1. `apple/Sources/PlumePrivacyKit/StructuredEntityAiModels.swift`（新建）
2. `apple/Sources/PlumePrivacyKit/StructuredEntityAiL10n.swift`（新建）
3. `apple/Sources/PlumePrivacyKit/StructuredEntityAiEngine.swift`（新建）
4. `apple/Sources/PlumePrivacyUI/Views/StructuredEntityCardView.swift`（轻量集成）
5. `apple/Sources/PlumePrivacyUI/Views/StructuredEntityCardView+AiDecoder.swift`（新建）
6. `apple/Sources/PlumePrivacyUI/Views/StructuredEntityAiDrawerView.swift`（新建）
7. `apple/Sources/PlumePrivacyUI/Views/StructuredEntityAiStudioSheetView.swift`（新建）
8. `docs/specs/ai-structured-entity-bilingual-decoder-and-action-studio.md`（已由主控落盘，可按实现细节微调同步）
9. `docs/tickets/ai-structured-entity-bilingual-decoder-and-action-studio/01-ai-structured-entity-bilingual-decoder-and-action-studio.md`（本票）

## 实现步骤

### Step 1: `PlumePrivacyKit` 模型、L10n 与引擎
- **`StructuredEntityAiModels.swift`**：
  - 定义 `StructuredEntityAiLanguage`（`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`）、`StructuredEntityActionIntent`（按 `.bill` / `.parcel` / `.travel` 提供 3 个专属意图，共 9 个枚举值）、`StructuredEntityRiskLevel`、`StructuredEntityBilingualField`、`StructuredEntityCatchItem`、`StructuredEntityFactGuardReport`、`StructuredEntityAiDecodeResult`、`StructuredEntityAiDraftResult`。
  - 所有对外跨模块类型/属性/构造器声明 `public` 与 `Sendable`（可持久化结构同时遵循 `Codable`）。
- **`StructuredEntityAiL10n.swift`**：
  - 提供 `public enum StructuredEntityAiL10n: Sendable`，实现 `string(_ key: String, localeCode: String)` 与 `resolvedLocaleCode(from:)`，包含完整 EN 与 `zh-Hans` 键值且 100% 键集合对称。
- **`StructuredEntityAiEngine.swift`**：
  - 实现 `inferSourceLanguage(subject:body:entity:)`、`extractLockedFacts(from:)`、`evaluateFactGuard(lockedFacts:against:)`、`buildTranslationGlossary(for:)`、`cacheKey(entityId:targetLanguage:userLocaleCode:)`、`draftCacheKey(entityId:intent:targetLanguage:userLocaleCode:)`、`buildHeuristicDecode(...)`、`buildHeuristicActionDraft(...)` 与 `buildMarkdownExport(...)`。
  - 结合 `BillEntity`、`ParcelEntity`、`TravelEntity` 的真实字段（参考 `StructuredEntityExtractor.swift` 中的精确字段名：`merchant`, `formattedAmount`, `copyableAmount`, `currency`, `invoiceNumber`, `dateText`, `status`, `carrier`, `trackingNumber`, `etaText`, `mode`, `code`, `route`, `departureText`, `pnr`）生成具体且无占位符的双语解码、隐性风险/截止日提示和 7 语种行动草稿。

### Step 2: `PlumePrivacyUI` 视图与实时 AI 编排
- **`StructuredEntityCardView.swift`**：
  - 新增 `@Environment(\.openWindow) var openWindow` 以及轻量 `@State`（当前展开解码的 `expandedAiEntityIds: Set<String>`、解码结果缓存表 `aiDecodeByEntityId: [String: StructuredEntityAiDecodeResult]`、加载集合 `loadingAiEntityIds: Set<String>`、目标语种表 `aiTargetLangByEntityId: [String: StructuredEntityAiLanguage]`、双语副译开关 `showAiSecondaryBilingual: Bool`、工作室弹窗目标 `studioTargetEntity: StructuredEntity?`）。
  - 在卡片底部操作区挂载 `aiDecoderFooterBar(for: entity)`（不要挤占卡片标题行，防止窄窗截断），并在展开时展示 `aiDecoderInlineSection(for: entity)`，在根视图挂载 `.sheet(item: $studioTargetEntity)` 打开 `StructuredEntityAiStudioSheetView`。
- **`StructuredEntityCardView+AiDecoder.swift`**：
  - 实现真实 AI 编排：
    1. 先查 `store.client.getTranslationCache(key:)`；若命中且非离线降级（或 AI 未启用）直接渲染。
    2. 若 `store.settings.ai.enabled` 为真，使用 `StructuredEntityAiEngine.buildTranslationGlossary(for:)` 锁定发票号/运单号/航班号/PNR，调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 获取真实大模型译文与双语行动草稿，执行 `evaluateFactGuard` 核验后写入 `store.client.setTranslationCache(key:contentJson:)`。
    3. 若 AI 关闭、离线或调用报错，优雅回退至 `buildHeuristicDecode` / `buildHeuristicActionDraft` 并保留清晰提示。
  - 实现 `openActionDraftInCompose(subject:body:targetLanguage:recipient:)`：写入 `store.composeState`（设置 `to`（若非空）、`subject`、`body`、`suggestedTranslateLanguage`）并调用 `openWindow(id: "compose")`。
- **`StructuredEntityAiDrawerView.swift`** 与 **`StructuredEntityAiStudioSheetView.swift`**：
  - 遵循 Plume Atelier 设计语言（`PlumeMetrics`, `palette`, `PlumeMotion`, `accessibilityReduceMotion`）。
  - 布局自适应：在常规窗口与深/浅色模式下均无标题/副标题截断，关键编号使用 `.font(.system(.caption, design: .monospaced))`，Fact-Guard 锚点核验结果清晰直观。
  - 在 `--demo` 模式下即开即用，支持切换意图、切换目标语种、切换双语核验、复制 Markdown 与一键转入 Compose。

## 完成定义（Definition of Done）
- 所有 7 个 Swift 文件结构清晰、类型与导入完整（注意在 `PlumePrivacyUI` 中显式 `import PlumeClient`, `import PlumeModels`, `import PlumeAppCore`, `import PlumePrivacyKit`, `import SwiftUI`），单文件均 ≤ 800 行。
- EN / ZH 文案 100% 对称，无未本地化硬编码字符串。
- 在 `--demo` 与真实 AI 启用状态下均有完整闭环，无死按钮或占位代码。
