# Spec: Email Read-Later Queue Studio (`email-read-later-queue-01`)

## 1. 背景与痛点
知识工作者、工程师与创始人每天会在收件箱积压大量值得深读但当下没时间看的长邮件（技术复盘、RFC 讨论、行业长文、转发博客、研究周报）。现有功能均无法优雅承接这一高频场景：
- **Snooze（稍后提醒）** 到点会重新弹回主收件箱制造打扰与焦虑；
- **Starred（星标）** 把「必须回复的紧急事项」和「周末慢慢看的文章」混杂在一起；
- **Subscription Feed（订阅阅读流）** 仅覆盖带 `List-Unsubscribe` 的订阅源，无法收纳转发文章、内部技术长文或单封好内容。

## 2. 产品目标与核心能力
打造原生本地「邮件稍后阅读（Read-Later Queue）」书签队列与阅读预算工坊，让用户以 **Inbox Zero** 心态把长邮件收藏进专属阅读池并按时间预算高效消化。

1. **队列模型（`ReadLaterModels.swift`）**：
   - `ReadLaterStatus`：`.toRead`（待读）、`.inProgress`（阅读中）、`.finished`（已读完）。
   - `ReadLaterTopic`：`.engineering`、`.product`、`.finance`、`.essay`、`.reference`、`.other`（本地零 Token 自动打标，支持用户手动切换）。
   - `ReadLaterSortOrder`：`.newest`、`.oldest`、`.shortestFirst`、`.longestFirst`。
   - `ReadLaterItem`：`id`、`messageId`、`accountId`、`subject`、`senderName`、`senderAddress`、`snippet`、`estimatedMinutes`、`wordCount`、`progressPercent`（0–100 钳制）、`status`、`topic`、`note`、`savedAtTs`、`updatedAtTs`、`archivedFromInbox`。
   - `ReadLaterSummary`：待读/阅读中/已读完计数、总剩余阅读分钟数、≤5 分钟快读篇数。
2. **纯 Swift 计算引擎（`ReadLaterEngine.swift`）**：
   - **中英混排阅读时长估算**：`CJK 字符数 / 320 + 英文单词数 / 220`（最小 1 分钟），返回精确词数/字数与估计分钟数。
   - **启发式主题自动归类**：零 Token 依据主题/摘要/发件人关键词自动分类。
   - **筛选、排序、快读精选与预算汇总**：支持状态 Tab、主题胶囊、实时搜索、4 种排序（特别是「最短优先」适配碎片时间），并提供 `quickFiveMinutePick(from:)` 推荐最值得立刻看完的一篇 ≤5 分钟未读文章。
   - **Markdown 阅读合集导出**：生成带 `plume://message/<id>` 深度链接、预计时长、状态与个人感悟笔记的干净 Markdown 列表，兼容 Obsidian / Notion / Apple Notes。
   - **`--demo` 演示队列**：内置 4 条中英双语高质量长文示例（工程复盘、产品策略随笔、AI 研究简报、RFC 设计提案），开箱即可体验完整预算与进度交互。
3. **本地持久化与隔离（`ReadLaterStore.swift`）**：
   - 基于 `UserDefaults` JSON 编码，支持注入测试 suite。
   - `--demo` 模式下严格内存隔离并自动载入演示种子，不写入真实用户偏好。
   - 支持增删改、按 `messageId` 去重、进度切换（设 100% 自动置 `.finished`，设 1–99% 自动置 `.inProgress`，设 0% 置 `.toRead`）、一键清理已读完项。
4. **零拥挤原生 macOS UI**：
   - **侧边栏入口（`ReadLaterSidebarRowView.swift`）**：挂载于 `SidebarView+Sections.swift` 智能工具区 `UnifiedScheduleCalendarSidebarRow` 下方（仅 1 行接线），自带未读篇数徽章与剩余时长 Tooltip，独立持有 `.sheet` 弹窗状态。
   - **邮件列表右键快捷操作（`MessageListView+Row.swift`）**：在右键菜单增加「加入稍后阅读 / 移出稍后阅读」切换项（零工具栏拥挤、零改动窄列布局）。
   - **阅读队列工坊弹窗（`ReadLaterQueueSheetView.swift`，`780×580`）**：
     - 顶部预算 Hero（剩余总分钟数、待读篇数、≤5m 快读徽章、已读完统计）+ 一键「加入当前选中邮件」（含可选「同时归档出收件箱」开关）；
     - 「5 分钟快读推荐」高亮条（存在 ≤5 分钟待读时显示，一键打开原文或标记开始读）；
     - 状态分段 Tab（待读 / 阅读中 / 已读完 / 全部）+ 主题胶囊 + 搜索框 + 排序下拉；
     - 卡片列表：时长徽章、主题胶囊、进度步进器（`0% / 25% / 50% / 75% / 100%`）、可展开个人笔记编辑、「打开原邮件」（跳转并在 `AppStore` 选中该邮件且关闭弹窗）、移除按钮；
     - 底栏：清理已读完、复制 Markdown 合集、导出 `.md` 文件（`NSSavePanel`）。
5. **100% EN / ZH-Hans 双语对齐（`ReadLaterL10n.swift`）**。

## 3. 架构约束与非目标
- **严禁第三方 Swift 依赖包**；遵循文件行数红线（`SidebarView+Sections.swift` 673 行仅增 1 行，`MessageListView+Row.swift` 447 行仅增 ~16 行）。
- 不改动 `MessageListView+Toolbar.swift`，避免窄列顶部操作栏拥挤。
- **非目标**：不抓取外部网页正文（仅基于本地邮件摘要/正文元数据）；不引入新的 Rust RPC 或 SQLite 表结构。

## 4. 验证方案
- 单元测试（`ReadLaterQueueTests.swift`）：覆盖中英混排字数与阅读时长估算、主题自动识别、去重添加/更新/删除/清理已读完、进度与状态自动联动及钳制、预算汇总与 ≤5 分钟精选、4 种排序、Markdown 深链导出、`--demo` 隔离、L10n EN/ZH 100% 键与占位符对称性。
- 视觉 QA：`--demo --view unified_inbox`（Light/Dark × EN/ZH），验证侧边栏行、右键菜单与 `ReadLaterQueueSheetView` 排版。
