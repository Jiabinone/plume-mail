# Compose Recipient Timezone AI Cross-Cultural Etiquette & Bilingual Send-Window Studio

## 1. 背景与目标

Plume Mail 写信窗口顶部的 `ComposeRecipientTimezoneStripView` 能够基于收件人邮箱域名与自定义覆盖表，展示跨时区收件人的当地时钟并识别静默时段/周末状态，支持跳转定时发送（`onScheduleAt`）。

但在真实的跨国商务与跨语种写作场景中，仅仅看到“东京 22:30 / 伦敦 13:30”还远远不够：
1. **不知道怎么体面表达跨时区关怀**：给日本、德国、法国、韩国或欧美客户发邮件时，不同文化对深夜/周末发信、称呼敬语和“不急于回复”措辞的礼仪习惯迥异。
2. **多时区冲突难以决策发信时机**：同时抄送东京、伦敦、旧金山时，究竟该立即发送并附跨时区致歉/声明，还是延迟到某个共享黄金重叠窗口，需要结合邮件紧急度与文化作息综合判断。
3. **跨语种礼貌措辞缺乏回译核验**：用非母语写一句“周末打扰抱歉，周一方便时回复即可”容易语气生硬或过谦，需要“地道目标语 + 母语回译核验 + 时区/时间数字 Fact-Guard 锁”一键插入草稿且不破坏邮件签名。

本规格为 `ComposeRecipientTimezoneStripView` 打造 **写信跨时区礼仪 AI 双语发信时机策略与文化措辞工作室**，零第三方依赖，复用 `store.client.aiTranslateText` + `translation.cache_get`/`set`，并与 Smart Send Later 及写信签名无损联动。

---

## 2. 架构与模块划分

### 2.1 Domain Kit (`PlumeComposeKit`)
1. **`ComposeTimezoneAiModels.swift`**
   - `ComposeTimezoneAiLanguage`: `.auto`, `.zhHans`, `.en`, `.ja`, `.ko`, `.fr`, `.de`, `.es`
   - `ComposeTimezoneEtiquetteTone`: `.warmRespectful`（礼貌周到）、`.executiveBrief`（高管简明）、`.urgentEscalation`（紧急说明）
   - `ComposeTimezonePlacement`: `.prependOpening`（段首礼貌开场）、`.appendClosing`（正文结尾致意，自动位于签名前）
   - `ComposeTimezoneTimingVerdict`: `.sendNowFriendly`, `.scheduleLocalMorning`, `.weekendCaution`, `.multiRegionOverlap`
   - `ComposeTimezoneWindowOption`: 推荐发信窗口选项（ID、双语标题、目标发送 `Date`、覆盖收件人当地工作时段人数、双语推荐理由、是否为首选 `isRecommended`）
   - `ComposeTimezoneCulturalNote`: 单个目标时区/地区的跨文化商务礼仪要点（地区标签、推断语种、典型工作窗口、双语礼仪建议）
   - `ComposeTimezoneFactGuardReport`: 校验所有关键时区缩写（`JST`/`CET`/`GMT`/`PST`/`UTC±N`）、具体本地时间点与收件人地区名在双语措辞中 100% 准确无篡改。
   - `ComposeTimezoneAiAdvisory`: `Codable`, `Sendable` 完整顾问结果（总体裁决、推断主受众语种、双语策略摘要、推荐发信窗口列表、跨文化礼仪卡片、生成的目标语礼貌措辞 + 母语回译核验、Fact-Guard 报告、是否启发式离线回退）。

2. **`ComposeTimezoneAiL10n.swift`**
   - 自包含 `EN` / `zh-Hans` 双语字典，100% 键对称。

3. **`ComposeTimezoneAiEngine.swift`**
   - `inferRecipientLanguage(from evaluation: RecipientTimezoneEvaluation) -> ComposeTimezoneAiLanguage`: 基于收件人域名 TLD（`.jp`, `.cn`, `.tw`, `.kr`, `.de`, `.fr`, `.es`）与 `TimeZone` 标识（`Asia/Tokyo`, `Asia/Seoul`, `Europe/Berlin`, `Europe/Paris`, `Europe/Madrid`, `Asia/Shanghai` 等）确定性推断最匹配的礼仪目标语种。
   - `detectUrgencyHint(subject: String, body: String) -> Bool`: 识别紧急关键词（`urgent`, `asap`, `sev1`, `outage`, `deadline today`, `紧急`, `加急`, `今天截止` 等），用于权衡“立即发+致歉”与“排程到对方明早”。
   - `computeRecommendedWindows(from evaluation: RecipientTimezoneEvaluation, referenceDate: Date, localeCode: String) -> [ComposeTimezoneWindowOption]`: 确定性计算最多 3 个高价值发信窗口（如：下一个工作日上午 09:00 收件人本地时间、跨区域重叠黄金窗、或立即发送）。
   - `buildHeuristicAdvisory(evaluation:subject:body:preferredLanguage:tone:placement:referenceDate:userLocaleCode:) -> ComposeTimezoneAiAdvisory`: 离线/Demo 立即可用的完整跨文化礼仪报告与 7 语种地道开场/结尾致意措辞 + 母语回译核验。
   - `buildTranslationGlossary(from evaluation: RecipientTimezoneEvaluation) -> [TranslationGlossaryParam]`: 锁定所有时区缩写、城市/地区名与日期数字不被大模型改写。
   - `evaluateFactGuard(anchors: [String], against texts: [String]) -> ComposeTimezoneFactGuardReport` 与 `cacheKey(...)`、`makeDemoRecipientsLine() -> String`。

