# Ticket: account-workspace-spaces-01

## 目标
实现端到端的多账户工作空间（Workspace Spaces）能力，让多账户用户在侧栏一键按场景切换账户分组并实时查看空间未读汇总，同时在设置 → 账户与侧栏提供 Atelier 风格的空间管理工坊。

## 归属文件（严禁越界）
- `apple/Sources/PlumeModels/WorkspaceSpaceModels.swift`（新建）
- `apple/Sources/PlumeModels/WorkspaceSpaceL10n.swift`（新建）
- `apple/Sources/PlumeModels/WorkspaceSpaceStore.swift`（新建）
- `apple/Sources/PlumeApp/Views/WorkspaceSpaceSwitcherView.swift`（新建）
- `apple/Sources/PlumeApp/Views/WorkspaceSpaceStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/WorkspaceSpaceSettingsCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SidebarView.swift`（仅最小接线：挂载切换条并按激活空间过滤传给 `SidebarAccountRollupStripView` 的 `accountRollupItems`，不触碰 `SidebarView+Sections.swift`）
- `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift`（仅最小接线：挂载 `WorkspaceSpaceSettingsCardView` 与 sheet 状态）
- `apple/Tests/PlumeModelsTests/WorkspaceSpaceTests.swift`（新建）

## 验收清单
1. `WorkspaceSpaceModels`、`WorkspaceSpaceEngine` 与 `WorkspaceSpaceStore` 完整支持 CRUD、排序、孤儿账户过滤、未读聚合、JSON 导出/导入校验及 `--demo` 内存隔离（自动依据已加载账户动态生成示例空间）。
2. `SidebarView.swift` 在多账户非检索态展示 `WorkspaceSpaceSwitcherView`，点击空间实时过滤账户胶囊；若选中单账户不属于新空间则平滑切换回该空间首账户收件箱或统一收件箱。
3. `WorkspaceSpaceStudioSheetView`（720×520）支持创建/编辑/删除/排序/模板快建/JSON 导出导入/一键跳转，浅深色与中英文无截断或重叠。
4. `WorkspaceSpaceSettingsCardView` 正确挂载到 `SettingsView+Accounts.swift`，所有描述文字支持完整换行不截断。
5. `WorkspaceSpaceL10n` 实现 100% `en` / `zh-Hans` 双语键对齐，`WorkspaceSpaceTests` 全绿。
6. 不引入任何第三方依赖；`bash scripts/check-file-lines.sh` 全绿；`SettingsView+Accounts.swift`（当前 713 行）改动后仍远低于 800 行。
7. 遵循 `AGENTS.md`：按需编译与定向单测通过后汇报结果，合入后由主控执行 Zero-Hijack `--demo` 视觉 QA（`--view unified_inbox`、`--open-settings accounts`）。
