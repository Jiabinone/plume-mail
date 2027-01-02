# 重复邮件清理 AI 语义与双语安全审计工作室（AI Semantic & Bilingual Duplicate Cleaner Auditor Studio）

## 1. Problem & Opportunity
`DuplicateCleanerCardView`（位于 `Settings -> Connection & Privacy` 的存储与同步健康面板中）目前按去重键扫描出 `DuplicateScanReport`，并提供直接删除冗余副本的 "Clean All" / "Clean Group" 操作。然而在真实跨语言办公与多账户场景下，用户往往不敢一键清理：
1. 重复组可能横跨不同账户或文件夹（如 `INBOX` vs `Archive/Legal` vs `Sent`），其中某个“非规范副本”带有星标、未读状态或明显不同的字节大小（说明附件或正文可能有细微差异）；
2. 外语主题（日语/德语/法语/英文/中文）的财务账单、合同续约或系统通知让用户无法一眼判断是否属于安全可删的镜像副本还是需要人工复核的修订版/双语对照版；
3. 批量清理前缺少一份可审阅、可导出的双语清理审计报告与“仅清理 AI 认证安全组（Safe-Only Purge）”保护机制。

本特性在 `DuplicateCleanerCardView` 中无缝集成 **AI 语义与双语重复邮件安全审计官（Drawer + Dedicated Modal Studio）**，在执行任何破坏性删除前给出逐组安全判定、外语主题术语锁译文、规范保留副本说明与一键安全清理闭环。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 安全审计抽屉（`DuplicateCleanerAiDrawerView`）
- **入口**：在 `DuplicateCleanerCardView` 的 `headerAccessory` 或扫描摘要区上方新增紧凑 Plume Atelier 风格 AI 徽章按钮（`AI Safety Audit` / `AI 安全审计`），点击展开可折叠抽屉；若已有缓存/本地预审结果，立即显示摘要胶囊（如安全可清理组数、需复核组数、可安全回收字节数）。
- **核心能力**：
  - **本地确定性初筛 + AI 语义深审**：先通过 `DuplicateCleanerAiEngine.analyzeLocally(report:localeCode:isDemo:)` 毫秒级计算每组副本差异信号（跨账户冲突、星标副本将被删、字节大小差异 > 5%、财务/合同/法务关键词命中、非母语主题识别），再调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（接入 `TranslationGlossaryStore.shared.rpcGlossaryParams`）经 Responses API 输出结构化 JSON 语义审计报告。
  - **逐组安全判定（`DuplicateAiSafetyVerdict`）**：
    - `safeToPurge`（安全可删）：字节/元信息高度一致，保留副本最优；
    - `reviewDivergence`（存在差异需复核）：字节大小或文件夹语义存在明显差异，建议检查后再删；
    - `bilingualOrContextKeep`（跨语种/上下文保留建议）：疑似双语镜像或跨账户独立上下文，建议保留；
    - `legalOrStarredHold`（重要/星标暂缓）：含星标冗余副本或合同/发票/税务等高价值记录，默认从安全批清理中排除。
  - **外语主题即时双语翻译**：对非当前 UI 语言（或检测到混合语种）的重复组主题自动生成术语锁定的目标语译文，双语对照展示。
  - **一键“仅清理安全组”（Safe-Only Purge）**：仅收集 verdict == `.safeToPurge` 的 `redundantMessageIds`，经确认弹窗调用现有 `performCleanup(messageIds:)`，自动跳过 AI 标记为需复核或暂缓的组。
  - **事实守卫（Fact Guard）**：核验 AI 输出引用的 `dedupKey`、总组数、可回收副本数与字节数严格对齐真实 `DuplicateScanReport`，绝不幻觉虚构数量或容量。

### 2.2 独立深度审计与双语合规报告工作室（`DuplicateCleanerAiStudioSheetView`，780×580）
- 由抽屉中的 `Open Audit Studio` / `打开审计工作室` 按钮唤起。
- **三大功能区**：
  1. **KPI 风险总览与筛选胶囊**：按 `All` / `Safe to Purge` / `Review` / `Hold` 筛选重复组，展示预计安全回收空间与暂缓保护空间。
  2. **逐组双语对照对比卡片**：清晰并排展示 **Keep 保留副本** vs **Redundant 待删副本** 的账户、路径、星标、已读、字节大小差值、原文+译文主题，以及 AI 风险解释与行动建议；支持单组覆写（勾选/取消纳入本次安全清理）及单组立即清理。
  3. **7 语种双语审计简报与 Markdown 导出**：支持将清理前审计结论与保留策略翻译/生成为 7 种目标语言（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`）的结构化 Markdown 报告，支持一键复制到剪贴板。

### 2.3 缓存、术语与 `--demo` 离线体验
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖 `report` 组签名、UI 语言与 `TranslationGlossaryEntry.fingerprint(for:)`，跳过 demo 持久化。
- **无痛 `--demo` 离线演示**：当 `store.isDemoMode` 或 `report == nil` / demo 环境下无远端 AI 配置时，自动提供包含跨语种发票、星标合同修订副本、纯重复通知邮件的逼真 EN / ZH-Hans 演示审计结果，保证 `--open-settings connection` 视觉验收开箱即用。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumePrivacyKit`，仅依赖 `PlumeModels`）**：
  - `DuplicateCleanerAiModels.swift`：`DuplicateAiSafetyVerdict`、`DuplicateAiGroupFinding`、`DuplicateAiFactCheck`、`DuplicateAiAuditReport`、`DuplicateAiExportLanguage` 等 `Sendable & Codable` 模型。
  - `DuplicateCleanerAiEngine.swift`：FNV-1a 64-bit 6h SQLite 缓存编解码、确定性本地风险分析器、Responses API 提示词构造与容错 JSON 解析器、Fact Guard 数值与 group-id 校验器、7 语种 Markdown 报告生成器及 EN/ZH `--demo` 演示数据引擎。
  - `DuplicateCleanerAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumePrivacyUI`）**：
  - `DuplicateCleanerCardView.swift`（当前 469 行）：保持改动极简（≤ 45 行，新增 AI 审计状态、头部触发按钮、抽屉插槽、Safe-Only 清理确认与 Studio sheet 绑定），总行数严格 ≤ 550 行。
  - `DuplicateCleanerCardView+AiAuditor.swift`：承载 AI 实时调用（`store.client.aiTranslateText` + `TranslationGlossaryStore.shared.rpcGlossaryParams`）、6h SQLite KV 缓存读写、Safe-Only 清理执行与 `--demo` 降级逻辑。
  - `DuplicateCleanerAiDrawerView.swift`：Plume Atelier 可折叠审计抽屉。
  - `DuplicateCleanerAiStudioSheetView.swift`：780×580 独立深度对比、选择性安全清理与多语种报告导出弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `StorageAndSyncHealthView.swift`、`PlumeModels`、`PlumeAppCore` 或 Rust crate。
- 严禁引入任何第三方 Swift 包；严禁写入真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量生产代码实现，不编写单元测试、不执行编译或测试脚本。
