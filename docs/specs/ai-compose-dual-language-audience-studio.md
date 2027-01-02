# Compose Multi-Recipient Dual-Language & Split-Audience AI Studio

## 1. 背景与痛点
跨国办公与外贸/研发协作中，写信人经常面对两类高频痛点：
1. **同封邮件包含多语种收件人**：例如 `To: tanaka@tokyo-corp.jp, sarah@acme.com`，`Cc: li.wei@shanghai-hq.cn`，写信人不得不在外部翻译工具里反复粘贴，手动拼接上下双语正文与双语主题，极易出现中/英/日敬语错位、排版割裂或数字/金额/截止日/URL 在某个语种版本里写漏写错。
2. **正式双语公告与独立语种副本并存需求**：同一核心信息有时需要合成「一封清晰分区的双语对照邮件（如 English + 中文 或 日本語 + English）」，有时又需要一键拆分复制出「各自地道礼仪与敬语的独立语种版本」分别发送。

现有写信 AI 能力（单目标语回译核验、CSV 群发、主题优化、润色 Diff、要点成稿）均未覆盖**多收件人混语种自动探测 + 双语上下对照邮件排版合成 + 跨语种数字/日期/链接事实一致守卫**闭环。

## 2. 产品目标与核心能力
在写信窗口底部工具栏（`ComposeWindowView+Toolbar.swift` 的 `secondaryActionButtons`）新增 **Dual-Language Audience Studio（多语种受众双语合成工作室）**：
1. **确定性多收件人语种探测引擎（`ComposeDualLanguageAudienceEngine`）**：
   - 解析 `store.composeState.to`、`cc`、`bcc` 的收件人姓名与邮箱域名（ccTLD 如 `.jp` / `.de` / `.fr` / `.kr` / `.cn` / `.tw` / `.es` 与姓名 Unicode 脚本特征，如汉字、假名、谚文、拉丁字母），识别出每位收件人的建议沟通语种与置信度，自动判定当前是否处于「混语种受众（Mixed-Language Audience）」状态。
   - 若草稿尚未填写收件人或处于 `--demo` 演示态，提供一键载入真实感跨国场景预设（如「中/英/日亚太发布通知」「德/英客户合同更新」）。
2. **双语布局合成与敬语礼仪控制**：
   - 支持配置 **主语种（Primary Language）** + **副语种（Secondary Language）**（以及可选第三语种，覆盖 `TranslationTargetLanguage` 常用语种）。
   - 支持 3 种专业邮件版式：
     - `stackedBilingual`：上下双语完整版（带清晰语种锚点标题与视觉分隔线，如 `— English —` / `— 中文 —`，自动适配纯文本或 Markdown 模式）；
     - `executiveSummaryDual`：顶部双语摘要 + 完整双语正文；
     - `splitPerAudience`：面向各语种受众独立生成带本地敬语称呼（如日语丁寧語 `田中様`、德语 `Sehr geehrte(r)`、英文高管简洁体、中文商务得体称呼）的独立可复制版本。
   - 自动注入 `TranslationGlossaryStore.shared.enabledEntries.compactMap { $0.toRpcParam() }` 锁定专业术语与专有名词。
3. **真实 Responses API 调用 + 跨语种事实一致性守卫（Cross-Language Fact-Parity Guard）**：
   - 调用 `store.client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary:...)` 返回严格结构化 JSON（含 `dualSubject`、每个语种的 `languageCode`、`salutation`、`body`、`etiquetteNote`、`culturalChecks`）。
   - 本地确定性 `FactParityAudit` 自动提取源草稿与各生成语种正文中的关键数字、金额/币种、日期/时间、百分比与 URL，逐项比对是否缺失或漂移，并在 Studio 顶部直观呈现「事实一致通过 / 发现偏差」徽章与明细。
   - `--demo` 模式下当未启用在线 AI 时，提供高质量确定性双语演示合成结果与事实核验明细，确保零配置亦可完整体验交互闭环。
4. **一键回填写信窗口**：
   - 支持「插入/替换双语正文」（可勾选是否同时应用双语主题 `dualSubject`）并触发 `onDraftMutated()` 标记草稿变更与自动保存；
   - 支持单语种版本一键复制或单独替换正文，方便拆信分送。

## 3. UI 入口与视觉规范
- **触发按钮（`ComposeDualLanguageAudienceButtonView`）**：挂载于 `ComposeWindowView+Toolbar.swift` 的 `secondaryActionButtons` 中，采用 Plume Atelier 风格紧凑胶囊按钮（支持 `compact` 模式），当检测到 2 种及以上受众语种时显示细腻的主题色计数角标（如 `2 语` / `2 Lang`）。
- **工作室弹窗（`ComposeDualLanguageAudienceStudioSheetView`）**：宽敞 `760x560` Sheet：
  - 顶部状态栏：受众语种探测胶囊芯片列表 + 事实一致性守卫徽章；
  - 控制区：主/副/第三语种选择器、版式切换分段器、礼仪语气选择器、保留术语词库开关与「AI 生成双语合成」主按钮；
  - 结果区：Tab 切换「合并双语预览（Combined Email Preview）」「按语种分栏核验（Per-Language Cards & Etiquette Notes）」「事实一致性审计（Fact-Parity Check）」；
  - 底部动作栏：勾选应用双语主题、复制合并全文、一键应用到草稿按钮。
- 全量 EN / ZH-Hans 双语对称文案（`ComposeDualLanguageAudienceL10n`），深浅色及高对比度下视觉清晰，零第三方依赖。

## 4. 非目标与约束
- 不触碰 `ComposeWindowView+EditorAndActions.swift`、`PlumeModels` 或 Rust 后端；
- `PlumeComposeKit` 仅依赖 `Foundation` 与 `PlumeModels`，严禁引入跨 Kit 依赖；
- 所有新增与修改文件严格控制在 ≤ 800 行。
