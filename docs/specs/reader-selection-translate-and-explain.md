# Spec: Reader Selection Instant Translate & Contextual AI Explain Studio

## 1. 背景与用户痛点
跨语言重度办公用户在阅读长篇英文/日文/德文技术邮件、合同沟通或 Newsletter 时，常常不想整封翻译破坏原文排版，而只想**划选一个长难句、行业缩略语或条款段落**，立即获得：
1. **秒级划词译文**（支持随时切换目标语言，且二次划选命中 SQLite 缓存零等待）；
2. **结合整封邮件上下文的 AI 深度释义（Contextual Explain）**：不仅逐字翻译，还能指出术语含义、商务潜台词、隐含承诺或潜在风险；
3. **阅读到回复的闭环动作**：一键复制译文或双语对照、一键引用原句/译文打开回复草稿。

同时，Plume Mail 的安全铁律要求 `EmailWebView` 必须严格保持 `config.defaultWebpagePreferences.allowsContentJavaScript = false`，绝不能为实现划词而放开邮件正文脚本执行权限。

## 2. 核心设计方案

### 2.1 零安全妥协的 WebKit 隔离划词桥接（`EmailWebView.swift`）
- 保持 `config.defaultWebpagePreferences.allowsContentJavaScript = false` 与 `WKContentRuleList` 远程阻断规则完全不变。
- 利用 Apple WebKit 的 App 隔离脚本世界（`WKContentWorld.defaultClient`），在 `EmailWebView.makeNSView` 注入轻量化 `WKUserScript`（`.atDocumentEnd`, `forMainFrameOnly: true`, `in: .defaultClient`）并注册弱引用代理 `WKScriptMessageHandler`（通道名 `plumeSelection`，在 `dismantleNSView` 移除防内存泄漏）：
  - 监听 `mouseup`、`keyup` 与 `selectionchange`（带 120ms 防抖）；
  - 当用户选中非空文本（trim 后 2...1600 字符）时，提取 `selectedText`、所在段落周边上下文 `surroundingContext`（最多 400 字符）以及选区 `getBoundingClientRect()`（转换为容器归一化坐标 `anchorX`, `anchorY`）；
  - 选区清空或滚动时自动回调 `nil` 收起浮动动作条。
- 回调模型 `ReaderTextSelection` 定义在 `PlumeReaderKit/SelectionTranslateModels.swift`（`PlumeAppCore` 已依赖 `PlumeReaderKit`，无循环依赖）。

### 2.2 划词翻译与 AI 语境释义引擎（`PlumeReaderKit`）
- **`SelectionTranslateModels.swift`**：
  - `ReaderTextSelection`（`text`, `surroundingContext`, `normalizedAnchorX`, `normalizedAnchorY`, `sourceMessageId`）
  - `SelectionAssistMode`（`.translate` | `.explain`）
  - `SelectionExplainResult`（`translation`, `contextualMeaning`, `keyTerms: [SelectionTermNote]`, `toneOrRiskNote`, `suggestedReplyAngle`, `isDemoFallback`）
  - `SelectionTranslateCachePayload`（`Codable` 持久化结构体）
- **`SelectionTranslateEngine.swift`**：
  - **语种自动识别与目标语言推断**：若选中文本含明显 CJK 字符且当前默认目标语是中文，自动建议英译（可一键切换）；否则默认使用 `store.settings.ai.targetLanguage`（或界面语言）；
  - **缓存键生成**：稳定 FNV-1a / SHA-256 哈希键 `sel_tr:<hash>:<lang>` 与 `sel_ex:<hash>:<lang>`，复用现有 `translation.cache_get` / `translation.cache_set` SQLite 持久化缓存；
  - **AI 语境释义 Prompt 构造与健壮 JSON/纯文本容错解析**：为 `ai.draft_reply` 构造严格防 Prompt Injection 的 `<selected_excerpt>` + `<surrounding_context>` 释义指令，要求仅返回严格 JSON（含 `translation`, `contextual_meaning`, `key_terms`, `tone_or_risk_note`, `suggested_reply_angle`），同时兼容模型偶发返回 Markdown/纯文本时的优雅降级；
  - **高质量 `--demo` 离线兜底**：当 `!store.settings.ai.enabled` 且处于 `--demo` 模式时，针对中英文商务/发票/SLA/合同/技术邮件片段给出结构完整的双语演示译文、术语卡与语气/行动提示。
- **`SelectionTranslateL10n.swift`**：独立双语词典，覆盖所有 EN/ZH 界面文案、按钮标签、提示语、错误态与无障碍标签。

### 2.3 原生 macOS Atelier 浮动动作条与双语释义卡片（`PlumeReaderUI` + `PlumeApp`）
- **`SelectionTranslatePopoverView.swift`**：
  - **紧凑浮动动作条（Compact Pill Bar）**：用户划词后在阅读区右上/选区附近优雅浮现（不遮挡选中文字、不超出阅读器边界），提供：
    - `翻译`（`globe`）
    - `AI 释义`（`sparkles`）
    - `复制`（`doc.on.doc`）
    - 关闭按钮（`xmark`）
  - **展开式双语释义卡片（Expanded Atelier Card）**：宽度自适应（最大 440pt，带玻璃质感与细腻阴影），包含：
    - 顶栏：模式切换分段控件（`即时翻译` / `AI 语境释义`）、目标语言菜单（简中/英文/日文/韩文/法文/德文/西班牙语）、缓存命中徽标 / Demo 徽标、关闭按钮；
    - 原文折叠预览条（最多 2 行，可展开）；
    - 译文 / 语境解读主区域（可划选复制）：在 `AI 释义` 模式下分模块展示「地道译文」「结合邮件语境解读」「关键术语拆解胶囊」「语气/承诺与风险提示」；
    - 底部闭环动作栏：`复制译文`、`复制双语对照`、`引用并回复`（直接打开撰写窗或填充回复上下文）、`重新生成`。
- **`MessageDetailView+SelectionTranslate.swift` & `MessageDetailView.swift`**：
  - 仅在 `MessageDetailView.swift` 最小化接入 `onSelectionChange` 回调、`.overlay(alignment: .topTrailing)` 挂载与邮件切换时清理选区状态（改动 ≤ 20 行，严控文件总行数 ≤ 760 行）；
  - 所有 RPC 调用逻辑（`store.client.getTranslationCache` → `store.client.aiTranslateText` / `store.client.aiDraftReply` → `store.client.setTranslationCache`）与快捷键 `⌥⌘L`（支持对剪贴板/当前选区或示例句快速唤起划词释义卡，便于纯文本邮件与键盘流用户）全部收口在 `MessageDetailView+SelectionTranslate.swift`。

## 3. 安全与性能约束
- `EmailWebView` 的 `allowsContentJavaScript` 保持 `false`，邮件内嵌恶意 `<script>` 绝对不可执行。
- 划词脚本运行在隔离的 `.defaultClient` 世界，仅读取文本与矩形坐标，不修改任何 DOM 结构、不发起任何网络请求。
- AI 请求带防重复/取消机制（快速连续划词自动取消上一个未完成 Task），严格尊重 `accessibilityReduceMotion`。
