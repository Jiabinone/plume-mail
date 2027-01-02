# MCP Agent 权限策略 AI 最小权限编译器与双语安全护栏工作室（AI MCP Agent Least-Privilege Policy Architect & Bilingual Guardrail Studio）

## 1. Problem & Opportunity
`McpAgentSetupCardView`（位于 `Settings -> AI` 面板中）让用户通过选择外部客户端（`Claude Desktop`、`Cursor`、`Generic MCP`）并勾选 `allowTriage` / `allowSend` 来生成零明文凭据的 MCP JSON 配置。但在真实 AI Agent 接入场景下，用户面临三大核心痛点：
1. **权限过度授予风险**：用户往往不清楚具体场景究竟需要只读、`--allow-triage` 还是高风险的 `--allow-send`，以及 `maxBodyChars` 应设多少才能防止外部 Agent 上下文溢出或误发邮件；
2. **缺少自然语言到最小权限配置的一键编译**：用户只想用中文或英文说出目标（如“每天早上汇总日本客户未读邮件、翻译德语账单并只打草稿，严禁自动发信或删信”），希望系统自动推导出最安全的 `McpPermissionProfile` 与远程 TLS/本地 Socket 风险提示；
3. **跨语种外部 Agent 行为护栏缺失**：即便生成了 `mcp.json`，用户还需要为外部 Agent（Claude Desktop / Cursor / `AGENTS.md`）编写清晰的安全护栏与多语种术语翻译约束指令，并核验双语指令没有歧义。

本特性在 `McpAgentSetupCardView` 中无缝集成 **AI MCP 最小权限策略师抽屉（Drawer）+ 独立双语安全护栏与 Playbook 工作室（Modal Studio）**，实现“自然语言意图编译最小权限配置 → 一键安全收紧/应用 → 实时安全态势审计 → 7 语种含约束回译核验的 Agent Guardrail 指令包与安全签核报告导出”。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 权限架构与安全审计抽屉（`McpAgentAiDrawerView`）
- **入口与布局安全**：在 `McpAgentSetupCardView` 头部/配置区挂载紧凑 Plume Atelier 风格 `AI Policy Architect` / `AI 权限架构师` 触发按钮与可折叠抽屉（保持与现有 `Zero Credentials` 绿色安全徽章和谐共存，不溢出或截断卡片标题）。
- **实时权限与传输安全态势评估**：
  - 确定性本地审计器 `McpAgentAiEngine.auditLocally(client:profile:connection:localeCode:isDemo:)` 实时评估：
    - 权限等级（`readOnlySafe`、`triageSupervised`、`sendElevatedRisk`）；
    - 传输安全（本地 Unix Socket 最安全；远端 `https://` 正常；远端明文 `http://`（非 localhost）高危告警）；
    - `maxBodyChars` 窗口合理性与外部 Agent 提示词注入防护建议。
  - 结合 Responses API（`store.client.aiTranslateText` + `TranslationGlossaryStore.shared.rpcGlossaryParams`）将用户输入的自然语言工作流意图（支持中/英/日/德等多语种）编译为结构化最小权限建议：
    - 推荐的 `McpPermissionProfile`（`allowTriage`、`allowSend`、`maxBodyChars`）；
    - 权限变更对比（Current vs Recommended）与逐项原因说明；
    - **一键应用最小权限配置（Apply Recommended Profile）**：直接更新 `disclosure.profile`，即时刷新卡片内的 `generatedConfigJSON`！
- **Fact Guard 配置事实守卫**：严格核验 AI 输出引用的 `clientTarget`（`claude` / `cursor` / `generic`）、布尔权限标志（`allowTriage` / `allowSend`）、`maxBodyChars` 范围与连接模式（`localSocket` / `remoteHttp`）和当前真实状态 100% 一致，绝不虚构不存在的 CLI 参数。

