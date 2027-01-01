# 快捷键速查与命令面板接入应用锁入口（⌃⌘L）

## 背景与目标
`privacy-app-lock-biometric-01` 已在菜单栏与隐私设置面板落地原生 Touch ID 应用锁（`⌃⌘L`），但为了避免并发修改公共视图文件，当时暂未在快捷键速查面板（`ShortcutsCheatSheetView`）与命令面板（`CommandPaletteView`）露出该入口。

本规格补齐这两处高频可发现入口，使键盘用户在 `?` / `⌘/` 与 `⌘K` 中均可直接看到并触发锁定（在 `--demo` 演示模式下复用既有 `enterLockPreview()` 预览态，避免产生不可用或假按钮）。

## 范围与设计

### 1. 双语文案（`apple/Sources/PlumeModels/AppLockL10n.swift`）
在 `enTable` 与 `zhHansTable` 中成对新增（保持严格键对齐）：
- `app_lock.palette.subtitle`
  - EN: `"Lock window and require Touch ID or password to unlock"`
  - ZH: `"立即锁定窗口，查看邮件前需通过触控 ID 或密码解锁"`
- `app_lock.palette.preview_subtitle`
  - EN: `"Demo Mode: preview the lock screen shield without Touch ID"`
  - ZH: `"演示模式：无需触控 ID 即可预览完整锁屏遮罩"`

### 2. 快捷键速查表（`apple/Sources/PlumeModels/ShortcutsCatalog.swift`）
- 保持既有 4 个分组结构不变（兼容 `ShortcutsAndMuteTests.swift` 中 `enGroups.count == 4` / `zhGroups.count == 4` 断言）。
- 在 `ai_global` 分组 `entries` 末尾新增：
  ```swift
  ShortcutEntry(
      id: "shortcuts.item.lock_app",
      title: AppLockL10n.string("app_lock.menu.lock_now", localeCode: localeCode),
      keys: ["⌃⌘L"]
  )
  ```
- 无需修改 `ShortcutsCheatSheetView.swift`，其直接消费 `ShortcutsCatalog.groups(...)`。

### 3. 命令面板动作（`apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`）
- 在 `actionCommands` 构建收尾处（`var viewCommands` 之前）追加 `PaletteItem`：
  - `id`: `"lock-app-now"`
  - `group`: `.action`
  - `title`: `AppLockL10n.string("app_lock.menu.lock_now", localeCode: localeCode)`
  - `subtitle`: `store.isAppLockDemoActive ? AppLockL10n.string("app_lock.palette.preview_subtitle", localeCode: localeCode) : AppLockL10n.string("app_lock.palette.subtitle", localeCode: localeCode)`
  - `searchKeywords`: `"lock app privacy touch id biometric shield security 锁定 应用锁 隐私 触控 锁屏"`
  - `icon`: `"lock.fill"`
  - `shortcut`: `"⌃⌘L"`
  - `action`: 若 `store.isAppLockDemoActive` 调用 `store.enterLockPreview()`；否则若 `!store.isAppLocked` 调用 `store.lockAppNow(reason: .manual)`。
- 当 `store.isAppLocked` 为 `true` 时可不重复追加该项，以免出现无意义自锁动作。

### 4. 单元测试（`apple/Tests/PlumeModelsTests/AppLockDiscoveryTests.swift`）
- 验证 `AppLockL10n.enTable` 与 `AppLockL10n.zhHansTable` 键集合完全一致且新增键非空。
- 验证 `ShortcutsCatalog.groups(localeCode: "en", ...)` 与 `"zh-Hans"` 均在 `ai_global` 分组中包含 `id == "shortcuts.item.lock_app"`、`keys == ["⌃⌘L"]`，且标题分别等于 `AppLockL10n.string("app_lock.menu.lock_now", ...)`。

## 非目标
- 不修改应用锁认证逻辑（`AppLockService.swift`、`AppStore+AppLock.swift`）或菜单栏快捷键绑定（`PlumeApp.swift`）。
- 不引入任何第三方 Swift 依赖包。

## 行数与红线约束
- `AppLockL10n.swift`（当前 137 行）、`ShortcutsCatalog.swift`（当前 97 行）、`CommandPaletteView+Items.swift`（当前 707 行）改动后均须保持 ≤ 800 行。
- 新增测试文件须 ≤ 1,000 行。

## 验收标准
1. `ShortcutsCatalog` 在中英文模式下均包含 `⌃⌘L` 锁定条目，总分组数仍为 4。
2. `⌘K` 命令面板搜索 `lock` / `锁定` / `隐私` 可命中「锁定 Plume Mail / Lock Plume Mail」，执行后正常进入锁屏（`--demo` 下进入可一键退出的锁屏预览态）。
3. `bash scripts/check-file-lines.sh` 与 Swift 编译/新增单测通过。
