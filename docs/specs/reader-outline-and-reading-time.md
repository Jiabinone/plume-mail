# Spec: 长邮件智能大纲目录与阅读时长估算（Smart Reader Outline & Reading Time）

## 背景与痛点
重度邮件用户每天会收到大量长邮件：技术周报（Substack / TLDR / Rust Weekly）、会议纪要、架构评审 RFC 与项目复盘。当前阅读区打开长邮件时，用户无法预估阅读所需时间，也无法快速浏览小节结构或跳转到感兴趣的部分。

## 目标与范围
1. **中英混合阅读时长与字数估算**（`PlumeModels/ReaderOutlineModels.swift`）：
   - 纯 Swift 零依赖实现：从 `sanitizedHtml`（剥离标签与 `<style>`/`<script>` 块）或 `bodyText` 提取有效正文；
   - 精准区分拉丁/数字词（220 WPM）与 CJK 字符（400 CPM），计算 `estimatedMinutes`（至少 1 分钟）、`wordCount`、`cjkCharCount`；
   - 当估算字数达到阈值（例如等效词数 ≥ 120）或提取到 ≥ 2 个章节标题时，判定 `shouldDisplayBanner = true`（短寒暄邮件不打扰）。
2. **零依赖章节大纲提取与锚点注入**：
   - HTML 邮件：按文档顺序提取 `<h1>`–`<h4>`（保留层级 1–4、解码常见 HTML 实体、清理内部嵌套标签、过滤空标题或纯符号、上限 40 项），为每个命中的标题稳定生成 `anchorId`（`plume-outline-0`, `plume-outline-1`, ...）并提供 `injectAnchors(into:)` 纯函数（若标签已有 `id` 则安全注入 `data-plume-outline="plume-outline-N"`，不破坏原样式）。
   - 纯文本邮件：识别 Markdown 风格标题（`# `–`### `）或典型全大写/编号分节行作为只读大纲预览。
3. **阅读区 Atelier 风格轻量胶囊与目录 Popover**（`MessageDetailView+Outline.swift`、`ReaderOutlinePopoverView.swift`）：
   - 在 `MessageDetailView` 的 `detailHeader` 下方（仅当 `shouldDisplayBanner` 为 true）展示一条极简紧凑胶囊：`3 min read · 5 sections`（中文：`约 3 分钟 · 5 个小节`）；
   - 点击胶囊弹出 `ReaderOutlinePopoverView`，展示总字数/阅读时长摘要、搜索框（超过 6 个小节时显示）及带层级缩进的大纲列表；
   - 点击目录项后关闭 Popover，触发 `EmailWebView` 平滑滚动到对应 `[data-plume-outline="..."]` 元素并施加 1.2 秒柔和焦点背景高亮（支持 `accessibilityReduceMotion` 降级为无动画跳转）。
4. **安全红线**：
   - `EmailWebView` 必须始终保持 `config.defaultWebpagePreferences.allowsContentJavaScript = false`；
   - 锚点滚动仅由宿主 Swift 通过 `webView.evaluateJavaScript(_:in:contentWorld:)` 在 `.defaultClient` 上下文中执行严格转义的固定脚本，绝不拼接未校验内容。

## 非目标
- 不引入第三方 HTML 解析器或 Swift 包；
- 不修改 Rust 后端或 RPC 协议；
- 不触碰 `MessageDetailView+Header.swift`（接近 800 行上限）。

## 验收标准
- 单元测试覆盖 EN / ZH / 中英混合阅读时长、HTML `h1`–`h4` 提取与嵌套标签剥离、锚点注入幂等性、超长标题截断、以及 EN/ZH L10n 键 100% 对齐；
- `swift test --package-path apple --disable-xctest` 全部通过；
- macOS `--demo` 模式下 Zero-Hijack 浅色英文与深色中文截图通过 `decision-gate ui-qa`。
