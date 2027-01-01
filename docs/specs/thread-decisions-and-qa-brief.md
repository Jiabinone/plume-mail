# Spec: 零 Token 长邮件会话决策、待定问题与承诺全景提取器 (`thread-decisions-and-qa-brief`)

## 1. 背景与痛点
重度高频邮件用户打开 8–20 封往来的长讨论串（方案评审、合同条款确认、项目发布、供应商采购、故障复盘）时，即使已有 `ThreadTimelineView`（按时间/未读/附件/参与者筛选）和简单摘要，仍需人工逐封阅读才能回答四个关键问题：
1. **到底敲定了哪些决策（Decisions）？**（谁同意/确认/拍板了什么？）
2. **还有哪些问题悬而未决（Open Questions）？**（哪些提问后续已有别人回复，哪些仍未答复？）
3. **提到了哪些截止时间与金额承诺（Deadlines & Amounts）？**
4. **目前谁在“持球”（Ball-in-Court）与会话响应节奏如何？**

调用云端 LLM 摘要需要 API Key、网络与等待时间。本票提供一套**100% 本地零 Token、纯确定性中英双语**的会话全景简报提取引擎与 Atelier 交互弹窗，即点即看、一键跳回原邮件、一键复制含 `plume://message/<id>` 深度链接的 Markdown 决策纪要。

## 2. 核心设计（100% 纯本地 Swift、零第三方依赖）
### 2.1 数据模型（`ThreadBriefModels.swift`）
- `ThreadBriefTab`（`String`, `CaseIterable`, `Identifiable`, `Sendable`）：`.overview` / `.decisions` / `.questions` / `.commitments`
- `ThreadBriefQuestionStatus`: `.open` / `.likelyAnswered`
- `ThreadBriefEntryKind`: `.decision` / `.question` / `.deadline` / `.amount`
- `ThreadBriefItem`（`Codable`, `Sendable`, `Identifiable`, `Equatable`）：
  - `id: String`
  - `kind: ThreadBriefEntryKind`
  - `text: String`（清洗后的单句/短句证据原文，去除引用符号与多余空白）
  - `messageId: String`
  - `senderName: String`
  - `senderAddress: String`
  - `dateTs: Int64`
  - `questionStatus: ThreadBriefQuestionStatus?`（仅 `.question` 使用）
  - `answeredByName: String?`（若后续有其他参与者回复，标注回复人）
  - `confidence: Double`（0.0–1.0）
- `ThreadParticipantPulse`: `{ email, displayName, messageCount, shareRatio, isLastSender, isVip, averageReplyGapSeconds: Int64? }`
- `ThreadExecutiveBrief`:
  - `subject: String`
  - `messageCount: Int`
  - `participantCount: Int`
  - `spanHours: Int`
  - `lastSenderName: String`
  - `lastMessageTs: Int64`
  - `decisions: [ThreadBriefItem]`
  - `openQuestions: [ThreadBriefItem]`
  - `deadlines: [ThreadBriefItem]`
  - `amounts: [ThreadBriefItem]`
  - `participants: [ThreadParticipantPulse]`
  - `isDemoSample: Bool`

### 2.2 纯确定性中英双语提取引擎（`ThreadBriefEngine.swift`）
1. **严格去噪与引用剥离**：
   - 先剔除引用回复块（`>` 行、`On ... wrote:`、`在 ... 写道：`、`-----Original Message-----`、`原始邮件`）与常见签名档分隔符（`--`），防止历史重复内容被反复提取多次。
2. **中英双语信号提取规则**：
   - **决策 / 达成一致（Decisions）**：匹配含明确拍板/确认语义的句子（`agreed`, `approved`, `confirmed`, `decided`, `finalized`, `signed off`, `go ahead with`, `let's proceed with`, `we will use`, `已确认`, `同意`, `敲定`, `拍板`, `定下来`, `按此执行`, `通过审批`, `没问题，就按`），过滤单纯礼貌词（如 `"Thanks, confirmed receipt"` 降权或排除）。
   - **待定问题与请求（Questions）**：提取含 `?` / `？` 或请求确认表达（`could you`, `can you confirm`, `would you`, `please advise`, `any update on`, `是否可以`, `能否提供`, `请确认`, `什么时候`, `是否需要`）的句子；
     - **智能答复状态推断**：若该消息之后存在**另一位不同发件人**发送的后续邮件，则标记为 `.likelyAnswered` 并记录 `answeredByName`；若位于最后一封邮件或后续仅有同一发件人自追发，则标记为 `.open`。
   - **截止日期（Deadlines）**：提取含 `by Friday`, `by Monday`, `EOD`, `COB`, `deadline`, `before <month/day>`, `due on`, `周五前`, `下周一`, `月底前`, `明天前`, `截止`, `最晚` 的短句。
   - **金额与商务数字（Amounts）**：提取含 `$`, `US$`, `¥`, `CNY`, `RMB`, `€`, `£`, `USD` 搭配数字的短句（避免匹配普通日期或版本号）。
