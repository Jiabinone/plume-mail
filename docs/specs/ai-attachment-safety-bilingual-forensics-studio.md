# Attachment Safety AI Bilingual Forensics & Cross-Language Sender Verification Studio

## 1. 背景与痛点
Plume Mail 附件中心（`AttachmentsHubDetailView`）已通过离线 `AttachmentSafetyAnalyzer` 与 `AttachmentSafetyBannerView` 检测高危扩展名、双重扩展名伪装、RTLO 字符欺骗、宏文档与 MIME 不匹配，但当前仅停留在静态规则提示层面，存在三大痛点：
1. **缺少上下文威胁鉴证**：用户看到警告后，仍需自行判断「这是合作方误发的老旧宏表格（误报），还是伪装成发票/合同的钓鱼载荷」，缺乏结合发件人域名、邮件主题、附件内容片段与离线指标的 AI 深度研判。
2. **macOS 安全处置指引缺失**：普通用户不了解在 macOS 上应当如何安全核验（QuickLook 沙盒预览、检查 Gatekeeper 隔离属性、禁用 Office 宏、要求重发纯 PDF 或提交 IT SecOps）。
3. **跨语种核验与升级成本高**：当可疑附件来自海外发件人时，用户既想用对方母语礼貌发信请求二次确认或重发安全格式（不冒犯真实客户），又可能需要把中文/英文取证要点一键升级给公司 IT 安全团队。

## 2. 产品目标与核心能力
在 `AttachmentsHubDetailView` 的 `AttachmentSafetyBannerView` 旁集成 **AI 附件安全法证官与跨语言发件人核验工作室（AI Attachment Safety Forensics & Cross-Language Verification Studio）**：
1. **AI 上下文威胁鉴证引擎（`AttachmentSafetyAiEngine`）**：
   - 聚合 `AttachmentSafetyReport`（风险等级、命中规则、清洗前后文件名、MIME 类型）、`IndexedAttachmentItem`（大小、发件人姓名与邮箱、邮件主题、时间）及已索引的本地提取文本片段（如有），调用 `client.aiCompleteText`（Responses API，`scenario: "security"`，`responseFormat: "json"`）。
   - 输出结构化双语法证报告 `AttachmentSafetyAiReport`：
     - 综合研判结论（`verifiedClean` / `likelyFalsePositive` / `verifyOutOfBand` / `likelyMaliciousLure`）与置信度；
     - 面向非安全专家的通俗双语攻击向量拆解（`plainLanguageSummary`、`attackVectorBreakdown`）；
     - 针对 macOS 的可执行安全处置清单（`safeHandlingChecklist`：每条含动作标题、原因与推荐级别）；
     - 跨语言发件人核验草稿（自动检测或允许切换目标语 `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`）：包含主题、礼貌核验正文与 **母语回译核验**；
     - IT 安全 / SOC 升级简报草稿（结构化包含文件名、MIME、大小、发件人、邮件主题与命中的安全告警指标）及 Markdown 全量取证报告。
2. **内联法证抽屉 + 深度工作室弹窗**：
   - 在 `AttachmentsHubDetailView` 的安全横幅下方挂载紧凑的 `AttachmentSafetyAiDrawerView`：
     - 对高风险/警告附件突出高亮「AI 安全鉴证与核验」行动按钮；对安全附件也提供轻量「AI 供应链合规复核」入口，杜绝死板隐藏；
     - 分析完成后就地展示研判徽章、核心结论、Top 2 安全处置建议，以及「打开双语法证与核验工作室」按钮。
   - `AttachmentSafetyAiStudioSheetView`（`720x580`）提供 3 个清晰区块/标签：
     - **威胁鉴证与处置清单**：研判等级横幅、离线规则 + AI 上下文证据映射、可勾选 macOS 安全处置清单；
     - **发件人跨语言核验**：目标语切换器、礼貌/正式语气切换、双栏目标语回复与母语回译核验、一键「在写信窗口打开回复」或「复制回复」；
     - **IT 安全升级简报**：一键复制 Markdown 法证报告或在写信窗口打开 IT 升级草稿。
3. **完整 `--demo` 支持**：
   - 在 `--demo` 模式下未配置 AI 时，引擎根据附件本身的安全报告（高风险/警告/安全）自动产出高度逼真的双语法证结论、攻击向量拆解、macOS 处置清单与多语种核验回译草稿。

## 3. 架构与红线约束
- 严格遵循 `AttachmentsHubDetailView` 既有文件行数预算（当前 `AttachmentsHubView+Detail.swift` 为 732 行）：将安全法证状态、触发逻辑与弹窗挂载放到新建扩展 `apple/Sources/PlumeApp/Views/AttachmentsHubView+SafetyAi.swift` 中，`AttachmentsHubView+Detail.swift` 仅增加 ≤ 14 行钩子（总计 ≤ 746 行）。
- 零第三方 Swift 依赖，EN / ZH-Hans 全量键对称，严格遵守 Swift 6 `package`/`public` 访问控制。