### 2.2 Domain UI (`PlumeComposeUI`) & Host Wiring (`PlumeApp`)
1. **`ComposeRecipientTimezoneStripView.swift`**（现有 774 行，**严控修改 ≤ 15 行，确保总行数严格 ≤ 795 行！**）
   - 为 `init` 新增带默认值的可选参数（向后兼容，不破坏任何现有调用方）：
     - `store: AppStore? = nil`
     - `composeSubject: String = ""`
     - `composeBody: String = ""`
     - `onInsertCourtesyNote: ((String, ComposeTimezonePlacement) -> Void)? = nil`
   - 仅新增精简的 `@State` 触发属性（`showAiEtiquetteDrawer`, `showAiEtiquetteStudio`, `aiAdvisory`, `isRunningAiAdvisory`, `aiPreferredLanguage`, `aiEtiquetteTone`, `aiPlacement`, `showAiSecondaryBilingual`），其余全部逻辑与子视图放入 `ComposeRecipientTimezoneStripView+AiAdvisor.swift`。
   - 在条带操作区加入紧凑 `AI 礼仪与时机` 触发胶囊，展开时渲染 `aiEtiquetteDrawerContainer`，并在根视图挂 `.sheet(isPresented: $showAiEtiquetteStudio)` 展示 `ComposeTimezoneAiStudioSheetView`。

2. **`ComposeRecipientTimezoneStripView+AiAdvisor.swift`**
   - 承载完整 AI 编排逻辑：先由 `ComposeTimezoneAiEngine.buildHeuristicAdvisory` 生成确定性基线；若 `store?.settings.ai.enabled == true`，先查 `store.client.getTranslationCache`，未命中则调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 生成更自然贴合当前草稿语境的双语礼貌措辞与回译核验并写入缓存；离线或异常时优雅回退。
   - 提供 `applyRecommendedWindow(_ option:)`（调用 `onScheduleAt(option.targetDate)` 联动定时发送）与 `insertCourtesyNoteIntoDraft(_ text:placement:)`（调用 `onInsertCourtesyNote`）。

3. **`ComposeTimezoneAiDrawerView.swift`**
   - 行内紧凑 Atelier 抽屉：
     - 头部状态条（合理换行不截断）：裁决徽章 + 目标语种切换 + 语气胶囊 + 双语核验开关 + 「完整礼仪工作室」按钮。
     - 双语发信策略一句话建议 + 最优发信窗口胶囊（带一键 `设为定时发送` 按钮）。
     - 目标语礼貌措辞预览 + 母语回译核验 + Fact-Guard 锚点锁状态 + 一键 `插入段首` / `附于文末` 按钮。

4. **`ComposeTimezoneAiStudioSheetView.swift`**
   - 完整双语跨时区礼仪工作室（Sheet 尺寸 760×580）：
     - 顶部栏：多区域时区概览、目标语切换（自动 + 7 语种）、语气切换、插入位置切换（段首/文末）。
     - 左侧/上区：全部推荐发信窗口对比卡（含覆盖工作区人数与一键排程）+ 各收件人区域跨文化沟通礼仪简报卡。
     - 右侧/下区：目标语礼貌措辞与母语回译核验双栏对照 + Fact-Guard 校验徽章 + AI 实时重写刷新按钮。
     - 底部操作栏：`复制双语核验稿`、`设为定时发送`、`一键插入草稿（保留签名）`。

5. **`apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`**（现有 721 行，改动 ≤ 18 行，总行数 ≤ 745 行）
   - 在 `ComposeRecipientTimezoneStripView(...)` 调用处传入：
     - `store: store`
     - `composeSubject: store.composeState.subject`
     - `composeBody: store.composeState.body`
     - `onInsertCourtesyNote: { note, placement in ... }`：使用 `ComposeSignatureHelper.extractEditableBody` 与 `ComposeSignatureHelper.applyPolishedBody` 将礼貌措辞无损前插或后附到可编辑正文，自动保留当前活动签名并触发 `draftSaved = false; scheduleDraftAutosave()`。

---

## 3. 边界与质量约束
- **严格守住 800 行红线**：`ComposeRecipientTimezoneStripView.swift` 现有 774 行，只放声明与极简挂载调用（≤ 15 行净增），所有 AI 辅助方法、计算属性和视图构建必须写在 `ComposeRecipientTimezoneStripView+AiAdvisor.swift` 及独立 Drawer/Sheet 文件中。
- **Swift 6 & 双语对称**：零第三方依赖，EN/ZH 100% 键对称，`--demo` 模式下即开即验。
