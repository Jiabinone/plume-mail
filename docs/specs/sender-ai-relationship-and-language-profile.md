# Spec: Sender AI Relationship Brief & Per-Sender Language/Tone Profile Studio

## 1. 背景与用户痛点
`SenderDossierPopover`（点击发件人头像/姓名或 `--open-dossier` 打开）目前仅展示基于本地统计的往来次数、回复率、域名同事与私有备注，在高频跨国商务沟通场景下存在两大高价值缺口：
1. **缺少基于历史往来的 AI 关系洞察与承诺追踪**：面对客户、供应商或海外高管，用户希望点开发件人档案后一键看清「我们正在合作什么核心议题？对方上次承诺了什么？我还有哪些未闭环的待办？对方沟通习惯和文化礼仪偏好是什么？下一步怎么回复最得体？」。
2. **缺少发件人级专属跨语言与翻译语气记忆**：与日本客户沟通需要「日语敬语 + 自动译为中文」，与欧美架构师沟通需要「技术直译 + 精炼英文回复」，但目前系统仅有全局默认语言，缺乏按发件人维度持久化的阅读翻译偏好、翻译语气与回复语言/礼仪备忘（这也是此前 `ai-streaming-bilingual-translation-glossary-01` 留下的高价值延伸项）。

## 2. 核心架构设计

### 2.1 模型与发件人策略持久化（`PlumeProductivityKit`）
- **`SenderAiProfileModels.swift`**：
  - `SenderTranslationTonePreference`：`inherit`（跟随全局）、`natural`（自然流畅）、`businessFormal`（商务正式）、`conciseExecutive`（高管精炼）、`technicalLiteral`（技术直译）。
  - `SenderLanguageProfile`（`Codable, Sendable, Equatable`）：
    - `senderAddr: String`（归一化小写）
    - `preferredTranslationTarget: String?`（nil 表示跟随全局，否则如 `zh-Hans`/`en`/`ja`/`ko`/`fr`/`de`/`es`）
    - `preferredReplyLanguage: String?`（nil 表示自动匹配对方语言，否则指定回复语种）
    - `translationTone: SenderTranslationTonePreference`
    - `autoTranslateForeign: Bool`
    - `culturalEtiquetteNote: String`（可由 AI 建议一键采纳或人工编辑，如“日系客户，先致谢再陈述方案，避免生硬否决”）
    - `updatedAtTs: Int64`
    - 计算属性 `isCustomized: Bool`。
  - `SenderCommitmentOwner`：`.them`（对方承诺）/ `.me`（我方待办）。
  - `SenderCommitmentItem`（`Codable, Sendable, Identifiable, Equatable`）：`id`、`owner`、`text`、`dueHint: String?`。
  - `SenderAiRelationshipBrief`（`Codable, Sendable, Equatable`）：
    - `senderAddr: String`、`relationshipRole: String`、`executiveSummary: String`
    - `activeTopics: [String]`、`openCommitments: [SenderCommitmentItem]`
    - `communicationStyle: String`、`culturalEtiquetteTip: String`、`recommendedNextStep: String`
    - `detectedLanguage: String`、`suggestedReplyLanguage: String`、`suggestedTone: SenderTranslationTonePreference`
    - `analyzedMessageCount: Int`、`outputLanguage: String`、`generatedAtTs: Int64`、`latencyMs: Int`、`isDemoFallback: Bool`、`fromCache: Bool`。
- **`SenderLanguageProfileStore.swift`**：
  - `@MainActor @Observable public final class SenderLanguageProfileStore`（提供 `shared` 单例与可配置存储路径，避免污染真实用户目录，demo 隔离安全）。
  - 持久化存储于 `UserDefaults`（按 key 前缀隔离常规/Demo），提供 `profile(for:)`, `save(_:)`, `reset(for:)`, `allCustomizedProfiles()`。
