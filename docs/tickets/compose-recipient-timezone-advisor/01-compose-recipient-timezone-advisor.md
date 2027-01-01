# Ticket: compose-recipient-timezone-advisor-01

- **Spec**: `docs/specs/compose-recipient-timezone-advisor.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--view unified_inbox"]`
- **Owned Paths**:
  - `apple/Sources/PlumeModels/RecipientTimezoneModels.swift` (new)
  - `apple/Sources/PlumeModels/RecipientTimezoneEngine.swift` (new)
  - `apple/Sources/PlumeModels/RecipientTimezoneStore.swift` (new)
  - `apple/Sources/PlumeModels/RecipientTimezoneL10n.swift` (new)
  - `apple/Sources/PlumeApp/Views/ComposeRecipientTimezoneStripView.swift` (new)
  - `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift` (minimal wiring <= 20 lines; current 646 lines, must stay <= 800)
  - `apple/Tests/PlumeModelsTests/RecipientTimezoneTests.swift` (new)

## 任务清单
1. 新建 `RecipientTimezoneModels.swift`（置信度、礼貌状态、覆盖项、时区条目、建议发送时间、精选商务 IANA 时区预设）。
2. 新建 `RecipientTimezoneEngine.swift`（RFC 5322 收件人解析、email > domain > 保守 TLD 推断、实时本地时间与跨日偏移、4 档礼貌状态、未来 72h 最优工作时段求解器、Demo 示例生成器）。
3. 新建 `RecipientTimezoneStore.swift`（支持自定义 `UserDefaults` 注入与 `--demo` 纯内存隔离的覆盖增删改查）。
4. 新建 `RecipientTimezoneL10n.swift`（EN 与 ZH-Hans 键值/占位符 100% 对称）。
5. 新建 `ComposeRecipientTimezoneStripView.swift`（零打扰折叠胶囊条 + 360pt Atelier 顾问浮层：24h 工作窗口迷你条、按邮箱/域名覆盖时区、清除覆盖、一键建议定时发送，严格遵循 `PlumePalette`、`PlumeMetrics`、`accessibilityReduceMotion`）。
6. 在 `ComposeWindowView+Header.swift` 中 `ComposeIdentityBannerView` 正下方挂载 `ComposeRecipientTimezoneStripView`，`onScheduleAt` 回调直接设置 `scheduleDate = date; showSchedulePicker = true`（严禁修改 `ComposeWindowView.swift` 或 `ComposeWindowView+Toolbar.swift`）。
7. 新建 `RecipientTimezoneTests.swift` 覆盖全部核心逻辑、持久化隔离、跨日/周末边界与 EN/ZH 本地化对称性校验。

## 验收命令
- `swift test --package-path apple --disable-xctest --filter RecipientTimezoneTests`
- `bash scripts/check-file-lines.sh`
