# Spec: 跨收件箱明文凭据与敏感密钥泄漏巡检台 (`inbox-credential-leak-radar`)

## 1. 背景与痛点
Plume Mail 已具备单封邮件隐私脱敏分享（`privacy-redacted-share-and-forward`）与 SPF/DKIM/DMARC/Punycode 安全审计中心（`privacy-security-audit-center`），但重度开发者、创始人与团队仍面临一个高频高危盲区：**历史收件箱与已发送邮件中长期潜伏着未轮换的明文凭据**——如 OpenAI/Anthropic API Key（`sk-...`）、GitHub PAT（`ghp_...`、`github_pat_...`）、AWS Access Key（`AKIA...`）、Stripe Live Key（`sk_live_...`）、Slack Bot Token（`xoxb-...`）、SendGrid Key（`SG....`）、PEM 私钥（`-----BEGIN ... PRIVATE KEY-----`）、内嵌口令的数据库连接串（`postgres://user:pass@...` / `mysql://` / `mongodb+srv://` / `redis://`）、JWT / Bearer Token 以及 2FA 备用恢复码清单。

用户目前必须手动逐封点开脱敏菜单才能发现风险，缺少**跨收件箱主动扫描 + 零明文指纹轮换台账 + 一键治理**闭环。

## 2. 核心设计（100% 本地零依赖、零明文驻留）
### 2.1 数据模型（`CredentialLeakModels.swift`）
- `CredentialLeakCategory`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.apiKey`（OpenAI / Anthropic / Stripe Live / SendGrid / Slack / GitHub Token）
  - `.cloudAccessKey`（AWS `AKIA`/`ASIA` 等云访问密钥）
  - `.privateKey`（PEM 私钥块 `RSA`/`EC`/`OPENSSH`/`PRIVATE KEY`）
  - `.connectionString`（带用户名与密码的 `postgres://`、`mysql://`、`mongodb(+srv)://`、`redis://` DSN）
  - `.bearerOrJwt`（`Bearer <token>` 与标准三段式 JWT `eyJ...`）
  - `.recoveryCodes`（上下文包含 `backup code` / `recovery code` / `备用验证码` / `恢复码` 的多码块）
- `CredentialLeakSeverity`: `.critical` / `.high` / `.medium`
- `CredentialLeakStatus`: `.active` / `.rotated` / `.dismissed`
- `CredentialLeakFinding`: `{ fingerprint, messageId, accountId, folderPath, subject, senderAddr, receivedAtTs, category, severity, providerLabel, maskedPreview, matchLocation, status, isDemoSample }`
  - **安全铁律**：结构体**绝不保存原始明文密钥**；`fingerprint` 使用 `CryptoKit.SHA256` 对 `messageId + ":" + category + ":" + normalizedMatch` 计算十六进制前缀（前 16–32 位），`maskedPreview` 仅保留类型前缀与末 4 位（如 `sk-proj-••••9a2f`、`postgres://app:••••@db.prod.internal:5432`）。
- `CredentialLeakSummary`: `{ totalCount, criticalCount, highCount, mediumCount, activeCount, rotatedCount, dismissedCount, affectedMessageCount }`
- `CredentialLeakExportFormat`: `.markdown` / `.csv`

### 2.2 纯确定性扫描引擎（`CredentialLeakEngine.swift`）
- **严格零误报护栏**：
  - 过滤常见占位符与示例代码（`YOUR_API_KEY`、`example`、`placeholder`、`changeme`、`xxxx`、`0000`、`****`、过短随机串）；
  - 私钥块仅匹配 `PRIVATE KEY`（忽略公钥 `PUBLIC KEY`）；
  - 数据库 DSN 要求 `scheme://user:password@host` 中 `password` 非空且不为占位符（`password` / `<pass>` / `***`）；
  - 恢复码需同时命中中英文恢复码上下文词与 ≥ 2 组短码特征，避免将普通订单号误报。
