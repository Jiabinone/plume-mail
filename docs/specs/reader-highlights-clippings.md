# Spec: Reader Highlights & Clippings Studio（邮件划词高亮与摘录笔记工坊）

## 1. 背景与痛点
高频邮件用户每天会阅读大量长新闻简报、合同条款、技术 RFC、项目周报与多轮讨论，但现有「单条私密备注（Private Message Note）」只能对整封邮件写一段纯文本，无法：
- 针对同一封邮件保存多条带语义色标（要点 / 决策 / 引用 / 风险）的关键摘录；
- 一键从长正文提取高信息密度候选句并快速收藏，免去手工反复复制粘贴；
- 跨收件箱统一检索所有邮件摘录，并带 `plume://message/<id>` 深度链接一键导出为 Obsidian / Notion / Apple Notes 可用的干净 Markdown。

## 2. 产品目标与核心能力
1. **多条语义高亮摘录模型（`MessageHighlight`）**：
   - 字段：`id`, `messageId`, `messageSubject`, `senderName`, `senderAddress`, `quote`, `note`, `color: HighlightColor`（`.amber` 要点 / `.blue` 参考 / `.emerald` 决策 / `.rose` 风险）, `tags: [String]`, `createdAt`, `updatedAt`。
   - 全部本地持久化（`UserDefaults` JSON 编码，支持注入自定义 `UserDefaults` / 隔离 suite 便于单测与 `--demo` 隔离，零网络依赖）。
2. **零 Token 本地关键句推荐引擎（`MessageHighlightExtractor`）**：
   - 确定性解析邮件纯文本/剥离 HTML 后的正文，自动剔除引用块（`>`）与签名，按信息密度（数字/日期/金额/决策动词/引号/要点符号）提取最多 4 条高价值候选摘录（支持中英文分句），供用户在摘录浮层中一键「收为高亮」。
3. **跨收件箱摘录工坊浮层 + 详情页内联高亮条**：
   - 在 `MessageDetailView` 详情页提供轻量的「高亮摘录」入口与已收藏摘录折叠条（有摘录时在正文上方或工具条紧凑展示计数与预览胶囊）。
   - 点击打开 `MessageHighlightsPopoverView`（Atelier 风格）：
     - 顶部支持「本封邮件 / 全部摘录」分段切换 + 语义色标筛选胶囊 + 关键词实时搜索；
     - 「快速摘录」区展示自动提取的候选关键句（一键收藏）与自定义摘录表单（引文、备注、4 色语义标签、逗号分隔自定义标签）；
     - 摘录卡片支持一键复制单条/全部 Markdown（含 `plume://message/<id>` 深度链接与引用块格式）、编辑备注、删除、以及在「全部摘录」视图中点击一键跳转到原邮件。
4. **Demo 模式开箱即用**：
   - `--demo` 模式下自动注入 3 条中英文双语示例摘录（绑定到首封/演示邮件），确保视觉验收与用户初次体验立即可见。
5. **中英双语对齐**：
   - 独立 `MessageHighlightsL10n.swift`，确保 `en` 与 `zh-Hans` 键值 100% 完整对齐。

## 3. 技术与架构约束
- 零第三方 Swift 依赖；全部核心模型、提取算法、Markdown 导出与持久化放在 `PlumeModels`，UI 放在 `PlumeApp/Views/`。
- `MessageDetailView.swift` 仅新增极少量 `@State` 与子视图挂载（控制在 ≤ 25 行增量，确保总行数远低于 800 行红线）。
- 完整单元测试覆盖：CRUD 持久化、搜索/色标过滤、中英文关键句提取、引用/签名过滤、Markdown 深度链接导出、以及 EN/ZH L10n 键对称性校验。
