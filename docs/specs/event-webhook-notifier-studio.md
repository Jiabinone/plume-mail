# Spec: 实时出站 Webhook 与多通道告警推送工坊 (`event-webhook-notifier-studio`)

## 1. 背景与痛点
Plume Mail 现有 `notification-rules-matrix-01` 仅控制本机 macOS 系统通知中心横幅，仓库内**尚无任何出站 Webhook 或外部推送通道集成**。重度用户、独立开发者与创始人普遍有跨设备即时告警需求：
- VIP 客户或投资人来信 → 立即推送到手机（Bark / ntfy）或团队 Slack / Discord 频道；
- 收到 GitHub / 云服务 / 银行 OTP 验证码 → 推送到 Bark / Telegram 桥接或个人自动化服务（支持 OTP 脱敏开关）；
- 命中特定账号、分类、发件人域名或关键词（如 `incident`、`P0`、`发票`、`alert`）→ 发送带 HMAC-SHA256 签名的 JSON Webhook 到 n8n / Zapier / 自建服务。

本票在不引入任何第三方依赖、不修改 Rust 引擎的前提下，构建一套**安全可控（SSRF 防护 + HMAC-SHA256 签名 + 默认隐私脱敏 + 速率限制）、100% `--demo` 零外发隔离**的出站 Webhook 与多通道推送工坊。

## 2. 核心设计（纯 Swift Foundation + CryptoKit + SwiftUI）
### 2.1 数据模型（`WebhookNotifierModels.swift`）
- `WebhookChannelKind`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.genericJson`（通用 JSON + 可选 HMAC-SHA256 签名）
  - `.slack`（Slack Incoming Webhook `{ "text": ... }`）
  - `.discord`（Discord Webhook `{ "content": ... }`）
  - `.bark`（Bark iOS 推送 `{ "title": ..., "body": ..., "group": "Plume Mail", "url": "plume://..." }`）
  - `.ntfy`（ntfy 推送，UTF-8 纯文本正文 + `Title` / `Tags` / `Priority` / `Click` 请求头）
- `WebhookEventKind`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.newMessage`（常规新邮件）
  - `.vipMessage`（VIP 发件人来信）
  - `.otpDetected`（检测到验证码）
- `WebhookRule`（`Codable`, `Sendable`, `Identifiable`, `Equatable`）：
  - `id: String`
  - `name: String`
  - `enabled: Bool`
  - `channel: WebhookChannelKind`
  - `endpointUrl: String`
  - `allowInsecureLocalHttp: Bool`（默认 `false`；仅允许用户显式勾选后使用本机/局域网 `http://`）
  - `signingSecret: String`（仅用于 `.genericJson` 的 HMAC-SHA256 签名；UI 掩码展示，日志永不输出明文）
  - `events: Set<WebhookEventKind>`
  - `accountIds: Set<String>`（空表示全部账号）
  - `categories: Set<MailCategory>`（空表示全部分类）
  - `senderDomainFilter: String`（逗号分隔域名/地址片段，如 `stripe.com, github.com`）
  - `subjectKeywordFilter: String`（逗号分隔关键词，如 `P0, incident, 发票`）
  - `includeSnippet: Bool`（默认 `false`，遵循隐私优先）
  - `maskOtpCode: Bool`（默认 `true`，开启时将 `482910` 脱敏为 `48••••`）
  - `cooldownSeconds: Int`（默认 `10`，钳制 `0...3600`，防止同步风暴刷爆目标端点）
- `WebhookEventPayload`：结构化事件输入（`kind`, `messageId`, `accountId`, `senderName`, `senderAddress`, `subject`, `snippet`, `category`, `isVip`, `otpCode`, `otpService`, `timestamp`）
- `WebhookDeliveryRecord`：有界投递审计日志条目（`id`, `ruleId`, `ruleName`, `channel`, `eventKind`, `endpointHost`, `statusCode: Int?`, `latencyMs: Int`, `success: Bool`, `isSimulated: Bool`, `errorSummary: String?`, `attemptedAtTs: Int64`）
- `WebhookUrlValidationResult`：`.valid(URL)` / `.invalid(reasonKey: String)`

