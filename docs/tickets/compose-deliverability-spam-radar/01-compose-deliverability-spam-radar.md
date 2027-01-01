# Ticket 01: 写信投递可达性与反垃圾风险雷达

## 目标
为 Plume Mail 写信窗增加纯本地、零延迟、零第三方依赖的 **投递可达性与反垃圾风险雷达（`compose-deliverability-spam-radar-01`）**，实时发现容易落入 Gmail/Outlook 垃圾箱的主题、正文、链接与结构隐患，并提供安全的一键修复。

## Owned Paths（严禁越界）
- `apple/Sources/PlumeModels/ComposeDeliverabilityEngine.swift`（新建）
- `apple/Sources/PlumeModels/ComposeDeliverabilityL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeDeliverabilityPopoverView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeMarkdownToolbarView.swift`（轻量挂载雷达胶囊）
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`（计算 `deliverabilityReport` 并连接一键规范主题/撤销回调）
- `apple/Tests/PlumeModelsTests/ComposeDeliverabilityTests.swift`（新建）

## 实现要点
1. 复用 `ComposeSignatureHelper.splitBodyAndSignature` 剥离签名与 `>` 引用行，确保历史来信不造成误报。
2. 严禁修改 `ComposeWindowView+Toolbar.swift`、`ComposeWindowView+Header.swift` 或任何 `ComposeMailMerge*` 文件（在途冲突隔离）。
3. `ComposeMarkdownToolbarView` 在 Plain 与 Markdown 模式下保持紧凑单行无裁切（宽窄窗口通过 `ViewThatFits` 自适应为图标+分数）。
4. `normalizeSubject` 仅修改连续标点/空白/整句全大写英文字母，保留 `API`、`PR`、`CEO`、`PDF`、`Q1`–`Q4` 等常见缩略词；UI 提供即时撤销按钮。
5. `ComposeDeliverabilityL10n` 保证 `en` 与 `zh-Hans` 键值及占位符 100% 对齐，全面适配 Light/Dark 与 `accessibilityReduceMotion`。

## 验证命令
- `swift test --package-path apple --disable-xctest --filter ComposeDeliverabilityTests`
- `swift build --package-path apple --target PlumeApp`
- `bash scripts/check-file-lines.sh`
