# 回复模板与快捷片段管理工坊（Reply Templates & Snippets Studio）

## 1. 背景与痛点
Plume Mail 后端早已具备完整的 `reply_templates` SQLite 表与 JSON-RPC 接口（`templates.list`、`templates.upsert`、`templates.delete`、`templates.record_use`），前端 `AppStore+Organization.swift` 也已封装 `saveReplyTemplate` / `deleteReplyTemplate` / `composeTemplateContext` / `recordReplyTemplateUsageInBackground`。
但目前用户**只能在写信/快捷回复栏附带的 320pt 窄 Popover (`ReplyTemplatesPopover`) 中增删改模板**，缺乏独立管理工坊：
- 没有分类（回复/跟进/致谢/会议/支持/自定义）、收藏置顶与使用频率排序；
- 没有 `{{变量}}` 快捷插入芯片与实时插值预览（使用 `ReplyTemplateRenderer` 或内建变量替换预览）；
- 没有一键复制模板、删除前二次确认、新手模板包导入与团队间 JSON 导入/导出；
- 在 Settings 中找不到集中管理入口（`ai-custom-prompts-library-01` 处理的是 AI Prompt，本票聚焦人类高频邮件回复模板与 `/slash` 片段，两者职责与文件完全正交）。

## 2. 目标与非目标
### 目标
- 新建 820×580 原生 Atelier 双栏管理工坊 `ReplyTemplatesStudioSheetView`：
  - **左侧栏**：统计摘要（模板总数、收藏数、累计使用次数）、分类筛选胶囊（All / Favorites / General / Follow-up / Meeting / Support / Gratitude）、排序菜单（Usage / Recently Updated / Title / Shortcut）、搜索框与可滚动模板列表（展示标题、`/shortcut` 胶囊、收藏星标、使用次数徽章）。
  - **右侧编辑与预览区**：标题、`/shortcut`（自动净化为 lowercase slug 并校验重名冲突）、分类选择器、收藏切换、正文编辑器、一键插入变量芯片（`{{first_name}}`、`{{name}}`、`{{email}}`、`{{date}}`、`{{my_name}}`、`{{subject}}`）、实时渲染预览卡片（可填入示例上下文验证输出），以及保存 / 复制副本 / 删除（含确认弹层）。
  - **工具栏**：新建模板、安装新手精选包（中英文自适应，按 `/shortcut` 去重不覆盖用户现有模板）、导出 JSON、导入 JSON（先预览冲突与新增数，再确认导入）。
- 零 Rust Schema 变更：核心 `title`、`shortcut`、`body` 经由既有 `store.saveReplyTemplate` / `store.deleteReplyTemplate` RPC 同步持久化；扩展元信息（分类、收藏、自定义标签）保存在独立的本地 sidecar `ReplyTemplatesStudioStore`（JSON 文件，严格区分 `--demo` 与正式环境路径，绝不污染真实数据）。
- 两个干净入口：
  1. `SettingsView+General.swift`（当前 637 行）挂载紧凑卡片 `ReplyTemplatesStudioSettingsCardView`（展示总数、高频 `/shortcut` 预览胶囊与「打开工坊」按钮）；
  2. `ReplyTemplatesPopover.swift`（当前 399 行）顶部增加紧凑「管理…」按钮，直接打开同一工坊弹窗。
- 严格遵循零第三方依赖与独立 `ReplyTemplatesStudioL10n.swift` 双语文件。

### 非目标
- 不修改 `ComposeWindowView*`、`SettingsView+AI.swift`、`MessageDetailView*`、`Localizable.strings` 或 Rust 代码。
- 不与 AI Prompt 库耦合（AI 系统提示词由在途票 `ai-custom-prompts-library-01` 负责）。

