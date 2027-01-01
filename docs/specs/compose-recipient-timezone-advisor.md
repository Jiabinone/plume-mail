# Spec: 写信窗收件人时区与礼貌发送时段雷达 (`compose-recipient-timezone-advisor`)

## 1. 背景与产品价值
Plume Mail 已有面向「预约会议」的双时区提议时段选择器（`ComposeMeetingTimesPopoverView`）和面向「发送者本人」的非工作时间提醒（`compose-smart-send-later`），但在**日常写信给跨国同事/客户**时（例如北京晚 11 点发给伦敦或东京），用户仍看不到对方此刻的当地时间，容易在对方深夜或周末打扰收件人。

本功能在写信窗收件人栏正下方提供 **100% 本地、零第三方依赖、零网络调用** 的收件人时区与礼貌发送时段雷达，支持手动记忆联系人/域名时区与一键按对方下个工作日早晨定时发送。

## 2. 核心设计
### 2.1 纯 Swift 数据模型（`RecipientTimezoneModels.swift`）
- `RecipientTimezoneConfidence`: `.confirmed`（用户显式指定或邮箱/域名覆盖）、`.estimated`（基于常见国家/地区 TLD 保守推断）。
- `RecipientCourtesyStatus`: `.workingHours`（工作日 09:00–18:00）、`.earlyEvening`（18:00–21:00）、`.quietHours`（21:00–09:00）、`.weekend`（周六/周日）。
- `RecipientTimezoneOverride`: `{ scopeKey: String, isDomainScope: Bool, timeZoneId: String, updatedAt: Date }`。
- `RecipientTimezoneEntry`: 包含邮箱地址、显示名、域名、`TimeZone`、来源置信度、对方本地 `HH:mm`、相对本机偏移小时数、礼貌状态、`isSameDayOffset`（`yesterday`/`today`/`tomorrow`）、`localWeekdayIndex`（1..=7）与是否需要提示。
- `PoliteSendSuggestion`: `{ targetDate: Date, reasonKey: String, impactedCount: Int, coveredRecipientNames: [String] }`。
- 内置精选 IANA 时区列表 `RecipientTimezonePreset`（覆盖 UTC、伦敦、巴黎、柏林、纽约、芝加哥、丹佛、旧金山、多伦多、迪拜、新加坡、上海/北京、香港、首尔、东京、悉尼等高频商务时区）。

### 2.2 纯确定性时区与最优发送时刻引擎（`RecipientTimezoneEngine.swift`）
- 从 `to` / `cc` / `bcc` 文本中解析去重后的收件人（支持 `"Name" <user@domain>` RFC 5322 格式与中英逗号/分号分隔）。
- **时区解析优先级**：
  1. 完整邮箱地址覆盖（小写精确匹配）→ `.confirmed`
  2. `@domain` 域名覆盖 → `.confirmed`
  3. 保守国家/地区 TLD 启发式（`.jp`/`.co.jp` → `Asia/Tokyo`、`.uk`/`.co.uk` → `Europe/London`、`.de` → `Europe/Berlin`、`.fr` → `Europe/Paris`、`.au`/`.com.au` → `Australia/Sydney`、`.sg` → `Asia/Singapore`、`.kr`/`.co.kr` → `Asia/Seoul`、`.ca` → `America/Toronto`、`.cn` → `Asia/Shanghai`、`.hk` → `Asia/Hong_Kong`、`.tw` → `Asia/Taipei`、`.ch` → `Europe/Zurich`、`.nl` → `Europe/Amsterdam`）→ `.estimated`
  4. 无匹配则忽略（不猜测 `.com`/`.io` 等通用域名，杜绝噪音误报）。
- **过滤与去重**：仅展示与本机 `TimeZone.current` 存在不同 UTC 偏移（`secondsFromGMT` 不同）或已被用户显式设置的收件人；当存在多个同域收件人时在紧凑条中聚合展示并注明人数。
- **礼貌发送时段求解（`suggestNextPoliteSendTime`）**：
  - 当至少有 1 位收件人处于 `.quietHours` 或 `.weekend` 时触发建议。
  - 以未来 72 小时内每 30 分钟为步长搜索最早满足「所有已识别收件人尽量处于工作时间」的时刻；若全球跨度无法同时满足，则取最先进入工作日 09:00 的被影响收件人的工作晨间时刻（至少晚于当前时间 30 分钟）。
