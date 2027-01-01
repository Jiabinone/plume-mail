# app-lock-shortcut-and-palette-01: 快捷键速查与命令面板接入应用锁入口（⌃⌘L）

## 目标
消化挂账 `[47]`：将已交付的 Touch ID 应用锁（`⌃⌘L`）接入 `ShortcutsCatalog` 与 `CommandPaletteView+Items.swift`，补齐 EN/ZH 双语副标题文案与基础单测。

## 对应规格
- `docs/specs/app-lock-shortcut-and-palette.md`

## 所有权路径（owned_paths）
- `apple/Sources/PlumeModels/AppLockL10n.swift`
- `apple/Sources/PlumeModels/ShortcutsCatalog.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`
- `apple/Tests/PlumeModelsTests/AppLockDiscoveryTests.swift`

## 实现步骤
1. 在 `AppLockL10n.swift` 的 `enTable` 与 `zhHansTable` 中成对新增 `app_lock.palette.subtitle` 与 `app_lock.palette.preview_subtitle`。
2. 在 `ShortcutsCatalog.swift` 的 `ai_global` 分组 `entries` 中新增 `shortcuts.item.lock_app`（`keys: ["⌃⌘L"]`，标题复用 `AppLockL10n.string("app_lock.menu.lock_now", localeCode: localeCode)`），保持总分组数仍为 4。
3. 在 `CommandPaletteView+Items.swift` 的 `actionCommands` 末尾（`var viewCommands` 前）新增 `lock-app-now` 动作项（`icon: "lock.fill"`, `shortcut: "⌃⌘L"`）：`store.isAppLockDemoActive` 时调用 `store.enterLockPreview()`，否则调用 `store.lockAppNow(reason: .manual)`；`store.isAppLocked` 时跳过该项。
4. 新建 `apple/Tests/PlumeModelsTests/AppLockDiscoveryTests.swift`，覆盖 `AppLockL10n` 中英文键对齐以及 `ShortcutsCatalog` 在中英文下 `shortcuts.item.lock_app` 条目与键位校验。

## 验证清单
- [ ] `bash scripts/check-file-lines.sh` 通过
- [ ] `swift build --package-path apple` 编译通过
- [ ] `swift test --package-path apple --disable-xctest --filter AppLockDiscovery` 通过（或全量 `ShortcutsAndMuteTests` 无回归）
- [ ] `--demo` 模式下打开 `?` 速查表与 `⌘K` 命令面板可见 `⌃⌘L` 入口，点击后进入锁屏预览且可退出

## 关联挂账
- `[47] [privacy-app-lock-biometric-01] 后续若需在快捷键速查面板（ShortcutsCheatSheetView）或命令面板（CommandPaletteView）展示 ⌃⌘L 锁定入口，可在主仓统一接线以避免并发修改公共视图文件。`
