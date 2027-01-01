# Spec: 多账户工作空间切换器与情景隔离工坊 (`account-workspace-spaces`)

## 1. 背景与痛点
Plume Mail 面向多账户重度邮件用户（工作邮箱、个人 Gmail/iCloud、副业域名、账单与通知邮箱），但当前侧栏仅提供「所有收件箱」或「单个账户」两种视角。用户在工作时段容易被购物与私人邮件打断，周末又被迫看到公司与告警邮件，也无法按场景快速聚合并查看某组账户的未读总量。

参考 Arc Spaces 与 Spark Smart Spaces 的核心心智，本票引入零第三方依赖的 **Workspace Spaces（多账户工作空间）**，让用户一键切换上下文、按空间过滤账户聚合胶囊，并在独立 Atelier 工坊中管理空间成员、色标、图标、专注静音提示与 JSON 导出导入。

## 2. 产品目标与核心能力
1. **领域模型与纯引擎 (`WorkspaceSpaceModels.swift`)**：
   - `WorkspaceSpace`: `id`, `name`, `iconName` (SF Symbols), `colorHex` (Atelier 预设可访问色板), `accountIds: [String]`, `focusQuietHint: Bool`, `defaultSignatureHint: String?`, `isPinned: Bool`, `sortOrder: Int`, `createdAt: Int64`, `updatedAt: Int64`。
   - `WorkspaceSpacePreset`: `.work`, `.personal`, `.opsAndReceipts`, `.sideProject`，提供中英文名称、图标与配色默认值。
   - `WorkspaceSpaceEngine`:
     - `filterRollupItems(_:for:)`：按当前激活空间过滤 `AccountUnreadRollupItem`；若空间无有效成员或设为 `all`，安全回退全部账户；
     - `unreadCount(for:rollupItems:)` 与 `validAccountIds(for:availableAccountIds:)`（自动识别已删除的孤儿账户 ID）；
     - `exportJSON(spaces:)` / `importJSON(data:)`：确定性编解码、重复 ID 去重、空名称/非法 hex 防护与版本信封校验；
     - `seedDemoSpaces(accountIds:localeCode:)`：动态基于当前已加载账户 ID 划分 `Work`、`Personal`、`Ops & Receipts`（账户数不足时优雅合并，避免空空间）。
2. **本地持久化与 Demo 隔离 (`WorkspaceSpaceStore.swift`)**：
   - `@MainActor @Observable final class WorkspaceSpaceStore`，支持注入自定义 `UserDefaults`（单测与隔离运行）。
   - `--demo` 模式下强制内存隔离（绝不写入用户真实 `UserDefaults`），首次启动自动注入示例空间。
   - 维护 `activeSpaceId: String?`（`nil` 代表 `All Spaces`），提供 `createSpace`、`updateSpace`、`deleteSpace`、`moveSpace(from:to:)`、`selectSpace(_:)`、`resetToDefaults` 与 `export/import`。
3. **侧栏切换条 + 设置卡片 + Atelier 工坊弹窗**：
   - `WorkspaceSpaceSwitcherView.swift`：紧凑胶囊切换栏（`All` + 各已固定/活跃空间，展示色点、图标、未读角标与悬浮 Tooltip），右侧带齿轮入口直达工坊。挂载在 `SidebarView.swift`（当前 552 行）现有 `SidebarAccountRollupStripView` 上方，并在多账户（`accounts.count >= 2`）且非侧栏检索态下展示；切换空间时即时过滤传递给 `SidebarAccountRollupStripView` 的 `accountRollupItems`（不触碰在途 `SidebarView+Sections.swift`）。若当前选中的单账户文件夹不在新空间内，平滑切换至新空间首个可用账户的收件箱或 `.smart(.unifiedInbox)`。
   - `WorkspaceSpaceStudioSheetView.swift`（720×520）：左侧空间列表（含新建、上移/下移排序、删除确认、模板快建），右侧编辑表单（名称、SF Symbol 精选网格、Atelier 色板选择器、成员账户多选开关与实时未读统计、专注静音提示开关、默认签名备注提示、JSON 导出/导入与“切换到此空间”主按钮）。
   - `WorkspaceSpaceSettingsCardView.swift`：挂载在 `SettingsView+Accounts.swift`（当前 713 行），展示已配置空间数量、当前激活空间胶囊与「管理工作空间…」按钮。
4. **双语对齐 (`WorkspaceSpaceL10n.swift`)**：
   - 自包含 `en` 与 `zh-Hans` 双语字典，键值 100% 对齐，并通过单元测试强校验。

## 3. 非目标（Non-Goals）
- 不修改在途占用的 `SidebarView+Sections.swift`、`MessageListView+Row.swift` 或 `MessageDetailView.swift`；
- 不新增第三方 Swift 包、不改动 Rust 后端或 SQLite schema；
- 不在此票中自动覆写全局 FocusMode 或强改发信签名逻辑（仅存储提示元信息，后续按需联动）。

## 4. 验证标准
- 新增 `apple/Tests/PlumeModelsTests/WorkspaceSpaceTests.swift` 覆盖：CRUD、排序、孤儿账户清理、未读聚合与 `All` 回退、`seedDemoSpaces`（1/2/3+ 账户分支）、JSON 导出/导入往返及畸形输入拒绝、Demo 内存隔离、EN/ZH 100% 双语键对齐。
- `bash scripts/check-file-lines.sh` 全绿（所有新/改生产文件 ≤ 800 行，测试文件 ≤ 1,000 行）。
- `swift test --package-path apple --disable-xctest --filter WorkspaceSpaceTests` 与 `swift build --package-path apple --disable-index-store` 通过。
- 主控合入后通过 Zero-Hijack Peekaboo 在 `--demo --view unified_inbox` 与 `--demo --open-settings accounts` 的 Light/Dark、EN/ZH-Hans 下验收。
