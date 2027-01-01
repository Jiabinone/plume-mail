# Ticket: service-account-footprint-atlas-01 — 跨收件箱注册服务与邮箱别名资产盘点台

- **Spec**: `docs/specs/service-account-footprint-atlas.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--open-settings accounts`

## 任务目标
端到端交付 Plume Mail 的纯本地「注册服务与邮箱别名资产盘点台」：从收件箱识别注册/验证/2FA/密码重置信号，归一化服务主域名与 `me+tag@domain.com` 别名暴露关系，支持双视图（按服务 / 按别名）与迁移状态（保留 / 待迁移 / 计划注销）持久化追踪，并支持 Markdown 迁移清单与 RFC 4180 CSV 导出。

## Owned Paths（严格限定，禁止越界）
- `apple/Sources/PlumeModels/ServiceFootprintModels.swift`
- `apple/Sources/PlumeModels/ServiceFootprintEngine.swift`
- `apple/Sources/PlumeModels/ServiceFootprintStore.swift`
- `apple/Sources/PlumeModels/ServiceFootprintL10n.swift`
- `apple/Sources/PlumeApp/Views/ServiceFootprintAtlasSheetView.swift`
- `apple/Sources/PlumeApp/Views/ServiceFootprintSettingsCardView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift`（当前 707 行，最小接线 ≤ 18 行）
- `apple/Tests/PlumeModelsTests/ServiceFootprintTests.swift`

## 实现步骤
1. 新建 `ServiceFootprintModels.swift`：定义 `ServiceCategory`、`ServiceMigrationStatus`、`ServiceAccountRecord`、`AliasExposureBucket`、`ServiceFootprintSummary`。
2. 新建 `ServiceFootprintEngine.swift`：
   - 实现中英双语注册/验证/登录/2FA/重置密码信号识别（严防普通营销/周报误报）；
   - 实现多级通知子域与双段 TLD（`.co.uk`/`.com.cn`）主域名归一化与品牌名美化；
   - 实现 `to` 地址中 `+tag` 别名提取、`groupByAlias` 与 `summarize`；
   - 实现 Markdown 迁移核对表与 RFC 4180 CSV（含公式注入防护）导出；
   - 提供 8 条中英混合 `demoShowcaseRecords(nowTs:localeCode:)`。
3. 新建 `ServiceFootprintStore.swift`：管理 `[serviceDomain: ServiceMigrationStatus]` 持久化，支持注入 `UserDefaults` 与 `--demo` 纯内存隔离。
4. 新建 `ServiceFootprintL10n.swift`：确保 `en` 与 `zh-Hans` 键值 100% 对齐。
5. 新建 `ServiceFootprintAtlasSheetView.swift`（820×580 Atelier 弹窗）：KPI 条 + 盘点进度条、按服务 / 按别名双视图切换、分类与状态筛选、搜索、一键切换迁移状态、复制别名、定位原邮件、导出 Markdown 与 CSV。
6. 新建 `ServiceFootprintSettingsCardView.swift`：复用 `SettingsSectionCard` 与 `SettingsActionButtonStyle`，描述文案使用 `.fixedSize(horizontal: false, vertical: true)` 防截断。
7. 最小接线 `SettingsView+Accounts.swift`：添加 `@State private var showServiceFootprintAtlas = false`，在 `OutOfOfficeSettingsCard` 下方挂卡片与 `.sheet`。
8. 编写 `ServiceFootprintTests.swift` 覆盖所有识别/防误报/域归一化/别名聚合/导出/Store 隔离/L10n 对称断言。

## 硬性约束与红线
- 零第三方 Swift 依赖包；不修改 Rust 代码、`ContactsDirectorySheetView.swift`、`SenderDossierPopover.swift` 或任何占用文件；
- `SettingsView+Accounts.swift` 改动后必须严格 ≤ 730 行（< 800 红线）；
- 不留假按钮或未实现分支。

## 验收命令
- `bash scripts/check-file-lines.sh`
- `swift build --package-path apple`
- `swift test --package-path apple --disable-xctest --filter ServiceFootprintTests`
