# Spec: PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊 (`pdf-metadata-scrubber-and-inspector`)

## 1. 背景与痛点
Plume Mail 已支持图片附件 EXIF/GPS 隐私脱敏（`compose-image-privacy-scrubber`）、PDF 矢量水印（`compose-confidential-watermark`）与附件版本 Diff（`attachment-version-diff-studio`），但 **PDF 附件自身的隐私泄漏盲区尚未覆盖**。

在合同、报价单、融资 BP、简历、报销单等高频 PDF 附件中，往往隐藏着：
- 真实作者姓名（`Author`）、生成软件与公司信息（`Creator` / `Producer`）、文档标题/主题/关键词（`Title` / `Subject` / `Keywords`）；
- 创建与最后修改时间戳（`CreationDate` / `ModDate`）；
- **隐藏或残留的批注、便签评论（`Text` / `Popup` / `FreeText` / `Highlight` / `Ink`）**；
- 文档大纲书签（Outline Bookmarks）与可编辑表单字段（Widget）；
- 潜在风险标记（如存在外部链接或加密/脚本动作特征）。

本票基于 macOS 原生 `PDFKit` + `CoreGraphics`（零第三方依赖），交付一套**检测 → 前后对比 → 一键安全脱敏并另存为 → 审计报告导出**的完整闭环。

## 2. 核心设计（100% 纯本地 Apple PDFKit + CoreGraphics、零第三方依赖）
### 2.1 数据模型（`PdfPrivacyModels.swift`）
- `PdfRiskSeverity`（`String`, `Codable`, `Sendable`）：`.clean` / `.low` / `.medium` / `.high`
- `PdfMetadataFieldKind`: `.author` / `.creator` / `.producer` / `.title` / `.subject` / `.keywords` / `.creationDate` / `.modificationDate`
- `PdfMetadataField`: `{ kind: PdfMetadataFieldKind, rawKey: String, value: String, severity: PdfRiskSeverity }`
- `PdfAnnotationFinding`: `{ pageIndex: Int, annotationType: String, contentsPreview: String?, userName: String?, hasExternalLink: Bool, severity: PdfRiskSeverity }`
- `PdfPrivacyInspectionReport`:
  - `filename`: String
  - `pageCount`: Int
  - `byteSize`: Int
  - `isEncrypted`: Bool
  - `metadataFields`: [PdfMetadataField]
  - `annotationFindings`: [PdfAnnotationFinding]
  - `outlineBookmarkCount`: Int
  - `formFieldCount`: Int
  - `overallSeverity`: PdfRiskSeverity
  - `sensitiveFieldCount`: Int（受影响元数据 + 批注/评论 + 书签计数之和）
  - `isAlreadyClean`: Bool
  - `isDemoSample`: Bool
- `PdfScrubOptions`（`Codable`, `Sendable`, `Equatable`）：
  - `stripAuthorAndSubject: Bool = true`（移除 `Author`、`Subject`、`Title`、`Keywords`）
  - `stripSoftwareIdentity: Bool = true`（移除 `Creator`、`Producer`）
  - `stripTimestamps: Bool = true`（移除 `CreationDate`、`ModDate`）
  - `removeCommentAnnotations: Bool = true`（移除 `Text`、`Popup`、`FreeText`、`Highlight`、`Underline`、`StrikeOut`、`Ink`、`Stamp` 批注）
  - `stripOutlineBookmarks: Bool = false`（清除大纲目录）
  - `stripFormFields: Bool = false`（清除 Widget 表单域）
- `PdfScrubResult`: `{ data: Data, suggestedFilename: String, before: PdfPrivacyInspectionReport, after: PdfPrivacyInspectionReport, removedMetadataCount: Int, removedAnnotationCount: Int, removedOutlineCount: Int }`

### 2.2 纯本地 PDF 检查与脱敏引擎（`PdfPrivacyEngine.swift`）
1. **检查能力（`inspect(data: Data, filename: String) -> PdfPrivacyInspectionReport?`）**：
   - 使用 `PDFDocument(data:)` 安全解析（遇到非 PDF/损坏字节返回 `nil` 不崩溃）；
   - 提取 `documentAttributes` 中的 8 类敏感信息字段并分级（`Author` / `Keywords` 为 `.medium`，带批注作者或文本评论的 `Popup`/`Text`/`FreeText` 为 `.high`，时间戳/`Creator`/`Producer` 为 `.low`）；
   - 逐页遍历 `page.annotations`，识别评论文本、批注作者（`annotation.userName`）、表单域（`Widget`）与外部链接（`PDFActionURL`）；
   - 递归统计 `outlineRoot` 节点总数；
   - 计算 `overallSeverity` 与 `sensitiveFieldCount`。
