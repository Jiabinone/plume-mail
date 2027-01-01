# Ticket: notification-rules-matrix-01 — 通知规则矩阵与锁屏隐私预览（分类/账号/域名过滤）

## 所属规格
- `docs/specs/notification-rules-matrix.md`

## 目标范围（Owned Paths）
- `apple/Sources/PlumeModels/NotificationRulesModels.swift`（新建）
- `apple/Sources/PlumeModels/NotificationRulesStore.swift`（新建）
- `apple/Sources/PlumeModels/NotificationRulesL10n.swift`（新建）
- `apple/Sources/PlumeApp/Services/NotificationService.swift`
- `apple/Sources/PlumeApp/State/AppStore+Events.swift`
- `apple/Sources/PlumeApp/Views/NotificationRulesSectionView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SettingsView+General.swift`
- `apple/Tests/PlumeModelsTests/NotificationRulesTests.swift`（新建）

## 实施清单
1. **模型与决策引擎 (`NotificationRulesModels.swift`)**：
   - 定义 `NotificationDeliveryMode`、`NotificationContentPrivacy`、`AccountNotificationMode`、`SenderNotificationRule`、`NotificationRulesConfig`、`NotificationEvalInput`、`NotificationEvalResult`。
   - 实现 `NotificationRulesEngine.evaluate(...)`：覆盖精确邮箱/`@domain` 匹配（`muted` > `always`）、OTP 快通、账号级策略、分类矩阵及三种锁屏隐私脱敏渲染（`full` / `senderAndSubject` / `minimal`）。
   - 对用户输入的域名/邮箱做 trim、lowercased、去重与合法性校验。
2. **持久化与 Demo 隔离 (`NotificationRulesStore.swift`)**：
   - 提供 `NotificationRulesStore`（支持注入 `UserDefaults` 与内存 demo 隔离），封装配置加载/保存、重置默认、新增/删除/切换发件人例外与 demo 预设种子。
3. **双语字典 (`NotificationRulesL10n.swift`)**：
   - 提供完整 `en` / `zh-Hans` 字典、公开键集合及 `string` / `format` 辅助函数。
4. **通知链路接入 (`NotificationService.swift` & `AppStore+Events.swift`)**：
   - 在 `notifyNewMail` 与 `notifyOtp` 中增加带默认值的 `accountId`、`senderAddress`、`category` 参数。
   - 调用 `NotificationRulesEngine.evaluate(...)`：静默抑制时直接返回；`silentBanner` 不设 `content.sound`；`contentPrivacy` 实时重写通知 `title`/`subtitle`/`body`；仍保持与 `FocusModeController` 暂存队列的完整兼容。
   - 在 `AppStore+Events.swift` 的 `.newMessage` 与 `.verificationCodeDetected` 中传入对应字段。
5. **Atelier 设置卡片与 Studio 弹窗 (`NotificationRulesSectionView.swift` & `SettingsView+General.swift`)**：
   - 在 `SettingsView+General.swift` 中仅轻量挂载 `NotificationRulesSettingsCard`（控制在 650 行内）。
   - `NotificationRulesSectionView.swift` 提供紧凑摘要卡片 + 弹窗工坊：分类矩阵、按账号覆盖、隐私预览分段选择器与实时模拟 macOS 通知横幅、发件人/域名例外列表管理、以及底部实时规则模拟器（选账号/分类/输邮箱，即时展示是否弹窗、是否响铃、原因标签）。
6. **单元测试 (`NotificationRulesTests.swift`)**：
   - 覆盖规则优先级（精确邮箱静音 > 域名放行 > 账号覆盖 > 分类默认）、锁屏隐私脱敏三种模式、持久化重载与 demo 隔离、非法规则清洗、以及 EN/ZH L10n 100% 键对称与占位符对齐。

## 验收标准
- `swift test --package-path apple --disable-xctest --filter NotificationRulesTests` 全绿。
- `bash scripts/check-file-lines.sh` 通过（所有新建与修改文件 ≤ 800/1,000 行）。
- `bash scripts/build-macos-app.sh --fast --install` 编译成功，在 `--demo --open-settings general` 下中英文、浅深色视觉整洁无截断重叠。
