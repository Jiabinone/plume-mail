# Spec: 邮件列表自定义触控板滑动分拣手势与防误触设置（Customizable Swipe Triage）

## 1. 背景与痛点
当前 `MessageListView+Actions.swift` 中的触控板双指滑动分拣动作完全硬编码：
- 向左滑（Trailing）固定为「归档 + 删除」且强制开启 `allowsFullSwipe: true`；
- 向右滑（Leading）固定为「切换已读/未读」。

对于高频 macOS 邮件用户（尤其是习惯 Apple Mail、Spark、Mimestream 或 Superhuman 的用户）：
1. 无法将左/右滑绑定到自己最高频的分拣动作（如置顶、星标、稍后提醒 `Snooze`、标记待回复、静音会话）；
2. 强制全滑极易导致误操作（例如滑动过头触发归档或删除），缺少「全滑触发主动作」开关保护。

## 2. 产品方案
### 2.1 数据模型与持久化（`PlumeModels`）
- 新增 `SwipeTriageAction: String, CaseIterable, Codable, Identifiable, Sendable`：
  - `.archive`（归档 / 废纸篓或归档箱内自动显示为「移回收件箱」）
  - `.delete`（删除 / 废纸篓内自动显示为「永久删除」）
  - `.toggleRead`（标记已读/未读）
  - `.toggleStar`（加星/取消星标）
  - `.togglePin`（置顶/取消置顶）
  - `.snooze`（稍后提醒，打开现有 `SmartSnoozeController`）
  - `.toggleNeedsReply`（标记/取消待回复）
  - `.muteThread`（静音/取消静音会话）
  - `.none`（无动作，仅用于可选次动作或关闭某一侧手势）
- 新增 `SwipeTriageConfiguration: Equatable, Codable, Sendable`：
  - `leadingPrimary: SwipeTriageAction`（默认 `.toggleRead`）
  - `leadingSecondary: SwipeTriageAction`（默认 `.none`）
  - `trailingPrimary: SwipeTriageAction`（默认 `.archive`）
  - `trailingSecondary: SwipeTriageAction`（默认 `.delete`）
  - `allowsFullSwipe: Bool`（默认 `true`）
  - 提供纯函数 `resolvedActions(for edge: SwipeTriageEdge) -> [SwipeTriageAction]`：自动剔除 `.none` 并在主次动作相同时去重，避免同一侧出现两个相同按钮。
- 新增 `SwipeTriagePreferences`：
  - 正常模式下持久化到 `UserDefaults`（JSON 编码存储于 `plume.swipeTriageConfig.v1`）并发送 `Notification.Name.plumeSwipeTriageConfigDidChange`；
  - `--demo` 模式下严格内存态隔离，绝不污染用户真实 `UserDefaults`；
  - 提供 `resetToDefault()` 恢复默认预设。

### 2.2 设置页交互体验（`SwipeGestureSettingsSectionView.swift` + `SettingsView+General.swift`）
- 在 **设置 → 通用** 新增符合 Plume Atelier 视觉体系的「触控板滑动手势」独立设置卡片：
  - **可视化双向滑动预览条**：以紧凑优雅的胶囊卡片示意「向右滑（Leading）← 邮件行 → 向左滑（Trailing）」，实时渲染用户当前配置的主/次动作图标与语义色标签（变更时平滑过渡）；
  - **向右滑（Leading）**主动作与次动作下拉选择器；
  - **向左滑（Trailing）**主动作与次动作下拉选择器；
  - **全滑触发主动作（Full Swipe）**开关（附防误触说明文案）；
  - 右上角提供仅在非默认配置时出现的「恢复默认」按钮。

### 2.3 邮件列表动态绑定（`MessageListView+Actions.swift`）
- 订阅 `SwipeTriagePreferences` 当前配置（监听通知同步刷新）；
- 将 `.swipeActions(edge: .trailing, allowsFullSwipe: ...)` 与 `.swipeActions(edge: .leading, allowsFullSwipe: ...)` 改造为按配置动态构建；
- 每个动作复用 `AppStore` 既有真实能力（含撤销栈、上下文废纸篓/归档判断、草稿不触发 Snooze 防护），严禁留假按钮。

## 3. 双语与红线约束
- 新增 `SwipeTriageL10n.swift`，完整提供中英双语键并在单元测试中校验 100% 键对齐；
- 零第三方 Swift 依赖；
- 所有新建与修改文件严格 ≤ 800 行（测试文件 ≤ 1,000 行）。

## 4. 验收标准
- `swift test --package-path apple --disable-xctest` 通过（包含 `SwipeTriageTests`）；
- `bash scripts/build-macos-app.sh --fast --install` 构建安装成功；
- Zero-Hijack 后台截图验收 `--open-settings general`（浅/深色、中/英文）与 `--view unified_inbox` 经 `decision-gate` `ui-qa` 判定 PASS；
- `bash scripts/check-file-lines.sh` 通过。
