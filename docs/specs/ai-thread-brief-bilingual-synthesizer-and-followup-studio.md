# AI Thread Decisions & Q&A Bilingual Synthesizer, Open-Loop Radar & Alignment Reply Studio

## 1. 背景与用户痛点
Plume Mail 阅读器的会话时间轴已提供 `ThreadBriefSheetView`（会话决策与问答简报），但底层 `ThreadBriefEngine` 目前完全依赖本地正则启发式提取（按 `?` 找问题、按关键词找决定）。在真实跨国/跨语言长邮件串中存在三大短板：
1. **语义隐性决策漏检**：诸如“按 B 方案推进，预算控制在 45k 以内”或委婉的日式/英文确认语句常被正则漏掉，且无法区分共识状态（已拍板 `confirmed` / 暂定 `tentative` / 存在分歧 `contested`）。
2. **跨语种问答无法配对**：例如邮件 #2 用英文抛出 3 个问题，邮件 #4 用中文或日文回复了其中 2 个，本地正则无法做跨语种语义匹配，导致未决问题列表噪声极高。
3. **看完简报仍要手写对齐邮件**：用户看完决策和未决问题后，往往需要立即发一封“决策对齐纪要（Alignment Recap）”或“未决问题定向催办（Chase Open Loops）”——而且常需要面向多语种收件人发出双语版本。

## 2. 产品目标与核心能力
在 `PlumeReaderKit` + `PlumeReaderUI` 中（完全避让 `InboxInsights*` 在途文件），为 `ThreadBriefSheetView` 注入端到端 AI 深度双语编译与对齐回复闭环：

### 2.1 AI 深度双语决策与跨语种未决雷达（`ThreadBriefAiDrawerView`）
- 在 `ThreadTimelineView.swift` 调用 `ThreadBriefSheetView` 时透传 `store: store`（仅 1 行参数传递）。
- 在 `ThreadBriefSheetView` 头部栏新增紧凑 **AI Deep Brief（AI 深度编译）** 触发按钮与 **Alignment Reply（跨语言对齐回复）** 按钮，在 KPI 条下方可展开 `ThreadBriefAiDrawerView`：
  - 一键调用 Responses API（`store.client.aiDraftReply` 锚定会话最新邮件，结合 `store.threadMessages` + `store.selectedDetail` 正文上下文 + `TranslationGlossaryStore.shared` 启用术语词库）生成结构化双语深度简报：
    - **Executive Bilingual TL;DR**：目标语（7 语种可选 `TranslationTargetLanguage`）核心结论 + 可选双语对照译文；
    - **语义决策台账（Semantic Decisions）**：每条含决策内容、双语译文（当原会话语种 ≠ 目标语时）、负责人（Owner）、共识状态徽章（`Confirmed` / `Tentative` / `Contested`）与**点击直达原邮件**（调用 `onJumpToMessage`）；
    - **跨语种未决问题雷达（Cross-Language Open-Loop Radar）**：精准区分**仍未解决的阻塞问题（Blocking Open）**与**已在其他语种回复中关闭的问题（Resolved Cross-Lingually）**，标注提问人、阻塞责任人与引用消息跳转；
    - **承诺与关键数值核对（Commitments & Figures）**：提炼明确截止日期、金额与交付物；
    - 一键 **Copy Bilingual Markdown（复制双语会议纪要）**。

### 2.2 跨语言对齐纪要与未决追问回复工作室（`ThreadBriefAiAlignmentSheetView`, 820×580）
- 用户从 `ThreadBriefSheetView` 一键打开：
  - **三种高频回复意图**：
    - **Alignment Recap（拍板对齐纪要）**：总结已达成决策、明确下一步与截止日；
    - **Chase Open Loops（定向催办未决问题）**：仅列出尚未被回答的阻塞项并礼貌点名确认；
    - **Dual-Language Executive Update（双语同步简报）**：输出适合跨国团队直接群发的“目标语 + 对照语”双栏/上下对照正文；
  - **勾选纳入项**：用户可自由勾选哪些决策/未决问题要写进邮件，灵活增删；
  - **目标语种与语气**：支持 `TranslationTargetLanguage` 全 7 语种 + `Executive Concise` / `Collaborative Warm` / `Formal Board` 语气，自动注入 `TranslationGlossaryStore.shared` 专有名词词库；
  - **回译核验（Back-Translation）+ Fact Guard**：自动核验所选决策中的日期、金额、百分比、人名与编号是否完整保留在生成草稿中，标绿通过或高亮缺失项；
  - **一键写入撰写窗口（Open in Compose）**：优先基于 `store.selectedDetail` 调用 `store.prepareReply(detail:replyAll:)`（或回退 `store.prepareNewCompose()`），预填主题、收件人与正文并 `openWindow(id: "compose")`，同时支持 Copy Draft。

## 3. 缓存、离线与降级策略
- **SQLite KV 持久化缓存**：以会话消息 ID/时间戳列表 + 目标语 + 术语库指纹计算 FNV-1a 64-bit 键 `thread_brief_ai:<hex>:<lang>`，缓存 6 小时（21600s），非 demo 持久化，支持 Force Refresh。
- **`--demo` 零网络完整体验**：结合 `brief.isDemoSample` 或 `store.isDemoMode || store.launchDemoMode`，提供多语种跨国产品发布/合同评审示范会话的 AI 深度决策、跨语种问答配对、双语对齐纪要与回译核验夹具。
- **AI 未启用降级**：非 demo 且 `!store.settings.ai.enabled` 时，自动从本地 `ThreadExecutiveBrief` 升维构造确定性回退视图，并显示 Settings -> AI 快捷跳转按钮（`store.selectedSettingsTab = .ai; openSettings()`）。

## 4. 架构边界
- `PlumeReaderKit`：`ThreadBriefAiModels.swift`、`ThreadBriefAiEngine.swift`、`ThreadBriefAiL10n.swift`。
- `PlumeReaderUI`：`ThreadTimelineView.swift`（仅透传 `store: store`）、`ThreadBriefSheetView.swift`（当前 629 行，加轻量钩子后 ~675 行 ≤ 800）、`ThreadBriefSheetView+AiSynthesizer.swift`、`ThreadBriefAiDrawerView.swift`、`ThreadBriefAiAlignmentSheetView.swift`。
