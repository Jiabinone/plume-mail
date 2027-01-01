# Ticket: local-archive-eml-mbox-viewer-01

## 交付范围
为 Plume Mail macOS 客户端补齐原生本地 **`.eml` / `.mbox` 归档浏览器与安全预览工坊**，无需依赖命令行即可离线打开、搜索、安全预览与导出归档邮件。

## 所有权路径（owned_paths）
- `apple/Sources/PlumeModels/LocalArchiveModels.swift`（新建）
- `apple/Sources/PlumeModels/LocalArchiveParser.swift`（新建）
- `apple/Sources/PlumeModels/LocalArchiveL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/LocalArchiveInspectorSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/LocalArchiveSettingsCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SettingsView+ConnectionPrivacy.swift`（最小接线：仅在 `ConnectionSettingsTab` 内插入 `LocalArchiveSettingsCardView(store: store)`，约 2–4 行，现 431 行 → 改后 ≤ 440 行）
- `apple/Tests/PlumeModelsTests/LocalArchiveParserTests.swift`（新建）

## 详细实现要求
1. **模型 (`LocalArchiveModels.swift`)**
   - `LocalArchiveKind`: `eml`, `mbox`
   - `LocalArchiveAttachment`: `id`, `filename`, `safeFilename`, `contentType`, `sizeBytes`, `data: Data`
   - `LocalArchiveMessage`: `id`, `index`, `messageId`, `subject`, `from`, `to`, `cc`, `dateRaw`, `dateTs`, `sizeBytes`, `plainBody`, `sanitizedPreviewText`, `hasHtml`, `blockedRemoteImageCount`, `blockedScriptCount`, `attachments`, `rawSource`
   - `LocalArchiveParseResult`: `sourceName`, `kind`, `totalBytes`, `messages`, `isTruncated`, `warnings`
   - `LocalArchiveSort`: `newest`, `oldest`, `largest`

2. **解析与导出引擎 (`LocalArchiveParser.swift`)**
   - `parse(data: Data, fileName: String, maxFileBytes: Int = 64 * 1024 * 1024, maxMessages: Int = 500) -> LocalArchiveParseResult`
   - `parseURL(_ url: URL, ...) throws -> LocalArchiveParseResult`
   - `splitMboxMessages(raw: String) -> [String]`（识别行首 `From ` 信封并正确反转义正文 `>From `）
   - `decodeRFC2047(_ input: String) -> String`（支持 Base64 / Q-encoding 及 UTF-8 / ISO-8859-1 / GB18030）
   - `decodeQuotedPrintable(_ input: String, charset: String) -> Data`
   - 递归解析 `multipart/*` boundary，提取 `text/plain`、`text/html` 与带 `Content-Disposition: attachment` / `filename=` / `name=` 的附件。
   - HTML 安全净化与隐私统计：统计并移除 `<script>`、`http(s)://` 图片 `src` 与 `url(...)`，生成可读纯文本 `sanitizedPreviewText`（不发起任何网络请求）。
   - `sanitizeFilename(_ raw: String) -> String`：移除 `/`、`\`、`..`、控制字符与前导 `.`，保证安全落地。
   - 过滤排序：`filterAndSort(_:query:attachmentsOnly:sort:)`
   - 导出：`exportMarkdown(for:localeCode:)`、`exportMbox(messages:)`（对正文行首 `From ` 进行标准 `>From ` 转义）
   - 内置 `sampleDemoArchive(localeCode:)`：构造 5 封包含中文 RFC 2047 主题、HTML 追踪像素、附件与多封往来时间的示例 `.mbox` 数据并经真实 `parse(...)` 管线输出。

3. **双语 (`LocalArchiveL10n.swift`)**
   - 提供 `en` 与 `zh-Hans` 双语字典与 `string(_:localeCode:)` / `format(_:localeCode:_:)`，键集 100% 一致。

4. **UI (`LocalArchiveSettingsCardView.swift` + `LocalArchiveInspectorSheetView.swift`)**
   - `LocalArchiveSettingsCardView`：使用 `SettingsSectionCard` 风格放在 `ConnectionSettingsTab`（`StorageAndSyncHealthView` 下方），展示简介与紧凑单行「打开归档浏览器 / Open Archive Inspector」按钮；按钮点击 `.sheet` 打开 `LocalArchiveInspectorSheetView`（920×620）。
   - `LocalArchiveInspectorSheetView`：
     - 支持 `onDrop(of: [.fileURL])` 拖拽导入与 `NSOpenPanel`（允许 `.eml`, `.mbox`）；
     - 展示文件摘要条（文件名、封数、总大小、截断警告）；
     - 双栏分屏：左栏搜索框 + 含附件胶囊 + 排序菜单 + 消息列表；右栏结构化信头 + 隐私拦截徽章 + 文本/源码切换 + 附件保存栏 + 操作按钮（复制 Markdown、导出单封 `.eml`、保存附件）；
     - 顶部工具栏提供「打开文件…」「示例归档」「导出筛选 `.mbox`」「完成」，所有按钮单行 `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`。
     - `--demo` 模式下打开时自动加载 `sampleDemoArchive`。

5. **单元测试 (`LocalArchiveParserTests.swift`)**
   - 单封 `.eml` 与多封 `.mbox` 解析（含 `>From ` 反转义与 `exportMbox` 往返保真）
   - RFC 2047 UTF-8 Base64 与 Q-encoding 中文/西文解码、折叠头展开
   - `multipart/mixed` + `multipart/alternative` 正文与附件字节提取
   - HTML `<script>` 与远程追踪图片计数和净化
   - `sanitizeFilename` 防路径穿越（`../../etc/passwd`、反斜杠、空名）
   - `maxMessages` 截断标志与示例归档真实解析断言
   - `LocalArchiveL10n` EN/ZH-Hans 键集 100% 一致性校验

## 验收标准
- `bash scripts/check-file-lines.sh` 通过
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter LocalArchiveParserTests` 通过
- 不触碰任何被占用的 `owned_paths`
