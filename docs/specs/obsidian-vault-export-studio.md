# Spec: 邮件知识库与 Obsidian Markdown 批量导出工坊 (`obsidian-vault-export-studio`)

## 1. 背景与痛点
Plume Mail 现有导出能力分散且偏底层：
- GUI 内仅支持通过详情页菜单导出**单封**邮件（`print-and-export`）；
- 批量导出 Markdown 仅存在于命令行（`plume export --format markdown`）。

创始人、研究员、投资人、法务与重度 Obsidian / Logseq / Notion 用户日常需要将**选中的一批会话、当前收件箱列表或关键主题归档**一键沉淀为结构化本地 Markdown 知识库目录（包含 YAML frontmatter、`[[发件人]]` 双链、`#标签`、引用折叠、附件元信息清单与可导航的 `index.md` MOC 总览页），并在落盘前实时预览渲染结果。

## 2. 核心设计（100% 纯本地 Swift、零第三方依赖）
### 2.1 数据模型（`KnowledgeVaultModels.swift`）
- `VaultExportScope`: `.providedSelection` / `.currentList` / `.unreadOnly` / `.starredOnly`
- `VaultGroupingMode`: `.perThread`（按 `threadId` 时间线合并成单篇笔记）/ `.perMessage`（每封独立笔记）
- `VaultLinkStyle`: `.obsidianWikilink`（`[[Alice Chen]]`）/ `.plainText`（`Alice Chen`）
- `VaultFilenamePattern`: `.dateAndSubject`（`2026-12-27-subject-a1b2c3.md`）/ `.subjectFirst`（`subject-2026-12-27-a1b2c3.md`）
- `KnowledgeVaultOptions`:
  - `scope`, `groupingMode`, `linkStyle`, `filenamePattern`
  - `includeFrontmatter: Bool`（默认 `true`）
  - `stripQuotedReplies: Bool`（默认 `true`，剥离 `>` 引用链及中英 `On ... wrote:` / `在 ... 写道：` / `-----Original Message-----` / `原始邮件` 尾注）
  - `includeAttachmentsTable: Bool`（默认 `true`）
  - `includeDeepLink: Bool`（默认 `true`，附带 `plume://message/<id>`）
  - `generateIndexMOC: Bool`（默认 `true`，生成 `index.md` 目录与发件人索引）
  - `redactSensitiveData: Bool`（默认 `false`，直接复用既有 `MessageRedactionEngine` 在导出时一键脱敏！）
- `KnowledgeVaultNote`: `{ relativePath, title, threadId, messageIds, senders, labels, dateStartTs, dateEndTs, markdownContent }`
- `KnowledgeVaultPlan`: `{ notes, indexNote, totalMessages, totalBytes, warnings }`

### 2.2 纯确定性知识库编译引擎（`KnowledgeVaultEngine.swift`）
- **YAML Frontmatter 安全转义**：完整处理双引号、冒号、换行、井号与 CJK 字符；输出 `title`、`date`、`updated`、`thread_id`、`senders`、`tags`、`message_count`、`deep_link` 等标准字段，开箱兼容 Obsidian Properties / Dataview。
- **确定性安全文件名生成**：过滤 `/`、`\`、`:`、`..`、控制字符与过长 Unicode 截断，附加 6 位稳定短哈希防冲突覆盖。
- **轻量 HTML → Markdown 回退转换**：当 `textBody` 为空时，将 `sanitizedHtml` / `htmlBody` 安全转换为干净段落、标题、列表与链接（剔除 `<script>`/`<style>` 并解码常用 HTML 实体）。
- **中英文引用回复剥离**：剥离常见 `>` 引用块与中英回复分隔头，保留核心新信息。
- **Obsidian 双链与 MOC 索引页**：自动将发件人显示名格式化为 `[[Name]]`（转义 `|`/`]`），并在 `index.md` 中生成按日期倒序的笔记链接表与高频发件人统计。
- **一键复用脱敏引擎**：当 `redactSensitiveData == true` 时调用既有 `MessageRedactionEngine` 自动脱敏导出的正文内容。
- **安全目录落盘**：`writeVault(plan:to directoryURL:)` 按相对路径创建父目录并写入 UTF-8 `.md` 文件（严格校验路径不得越界逃逸目标目录），返回写入文件数与总字节数。
- **Demo 演示样本**：若当前消息列表为空或 `--demo` 下直接从设置页预览，支持自动从 `store.messages` 构建计划，空列表时提供 3 篇中英双语拟真演示笔记供完整预览体验。

### 2.3 EN / ZH-Hans 100% 双语键对齐（`KnowledgeVaultL10n.swift`）
- 覆盖导出范围、分组模式、双链风格、选项开关、预览切换、落盘按钮、成功/错误反馈、Finder 打开按钮与无障碍标签。

### 2.4 原生 SwiftUI Atelier 界面
1. **`KnowledgeVaultExportSheetView.swift`**：820×580 双栏导出工坊弹窗：
   - **左栏（配置面板 ~290pt）**：导出范围、分组方式（按会话 / 按单封）、双链风格（Obsidian `[[双链]]` / 纯文本）、文件名格式、6 项开关（YAML 前言 / 剥离引用 / 附件清单 / 深度链接 / 生成 `index.md` / 隐私脱敏），以及计划摘要胶囊（笔记数 / 邮件数 / 估算体积）；
   - **右栏（实时预览 ~530pt）**：顶部文件下拉/分段切换（`index.md` 与生成的各篇 `.md` 笔记）+ 等宽可滚动 Markdown 实时预览 + 一键 **复制当前预览**；
   - **底栏**：状态提示条 + **选择目录并导出…**（调用 `NSOpenPanel` 选文件夹并写盘，成功后显示 **在 Finder 中显示**）。
2. **双入口最小增量接线**：
   - `LocalArchiveSettingsCardView.swift`（当前 278 行）：在设置页连接标签下「本地归档」卡片新增紧凑「知识库导出 / Vault Export」按钮打开工坊（支持 `--open-settings connection` 直达）；
   - `MultiSelectBatchWorkbenchView.swift`（当前 679 行）：在批处理动作网格「复制 Markdown」旁新增「导出知识库 / Export Vault」按钮，自动以当前多选邮件为 `.providedSelection` 范围打开工坊。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates、SQLite schema 或 daemon RPC；
- 不自动下载远程图片或修改用户已有 Obsidian `.obsidian/` 配置文件；
- 不执行双向增量同步回写邮箱（专注单向纯净知识库导出）。

## 4. 验证标准
- `KnowledgeVaultTests.swift` 覆盖：按会话合并与按单封拆分、YAML 特殊字符/CJK 转义、文件名路径穿越防护与短哈希防冲突、中英文引用回复剥离、HTML→Markdown 回退、`[[Wikilink]]` 与 `index.md` MOC 生成、开启 `redactSensitiveData` 后 API Key/手机脱敏、临时目录 `writeVault` 真实落盘与路径逃逸拒绝、EN/ZH L10n 键对称性。
- `bash scripts/check-file-lines.sh` 全绿（所有生产文件 ≤ 800 行，测试 ≤ 1,000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter KnowledgeVaultTests` 全绿。