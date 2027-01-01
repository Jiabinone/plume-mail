# Ticket: compose-confidential-watermark-01

## 目标
端到端实现写信附件机密水印工坊（PDF 矢量多页 + 图片水印，纯 Swift 零依赖，与 `compose-image-privacy-scrubber-01` 模式对齐）。

## 允许修改/新建文件（owned_paths）
- `apple/Sources/PlumeModels/ComposeWatermarkModels.swift`（新建）
- `apple/Sources/PlumeModels/ComposeWatermarkEngine.swift`（新建）
- `apple/Sources/PlumeModels/ComposeWatermarkL10n.swift`（新建）
- `apple/Sources/PlumeApp/State/AppStore+ComposeWatermark.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWatermarkPopoverView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeAttachmentBudgetBarView.swift`（新增可选回调与紧凑水印入口芯片，增量 ≤ 45 行）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`（接线 `AppStore+ComposeWatermark` 回调，增量 ≤ 15 行）
- `apple/Tests/PlumeModelsTests/ComposeWatermarkTests.swift`（新建）

## 关键复用契约（已对照源码核实）
- 参照 `apple/Sources/PlumeApp/State/AppStore+ImagePrivacy.swift` 的 `sessionId` 防竞态替换与旧 `uploadId` 回收模式
- `client.uploadAttachment(filename:contentType:data:)` 与 `client.deleteAttachment(uploadId:)`
- `ComposeAttachment`（`id`, `uploadId`, `filename`, `contentType`, `sizeBytes`, `path`, `isUploading`, `error`）
- `ComposeDraftState`（`store.composeState.attachments`, `store.composeState.sessionId`, `store.composeState.to`）
- **严禁触碰** `ComposeWindowView+Header.swift` 与 `ComposeRecipientTimezoneStripView.swift`（在途票占用）

## 验收标准
1. 单测覆盖：`resolveText` 宏拼接（预设/自定义/收件人/日期/超长截断）、`watermarkedFilename` 防重复后缀、`makeDemoConfidentialPDF()` 2 页 PDF 水印渲染后页数保持 2 且可被 `PDFDocument` 重新解析且字节数合理变化、PNG/JPEG 图片水印渲染成功且尺寸保持一致、三种布局（`.diagonalTiled`/`.centerDiagonal`/`.bottomBanner`）不崩溃、非法字节安全返回 `nil`、`renderPreviewImage` 生成非空缩略图、`ComposeWatermarkL10n` 双语键集与占位符 100% 对称。
2. 写信窗附件栏在存在 PDF/图片附件时显示紧凑水印按钮（`PLUME_DEMO_ATTACHMENTS=budget` 下同样可用），打开浮层可实时预览并点击应用水印，完成后状态切为已加水印徽章。
3. `swift build --package-path apple`、定向 `swift test --package-path apple --disable-xctest --filter ComposeWatermarkTests` 与 `bash scripts/check-file-lines.sh` 全绿。
