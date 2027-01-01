# Ticket: attachment-version-diff-studio-01

## 目标
端到端实现跨邮件附件版本智能配对与对比工坊（纯 Swift 零依赖，无 Rust 改动）。

## 允许修改/新建文件（owned_paths）
- `apple/Sources/PlumeModels/AttachmentVersionDiffModels.swift`（新建）
- `apple/Sources/PlumeModels/AttachmentVersionDiffEngine.swift`（新建）
- `apple/Sources/PlumeModels/AttachmentVersionDiffL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/AttachmentVersionDiffSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift`（仅增加 `@State private var showVersionDiff`、紧凑 `diffButton` 与 `.sheet(isPresented: $showVersionDiff)` 接线，控制在 +35 行内）
- `apple/Tests/PlumeModelsTests/AttachmentVersionDiffTests.swift`（新建）

## 关键复用契约（已对照源码核实）
- `IndexedAttachmentItem`（`id`, `messageId`, `partId`, `filename`, `contentType`, `sizeBytes`, `messageDateTs`, `displaySender`, `subject`）
- `AttachmentContentExtractor.isSupported(filename:contentType:)`、`AttachmentContentExtractor.extract(data:filename:contentType:)`
- `PlumeAPIClient.downloadAttachment(messageId:partId:) -> AttachmentDownloadResult`
- `store.openMessageInInbox(id:)` 跳转原邮件

## 验收标准
1. 单测覆盖：文件名版本后缀归一与自动配对（`_v1`/`_v2`/`_final`/`(2)`/日期）、行级 LCS 与词级 inlineSegments（中英混合）、大文本快速回退安全边界、CSV RFC 4180 引号解析与单元格语义 diff、相似度计算与 `hunkIndices`、Markdown 导出含 `plume://message/<id>`、`AttachmentVersionDiffL10n` 双语键集与占位符 100% 对称。
2. `AttachmentsHubView` 头部按钮单行对齐不换行、不遮挡已有搜索框与账本按钮；`--demo` 下打开对比工坊即刻展示预置合同 PDF 与预算 CSV 两对版本差异，并支持 Unified / Side-by-Side / Table 三模式与「仅看变更」切换。
3. `swift build --package-path apple`、定向 `swift test --package-path apple --disable-xctest --filter AttachmentVersionDiffTests` 与 `bash scripts/check-file-lines.sh` 全绿。
