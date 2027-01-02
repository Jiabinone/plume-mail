# 大空间占用邮件 AI 双语价值评估与安全释存策略工作室（AI Storage Space Hogs Bilingual Retention Strategist & Safe-Reclaim Studio）

## 1. Problem & Opportunity
`StorageSpaceHogsCardView`（位于 `Settings -> Connection & Privacy` 的存储与同步健康面板中）目前展示 `StorageSpaceHogsReport`（`topMessages`、`topSenders`、`totalReclaimableBytes`），并提供 `Reclaim Top` 与单封 `Evict` 操作来释放本地缓存正文与附件。但在真实跨语言重度办公场景下，用户面临三大痛点：
1. 占用 10–80 MB 空间的大邮件往往混杂着**必须离线留存的外语签字合同、税务/VAT 发票、董事会材料与合规 PDF**，以及**可随时安全释存的营销画册、自动报表和过期大附件线程**；
2. 外语主题（日语、德语、法语、英文、中文）的账单与附件邮件让用户无法一眼判断离线业务价值，盲目点击 `Reclaim Top` 容易在断网/出差时丢失关键离线副本；
3. 针对“大空间发件人（Heaviest Senders）”缺少 AI 维度的治理策略（例如应设为保留规则、转为订阅清理，还是保留 VIP/供应商离线缓存）与可分享的跨语种清理简报。

本特性在 `StorageSpaceHogsCardView` 中无缝集成 **AI 双语释存策略抽屉（Drawer）+ 独立深度策略工作室（Modal Studio）**，在执行本地缓存释存前完成逐封价值判定、外语主题术语锁译文、字节与数量 Fact Guard 校验，以及一键“仅释存 AI 认证安全项（Safe-Only Reclaim）”闭环。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 释存策略抽屉（`StorageSpaceHogsAiDrawerView`）
- **入口与布局安全**：在 `StorageSpaceHogsCardView` 头部/摘要区以紧凑、不挤压标题的 Plume Atelier 风格挂载 `AI Retention Strategist` / `AI 释存策略师` 徽章按钮与可折叠抽屉（若卡片宽度较窄，状态徽章与操作按钮分排或换行排布，严禁截断标题）。
- **本地确定性初筛 + Responses API 深度语义评估**：
  - 首先由 `StorageSpaceHogsAiEngine.analyzeLocally(report:localeCode:isDemo:)` 毫秒级分析每封 `StorageHeavyMessage` 与 `StorageHeavySender`（结合字节大小、正文/附件占比、附件数量、时间新旧、法务/合同/发票/税务/人事关键词、营销/退订/新闻通讯信号及非母语主题特征）；
  - 再调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（接入 `TranslationGlossaryStore.shared.rpcGlossaryParams`）经 Responses API 返回结构化 JSON 评估报告。
- **四级释存判定（`StorageHogRetentionVerdict`）**：
  - `safeToEvictNow`（安全释存）：营销画册、过期简报、自动日志等低离线价值大缓存，默认勾选纳入安全释存；
  - `archiveBeforeEvict`（建议先归档再释存）：设计交付物、视频/演示稿等大附件，建议本地导出或确认云端留存后再释存；
  - `keepOfflineCritical`（重要离线保留）：签字合同、税务/VAT 发票、法律合规、财务审批等高价值邮件，默认受保护不参与一键安全释存；
  - `reviewLargeAttachments`（大附件需人工复核）：正文小但附件极大或语境不明，提示人工复核。
- **外语主题术语锁双语翻译与释存理由**：对非当前 UI 语言的大邮件主题自动生成术语锁定的目标语译文，并给出简明人话说明（为何安全释存或为何建议离线保护）。
- **Fact Guard 数值守卫**：严格核验每条 AI 发现引用的 `messageId`、单封 `totalBytes`、`attachmentCount` 以及汇总可安全回收字节数与真实 `StorageSpaceHogsReport` 完全一致，绝不幻觉虚构容量或条目。
- **一键“仅释存 AI 认证安全项”（Safe-Only Reclaim）**：仅收集 verdict == `.safeToEvictNow` 的 `messageId` 列表，经确认弹窗提示精确封数与预计回收空间后，调用现有 `performEviction(messageIds:)` 执行缓存释存，自动保护重要合同/账单离线副本。

