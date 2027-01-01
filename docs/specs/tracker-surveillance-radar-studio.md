# Spec: 追踪像素网络归因透视与隐私监控排行榜工坊 (`tracker-surveillance-radar-studio`)

## 1. 背景与痛点
Plume Mail 的 Rust 后端已经在 SQLite 表 `message_tracker_stats` 中持久化了每封邮件拦截到的追踪像素次数与追踪域名（`PrivacyShieldStats.topTrackerHosts`），但目前 `PrivacyPolicyDashboardView.swift` 仅展示一个平铺的原始域名列表（如 `u1234.ct.sendgrid.net`），缺乏：
- **追踪厂商与用途归因**（用户看不懂随机子域背后是 SendGrid、Klaviyo、HubSpot、Mailchimp、Yesware、Streak、Mixpanel 还是广告再营销网络）；
- **整体隐私暴露评级（A–F）与分类占比视图**；
- **一键域名策略治理**（直接将高频追踪域名设为拦截/可疑/信任并调用现有 `upsertDomainPolicy` RPC 落库）；
- **隐私审计报告导出**（RFC 4180 CSV / Markdown）。

## 2. 核心设计（100% 本地零依赖，直连现有 `PrivacyShieldStats` & `upsertDomainPolicy` RPC）
### 2.1 数据模型（`TrackerRadarModels.swift`）
- `TrackerVendorCategory`（`String`, `CaseIterable`, `Codable`, `Sendable`）：
  - `.espDelivery`（邮件投递/简报平台：SendGrid, Mailgun, Postmark, SparkPost, Amazon SES, Brevo）
  - `.marketingAutomation`（营销自动化：Mailchimp/Mandrill, Klaviyo, Braze, HubSpot, Marketo, Salesforce/Pardot, Customer.io, ActiveCampaign, Drip, Campaign Monitor, Constant Contact, ConvertKit, Substack, Beehiiv, Intercom）
  - `.salesSpyPixel`（销售开信偷窥像素：Yesware, Streak, Mailtrack, Mixmax, Apollo, Outreach, Salesloft, Superhuman）
  - `.analyticsAd`（分析与广告再营销：Mixpanel, Amplitude, Segment, Litmus, Google Analytics, Meta/Facebook Pixel, DoubleClick, Criteo, LiveIntent, PowerInbox）
  - `.unknown`（未知/自建追踪域）
- `TrackerVendorRisk`: `.low` / `.medium` / `.high`（其中 `.salesSpyPixel` 与 `.analyticsAd` 默认 `.high`）
- `TrackerExposureGrade`: `.a` / `.b` / `.c` / `.d` / `.f`
- `AttributedTrackerHost`: `{ host, vendorName, category, risk, blockedCount, messageCount, shareRatio, currentPolicyLevel }`
- `TrackerVendorRollup`: `{ vendorName, category, risk, blockedCount, hostCount, messageCount, shareRatio }`
- `TrackerRadarReport`: `{ totalTrackersBlocked, messagesScanned, messagesWithTrackers, exposureRate, uniqueNetworks, grade, hosts, vendorRollups, categoryCounts, isDemoSample }`

### 2.2 纯确定性归因与评级引擎（`TrackerRadarEngine.swift`）
- 内置 45+ 常见真实追踪域名后缀规则库（全部小写规范化）；
- **安全子域边界匹配（防伪造仿冒）**：仅当 `host == suffix || host.hasSuffix("." + suffix)` 时命中，严禁 `evil-sendgrid.net` 误判为 SendGrid；支持匹配 `ct.sendgrid.net`、`list-manage.com`、`trk.klaviyomail.com` 等多级子域；
- **A–F 隐私暴露评级（`computeGrade`）**：基于受追踪邮件占比、高风险销售偷窥像素命中权重与拦截总量确定性计算；
- **策略状态合并**：按 `domain_lookup_candidates` 同级逻辑将现有 `DomainTrustPolicy` 列表回填至每行追踪域名，高亮已拦截/可疑/信任状态；
- **筛选与导出**：支持按 `TrackerVendorCategory` 与关键词实时筛选；支持 `exportMarkdown(report:localeCode:)` 与 RFC 4180 `exportCSV(report:)`；
- **Demo 样本数据**：`demoShowcaseStats()` 在 `--demo` 且后端返回空追踪列表时提供逼真的多厂商追踪样本（SendGrid, Mailchimp, Klaviyo, HubSpot, Yesware, LiveIntent, 自建子域），确保 `Settings -> Privacy` 立刻具备完整可测演示体验。

### 2.3 EN / ZH-Hans 100% 双语键对齐（`TrackerRadarL10n.swift`）
- 覆盖厂商类别、风险徽章、A–F 评级说明、工坊 KPI、筛选栏、治理按钮（拦截/可疑/信任/移除策略）、导出反馈与空态文案。

### 2.4 原生 SwiftUI Atelier 界面
1. **`TrackerRadarSheetView.swift`**：780×580 隐私追踪透视工坊弹窗：
   - 顶部 KPI 条（已拦截像素、受检邮件占比、A–F 暴露评级徽章、识别网络数）；
   - 厂商类别分布横条 + 搜索框 + 「按域名 / 按厂商」双视图切换；
   - 每行显示归因厂商徽章、风险等级、命中次数与占比微条、当前域名策略胶囊，以及一键 **拦截 / 可疑 / 信任** 按钮（直接复用父级传入的 `onApplyDomainPolicy` 回调调用真实 `upsertDomainPolicy` RPC 并刷新）+ **复制域名**；
   - 底部导出栏：**复制 Markdown 报告** / **导出 CSV**。
2. **`PrivacyPolicyDashboardView.swift`（当前 561 行，最小增量接线）**：
   - 在 `topTrackerHosts` 区块标题栏右侧新增紧凑「透视工坊 / Inspect」按钮打开 `TrackerRadarSheetView`；
   - 在现有 `trackerHostRow` 中内联显示归因厂商短徽章（零多余网络开销）；
   - 当 `--demo` 且 `stats.topTrackerHosts.isEmpty` 时安全展示 `TrackerRadarEngine.demoShowcaseStats()`。

## 3. 非目标（Non-Goals）
- 不修改 Rust crates 或 SQLite schema（复用现有 `privacyShieldStats` 与 `upsertDomainPolicy` RPC）；
- 不发起任何外部 DNS / Whois / 追踪数据库联网请求；
- 不修改 `SettingsView+ConnectionPrivacy.swift`。

## 4. 验证标准
- `TrackerRadarTests.swift` 覆盖：45+ 规则代表域名归因、反仿冒子域边界（`evil-sendgrid.net` / `notmailchimp.com` 不误匹配）、A–F 评级边界、厂商聚合总量不虚增、策略回填优先级（精确域 > 父域）、CSV/Markdown 转义、EN/ZH L10n 键集 100% 对齐。
- `bash scripts/check-file-lines.sh` 全绿（`PrivacyPolicyDashboardView.swift` ≤ 800 行）。
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter TrackerRadarTests` 全绿。