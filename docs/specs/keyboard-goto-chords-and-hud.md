# Gmail/Superhuman-Style `G` Two-Key Chord Navigation & Floating HUD

## 1. 背景与目标
重度高频邮件用户（从 Gmail / Superhuman / Linear 迁移而来）最核心的键盘肌肉记忆是两键跳转和弦（`g` + 目标键），例如 `g i` 回收件箱、`g s` 看星标、`g d` 看草稿、`g t` 看已发送、`g a` 看附件中心。相比需要记住数字映射的 `⌘1`–`⌘5`，语义化双键和弦覆盖全部 12+ 视图且单手即可盲打完成。

本规格书定义一套零延迟、防文本输入冲突、带优雅毛玻璃键帽提示条（Floating Chord HUD）的 `G` 双键跳转和弦系统，并同步纳入 `?` / `⌘/` 快捷键速查浮层。

## 2. 和弦映射表（`GoToChordModels.swift`）
在主窗口非文本输入、非弹窗（命令面板/快捷键浮层/智能稍后提醒浮层均关闭）状态下，按下无修饰键的 `g` 进入和弦等待态（1.8 秒自动超时），随后按下第二键触发跳转：

| 和弦 | 目标（`GoToChordTarget`） | 说明 |
| --- | --- | --- |
| `g` `i` | `.smartFolder(.unifiedInbox)` | 统一收件箱 |
| `g` `r` | `.smartFolder(.needsReply)` | 待回复 |
| `g` `f` | `.smartFolder(.followUp)` | 跟进提醒 |
| `g` `z` | `.smartFolder(.snoozed)` | 稍后提醒 |
| `g` `o` | `.smartFolder(.verificationCodes)` | 验证码 |
| `g` `s` | `.smartFolder(.starred)` | 已星标 |
| `g` `c` | `.smartFolder(.scheduled)` | 定时发件箱 |
| `g` `d` | `.smartFolder(.drafts)` | 草稿箱 |
| `g` `t` | `.smartFolder(.sent)` | 已发送 |
| `g` `a` | `.smartFolder(.attachments)` | 附件与票据中心 |
| `g` `u` | `.smartFolder(.subscriptions)` | 订阅管理中心 |
| `g` `m` | `.smartFolder(.tempMail)` | 临时邮箱 |
| `g` `,` | `.openSettings` | 打开设置 |
| `Esc` / 其他键 | 取消等待态 | 立即收起 HUD，不产生副作用 |

## 3. 模型与双语设计（`PlumeModels`）
- **新增 `GoToChordModels.swift`**：
  - `GoToChordTarget: Equatable, Hashable, Sendable`（`.smartFolder(SmartFolder)` / `.openSettings`）。
  - `GoToChordBinding: Identifiable, Equatable, Sendable`（`key: String`, `keycap: String`, `target: GoToChordTarget`, `l10nKey: String`, `sfSymbol: String`）。
  - `GoToChordCatalog`：提供 `allBindings: [GoToChordBinding]`、快速索引 `resolve(secondKey: String) -> GoToChordTarget?`（大小写不敏感，去除首尾空白）。
  - `GoToChordStateMachine`（纯值类型状态机，便于 100% 确定性单测）：
    - `isArmed: Bool`
    - `handleKey(_ key: String) -> GoToChordResolution`（`.armed` / `.navigate(GoToChordTarget)` / `.cancelled` / `.ignored`）。
- **新增 `GoToChordL10n.swift`**：
  - 独立 EN / 简体中文词典（不修改 `Localization.swift`），覆盖 HUD 标题（`Go to…` / `跳转到…`）、各目标简称、`Esc` 取消提示及速查表条目文案。
- **修改 `ShortcutsCatalog.swift`**：
  - 在 `navigation` 分组新增一条 `G + …` 跳转和弦说明（通过 `GoToChordL10n.string(...)` 本地化），确保用户按 `?` / `⌘/` 能立刻发现完整和弦能力。

## 4. 状态控制器与浮动 HUD（`PlumeApp`）
- **新增 `GoToChordController.swift`**：
  - `@MainActor @Observable final class GoToChordController`：
    - 持有 `isArmed: Bool`、防泄漏自动超时任务（`1.8s` 后自动 `cancel()`）。
    - `handleKeyDown(characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> GoToChordAction`：
      - 若存在 `Command`/`Control`/`Option` 修饰键则忽略（已 armed 时自动取消，避免吞掉组合快捷键）。
      - `Esc`（`keyCode == 53`）在 armed 时消费事件并取消。
      - `g` 在未 armed 时进入 armed 并启动 1.8s 定时器。
      - armed 状态下收到匹配第二键则返回 `.navigate(target)` 并立即取消定时器；收到非匹配键则取消 armed 并放行或静默收起。
- **新增 `GoToChordHudView.swift`**：
  - 使用 `PlumeFloatingBar` 与 `PlumeKeycapBadge` 打造紧凑、不遮挡正文的底部毛玻璃提示条：
    - 顶行：`G` 键帽 + 「跳转到…」 + 右侧 `Esc` 取消提示；
    - 内容区：自适应两行网格展示高频和弦键帽与简短标签（支持直接点击任意项跳转，兼顾发现性与无障碍）。
    - 严格遵守 `@Environment(\.accessibilityReduceMotion)` 与 `PlumePalette` 浅深色对比度。
- **修改 `MainSplitView.swift`**：
  - 持有 `@State private var goToChordController = GoToChordController()`；
  - 在本地 `keyDownMonitor` 中（确认焦点不在文本输入、不在模态浮层内）优先路由给 `goToChordController`，命中 `.navigate(.smartFolder(folder))` 时切换 `store.selection = .smart(folder)`，命中 `.navigate(.openSettings)` 时调用 `openSettings()`；
  - 在底部浮层中展示 `GoToChordHudView`（当 `goToChordController.isArmed` 时显示）。
  - 仅增加约 25 行代码，`MainSplitView.swift` 保持在 ~685 行（远低于 800 行红线）。

## 5. 测试与验证
- **新增 `apple/Tests/PlumeModelsTests/GoToChordTests.swift`**：
  - 验证 `GoToChordCatalog.allBindings` 键位无重复、全部 13 个和弦均可精确解析（含大小写不敏感）；
  - 验证 `GoToChordStateMachine` 完整状态迁移（`g` → armed → `i` → navigate inbox → disarmed；`g` → `Esc` → cancelled；`g` → 未知键 → cancelled；未 armed 时按 `i` → ignored）；
  - 验证 `ShortcutsCatalog.groups(...)` 包含 `G` 和弦条目；
  - 验证 `GoToChordL10n` EN/ZH 键值 100% 对齐。
- 视觉验证：使用 `--demo --view unified_inbox` 验证快捷键速查表（`?`）与主界面布局无回归。
