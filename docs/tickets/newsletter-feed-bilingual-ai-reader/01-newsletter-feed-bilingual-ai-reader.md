# Ticket: newsletter-feed-bilingual-ai-reader-01

## 目标
在 Plume Mail 订阅通讯阅读流（`SubscriptionFeedView`，`--view subscriptions`）中实现端到端「AI 精华要点卡 + 段落级双语对照精读 + 跨刊 AI 双语杂志编译」工作室，打通真实 `Responses API (/responses)` 与 SQLite 翻译缓存及专业术语词库，并完整支持 `--demo` 演示模式与 EN/`zh-Hans` 双语。

## 严格边界（Owned Paths）
只允许新建或修改以下 6 个文件，严禁修改其他文件：
- 新建 `apple/Sources/PlumeReaderKit/NewsletterAiModels.swift`
- 新建 `apple/Sources/PlumeReaderKit/NewsletterAiEngine.swift`
- 新建 `apple/Sources/PlumeReaderKit/NewsletterAiL10n.swift`
- 新建 `apple/Sources/PlumeReaderUI/Views/NewsletterAiCardOverlayView.swift`
- 新建 `apple/Sources/PlumeReaderUI/Views/NewsletterCrossIssueDigestSheetView.swift`
- 修改 `apple/Sources/PlumeReaderUI/Views/SubscriptionFeedView.swift`（当前 613 行，修改后严控 ≤ 720 行）

## 实施清单
1. **建立 `PlumeReaderKit` 数据模型与双语本地化**
   - 在 `NewsletterAiModels.swift` 定义 `NewsletterBilingualDisplayMode`、`NewsletterAiBrief`、`NewsletterBilingualParagraph`、`NewsletterBilingualIssue`、`NewsletterDigestHighlight`、`NewsletterCrossIssueTheme`、`NewsletterCrossIssueDigest`，均为 `public` 且遵守 `Codable, Sendable, Equatable`。
   - 在 `NewsletterAiL10n.swift` 实现完整对称的 `en` 与 `zh-Hans` 双语字符串表（覆盖按钮、状态、语言菜单、缓存/耗时徽标、复制反馈、空态、错误态、跨刊编译标题与辅助标签）。
2. **实现 `NewsletterAiEngine.swift`**
   - 实现 `detectPrimaryLanguage(text:)`、`splitBodyParagraphs(_:maxParagraphs:maxChars:)`。
   - 实现基于 `TranslationGlossaryStore.shared` 的术语筛选注入（匹配正文中出现的启用术语，最多 12 条）。
   - 实现单期 AI 要点 Prompt 构造与容错 JSON 解析器 `parseBriefResponse(...)`（自动去 code fence、安全容错兜底）。
   - 实现段落级 `[SEG N]` 编码/解码器（`encodeSegmentsForTranslation` / `decodeTranslatedSegments`），保留段落对齐且在漏标锚点时安全回退。
   - 实现跨刊双语精选 Prompt 构造、JSON 解析器与 `exportMarkdown(...)` 导出函数。
   - 实现缓存键辅助方法（`briefCacheKey(messageId:targetLang:)`、`bilingualCacheKey(messageId:targetLang:)`）和高质量 `--demo` 离线演示生成器（支持中/英目标语言切换，基于真实 `SubscriptionFeedItem` 数据生成要点、双语段落与跨刊精选）。
3. **实现 `NewsletterAiCardOverlayView.swift`（`PlumeReaderUI`）**
   - 单期 AI 要点卡：双语标题 + TL;DR + 要点列表 + 主题标签 + 节省时长 + 缓存/实时 AI/Demo 状态胶囊 + 复制 Markdown / 刷新 / 关闭。
   - 段落级双语精读区块：`双语对照 | 仅译文 | 仅原文` 切换器 + 目标语言菜单 + 术语命中徽标 + 段落双语排版（原文清晰、译文柔色竖线引导，全部支持 `.textSelection(.enabled)`）。
   - 真实 AI 链路：`store.settings.ai.enabled == true` 时调用 `store.client.aiDraftReply`（要点）与 `store.client.aiTranslateText`（双语段落），并读写 `store.client.getTranslationCache` / `setTranslationCache`；未开启 AI 且非 demo 时展示清晰提示与一键打开 AI 设置引导；开启 `--demo` 且未开 AI 时优雅运行演示生成器。
4. **实现 `NewsletterCrossIssueDigestSheetView.swift`（`PlumeReaderUI`）**
   - `780 × 580` 杂志编译 Sheet：支持目标语言切换（简中/英文/日文/韩文）、重新编译、复制 Markdown、展示跨刊主题分组与必读亮点（点击可调用 `controller.openInReader` 或标为已读）。
5. **接入 `SubscriptionFeedView.swift`**
   - 在 `stickyFeedTopBar` 添加紧凑「AI 双语编译」按钮并挂载 `.sheet(isPresented: $showCrossIssueDigest)`。
   - 在 `SubscriptionFeedIssueCard` 底栏添加「AI 要点」与「双语精读」芯片按钮（自适应窄宽折行），卡片内渲染 `NewsletterAiCardOverlayView`；触发翻译/要点时如尚未加载完整正文，自动先拉取 `store.client.getMessage(id: item.id)` 保证基于全文而非短摘要分析。
   - 保持 `SubscriptionFeedView.swift` 总行数 ≤ 720 行（严格 < 800 行红线）。

## 验收与快速验证（高速开发模式）
- **不要编写单元测试，也不要运行 `cargo test` 或 `swift test`**。
- 必须执行并通过以下两项快速检查：
  1. `bash scripts/check-file-lines.sh`（所有新建/修改文件均 ≤ 800 行）
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`（零编译错误、零 Swift 6 并发告警）
- 核对 `NewsletterAiL10n.swift` 中 `en` 与 `zh-Hans` 词典键集合完全一致。
- 严禁在代码中硬编码任何 API Key、占位假按钮或 `TODO` stub。
