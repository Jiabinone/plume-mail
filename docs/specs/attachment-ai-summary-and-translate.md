# Spec: Attachment AI Brief, Key Facts & Bilingual Document Translation Studio

## 1. 背景与用户痛点
Plume Mail 已经具备强大的本地附件文本提取与索引能力（`AttachmentContentExtractor` + `AttachmentVisionOCR`，支持 PDF、DOCX、TXT/CSV/JSON 及图片 OCR），但用户在 **Attachments Hub（附件中心）** 选中一份 10 页英文 PDF 合同、外文商业发票、日文报价单或扫描件时，目前只能看到一段未经整理的原始纯文本片段——缺少：
1. **一键 AI 附件核心简报与结构化提取**：快速看懂这份附件讲什么、关键金额/日期/条款风险点是什么、需要自己做什么；
2. **附件正文沉浸式双语对照翻译**：将提取出的多段落外文文档按 `[SEG N]` 分段精准翻译，支持「双语对照 / 仅译文 / 原文」切换与段落复制；
3. **附件定向多轮追问（Ask This Attachment）**：直接向当前文档提问（如“违约金条款和续约截止日是什么？”“帮我核对币种、税率与总价”），给出带原文依据的回答。

## 2. 核心设计方案

### 2.1 Rust 后端长文本与分段翻译保真增强（`crates/plume-daemon/src/rpc/ai_polish_translate.rs`）
- 增强现有 `handle_ai_translate_text` RPC（零新增路由，不触碰 `mod.rs`/`params.rs`/`results.rs`）：
  - 当真实 AI 开启时，透传分段标记 `[SEG N]`，由 `AiClient::translate` 精准按段翻译；
  - 增强 demo 模式下的 `handle_ai_translate_text`：当输入正文包含 `[SEG N]` 分段标记时，严格按每个 `[SEG N]` 段落独立生成对应语种的清晰演示译文并保留 `[SEG N]` 索引结构，避免把整个分段块拼成一大坨破坏双语对齐。

### 2.2 附件 AI 引擎与结构化解析（`PlumeAttachmentsKit`）
- **`AttachmentAiStudioModels.swift`**：
  - `AttachmentAiBrief`：`tldr`、`keyFacts: [AttachmentAiFact]`（含类型图标：金额/日期/条款/风险/主体/指标）、`riskHighlights: [String]`、`suggestedActions: [String]`、`outputLanguage`、`cachedAtTs`、`isDemoFallback`；
  - `AttachmentBilingualParagraph`：`index`、`originalText`、`translatedText`；
  - `AttachmentBilingualDocument`：`targetLanguage`、`translatedTitle`、`paragraphs: [AttachmentBilingualParagraph]`、`isDemoFallback`；
  - `AttachmentQaTurn`：`id`、`question`、`answer`、`evidenceQuote`、`createdAtTs`。
- **`AttachmentAiStudioEngine.swift`**：
  - **智能分段器**：将提取出的附件纯文本（PDF/DOCX/CSV/OCR 文本）规范化并切分为适合翻译和展示的自然段（每段 1...600 字，最多取前 28 段 / 12,000 字符，避免超长文档拖慢响应），编码为 `[SEG 0]\n...\n[SEG 1]\n...` 格式并支持无损回解析 `parseSegmentedTranslation(...)`；
  - **结构化附件简报 Prompt 与容错解析**：构造严格防 Prompt Injection 的 `<untrusted_attachment_content>` 提示词，调用 `store.client.aiDraftReply(messageId: item.messageId, instruction: prompt, outputLanguage: lang)`（真实走 Responses API `/responses`），将模型 JSON（或降级 Markdown 文本）解析为 `AttachmentAiBrief`；
  - **附件定向追问 Prompt**：携带附件元信息、截断正文与近期问答记录，构造精准问答 Prompt，返回结论与原文摘录；
  - **SQLite 持久化缓存键**：`att_brief:<itemId>:<lang>` 与 `att_tr:<itemId>:<lang>`，复用 `store.client.getTranslationCache` / `setTranslationCache`；
  - **高仿真 `--demo` 双语演示引擎**：当 `!store.settings.ai.enabled && isDemo` 时，根据附件文件名/类别（发票/报价单/合同/日程/图片 OCR/CSV 等）及已提取正文生成真实可读的中英文结构化简报、逐段双语对照与追问回答。
- **`AttachmentAiStudioL10n.swift`**：独立 EN / `zh-Hans` 双语键对称文件。

### 2.3 原生 macOS Atelier UI（`PlumeAttachmentsUI` + `AttachmentsHubView+Detail.swift`）
- **`AttachmentAiStudioCardView.swift`**（内联嵌入 Attachments Hub 详情页）：
  - 位于 `AttachmentExtractedContentCardView` 下方（或紧邻），展示：
    - 顶栏标题「附件 AI 解读与翻译」+ 状态徽标（已缓存 / 实时 AI / Demo / 未提取文本）；
    - 一键操作按钮组：`生成 AI 简报`、`双语翻译附件`、`打开深度工作室（摘要 + 译文 + 追问）`；若附件尚未提取文本，点击任一动作自动先调用 `store.indexSingleAttachment(item)` 提取后再执行，零手动前置步骤；
    - 简报生成后内联呈现 TL;DR、关键事实芯片与风险提示，支持一键复制简报或展开完整工作室弹窗。
- **`AttachmentAiStudioSheetView.swift`**（独立宽敞工作室弹窗 `840 × 620`）：
  - 三个清晰分段标签页：
    1. **AI 简报与关键事实（Brief & Facts）**：TL;DR 卡片、结构化关键事实网格（金额/日期/条款/风险）、行动建议清单、一键复制 Markdown 简报、一键切换输出语言并重新生成；
    2. **双语对照翻译（Bilingual Translation）**：目标语言选择器（简中/英文/日文/韩文/法文/德文/西班牙语）、显示模式三态切换（`双语对照` / `仅译文` / `原文`）、逐段对齐排版卡片、单段复制与全文译文复制；
    3. **附件追问（Ask Attachment）**：预设快捷问题胶囊（依文档类型动态推荐，如“提取金额与付款期限”“排查风险条款”“总结核心结论”“译成英文要点”）+ 底部提问输入框 + 多轮问答历史流 + 原文佐证引用块。
- **`AttachmentsHubView+Detail.swift`**：仅增加 ≤ 20 行代码挂载 `AttachmentAiStudioCardView`、操作栏快捷入口与 `.sheet(item: $aiStudioTarget)`，严格保持总行数 ≤ 745 行。

## 3. 安全与红线
- 不触碰任何在途 occupied paths；不新增第三方依赖；Rust 保持 `#![forbid(unsafe_code)]`。
- 高风险附件（`safetyReport.requiresConfirmation`）仍保留既有安全警告提示，AI 仅处理本地已提取纯文本，绝不执行附件内嵌脚本或宏。
