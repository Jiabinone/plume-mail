# Spec: 邮件签名档智能名片提取与通讯录一键补全工坊 (`signature-contact-harvester`)

## 1. 背景与痛点
Plume Mail 现有通讯录（`ContactsDirectorySheetView` 与 `ContactsDiscoveryEngine`）仅从邮件头读取 `Name <email>` 与往来频次，完全忽略了邮件正文末尾**签名档中蕴含的高价值结构化名片信息**：职位（Title）、公司/机构（Organization）、手机/座机（Tel/Mobile/+86）、微信号（WeChat）、办公地址/城市、个人/公司网站、LinkedIn/GitHub/X 社交主页。

创始人、销售、招聘官、投资人与法务每天都在来信签名中反复复制粘贴手机号与头衔，缺乏一套**纯本地零 Token 的签名档名片收割机 + 通讯录增量补全 + 多联系人 RFC 6350 `.vcf` vCard 导出**闭环。

## 2. 核心设计（100% 纯本地 Swift、零第三方依赖）
### 2.1 数据模型（`SignatureHarvesterModels.swift`）
- `HarvestedSocialPlatform`（`String`, `CaseIterable`, `Codable`, `Sendable`）：`.linkedin` / `.github` / `.twitterX` / `.website`
- `HarvestedSocialLink`: `{ platform: HarvestedSocialPlatform, urlString: String, label: String }`
- `HarvestedContactCard`（`Codable`, `Sendable`, `Identifiable`, `Equatable`）：
  - `id`: normalized sender email
  - `email`: String
  - `displayName`: String
  - `jobTitle`: String?
  - `company`: String?
  - `phones`: [String]（保留国际区号与易读格式，去重归一化）
  - `wechatId`: String?
  - `location`: String?
  - `socialLinks`: [HarvestedSocialLink]
  - `sourceMessageId`: String
  - `sourceSubject`: String
  - `extractedAtTs`: Int64
  - `confidence`: Double（0.0–1.0）
  - `isExistingContact`: Bool
  - `isEnrichable`: Bool（已有联系人但发现新字段，或尚未录入）
  - `isDismissed`: Bool
  - `isMerged`: Bool
  - `isDemoSample`: Bool
- `SignatureHarvesterFilter`: `.all` / `.hasPhone` / `.hasTitleOrCompany` / `.newOrEnrichable` / `.dismissed`
- `SignatureHarvesterSummary`: `{ totalCards, withPhoneCount, withRoleCount, newContactCount, enrichableCount, mergedCount }`

### 2.2 纯确定性中英双语签名档解析引擎（`SignatureHarvesterEngine.swift`）
1. **严格签名档切片（防正文/引用误报）**：
   - 优先截断引用回复块（`>` 行、`On ... wrote:`、`在 ... 写道：`、`-----Original Message-----`、`原始邮件`、`发件人:`）；
   - 从剩余正文识别标准签名分隔符：`-- ` / `--` / `___` / `Best regards` / `Kind regards` / `Warm regards` / `Cheers` / `Thanks,` / `Best,` / `Sincerely` / `Regards,` / `此致` / `顺祝` / `祝好` / `谢谢！` / `致礼`；
   - 若无显式结束语，仅取末尾最多 10 行且至少命中 2 项名片特征（电话/职位/公司/社交链接/微信/地址）；普通正文段落中偶然出现的订单号或客服热线不得误判为个人签名。
2. **结构化字段提取**：
   - **电话/手机**：匹配 `+86 1[3-9]\d{9}`、`1[3-9]\d[\s-]?\d{4}[\s-]?\d{4}`、国际格式 `+\d{1,3}[\s.-]?\(?\d{1,4}\)?[\s.-]?\d{3,4}[\s.-]?\d{4}` 及前缀 `M:`/`Mob:`/`Mobile:`/`Tel:`/`Phone:`/`T:`/`手机:`/`电话:`/`座机:`；过滤纯日期、订单号与 4 位以下短数字。
   - **职位与公司**：支持 `"VP of Engineering | Acme Labs"`、`"CTO, Linear AI"`、`"合伙人 @ 红杉"`、`"产品总监 / 某某科技"` 以及带 `Inc.`/`Ltd.`/`LLC`/`Corp.`/`Labs`/`Studio`/`科技`/`有限公司`/`工作室`/`研究院` 的公司名；排除纯域名或邮件主题残片。
   - **微信号**：匹配 `(?:WeChat|微信|WX)[:：\s]+([A-Za-z][A-Za-z0-9_-]{4,24})`。
   - **社交与网站链接**：提取 `linkedin.com/in/...`、`github.com/...`、`x.com/...`、`twitter.com/...` 与 `https://` 官网（过滤退订/追踪链接 `unsubscribe`/`list-manage`/`sendgrid`/`doubleclick`）。
   - **地点提示**：匹配常见城市/地址行（`San Francisco, CA`、`New York`、`London`、`Singapore`、`Tokyo`、`北京`、`上海`、`深圳`、`杭州`、`广州`、`成都` 及 `Address:`/`地址:`）。
