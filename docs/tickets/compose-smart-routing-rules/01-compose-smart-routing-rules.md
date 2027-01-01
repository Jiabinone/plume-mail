# Ticket: compose-smart-routing-rules-01

## 目标
端到端实现「写信智能路由规则工坊（Compose Smart Routing Rules Studio）」，包含 `PlumeModels` 规则匹配/幂等应用引擎与持久化、`PlumeApp` 写信窗按需建议条（无命中零占位）+ 设置→规则入口卡片 + `760×580` Atelier 工坊弹窗、`--demo` 示例与完整单元测试。

## 允许修改的路径（Owned Paths）
- `apple/Sources/PlumeModels/ComposeRoutingModels.swift`（新建）
- `apple/Sources/PlumeModels/ComposeRoutingEngine.swift`（新建）
- `apple/Sources/PlumeModels/ComposeRoutingStore.swift`（新建）
- `apple/Sources/PlumeModels/ComposeRoutingL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeRoutingSuggestionBarView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeRoutingStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeRoutingSettingsCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`（最小 ~20 行挂载）
- `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`（最小 ~4 行挂载）
- `apple/Tests/PlumeModelsTests/ComposeRoutingRulesTests.swift`（新建）

## 实施清单
1. **模型与双语字典（`PlumeModels`）**：
   - 在 `ComposeRoutingModels.swift` 定义匹配字段/操作符、`ComposeRoutingRule`、`ComposeRoutingDraftInput`、`ComposeRoutingSuggestion`、`ComposeRoutingEvaluation`、`ComposeRoutingApplyResult`。
   - 在 `ComposeRoutingL10n.swift` 编写 100% 对齐的 `en` 与 `zh-Hans` 双语字典。
2. **核心引擎与持久化（`PlumeModels`）**：
   - 在 `ComposeRoutingEngine.swift` 实现多收件人安全解析、规范化域名/邮箱/主题匹配、幂等 diff 计算、多规则优先级与 `From` 冲突检测、`apply(suggestions:to:)` 纯函数、3 条内置模板、JSON 导入/导出编解码与 `--demo` 示例规则。
   - 在 `ComposeRoutingStore.swift` 实现 `UserDefaults` JSON 持久化（支持测试 suite 注入与 `--demo` 内存隔离）、CRUD、启停切换、优先级上移/下移、去重合并导入。
3. **SwiftUI 界面与最小接线（`PlumeApp`）**：
   - 新建 `ComposeRoutingSuggestionBarView.swift`：仅在存在待应用建议时渲染紧凑 Atelier 建议条（无命中返回 `EmptyView()`，不占写信窗空行），支持「应用」、「全部应用」、「管理规则」、「忽略」与 `From` 冲突提示。
   - 在 `ComposeWindowView+Header.swift` 紧随 `ComposeIdentityBannerView` 挂载建议条；应用回调正确更新 `accountId`、`cc`、`bcc`（非空时置 `showBccField = true`）、`subject` 并触发 `scheduleDraftAutosave()`。
   - 新建 `ComposeRoutingSettingsCardView.swift` 与 `ComposeRoutingStudioSheetView.swift`（`760×580`），含规则列表、启停与调序、规则编辑器、实时命中演练器、起始模板库与 JSON 导入/导出（`NSOpenPanel`/`NSSavePanel`）。
   - 在 `SettingsView+Rules.swift` 以 ≤4 行挂载 `ComposeRoutingSettingsCardView(store: store)`。
4. **单元测试（`PlumeModelsTests`）**：
   - 编写 `ComposeRoutingRulesTests.swift` 覆盖地址解析、全部匹配模式、幂等防重复应用、冲突检测与优先级、Store 增删改调序/合并与 demo 隔离、JSON 往返及 L10n EN/ZH 对称性。

## 验收标准
- `bash scripts/check-file-lines.sh` 通过（生产 ≤ 800 行，测试 ≤ 1,000 行；`ComposeWindowView+Header.swift` 仍远低于 800 行）。
- `swift test --package-path apple --disable-xctest --filter ComposeRoutingRulesTests` 全绿。
- `swift build --package-path apple --disable-index-store` 编译零错误。
- 无第三方 Swift 依赖，无匹配规则时写信窗零多余空行，`--demo` 模式下不污染真实 `UserDefaults`。
