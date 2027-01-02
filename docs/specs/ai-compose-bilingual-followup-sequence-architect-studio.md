# Compose AI Multi-Touch Cross-Language Follow-Up Sequence Architect Studio

## 1. 背景与痛点
在跨国商务合作、客户提案、外商催款、高管请示或海外招聘沟通过程中，发出第一封邮件（Day 0）往往只是开始——大量回复实际发生在第 2 封（Day +3 礼貌轻推）或第 3 封（Day +7 换角度补充价值 / 优雅收口）。
跨语言写跟进序列存在三大高频痛点：
1. **文化分寸极难拿捏**：用英文、日文（敬语）、德文（Sie）、法文（vous）连发跟进时，措辞过重显得冒犯催促，过轻又无法推动决策；
2. **上下文与数据易漂移**：后续跟进若手动重写，容易漏掉首封里的报价数字、截止日期或核心承诺；
3. **缺少从写信窗口直接一键编排与落地的闭环**：现有周期邮件（Recurring）面向固定重复报表，跟进雷达（Follow-Up Radar）面向已发出后逾期的单封补救，写信当下仍缺少**前瞻性的多触点跨语种跟进序列编排工作室**。

## 2. 目标与核心能力
1. **写信底栏原生无冲突入口**：
   - 在 `ComposeWindowView+Toolbar.swift` 的 `secondaryActionButtons` 中新增 `ComposeFollowUpSequenceButtonView`（遵循 `ComposeBilingualCowriterButtonView` 同款自持 sheet 架构，不触碰 `ComposeWindowView.swift` 或 `ComposeWindowView+Polish.swift`）。
2. **跨文化跟进策略配置台**：
   - 自动读取当前写信草稿的收件人、主题、正文与目标语言线索。
   - 支持配置：
     - **业务场景预设**：商务合作/提案推进、采购/供应商催办、高管决策请示、海外招聘与面试跟进、客户续约/方案确认；
     - **目标语种**：EN / ZH-CN / JA / KO / DE / FR / ES；
     - **文化礼仪递增曲线**：柔和谦逊（Gentle & Deferential）、平衡专业（Balanced Executive）、干脆高效（Crisp & Direct）；
     - **触点步数与节奏**：3 步（Day 0 → Day +3 → Day +7）或 4 步（Day 0 → Day +3 → Day +7 → Day +12），附带按收件人域名/语言推断的最佳商务投递时段建议。
3. **Responses API 实时流式生成 + 可折叠思考轨迹**：
   - 调用 `AiCompleteStreamHub.shared.start(...)`（`ai.complete_text_stream`，自动注入 SQLite 术语词库）实时流式生成完整多步跨语种序列，展示可折叠 Reasoning Trace、TTFT/吞吐速率/术语命中数与一键停止按钮。
4. **逐封双语核验、文化压力仪与事实守卫**：
   - 每一步触点卡片展示：
     - 节奏标签（如 `Step 1 · Day 0`、`Step 2 · Day +3 · 轻推补充价值`）与推荐投递时段提示；
     - 目标语主题与正文（支持直接行内微调编辑）；
     - 一键切换/并排显示的**母语回译核验（Back-Translation）**；
     - **文化礼仪与催促压力评级**（低压力 / 适中 / 明确推进）+ 文化注意要点；
     - **数字/日期/金额事实守卫**（对比 Day 0 草稿关键数值，标记是否完整一致）。
5. **真实落地动作（零占位、零假按钮）**：
   - **应用 Step 1 到当前写信草稿**：直接写入 `store.composeState.subject` 与 `store.composeState.body` 并触发 `onDraftMutated()` 自动保存；
   - **将后续跟进步骤（Step 2..N）批量保存为本地草稿**：真实循环调用 `store.client.saveDraft(accountId:replaceUid:nil, to:..., cc:..., bcc:..., subject:..., textBody:...)`（附清晰 `[Day +N]` 规划前缀提示），完成后给出已保存草稿数量提示；
   - **一键复制整套双语跟进剧本 Markdown**；
   - 完整 `--demo` 模式提供开箱即用的跨语种 3 步/4 步专业跟进序列演示与流式回放。

## 3. 架构与文件边界
- `PlumeComposeKit`：
  - `ComposeFollowUpSequenceModels.swift`：`FollowUpSequenceGoal`、`FollowUpEscalationCurve`、`FollowUpStepCountOption`、`FollowUpPressureLevel`、`FollowUpSequenceStep`、`FollowUpSequencePlan`、`FollowUpSequenceFactGuard`。
  - `ComposeFollowUpSequenceEngine.swift`：从当前草稿提取语境与事实锚点、构建 Responses API 流式 Prompt、容错解析 JSON 多步序列、数值事实核验、收件人邮箱解析辅助（转 `[EmailAddress]`）、Markdown 导出与确定性 `--demo` 多语种序列生成器。
  - `ComposeFollowUpSequenceL10n.swift`：EN / ZH 100% 对称词典（key 前缀 `compose_seq.*`）。
- `PlumeComposeUI`：
  - `ComposeFollowUpSequenceButtonView.swift`：写信底部工具栏紧凑按钮，自持 `@State private var showStudioSheet = false` 并挂载 `.sheet`。
  - `ComposeFollowUpSequenceCardsView.swift`：时间轴步进卡片、目标语/回译双栏或切换预览、行内可编辑框、文化压力评级徽章与事实守卫条。
  - `ComposeFollowUpSequenceStudioSheetView.swift`：880×640 Atelier 工作室，接入 `AiCompleteStreamHub.shared` 实时流式输出与可折叠思考轨迹，实现应用 Step 1、批量调用 `store.client.saveDraft(...)` 保存后续草稿、与复制 Markdown。
- `PlumeApp`：
  - `ComposeWindowView+Toolbar.swift`：仅在 `secondaryActionButtons` 中新增 4–6 行接入 `ComposeFollowUpSequenceButtonView`（当前 564 行，修改后仍 ≤ 580 行）。

## 4. 红线与非功能要求
- 严禁修改 `ComposeWindowView+Polish.swift`、`ComposeWindowView+RagGrounding.swift` 或 `ComposeWindowView.swift`。
- 零第三方 Swift 依赖，严格 Swift 6 并发安全，单文件 ≤ 800 行，EN/ZH 双语键 100% 对称，严禁写入任何真实 API Key。
