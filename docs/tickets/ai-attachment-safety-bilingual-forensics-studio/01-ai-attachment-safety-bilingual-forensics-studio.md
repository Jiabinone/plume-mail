# Ticket 03: Attachment Safety AI Bilingual Forensics & Cross-Language Sender Verification Studio

## 模式与严格纪律（必读）
- **极速零编译模式**：**严禁编写任何单元测试，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。专注交付高质量、可直接通过编译的生产代码，严格核对 Swift 6 并发与可见性（`package`/`public`）、单文件 ≤ 800 行红线与 EN/ZH 双语键对称。
- **严禁写入任何真实 API Key**；严禁引入第三方 Swift 依赖；严禁修改 `owned_paths` 以外的任何文件。

## 实施步骤

### 1. 模型与双语本地化（`PlumeAttachmentsKit`）
1. 新建 `apple/Sources/PlumeAttachmentsKit/AttachmentSafetyAiModels.swift`（≤ 240 行）：
   - `AttachmentForensicVerdict`（`verifiedClean`, `likelyFalsePositive`, `verifyOutOfBand`, `likelyMaliciousLure`）及对应颜色语义标签/SF Symbol。
   - `AttachmentVerificationTone`（`politePartner`, `firmSecurity`）。
   - `AttachmentSafeHandlingStep`（`id`, `title`, `detail`, `isRecommended`）。
   - `AttachmentSafetyAiDraft`（`subject`, `targetBody`, `backTranslation`, `targetLanguage`）。
   - `AttachmentSafetyAiReport`（`verdict`, `confidenceScore`, `plainLanguageSummary`, `attackVectorBreakdown: [String]`, `safeHandlingChecklist: [AttachmentSafeHandlingStep]`, `senderVerificationDraft: AttachmentSafetyAiDraft`, `itEscalationSubject`, `itEscalationBody`, `usedLiveAi`, `generatedAt`）。
   - `AttachmentSafetyAiInput`（封装 `IndexedAttachmentItem` 关键字段、`AttachmentSafetyReport`、提取文本预览、目标语言、核验语气）。
2. 新建 `apple/Sources/PlumeAttachmentsKit/AttachmentSafetyAiL10n.swift`（≤ 320 行）：
   - 完整 EN / ZH-Hans 对称词典，覆盖研判等级、按钮、抽屉、3 标签工作室弹窗、复制/写信动作反馈与空状态。

### 2. AI 附件法证与跨语种核验引擎（`PlumeAttachmentsKit`）
1. 新建 `apple/Sources/PlumeAttachmentsKit/AttachmentSafetyAiEngine.swift`（≤ 450 行）：
   - `analyzeSafety(input:localeCode:client:isDemo:aiEnabled:) async -> AttachmentSafetyAiReport`：
     - 调用 `client.aiCompleteText(system:prompt:scenario:"security", outputLanguage:..., responseFormat:"json")`（Responses API），将离线 `AttachmentSafetyReport` 的每一条 `findings`、清洗前后文件名、MIME、发件人、主题与可选提取文本片段结构化送入。
     - 稳健解析 JSON 响应（去除围栏、兜底字段、置信度钳制 0...100）。
     - 在 demo 模式且未启用 AI 时，依据 `report.level`（`.highRisk` / `.caution` / `.safe`）、具体 `findings` 以及目标语言（支持 `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`）生成高可信、带真实母语回译的确定性法证报告与双语草稿。
   - `formatMarkdownReport(item:safetyReport:aiReport:localeCode:) -> String`：生成可直接提交 IT / SOC 或归档的完整 Markdown 取证报告。

### 3. UI 抽屉与深度工作室弹窗（`PlumeAttachmentsUI`）
1. 新建 `apple/Sources/PlumeAttachmentsUI/Views/AttachmentSafetyAiDrawerView.swift`（≤ 240 行）：
   - 紧凑 Atelier 内联卡片，紧贴 `AttachmentSafetyBannerView` 下方展示：
     - 未分析状态显示「AI 安全鉴证与跨语言核验」触发按钮（高风险/警告附件用警示渐变胶囊，安全附件用轻量合规复核胶囊）；
     - 分析中显示加载指示；
     - 完成后展示研判徽章、置信度、简明结论、首条 macOS 安全处置建议以及「打开双语法证工作室」按钮。
2. 新建 `apple/Sources/PlumeAttachmentsUI/Views/AttachmentSafetyAiStudioSheetView.swift`（≤ 480 行）：
   - 完整 3-Tab Studio Sheet（`720x580`）：
     - Tab 1（威胁鉴证与处置）：研判总览卡、离线告警与 AI 攻击向量拆解、可交互勾选的 macOS 安全处置清单；
     - Tab 2（发件人跨语言核验）：目标语言选择器（`en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`）、核验语气切换胶囊、重新生成按钮、双栏对照「目标语核验邮件」与「母语回译核验」、一键「打开写信草稿」与「复制草稿」；
     - Tab 3（IT 安全升级简报）：结构化 IT SecOps 升级主题与正文预览、一键「复制 Markdown 法证报告」与「打开 IT 升级邮件草稿」。

### 4. 附件中心详情页挂载（`PlumeApp`）
1. 新建 `apple/Sources/PlumeApp/Views/AttachmentsHubView+SafetyAi.swift`（≤ 180 行）：
   - 封装 `attachmentSafetyAiDrawer(item:safetyReport:)`、`runAttachmentSafetyAi(item:safetyReport:targetLanguage:tone:)` 以及打开写信草稿回调（直接填充收件人/主题/正文并唤起 Compose 窗口，同时提供剪贴板复制回退，严禁占位 stub）。
2. 更新 `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift`（当前 732 行，仅增加 ≤ 14 行至 ≤ 746 行）：
   - 添加状态字段（`safetyAiReports: [String: AttachmentSafetyAiReport]`、`safetyAiLoadingIds: Set<String>`、`safetyAiErrors: [String: String]`、`safetyAiStudioTarget: AttachmentSafetyAiLaunchTarget?` — 去掉 `private` 供 `+SafetyAi.swift` 访问）；
   - 在 `AttachmentSafetyBannerView(...)` 紧下方挂载 `attachmentSafetyAiDrawer(item: item, safetyReport: safetyReport)`；
   - 在 `.sheet(...)` 链追加 `.sheet(item: $safetyAiStudioTarget)` 展示 `AttachmentSafetyAiStudioSheetView`。

## 完成标准（零编译自检清单）
- 所有新建与修改文件均在 `owned_paths` 内且每个文件 ≤ 800 行（特别核对 `AttachmentsHubView+Detail.swift` ≤ 750 行）。
- Swift 6 模块边界（`PlumeAttachmentsKit` / `PlumeAttachmentsUI` 使用 `package`，`PlumeApp` 已有 `import PlumeAttachmentsUI` 和 `import PlumeAttachmentsKit`）完全正确。
- EN / ZH-Hans 双语键完全对称，`--demo` 模式下进入附件中心选中任意附件均可无阻塞运行 AI 法证分析、切换目标语查看回译、勾选处置清单并一键唤起核验/升级写信草稿。
