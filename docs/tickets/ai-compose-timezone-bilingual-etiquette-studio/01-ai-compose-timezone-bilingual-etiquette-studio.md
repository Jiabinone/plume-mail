# Ticket 01: Compose Recipient Timezone AI Cross-Cultural Etiquette & Bilingual Send-Window Studio

## 目标
基于 [spec](../../specs/ai-compose-timezone-bilingual-etiquette-studio.md)，在 `PlumeComposeKit`、`PlumeComposeUI` 及 `ComposeWindowView+Header.swift` 中端到端实现写信跨时区礼仪 AI 双语发信时机策略与文化措辞工作室。

## 极速零编译模式约束（必须严格遵守）
- **本票处于非验收轮的极速零编译模式**：**严禁**编写单元测试、**严禁**运行 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`。
- 请专注一次性写出高质量、可直接通过 Swift 6 严格并发编译的生产代码。
- **关键行数红线提醒**：`ComposeRecipientTimezoneStripView.swift` 当前已有 **774 行**！在本票中对其净增**必须控制在 ≤ 15 行**（确保文件总行数严格 ≤ 795 行），把所有 AI 编排逻辑、按钮/抽屉/弹窗辅助方法全部放在 `ComposeRecipientTimezoneStripView+AiAdvisor.swift` 中！所有新文件与 `ComposeWindowView+Header.swift` 均严格 ≤ 800 行。
- 严禁写入任何真实 API Key，严禁留占位 stub 或假按钮。

## 允许修改与新建的文件（strictly owned_paths）
1. `apple/Sources/PlumeComposeKit/ComposeTimezoneAiModels.swift`（新建）
2. `apple/Sources/PlumeComposeKit/ComposeTimezoneAiL10n.swift`（新建）
3. `apple/Sources/PlumeComposeKit/ComposeTimezoneAiEngine.swift`（新建）
4. `apple/Sources/PlumeComposeUI/Views/ComposeRecipientTimezoneStripView.swift`（极简挂载，总行数 ≤ 795）
5. `apple/Sources/PlumeComposeUI/Views/ComposeRecipientTimezoneStripView+AiAdvisor.swift`（新建）
6. `apple/Sources/PlumeComposeUI/Views/ComposeTimezoneAiDrawerView.swift`（新建）
7. `apple/Sources/PlumeComposeUI/Views/ComposeTimezoneAiStudioSheetView.swift`（新建）
8. `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`（轻量传参接入）
9. `docs/specs/ai-compose-timezone-bilingual-etiquette-studio.md`（已由主控落盘，可按实现同步）
10. `docs/tickets/ai-compose-timezone-bilingual-etiquette-studio/01-ai-compose-timezone-bilingual-etiquette-studio.md`（本票）

## 实现步骤

### Step 1: `PlumeComposeKit` 模型、L10n 与跨文化策略引擎
- 先阅读 `RecipientTimezoneModels.swift` 与 `RecipientTimezoneEngine.swift` 确认既有公开类型与字段名（如 `RecipientTimezoneEvaluation`, `RecipientLocalClockState`, `RecipientTimezoneStatus` 等）。
- **`ComposeTimezoneAiModels.swift`**：
  - 定义 `ComposeTimezoneAiLanguage`（`.auto` + 7 语种：`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`）、`ComposeTimezoneEtiquetteTone`、`ComposeTimezonePlacement`、`ComposeTimezoneTimingVerdict`、`ComposeTimezoneWindowOption`、`ComposeTimezoneCulturalNote`、`ComposeTimezoneFactGuardReport`、`ComposeTimezoneAiAdvisory`。
  - 全部声明 `public` + `Sendable`（持久化结构体同时遵循 `Codable`）。
- **`ComposeTimezoneAiL10n.swift`**：
  - 实现 `public enum ComposeTimezoneAiL10n: Sendable`，EN 与 `zh-Hans` 双语键 100% 对称。
- **`ComposeTimezoneAiEngine.swift`**：
  - 实现 `inferRecipientLanguage(from:)`、`detectUrgencyHint(subject:body:)`、`computeRecommendedWindows(from:referenceDate:localeCode:)`、`buildHeuristicAdvisory(...)`、`buildTranslationGlossary(from:)`、`evaluateFactGuard(anchors:against:)` 与 `cacheKey(...)`。
  - 为东京/首尔/柏林/巴黎/马德里/伦敦/旧金山/新加坡/上海等主流跨国区域提供具体、真实、有价值的商务沟通礼仪要点与 7 语种地道开场/结尾措辞及母语回译核验。

### Step 2: `PlumeComposeUI` 视图与实时 AI 编排
- **`ComposeRecipientTimezoneStripView.swift`**（严格保持 ≤ 795 行）：
  - 若需腾出空间，可把原有私有辅助视图（或新增 AI 参数初始化默认赋值）保持最精简写法；在 `init` 增加带默认值的 `store: AppStore? = nil`, `composeSubject: String = ""`, `composeBody: String = ""`, `onInsertCourtesyNote: ((String, ComposeTimezonePlacement) -> Void)? = nil`。
  - 将需要跨 extension 访问的属性（如 `palette`, `reduceMotion`, `evaluation`, `nowTick` 以及少量新增 AI `@State`）设为 internal（去掉 `private`）。
  - 在条带操作区域放一个调用 `aiEtiquetteTriggerButton`，在主容器下方放 `aiEtiquetteDrawerContainer`，在根视图挂 `.sheet(isPresented: $showAiEtiquetteStudio) { aiEtiquetteStudioSheet }`。
- **`ComposeRecipientTimezoneStripView+AiAdvisor.swift`**：
  - 实现 `aiEtiquetteTriggerButton`、`aiEtiquetteDrawerContainer`、`aiEtiquetteStudioSheet`、`runAiEtiquetteAdvisor(forceRefresh:)`。
  - 在 `runAiEtiquetteAdvisor` 中：先生成确定性基线 → 若 `store?.settings.ai.enabled == true`，先查 `store.client.getTranslationCache`，未命中则用 `buildTranslationGlossary` 锁定时区/时间锚点并调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 获取真实大模型自然礼貌措辞与回译核验，校验 Fact-Guard 后写回 `setTranslationCache`；离线或失败时优雅回退。
  - 实现一键排程 (`onScheduleAt(option.targetDate)`) 与一键插入草稿 (`onInsertCourtesyNote?(text, placement)`)。
- **`ComposeTimezoneAiDrawerView.swift`** 与 **`ComposeTimezoneAiStudioSheetView.swift`**：
  - 遵循 Plume Atelier 风格，确保头部与操作条合理折行不截断，关键时区与时间使用等宽字体，支持 `--demo` 模式下即刻体验多区域（如东京+伦敦+旧金山）分析。

### Step 3: `ComposeWindowView+Header.swift` 无损接入
- 在 `ComposeWindowView+Header.swift` 调用 `ComposeRecipientTimezoneStripView(...)` 处传入 `store: store`, `composeSubject: store.composeState.subject`, `composeBody: store.composeState.body`，并实现 `onInsertCourtesyNote`：
  - 使用 `ComposeSignatureHelper`（与文件上方 `ComposeIdentityBannerView` 相同模式）在保留活动签名的前提下将措辞前插到段首或后附到正文末尾，随后置 `draftSaved = false` 并调用 `scheduleDraftAutosave()`。

## 完成定义（Definition of Done）
- 所有 8 个 Swift 文件导入与类型完整（注意 `PlumeComposeUI` 中显式 `import PlumeClient`, `import PlumeModels`, `import PlumeAppCore`, `import PlumeComposeKit`, `import SwiftUI`），单文件均严格 ≤ 800 行（特别核对 `ComposeRecipientTimezoneStripView.swift` ≤ 795 行）。
- EN/ZH 文案 100% 键对称。
- `--demo` 与真实 AI 通道下均能完成跨文化礼仪分析、最佳发信窗口一键排程、双语礼貌措辞回译核验与无损插入草稿闭环。