- **`SenderAiRelationshipEngine.swift`**：
  - 汇总 `profile?.recentMessages` 与 `loadedMessages` 中该发件人的最新往来邮件（按时间倒序去重，最多 10 封：日期、主题、发件方向、摘要、VIP/星标状态），严格用 `<untrusted_sender_history>` 隔离防 Prompt Injection。
  - 构造严格 JSON Prompt，引导真实 AI（通过 `store.client.aiDraftReply(messageId: anchorMessageId, instruction: prompt, outputLanguage: effectiveLang)` → Rust `Responses API (/responses)`）提取关系角色、一句话核心摘要、活跃议题、双方未决承诺、沟通风格、文化礼仪建议、推荐回复语言与建议语气。
  - `parseRelationshipBrief(...)` 具备强容错 JSON 解析与回退提取。
  - SQLite 持久化缓存键：`sender_ai_brief:<normalizedAddr>:<outputLang>`（复用 `translation.cache_get` / `translation.cache_set`），二次打开 Dossier 秒级呈现。
  - 完整 `--demo` 高质量离线生成器：依据当前真实发件人姓名、域名、历史往来主题与 VIP 状态动态构造有说服力的关系简报、双方承诺与文化礼仪建议，而非千篇一律的死文本。
- **`SenderAiProfileL10n.swift`**：独立 EN / `zh-Hans` 双语字典，100% 键对称。

### 2.2 原生 SwiftUI 交互组件（`PlumeProductivityUI`）
- **`SenderAiBriefCardView.swift`**：
  - 紧凑精致的 Atelier 折叠/展开卡片（适配 `SenderDossierPopover` 360px 宽度，绝不出现横向溢出或按钮截断）：
  - 未生成态：展示「AI 关系与承诺简报」入口卡片 + 历史往来封数提示 + 一键「生成 AI 简报」主按钮（支持输出语言快速选择：自动/中文/英文/日文）。
  - 已生成态：展示关系角色胶囊、一句话洞察、活跃议题流式标签（`PlumeFlowLayout`）、双方未决承诺列表（用色彩徽标区分「对方承诺」与「我方待办」）、沟通风格与文化礼仪建议。
  - 高杠杆动作条：
    - **「采纳语言与礼仪策略」**：一键将 AI 识别出的建议回复语言、语气与文化礼仪提示写入该发件人的 `SenderLanguageProfileStore`；
    - **「按策略回复」**：基于最新往来邮件触发带该发件人语言/文化策略的回复撰写，或一键复制关系简报；
    - **「刷新」**与耗时/缓存/Demo 徽标。
- **`SenderLanguageStrategyCardView.swift`**：
  - 可折叠紧凑卡片，标题带「已定制」柔和胶囊徽标（当 `profile.isCustomized` 为真时高亮）；
  - 控件采用垂直标签 + 控件或自适应单行 Picker，完美适配 360px Popover：
    - 阅读翻译目标语（跟随全局 / 简中 / 英文 / 日文 / 韩文 / 法文 / 德文 / 西文）
    - 翻译与回复语气（跟随全局 / 自然流畅 / 商务正式 / 高管精炼 / 技术直译）
    - 默认回复语言（自动匹配对方 / 指定语种）
    - 自动翻译该发件人外文邮件开关
    - 文化礼仪与沟通备忘单行/双行输入框
    - 底部轻量动作：「立即按此策略翻译当前邮件」（若当前详情正是该发件人邮件，直接同步应用 `store.activeTranslationTone` / `store.requestTranslation`）与「重置默认」。
- **`SenderDossierPopover.swift`**（当前 489 行，增量挂载 ≤ 38 行 → ~527 行，远低于 800 行红线）：
  - 将 `popoverContent` 中 `SenderDossierIntelSectionView` 下方接入 `SenderAiBriefCardView` 与 `SenderLanguageStrategyCardView`；
  - 传入当前发件人的聚合历史邮件列表、`anchorMessageId`、`store` 与回调。

## 3. 安全与约束
- 不触碰任何 Rust 文件与已占用路径（与在途 `AskInboxConversation*` 完全正交）。
- 零第三方 Swift 依赖，所有文件 ≤ 800 行。
- 严格校验 `SenderDossierPopover` 360px 窄宽下的排版呼吸感，不挤压、不裁切文字。
