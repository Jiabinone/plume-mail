# Ticket: signature-contact-harvester-01 — 邮件签名档智能名片提取与通讯录一键补全工坊

- **Spec**: `docs/specs/signature-contact-harvester.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--open-settings accounts`, `--view unified_inbox`

## 任务目标
端到端交付 Plume Mail 的纯本地「邮件签名档智能名片提取与通讯录补全工坊」：从邮件签名中确定性解析职位、公司、手机号、微信号、社交/官网链接与城市，支持差异合并进现有 `ContactAutocompleteStore`、在发件人速览浮层即时展示名片卡，并支持导出多联系人 RFC 6350 `.vcf` 与 RFC 4180 `.csv`。

## Owned Paths（严格限定，禁止越界）
- `apple/Sources/PlumeModels/SignatureHarvesterModels.swift`
- `apple/Sources/PlumeModels/SignatureHarvesterEngine.swift`
- `apple/Sources/PlumeModels/SignatureHarvesterStore.swift`
- `apple/Sources/PlumeModels/SignatureHarvesterL10n.swift`
- `apple/Sources/PlumeApp/Views/SignatureHarvesterSheetView.swift`
- `apple/Sources/PlumeApp/Views/SenderSignatureCardView.swift`
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift`（当前 609 行，最小接线 ≤ 22 行）
- `apple/Sources/PlumeApp/Views/SenderDossierPopover.swift`（当前 467 行，最小接线 ≤ 22 行）
- `apple/Tests/PlumeModelsTests/SignatureHarvesterTests.swift`

## 实现步骤
1. 新建 `SignatureHarvesterModels.swift`：定义 `HarvestedSocialPlatform`、`HarvestedSocialLink`、`HarvestedContactCard`、`SignatureHarvesterFilter`、`SignatureHarvesterSummary`。
2. 新建 `SignatureHarvesterEngine.swift`：
   - 实现引用剥离与中英文签名档切片（防正文/引用误报）；
   - 提取职位、公司、国际/+86 电话、微信、LinkedIn/GitHub/X/官网（过滤追踪/退订域名）、城市/地址并计算置信度；
   - 实现 `harvest(...)` 聚合与 `parseFromMessage(...)` 单封解析；
   - 实现 RFC 6350 `.vcf`（vCard 3.0，正确转义 `,`、`;`、`\`、`\n`）与 RFC 4180 `.csv`（含公式注入防护）导出；
   - 提供 5 张中英双语 `demoShowcaseCards(nowTs:localeCode:)`。
3. 新建 `SignatureHarvesterStore.swift`：管理 `mergedEmails`、`dismissedEmails` 与名片缓存，支持注入 `UserDefaults` 与 `--demo` 内存隔离。
4. 新建 `SignatureHarvesterL10n.swift`：确保 `en` 与 `zh-Hans` 键值 100% 完整对齐。
5. 新建 `SignatureHarvesterSheetView.swift`（780×560 Atelier 弹窗）：KPI 条、筛选胶囊、搜索、勾选批量操作、一键合并进 `contactStore.importContacts(...)`、复制/导出 `.vcf` 与 `.csv`、深度扫描正文（复用 `store.client.readMessage`）及定位原邮件。
6. 新建 `SenderSignatureCardView.swift`：紧凑内联名片卡片（职位/公司、电话一键复制、微信一键复制、社交链接、一键复制 vCard）。
7. 最小接线：
   - `ContactsDirectorySheetView.swift`：`headerBar` 新增紧凑「名片提取 / Harvest」按钮（`.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`），打开 `SignatureHarvesterSheetView` 并传入 `contactStore` 与 `onContactsChanged`；
   - `SenderDossierPopover.swift`：在 `SenderDossierIntelSectionView` 下方条件挂载 `SenderSignatureCardView`。
8. 编写 `SignatureHarvesterTests.swift` 覆盖所有解析、防误报、导出转义、持久化与 `--demo` 隔离、L10n 双语对称性断言。

## 硬性约束与红线
- 零第三方 Swift 依赖包；不修改 Rust 代码、`SettingsView+Accounts.swift` 或任何占用文件；
- 所有生产文件 ≤ 800 行，测试文件 ≤ 1,000 行；
- `SettingsActionButtonStyle` / 胶囊按钮保持 `.lineLimit(1)` 与 `.fixedSize()` 避免中英文不对称折行；
- 不留假按钮或未实现分支。

## 验收命令
- `bash scripts/check-file-lines.sh`
- `swift build --package-path apple`
- `swift test --package-path apple --disable-xctest --filter SignatureHarvesterTests`
