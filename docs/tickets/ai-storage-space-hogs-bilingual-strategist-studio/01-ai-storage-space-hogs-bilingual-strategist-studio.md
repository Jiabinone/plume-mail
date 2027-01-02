# Ticket: ai-storage-space-hogs-bilingual-strategist-studio-01

## Goal
在 `StorageSpaceHogsCardView` 中实现「大空间占用邮件 AI 双语价值评估与安全释存策略工作室」，让用户在执行本地缓存释存前能一眼看清跨语种大邮件的离线业务价值、避免误释合同/发票缓存，并支持一键安全释存与 7 语种存储治理简报导出。

## Spec Reference
- `docs/specs/ai-storage-space-hogs-bilingual-strategist-studio.md`

## Owned Paths (Strict)
仅允许创建或修改以下文件，严禁触碰任何其他路径（尤其是 `DuplicateCleaner*`、`StorageAndSyncHealthView.swift`、`PlumeModels`、`PlumeAppCore`）：
- `apple/Sources/PlumePrivacyKit/StorageSpaceHogsAiModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/StorageSpaceHogsAiEngine.swift` (new)
- `apple/Sources/PlumePrivacyKit/StorageSpaceHogsAiL10n.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/StorageSpaceHogsCardView.swift` (modify)
- `apple/Sources/PlumePrivacyUI/Views/StorageSpaceHogsCardView+AiStrategist.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/StorageSpaceHogsAiDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/StorageSpaceHogsAiStudioSheetView.swift` (new)

## Implementation Checklist
1. **领域模型 (`StorageSpaceHogsAiModels.swift`)**
   - 仅 `import Foundation` 与 `import PlumeModels`，所有类型声明 `public` 且满足 `Sendable & Codable & Equatable`。
   - 定义 `StorageHogRetentionVerdict`（`safeToEvictNow`、`archiveBeforeEvict`、`keepOfflineCritical`、`reviewLargeAttachments`）、`StorageHogMessageFinding`（含 `messageId`、`originalSubject`、`translatedSubject`、`sourceLanguage`、`senderDisplay`、`totalBytes`、`attachmentBytes`、`attachmentCount`、`verdict`、`rationale`、`recommendedAction`）、`StorageHogSenderAdvice`、`StorageHogFactCheck`（核验匹配条目数、总字节数与安全可回收字节数）、`StorageSpaceHogsAiReport`、`StorageHogExportLanguage`（`zhHans`/`en`/`ja`/`ko`/`de`/`fr`/`es`）。
2. **领域引擎 (`StorageSpaceHogsAiEngine.swift`)**
   - 实现 FNV-1a 64-bit 缓存键计算与 6 小时 TTL JSON 编解码（缓存键包含 `report` 邮件/发件人指纹、`localeCode` 与传入的 `glossaryFingerprint: String`）。
   - 实现 `analyzeLocally(report:localeCode:isDemo:)` 确定性启发式分析：识别合同/发票/税务/法务/签字等高价值关键词（多语种：EN/ZH/JA/DE/FR）标记为 `keepOfflineCritical`，营销/newsletter/digest/promo 标记为 `safeToEvictNow`，大附件交付物标记为 `archiveBeforeEvict` 或 `reviewLargeAttachments`，并生成发件人治理建议。
   - 实现 Responses API 提示词构造（`buildPrompt`）与容错 JSON 解析器（`parseAiResponse`），强制通过 `applyFactGuard` 将 `messageId`、`totalBytes`、`attachmentBytes`、`attachmentCount` 与汇总安全可回收字节数严格对齐真实 `StorageSpaceHogsReport`。
   - 实现 7 语种 Markdown 清理简报生成器 `renderExportMarkdown(report:language:selectedEvictIds:)` 与高质量 EN/ZH `--demo` 多语种演示数据工厂 `demoReport(for:localeCode:)`。
3. **双语本地化 (`StorageSpaceHogsAiL10n.swift`)**
   - 提供 100% EN / ZH-Hans 键对称的 `string(_:localeCode:)` 与 `format(_:localeCode:_:)`，覆盖所有判定标签、按钮、KPI、Fact Guard 徽章、空态/错误态与导出提示。
4. **Card 轻量挂载与异步编排 (`StorageSpaceHogsCardView.swift` + `StorageSpaceHogsCardView+AiStrategist.swift`)**
   - 在 `StorageSpaceHogsCardView.swift` 添加 `import PlumePrivacyKit`，将原 `private` 中需要被同文件模块 extension 访问的状态与方法（如 `report`、`evictingIds`、`isBulkEvicting`、`localeCode`、`performEviction(messageIds:)`）调整为 `internal`（注意保持文件 ≤ 520 行，严禁膨胀）。
   - 在 `StorageSpaceHogsCardView` 头部/摘要区增加不挤压标题的紧凑 `AI Strategist` 切换按钮与可折叠 `StorageSpaceHogsAiDrawerView` 插槽，并绑定 Safe-Only 释存确认弹窗与 `StorageSpaceHogsAiStudioSheetView` 弹窗。
   - 在 `StorageSpaceHogsCardView+AiStrategist.swift` 实现缓存优先加载、实时调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（传入 `TranslationGlossaryStore.shared.rpcGlossaryParams`）、6h SQLite KV 缓存读写（demo 模式跳过持久化）、Safe-Only 释存执行及 `--demo` 自动降级。
5. **UI 组件 (`StorageSpaceHogsAiDrawerView.swift` + `StorageSpaceHogsAiStudioSheetView.swift`)**
   - 使用 `PlumeMetrics`、`PlumeTypography`、`PlumeMotion`、`@Environment(\.plumePalette)` 保持 Plume Atelier 原生质感，注意长标题与操作按钮合理换行或分层，避免默认宽度下截断。
   - `StorageSpaceHogsAiDrawerView` 展示核心 KPI 胶囊、Fact Guard 状态、前若干关键发现双语对照与 `Evict AI-Safe Only` / `Open Strategy Studio` 按钮。
   - `StorageSpaceHogsAiStudioSheetView`（780×580）实现：KPI 顶栏、邮件评估 / 发件人治理 / 7 语种简报导出三视角切换、判定筛选胶囊、逐封勾选覆写与单封释存、以及 Markdown 一键复制（含复制成功反馈）。

## Strict Mode Guardrails (极速零编译模式)
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、行数红线与实景 AI/UI 验收将在每 3 轮的验收轮集中执行）。
- 严格自查 Swift 6 并发与访问修饰符（`public`/`package`/`internal`）、显式 `import`（不依赖 `@_exported`）、单文件 ≤ 800 行、EN/ZH 字典键 100% 对称、绝不出现真实 API Key 或假按钮 stub。
