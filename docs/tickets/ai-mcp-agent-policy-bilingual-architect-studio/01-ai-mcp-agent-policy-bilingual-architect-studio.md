# Ticket: ai-mcp-agent-policy-bilingual-architect-studio-01

## Goal
在 `McpAgentSetupCardView.swift`（位于 `Settings -> AI`）中实现「MCP Agent 权限策略 AI 最小权限编译器与双语安全护栏工作室」，让用户通过自然语言编译出最安全的 `McpPermissionProfile`、一键收紧或应用配置，并导出含约束回译核验的 7 语种外部 Agent 安全护栏指令包与合规简报。

## Spec Reference
- `docs/specs/ai-mcp-agent-policy-bilingual-architect-studio.md`

## Owned Paths (Strict)
仅允许创建或修改以下文件，严禁触碰任何其他路径（尤其是 `ContactsGroupsSectionView*`、`ContactsDiscoverySectionView*`、`ContactGroupsAi*`、`ContactsDiscoveryAi*`、`SettingsView+AI.swift`、`PlumeModels`、`PlumeAppCore`）：
- `apple/Sources/PlumeProductivityKit/McpAgentAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/McpAgentAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/McpAgentAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/McpAgentSetupCardView.swift` (modify)
- `apple/Sources/PlumeProductivityUI/Views/McpAgentSetupCardView+AiArchitect.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/McpAgentAiDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/McpAgentAiStudioSheetView.swift` (new)

## Implementation Checklist
1. **领域模型 (`McpAgentAiModels.swift`)**
   - 仅 `import Foundation` 与 `import PlumeModels`（以及同模块 `PlumeProductivityKit` 中的 `McpClientTarget`、`McpPermissionProfile`、`McpConnectionTarget`），所有类型声明 `public` 且满足 `Sendable & Codable & Equatable`。
   - 定义 `McpAiRiskLevel`（`lowReadOnly`、`moderateTriage`、`elevatedSend`、`criticalTransport`）、`McpAiAuditCheck`、`McpAiFactCheck`（核验客户端目标、权限标志、字符上限与连接模式一致）、`McpAiIntentPreset`（`bilingualDailyBriefReadOnly`、`multilingualInboxTriage`、`executiveDraftAndSend`）、`McpAiExportLanguage`（`zhHans`/`en`/`ja`/`ko`/`de`/`fr`/`es`）、`McpAiGuardrailPlaybook`（含 `targetLanguage`、`systemPrompt`、`backTranslation`、`safetyRules`）、`McpAgentAiReport`。
2. **领域引擎 (`McpAgentAiEngine.swift`)**
   - 实现 FNV-1a 64-bit 6h 缓存键与 JSON 编解码（纳入 `client`、`profile`、`connection` 描述、意图文本、`localeCode`、`glossaryFingerprint`）。
   - 实现确定性本地审计与离线自然语言编译器 `auditAndCompileLocally(client:profile:connection:intentText:localeCode:isDemo:)`：
     - 识别“只读/汇总/翻译/检索/禁发”意图 → 推荐 `allowTriage: false, allowSend: false`；
     - 识别“分拣/归档/打标/草稿/不自动发送”意图 → 推荐 `allowTriage: true, allowSend: false`；
     - 识别明确“发送/回复/外发”意图 → 推荐 `allowTriage: true, allowSend: true` 并附加人工复核护栏警告；
     - 检测非本机明文 `http://` 远端连接并标红提醒改用 `https://` 或本地 Socket。
   - 实现 Responses API 提示词构造、容错 JSON 解析器、`applyFactGuard` 校验器、7 语种 Guardrail Playbook 生成器（附约束回译）与 Markdown 合规审计报告生成器，以及 EN/ZH `--demo` 完整样例。
3. **双语本地化 (`McpAgentAiL10n.swift`)**
   - 提供 100% EN / ZH-Hans 键对称的 `string(_:localeCode:)` 与 `format(_:localeCode:_:)`。
4. **Card 轻量挂载与异步编排 (`McpAgentSetupCardView.swift` + `McpAgentSetupCardView+AiArchitect.swift`)**
   - 在 `McpAgentSetupCardView.swift`（当前 259 行）保持精简（总行数 ≤ 360 行）：将需要被同模块 extension 访问的属性（如 `disclosure`、`connectionTarget`、`generatedConfigJSON`、`localeCode`）调整为 `internal`，在卡片头部/内容区增加不挤压标题的 `AI Policy Architect` 切换按钮、可折叠 `McpAgentAiDrawerView` 插槽与 `McpAgentAiStudioSheetView` sheet 绑定。
   - 在 `McpAgentSetupCardView+AiArchitect.swift` 实现 6h SQLite KV 缓存读写、实时调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（传入 `TranslationGlossaryStore.shared.rpcGlossaryParams`）、一键将 AI 推荐配置写入 `disclosure.profile`（附状态反馈提示）及 `--demo` 离线降级。
5. **UI 组件 (`McpAgentAiDrawerView.swift` + `McpAgentAiStudioSheetView.swift`)**
   - 严格沿用 Plume Atelier 设计语言（`PlumeMetrics`、`PlumeTypography`、`PlumeMotion`、`@Environment(\.plumePalette)`），确保头部徽章与按钮优雅排布不截断标题。
   - `McpAgentAiDrawerView`：展示风险等级胶囊、传输与权限审计摘要、Fact Guard 标记、快捷意图输入/一键收紧最小权限按钮与 `Open Policy Studio` 按钮。
   - `McpAgentAiStudioSheetView`（780×580）：提供 3 个清晰 Tab（自然语言权限编译与 Diff 应用、7 语种含约束回译的外部 Agent 护栏指令包、安全态势与 7 语种合规简报导出），均支持一键复制到剪贴板及反馈动效。

## Strict Mode Guardrails (极速零编译模式)
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、行数红线与实景 AI/UI 验收将在每 3 轮的验收轮集中执行）。
- 严格自查 Swift 6 并发与访问修饰符、显式 `import`、单文件 ≤ 800 行、EN/ZH 字典键 100% 对称、绝不出现真实 API Key 或假按钮 stub。