2. **脱敏重写能力（`scrub(data: Data, filename: String, options: PdfScrubOptions) -> PdfScrubResult?`）**：
   - 在内存拷贝的 `PDFDocument` 中按选项移除对应 `documentAttributes` 键（注意：先克隆干净字典再赋回，**并覆盖清除常见空残余**）；
   - 按选项从每页 `removeAnnotation` 删除目标批注/表单域（保留普通页面矢量排版与文字可选性）；
   - 当 `stripOutlineBookmarks == true` 时清空 `outlineRoot`；
   - 当需彻底抹除 Quartz/CoreGraphics 自动注入的 `Producer`/`CreationDate`/`ModDate` 时，调用 `dataRepresentation(options:)` 后做二次复检，**确保真实反映脱敏后的元数据状态**（若 `PDFKit` 序列化自动重填 `Producer`，在 UI 与报告中如实标注，绝不虚报为 0）；
   - 生成建议脱敏文件名（如 `contract.pdf` → `contract-clean.pdf`）。
3. **报告导出（`exportMarkdownReport(before:after:localeCode:) -> String`）**：输出适合安全团队/法务留档的脱敏前后对比 Markdown 表格。
4. **Demo 敏感样本（`makeDemoSensitivePDF() -> Data`）**：用 `CoreGraphics` + `PDFKit` 程序化生成一份合法的 2 页商务合同示例 PDF，内置真实 `Author`（`"Alice Chen (Internal Legal)"`）、`Creator`（`"Microsoft Word for Mac 16.92"`）、`Subject`（`"Series A Term Sheet Draft v3"`）、`Keywords`（`"confidential, valuation, internal-only"`）、创建/修改时间戳、1 条大纲书签以及 2 条含内部敏感意见的 `Text` 便签批注！确保单元测试与 `--demo` 演示 100% 走真实 `PDFKit` 解析与脱敏路径。

### 2.3 EN / ZH-Hans 100% 双语键对齐（`PdfPrivacyL10n.swift`）
- 覆盖标题、风险评级徽章、8 类元数据字段名、批注发现列表、6 项脱敏开关、前后对比统计、操作按钮（检查/一键脱敏并另存为…/复制 Markdown 报告/演示样本提示）、成功/错误提示与无障碍标签。

### 2.4 原生 SwiftUI Atelier 界面
1. **`PdfPrivacyInspectorSheetView.swift`**：760×560 PDF 隐私检测与脱敏工坊弹窗：
   - 顶部文件摘要条（文件名、页数、体积、加密状态）+ 隐私风险评级胶囊（纯净 / 低 / 中 / 高）；
   - 左栏/上段：**发现项清单**（元数据信息表 + 隐藏批注与评论列表含页码与内容预览 + 大纲/表单统计）；
   - 右栏/下段：**脱敏策略面板**（6 项清晰开关 + 实时预览预计移除项数）；
   - 脱敏完成后原地展示 **Before → After 对比结果横幅**（移除元数据数、移除批注数、文件体积变化）；
   - 底部操作栏：**复制 Markdown 审计报告** 与主按钮 **脱敏并另存为…**（调用 `NSSavePanel` 导出 `-clean.pdf`）。
2. **`AttachmentsHubView+Detail.swift`（当前 644 行，最小增量接线 ≤ 24 行）**：
   - 在 `AttachmentFlowLayout` 操作栏内，当 `item.filename.lowercased().hasSuffix(".pdf") || item.contentType.lowercased().contains("pdf")` 时显示紧凑的「PDF 隐私 / PDF Privacy」按钮；
   - 点击后异步调用现有 `store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)` 读取字节（若处于 `--demo` 且下载失败/为空，安全回退到 `PdfPrivacyEngine.makeDemoSensitivePDF()` 供完整视觉与交互验收），打开 `PdfPrivacyInspectorSheetView`。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates、SQLite schema 或 daemon RPC；
- 不破坏 PDF 原文矢量文字可选性（不强制整页光栅化）；
- 不触碰 `ComposeWindowView*`、`AttachmentVersionDiffSheetView.swift` 或任何占用文件。

## 4. 验证标准
- `PdfPrivacyTests.swift` 覆盖：`makeDemoSensitivePDF()` 真实检测命中 Author/Creator/Subject/Keywords/时间戳/书签/2 条便签批注、按选项精确脱敏（如仅删批注保留元数据 vs 全删）、`after` 复检断言批注与 Author/Subject/Keywords/大纲已清除、建议文件名生成、损坏/非 PDF 字节安全返回 `nil`、Markdown 对比报告输出、EN/ZH L10n 键集 100% 对齐。
- `bash scripts/check-file-lines.sh` 全绿（所有生产文件 ≤ 800 行，测试 ≤ 1,000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter PdfPrivacyTests` 全绿。
