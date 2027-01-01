# Ticket: reply-templates-manager-studio-01

## 范围与拥有路径（严格限制）
- 新建 `apple/Sources/PlumeModels/ReplyTemplatesStudioModels.swift`
- 新建 `apple/Sources/PlumeModels/ReplyTemplatesStudioStore.swift`
- 新建 `apple/Sources/PlumeModels/ReplyTemplatesStudioL10n.swift`
- 新建 `apple/Sources/PlumeApp/Views/ReplyTemplatesStudioSheetView.swift`
- 新建 `apple/Sources/PlumeApp/Views/ReplyTemplatesStudioSettingsCardView.swift`
- 修改 `apple/Sources/PlumeApp/Views/ReplyTemplatesPopover.swift`（≤ 25 行增量，当前 399 行）
- 修改 `apple/Sources/PlumeApp/Views/SettingsView+General.swift`（≤ 25 行增量，当前 637 行）
- 新建 `apple/Tests/PlumeModelsTests/ReplyTemplatesStudioTests.swift`

## 实现步骤
1. 在 `ReplyTemplatesStudioModels.swift` 实现分类、排序、JSON 导入导出 bundle、`sanitizeShortcut`、重名冲突检测、变量插值预览、中英文 6 条新手模板包、导入预演与副本生成逻辑。
2. 在 `ReplyTemplatesStudioStore.swift` 实现原子 JSON sidecar 持久化（严格隔离 `isDemoMode` 路径与正式路径）。
3. 新建 `ReplyTemplatesStudioL10n.swift`，确保 EN / ZH-Hans 100% 键对齐。
4. 构建 `ReplyTemplatesStudioSheetView.swift`（820×580 Atelier 双栏工坊），对接既有 `store.saveReplyTemplate` / `store.deleteReplyTemplate` 及 `ComposeSnippetEngine.effectiveTemplates`，支持编辑、实时变量预览、删除确认、新手包安装与 JSON 导入导出。
5. 构建 `ReplyTemplatesStudioSettingsCardView.swift` 并挂载至 `SettingsView+General.swift`（按钮使用 `SettingsActionButtonStyle(variant: .secondary, compact: true)`，描述文本使用 `.fixedSize(horizontal: false, vertical: true)` 防截断）。
6. 在 `ReplyTemplatesPopover.swift` 顶部增加紧凑「管理…」按钮打开同一工坊弹窗。
7. 编写 `ReplyTemplatesStudioTests.swift` 覆盖全部核心引擎、持久化隔离与 L10n 对齐。

## 约束与验证
- 严禁修改 `ComposeWindowView*`、`SettingsView+AI.swift`、`MessageDetailView*`、`Localizable.strings` 或 Rust 代码。
- 注意在 `--demo` 模式下新建/编辑/删除模板需即时反映在工坊列表（若 RPC 未连接或报错时安全回退提示）。
- 验证：`bash scripts/check-file-lines.sh`、`swift build --package-path apple --build-tests`、`swift test --package-path apple --disable-xctest --filter ReplyTemplatesStudioTests`。
- UI QA 视图：`--open-settings general`（`touches_ui: true`）。
