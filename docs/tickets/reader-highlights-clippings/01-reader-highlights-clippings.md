# Ticket: reader-highlights-clippings-01 — 邮件划词高亮与摘录笔记工坊

## 所属规格
- `docs/specs/reader-highlights-clippings.md`

## 目标范围（Owned Paths）
- `apple/Sources/PlumeModels/MessageHighlightsModels.swift`（新建）
- `apple/Sources/PlumeModels/MessageHighlightsStore.swift`（新建）
- `apple/Sources/PlumeModels/MessageHighlightsL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageHighlightsPopoverView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView+Highlights.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`（轻量挂载）
- `apple/Tests/PlumeModelsTests/MessageHighlightsTests.swift`（新建）

## 实施清单
1. **模型与提取引擎 (`MessageHighlightsModels.swift`)**：
   - 定义 `HighlightColor`（`amber`/`blue`/`emerald`/`rose`）、`MessageHighlight`、`HighlightScope`（`currentMessage`/`allInbox`）、`SuggestedExcerpt`。
   - 实现 `MessageHighlightExtractor.suggestedExcerpts(fromPlainText:htmlFallback:maxCount:)`：支持中英文分句（`。！？；` 与 `.!?;`）、自动忽略引用行与签名尾注、按日期/数字/决策词/行动词打分去重返回高价值候选句。
   - 实现 `MessageHighlightMarkdownExporter.export(_:localeCode:)`：生成含标题、语义标签、Markdown 引用块、个人备注及 `plume://message/<id>` 深度链接的清爽 Markdown。
2. **本地持久化仓库 (`MessageHighlightsStore.swift`)**：
   - `@MainActor` / `Sendable` 友好的持久化管理（支持自定义 `UserDefaults` 与内存 demo 模式隔离，不污染真实偏好），提供 `highlights(forMessageId:)`, `allHighlights(color:query:)`, `add(...)`, `updateNote(...)`, `delete(id:)`, `seedDemoHighlightsIfNeeded(...)`。
3. **双语资源 (`MessageHighlightsL10n.swift`)**：
   - 提供完整 `en` 与 `zh-Hans` 字典及 `string(_:localeCode:)` / `format(...)`，包含公开键集合供单测断言 100% 对齐。
4. **SwiftUI 交互视图 (`MessageHighlightsPopoverView.swift` & `MessageDetailView+Highlights.swift`)**：
   - 在 `MessageDetailView+Highlights.swift` 中实现紧凑的「高亮摘录」按钮胶囊与内联摘录预览条（遵守 Atelier 色板、`PlumeMetrics`、`PlumeMotion` 及 `accessibilityReduceMotion`）。
   - 在 `MessageHighlightsPopoverView.swift` 中实现完整工坊浮层：范围切换、色标筛选、搜索框、一键推荐摘录区、自定义摘录编辑器、卡片列表（复制单条 Markdown / 删除 / 跨邮件跳转）以及底部「复制全部 Markdown」按钮。
   - 在 `MessageDetailView.swift` 中仅添加 `@State var showHighlightsPopover: Bool = false`、`@State var highlightsStore` 刷新与挂载入口（切邮件时自动重置浮层状态，严控行数 ≤ 660 行）。
5. **单元测试 (`MessageHighlightsTests.swift`)**：
   - 覆盖添加/更新/删除/持久化重载、颜色与关键词过滤、中英文关键句提取与引用过滤、Markdown 导出格式与深度链接、Demo 种子数据、以及 EN/ZH L10n 键对称性。

## 验收标准
- `swift test --package-path apple --disable-xctest --filter MessageHighlightsTests` 全绿。
- `bash scripts/check-file-lines.sh` 通过（所有修改及新建文件严格满足 ≤ 800/1000 行红线）。
- `bash scripts/build-macos-app.sh --fast --install` 编译安装成功，并在 `--demo --view unified_inbox` 下通过背景 UI 截图验收（中英文、浅深色无截断重叠）。
