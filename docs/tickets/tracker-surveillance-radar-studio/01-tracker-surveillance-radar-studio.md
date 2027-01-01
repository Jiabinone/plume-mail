# Ticket: tracker-surveillance-radar-studio-01

## 标题
追踪像素网络归因透视与隐私监控排行榜工坊

## 规格引用
- `docs/specs/tracker-surveillance-radar-studio.md`

## Owned Paths（严禁越界）
- `apple/Sources/PlumeModels/TrackerRadarModels.swift`（新建）
- `apple/Sources/PlumeModels/TrackerRadarEngine.swift`（新建）
- `apple/Sources/PlumeModels/TrackerRadarL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/TrackerRadarSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/PrivacyPolicyDashboardView.swift`（最小接线：厂商归因微章、工坊入口按钮与 sheet host）
- `apple/Tests/PlumeModelsTests/TrackerRadarTests.swift`（新建）

## 实现步骤
1. 在 `PlumeModels` 实现 `TrackerRadarModels.swift`、`TrackerRadarEngine.swift`（45+ 真实追踪域名后缀库、严格子域边界匹配防仿冒、A–F 暴露评级、按域名/厂商双聚合、策略回填、CSV/Markdown 导出及 `--demo` 展示样本）、`TrackerRadarL10n.swift`（100% EN/ZH 对齐）。
2. 实现 `TrackerRadarSheetView.swift`（780×580 Atelier Sheet），支持 KPI 条、类别分布微条、按域名/按厂商切换、关键词/类别过滤、一键调用 `upsertDomainPolicy` 回调治理域名（拦截/可疑/信任）、复制域名及导出 CSV/Markdown。
3. 在 `PrivacyPolicyDashboardView.swift` 最小接入内联厂商徽章与「透视工坊 / Inspect」入口按钮，并在 `--demo` 下对空追踪统计安全回退至演示样本；确保文件总行数 ≤ 800 行。
4. 编写 `TrackerRadarTests.swift` 覆盖归因、反仿冒边界、评级、聚合、策略优先级、导出转义与 L10n 对称性。

## 验收检查
- [ ] `bash scripts/check-file-lines.sh` 通过（生产 ≤ 800 行，测试 ≤ 1000 行）
- [ ] `swift test --package-path apple --disable-xctest --filter TrackerRadarTests` 全部通过
- [ ] `swift build --package-path apple` 零错误零警告
- [ ] `--open-settings privacy` 下可见追踪域名厂商徽章及可打开的「透视工坊」弹窗，域名策略治理按钮真实调用 `upsertDomainPolicy` RPC