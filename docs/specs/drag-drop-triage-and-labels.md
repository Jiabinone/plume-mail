# 列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签

## 1. 背景与痛点
当前 Plume Mail 仅在 `ComposeWindowView` 与 `LocalArchiveInspectorSheetView` 存在文件级 `.onDrop`，`MessageListView` 与 `SidebarView` 之间**完全没有原生拖拽分拣能力**。对习惯 Apple Mail / Mimestream / Spark / Thunderbird 的重度 macOS 用户而言，将单封或多选批量邮件拖入左侧文件夹、Archive、Trash、Starred、Needs Reply 或自定义颜色标签是高频肌肉记忆。

## 2. 目标与非目标
### 目标
- 支持从 `MessageListView` 拖动**单封邮件**或**当前多选批量邮件**（当被拖动行属于 `store.selectedMessageIds` 且选中数 > 1 时自动打包全部选中邮件）。
- 支持将邮件拖放到侧边栏三类目标：
  1. **账户文件夹**（`accountFolderRow`）：移动到目标文件夹；内置跨账户拦截（仅允许拖入同账户文件夹，或当全部被拖邮件同属目标账户时接受）与同源文件夹 no-op 保护。
  2. **智能视图目标**（`smartFolderRow`）：
     - `.unifiedInbox` → `moveMessagesToInbox`
     - `.archive` → `archiveMessages`
     - `.trash` → `deleteMessages`
     - `.starred` → `toggleStar`（若全部已加星则提示无需重复，或统一置星，采用只对未加星邮件补星并提示计数）
     - `.needsReply` → `setMessagesNeedsReply(..., needsReply: true)`
     - `.followUp` → 逐封设为默认 2 天跟进（`setFollowUp(_:days: 2)`）
     - 只读/聚合视图（`.verificationCodes`、`.drafts`、`.sent`、`.subscriptions`、`.attachments`、`.tempMail`、`.scheduled`、`.snoozed`）安全拒绝落点并避免误触发。
  3. **自定义颜色标签**（`labelRow`）：调用 `batchSetMessageLabels(messageIds:addLabelIds:removeLabelIds:)` 批量打标，并刷新标签计数与列表。
- 纯模型层封装 `MessageDragPayload`（JSON Codable）、`SidebarDropTarget`、`MessageDragDropValidator`（纯函数判定可接收/拒绝原因、有效目标子集、no-op 与跨账户拦截）。
- 视觉反馈：
  - 拖拽预览胶囊（单封显示发件人+主题，多选显示 `N messages` 计数与图标）；
  - 合法落点悬停时显示 Atelier 高亮圆角描边与柔光底色；
  - 落点完成后通过 `store.showActionToast` 展示清晰的 EN/ZH-Hans 操作结果与跳过数提示。
- 严格遵循零第三方依赖与独立 `MessageDragDropL10n.swift` 双语文件。

### 非目标
- 不支持拖拽排序邮件列表或拖拽排序侧边栏账户/文件夹顺序。
- 不支持跨应用拖出为 `.eml` 文件（避免扩大到 `NSItemProvider` 异步文件写入复杂度）。
- 不修改 `MessageDetailView`、`ComposeWindowView`、`SidebarView.swift`、`Localizable.strings` 或 Rust 后端。

## 3. 架构与模块设计
1. `apple/Sources/PlumeModels/MessageDragDropModels.swift`
   - `MessageDragItem: Codable, Sendable, Equatable, Hashable`（`id`, `accountId`, `folderPath`, `subject`, `senderLabel`, `isStarred`, `needsReply`）。
   - `MessageDragPayload: Codable, Sendable, Equatable`（`version: Int = 1`, `items: [MessageDragItem]`, `encodeJSON() -> String?`, `decodeJSON(_ raw: String) -> MessageDragPayload?`, `previewTitle(localeCode:)`, `utTypeIdentifier` `"app.plume.mail.message-drag-payload"`）。
   - `SidebarDropTarget: Sendable, Equatable, Hashable`（`.smart(SmartFolder)`, `.label(id: String, name: String)`, `.folder(accountId: String, path: String, displayName: String)`）。
   - `SidebarDropEligibility: Sendable, Equatable`（`.accept(eligibleCount: Int, skippedCount: Int)` / `.reject(reason: SidebarDropRejectReason)`）及 `SidebarDropRejectReason`（`.unsupportedTarget`, `.emptyPayload`, `.crossAccountMismatch`, `.alreadyInTargetFolder`, `.alreadyApplied`）。
   - `MessageDragDropValidator.evaluate(payload:target:) -> SidebarDropEligibility` 纯函数：完整处理单选/多选混合账户过滤、同文件夹 no-op、重复加星/待回复过滤与只读智能视图拒收。
