# Ticket: compose-draft-version-history-01 — 写信窗草稿版本快照与词级 Diff 对比恢复

## 所属规格
- `docs/specs/compose-draft-version-history.md`

## 目标范围（Owned Paths）
- `apple/Sources/PlumeModels/DraftVersionHistoryModels.swift`（新建）
- `apple/Sources/PlumeModels/DraftVersionHistoryStore.swift`（新建）
- `apple/Sources/PlumeModels/DraftVersionHistoryL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeDraftHistoryPopoverView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`
- `apple/Tests/PlumeModelsTests/DraftVersionHistoryTests.swift`（新建）

## 实施清单
1. **模型与词级 Diff 引擎 (`DraftVersionHistoryModels.swift`)**：
   - 定义 `DraftSnapshotSource`、`DraftSnapshot`、`DraftDiffSegment`、`DraftDiffStats`。
   - 实现 `DraftDiffEngine.diff(old:new:maxTokens:)`：支持中英文混合分词（CJK 按单字、拉丁词按词边界）、有界 LCS 对比与超长文本前缀/后缀安全回退，保证 O(1) 级卡顿风险控制。
   - 实现 `wordCount(for:)` 与 `draftKey(accountId:replyMessageId:draftUid:)` 稳定键派生。
2. **有界环形缓冲区仓库 (`DraftVersionHistoryStore.swift`)**：
   - `@Observable @MainActor`，支持注入 `UserDefaults`（`--demo` 下内存隔离不污染真实偏好）。
   - 单草稿最多保留 25 条快照、跨草稿最多 40 组；自动去重连续相同的 `(subject, body)`；提供 `saveSnapshot`、`deleteSnapshot`、`clearSnapshots` 与 `seedDemoSnapshotsIfNeeded`。
3. **双语字典 (`DraftVersionHistoryL10n.swift`)**：
   - 完整 `en` / `zh-Hans` 字典、公开键集合与 `string` / `format` 辅助方法。
4. **写信窗工具栏按钮与 Atelier 浮层 (`ComposeDraftHistoryPopoverView.swift` & `ComposeWindowView+Toolbar.swift`)**：
   - `ComposeDraftHistoryPopoverView`（540×400）双栏布局：左侧时间轴快照列表（来源胶囊、相对时间、字数增减徽章），右侧主题变更条 + **行内 Diff / 原文预览** 切换、手动保存快照（可选备注）、一键恢复（自动先保存 `.beforeRestore` 副本）与删除按钮；`--demo` 模式支持自动填充 3 条真实中英文修订演示快照。
   - 在 `ComposeWindowView+Toolbar.swift` 轻量挂载 `ComposeDraftHistoryButton`（严禁改动 `ComposeWindowView+Header.swift` 或 `ComposeWindowView.swift`，保持总行数 ≤ 490 行）。
5. **单元测试 (`DraftVersionHistoryTests.swift`)**：
   - 覆盖英文/中文/混合文本分词与 LCS diff、新增/删除词统计、超长文本回退、重复快照去重、25 条上限淘汰、持久化重载与 demo 隔离、以及 EN/ZH L10n 键与占位符 100% 对齐。

## 验收标准
- `swift test --package-path apple --disable-xctest --filter DraftVersionHistoryTests` 全绿。
- `bash scripts/check-file-lines.sh` 通过（所有新建与修改文件 ≤ 800/1,000 行）。
- `bash scripts/build-macos-app.sh --fast --install` 编译成功，打开写信窗可点击快照历史按钮查看 Diff 与恢复。
