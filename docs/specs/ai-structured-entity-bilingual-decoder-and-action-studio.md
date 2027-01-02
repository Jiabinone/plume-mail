# Structured Entity AI Bilingual Decoder & Cross-Language Concierge Studio

## 1. 背景与目标

Plume Mail 在邮件阅读器顶部通过 `StructuredEntityCardView` 自动提取三类高频结构化实体卡片：
- **BillEntity**（账单/发票：商户、金额、币种、发票号、日期、支付状态）
- **ParcelEntity**（包裹/物流：承运商、运单号、配送状态、预计送达）
- **TravelEntity**（航班/高铁行程：交通方式、车次/航班号、航线/路线、出发时间、PNR 预订码）

跨语种办公与跨境出行/采购场景中，用户常收到日语/德语/法语/英语/韩语的外币发票、跨境清关包裹、海外航司或酒店/铁路确认函。原生实体卡片虽提取了核心字段，但仍存在四大痛点：
1. **字段与条款语言割裂**：状态、商户说明、原始邮件里的退改签/关税/税票截止条款仍是外语，需切出查译。
2. **关键数字与编号易错**：手工翻译或通用翻译容易改动发票号、运单号、航班号、PNR 或金额币种。
3. **隐性截止日与注意事项易忽略**：如值机/托运截载、跨境清关扣留窗口、外币税票/VAT 申领、逾期违约金等。
4. **跨语言客服与团队交接门槛高**：遇到延误、改签、补开 VAT 发票、包裹异常或需要用中文/英文向财务和团队同步时，仍需从零手写外语邮件。

本规格为 `StructuredEntityCardView` 引入 **AI 双语条款解码与跨语言行动工作室**（零新增第三方依赖、零修改 Rust 内核，复用现有 `store.client.aiTranslateText` + `translation.cache_get`/`set` 与 Responses API 通道），提供折叠式行内解码抽屉与完整双语客服/交接行动台。

---

## 2. 架构与模块划分

### 2.1 Domain Kit (`PlumePrivacyKit`)
1. **`StructuredEntityAiModels.swift`**
   - `StructuredEntityAiLanguage`: `.zhHans`, `.en`, `.ja`, `.ko`, `.fr`, `.de`, `.es`（支持 `code`, `nativeName`, `flagBadge`, `default(forLocale:)`）
   - `StructuredEntityActionIntent`: 按实体类型自适应的高价值跨语种行动意图：
     - 账单 (`bill`): `.requestVatInvoice`, `.disputeOrClarifyCharge`, `.expenseHandoverBrief`
     - 包裹 (`parcel`): `.customsOrDeliveryInquiry`, `.reportDelayOrMissing`, `.recipientHandoverBrief`
     - 行程 (`travel`): `.confirmCheckinAndBaggage`, `.requestRescheduleOrRefund`, `.itineraryTeamBrief`
   - `StructuredEntityRiskLevel`: `.clear`, `.attention`, `.urgent`
   - `StructuredEntityBilingualField`: 原文字段名/值 + 目标语译文 + 双语对照副译文
   - `StructuredEntityCatchItem`: 单条隐性风险/截止日提醒（标题双语、说明双语、严重级、建议动作）
   - `StructuredEntityFactGuardReport`: 事实守卫核验报告，记录必须精确保留的锁定锚点（金额/币种、发票号、运单号、航班/车次号、PNR、日期文本）及其在译文/草稿中的逐项命中率，标注缺失锚点供用户一眼核对。
   - `StructuredEntityAiDecodeResult`: `Codable`, `Sendable` 完整解码结果（实体 ID、目标语、源语推断、双语一句话摘要、双语字段矩阵、隐性风险清单、建议下一步清单、Fact-Guard 报告、是否启发式离线回退 `isHeuristicFallback`、缓存时间戳、模型/耗时元数据）。
   - `StructuredEntityAiDraftResult`: `Codable`, `Sendable` 跨语言行动草稿（目标语种、意图、目标语主题+正文、用户母语回译核验、Fact-Guard 核验结果、是否启发式回退）。
   - `StructuredEntityAiDemoFixtures`: `--demo` 模式下为 Bill / Parcel / Travel 提供高质量真实感双语样例上下文与可交互预览。

2. **`StructuredEntityAiL10n.swift`**
   - 自包含 `EN` / `zh-Hans` 双语字典，保证每个 key 在 EN 与 ZH 中 100% 对称无缺漏。

