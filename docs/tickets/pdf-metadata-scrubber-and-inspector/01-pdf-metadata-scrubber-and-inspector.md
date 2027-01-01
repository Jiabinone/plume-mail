# Ticket: pdf-metadata-scrubber-and-inspector-01 — PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊

- **Spec**: `docs/specs/pdf-metadata-scrubber-and-inspector.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--view unified_inbox`

## 任务目标
端到端交付 Plume Mail 的纯本地「PDF 附件隐私检测与脱敏工坊」（补齐图片 EXIF 脱敏之后的 PDF 隐私盲区）：基于 macOS 原生 `PDFKit` + `CoreGraphics` 扫描 Author/Creator/Producer/时间戳/关键词/隐藏便签批注/大纲/表单域，支持策略勾选、真实重写脱敏、Before/After 复检对比及一键另存为 `-clean.pdf` 与 Markdown 审计报告。

## Owned Paths（严格限定，禁止越界）
- `apple/Sources/PlumeModels/PdfPrivacyModels.swift`
- `apple/Sources/PlumeModels/PdfPrivacyEngine.swift`
- `apple/Sources/PlumeModels/PdfPrivacyL10n.swift`
- `apple/Sources/PlumeApp/Views/PdfPrivacyInspectorSheetView.swift`
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift`（当前 644 行，最小接线 ≤ 24 行）
- `apple/Tests/PlumeModelsTests/PdfPrivacyTests.swift`

## 实现步骤
1. 新建 `PdfPrivacyModels.swift`：定义 `PdfRiskSeverity`、`PdfMetadataFieldKind`、`PdfMetadataField`、`PdfAnnotationFinding`、`PdfPrivacyInspectionReport`、`PdfScrubOptions`、`PdfScrubResult`。
2. 新建 `PdfPrivacyEngine.swift`（纯 `PDFKit` + `CoreGraphics`）：
   - 实现 `inspect(data:filename:)` 与 `scrub(data:filename:options:)`；
   - 脱敏后务必二次 `inspect` 校验真实残留（不虚报系统重填字段）；
   - 实现 `exportMarkdownReport(before:after:localeCode:)` 与 `suggestedCleanFilename(_:)`；
   - 实现 `makeDemoSensitivePDF()` 生成真实带 Author/Creator/Subject/Keywords/时间戳/书签/2 条便签批注的 2 页合法 PDF。
3. 新建 `PdfPrivacyL10n.swift`：确保 `en` 与 `zh-Hans` 键值 100% 完整对齐。
4. 新建 `PdfPrivacyInspectorSheetView.swift`（760×560 Atelier 弹窗）：文件摘要与风险评级、元数据表、批注发现清单、6 项脱敏开关、Before/After 对比结果横幅、复制 Markdown 报告、调用 `NSSavePanel` 脱敏并另存为。
5. 最小接线 `AttachmentsHubView+Detail.swift`：在 `AttachmentFlowLayout` 操作栏内针对 PDF 附件展示「PDF 隐私 / PDF Privacy」按钮，加载字节（复用 `store.client.downloadAttachment`，`--demo` 下不可用时安全回退 `makeDemoSensitivePDF()`）并打开 `PdfPrivacyInspectorSheetView`。
6. 编写 `PdfPrivacyTests.swift` 覆盖所有元数据/批注/书签检测、选择性脱敏、二次复检断言、非 PDF 防崩溃、Markdown 导出与 L10n 双语对称性。

## 硬性约束与红线
- 零第三方 Swift 依赖包；不修改 Rust 代码、`AttachmentVersionDiffSheetView.swift` 或任何占用文件；
- `AttachmentsHubView+Detail.swift` 改动后必须严格 ≤ 680 行（< 800 红线）；
- 不留假按钮或未实现分支。

## 验收命令
- `bash scripts/check-file-lines.sh`
- `swift build --package-path apple`
- `swift test --package-path apple --disable-xctest --filter PdfPrivacyTests`