### 2.2 独立深度策略与多语种简报工作室（`StorageSpaceHogsAiStudioSheetView`，780×580）
- 由抽屉中的 `Open Strategy Studio` / `打开策略工作室` 按钮唤起。
- **三大功能区**：
  1. **KPI 总览与判定筛选胶囊**：展示 `Safe to Reclaim` 可安全回收容量、`Protected Offline` 受保护重要容量、已分析邮件数与大空间发件人数；支持按 `All` / `Safe to Evict` / `Archive First` / `Keep Offline` / `Review` 筛选。
  2. **逐封双语评估卡 + 发件人治理策略切换**：
     - 邮件视图：双语并排展示原主题与术语锁译文、发件人、正文/附件字节比例条、AI 判定徽章与理由、自定义勾选覆写（手动纳入/排除本次安全释存）以及单封立即释存按钮；
     - 发件人治理视图：为 `topSenders` 提供 AI 存储治理建议（如建议自动清理策略、退订/归档、保留 VIP 缓存）与双语说明。
  3. **7 语种双语存储清理简报与团队/IT 通知导出**：支持将本次存储审计结论、受保护高价值文档清单与释存方案生成为 7 种目标语言（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`）的 Markdown 简报及礼貌版“大型附件已离线归档”说明，一键复制至剪贴板。

### 2.3 缓存、术语与 `--demo` 离线体验
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖 `report` 邮件/发件人签名、UI 语言与 `TranslationGlossaryEntry.fingerprint(for:)`，demo 模式跳过远端缓存写入。
- **开箱即用 `--demo` 离线多语种样例**：在 `store.isDemoMode` 或 demo 启动且无远端 AI 配置时，自动提供包含日语 VAT 发票、德语签字 MSA 合同、英文 42 MB 产品发布演示稿、中文季度董事会材料的 EN / ZH-Hans 完整演示审计结果，保证 `--open-settings connection` 实景体验饱满。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumePrivacyKit`，仅依赖 `PlumeModels`）**：
  - `StorageSpaceHogsAiModels.swift`：`StorageHogRetentionVerdict`、`StorageHogMessageFinding`、`StorageHogSenderAdvice`、`StorageHogFactCheck`、`StorageSpaceHogsAiReport`、`StorageHogExportLanguage` 等 `Sendable & Codable` 模型。
  - `StorageSpaceHogsAiEngine.swift`：FNV-1a 64-bit 6h 缓存键与编解码、确定性本地风险/价值评估器、Responses API 提示词构造与容错 JSON 解析器、Fact Guard 字节与 ID 校验器、7 语种 Markdown 简报生成器与 EN/ZH `--demo` 样例引擎。
  - `StorageSpaceHogsAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumePrivacyUI`）**：
  - `StorageSpaceHogsCardView.swift`（当前 421 行）：仅做极简接入（添加 `import PlumePrivacyKit`、AI 策略状态、入口按钮、抽屉插槽、Safe-Only 释存确认弹窗与 Studio sheet 绑定），总行数严格 ≤ 520 行。
  - `StorageSpaceHogsCardView+AiStrategist.swift`：承载 AI 实时调用（`store.client.aiTranslateText` + `TranslationGlossaryStore.shared.rpcGlossaryParams`）、6h SQLite KV 缓存读写、Safe-Only 释存执行与 `--demo` 离线降级。
  - `StorageSpaceHogsAiDrawerView.swift`：Plume Atelier 风格可折叠策略抽屉。
  - `StorageSpaceHogsAiStudioSheetView.swift`：780×580 独立双语价值评估、发件人治理与 7 语种简报导出弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `DuplicateCleaner*`、`StorageAndSyncHealthView.swift`、`PlumeModels`、`PlumeAppCore` 或任何 Rust crate。
- 严禁引入任何第三方 Swift 依赖包；严禁写入真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量可编译生产代码实现，不编写单元测试、不运行编译或测试/行数检查脚本。
