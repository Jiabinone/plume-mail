# SaaS 订阅续费与免费试用倒计时雷达（SaaS Renewal & Trial Radar）

## 1. 背景与痛点
重度邮箱用户、独立开发者与企业管理者经常在收件箱里错过关键扣费节点：即将自动扣费的年度 SaaS 续费、域名续期、3 天内到期的免费试用，以及团队内重复购买的多份订阅。
Plume Mail 现有能力中：
- `SubscriptionHubView` 仅聚焦于 Newsletter 退订与长文阅读流；
- `ReceiptExpenseLedgerSheetView` 仅统计历史一次性 PDF 票据的报销 CSV；
- `TrackersHubSheetView` 仅聚合快递、航班/高铁与单笔账单。

目前缺少一套面向**经常性订阅、自动续费倒计时、试用到期预警与多币种月度/年度 Burn Rate 估算**的原生雷达。

## 2. 目标
1. **零 Token 本地确定性识别引擎 (`RenewalRadarEngine`)**：基于中英双语关键词、周期规则与金额/日期正则，从邮件摘要 (`MessageSummary`) 与已索引附件 (`IndexedAttachmentItem`) 中识别：
   - 周期类型：`monthly` / `quarterly` / `annual` / `trialEnding` / `domainRenewal`；
   - 关键状态：`urgent`（≤ 3 天或试用到期）、`upcoming`（4–14 天）、`active`（> 14 天或周期扣费）、`duplicateRisk`（同商户/域名短周期出现多次扣费或不同账号重复订阅）、`cancelled` / `reviewed`（用户人工标记）。
2. **严格多币种分离统计**：绝不将 USD 与 CNY/EUR/GBP 盲目相加；按币种独立计算 **预估月度 Burn Rate（`monthlyEquivalent`）** 与 **预估年度成本（`annualEquivalent`）**（月付 × 12、季付 × 4、年付 ÷ 12），仅纳入未取消、非试用已转正或启用状态的订阅条目。
3. **本地持久化状态覆盖 (`RenewalRadarStore`)**：按 `PLUME_HOME` 与 `--demo` 隔离路径存储 `renewal-radar-overrides.json`，支持用户标记「已处理/已续订」「已取消」「忽略/隐藏」及重置覆盖；数据原子写入。
4. **独立 Atelier 风格工坊弹窗 (`RenewalRadarSheetView`)**：
   - 在 `ReceiptExpenseLedgerSheetView` 顶部操作栏新增紧凑单行按钮「续费雷达 / Renewals」（`.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`，防止中英文换行错位），以 `.sheet` 打开 880×600 工坊；
   - 顶部 KPI 条：紧急/试用预警数、14 天内续费数、疑似重复订阅数、多币种月/年 Burn Rate；
   - 筛选与搜索：状态胶囊（全部 / 紧急与试用 / 即将续费 / 周期活跃 / 重复风险 / 已处理）、周期筛选与关键词搜索；
   - 条目卡片：商户/服务名、周期徽章、倒计时天数（高亮 ≤3 天红色、≤14 天琥珀色）、金额与币种、源邮件主题与日期、快捷操作（跳转原邮件 `store.openMessageInInbox(id:)`、复制取消/询价邮件草稿到剪贴板、切换已取消/已处理/隐藏）；
   - 底部导出：复制 Markdown 续费清单报告、导出 RFC 4180 CSV 文件（含 UTF-8 BOM 防 Excel 乱码）。
5. **开箱即用 `--demo` 演示数据**：在 `store.isDemoMode || store.launchDemoMode` 时提供真实的中英混合 SaaS 续费场景（如 Cursor Pro 年付续费 5 天后、Figma Organization 免费试用 2 天后到期、Cloudflare 域名续期 11 天后、ChatGPT Plus 月付、AWS 月度账单、Linear 疑似重复席位扣费），确保 Zero-Hijack 视觉 QA 与用户试玩即可看到完整层次。
6. **双语本地化 (`RenewalRadarL10n`)**：独立维护 `en` 与 `zh-Hans` 字符串字典，零修改共享 `Localizable.strings`，由单元测试断言双语键集合 100% 一致。

## 3. 非目标（Non-Goals）
- 不新增或修改任何 Rust daemon RPC、SQLite schema 或 `plume-core` 模型；
- 不自动向商户发送退订邮件（仅复制取消信草稿文本）；
- 不接入第三方汇率 API 进行跨币种换算；
- 不修改 `SidebarView+Sections.swift`、`MessageDetailView.swift`、`ComposeWindowView.swift`。

## 4. 关键边界与技术约束
- 严禁引入任何第三方 Swift 依赖；
- `ReceiptExpenseLedgerSheetView.swift` 当前 715 行，本次仅做 ≤ 25 行最小接线（`@State`、顶部按钮、`.sheet`），确保改动后严格 ≤ 745 行（< 800 红线）；
- 所有新建生产 `.swift` 文件 ≤ 800 行，测试文件 ≤ 1,000 行；
- `RenewalRadarStore` 在 `--demo` 模式下使用独立临时目录，不得污染用户真实 `Application Support/PlumeMail`。
- CSV 导出遵循 RFC 4180（转义引号、逗号、换行，并对 `=`, `+`, `-`, `@` 开头的公式注入风险单元格进行安全防护）。
