# Compose Confidential Watermark AI Sensitivity Classifier & Bilingual NDA Stamp Studio

## 1. 背景与痛点
Plume Mail 写信窗口附件条（`ComposeAttachmentBudgetBarView`）中的 `ComposeWatermarkPopoverView` 已支持本地 PDF 矢量水印与图片栅格水印的实时预览与一键盖章。但在真实跨国商务、法务、投融资与 HR 外发场景中，用户仍面临三大痛点：
1. **敏感级别全靠肉眼判断**：发件人经常忽略草稿主题、正文或附件 PDF 内包含的报价、股权、薪酬、未公开财报或外部域名受众（如 `alice@fund.vc`）风险，不知应选用「内部」「机密」「严禁外传 - NDA」还是「法务特权」等级。
2. **双语水印与保密声明难写准**：向海外收件人发送带水印文件时，往往需要同时包含英文与目标语（如中文/日文/韩文/德文/法文/西文）的紧凑矢量安全水印文案以及对应的邮件正文保密与禁止转发声明，手工撰写易出现措辞生硬或法律含义偏差。
3. **缺少一键应用与回译核验闭环**：用户希望 AI 不仅给出分级建议，还能直接把推荐的紧凑双语水印文本、透明度、角度、平铺模式与收件人/日期溯源开关一键写入水印控件并实时刷新预览，同时对目标语保密声明给出母语回译核验与一键插入正文。

## 2. 产品目标与核心能力
在 `ComposeWatermarkPopoverView` 中深度集成 **AI 机密水印分级与双语保密声明工作室（AI Confidential Watermark & Bilingual Guard Studio）**：
1. **AI 敏感级别与外部受众分类器**：
   - 综合草稿 `composeSubject`、`composeBody`、当前选中附件文件名/类型/大小、PDF 前两页可读文本摘要（使用 macOS 原生 `PDFKit` 安全提取，零第三方依赖）以及 `recipientHint`（检测是否为外部域名）调用 `client.aiCompleteText`（Responses API，`scenario: "analysis"`，`responseFormat: "json"`）。
   - 输出结构化评估报告 `ComposeWatermarkAiReport`：
     - 推荐保密等级（`internalUse` / `confidential` / `strictlyConfidentialNda` / `boardRestricted` / `legalPrivileged`）与风险评分（0–100）；
     - 命中的敏感线索列表（类别、摘录片段、双语风险解释）；
     - 推荐水印配置（紧凑双语水印文案如 `CONFIDENTIAL · 机密`、是否开启收件人溯源、是否开启日期戳、推荐透明度/角度/布局）；
     - 目标语保密与禁止转发声明（`bilingualNoticeTarget`）+ **母语回译核验（`bilingualNoticeBackTranslation`）** + 文化与法务措辞提示。
2. **弹窗内联 AI 抽屉 + 完整双语工作室弹窗**：
   - 在 `ComposeWatermarkPopoverView` 内提供紧凑的 `ComposeWatermarkAiDrawerView`（含「AI 敏感分级与双语水印」一键触发按钮、分级徽章、紧凑摘要、一键「应用 AI 推荐水印」按钮与「打开双语保密工作室」入口）。
   - `ComposeWatermarkAiStudioSheetView` 提供完整的交互工作室：切换目标收件人语言（`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`）、切换法务语气（标准商务 / 严苛 NDA / 董事会受限）、查看敏感线索与外部受众风险、对照审阅目标语保密声明与回译核验、一键应用水印参数并回刷预览、一键复制或直接插入（`onInsertCoverNote`）保密声明至邮件正文。
3. **完整 `--demo` 支持与零侵入**：
   - 当 `PLUME_DEMO_ATTACHMENTS=budget` 或 `--demo` 模式下未启用远端 AI 时，自动根据演示 PDF（含外部收件人 `alice@fund.vc`）与所选目标语返回高真实度、多语种确定性分级报告、双语水印建议与保密声明回译，确保演示体验丝滑完整。

## 3. 文件行数与架构约束
- 当前 `ComposeWatermarkPopoverView.swift` 为 782 行，接近 800 行红线。本票必须把 `applyToSelectedAttachment()` 及 `footerSection` 迁移到新扩展文件 `ComposeWatermarkPopoverView+AiGuard.swift` 中，确保重构后 `ComposeWatermarkPopoverView.swift` 降至 ≤ 720 行。
- `ComposeAttachmentBudgetBarView.swift` 仅向 `ComposeWatermarkChipButton` 透传已有的 `store`、`composeSubject`、`composeBody`、`onInsertCoverNote` 参数（+4 行，保持 ≤ 750 行）。
- 零第三方 Swift 依赖，全量 EN / ZH-Hans 键对称。
