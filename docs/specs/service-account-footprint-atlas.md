# Spec: 跨收件箱注册服务与邮箱别名资产盘点台 (`service-account-footprint-atlas`)

## 1. 背景与痛点
每个重度邮箱用户和创始人迟早都会面对三个高频核心难题：
1. *“我到底在哪些网站和 App 上注册过账号？”*
2. *“我的 `alice+github@fastmail.com`、`alice@old-domain.com` 这些邮箱地址和 `+tag` 别名分别绑给了哪些服务？”*
3. *“当我打算换主邮箱、停用旧域名或响应某厂商泄露通知时，必须去修改/注销哪些服务的绑定邮箱？”*

Plume Mail 现有能力中：`SubscriptionHubView` 仅管 Newsletter 退订、`RenewalRadarSheetView` 仅管付费扣费与试用倒计时、`inbox-credential-leak-radar-01`（在途）仅扫明文 API Key/密码、`compose-plus-alias-shield` 仅管写信单次 `+tag` 生成——**尚无任何工具回答「我在哪些服务有注册账号 & 用了哪张邮箱别名」**。

## 2. 核心设计（100% 纯本地 Swift、零第三方依赖）
### 2.1 数据模型（`ServiceFootprintModels.swift`）
- `ServiceCategory`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.devCloud`（开发与云服务：GitHub, GitLab, AWS, Cloudflare, Vercel, Linear, Sentry）
  - `.aiTools`（AI 工具：OpenAI, Anthropic, Cursor, Hugging Face, Midjourney）
  - `.financeBank`（金融与支付：Stripe, Wise, Mercury, PayPal, 银行/券商）
  - `.productivity`（效率协作：Notion, Figma, Slack, Zoom, Google Workspace, 1Password）
  - `.workSaas`（企业/运营 SaaS）
  - `.shoppingTravel`（购物与出行）
  - `.socialCommunity`（社交与社区）
  - `.other`（其他服务）
- `ServiceMigrationStatus`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.unreviewed`（待盘点）
  - `.keep`（保留）
  - `.migrate`（待迁移/换绑）
  - `.close`（计划注销）
- `ServiceAccountRecord`（`Codable`, `Sendable`, `Identifiable`, `Equatable`）：
  - `id`: normalized root service domain（如 `github.com`）
  - `serviceDomain`: String
  - `displayName`: String（智能品牌名标准化，如 `GitHub`、`Cloudflare`）
  - `category`: ServiceCategory
  - `aliasesUsed`: [String]（精确记录收到的 `to` / 账户邮箱 / `+tag` 子地址）
  - `accountIds`: [String]
  - `firstSeenTs`: Int64
  - `lastActivityTs`: Int64
  - `emailCount`: Int
  - `securitySignalCount`: Int（2FA / 登录提醒 / 验证码 / 密码重置命中次数）
  - `hasPasswordResetSignal`: Bool
  - `hasWelcomeSignal`: Bool
  - `latestMessageId`: String
  - `latestSubject`: String
  - `migrationStatus`: ServiceMigrationStatus
  - `isDemoSample`: Bool
- `AliasExposureBucket`: `{ aliasEmail: String, isPlusAlias: Bool, plusTag: String?, serviceCount: Int, services: [ServiceAccountRecord] }`
- `ServiceFootprintSummary`: `{ totalServices, uniqueAliases, plusAliasCount, withSecurityCount, unreviewedCount, keepCount, migrateCount, closeCount, completionRatio }`

### 2.2 纯确定性注册服务与别名盘点引擎（`ServiceFootprintEngine.swift`）
1. **严格注册信号识别（防普通周报/营销邮件误报）**：
   - 匹配强账号生命周期信号：
     - 欢迎与开户：`welcome to`, `verify your email`, `confirm your email`, `confirm your account`, `activate your account`, `account created`, `欢迎使用`, `欢迎加入`, `验证您的邮箱`, `激活账号`, `注册成功`, `邮箱确认`；
     - 安全与登录：`password reset`, `reset your password`, `new sign-in`, `new login`, `security alert`, `two-factor`, `2fa`, `verification code`, `one-time passcode`, `passkey`, `重置密码`, `新设备登录`, `安全提醒`, `登录提醒`, `两步验证`, `通行密钥`, `验证码`；
   - 排除典型纯营销/个人邮件域名（如无账号信号且主题仅含 `newsletter`/`digest`/`周报`/`promo`/`% off`），确保列表信噪比极高。
2. **发件域名归并与 `+tag` 别名提取**：
   - 将多级通知子域（如 `noreply@mail.github.com`、`security@id.atlassian.com`、`account@updates.notion.so`）归一化为主服务域（`github.com`、`atlassian.com`、`notion.so`，兼容 `.co.uk`/`.com.cn` 等常见双段 TLD）；
   - 解析 `MessageSummary.to` 中的目标地址（兼容 `alice+dev@fastmail.com`），标注 `isPlusAlias` 与提取 `plusTag`（如 `dev`），并在缺少显式 `to` 时安全回退到所属账号地址。
