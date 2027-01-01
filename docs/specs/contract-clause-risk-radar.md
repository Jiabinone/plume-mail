# Spec: Contract & Terms Clause Risk Radar (`contract-clause-risk-radar-01`)

## 1. 背景与痛点
创始人、自由职业者、工程师、法务协作人及普通高频邮件用户每天都会在收件箱里收到 NDA、MSA、SaaS 服务条款更新通知、报价单、劳动/实习 Offer、租约及供应商协议（既可能是 HTML/纯文本正文，也可能是 PDF/TXT/MD 附件）。Plume Mail 现有能力已覆盖：
- `SecurityAudit`（钓鱼、SPF/DKIM/DMARC、Punycode 仿冒）
- `CredentialLeakRadar`（明文密钥与凭据巡检）
- `PdfPrivacyInspector`（PDF 元数据与隐藏批注脱敏）
- `RenewalRadar`（SaaS 续费金额与试用倒计时）

但仍缺少**零 Token、完全本地的合同与条款红线扫描工坊**——用户在点击「同意」或回复前，很难快速定位隐蔽的自动续期锁定期、单方调价权、无限责任赔偿、知识产权归属/竞业、强制仲裁/放弃集体诉讼、AI 训练与第三方数据共享、以及提前解约违约金等高风险条款，也无法一键生成可复制的谈判追问要点。

## 2. 产品目标与核心能力
1. **7 大风险维度 + 3 级严重度（`ContractClauseModels.swift`）**：
   - 分类：`autoRenewal`（自动续期与锁定期）、`priceEscalation`（单方调价与费用变更）、`liabilityIndemnity`（责任上限与无限赔偿）、`ipAndExclusivity`（知识产权归属、独家与竞业）、`arbitrationJurisdiction`（强制仲裁与管辖地）、`dataAndAiTraining`（第三方共享与 AI/ML 训练授权）、`terminationPenalty`（单方解约与违约金）。
   - 严重度：`critical`、`warning`、`notice`。
   - 结构化发现项 `ContractClauseFinding`：包含 `id`（确定性稳定键，便于已阅/确认持久化）、`category`、`severity`、`matchedExcerpt`、`contextSentence`、`lineNumber`、`titleKey`、`explanationKey`、`counterQuestionKey`。
   - 关键日期/通知窗口提取 `ContractDeadlineHint`：识别生效日期（`effective ...` / `自...生效`）、提前通知期（`30 days prior written notice` / `提前30日书面通知`）、续期窗口。
   - `ContractRiskReport`：含 0–100 风险分、A–F 评级（高风险项拉低评分）、推断文档类型（NDA / MSA / ToS / Offer / Vendor Agreement / Generic）、命中分布、截止期列表、来源标识（`.emailBody` 或 `.attachment(filename:)`）。
2. **零 Token 双语确定性扫描引擎（`ContractClauseEngine.swift`）**：
   - 自动剥离 HTML 标签、引用块（`>` 行）与常见邮件签名，避免历史往来重复误报。
   - 提供 `looksLikeContractDocument(subject:text:filename:)` 前置门控：普通寒暄/验证码/物流/会议邮件直接返回空报告，保持零噪音。
   - 支持中英双语正则/短语规则匹配，保留原文摘录与行号上下文，并能生成：
     - 可直接复制到回复草稿的**谈判追问要点清单**（`buildNegotiationReplyDraft`）
     - **Markdown 风险简报**（含 A–F 评级、关键期限、逐条摘录与建议追问）
     - **JSON 结构化报告**（`exportJSON`）
   - 内置 `--demo` 双语示例合同数据（一份含多类红线条款的 SaaS MSA 续约/条款更新样本，可通过 `PLUME_DEMO_CONTRACT=1` 或在 demo 模式下命中示例触发，确保视觉验收立即可见）。
3. **本地审阅状态持久化（`ContractClauseStore.swift`）**：
   - 持久化用户对每份邮件/附件已确认（Acknowledge）的 `finding.id` 集合与审阅备注（`UserDefaults` JSON 编码，支持注入自定义 `UserDefaults`）。
   - `--demo` 模式下严格内存隔离，绝不污染真实偏好设置。
4. **双入口原生 macOS Atelier UI**：
   - **阅读器轻量横幅（`ContractClauseBannerView.swift`）**：仅当 `looksLikeContractDocument` 命中且风险报告非空时，在 `MessageDetailView.swift` 卡片栈中渲染紧凑横幅（显示 A–F 评级胶囊、高/中风险计数、最急截止通知期与「审查条款」按钮），普通邮件零占位。
   - **附件中心入口（`AttachmentsHubView+Detail.swift`）**：针对 PDF/TXT/MD/RTF 等文档类附件，在详情操作区增加轻量「条款雷达」按钮；点击后优先使用 Apple 原生 `PDFKit` 或 UTF-8 读取本地已下载/缓存的附件文本进行扫描（零第三方依赖；无本地文本时提示或提供演示/正文切换）。
   - **审查工坊弹窗（`ContractClauseRadarSheetView.swift`，`820×600`）**：
     - 顶部评级 Hero（A–F 徽章、分数、文档类型胶囊、已确认进度）；
     - 关键期限条（生效日 / 提前通知窗 / 续期窗）；
     - 筛选栏（全部 / 高危 / 警告 / 提示 + 类别胶囊 + 搜索框 + 显示已确认开关）；
     - 可展开风险卡片（高亮原文摘录、通俗风险解释、一键「标记已审」、一键「复制追问话术」）；
     - 底栏（复制谈判回复要点、复制 Markdown 简报、导出 `.md` / `.json`）。
5. **100% EN / ZH-Hans 双语对齐（`ContractClauseL10n.swift`）**：独立本地化表，覆盖所有标题、类别、解释、建议追问、期限标签、按钮与无障碍文案。

## 3. 架构约束与非目标
- **严禁第三方 Swift 依赖包**；PDF 文本提取仅使用系统自带 `PDFKit`（`#if canImport(PDFKit)`）。
- 严格遵循文件行数红线（生产 ≤ 800 行，测试 ≤ 1,000 行）：`MessageDetailView.swift`（当前 666 行）与 `AttachmentsHubView+Detail.swift`（当前 661 行）仅各做 ~15 行最小挂载，全部逻辑与 UI 位于新建独立文件。
- **非目标**：不调用云端 LLM API（零数据外发）；不替代正式法律意见（UI 页脚注明本地启发式辅助审查提示）；不修改 Rust 后端或既有数据库 schema。

## 4. 验证方案
- 单元测试（`ContractClauseRadarTests.swift`）：覆盖全部 7 类中英条款检测、普通邮件零误报、HTML/引用块剥离、截止通知期提取、A–F 评级边界、确认状态持久化与 `--demo` 内存隔离、谈判回复/Markdown/JSON 导出、EN/ZH L10n 键与占位符 100% 对称。
- 视觉 QA：`--demo --view unified_inbox`（可附 `PLUME_DEMO_CONTRACT=1`）在 Light/Dark × EN/ZH 下核验横幅与 `ContractClauseRadarSheetView` 排版。