- **Demo 样本支持**：提供 `demoSeedEntries()` / `demoRecipientLine()`（含东京/伦敦/旧金山真实感收件人），在 `--demo` 下当写信窗收件人未含跨时区联系人时，在弹窗或「加载示例」按钮中一键演示，不污染用户真实草稿与偏好。

### 2.3 本地持久化与 `--demo` 隔离（`RecipientTimezoneStore.swift`）
- `@Observable` 或值语义 + `UserDefaults` JSON 持久化（支持注入自定义 `UserDefaults` 便于单测）；
- `--demo` 模式下使用纯内存字典隔离，绝不读写用户真实 `UserDefaults`；
- 提供 `setOverride(emailOrDomain:isDomain:timeZoneId:)`、`removeOverride(scopeKey:)`、`clearAll()`。

### 2.4 双语本地化（`RecipientTimezoneL10n.swift`）
- 完整对称的 `en` / `zh-Hans` 字典（标题、状态徽章、置信度标签、昨日/明日/今日偏移、定时发送按钮、清除覆盖、无差异空态、无障碍文案、Demo 加载按钮）。

### 2.5 SwiftUI 紧凑条与时区顾问浮层（`ComposeRecipientTimezoneStripView.swift`）
- 挂载于 `ComposeWindowView+Header.swift` 中 `ComposeIdentityBannerView` 正下方（增量 ≤ 20 行，保持宿主 < 670 行，远低于 800 行红线）。
- **零打扰隐身原则**：无跨时区收件人且非手动打开时高度为 0 不占空间（`--demo` 模式下可展示一行极轻的「跨时区演示」图标胶囊以便快速体验与验收）。
- 有跨时区收件人时显示紧凑 Atelier 单行胶囊条（横向可滚动防溢出）：
  - 每个胶囊展示城市/时区短名、实时 `HH:mm` 与状态圆点（绿=工作时段、琥珀=傍晚、靛蓝/灰=深夜或周末，估计值加虚线/轻标）；
  - 若有静默时段收件人，右侧紧跟「建议定时」胶囊按钮（点击直接调用 `onScheduleAt(suggestion.targetDate)` 填入 `scheduleDate` 并展开 `showSchedulePicker = true`）；
  - 点击任意胶囊展开 360pt Atelier 顾问浮层：展示每位收件人的 24 小时工作窗口迷你进度条（遵循 `accessibilityReduceMotion`）、当前时刻刻度线、按「仅此联系人 / 整个域名」切换时区选择器（`Picker`）、重置为自动推断，以及底部「按建议时间定时发送」主按钮。

## 3. 非目标（Non-Goals）
- 不修改 Rust crate、daemon RPC 或 SQLite 表；
- 不发起任何外部 IP/Geo/时区网络查询；
- 不修改 `ComposeWindowView.swift` 或 `ComposeWindowView+Toolbar.swift`（直接复用已存在的 `scheduleDate` 与 `showSchedulePicker` 状态）。

## 4. 测试与验收标准
- `RecipientTimezoneTests.swift` 覆盖：
  - RFC 5322 收件人解析、去重与无效项过滤；
  - 优先级矩阵：邮箱覆盖 > 域名覆盖 > TLD 启发式 > 通用域名不误猜；
  - 不同偏移/DST 日期下 `HH:mm`、跨日偏移（yesterday/tomorrow）与 4 种礼貌状态判定；
  - 单/多收件人 `suggestNextPoliteSendTime` 求解（深夜转次日 09:00、周五晚/周六转下周一 09:00、全球跨区回退逻辑）；
  - `RecipientTimezoneStore` 持久化、覆盖更新/删除与 `--demo` 隔离；
  - `RecipientTimezoneL10n` EN/ZH-Hans 键集与占位符 100% 对齐。
- `bash scripts/check-file-lines.sh` 全绿，`swift test --package-path apple --disable-xctest --filter RecipientTimezoneTests` 全部通过。