2. `apple/Sources/PlumeModels/MessageDragDropL10n.swift`
   - 独立 EN / ZH-Hans 字符串表（覆盖拖拽预览文案、所有成功/部分跳过/拒收 Toast、可访问性提示）。
3. `apple/Sources/PlumeApp/State/AppStore+DragDropTriage.swift`
   - `dragPayload(for primary: MessageSummary) -> MessageDragPayload`
   - `handleSidebarDrop(_ payload: MessageDragPayload, onto target: SidebarDropTarget) async -> Bool`
   - 复用既有 `AppStore` 动作：`moveMessages(_:toFolder:)`、`moveMessagesToInbox(_:)`、`archiveMessages(_:)`、`deleteMessages(_:)`、`toggleStar(_:)`、`setMessagesNeedsReply(_:needsReply:)`、`setFollowUp(_:days:)`、`batchSetMessageLabels(messageIds:addLabelIds:removeLabelIds:)`。
   - 若 `payload.items` 中部分邮件不在当前 `store.messages` 快照中（如列表切换竞态），安全跳过并在 Toast 中如实提示实际处理数。
4. `apple/Sources/PlumeApp/Views/SidebarDragDropModifier.swift`
   - `MessageDragPreviewView`（紧凑毛玻璃胶囊：图标 + 单封主题或多封计数）。
   - `SidebarDropTargetModifier`：基于 `.dropDestination(for: String.self)` 解码 `MessageDragPayload`，管理 `isTargeted` 视觉高亮环（支持 `accessibilityReduceMotion`），合法目标显示 `accentPrimary` 描边 + `accentPrimarySoft` 填充，危险目标（`.trash`）使用 `accentDanger` 提示色。
5. `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift`
   - 在 `MessageRowView` 链式修饰符上挂载 `.draggable(payloadString) { MessageDragPreviewView(...) }`（仅在 JSON 编码成功时生效；不影响既有 `.tag`、`.swipeActions`、`.contextMenu` 与多选点击）。
6. `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`
   - 仅在 `labelRow`、`smartFolderRow`、`accountFolderRow` 分别挂载 `.sidebarDropTarget(...)`；不改变现有点击、悬停、折叠、计数与右键菜单逻辑。

## 4. 边界与安全
- 跨账户安全：拖拽个人账户邮件到工作账户自定义文件夹时拒绝执行并弹出明确 Toast，绝不静默丢弃或错投。
- 幂等性：重复拖入相同文件夹或对已含该标签的邮件重复打标时安全无副作用。
- 文件行数红线：`MessageListView+Actions.swift`（当前 678 行）与 `SidebarView+Sections.swift`（当前 673 行）新增均 ≤ 35 行，严守 ≤ 800 行红线。
- 演示模式兼容：在 `--demo` 下与真实状态完全一致，拖拽即刻驱动演示数据状态更新与 Toast 反馈。

## 5. 验收标准与测试
- `apple/Tests/PlumeModelsTests/MessageDragDropTests.swift` 覆盖：
  - `MessageDragPayload` 编解码往返与非法 JSON 安全返回 `nil`；
  - 单封/多选同账户文件夹接收、跨账户拒绝、混合账户部分跳过计数、同源文件夹 no-op；
  - 全部 14 个 `SmartFolder` 的 accept/reject 矩阵测试；
  - 自定义标签落点与重复加星/待回复过滤；
  - `MessageDragDropL10n` EN / ZH-Hans 键 100% 对齐校验。
- `bash scripts/check-file-lines.sh` 与 `swift build --package-path apple --build-tests` 全绿。
- Zero-Hijack UI 快检：`--demo --view unified_inbox`（Light/Dark × EN/ZH-Hans）无布局偏移或视觉回归。
