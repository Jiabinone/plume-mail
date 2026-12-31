# Ticket: `customizable-swipe-triage-actions-01`

- **Spec**: `docs/specs/customizable-swipe-triage-actions.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--open-settings general", "--view unified_inbox"]`
- **Owned Paths**:
  - `apple/Sources/PlumeModels/SwipeTriageModels.swift`
  - `apple/Sources/PlumeModels/SwipeTriageL10n.swift`
  - `apple/Sources/PlumeApp/Views/SwipeGestureSettingsSectionView.swift`
  - `apple/Sources/PlumeApp/Views/SettingsView+General.swift`
  - `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift`
  - `apple/Tests/PlumeModelsTests/SwipeTriageTests.swift`

## 实施清单
1. **`apple/Sources/PlumeModels/SwipeTriageModels.swift`（新建）**：
   - 定义 `SwipeTriageEdge`（`.leading`、`.trailing`）、`SwipeTriageAction`（9 个枚举值含 `.none`，提供 `systemImage`、`isDestructive`、`tone` 语义枚举）、`SwipeTriageConfiguration`（含 `.default`、`resolvedActions(for:)` 去重与去空、`hasAnyAction(for:)`）。
   - 实现 `SwipeTriagePreferences`（支持 `isDemoMode` 内存隔离与 `UserDefaults` JSON 持久化，发送 `.plumeSwipeTriageConfigDidChange` 通知）。
2. **`apple/Sources/PlumeModels/SwipeTriageL10n.swift`（新建）**：
   - 提供完整 EN/ZH 双语字符串表（设置卡片标题、副标题、预览标签、左右滑主/次动作标签、全滑开关与说明、恢复默认按钮及 9 个动作名称）与 `string(_:localeCode:)` 查询接口。
3. **`apple/Sources/PlumeApp/Views/SwipeGestureSettingsSectionView.swift`（新建）**：
   - 使用 `SettingsSectionCard` / `SettingsControlRow` / `SettingsToggleRow` / `SettingsRowDivider` 构建设置卡片；
   - 顶部嵌入紧凑的「双向滑动手势实时预览条」，直观呈现左滑与右滑动作胶囊；
   - 提供 Leading 主/次动作 Picker、Trailing 主/次动作 Picker、`allowsFullSwipe` Toggle 与条件显示的 Reset 按钮。
4. **`apple/Sources/PlumeApp/Views/SettingsView+General.swift`**：
   - 在通用设置中合适位置（Reading Preferences 与 OTP & Notifications 之间）嵌入 `SwipeGestureSettingsSectionView(localeCode: store.effectiveLocaleCode, isDemoMode: store.isDemoMode)`，保持行数充裕（远低于 800 行）。
5. **`apple/Sources/PlumeApp/Views/MessageListView+Actions.swift`**：
   - 通过 `@State` 或轻量子视图包装器读取并监听 `SwipeTriagePreferences.load(isDemoMode: store.isDemoMode)`；
   - 动态渲染 `.swipeActions(edge: .trailing, allowsFullSwipe: config.allowsFullSwipe)` 与 `.swipeActions(edge: .leading, allowsFullSwipe: config.allowsFullSwipe)`；
   - 完整实现全部 8 种真实动作分派：`.archive`（兼容 Trash/Archive 恢复收件箱）、`.delete`（兼容永久删除）、`.toggleRead`、`.toggleStar`、`.togglePin`、`.snooze`（调用 `SmartSnoozeController.shared.open(for: [msg])`，草稿跳过）、`.toggleNeedsReply`（调用 `store.toggleNeedsReply([msg])` 或对应方法，先确认 `AppStore` 准确签名）、`.muteThread`（调用 `store.toggleThreadMute(for: msg)`）。
6. **`apple/Tests/PlumeModelsTests/SwipeTriageTests.swift`（新建）**：
   - 测试默认配置、JSON 编解码往返、`resolvedActions(for:)` 去重与 `.none` 过滤、`--demo` 隔离不污染 `UserDefaults`、以及 `SwipeTriageL10n` 中英双语键 100% 对齐。

## 验证命令
```bash
swift test --package-path apple --disable-xctest --filter SwipeTriageTests
bash scripts/build-macos-app.sh --fast --install
bash scripts/check-file-lines.sh
```
并按 `AGENTS.md` 执行 Zero-Hijack 后台截图与 `decision-gate` `ui-qa` 验收（`--open-settings general` 与 `--view unified_inbox`）。