3. **参与者脉搏（Participant Pulse）**：
   - 按时间顺序计算相邻不同发件人的回复间隔均值（`averageReplyGapSeconds`），统计消息占比、标注 `isLastSender`（当前“持球方/最近发出方”）。
4. **去重与 Markdown 纪要导出（`exportMarkdown(_ brief: ThreadExecutiveBrief, localeCode: String) -> String`）**：
   - 输出结构清晰的 Markdown 决策简报，含概览 KPI、已敲定决策、待确认问题（标注 `[ ]` / `[x]`）、截止日期/金额与 `plume://message/<id>` 深度链接。
5. **Demo 展示样本（`demoShowcaseBrief(subject:localeCode:nowTs:)`）**：
   - 当 `isDemo == true` 且当前会话真实提取项极少（例如单封或短测试邮件）时，提供一份结构完整的中英双语多轮产品/合同评审演示简报（含 3 条决策、3 条问题含 2 条未答/1 条已答、2 条截止日期、2 条金额、3 位参与者脉搏），并带有明显的 Demo 徽章。

### 2.3 EN / ZH-Hans 100% 双语键对齐（`ThreadBriefL10n.swift`）
- 覆盖触发按钮、弹窗标题、4 个 Tab、KPI 指标、问题状态徽章、参与者响应时长格式、空态提示、操作按钮（跳转原邮件 / 复制 Markdown 纪要 / 已复制提示）与无障碍标签。

### 2.4 原生 SwiftUI Atelier 界面与接线
1. **`ThreadBriefSheetView.swift`**：760×560 会话决策与问题简报弹窗：
   - 顶部标题栏 + 消息数/参与者/跨度 KPI 胶囊 + 「复制纪要 / Copy Brief」按钮；
   - 分段切换条（`概览 / 决策 / 问题 / 承诺与金额`）；
   - 概览视图呈现参与者响应脉搏卡片（头像徽章、占比微条、平均回复时长、「最新发言」提示）及各分类精选摘要；
   - 列表行支持一键 **跳转原邮件**（调用 `onJumpToMessage(messageId)` 并关闭弹窗）与单条复制；
   - 问题 Tab 顶部提供「全部 / 仅待答」快速切换；
   - 严格遵循 `PlumePalette`、`PlumeMetrics` 与 `accessibilityReduceMotion`。
2. **`ThreadTimelineFilterBarView.swift`**（当前 387 行，最小增量接线）：
   - 在 `Copy Digest` 按钮旁新增紧凑「简报 / Brief」按钮（仅增加可选参数 `onOpenBrief: (() -> Void)? = nil` 保持旧调用兼容）。
3. **`ThreadTimelineView.swift`**（当前 550 行，最小增量接线）：
   - 持有 `@State private var showBriefSheet: Bool = false`，计算并传入 `ThreadBriefEngine.build(...)`，挂载 `.sheet(isPresented: $showBriefSheet)` 并连接 `store.openThreadMessage(id:)`。

## 3. 非目标（Non-Goals）
- 不调用云端 AI / LLM API，不增加 Rust RPC 或 SQLite schema 变更；
- 不修改 `MessageDetailView*`、`ThreadTimelineInsightsEngine.swift` 或任何在途占用文件；
- 不引入任何第三方 Swift 依赖包。

## 4. 验证标准
- `apple/Tests/PlumeModelsTests/ThreadBriefTests.swift` 覆盖：
  - 引用块（`>` / `On ... wrote:` / `在 ... 写道：`）与签名剥离防重复；
  - 中英文决策、问题、截止日期、金额正例提取与礼貌语反例去噪；
  - 后续不同发件人回复将问题标为 `.likelyAnswered`，同发件人追发或末封邮件保持 `.open`；
  - 参与者脉搏占比与平均回复间隔计算；
  - Markdown 导出包含 `plume://message/` 链接与正确 `[ ]`/`[x]` 状态；
  - `ThreadBriefL10n` 100% EN / ZH-Hans 键与占位符对齐。
- `bash scripts/check-file-lines.sh`、`swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter ThreadBriefTests` 全绿。
