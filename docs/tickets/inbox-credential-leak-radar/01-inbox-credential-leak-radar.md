# Ticket: `inbox-credential-leak-radar-01`

## 目标
交付跨收件箱明文凭据与敏感密钥泄漏巡检台（纯 Swift 零依赖、零明文驻留、EN/ZH 双语对齐、`--demo` 演示样本与完整单测），挂载于 **Settings → Privacy** 内的 `SecurityAuditCardView.swift`。

## 边界与 Owned Paths
- `apple/Sources/PlumeModels/CredentialLeakModels.swift`（新建）
- `apple/Sources/PlumeModels/CredentialLeakEngine.swift`（新建）
- `apple/Sources/PlumeModels/CredentialLeakStore.swift`（新建）
- `apple/Sources/PlumeModels/CredentialLeakL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/CredentialLeakRadarSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SecurityAuditCardView.swift`（最小增量接线 ≤ 25 行，保持 `init` 签名兼容）
- `apple/Tests/PlumeModelsTests/CredentialLeakTests.swift`（新建）

严禁修改 `PrivacyPolicyDashboardView.swift`、`MessageDetailView.swift` 或其他未列出文件。

## 验收标准
1. 所有检测结果绝不包含原始明文密钥；`fingerprint` 基于 `CryptoKit.SHA256`，`maskedPreview` 仅保留前缀与末 4 位。
2. 正确识别 6 大类别并过滤 `YOUR_API_KEY`、`example`、`PUBLIC KEY` 等常见占位符与反例。
3. `--demo --open-settings privacy` 下可见「密钥巡检 / Secret Radar」入口并能打开 780×560 工坊弹窗展示 5 条高拟真脱敏样本，支持状态切换（已轮换/忽略/恢复）、分类筛选、搜索、深度扫描、复制 Markdown 与导出 CSV。
4. `CredentialLeakStore` 支持注入 `UserDefaults`，`--demo` 模式下纯内存隔离。
5. `CredentialLeakL10n` 实现 100% EN / ZH-Hans 键集与占位符对称。
6. `bash scripts/check-file-lines.sh`、`swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter CredentialLeakTests` 全部通过。

## UI QA 启动参数
- `--open-settings privacy`（Light/Dark × EN/ZH-Hans，点击「密钥巡检 / Secret Radar」验收弹窗排版）