### 2.2 独立深度策略与双语 Agent 护栏工作室（`McpAgentAiStudioSheetView`，780×580）
- 由抽屉中的 `Open Policy Studio` / `打开策略工作室` 按钮唤起。
- **三大功能 Tab**：
  1. **自然语言权限编译器（NL Intent → Least-Privilege Compiler）**：提供快捷场景模板胶囊（如“仅双语早报与翻译只读”、“多语种分拣打标（禁发信）”、“高管助理草稿与审慎外发”）与自然语言输入框，编译出推荐权限 Diff、风险得分与一键 `Apply to MCP Config` 按钮。
  2. **7 语种外部 Agent 系统指令与护栏包（Bilingual Guardrail Playbook）**：针对当前选中的 `McpClientTarget` 与权限档位，自动生成可直接粘贴进 Claude Desktop Project Instructions / Cursor Rules / `AGENTS.md` 的安全护栏提示词（涵盖禁止未确认发信、强制保留专有名词术语、隐私脱敏、跨语种双语回报规范），支持 7 种语言（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`）并附带 **约束回译核验（Back-Translation Constraint Check）** 与一键复制。
  3. **零凭据安全审计与团队合规简报（Security Posture & Sign-Off Brief）**：展示权限/传输/注入防护三维度检查表与 7 语种 Markdown 合规审计报告导出（可与 `generatedConfigJSON` 一起复制归档）。

### 2.3 缓存、术语与 `--demo` 离线体验
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖客户端类型、权限 profile、连接模式、意图文本、UI 语言与术语表指纹，demo 模式跳过持久化写入。
- **无痛 `--demo` 离线演示**：在 `store.isDemoMode` 或无远端 AI 配置时，自动提供逼真的 EN / ZH-Hans 最小权限编译样例（检测过度开启 `allowSend` 并建议收紧至 Triage-Only + 8000 字符上限）、含回译核验的 Agent Guardrail 指令包与合规简报，保证 `--open-settings ai` 开箱即用。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumeProductivityKit`，仅依赖 `PlumeModels`）**：
  - `McpAgentAiModels.swift`：`McpAiRiskLevel`、`McpAiAuditCheck`、`McpAiFactCheck`、`McpAiIntentPreset`、`McpAiExportLanguage`、`McpAiGuardrailPlaybook`、`McpAgentAiReport` 等 `Sendable & Codable` 模型。
  - `McpAgentAiEngine.swift`：FNV-1a 64-bit 6h 缓存键与编解码、确定性本地安全审计器与自然语言意图本地编译器（离线也能准确推断 `allowTriage`/`allowSend`/`maxBodyChars`）、Responses API 提示词构造与容错 JSON 解析器、Fact Guard 校验器、7 语种 Guardrail Playbook 与合规简报生成器及 `--demo` 样例工厂。
  - `McpAgentAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumeProductivityUI`）**：
  - `McpAgentSetupCardView.swift`（当前 259 行）：仅做极简挂载（新增 AI 策略状态、头部触发按钮、抽屉插槽与 Studio sheet 绑定），总行数严格 ≤ 360 行。
  - `McpAgentSetupCardView+AiArchitect.swift`：承载 AI 实时编译与指令生成（`store.client.aiTranslateText` + `TranslationGlossaryStore.shared.rpcGlossaryParams`）、6h SQLite KV 缓存读写、一键应用 `disclosure.profile` 与 `--demo` 降级。
  - `McpAgentAiDrawerView.swift`：Plume Atelier 可折叠策略与安全审计抽屉。
  - `McpAgentAiStudioSheetView.swift`：780×580 独立自然语言编译、7 语种含回译核验护栏指令包与合规审计报告弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `ContactsGroupsSectionView*`、`ContactsDiscoverySectionView*`、`ContactGroupsAi*`、`ContactsDiscoveryAi*`、`SettingsView+AI.swift`、`PlumeModels`、`PlumeAppCore` 或任何 Rust crate。
- 严禁引入任何第三方 Swift 依赖包；严禁写入真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量可编译生产代码实现，不编写单元测试、不运行编译或测试/行数检查脚本。
