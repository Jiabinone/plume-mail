# Ticket: custom-keyboard-shortcuts-studio-01

## 目标
实现自定义快捷键工坊（Custom Keyboard Shortcuts Studio），提供 4 套无冲突键位预设（Plume Default / Gmail Classic / Superhuman Flow / Vim Minimal）、点击录制快捷键、实时重复冲突与 macOS 系统保留键检测、JSON 导入导出，并与 `?` 速查面板动态联动。

## 归属文件（严禁越界）
- `apple/Sources/PlumeModels/KeyboardShortcutModels.swift`（新建）
- `apple/Sources/PlumeModels/KeyboardShortcutEngine.swift`（新建）
- `apple/Sources/PlumeModels/KeyboardShortcutL10n.swift`（新建）
- `apple/Sources/PlumeModels/KeyboardShortcutStore.swift`（新建）
- `apple/Sources/PlumeModels/ShortcutsCatalog.swift`（向后兼容新增 `customBindings` 重载）
- `apple/Sources/PlumeApp/Views/KeyboardShortcutsStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/KeyboardShortcutsSettingsCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SettingsView+General.swift`（仅最小接线：挂载 `KeyboardShortcutsSettingsCardView`）
- `apple/Sources/PlumeApp/Views/ShortcutsCheatSheetView.swift`（动态读取 `KeyboardShortcutStore.shared` 并在 footer 增加「自定义…」入口）
- `apple/Tests/PlumeModelsTests/KeyboardShortcutStudioTests.swift`（新建）

## 验收清单
1. 4 套预设经单元测试验证各自内部零重复冲突，所有常见动作均具备完整 `displayTokens`。
2. 录制交互安全管理 `NSEvent` local monitor（支持 `Esc` 取消、失活/关闭自动 removeMonitor），绝不阻断常规文本输入。
3. 重复绑定与 macOS 保留键（`⌘Q`/`⌘W`/`⌘H`/`⌘M`/`⌘C`/`⌘V`/`⌘X`/`⌘A`/`⌘,` 等）实时给出清晰徽章与一键「互换/还原」。
4. `ShortcutsCheatSheetView` 实时反映最新预设或自定义按键，`KeyboardShortcutsSettingsCardView` 正确显示预设名、自定义项数与冲突数。
5. `--demo` 模式严格内存隔离，JSON 导出/导入支持往返校验并拒绝非法输入。
6. `KeyboardShortcutL10n` 实现 100% `en` / `zh-Hans` 双语键对齐，`KeyboardShortcutStudioTests` 全绿。
7. 不引入任何第三方依赖；`bash scripts/check-file-lines.sh` 全绿。
