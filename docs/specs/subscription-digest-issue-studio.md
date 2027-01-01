# Spec: 订阅合刊日报工坊 (`subscription-digest-issue-studio`)

## 1. 背景与产品价值
Plume Mail 已经具备「订阅管理中心（`SubscriptionHubView`）」与「订阅阅读流（`SubscriptionFeedView`）」，用户可按发件人批量退订或逐篇流式阅读。但重度订阅者每周仍面对 30–80 封零散 Newsletter，缺少**一次性把某段时间内的所有订阅打包成「一份宁静的早报/周刊合集」**的阅读体验（对标 HEY The Feed + Readwise Reader Digest）。

本功能在 `SubscriptionHubView` 顶栏新增「合刊日报（Digest Issue）」入口，打开 820×600 Atelier 杂志风合刊阅读工坊，将本地已同步订阅聚合为单份带目录、总阅读时长、关键句摘录、来源/主题分组的合刊，支持一键已读归档与无追踪 Markdown / 浅色纸面 HTML 导出。

## 2. 核心设计
### 2.1 纯 Swift 数据模型（`SubscriptionDigestModels.swift`）
- `DigestIssueWindow`: `.day`（近 24 小时）、`.week`（近 7 天）、`.month`（近 30 天）。
- `DigestIssueGroupBy`: `.sender`（按订阅源）、`.topic`（按确定性主题：技术/工程、产品/设计、商业/创投、金融/宏观、综合资讯）。
- `DigestExportFormat`: `.markdown`、`.html`。
- `DigestArticleItem`: `{ id, messageId, senderName, senderAddr, subject, publishedTs, isUnread, readingMinutes, excerpt, takeaways: [String], topicBucket: DigestTopicBucket, accountId }`。
- `DigestIssueSection`: `{ id, title, subtitle, articles: [DigestArticleItem], totalMinutes: Int, unreadCount: Int }`。
- `SubscriptionDigestIssue`: `{ issueTitle, generatedAt, window, groupBy, unreadOnly, totalArticles, totalUnread, totalReadingMinutes, sections: [DigestIssueSection] }`。

### 2.2 纯本地确定性合刊编译器（`SubscriptionDigestEngine.swift`）
- 零第三方依赖、零 Token、零网络请求。
- 输入候选集合：兼容现有 `SubscriptionSenderSummary` + `[MessageSummary]`（优先使用真实消息条目，当 `MessageSummary` 中缺少某订阅源正文摘要时平滑回退到 `SubscriptionSenderSummary` 最新条目，保证立即可用）。
- **清洗与摘录**：
  - 剔除常见 HTML 标签/实体、退订/隐私页脚套话（`unsubscribe`、`view in browser`、`退订`、`在浏览器中查看` 等）及追踪参数链接（`utm_*`、`mc_eid`、`ref` 等）；
  - 提取 1–2 句高信息密度关键句（优先含数字、百分比、发布/上线/融资/要点动词的中英句子）；
  - 计算中英混合阅读时长（中文 320 字/分钟 + 英文 220 词/分钟，最少 1 分钟）。
- **确定性主题归类**：基于发件人域名、名称与标题关键词映射至 5 个双语主题桶（不调用 LLM）。
- **无追踪导出渲染器**：
  - `renderMarkdown(issue:localeCode:)`：含期号报头、目录锚点、分栏条目、摘录引用、关键要点与 `plume://message/<id>` 深度链接（可直接贴入 Obsidian/Notion）。
  - `renderPrintableHTML(issue:localeCode:)`：严格转义全部动态文本（防 XSS），生成浅色纸面杂志风单文件 HTML，无任何外部图片/脚本/字体请求（`prefers-color-scheme` 友好且离线打印美观）。
- **高质量 `--demo` 合刊样本**：提供 `demoIssueFixtures(now:localeCode:)`（6–8 篇覆盖技术/产品/商业/金融的中英混合逼真 Newsletter 样本，含未读与已读），在 `--demo` 模式下开箱展示完整杂志排版，不依赖远程邮件。

### 2.3 双语本地化（`SubscriptionDigestL10n.swift`）
- 100% 对称的 `en` / `zh-Hans` 键值字典（报头、周期切换、分组切换、仅未读开关、主题桶名、阅读时长、关键要点、打开原文、已读并归档本期、复制 Markdown、导出 HTML、空态与成功提示、无障碍文案）。

### 2.4 Atelier 杂志风合刊阅读 Sheet（`SubscriptionDigestIssueSheetView.swift`）
- 尺寸 `820×600`（`minWidth: 720, minHeight: 500`），严格遵循 `PlumePalette`、`PlumeMetrics`、`PlumeTypography` 与 `accessibilityReduceMotion`。
- **顶部报头栏**：
  - 刊头图标、合刊标题（如「本周订阅合刊」）、日期区间、篇数 / 未读数 / 预计总阅读时长胶囊；
  - 控件行：时间窗分段（24h / 7d / 30d）、分组切换（按来源 / 按主题）、「仅未读」切换胶囊、目录显隐开关。
- **主体双栏布局**：
  - 左侧可折叠目录栏（`210pt`）：按分节列出标题、篇数与耗时，点击通过 `ScrollViewReader` 平滑滚动定位；
  - 右侧沉浸阅读流：分节刊头 + 杂志文章卡片（来源、时间、阅读耗时、未读圆点、关键句高亮引用、干净摘要、一键「打开原邮件」跳转 `store.openMessageInInbox(id:)`）。
- **底部操作栏**：
  - 「复制 Markdown」按钮（带 2s 已复制反馈）；
  - 「导出 HTML…」按钮（`NSSavePanel` 导出单文件浅色纸面 HTML；`--demo` 下支持安全导出至用户选择路径或内联成功反馈）；
  - 「全部标记已读并归档」确认动作按钮（仅针对真实未读消息调用既有 `AppStore` 批量标记/归档方法；`--demo` 下内存标记更新并给出 toast，不破坏其他视图）。

### 2.5 最小挂载（`SubscriptionHubView.swift`）
- 仅在 `SubscriptionHubView.swift`（当前 601 行，增量 ≤ 28 行，完后约 629 行 ≤ 800 行）的 `hubHeader` 中紧邻「AI 速览」按钮左侧新增紧凑「合刊」胶囊按钮（带 `.fixedSize(horizontal: true, vertical: false)` 防折行）并挂载 `.sheet(isPresented: $showDigestIssue)`。
- **不触碰** `SubscriptionFeedView.swift`（769 行）、`MessageDetailView.swift` 或 `MessageListView.swift`。

## 3. 非目标（Non-Goals）
- 不修改任何 Rust crate、daemon RPC 或 SQLite 数据库；
- 不新增后台定时生成邮件/通知任务；
- 不在 HTML 导出中包含任何远程图片、追踪像素或 `<script>` 标签。

## 4. 测试与验收标准
- `SubscriptionDigestTests.swift` 覆盖：
  - 24h / 7d / 30d 时间窗过滤与 `unreadOnly` 过滤；
  - HTML 清洗、退订页脚剥离与追踪参数清除；
  - 中英文混合阅读时长计算准确性；
  - 按来源 vs 按主题分组与统计总数守恒；
  - Markdown 导出（含 `plume://` 深度链接）与 HTML 导出（严格 XSS 转义且无 `<script>` / 外链追踪）；
  - `--demo` 样本完整度与 `SubscriptionDigestL10n` EN/ZH-Hans 键集/占位符 100% 对齐。
- `bash scripts/check-file-lines.sh` 全绿，`swift test --package-path apple --disable-xctest --filter SubscriptionDigestTests` 全部通过。