### 2.2 纯确定性规则匹配、SSRF 护栏与载荷渲染引擎（`WebhookNotifierEngine.swift`）
1. **严格 SSRF 与 URL 安全校验（`validateEndpointUrl(_ raw: String, allowInsecureLocalHttp: Bool) -> WebhookUrlValidationResult`）**：
   - 仅允许 `https`（或显式开启 `allowInsecureLocalHttp` 且主机属于 loopback / 私网 RFC1918：`localhost`、`127.0.0.1`、`::1`、`10.x`、`172.16-31.x`、`192.168.x`、`*.local` 时的 `http`）；
   - **一律拒绝**：非 `http/https` scheme（`file://`、`ftp://`、`javascript:` 等）、包含 embedded userinfo（`user:pass@host`）、云元数据地址（`169.254.169.254`、`metadata.google.internal`、`metadata.goog`）、空 host 或公网明文 `http://`；
   - `maskedEndpointHost` 仅用于日志与 UI 展示（剥离 query/token/path 敏感部分，防止 Bark device key 或 Slack secret token 在日志中泄漏）。
2. **规则匹配与冷却去重**：
   - `matchingRules(rules: [WebhookRule], event: WebhookEventPayload, lastSentByRuleId: [String: Int64], nowTs: Int64) -> [WebhookRule]`
   - 严格校验 `enabled`、事件类型（VIP 来信同时匹配 `.vipMessage` 与 `.newMessage`）、账号范围、分类范围、发件人/域名过滤（大小写不敏感）、主题关键词过滤（大小写不敏感）与冷却窗口。
3. **脱敏载荷与 HMAC-SHA256 签名**：
   - `buildRequest(rule: WebhookRule, event: WebhookEventPayload, nowTs: Int64) -> WebhookBuiltRequest?`
   - 当 `maskOtpCode == true` 时保留前 2 位并将剩余数字替换为 `•`；当 `includeSnippet == false` 时彻底省去 `snippet` 字段；
   - 当 `channel == .genericJson` 且 `signingSecret` 非空时，使用 `CryptoKit.HMAC<SHA256>` 计算 `timestamp + "." + bodyUTF8` 的小写十六进制摘要，设置 `X-Plume-Signature-256: sha256=<hex>`、`X-Plume-Timestamp`、`X-Plume-Event`；
   - 针对 `.slack` / `.discord` / `.bark` / `.ntfy` 输出各自兼容的标准 JSON/文本与 Header（`ntfy` 使用 `Title` / `Tags` / `Click: plume://message/<id>`），并在预览面板中实时可视化最终请求体。
4. **Demo 预置数据（`demoShowcaseRules()` / `demoShowcaseLogs(nowTs:)`）**：
   - 在 `--demo` 模式下预置 3 条典型规则（VIP 来信 → Bark、OTP 提醒 → ntfy 脱敏、P0 告警 → Generic HMAC JSON）与 4 条模拟投递记录，确保打开工坊即可完整体验预览与日志。

### 2.3 持久化与 `--demo` 零外发隔离（`WebhookNotifierStore.swift`）
- `UserDefaults` 存储规则与最多 100 条有界投递日志（不保存任何明文邮件正文，日志仅保存脱敏 `endpointHost` 与状态码/延迟）；
- 支持注入自定义 `UserDefaults` 供单元测试隔离；
- `--demo` 模式下强制纯内存状态，绝不污染真实偏好。

### 2.4 EN / ZH-Hans 100% 双语键对齐（`WebhookNotifierL10n.swift`）
- 覆盖标题、副标题、5 种通道名称、3 类事件徽章、URL 安全校验错误提示、隐私选项说明、实时载荷预览、测试 Ping、模拟模式提示、日志空态与无障碍标签。

