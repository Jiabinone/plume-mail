# Spec: 自定义快捷键工坊与键位预设 (`custom-keyboard-shortcuts-studio`)

## 1. 背景与痛点
重度邮件用户大多来自 Gmail、Superhuman、Vim 或 Apple Mail，高度依赖肌肉记忆。当前 Plume Mail 仅允许自定义单一 `otpQuickPasteShortcut`，其余导航、分拣、回复、AI 与阅读快捷键全部写死在 `ShortcutsCatalog.swift`（纯展示目录），用户既无法切换到熟悉的键位预设，也无法排查自定义冲突或导入导出键位方案。

## 2. 产品目标与核心能力
1. **领域模型 (`KeyboardShortcutModels.swift`)**：
   - `KeyboardActionId`: 覆盖核心高频动作（`commandPalette`, `nextMessage`, `prevMessage`, `compose`, `reply`, `replyAll`, `forward`, `quickSend`, `archive`, `delete`, `toggleRead`, `toggleStar`, `toggleMute`, `snooze`, `translate`, `aiSummary`, `aiDraft`, `syncAll`, `zoomIn`, `zoomOut`, `zoomReset`, `print`, `lockApp`, `cheatSheet`），绑定所属分组与本地化标题键。
   - `KeyBindingCombo`: `key: String`（标准化小写字符或特殊键名如 `return`/`delete`/`space`/`escape`）、`modifiers: KeyModifierMask`（`OptionSet`: `command`, `control`, `option`, `shift`），支持 `displayTokens`、`normalizedSignature`、与 macOS `NSEvent` 转换辅助（放 App 层或纯 keyCode/modifier 映射）。
   - `KeymapPreset`: `.plumeDefault`、`.gmailClassic`、`.superhumanFlow`、`.vimMinimal` 四套内置预设。
   - `ShortcutConflict`: `.duplicate(actionIds: [KeyboardActionId], combo: KeyBindingCombo)` 与 `.systemReserved(actionId: KeyboardActionId, combo: KeyBindingCombo, reasonKey: String)`（检测 `⌘Q`, `⌘W`, `⌘H`, `⌘M`, `⌘C`, `⌘V`, `⌘X`, `⌘A`, `⌘,` 等常见系统/编辑保留键）。
2. **纯引擎与冲突检测 (`KeyboardShortcutEngine.swift`)**：
   - `presetBindings(for:)` 返回 4 套各自零内部冲突的完整键位映射；
   - `detectConflicts(bindings:)` 确定性检出重复绑定与系统保留键告警；
   - `customizedCount(current:preset:)` 精确计算与当前预设的差异条数；
   - `swapBindings(actionA:actionB:in:)` 一键冲突互换；
   - `exportJSON(preset:overrides:)` / `importJSON(data:)` 带 schemaVersion 与合法性验证的安全编解码。
3. **持久化与 Demo 隔离 (`KeyboardShortcutStore.swift`)**：
   - `@MainActor @Observable final class KeyboardShortcutStore`（含 `shared` 单例与可注入 `UserDefaults` 初始化器），`--demo` 模式下强制内存隔离（不污染用户真实偏好）。
   - 提供 `applyPreset(_:)`, `setBinding(_:for:)`, `resetAction(_:)`, `resetAll()`, `swapConflict(_:with:)`, `effectiveCombo(for:)` 与 `resolvedBindings`。
4. **目录动态联动 (`ShortcutsCatalog.swift`)**：
   - 保持既有 `groups(localeCode:otpShortcutDisplay:)` 签名完全兼容，并新增 `groups(localeCode:otpShortcutDisplay:customBindings:)` 重载，实时投影自定义按键徽章到 `?` 速查面板。
5. **Atelier UI 闭环**：
   - `KeyboardShortcutsStudioSheetView.swift`（760×580）：
     - 顶部 4 预设分段切换器 + 差异计数胶囊（如“已自定义 2 项”）+ 冲突告警横幅；
     - 分类筛选胶囊与关键词搜索栏；
     - 每行动作支持点击进入「等待按键…」录制态（使用局部 `NSEvent.addLocalMonitorForEvents(matching: .keyDown)`，`Esc` 取消，`⌫` 恢复默认，视图消失与失活时严格清理 monitor 防泄漏）；
     - 冲突行实时显示红/橙告警徽章并提供「互换」或「还原」快捷按钮；
     - 底栏支持「全部重置」、JSON 导出/导入（`NSSavePanel` / `NSOpenPanel`）与「完成」。
   - `KeyboardShortcutsSettingsCardView.swift`：挂载至 `SettingsView+General.swift`（当前 634 行），展示当前预设、自定义项数、冲突提示徽章及「自定义快捷键…」按钮。
   - `ShortcutsCheatSheetView.swift`（当前 189 行）：读取 `KeyboardShortcutStore.shared.resolvedBindings` 动态渲染最新按键，并在 footer 增加轻量「自定义…」按钮直达 `KeyboardShortcutsStudioSheetView`。
6. **双语对齐 (`KeyboardShortcutL10n.swift`)**：
   - 100% `en` / `zh-Hans` 键值对齐并受单测校验。

## 3. 非目标（Non-Goals）
- 不修改在途占用的任何文件；不触碰 Rust 或第三方 Swift 包；
- 不在此票中重写全仓 `MainSplitView` / `MessageListView` 的硬编码 `.keyboardShortcut` 修饰符分发层（后续可在独立路由票中把命令监听器切到 `KeyboardShortcutStore.shared`）；本票完成完整的数据模型、预设、冲突检测、录制工坊、导入导出与 `?` 速查面板动态联动闭环。

## 4. 验证标准
- `apple/Tests/PlumeModelsTests/KeyboardShortcutStudioTests.swift` 覆盖：4 套预设零内部冲突校验、重复冲突检出、系统保留键检出、swap/reset/差异计数、JSON 导出导入往返与损坏 JSON 拒绝、`ShortcutsCatalog` 动态覆盖投影、Demo 内存隔离、EN/ZH 100% 双语键对齐。
- `bash scripts/check-file-lines.sh` 全绿；`swift test --package-path apple --disable-xctest --filter KeyboardShortcutStudioTests` 与 `swift build --package-path apple --disable-index-store` 通过。
- 主控合入后通过 Zero-Hijack Peekaboo 验收 `--open-settings general` 与 `--view unified_inbox` 下 Light/Dark、EN/ZH-Hans 排版。