## 3. 架构与模块设计
1. `apple/Sources/PlumeModels/ReplyTemplatesStudioModels.swift`
   - `ReplyTemplateCategory`: `.general` / `.followUp` / `.meeting` / `.support` / `.gratitude`。
   - `ReplyTemplateSortOrder`: `.usage` / `.updatedAt` / `.title` / `.shortcut`。
   - `ReplyTemplateMetadata: Codable, Sendable, Equatable`（`templateId`, `category`, `isFavorite`）。
   - `ReplyTemplateStudioBundle: Codable, Sendable, Equatable`（JSON 导入导出格式，含 `version: Int = 1`, `exportedAtTs: Int64`, `items: [ReplyTemplatePortableItem]`）。
   - `ReplyTemplatesStudioEngine`:
     - `sanitizeShortcut(_ raw: String) -> String`（去除前导 `/` 与非法字符，小写归一化）；
     - `detectShortcutConflict(shortcut:excludingId:in:) -> ReplyTemplate?`；
     - `filterAndSort(templates:metadataById:category:favoritesOnly:query:sortOrder:) -> [ReplyTemplate]`；
     - `renderPreview(body:sampleContext:) -> String` 与 `availableVariables` 列表；
     - `starterPacks(localeCode:) -> [ReplyTemplatePortableItem]`（6 个高频中英双语实战模板：会议确认、报价跟进、礼貌拒收、收件回执、请假交接、致谢反馈）；
     - `buildImportPlan(bundle:existing:) -> ReplyTemplateImportPlan`（精确统计新增/跳过冲突/更新数）；
     - `makeDuplicate(of:metadata:existing:) -> (draft: ReplyTemplate, category: ReplyTemplateCategory)`。
2. `apple/Sources/PlumeModels/ReplyTemplatesStudioStore.swift`
   - 原子写入 JSON sidecar（区分 `isDemoMode`），提供 `metadata(for:)`, `setCategory(_:for:)`, `toggleFavorite(for:)`, `removeMetadata(for:)`, 以及 `--demo` 内存种子化。
3. `apple/Sources/PlumeModels/ReplyTemplatesStudioL10n.swift`
   - 独立 EN / ZH-Hans 字符串表。
4. `apple/Sources/PlumeApp/Views/ReplyTemplatesStudioSheetView.swift`
   - 完整 820×580 Atelier 管理工坊视图（列表/编辑/变量芯片/实时预览/新手包/导入预览确认/删除二次确认/`NSSavePanel`/`NSOpenPanel`）。
5. `apple/Sources/PlumeApp/Views/ReplyTemplatesStudioSettingsCardView.swift`
   - 紧凑 Settings 入口卡片（统计 + Top 3 `/shortcut` 胶囊 + 单行 `SettingsActionButtonStyle` 按钮，避免窄屏折行截断）。
6. `apple/Sources/PlumeApp/Views/ReplyTemplatesPopover.swift` & `apple/Sources/PlumeApp/Views/SettingsView+General.swift`
   - 最小接线（各 ≤ 25 行），确保 `SettingsView+General.swift` 与 `ReplyTemplatesPopover.swift` 远低于 800 行红线。

## 4. 验收标准与测试
- `apple/Tests/PlumeModelsTests/ReplyTemplatesStudioTests.swift` 覆盖：
  - `sanitizeShortcut` 与重名冲突检测；
  - 分类/收藏/关键词过滤与 4 种排序稳定性；
  - 变量插值预览与中英文新手包无重复 shortcut；
  - JSON 导出/导入往返、`buildImportPlan` 冲突识别与副本唯一命名；
  - `ReplyTemplatesStudioStore` 临时目录读写持久化与 `--demo` 隔离；
  - `ReplyTemplatesStudioL10n` EN / ZH-Hans 键 100% 对齐。
- `bash scripts/check-file-lines.sh` 与 `swift build --package-path apple --build-tests` 全绿。
- Zero-Hijack UI 快检：`--demo --open-settings general`（Light/Dark × EN/ZH-Hans）确认卡片排版整洁无截断。
