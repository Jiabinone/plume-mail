# Compose Quoted-Thread AI Bilingual Context Condenser & Clean-Reply Studio

## 1. 背景与痛点
用户在回复或转发冗长的多语种往来邮件链时，现有的 `ComposeQuoteCleanerPopoverView`（剪刀图标）仅提供机械式深度截断（`>` 嵌套清理）、移动端签名删除和免责声明移除。在真实跨语言协作中：
- 直接删光引用链会丢失前文关键决议、报价数字和截止日期；
- 保留数百行英/日/中混杂的嵌套引用会让新抄送（CC）的跨语种同事完全读不懂上下文；
- 传统一键删除免责声明也可能误伤跨国法务要求保留的简要保密提示。

## 2. 产品目标与核心能力
在不破坏现有本地确定性清理与边界安全（绝对不触碰用户顶层新写正文 `0..<quoteBoundaryLineIndex`）的前提下，将 `ComposeQuoteCleanerPopoverView` 升级为 **AI 引用链双语语境浓缩与干净回复工作室**：

1. **边界安全多语种引用链解析**：
   - 复用 `ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in:)`，严格分离「用户新回复区（只读不动）」与「引用历史尾部（`boundary..<lines.count`）」。
   - 自动检测引用链中包含的语种集合（如 `EN + JA + ZH`）、引用层级深度、字符压缩潜力以及关键事实清单（金额、日期、邮箱、URL、单号/工单号）。

2. **4 种 AI 语境浓缩与双语本地化模式**：
   - `executiveRecap`（高管精简摘要）：将冗长引用链压缩为 3–5 条按时间顺序排列的决议与待决事项。
   - `bilingualHandoff`（双语交接摘要）：生成「原文语种 + 目标语种（`ZH/EN/JA/KO/FR/DE/ES`）」对照的「前情提要（Prior Context Summary）」，专治跨语言转发/抄送新同事。
   - `commitmentsLedger`（承诺与数字台账）：保留每条已确认金额、截止日、负责人与交付物，彻底剥离寒暄与重复签名噪声。
   - `cleanWithBilingualNotice`（清爽保留双语保密声明）：浓缩冗长引用同时，若原引用链含法务/保密声明，自动提炼一行规范双语保密脚注而非整段删空。

3. **嵌入式 Popover AI 快捷条 + 完整 Studio Sheet**：
   - 在 `ComposeQuoteCleanerPopoverView` 中嵌入紧凑的 `ComposeQuoteAiCondenserDrawerView`（显示检测到的多语种徽章、字符精简预估、模式快捷切换、一键「AI 浓缩引用链」及「打开双语浓缩工作室」按钮）。
   - `ComposeQuoteAiStudioSheetView` 提供完整的左右/上下对比预览：原引用尾部 vs AI 浓缩后语境块、目标语种切换、术语锁（`TranslationGlossaryStore`）状态、确定性 Fact Guard 事实保真检查、**回译核验条（Back-Translation）**、以及原子替换写信区引用尾部（严格保留用户新回复 + 与主 Popover 一致的 1 键撤销快照 `Undo`）。

4. **真实 Responses API + FNV-1a 6h SQLite 缓存 + 高保真 `--demo` 多语种引用链**：
   - 启用 AI 时经由 `store.api.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 调用 Responses API，注入启用术语锁与关键事实清单，结果按 FNV-1a 哈希键（`quote_ai_condense_v1:`）存入 `translation.cache_set`（6 小时 TTL）。
   - 在 `--demo` 模式提供一键载入或自动演示的多语种跨国回复链（用户顶部中文/英文回复 + 底部英/日/中 3 层嵌套报价与交付讨论 + 冗长法务免责声明），离线即可完整体验全部 4 种模式、事实守卫与撤销回滚。

## 3. 架构与模块划分
- **`PlumeComposeKit`**（纯 Swift，全部 `public`）：
  - `ComposeQuoteAiModels.swift`：4 种浓缩模式枚举、引用链结构化剖析结果、Fact Guard 核验报告、浓缩结果、6h TTL 缓存信封模型。
  - `ComposeQuoteAiEngine.swift`：边界切分与多语种检测、事实 token 提取与保真校验、结构化 JSON Prompt 构造、容错解析器、FNV-1a 缓存编解码、边界安全正文拼接器（`applyingCondensedTail(to:boundaryIndex:condensedBlock:)`）与多语种 `--demo` 引用链引擎。
  - `ComposeQuoteAiL10n.swift`：完整对称的 `en` / `zh-Hans` 双语词条。
- **`PlumeComposeUI`**（纯 SwiftUI，全部 `package`）：
  - `ComposeQuoteAiCondenserDrawerView.swift`：嵌入在 `ComposeQuoteCleanerPopoverView` 内的紧凑 AI 浓缩条。
  - `ComposeQuoteAiStudioSheetView.swift`：完整的 AI 引用链双语浓缩对比、回译核验、Fact Guard 与一键应用/撤销工作室 Sheet。
  - `ComposeQuoteCleanerPopoverView+AiCondenser.swift`：将 Popover 与 AI 抽屉、Studio Sheet 及写信区原子替换/撤销逻辑解耦接线。
  - `ComposeQuoteCleanerPopoverView.swift`：仅新增最小 `@State` 与 `aiCondenserSection` / `.sheet` 挂载（严控行数 ≤ 620 行，绝不触碰任何其他 Compose 文件，确保与在途 `ComposeMeetingTimesPopoverView` 完全零重叠）。

## 4. 非功能与红线约束
- 严禁修改用户顶层新回复正文（`0..<quoteBoundaryLineIndex`）；
- 零第三方 Swift 依赖；无 `@_exported import`；单文件 ≤ 800 行；严禁写入真实 API Key；EN/ZH 双语键 100% 对称。
