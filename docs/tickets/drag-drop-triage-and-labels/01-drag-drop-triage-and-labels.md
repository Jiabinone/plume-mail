# Ticket: drag-drop-triage-and-labels-01

## 范围与拥有路径（严格限制）
- 新建 `apple/Sources/PlumeModels/MessageDragDropModels.swift`
- 新建 `apple/Sources/PlumeModels/MessageDragDropL10n.swift`
- 新建 `apple/Sources/PlumeApp/State/AppStore+DragDropTriage.swift`
- 新建 `apple/Sources/PlumeApp/Views/SidebarDragDropModifier.swift`
- 修改 `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift`（≤ 35 行增量，当前 678 行）
- 修改 `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`（≤ 35 行增量，当前 673 行）
- 新建 `apple/Tests/PlumeModelsTests/MessageDragDropTests.swift`

## 实现步骤
1. 实现 `MessageDragItem`、`MessageDragPayload`、`SidebarDropTarget`、`SidebarDropEligibility` 与 `MessageDragDropValidator`（纯 Swift 零依赖，覆盖全部 14 个 `SmartFolder` 与跨账户/同源文件夹/已应用过滤）。
2. 新建 `MessageDragDropL10n.swift`，提供完整 EN 与 ZH-Hans 双语键（含预览、成功、跳过、拒收提示）。
3. 在 `AppStore+DragDropTriage.swift` 实现 `dragPayload(for:)` 与 `handleSidebarDrop(_:onto:)`，复用既有 `moveMessages`、`moveMessagesToInbox`、`archiveMessages`、`deleteMessages`、`toggleStar`、`setMessagesNeedsReply`、`setFollowUp`、`batchSetMessageLabels`。
4. 新建 `SidebarDragDropModifier.swift` 实现 `MessageDragPreviewView` 与 `SidebarDropTargetModifier`（含 `.trash` 危险色描边与 `reduceMotion` 适配）。
5. 在 `MessageListView+Actions.swift` 的 `MessageRowView` 挂载 `.draggable`，在 `SidebarView+Sections.swift` 的 `labelRow` / `smartFolderRow` / `accountFolderRow` 挂载 `.sidebarDropTarget`。
6. 编写 `MessageDragDropTests.swift` 覆盖编解码、验证矩阵、跨账户过滤及 EN/ZH-Hans 本地化键对齐。

## 约束与验证
- 禁止修改 `Localizable.strings`、`SidebarView.swift`、`MessageDetailView*`、`ComposeWindowView*`、`SettingsView*` 或 Rust 代码。
- 注意 `MessageListView+Actions.swift` 与 `SidebarView+Sections.swift` 保持在 800 行以内。
- 注意 `.dropDestination` 对只读智能视图（如 `verificationCodes`、`drafts`、`sent`、`subscriptions`、`attachments`、`tempMail`、`scheduled`、`snoozed`）不应显示接受高亮。
- 验证：`bash scripts/check-file-lines.sh`、`swift build --package-path apple --build-tests`、`swift test --package-path apple --disable-xctest --filter MessageDragDropTests`。
- UI QA 视图：`--view unified_inbox`（`touches_ui: true`）。