- **跨邮件扫描与去重**：支持 `scanMessages(_ messages: [MessageSummary], bodiesByMessageId: [String: String], states: [String: CredentialLeakStatus])`；同一邮件内同一指纹仅保留一条高优先级结果，并支持深度扫描回调传入通过既有 `readMessage` RPC 拉取的正文。
- **安全导出**：`exportMarkdown` 与 RFC 4180 `exportCSV` 仅输出脱敏预览、指纹前缀、主题、发件人与状态，保证报告可安全粘贴给安全团队或合规归档（并附带 `plume://message/<id>` 深度链接）。
- **Demo 演示样本**：`demoShowcaseFindings(nowTs:localeCode:)` 在 `--demo` 且真实扫描为空时提供 5 条高拟真脱敏样本（Stripe `sk_live_••••7f4c`、AWS `AKIA••••MPLE`、Postgres DSN、GitHub `ghp_••••8e1a`、2FA 恢复码清单），确保开箱即可完整体验与视觉验收。

### 2.3 本地指纹状态持久化（`CredentialLeakStore.swift`）
- 仅持久化 `[fingerprint: CredentialLeakStatus]` 与最近扫描时间戳（零明文密钥落盘）；
- 支持注入自定义 `UserDefaults`，`--demo` 模式下强制纯内存隔离，绝不污染真实偏好。

### 2.4 EN / ZH-Hans 100% 双语键对齐（`CredentialLeakL10n.swift`）
- 覆盖标题、风险等级徽章、6 大密钥类别、状态筛选、操作按钮（标记已轮换 / 忽略 / 恢复待处理 / 定位原邮件 / 深度扫描 / 复制脱敏报告 / 导出 CSV）、安全提示横幅与空态文案。

### 2.5 原生 SwiftUI Atelier 界面
1. **`CredentialLeakRadarSheetView.swift`**：780×560 跨收件箱密钥泄漏巡检工坊弹窗：
   - 顶部安全提示横幅（强调 100% 本地扫描、仅显示脱敏指纹）+ KPI 概览条（危急 / 高危 / 待处理 / 已轮换 / 涉及邮件数）；
   - 类别筛选胶囊 + 状态切换（待处理 / 已轮换 / 忽略 / 全部）+ 搜索框；
   - 行卡片展示风险徽章、供应商标签、等宽脱敏预览、邮件主题与发件人，并提供一键 **标记已轮换**、**忽略/恢复**、**定位原邮件**（调用 `onOpenMessage` 并关闭弹窗）、**复制脱敏摘要**；
   - 顶部「深度扫描正文 / Deep Scan」按钮（异步批量拉取当前列表前 30 封邮件正文做全量检测，支持进度展示与取消）；
   - 底部导出栏：**复制 Markdown 报告** / **导出 CSV**（`NSSavePanel`）。
2. **`SecurityAuditCardView.swift`（当前 509 行，最小增量接线）**：
   - 保持现有 `SecurityAuditCardView` 公共初始化签名不变；
   - 在 `headerRow` 操作区新增紧凑「密钥巡检 / Secret Radar」按钮，点击打开 `CredentialLeakRadarSheetView(store: store, onOpenMessage: onOpenMessage)`；
   - 不触碰已占用的 `PrivacyPolicyDashboardView.swift`。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates、SQLite schema 或 daemon RPC；
- 不触碰 `PrivacyPolicyDashboardView.swift`、`MessageDetailView.swift` 或任何占用文件；
- 不引入任何第三方 Swift 依赖包，不发起任何联网请求，不在内存/磁盘/报告中保留未脱敏密钥明文。

## 4. 验证标准
- `CredentialLeakTests.swift` 覆盖：6 大类别正例命中（OpenAI/Stripe/GitHub/AWS/PEM 私钥/Postgres DSN/JWT/恢复码）、占位符与公钥反例防误报、脱敏掩码绝不包含原始密钥子串、SHA-256 指纹稳定去重、`CredentialLeakStore` 持久化与 `--demo` 隔离、CSV/Markdown 导出零明文泄露与 EN/ZH L10n 键对称性。
- `bash scripts/check-file-lines.sh` 全绿（所有生产文件 ≤ 800 行，测试 ≤ 1,000 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter CredentialLeakTests` 全绿。