3. **跨邮件扫描与去重聚合**：`harvest(from messages: [MessageSummary], bodiesByMessageId: [String: String], existingContacts: [ContactSuggestion], dismissedEmails: Set<String>, mergedEmails: Set<String>) -> [HarvestedContactCard]`。同一发件人优先保留最新且字段最丰富的名片并合并补充字段。
4. **多字段 RFC 6350 `.vcf` vCard 导出（`exportVCard(_ cards: [HarvestedContactCard]) -> String`）**：输出 `BEGIN:VCARD`、`VERSION:3.0`、`FN`、`N`、`ORG`、`TITLE`、`TEL;TYPE=CELL`、`EMAIL;TYPE=INTERNET`、`URL`、`ADR`、`NOTE`（含微信号与社交主页，正确转义 `,`、`;`、`\` 与换行），可被 macOS Contacts 直接双击导入。
5. **RFC 4180 CSV 导出（`exportCSV(_ cards: [HarvestedContactCard]) -> String`）**：含公式注入防护（`=`/`+`/`-`/`@` 前缀安全处理）与标准双引号转义。
6. **Single-Message 快捷解析**：`parseFromMessage(senderAddr: String, senderName: String, textBody: String, messageId: String, subject: String, dateTs: Int64) -> HarvestedContactCard?`，供 `SenderDossierPopover` 零开销即时渲染。
7. **开箱即用 Demo 样本（`demoShowcaseCards(nowTs:localeCode:)`）**：在 `--demo` 且真实扫描结果不足时提供 5 张逼真的中英双语高管/投资人/工程师/律师/设计师签名名片（含手机号、职位、公司、微信、LinkedIn/GitHub/官网与城市）。

### 2.3 本地持久化（`SignatureHarvesterStore.swift`）
- 持久化已合并发件人列表 `mergedEmails: Set<String>`、已忽略发件人列表 `dismissedEmails: Set<String>` 以及提取到的富名片缓存 `[String: HarvestedContactCard]`（用于 `SenderDossierPopover` 在未重复拉取正文时秒显）；
- 支持注入自定义 `UserDefaults`，`--demo` 模式下强制纯内存隔离，绝不污染真实用户偏好。

### 2.4 EN / ZH-Hans 100% 双语键对齐（`SignatureHarvesterL10n.swift`）
- 覆盖卡片标题、筛选胶囊、字段标签（职位/公司/手机/微信/社交/地点）、状态徽章（新联系人/可补全/已合并/已忽略）、操作按钮（合并至通讯录/复制 vCard/导出 .vcf/导出 .csv/定位原邮件/忽略/恢复）、空态提示与无障碍标签。

### 2.5 原生 SwiftUI Atelier 界面
1. **`SignatureHarvesterSheetView.swift`**：780×560 名片提取工坊弹窗：
   - 顶部 KPI 条（发现名片 / 含手机号 / 含职位公司 / 待录入或补全 / 已合并）；
   - 筛选胶囊（全部 / 含电话 / 含职位 / 新或可补全 / 已忽略）+ 关键词搜索框 + 勾选全选；
   - 行卡片展示姓名、置信度徽章、职位·公司、等宽电话胶囊、微信/社交链接胶囊、来源邮件主题，并提供一键 **合并至通讯录**（调用现有 `ContactAutocompleteStore.importContacts(...)` 并写入 `SignatureHarvesterStore`）、**复制 vCard**、**定位原邮件**、**忽略/恢复**；
   - 顶部「扫描正文 / Deep Scan」按钮（异步拉取前 25 封邮件正文增强提取，支持进度与取消）；
   - 底部批处理导出栏：**导出所选/全部 .vcf**、**导出 .csv**（`NSSavePanel`）。
2. **`SenderSignatureCardView.swift`**：轻量内联卡片，挂载于 `SenderDossierPopover.swift`：
   - 仅当当前发件人在缓存或已加载邮件/演示样本中提取出 ≥ 1 项富名片字段时显示；
   - 展示职位/公司、电话（一键复制）、微信号（一键复制）、社交/官网图标链接，以及一键 **复制 vCard** 按钮。
3. **宿主最小增量接线（均未占用，行数充裕）**：
   - `ContactsDirectorySheetView.swift`（当前 609 行，增量 ≤ 22 行）：在 `headerBar` 操作区新增紧凑「名片提取 / Harvest」按钮并挂载 `SignatureHarvesterSheetView`；
   - `SenderDossierPopover.swift`（当前 467 行，增量 ≤ 22 行）：在 `SenderDossierIntelSectionView` 下方条件挂载 `SenderSignatureCardView`。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates、SQLite schema 或 daemon RPC；
- 不自动调用外部通讯录 API 写入系统 Contacts（提供零摩擦 `.vcf` 一键导出与剪贴板复制）；
- 不触碰任何占用中的文件（如 `SettingsView+Accounts.swift`、`MessageDetailView.swift`、`ComposeWindowView*`）。

## 4. 验证标准
- `SignatureHarvesterTests.swift` 覆盖：中英文签名分隔符提取、引用回复与正文电话防误报、国际/+86 手机号去重、职位/公司/微信/LinkedIn/GitHub 提取、RFC 6350 `.vcf` 特殊字符转义、RFC 4180 CSV 防公式注入、`SignatureHarvesterStore` 持久化与 `--demo` 隔离、EN/ZH L10n 键集 100% 对齐。
- `bash scripts/check-file-lines.sh` 全绿（所有生产文件 ≤ 800 行，测试 ≤ 1,000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter SignatureHarvesterTests` 全绿。
