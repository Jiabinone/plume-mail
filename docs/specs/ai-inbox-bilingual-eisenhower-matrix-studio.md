# Inbox AI Bilingual Eisenhower Priority & Effort Matrix Studio

## 1. 背景与痛点
面对早间或出差归来几十封混杂中/英/日/德语的未读收件箱，用户最消耗心智的并不是“按主题分类”（已有 Topic Clusters）或“读一份长摘要”（已有 Daily Briefing），而是**决策分拣（Decision Triage）**：
- 哪 2–3 封是**既紧急又重要（Q1 Do Now）**、不立刻回就会耽误签约/上线/付款的？
- 哪几封**重要但不紧急（Q2 Schedule）**，应该一键延后到明早或专注时段处理？
- 哪几封**紧急但低复杂度（Q3 2-Min Blitz / Delegate）**，花 2 分钟发一封双语确认或委派即可清零？
- 哪几封**低优先噪音（Q4 Sweep）**，看一眼双语理由就能整象限一键批量归档？

## 2. 产品目标与核心能力

### 2.1 四象限双语决策引擎 (`InboxEisenhowerMatrixEngine.swift`)
- **零成本即时初排（Deterministic Instant Matrix）**：打开工作室瞬间基于 VIP/星标、截止日/催办信号、未读状态、外语检测、正文长度与发件人类型，先将当前可见/未读收件箱（最多前 24 封）秒级分入 4 大象限：
  - `doNow`（Q1 紧急且重要 · 立即行动）
  - `schedule`（Q2 重要不紧急 · 排期深处）
  - `quickDelegate`（Q3 紧急低耗时 · 2 分钟速回/委派）
  - `lowPrioritySweep`（Q4 低优先 · 批量归档清零）
- **AI 跨语种深度重排与自定义目标聚焦（`ai.complete_text` / Responses API）**：
  - 支持输入用户**今日个人焦点目标**（如「今天下午 2 点有董事会，优先暴露财务/客户阻塞与合同审批」或预置 3 个快捷焦点胶囊：*会议前 15 分钟冲刺*、*客户与营收优先*、*工程与故障清零*）。
  - 调用 `store.client.completeAiText(...)` 对多语种邮件进行语义紧要度打分、回复耗时估算（`< 2 min` / `5–15 min` / `Deep Work` / `No Reply`），并为每封外语邮件生成**双语译题 + 一句话双语归类理由 + 建议动作**。
  - 支持用户在卡片上手动将某封邮件切换至其他象限（即时重新汇总各象限计数与总预计耗时）。

### 2.2 象限级一键真实执行闭环
不止是可视化看板，每个象限都提供直接作用于真实 `AppStore` 邮件的操作：
- **单卡动作**：
  - 点击卡片「打开原邮件」直接选中并聚焦到阅读器；
  - 点击「双语速回/委派草稿」自动预填跨语种回复框架并打开撰写窗口（`openWindow(id: "compose")`）或一键复制双语回复建议；
  - 手动调整象限菜单（移至 Q1/Q2/Q3/Q4）。
- **整象限批动作**：
  - **Q2 排期象限**：一键「全部延后至明早 9:00」（调用 `store.snoozeMessage` 批量执行并展示完成反馈）；
  - **Q4 清理象限**：一键「批量归档 Q4 噪音」（调用现有归档/已读动作安全清理并支持直观进度反馈）；
  - **顶部导出**：一键复制「双语今日四象限行动清单（Markdown）」用于晨会同步或个人笔记。

### 2.3 零拥挤入口与 `--demo` 体验
- **侧边栏优雅挂载**：在 `SidebarView+Sections.swift` 的智能工具区 `UnifiedScheduleCalendarSidebarRow(store: store)` 下方仅新增 1 行 `InboxEisenhowerMatrixSidebarRow(store: store)`，不挤压 `MessageListView+Toolbar.swift` 窄列筛选栏，且自带 Q1 紧急数迷你徽章与 `.sheet` 宿主。
- **`--demo` 开箱即用**：在 `--demo` 模式下自动结合演示收件箱多语种邮件生成饱满的四象限矩阵（每象限 1–3 封真实感中/英/日/德演示卡片，含双语译题、耗时估算、风险标签与 1 键自定义焦点重排演示），视觉层次与 Atelier 质感立即可验。

## 3. 技术与架构红线
- 零第三方 Swift 依赖；全部纯算法与模型置于 `PlumeTriageKit`，视图置于 `PlumeTriageUI`，`SidebarView+Sections.swift` 仅增加 ≤ 2 行接线（保持在 ~692 行 ≤ 800 行）。
- 每个新建文件严格 ≤ 800 行；`InboxEisenhowerMatrixL10n.swift` 中 EN/ZH 键 100% 对称。
