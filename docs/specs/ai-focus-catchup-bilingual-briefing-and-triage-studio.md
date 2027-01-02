# AI Focus Catch-Up Bilingual Briefing, Smart Release Triage & Return-to-Desk Reply Studio

## 1. 背景与用户痛点
Plume Mail 的专注模式与勿扰时段（Focus Mode / Quiet Hours）会在用户深度工作期间暂存新到达的通知，并在 `FocusModePopoverView` 内的 `FocusHeldTriageSectionView` 展示待处理列表（已具备基础 Priority/Regular 分层及 Mark Read / Archive / Snooze 1h 操作）。但在跨语言、高节奏办公场景下仍存在明显断层：
1. **复工信息过载**：结束 1–2 小时专注后，暂存区堆积 6–20 封来自英/中/日/德多语种发件人的邮件，仅看原始单行标题很难瞬间判断“哪封真紧急、哪封可批量归档”。
2. **缺乏多语种一键扫读**：外文主题和摘要未翻译，用户不得不逐封点开才能确认是否需要立刻打断当前节奏。
3. **缺少分拣计划与快速报平安回复**：用户需要能一键按 AI 建议批量释放（标记已读/归档低优/推迟 1h），并对高优 VIP 或紧急邮件快速发出一封符合对方语种与礼仪的“刚结束专注、已收到并预计 X 点前回复”确认信。

## 2. 产品目标与核心能力
在 `PlumeTriageKit` + `PlumeTriageUI` 内完全正交地增强 `FocusHeldTriageSectionView`（零触碰 `SieveStudioSheetView` 及其他 Triage 文件）：

### 2.1 内联 AI 复工简报条（Inline AI Focus Catch-Up Strip — `FocusCatchUpAiDrawerView`）
- 嵌入在 `FocusHeldTriageSectionView` 的过滤条与列表之间（仅当暂存队列非空时展示，可一键展开/折叠）：
  - **一键生成 AI 双语复工简报**：汇总全部暂存通知（结合 `knownMessages` 的标题/摘要/发件人/VIP/NeedsReply/Starred 信号与 `TranslationGlossaryStore.shared` 术语词库），通过 Responses API 生成：
    - 1–2 句高管级复工总览（Headline + Executive Summary，支持目标语切换 `TranslationTargetLanguage`）；
    - 三桶统计胶囊：**Interrupt Now（立刻处理）** / **Reply Later（稍后回复）** / **Safe Archive（可安全归档）**；
    - 对外文暂存邮件在列表中/简报中提供双语标题/要点直译（Bilingual Gloss），扫一眼即懂；
    - 一键 **Open AI Catch-Up Studio（打开智能复工台）** 按钮，展开完整工作台 Sheet。

### 2.2 全屏 AI 专注复工分拣与跨语言回复工作室（`FocusCatchUpAiTriageSheetView`, 840×600）
- **左侧/主区：AI 智能分拣建议计划（Smart Release Plan）**：
  - 将每封暂存邮件归类到 `.interruptNow` / `.replyLater` / `.safeArchive` 三个桶，附带紧急度分数（0–100）、一句话原因（Rationale）、双语主题译文（外文邮件自动带双语对照）与推荐动作（`openNow` / `markRead` / `archive` / `snooze1h`）；
  - 每行带勾选开关与单行动作覆盖，顶部提供 **Execute Checked Plan（一键执行已选释放计划）**，直接复用现有 `store` 批量操作（`markRead` / `archive` / `snooze`）并同步从 `controller.removeHeldNotifications(ids:)` 清理，支持执行进度与结果 Toast（零假按钮）。
- **右侧/抽屉区：跨语言“刚结束专注”确认回复器（Return-to-Desk Bilingual Quick Reply）**：
  - 选中任意高优/待回复暂存邮件，选择场景意图：
    - **Acknowledge & ETA（已收到并给出回复时间）**
    - **Quick Escalation / Handoff（简短确认并同步进展）**
    - **Polite Defer（礼貌告知稍后详复）**
  - 自动检测对方邮件语种作为默认目标语（支持 7 语种手动切换与 `Concise` / `Warm` / `Formal` 语气切换）；
  - 生成目标语主题与正文 + 面向当前 UI 语言的 **Back-Translation（回译核验）** + **Fact Guard（事实保真核验：金额/日期/截止时间/单号/人名）**；
  - 一键 **Open in Compose（带入撰写窗口）**（调用 `store.prepareReply` 或 `store.prepareNewCompose()` 预填收件人、主题与正文并 `openWindow(id: "compose")`）或 **Copy Draft**。

## 3. 缓存、离线与降级策略
- **SQLite KV 缓存**：按暂存项 ID/时间戳指纹 + 目标语 + 术语库指纹计算 FNV-1a 64-bit 键 `focus_catchup:<hex>:<lang>`，缓存 1 小时（避免频繁开关 Focus Popover 重复计费），提供 Force Refresh 按钮。
- **`--demo` 离线完整体验**：`FocusHeldTriageSectionView` 已具备 `seedDemoHeldIfNeeded`，在此基础上为 demo 暂存项提供丰富的中/英/日混合跨语言复工简报、分拣建议与复工回复演示数据，离线零报错。
- **AI 未启用降级**：非 demo 且 `!store.settings.ai.enabled` 时，自动计算本地确定性启发式分拣方案（基于 VIP / NeedsReply / Starred / 紧急关键词），并展示直达 AI 设置的快捷按钮（`store.selectedSettingsTab = .ai; openSettings()`）。

## 4. 架构边界
- `PlumeTriageKit`：`FocusCatchUpAiModels.swift`、`FocusCatchUpAiEngine.swift`、`FocusCatchUpAiL10n.swift`。
- `PlumeTriageUI`：`FocusHeldTriageSectionView.swift`（当前 578 行，仅增加极简触发与挂载，预计 ~625 行 ≤ 800）、`FocusHeldTriageSectionView+AiBriefing.swift`、`FocusCatchUpAiDrawerView.swift`、`FocusCatchUpAiTriageSheetView.swift`。
