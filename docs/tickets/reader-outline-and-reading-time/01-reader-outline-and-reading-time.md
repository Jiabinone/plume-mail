# Ticket: reader-outline-and-reading-time-01

## 目标
实现 `docs/specs/reader-outline-and-reading-time.md` 中的长邮件阅读时长估算、章节大纲提取与交互式目录跳转功能。

## Owned Paths
- `apple/Sources/PlumeModels/ReaderOutlineModels.swift` (new)
- `apple/Sources/PlumeModels/ReaderOutlineL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ReaderOutlinePopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Outline.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift` (edit)
- `apple/Sources/PlumeApp/Views/EmailWebView.swift` (edit)
- `apple/Tests/PlumeModelsTests/ReaderOutlineTests.swift` (new)

## 实现步骤
1. **模型与解析器（`ReaderOutlineModels.swift`）**：
   - 定义 `ReaderOutlineHeading`（`id`, `anchorId`, `level`, `title`）与 `ReaderOutlineSummary`（`estimatedMinutes`, `wordCount`, `cjkCharCount`, `headings`, `shouldDisplay`）。
   - 实现 `ReaderOutlineExtractor.analyze(sanitizedHtml:bodyText:)`：剥离 `<style>`/`<script>` 与 HTML 标签统计英文词数与 CJK 字符数；按顺序解析 `<h1>`–`<h4>`（或纯文本 Markdown 标题），过滤空白与重复噪声，最多保留 40 条。
   - 实现 `ReaderOutlineExtractor.injectOutlineAnchors(into html: String) -> String`，给匹配到的前 40 个 `h1`–`h4` 开始标签注入 `data-plume-outline="plume-outline-N"`（幂等，若已存在则不重复注入）。
2. **双语本地化（`ReaderOutlineL10n.swift`）**：
   - 提供 EN 与 `zh-Hans` 双语字典与 `string`/`format` 方法（覆盖阅读时长、小节数、Popover 标题、搜索占位符、空目录提示、跳转帮助文案）。
3. **安全锚点滚动（`EmailWebView.swift`）**：
   - 新增可选参数 `var scrollToOutlineAnchor: (anchorId: String, nonce: Int)? = nil`。
   - 渲染 HTML 前调用 `ReaderOutlineExtractor.injectOutlineAnchors(into:)`（仅对原 HTML 注入只读属性，不改变安全沙箱与 `allowsContentJavaScript = false`）。
   - 在 `updateNSView` 中检测 `nonce` 变化且 `anchorId` 匹配 `^plume-outline-[0-9]+$` 时，通过 `webView.evaluateJavaScript(..., in: nil, in: .defaultClient)` 定位 `[data-plume-outline="..."]` 并平滑滚动 + 1.2s 柔和轮廓高亮。
4. **阅读区集成与目录 Popover（`ReaderOutlinePopoverView.swift`、`MessageDetailView+Outline.swift`、`MessageDetailView.swift`）**：
   - 在 `MessageDetailView.swift` 添加 `@State var showReaderOutlinePopover = false`、`@State var outlineScrollTarget: (anchorId: String, nonce: Int)? = nil` 并在切换邮件时重置；在 `detailHeader(detail)` 下方挂载 `readerOutlineStrip(detail, showingHtmlBody: showingHtmlBody)`，向 `EmailWebView` 透传 `scrollToOutlineAnchor`。
   - `MessageDetailView+Outline.swift` 渲染极简胶囊按钮（阅读时长 + 小节数）并绑定 `.popover(isPresented: $showReaderOutlinePopover)`。
   - `ReaderOutlinePopoverView.swift` 采用 Plume Atelier 视觉规范（`PlumeTypography` / `PlumeMetrics` / `plumePalette`），支持层级缩进、过滤与点击跳转。
5. **单元测试（`ReaderOutlineTests.swift`）**：
   - 测试纯英文、纯中文、中英混合阅读时长；
   - 测试 HTML `h1`–`h4` 提取、嵌套 `<span>`/`<a>` 剥离、实体解码与 40 条上限；
   - 测试 `injectOutlineAnchors` 幂等性与属性安全性；
   - 测试 EN / ZH 本地化键 100% 一致性。

## 验证要求
- 编译验证：`swift build --package-path apple` 与 `swift test --package-path apple --filter ReaderOutlineTests --disable-xctest`；
- 行数检查：`bash scripts/check-file-lines.sh` 全部通过；
- UI 验收：构建 `--fast --install` 后使用 Zero-Hijack 流程在 `--demo` 模式下抓取 `--view unified_inbox --lang en --appearance light` 与 `--view unified_inbox --lang zh-Hans --appearance dark` 截图并通过 `decision-gate ui-qa`。
