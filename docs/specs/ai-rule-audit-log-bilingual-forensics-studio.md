# 规则执行日志 AI 双语法证官、误伤检测与安全收敛工作室（AI Rule Audit Log Bilingual Forensics & Safe-Tightening Studio）

## 1. Problem & Opportunity
`RuleExecutionLogView`（位于 `Settings -> Rules` 的规则命中审计日志区）展示了邮件规则的历史触发记录（`RuleExecutionLogEntry`）与命中统计（`RuleHitStat`）。虽然用户可以看到某条规则命中了哪些邮件，但在真实多语种高频收件箱中仍存在三大痛点：
1. **静默误伤难发现**：过宽的自动归档、标已读或删除规则经常误吞 VIP 发件人、财务发票、安全告警或跨语种重要邮件，用户很难从流水账里肉眼筛出高危误伤；
2. **外语命中原因不透明**：面对日语/德语/英文/中文混合主题与动作摘要，用户难以快速理解“为什么这条规则触发了？对邮件做了什么改动？”；
3. **从审计到修复断层**：即便发现某条规则过于宽泛或漏配了多语种关键词，用户仍需手动回到规则编辑器反复试错，缺少“一键安全收紧（添加排除条件 / 多语种关键词补齐）”的闭环。

本特性在 `RuleExecutionLogView` 内深度集成 **AI 规则执行日志双语法证官与安全收敛工作室**，直接基于真实日志与 `store.mailRules` 检测异常误伤、双语解释命中原因，并提供可一键落盘的规则安全收敛补丁。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 命中法证抽屉（`RuleAuditAiDrawerView`）
- **入口**：在 `RuleExecutionLogView` 顶部工具栏加入紧凑 Atelier AI 按钮（`AI Forensics` / `AI 命中法证`），点击展开可折叠抽屉。
- **核心能力**：
  - **本地确定性异常检测 + AI Responses API 双语深度诊断**：
    - `RuleAuditAiEngine.analyzeLocally(entries:hitStats:rules:vipAddresses:localeCode:isDemo:)` 先识别 4 类典型风险信号：
      1. `criticalMisroute`（高危误伤）：归档/删除/静音动作命中 VIP 发件人、账单/合同/验证码/安全告警主题；
      2. `noisyOvermatch`（过度宽泛）：单条规则短时间占比过高或高频触发无筛选条件的广撒网动作；
      3. `multilingualGap`（跨语种盲区）：规则条件仅含单一语种关键词，但命中日志呈现多语种发件环境；
      4. `deadOrShadowedRule`（零命中/僵尸规则）：启用中但日志零命中的规则提示。
    - 通过 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（绑定 `TranslationGlossaryStore.shared.rpcGlossaryParams`）经 Responses API 输出结构化双语法证结论与外语命中主题译文。
  - **事实守卫（Fact Guard）**：核验 AI 报告中的 `ruleId`、规则名称、引用命中次数严格匹配当前 `entries`、`hitStats` 与 `store.mailRules`，杜绝虚构规则或错误计数。
  - **一键联动筛选**：点击任意法证异常项即可直接在 `RuleExecutionLogView` 中将 `selectedRuleId` 过滤至对应规则，快速定位原始命中条目。

### 2.2 独立法证与一键安全收敛工作室（`RuleAuditAiStudioSheetView`，780×580）
- 由抽屉中的 `Open Forensics Studio` / `打开法证工作室` 按钮打开，包含 3 个标签页/区块：
  1. **异常命中与外语译文清单（Anomalies & Bilingual Trace）**：按严重度筛选（`All` / `Critical` / `Overmatch` / `Multilingual`），逐条呈现原始外语主题 + 术语锁译文、命中动作解释、为何判定存在风险。
  2. **AI 安全收敛补丁建议（Safe Rule Tightener）**：针对过宽或误伤规则，展示 **Before vs After** 建议调整（如禁用高危删除改为归档、补充发件人/主题精确条件、补充多语种等价关键词、调整优先级），并提供 **1-Click Apply Safe Refinement** 按钮直接通过 `store.saveMailRule(...)` 保存更新后的 `MailRule`（带结果 toast 与回显状态，绝非假按钮）。
  3. **7 语种规则治理报告导出（Bilingual Governance Report）**：支持将本次法证摘要、误伤清单与收敛建议翻译生成为 7 种语言（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`）的 Markdown 审计报告并一键复制。

### 2.3 缓存与 `--demo` 离线体验
- **6 小时 FNV-1a SQLite KV 缓存**：通过 `store.client.getTranslationCache` / `setTranslationCache` 缓存非 demo 法证结果，缓存键绑定日志摘要、规则签名、UI 语言与术语库指纹。
- **完整 `--demo` 演示数据**：在 `--demo` 或空日志离线状态下提供多语种（EN/JA/ZH）真实感法证样本（含 VIP 发票误归档、高频通讯录噪点规则、一键收敛补丁预览），确保 `--open-settings rules` 验收体验惊艳。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumeTriageKit`，仅依赖 `PlumeModels`）**：
  - `RuleAuditAiModels.swift`：`RuleAuditAiSeverity`、`RuleAuditAiFinding`、`RuleAuditAiPatchProposal`、`RuleAuditAiFactCheck`、`RuleAuditAiReport` 等 `Sendable & Codable` 模型。
  - `RuleAuditAiEngine.swift`：FNV-1a 6h SQLite 缓存编解码、本地确定性误伤/噪点/多语种分析器、Responses API 提示词与容错 JSON 解析器、Fact Guard 校验器、`applyProposal(_:to:)` 纯函数规则收敛器、7 语种 Markdown 导出与 `--demo` 演示数据引擎。
  - `RuleAuditAiL10n.swift`：100% 键对称 EN & ZH-Hans 字符串表。
- **UI 层（`PlumeTriageUI`）**：
  - `RuleExecutionLogView.swift`（当前 590 行）：极简挂钩（≤ 45 行：新增 AI 状态、headerAccessory 触发按钮、抽屉插槽与 Studio sheet 绑定），严格控制在 ≤ 650 行。
  - `RuleExecutionLogView+AiForensics.swift`：承载 live Responses API 调用、6h 缓存、一键 `store.saveMailRule` 安全收敛落盘及规则过滤联动。
  - `RuleAuditAiDrawerView.swift`：紧凑 Plume Atelier 法证抽屉。
  - `RuleAuditAiStudioSheetView.swift`：780×580 法证详情、Before/After 一键规则安全收敛与 7 语种治理报告弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `RulesAuditorAndSimulatorView.swift`、`SettingsView+Rules.swift`、`PlumeModels`、`PlumeAppCore` 或 Rust crate。
- 严禁引入第三方 Swift 包；严禁写入真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票不写单元测试、不执行编译或测试命令。
