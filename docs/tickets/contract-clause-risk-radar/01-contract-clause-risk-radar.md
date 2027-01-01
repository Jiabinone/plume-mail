# Ticket: contract-clause-risk-radar-01

## 目标
端到端实现「合同与条款风险雷达工坊（Contract & Terms Clause Risk Radar）」，包含 `PlumeModels` 纯 Swift 双语检测引擎与持久化、`PlumeApp` 阅读器横幅/附件中心按钮与 `820×600` Atelier 审查弹窗、`--demo` 演示样本、100% EN/ZH 双语键对齐及完整单元测试。

## 允许修改的路径（Owned Paths）
- `apple/Sources/PlumeModels/ContractClauseModels.swift`（新建）
- `apple/Sources/PlumeModels/ContractClauseEngine.swift`（新建）
- `apple/Sources/PlumeModels/ContractClauseStore.swift`（新建）
- `apple/Sources/PlumeModels/ContractClauseL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ContractClauseBannerView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ContractClauseRadarSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`（最小 ~15 行挂载）
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift`（最小 ~15 行挂载）
- `apple/Tests/PlumeModelsTests/ContractClauseRadarTests.swift`（新建）

## 实施清单
1. **模型与双语字典（`PlumeModels`）**：
   - 在 `ContractClauseModels.swift` 定义 `ClauseRiskCategory`、`ClauseSeverity`、`ContractClauseFinding`、`ContractDeadlineHint`、`ContractDocumentType`、`ContractDocumentSource`、`ContractRiskReport`、`ContractReviewRecord`。
   - 在 `ContractClauseL10n.swift` 完整编写 `en` 与 `zh-Hans` 双语字典（含 7 类条款的标题、通俗风险解释、谈判追问话术模板及 UI 全量文案），确保键名与格式占位符 100% 一致。
2. **检测引擎与持久化（`PlumeModels`）**：
   - 在 `ContractClauseEngine.swift` 实现 HTML/引用块/签名清洗、`looksLikeContractDocument` 前置门控、7 类中英条款规则提取（稳定 `id`、原文摘录、上下句与行号）、截止期/通知窗解析、A–F 评级与分数算法、谈判追问草稿构建、Markdown/JSON 报告导出及 `demoShowcaseReport(localeCode:)` 示例。
   - 在 `ContractClauseStore.swift` 实现按 `sourceKey` 持久化的已确认条款 ID 与审阅备注（`UserDefaults` JSON 注入测试 suite；`isDemoMode == true` 时纯内存隔离）。
3. **SwiftUI 界面与最小接线（`PlumeApp`）**：
   - 新建 `ContractClauseBannerView.swift`：仅在检测命中或 `--demo` 启用时展示紧凑 Atelier 横幅（评级徽章、严重度计数、最近通知期限、「审查条款」按钮），遵守 `PlumeMotion` 与 `accessibilityReduceMotion`。
   - 新建 `ContractClauseRadarSheetView.swift`：`820×600` 原生 Sheet，含评级 Hero、期限条、严重度/类别筛选 + 搜索、可展开条款卡片（高亮摘录、解释、标记已审、复制追问话术）、底栏复制谈判要点/复制 Markdown/导出 `.md` 与 `.json`（`NSSavePanel`），以及本地启发式免责提示。
   - 在 `MessageDetailView.swift` 卡片栈以 ≤15 行增量挂载 `ContractClauseBannerView`（`isDraftDetail(detail)` 时跳过）。
   - 在 `AttachmentsHubView+Detail.swift` 针对 PDF/TXT/MD/RTF 附件以 ≤15 行增量增加「条款雷达」按钮并弹出 `ContractClauseRadarSheetView`（复用 `PDFKit` 读取本地缓存文本，无第三方依赖）。
4. **单元测试（`PlumeModelsTests`）**：
   - 编写 `ContractClauseRadarTests.swift` 覆盖：7 类中英规则命中、普通邮件零误报、HTML/引用剥离、通知期限解析、A–F 评分边界、Store 读写与 demo 隔离、谈判回复与 Markdown/JSON 导出、L10n EN/ZH 100% 键与占位符对称性。

## 验收标准
- `bash scripts/check-file-lines.sh` 通过（所有生产文件 ≤ 800 行，测试文件 ≤ 1,000 行）。
- `swift test --package-path apple --disable-xctest --filter ContractClauseRadarTests` 全绿。
- `swift build --package-path apple --disable-index-store` 编译零错误。
- 无新增第三方 Swift 依赖，无任何假按钮或死入口。
- EN/ZH 文案与占位符 100% 对齐，`--demo` 模式下严格不写用户真实 `UserDefaults`。