3. **聚合与双视图分析**：
   - `scan(messages: [MessageSummary], accounts: [AccountInfo], statusOverrides: [String: ServiceMigrationStatus]) -> [ServiceAccountRecord]`
   - `groupByAlias(_ records: [ServiceAccountRecord]) -> [AliasExposureBucket]`
   - `summarize(_ records: [ServiceAccountRecord]) -> ServiceFootprintSummary`（计算盘点完成率 `completionRatio = (keep + migrate + close) / total`）
4. **导出能力**：
   - `exportMarkdownChecklist(_ records: [ServiceAccountRecord], localeCode: String) -> String`（输出按分类分组、带 `- [ ]` / `- [x]` 的迁移核对表与 `plume://message/<id>` 深度链接）；
   - `exportCSV(_ records: [ServiceAccountRecord]) -> String`（RFC 4180 + 防公式注入）。
5. **Demo 展示样本（`demoShowcaseRecords(nowTs:localeCode:)`）**：在 `--demo` 且真实扫描结果为空/不足时提供 8 个高拟真中英混合服务（GitHub、Cloudflare、OpenAI、Stripe、Notion、Linear、Vercel、招商银行/阿里云），横跨主邮箱与多个 `+tag` 别名（`+dev`、`+ai`、`+billing`、`+saas`），呈现完整的迁移进度与安全信号徽章。

### 2.3 本地状态持久化（`ServiceFootprintStore.swift`）
- 仅持久化 `[serviceDomain: ServiceMigrationStatus]` 与最近盘点时间戳；
- 支持注入自定义 `UserDefaults`，`--demo` 模式下强制纯内存隔离，绝不污染真实偏好。

### 2.4 EN / ZH-Hans 100% 双语键对齐（`ServiceFootprintL10n.swift`）
- 覆盖标题、双视图模式、8 大分类、4 种迁移状态、别名矩阵、KPI、导出按钮、操作反馈与空态文案。

### 2.5 原生 SwiftUI Atelier 界面
1. **`ServiceFootprintAtlasSheetView.swift`**：820×580 资产盘点工坊弹窗：
   - 顶部 KPI 条（已发现服务 / 暴露邮箱与别名 / 含安全与 2FA 信号 / 待迁移或注销）+ 盘点完成率进度微条；
   - 双视图分段切换：**按服务 / By Service** 与 **按别名 / By Alias**；
   - 分类筛选胶囊 + 状态切换（全部 / 待盘点 / 保留 / 待迁移 / 计划注销）+ 搜索框；
   - 「按服务」行卡片：服务名与域、分类徽章、绑定邮箱/`+tag` 胶囊、最后活动时间、安全/重置密码徽章、状态分段选择（保留 / 待迁移 / 注销）、一键 **复制别名** 与 **定位最新邮件**；
   - 「按别名」视图：分组卡片展示每个邮箱/`+tag` 关联了哪些服务、风险聚焦提示，支持一键复制该别名下的全部待迁移清单；
   - 底部导出栏：**复制 Markdown 迁移清单**、**导出 CSV**（`NSSavePanel`）。
2. **`ServiceFootprintSettingsCardView.swift`**：紧致设置页入口卡片，复用 `SettingsSectionCard` 与 `SettingsActionButtonStyle`，显示发现的服务数、别名数及盘点进度胶囊，点击打开工坊弹窗。
3. **宿主最小增量接线（未占用，行数充裕）**：
   - `SettingsView+Accounts.swift`（当前 707 行，增量 ≤ 18 行）：在 `OutOfOfficeSettingsCard` 下方新增 `ServiceFootprintSettingsCardView` 及对应 `.sheet`（保持所有原有功能与布局不变）。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates、SQLite schema 或 daemon RPC；
- 不自动联网查询外部 HIBP 或服务商 API（100% 本地扫描）；
- 不触碰 `TempMailView.swift`、`SettingsView+Rules.swift`、`SecurityAuditCardView.swift` 或任何在途/排队文件。

## 4. 验证标准
- `ServiceFootprintTests.swift` 覆盖：8 类服务分类、强账号信号识别与纯营销/Newsletter 防误报、多级子域与双段 TLD（`.co.uk`/`.com.cn`）归一化、`+tag` 别名解析与按别名分组、`ServiceFootprintStore` 持久化与 `--demo` 隔离、CSV/Markdown 迁移清单导出转义、EN/ZH L10n 键对称性。
- `bash scripts/check-file-lines.sh` 全绿（所有生产文件 ≤ 800 行，测试 ≤ 1,000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter ServiceFootprintTests` 全绿。
