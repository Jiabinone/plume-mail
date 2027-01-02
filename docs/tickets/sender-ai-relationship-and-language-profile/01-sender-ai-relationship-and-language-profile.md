# Ticket: sender-ai-relationship-and-language-profile-01

## 目标
将 Plume Mail 的发件人档案弹窗（`SenderDossierPopover`，可通过 `--view unified_inbox --open-dossier` 直接打开）升级为「AI 关系洞察 + 专属跨语言策略」工作台：一键通过真实 `Responses API (/responses)` 分析与该发件人的历史往来邮件（提炼合作议题、双方未决承诺、文化礼仪与下一步回应建议），并持久化该发件人专属的翻译目标语、语气风格、回复语言与文化礼仪备忘。

## 严格边界（Owned Paths）
只允许新建或修改以下 7 个文件，严禁修改其他文件：
- 新建 `apple/Sources/PlumeProductivityKit/SenderAiProfileModels.swift`
- 新建 `apple/Sources/PlumeProductivityKit/SenderLanguageProfileStore.swift`
- 新建 `apple/Sources/PlumeProductivityKit/SenderAiRelationshipEngine.swift`
- 新建 `apple/Sources/PlumeProductivityKit/SenderAiProfileL10n.swift`
- 新建 `apple/Sources/PlumeProductivityUI/Views/SenderAiBriefCardView.swift`
- 新建 `apple/Sources/PlumeProductivityUI/Views/SenderLanguageStrategyCardView.swift`
- 修改 `apple/Sources/PlumeProductivityUI/Views/SenderDossierPopover.swift`（当前 489 行，修改后严控 ≤ 560 行）

## 实施清单
1. **构建 `PlumeProductivityKit` 模型、持久化与双语 L10n**
   - `SenderAiProfileModels.swift`：定义 `public` 的 `SenderTranslationTonePreference`、`SenderLanguageProfile`、`SenderCommitmentOwner`、`SenderCommitmentItem`、`SenderAiRelationshipBrief`。
   - `SenderLanguageProfileStore.swift`：实现 `@MainActor @Observable public final class SenderLanguageProfileStore`（提供 `shared` 单例与 Demo/常规隔离键），支持 `profile(for:)`, `save(_:)`, `reset(for:)`, `hasCustomProfile(for:)`。
   - `SenderAiProfileL10n.swift`：实现完整对称的 `en` / `zh-Hans` 双语字符串表（严禁漏键）。
2. **构建 `SenderAiRelationshipEngine.swift`**
   - 收集并去重该发件人的历史往来邮件（最多 10 封，含日期、主题、收发方向、摘要），用 `<untrusted_sender_history>` 包裹构建防注入 Prompt。
   - 实现 `parseRelationshipBrief(...)` 容错 JSON 解析器（自动剥离 code fence、提取对象、安全兜底字段）。
   - 实现 SQLite 缓存键 `sender_ai_brief:<normalizedAddr>:<outputLang>`（对接 `store.client.getTranslationCache` / `setTranslationCache`）。
   - 实现高质量 `--demo` 离线生成器：基于当前发件人姓名、地址域名、历史往来主题动态生成关系角色、议题、双方承诺与文化礼仪提示，支持 `en` 与 `zh-Hans` 切换。
3. **构建 `SenderAiBriefCardView.swift`（`PlumeProductivityUI`）**
   - 严格适配 `SenderDossierPopover` 的 360px 宽度，采用清晰的卡片层次与 `PlumeFlowLayout` 自动换行，避免按钮/标签横向挤压。
   - 进入弹窗时自动静默尝试读取 SQLite 缓存（若有缓存即秒开显示）。
   - 点击「生成 AI 简报」时：若 `store.settings.ai.enabled == true`，调用 `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: effectiveLang)` 走真实 AI 端到端并写入缓存；若未开启 AI 且处于 `--demo`，运行演示引擎并展示 `Demo` 徽标；否则显示清晰提示与一键打开 AI 设置按钮。
   - 提供「一键采纳为发件人语言策略」按钮（写入 `SenderLanguageProfileStore`）与「复制简报 Markdown」按钮。
4. **构建 `SenderLanguageStrategyCardView.swift`（`PlumeProductivityUI`）**
   - 可折叠卡片，带「已定制」高亮徽标。
   - 支持配置阅读翻译目标语、翻译/回复语气、默认回复语言、自动翻译该发件人外文邮件开关、文化礼仪备忘，并实时持久化到 `SenderLanguageProfileStore.shared`。
   - 提供「按此策略翻译当前邮件」快捷动作（若当前已选邮件来自该发件人，联动更新 `store.activeTranslationTone` 并在配置了目标语时立即触发 `store.requestTranslation(for:target:engine:)`，同时对 `TranslationTone` 做安全映射）与「恢复默认」按钮。
5. **接入 `SenderDossierPopover.swift`**
   - 在 `SenderDossierIntelSectionView` 下方挂载 `SenderAiBriefCardView` 与 `SenderLanguageStrategyCardView`，传入去重后的往来邮件列表与锚点消息 ID（优先使用当前选中详情或该发件人最近一封邮件 ID）。
   - 保证 `SenderDossierPopover.swift` 总行数 ≤ 560 行。

## 验收与快速验证（高速开发模式）
- **不要编写单元测试，也不要运行 `cargo test` 或 `swift test`**。
- 必须执行并通过以下两项快速检查：
  1. `bash scripts/check-file-lines.sh`（全部文件 ≤ 800 行）
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`（零错误、零 Swift 6 并发告警）
- 核对 `SenderAiProfileL10n.swift` 中 `en` 与 `zh-Hans` 词典键 100% 一致。
- 严禁写入任何真实 API Key 或假按钮/空回调。
