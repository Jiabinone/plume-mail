# Ticket: bounce-ndr-recovery-radar-01

## 标题
退信与投递失败（DSN / RFC 3464）诊断与联系人卫生雷达

## 规格引用
- `docs/specs/bounce-ndr-recovery-radar.md`

## Owned Paths（严禁越界）
- `apple/Sources/PlumeModels/BounceRecoveryModels.swift`（新建）
- `apple/Sources/PlumeModels/BounceRecoveryEngine.swift`（新建）
- `apple/Sources/PlumeModels/BounceRecoveryStore.swift`（新建）
- `apple/Sources/PlumeModels/BounceRecoveryL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/BounceDiagnosticCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/BounceRecoverySheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SentReplyRadarBarView.swift`（最小接线：新增「退信雷达」入口按钮与 sheet host）
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`（最小接线：在 `messageReadingCanvas` 卡片栈挂载 `BounceDiagnosticCardView`）
- `apple/Tests/PlumeModelsTests/BounceRecoveryTests.swift`（新建）

## 实现步骤
1. 在 `PlumeModels` 创建 `BounceRecoveryModels.swift`、`BounceRecoveryEngine.swift`、`BounceRecoveryStore.swift`、`BounceRecoveryL10n.swift`，确保零第三方依赖、确定性解析、防误报反例护栏、RFC 4180 CSV / Markdown 导出、`--demo` 隔离与 100% EN/ZH 对齐。
2. 创建 `BounceDiagnosticCardView.swift` 与 `BounceRecoverySheetView.swift`（Atelier 视觉 token：`PlumeMetrics`、`PlumeTypography`、`plumePalette`，兼容 Light/Dark 与 `accessibilityReduceMotion`）。
3. 在 `SentReplyRadarBarView.swift` 顶部操作行加入紧凑「退信雷达 / Bounces」按钮并挂载 `BounceRecoverySheetView`（使用 `store.openWindow` 打开 Compose、`store.selectMessage` 或 `openMessageInInbox` 定位邮件）。
4. 在 `MessageDetailView.swift` 的 `messageReadingCanvas` 中仅对命中退信特征的邮件展示 `BounceDiagnosticCardView`（控制增量 ≤ 20 行）。
5. 编写 `BounceRecoveryTests.swift` 覆盖解析、防误报、分类、Store、导出与 L10n 对齐。

## 验收检查
- [ ] `bash scripts/check-file-lines.sh` 通过（生产 ≤ 800 行，测试 ≤ 1000 行）
- [ ] `swift test --package-path apple --disable-xctest --filter BounceRecoveryTests` 全部通过
- [ ] `swift build --package-path apple` 零错误零警告
- [ ] `--demo --view sent` 点击「退信雷达」可见 4 条逼真中英退信诊断样本，所有按钮均有真实本地/UI 行为（无假按钮）
- [ ] 遵循 `accessibilityReduceMotion`，Light/Dark 与 EN/ZH-Hans 文本不截断