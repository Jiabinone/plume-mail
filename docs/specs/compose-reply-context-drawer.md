# Spec: 写信窗口可折叠原邮件参考抽屉与一键摘录引用（Compose Reply Context Drawer）

## 1. 背景与痛点
在 Plume Mail 中，用户按下 `⌘R`（回复）、`⇧⌘R`（回复全部）或 `⇧⌘F`（转发）时，会弹出独立的 `ComposeWindowView` 写信窗口。
当前写信体验中存在一个高频痛点：
- 原邮件正文仅以扁平 `> ` 文本混入编辑器底部，长邮件或多线程邮件里翻找对方提到的具体日期、金额、收件人名单或附件名非常费力；
- 用户不得不频繁在写信窗与主窗口之间来回切换核对原邮件内容，打断写作心流。

## 2. 产品方案
### 2.1 数据模型与格式化工具（`PlumeModels`）
- 新增 `ComposeReplyContextKind: String, Equatable, Codable, Sendable`：`.reply`、`.replyAll`、`.forward`。
- 新增 `ComposeReplyContext: Equatable, Codable, Sendable`：
  - `kind: ComposeReplyContextKind`
  - `messageId: String`
  - `senderLabel: String`（优先显示名 + 邮箱）
  - `senderAddress: String`
  - `recipientsSummary: String`（收件人摘要）
  - `subject: String`
  - `date: Date`
  - `cleanBody: String`（经规范化清洗的纯文本正文：优先 `bodyText`，回退对 `bodyHtml` 做纯 Swift HTML 标签与实体剥离，折叠连续多余空行，并支持按上限截断同时保留 `isTruncated` 标志）
  - `attachmentNames: [String]`（原邮件附件名列表，便于撰写回复时核对）
  - 提供纯函数工厂 `ComposeReplyContext.from(detail: MessageDetail, kind: ComposeReplyContextKind)`；
  - 提供 `formattedQuoteBlock(maxLines: Int = 6) -> String`：生成规范的 `> ` 引用块（带原发件人抬头的简洁引文，便于一键插入到当前草稿正文）；
  - 提供 `demoSample(localeCode: String) -> ComposeReplyContext` 供 `--demo` 与预览使用。
- 在 `ComposeModels.swift` 的 `ComposeState` 中新增 `public var replyContext: ComposeReplyContext? = nil`（不影响现有 Codable/默认初始化）。

### 2.2 状态联动（`AppStore+Compose.swift`）
- 仅做极简 4 处衔接（保持 `AppStore+Compose.swift` 远低于 800 行红线）：
  - `prepareReply(detail:replyAll:)` 写入 `composeState.replyContext = ComposeReplyContext.from(detail: detail, kind: replyAll ? .replyAll : .reply)`；
  - `prepareForward(detail:)` 写入 `composeState.replyContext = ComposeReplyContext.from(detail: detail, kind: .forward)`；
  - `prepareNewCompose()` 与 `prepareEditDraft(detail:)` 清空 `composeState.replyContext = nil`。

### 2.3 可折叠原邮件参考抽屉 UI（`ComposeReplyContextDrawerView.swift` + `ComposeWindowView.swift`）
- 仅当 `store.composeState.replyContext != nil` 时展示，不影响全新写信窗的极简界面：
  - **收起态（默认紧凑条）**：位于写信窗头信息与正文编辑器之间，展示柔和 Plume Atelier 细边卡片条：模式徽章（回复/回复全部/转发原件）、原发件人 + 相对时间 + 附件数量角标（若有），右侧提供展开/收起按钮（快捷键 `⌥⌘O`）；
  - **展开态（可滚动参考抽屉）**：平滑展开高度约 150–180pt 的独立只读参考区，清晰呈现原邮件 `From / To / Date / Subject`、原附件名称胶囊（只读提醒）以及可选择文本的干净正文；
  - **高频快捷动作**：
    - 「插入引用（Insert Quote）」：将 `context.formattedQuoteBlock()` 规范插入到当前写信正文末尾（自动处理换行分隔）并触发草稿未保存标记；
    - 「复制原文（Copy Original）」：将原邮件干净正文复制到剪贴板并给出短暂「已复制」状态反馈；
- 所有动效遵循 `PlumeMotion.adaptive(..., reduceMotion: reduceMotion)`，尊重系统减弱动态效果。

## 3. 双语与红线约束
- 新增 `ComposeReplyContextL10n.swift`，完整提供 EN/ZH 双语键并做单元测试 100% 键对齐；
- 零第三方 Swift 依赖；
- 所有文件严格 ≤ 800 行（测试 ≤ 1,000 行）。

## 4. 验收标准
- `swift test --package-path apple --disable-xctest` 通过（包含 `ComposeReplyContextTests`）；
- `bash scripts/build-macos-app.sh --fast --install` 构建安装成功；
- Zero-Hijack 后台截图验收通过，且 `bash scripts/check-file-lines.sh` 通过。