3. **`StructuredEntityAiEngine.swift`**
   - `inferSourceLanguage(subject:body:entity:)`: 基于 Unicode 字符分布（中日韩假名/谚文/汉字）与欧洲语种常见词特征，确定性推断原邮件语种。
   - `extractLockedFacts(from: StructuredEntity) -> [String]`: 提取所有不可被 AI 篡改的事实锚点（`formattedAmount`, `copyableAmount`, `invoiceNumber`, `trackingNumber`, `code`, `pnr`, `route`, `dateText`, `departureText`, `etaText`）。
   - `evaluateFactGuard(lockedFacts: [String], against texts: [String]) -> StructuredEntityFactGuardReport`: 忽略大小写与空白差异，逐一校验锚点保真度。
   - `buildHeuristicDecode(entity:subject:bodySnippet:targetLanguage:userLocaleCode:) -> StructuredEntityAiDecodeResult`: 离线或 AI 关闭时立即可用的高质量确定性双语解码、字段对照与风险清单。
   - `buildHeuristicActionDraft(entity:intent:targetLanguage:userLocaleCode:senderName:) -> StructuredEntityAiDraftResult`: 离线/Demo 即可用的地道多语种（EN/ZH/JA/KO/FR/DE/ES）客服/交接邮件模板 + 母语回译核验。
   - `buildTranslationGlossary(for entity: StructuredEntity) -> [TranslationGlossaryParam]`: 自动把发票号、运单号、航班号、PNR、商户/航司名注入 `glossary`（`sourceTerm == targetTerm`），从源头锁定大模型不乱译关键编号。
   - `cacheKey(entityId:targetLanguage:userLocaleCode:) -> String`: 稳定缓存键，用于 `translation.cache_get` / `translation.cache_set`。
   - `buildMarkdownExport(entity:decode:draft:localeCode:) -> String`: 一键复制干净的双语摘要/交接 Markdown。

### 2.2 Domain UI (`PlumePrivacyUI`)
1. **`StructuredEntityCardView.swift`**（现有 435 行，仅增加轻量状态与调用入口，严控 ≤ 490 行）
   - 在每张 `entityCard(_:)` 底部/操作区新增紧凑清晰的 `AI 双语解码` 切换胶囊按钮与 `行动工作室` 入口按钮（注意：严禁把过多标签和 CTA 强塞在同一行导致卡片标题截断；放在独立紧凑的底部操作栏或换行条中）。
   - 当用户展开某张实体卡片的 AI 解码时，在卡片内部平滑渲染 `StructuredEntityAiDrawerView`；点击「打开完整行动工作室」弹出 `StructuredEntityAiStudioSheetView`。
   - 保留 `@Environment(\.openWindow) var openWindow`，支持把生成的跨语言邮件直接写入 `store.composeState` 并打开 Compose 窗口。

2. **`StructuredEntityCardView+AiDecoder.swift`**
   - 封装 AI 解码生命周期：缓存查表 (`store.client.getTranslationCache`) → 未命中且 `store.settings.ai.enabled` 时调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 获取真实大模型双语解码与行动草稿（并写回 `setTranslationCache`）→ 离线/AI 未启用/请求异常时平滑降级到 `buildHeuristicDecode` / `buildHeuristicActionDraft` 并展示清晰状态徽章。
   - 封装一键「打开写信窗」(`openDraftInCompose`)、一键复制双语 Markdown 与 Toast 反馈。

3. **`StructuredEntityAiDrawerView.swift`**
   - 行内紧凑 Atelier 抽屉：
     - 顶部状态条：风险级别徽章 + 目标语快速切换菜单 + 双语副译开关 + 实时 AI / 缓存 / 离线回退标识 + 刷新按钮 + 「打开完整工作室」按钮。
     - 双语执行摘要卡（主语言 + 可折叠/对照次语言）。
     - 双语字段对照网格（带关键数值等宽字 `monospaced` 与一键复制）。
     - 隐性风险 / 截止日提醒胶囊列表。
     - Fact-Guard 事实保真徽章（显示 `N/N 关键编号与金额已锁定保真`）。

4. **`StructuredEntityAiStudioSheetView.swift`**
   - 完整分栏双语行动工作室（Sheet 尺寸 760×600 居中响应）：
     - 顶部标题栏：实体类型图标、标题、源语→目标语切换器、Fact-Guard 实时状态胶囊、关闭按钮。
     - 左侧/上区：完整双语字段矩阵 + 隐性条款/截止日核查清单 + 推荐下一步。
     - 右侧/下区：**跨语言客服 / 交接行动生成器**：
       - 按实体类型展示 3 个高频意图胶囊（如补开税票 / 争议质询 / 财务交接；清关查询 / 延误催单 / 收件同步；值机行李确认 / 改签退票申请 / 团队行程同步）。
       - 支持目标语种选择（自动适配对方语种或手选 7 语种）、AI 实时润色/翻译刷新、**目标语正文 + 母语回译核验双栏对比**、Fact-Guard 逐锚点高亮状态。
       - 底部操作栏：`复制双语核验稿`、`复制目标语正文`、`一键打开写信窗 (Compose)`。

---

## 3. 演示数据与边界约束

- **`--demo` 体验**：在 `--demo` 模式下，点击任意账单/包裹/航班实体卡片的 `AI 双语解码` 即可立即展现完整双语解码、Fact-Guard 锁定与多语种行动草稿；同时在开启真实 AI 时支持无缝触发实时 `aiTranslateText` 调用。
- **Swift 6 并发与编译安全**：所有模型严格遵循 `Sendable` / `Codable`，UI 状态隔离在 `@MainActor`，严禁引入第三方依赖，每个 Swift 文件严格 ≤ 800 行，EN/ZH 文案 100% 对称。
