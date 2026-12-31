# 原生联系人与 VIP 通讯录管理中心（Contacts & VIP Directory + vCard/CSV Portability）

## 1. 背景与痛点
Plume Mail 已经在写信自动补全中维护了 `ContactAutocompleteStore`，在引擎侧维护了 `vip_senders` 与 Split Inbox VIP 分栏，但目前缺少一个统一的「联系人与 VIP 通讯录管理中心」：
1. **无法提前添加 VIP**：用户必须等待对方先发来一封邮件，再点开发件人卡片才能标为 VIP，无法提前把重要客户、面试官或家人加入 VIP 白名单；
2. **常用联系人黑盒化**：自动收集的联系人无法集中浏览、搜索、置顶、修改显示名或删除误录入的错误地址；
3. **缺少标准格式迁移能力**：从 Apple Mail / Gmail / Outlook 迁移而来的用户无法通过标准 vCard (`.vcf`) 或 CSV 导入/导出联系人。

## 2. 目标与非目标
### 目标
- **统一联系人与 VIP 目录模型**（`ContactsDirectoryModels.swift`）：
  - 合并 `ContactSuggestion` 与当前 `vipSenders` 集合，生成 `DirectoryContactRecord`（含邮箱、显示名、往来频次、最近联系时间、是否 VIP、是否置顶、来源）；
  - 支持分段筛选（`All` / `VIP` / `Pinned`）、即时关键词搜索（姓名/邮箱/域名）与排序（`Most Frequent` / `Recent` / `Name`）。
- **零第三方依赖 vCard (`.vcf`) & CSV 导入/导出编解码器**：
  - 支持 RFC 6350/3.0 vCard（解析 `BEGIN:VCARD`、`FN:`、`EMAIL` 多行与属性参数）导出与导入；
  - 支持 RFC 4180 CSV（含表头 `name,email,vip,pinned` 与防电子表格公式注入转义 `= + - @`）导出与导入；
  - 严格邮箱合法性校验、大小写归一化去重与导入结果统计（新增/更新/跳过无效行数）。
- **增强 `ContactAutocompleteStore.swift` CRUD API**：
  - 新增线程安全的 `allContacts()`、`upsertManualContact(email:displayName:isPinned:)`、`setPinned(email:isPinned:)`、`removeContact(email:)`、`importContacts(_:)` 及 `--demo` 默认演示联系人填充（仅在 `--demo` 且为空时生效，绝不污染真实数据）。
- **Atelier 原生通讯录管理弹窗（`ContactsDirectorySheetView.swift`）**：
  - 从 **设置 → 账号**（`SettingsView+Accounts.swift`）新增紧凑的「联系人与 VIP 通讯录」入口卡片（展示当前联系人总数与 VIP 数量，点击打开独立 Sheet）；
  - 弹窗内支持：顶部搜索 + 分段筛选 + 排序、内联「快速添加联系人/VIP」表单（输入邮箱+姓名+直接勾选 VIP）、行内一键切换 VIP 星标（调用现有 `store.toggleVipSender`）、一键置顶/删除、一键发起写信或按 `from:<email>` 筛选邮件、以及底部/顶栏「导入 / 导出（`.vcf` / `.csv`）」按钮（通过 `NSOpenPanel` / `NSSavePanel`）。
- **EN / ZH-Hans 100% 键对齐**：独立 `ContactsDirectoryL10n.swift` 词典并由单测强制校验。

### 非目标
- 不新增 Rust 端联系人表或 CardDAV 协议同步（复用现有本地 `ContactAutocompleteStore` + 现有 `vip_senders` RPC）。
- 不修改 `AppStore.swift`、`SidebarView.swift` 或 `CommandPaletteView`（严格保持与其他在途/规划票零重叠）。

## 3. 核心设计

### 3.1 数据模型与编解码（`ContactsDirectoryModels.swift`）
- `ContactsDirectoryFilter: String, CaseIterable`：`.all`、`.vip`、`.pinned`
- `ContactsDirectorySort: String, CaseIterable`：`.frequency`、`.recent`、`.name`
- `DirectoryContactRecord: Identifiable, Equatable, Sendable`：合并 `ContactSuggestion` 与 `isVip: Bool`（若某邮箱仅在 `vipSenders` 中存在而不在 `ContactAutocompleteStore` 中，也自动合入列表，保证 VIP 不漏显）。
- `ContactsPortabilityCodec`：
  - `exportVCard(_ records: [DirectoryContactRecord]) -> String`
  - `parseVCard(_ text: String) -> ContactsImportPreview`
  - `exportCSV(_ records: [DirectoryContactRecord]) -> String`（对 `=`, `+`, `-`, `@` 开头的字段做安全前缀转义）
  - `parseCSV(_ text: String) -> ContactsImportPreview`
  - `ContactsImportPreview`: `{ valid: [ImportedContact], skippedCount: Int }`

### 3.2 UI 与文件行数控制
- `SettingsView+Accounts.swift` 当前 688 行，仅在底部增加约 30 行的紧凑入口卡片与 `.sheet(isPresented: $showContactsDirectory)` 绑定，完成后约 720 行（安全低于 800 行红线）。
- `ContactAutocompleteStore.swift` 当前 443 行，新增 CRUD 方法后约 520 行（安全低于 800 行红线）。
- `ContactsDirectorySheetView.swift` 为全新独立视图文件，控制在 450 行以内。

## 4. 验收标准
1. `ContactsDirectoryTests.swift` 覆盖：合并 VIP 与联系人去重、筛选与排序逻辑、vCard 3.0/4.0 往返编解码（含多邮箱与折叠行）、CSV 往返与公式注入防护、非法邮箱过滤、Store CRUD 与 `--demo` 隔离、EN/ZH 本地化键 100% 对齐。
2. `bash scripts/check-file-lines.sh` 全量通过。
3. `swift test --package-path apple --disable-xctest` 全量通过。
4. `bash scripts/build-macos-app.sh --fast --install` 与 Zero-Hijack `--demo --open-settings accounts` 英文浅色及中文深色截图经 `decision-gate ui-qa` 验收 PASS。