### 2.5 发送服务与防风暴护栏（`WebhookNotifierService.swift`）
- 基于 `URLSession`（`timeoutIntervalForRequest = 10`）执行异步出站 POST；
- 使用 Actor/队列限制最大并发、维护 per-rule 冷却时间戳；
- **`--demo` 模式铁律**：当 `isDemo == true` 时，绝不发起任何真实网络请求，直接生成 `isSimulated: true`、`statusCode: 200` 的模拟投递记录返回，保证演示与自动化 UI 测试 100% 离线安全；
- `dispatchEvent(_:isDemo:)` 与 `sendTestPing(rule:localeCode:isDemo:)` 均自动写入有界投递日志。

### 2.6 原生 SwiftUI Atelier 界面与接线
1. **`WebhookNotifierSettingsCardView.swift`**：挂载在 `Settings → General` 的紧凑摘要卡片，显示已启用规则数、最近投递状态与「配置推送规则 / Configure Webhooks」按钮。
2. **`WebhookNotifierStudioSheetView.swift`**：780×580 双栏 Atelier 工坊弹窗（Tab：`Rules` 规则配置 + 实时载荷预览 / `Logs` 投递审计日志）：
   - 左侧规则列表（开关、通道图标、事件徽章、快速删除）；
   - 右侧编辑区：名称、通道选择预设、Endpoint URL + 实时 SSRF 校验徽章、本地 HTTP 允许开关、HMAC 密钥（`SecureField` + 掩码）、事件多选、账号/分类/域名/关键词过滤、隐私选项（包含摘要 / 脱敏 OTP）、冷却秒数；
   - 底部折叠/内联「载荷预览（Payload Preview）」与「发送测试 Ping / Send Test Ping」按钮（反馈 HTTP 状态码与延迟）；
   - 日志标签页展示有界投递记录（成功/失败/模拟徽章、状态码、耗时 ms、脱敏 Host、错误信息）与一键清空日志。
3. **`AppStore+Events.swift`**（当前 376 行，最小增量接线）：
   - 在 `.verificationCodeDetected(let record)` 中触发 `WebhookNotifierService.shared.dispatchEvent(...)`（`kind: .otpDetected`）；
   - 在 `.newMessage(let msg)` 中触发 `WebhookNotifierService.shared.dispatchEvent(...)`（VIP 来信使用 `.vipMessage`，常规使用 `.newMessage`）；
   - 严禁阻塞事件循环（内部 `Task` 异步执行）。
4. **`SettingsView+General.swift`**（当前 631 行，最小增量接线）：
   - 仅新增挂载 `WebhookNotifierSettingsCardView(store: store)`（不重构既有代码）。

## 3. 非目标（Non-Goals）
- 不修改任何 Rust crate、daemon RPC 或 SQLite schema；
- 不触碰 `NotificationRulesSectionView.swift`、`NotificationService.swift` 或任何在途占用文件；
- 不引入任何第三方 Swift 依赖包；不向真实 `UserDefaults` 或外部网络泄漏 `--demo` 数据或邮件正文。

## 4. 验证标准
- `apple/Tests/PlumeModelsTests/WebhookNotifierTests.swift` 覆盖：
  - SSRF URL 校验（接受 `https://`、允许 opt-in 本机 `http://localhost` / `192.168.x.x`、拒绝公网 `http://`、`file://`、userinfo、`169.254.169.254`、`metadata.google.internal`）；
  - `maskedEndpointHost` 脱敏不含 Bark key / query token；
  - 规则匹配（VIP 触发 `.vipMessage` & `.newMessage`、账号/分类/域名/关键词过滤、冷却去重）；
  - 5 种通道请求载荷与 `CryptoKit` HMAC-SHA256 签名验证；
  - `includeSnippet == false` 时无正文泄漏、`maskOtpCode == true` 时 OTP 正确脱敏；
  - `WebhookNotifierStore` 持久化与 `--demo` 纯内存隔离及 100 条日志裁剪；
  - `WebhookNotifierL10n` 100% EN / ZH-Hans 键与占位符对齐。
- `bash scripts/check-file-lines.sh` 全绿（所有生产文件 ≤ 800 行，测试文件 ≤ 1,000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter WebhookNotifierTests` 全绿。
