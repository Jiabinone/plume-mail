# 联系人发现与域名集群 AI 双语资格甄别、组织画像与跨语种破冰工作室（AI Contacts Discovery & Domain Clusters Bilingual Qualifier Studio）

## 1. Problem & Opportunity
`ContactsDiscoverySectionView` 负责通讯录弹窗中的 **Discover（高频未保存发件人发现）** 与 **Domains（公司/组织域名集群）** 两大核心视图。然而当前列表仅按通信次数平铺展示邮箱地址，用户在跨语言商业沟通中面临三个痛点：
1. **真伪人脉难分辨**：未保存高频发件人里混杂着真实海外客户/高管/供应商与伪装成个人名的自动化通知/工单/群发账号，手动甄别并决定保存为普通联系人还是 VIP 耗时费力；
2. **跨国域名组织脉络模糊**：面对 `@tokyo-optics.co.jp`、`@nordic-cloud.de` 等外部组织域名集群，缺少对其业务角色、首选沟通语种、礼仪语气（正式敬语 vs 简洁商务）与关键联系人的双语画像；
3. **保存即结束、缺少破冰跟进**：发现值得建联的高频外部伙伴或新域名团队后，用户无法一键用对方母语起草得体的破冰/复联邮件并进行回译核验。

本特性在 `ContactsDiscoverySectionView` 中深度植入 **AI 双语人脉资格甄别官、域名组织画像与跨语种破冰工作室**（与 `ContactsDirectorySheetView` 已有 VIP 策略及排队的 `ContactsGroupsSectionView` 组架构师完全正交、零路径冲突）。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 双语甄别抽屉（`ContactsDiscoveryAiDrawerView`）
- **入口**：在 `ContactsDiscoverySectionView` 的 `discoverContent` 与 `domainsContent` 顶部 `sectionBanner` 右侧新增紧凑 Atelier AI 触发按钮（`AI Qualifier` / `AI 双语甄别`），点击展开可折叠抽屉。
- **核心能力**：
  - **本地确定性启发式 + AI Responses API 双语深度甄别**：
    - `ContactsDiscoveryAiEngine.qualifyLocally(candidates:domainGroups:localeCode:isDemo:)` 先基于域名 TLD/企业域、本地名模式、收发频次、未读堆积与姓名文字脚本（CJK/拉丁/假名/韩文）给出初筛分类与推测语言；
    - 调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（接入 `TranslationGlossaryStore.shared.rpcGlossaryParams`）经 Responses API 输出结构化双语甄别结果。
  - **候选人智能评级（`DiscoveryAiTier`）**：
    - `promoteVip`（建议保存并设为 VIP）：高频核心合作方/高管/未读待回重要人脉；
    - `saveContact`（建议纳入通讯录）：真实业务联系人/供应商/客户；
    - `automatedNoise`（疑似自动/营销噪声）：工单机器人/营销简报，建议忽略；
    - `needsReview`（待人工确认）：信息不足或个人免费邮箱。
  - **双语组织与语种标签**：为每个候选人及域名集群推断 **推荐沟通语言（`TranslationTargetLanguage`）**、**商务礼仪语气（Formal / Warm / Concise）** 与 **双语角色/组织摘要**。
  - **一键批量采纳推荐**：提供 **Save All Recommended** / **Promote VIPs** 实干按钮，直接复用 `ContactsDiscoverySectionView` 现有的 `contactStore` 保存与 `store.setSendersVip(...)` 升级，并触发 `onContactsChanged()` 与 `onFeedback(...)`。
  - **事实守卫（Fact Guard）**：校验 AI 输出引用的每一个 email 与 domain 均真实存在于当前 `candidates` 或 `domainGroups` 中，绝不幻觉虚构联系人。

### 2.2 独立域名组织画像与跨语种破冰工作室（`ContactsDiscoveryAiStudioSheetView`，780×580）
- 由抽屉中的 `Open Qualifier Studio` / `打开甄别与破冰工作室` 按钮打开，提供 3 大模块：
  1. **高频发件人甄别清单（Candidates Qualifier）**：按评级过滤（`All` / `VIP` / `Save` / `Noise`），展示推断母语徽章、双语理由，支持单人 `Save` / `Save + VIP` 及一键采纳全部高置信推荐。
  2. **外部域名组织双语画像（Domain Org Profiles）**：为每个非个人 webmail 的企业域名生成双语组织简报（合作热度、VIP 覆盖率、首选沟通语种与文化礼仪提示），支持一键将该域名全员升级 VIP。
  3. **跨语种破冰/复联邮件工坊（Bilingual Warm-Intro Composer）**：选中任意候选人或域名代表，选择场景（`warmCheckIn` / `relationshipIntro` / `vendorSync` / `executiveBriefing`）、目标语种（7 种 `TranslationTargetLanguage`）与语气，调用 `aiTranslateText` 生成地道目标语主题+正文，并自动执行 **回译核验（Back-Translation to UI Locale）**，支持一键复制或 **Open in Compose**（调用 `store.prepareNewCompose()` 填入收件人/主题/正文并 `openWindow(id: "compose")`）。

### 2.3 缓存与 `--demo` 离线体验
- **6 小时 FNV-1a SQLite KV 缓存**：通过 `store.client.getTranslationCache` / `setTranslationCache` 缓存非 demo 甄别报告，缓存键覆盖候选人/域名摘要、UI 语言与术语库指纹。
- **离线 `--demo` 演示闭环**：在 `--demo` 或未配置远端 AI 时提供涵盖英语/日语/德语/中文跨国合作方与域名集群的逼真 EN / ZH-Hans 甄别结果、组织画像与双语回译破冰邮件。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumeProductivityKit`，仅依赖 `PlumeModels`）**：
  - `ContactsDiscoveryAiModels.swift`：`DiscoveryAiTier`、`DiscoveryAiTone`、`DiscoveryAiCandidateVerdict`、`DiscoveryAiDomainBrief`、`DiscoveryAiWarmIntroIntent`、`DiscoveryAiWarmIntroDraft`、`DiscoveryAiFactCheck`、`ContactsDiscoveryAiReport`。
  - `ContactsDiscoveryAiEngine.swift`：FNV-1a 6h SQLite KV 缓存编解码、确定性本地发件人与域名语言/角色初筛器、Responses API 提示词与容错 JSON 解析器、Fact Guard 校验器、破冰邮件提示词构造/解析器与 `--demo` 演示数据引擎。
  - `ContactsDiscoveryAiL10n.swift`：100% 键对称 EN & ZH-Hans 词条。
- **UI 层（`PlumeProductivityUI`）**：
  - `ContactsDiscoverySectionView.swift`（当前 596 行）：保持极简改动（≤ 45 行：新增 AI 状态、`sectionBanner` 右侧 AI 入口按钮、抽屉插槽与 Studio sheet 绑定），总行数严格 ≤ 655 行。
  - `ContactsDiscoverySectionView+AiQualifier.swift`：承载 live Responses API 调用、6h SQLite 缓存、批量保存/VIP 升级动作与 Open in Compose 桥接。
  - `ContactsDiscoveryAiDrawerView.swift`：Plume Atelier 可折叠甄别抽屉。
  - `ContactsDiscoveryAiStudioSheetView.swift`：780×580 候选人甄别、域名双语画像与回译破冰工作室弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `ContactsDirectorySheetView.swift`、`ContactsGroupsSectionView.swift`、`ContactGroups*`、`PlumeModels`、`PlumeAppCore` 或 Rust crate。
- 严禁引入第三方 Swift 包；严禁写入真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票不写单元测试、不执行编译或测试命令。
