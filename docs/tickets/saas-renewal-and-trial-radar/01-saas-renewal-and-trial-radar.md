# Ticket: saas-renewal-and-trial-radar-01

## 交付范围
实现 **SaaS 订阅续费与免费试用倒计时雷达**，补齐 Plume Mail 在经常性 SaaS 费用、自动续费倒计时与试用到期预警上的产品空白。

## 所有权路径（owned_paths）
- `apple/Sources/PlumeModels/RenewalRadarModels.swift`（新建）
- `apple/Sources/PlumeModels/RenewalRadarEngine.swift`（新建）
- `apple/Sources/PlumeModels/RenewalRadarStore.swift`（新建）
- `apple/Sources/PlumeModels/RenewalRadarL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/RenewalRadarSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ReceiptExpenseLedgerSheetView.swift`（最小接线：≤ 25 行，现 715 行 → 改后必须 ≤ 745 行）
- `apple/Tests/PlumeModelsTests/RenewalRadarTests.swift`（新建）

## 详细实现要求
1. **模型 (`RenewalRadarModels.swift`)**
   - `RenewalCadence`: `monthly`, `quarterly`, `annual`, `trialEnding`, `domainRenewal`
   - `RenewalUrgency`: `urgent` (≤3d 或试用到期), `upcoming` (4...14d), `active` (>14d 或常规周期), `reviewed`, `cancelled`
   - `RenewalRadarFilter`: `all`, `urgentAndTrials`, `upcoming`, `active`, `duplicates`, `handled`
   - `RenewalRadarOverride`: `isReviewed`, `isCancelled`, `isDismissed`, `updatedAtTs`
   - `RenewalRadarItem`: `id`, `vendorName`, `planHint`, `amount`, `currency`, `cadence`, `renewalDateTs`, `daysUntilRenewal`, `isDuplicateSuspect`, `sourceMessageId`, `sourceSubject`, `sourceSender`, `sourceDateTs`, `sourceKind` (message/attachment), `isDemoItem`, `isReviewed`, `isCancelled`, `isDismissed`
   - `RenewalCurrencyBurnRate`: `currency`, `monthlyTotal`, `annualTotal`, `activeCount`
   - `RenewalRadarSummary`: `totalVisible`, `urgentCount`, `upcomingCount`, `duplicateCount`, `cancelledCount`, `burnRates: [RenewalCurrencyBurnRate]`

2. **引擎 (`RenewalRadarEngine.swift`)**
   - `detectItems(messages: [MessageSummary], attachments: [IndexedAttachmentItem], overrides: [String: RenewalRadarOverride], nowTs: Int64, includeDemoFallback: Bool, localeCode: String) -> [RenewalRadarItem]`
   - 中英双语识别：
     - 续费/扣费：`auto-renew`, `renewal`, `renews on`, `billing`, `subscription`, `membership`, `invoice`, `自动续费`, `续费`, `续期`, `账单`, `订阅`, `月付`, `年付`, `季付`, `扣费`
     - 试用到期：`trial ends`, `free trial`, `trial expiring`, `试用将于`, `试用期即将结束`, `试用到期`, `转为付费`
     - 域名续期：`domain renewal`, `域名续期`, `域名即将到期`
   - 周期与金额解析：支持 `USD/$`、`CNY/¥/￥`、`EUR/€`、`GBP/£` 及 `/mo`, `/yr`, `monthly`, `annual`, `quarterly`, `每月`, `每年`, `每季`；绝不跨币种相加。
   - 重复订阅检测：同归一化商户名在 35 天内出现 ≥ 2 条不同邮件/账号或同金额多笔记录（排除明确发票更正/取消邮件）时标记 `isDuplicateSuspect = true`。
   - 导出辅助：`exportMarkdown(items:summary:localeCode:)` 与 RFC 4180 安全 `exportCSV(items:localeCode:)`（转义引号/换行并防公式注入，带 UTF-8 BOM）；`cancellationDraft(for:localeCode:)` 生成礼貌中英文取消续费邮件模板。
   - 内置 `--demo` 样例集（6 条真实中英混合 SaaS 续费/试用/域名/重复扣费样本，仅在 `includeDemoFallback == true` 且扫描结果为空或追加演示时注入）。

3. **持久化 (`RenewalRadarStore.swift`)**
   - 参照 `EmailActionTaskStore` 的 `PLUME_HOME` / `--demo` / `Application Support/PlumeMail` 路径隔离规则，保存 `renewal-radar-overrides.json`。
   - 线程安全（`NSLock`）、原子写入（`.atomic`）。

4. **双语 (`RenewalRadarL10n.swift`)**
   - 提供 `string(_:localeCode:)` 与 `format(_:localeCode:_:)`，覆盖全部 UI、空态、筛选、周期、导出列头与提示文案，中英键集完全对称。

5. **UI (`RenewalRadarSheetView.swift` + `ReceiptExpenseLedgerSheetView.swift`)**
   - `ReceiptExpenseLedgerSheetView.swift` 的 `headerBar` 中 `reset_overrides` 按钮左侧添加紧凑按钮「续费雷达 / Renewals」（使用 `SettingsActionButtonStyle(variant: .secondary, compact: true)`，`.lineLimit(1)`，`.fixedSize(horizontal: true, vertical: false)`），通过 `.sheet(isPresented: $showRenewalRadar)` 打开。
   - `RenewalRadarSheetView` 使用 Plume Atelier 设计 Token（`palette.*`、`PlumeMetrics`、`PlumeTypography`、`PlumeMotion`），适配 Light/Dark 及 EN/ZH-Hans，所有操作按钮单行不换行。
   - 全部按钮真实可用：跳转原邮件（若为真实邮件则调用 `store.openMessageInInbox(id:)` 并 dismiss，demo 样例给出友好提示并可复制取消草稿）、标记已处理/已取消/隐藏、重置状态、复制取消信草稿、复制 Markdown、保存 CSV（`NSSavePanel`）。

6. **单元测试 (`RenewalRadarTests.swift`)**
   - EN/ZH 续费、试用到期、域名续期识别与周期归一化（月/季/年）
   - 多币种 Burn Rate 分离核算（USD 与 CNY 各自独立计算）
   - 重复订阅风险识别与已取消条目不计入 Burn Rate
   - 覆盖状态持久化读写与 `--demo` 路径隔离
   - RFC 4180 CSV 转义与公式注入防护、Markdown 报告输出
   - `RenewalRadarL10n` EN/ZH-Hans 键集 100% 一致性校验

## 验收标准
- `bash scripts/check-file-lines.sh` 通过（无超 800/1000 行文件）
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter RenewalRadarTests` 通过
- 不触碰任何被占用的 `owned_paths`
