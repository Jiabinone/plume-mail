# 已保存智能视图编辑与搜索历史建议浮层（Saved Views Editor & Recent Search History）

## 1. 背景与痛点
Plume Mail 的搜索 2.0 支持丰富的结构化筛选语法（`is:vip`、`has:attachment`、`is:unread`、`is:starred`、`after:7d`、`from:` 等）以及侧边栏「已保存视图」（`SavedSearch`）。但在高频日常检索中存在两个明显断层：
1. **已保存视图无法编辑或复制**：`SidebarView+Sections.swift` 中已保存视图右键菜单仅提供「删除」，若用户想微调查询条件、修改名称或更换图标/颜色，只能删掉重建；
2. **搜索栏缺少历史记录与快捷运算符入口**：每次重复搜索（如 `has:attachment 发票`、`is:vip`）都需重新手打完整关键词与前缀语法，缺乏「最近搜索历史」与一键叠加常用筛选运算符的快捷浮层。

## 2. 产品目标与非目标
- **目标**：
  - 在侧边栏已保存视图右键菜单新增「编辑视图…」与「复制视图」，弹出原生 `SavedViewEditorSheet` 支持编辑名称、结构化查询（附实时解析胶囊预览）、图标与 6 色标签色，并调用现有 `upsertSavedSearch` 持久化；
  - 在消息列表搜索框右侧新增紧凑「搜索历史与快捷筛选」浮层按钮（`clock.arrow.circlepath`），展示最近 12 条去重 MRU 搜索历史（支持点击复用、单条删除、一键清空）以及 7 个高频结构化筛选运算符胶囊（`is:unread`、`is:vip`、`has:attachment`、`is:starred`、`is:pinned`、`is:muted`、`after:7d`），点击可幂等叠加或移除；
  - `--demo` 模式下搜索历史严格隔离在内存会话中并预置 3 条典型示例查询，绝不污染真实 `UserDefaults`；
  - 完整 EN / ZH 双语对齐与单元测试覆盖。
- **非目标**：
  - 不修改 Rust 侧数据库 Schema 或 RPC 协议（复用现有 `saved_search.upsert`）。

## 3. 模型与核心逻辑设计（`PlumeModels`）
### 3.1 `SearchHistoryModels.swift`
- `RecentSearchEntry: Codable, Sendable, Identifiable, Equatable`:
  - `id: String`（规范化后的查询字符串小写键值）、`query: String`、`lastUsedAtTs: Int64`、`useCount: Int`。
- `RecentSearchHistoryStore`:
  - 纯值/可注入存储封装：
    - `static let maxEntries = 12`
    - `static func record(_ query: String, into entries: [RecentSearchEntry], nowTs: Int64) -> [RecentSearchEntry]`（去空白、空串忽略、大小写不敏感合并去重、递增 `useCount`、按最新使用置顶并截断至 12 条）
    - `static func remove(id: String, from entries: [RecentSearchEntry]) -> [RecentSearchEntry]`
    - `static func loadPersisted(userDefaults: UserDefaults = .standard) -> [RecentSearchEntry]`
    - `static func savePersisted(_ entries: [RecentSearchEntry], userDefaults: UserDefaults = .standard)`
    - `static func demoSeedEntries(localeCode: String, nowTs: Int64) -> [RecentSearchEntry]`（中英双语 3 条高频示例，如 `has:attachment`、`is:vip`、`is:unread`）。
- `QuickSearchOperatorPreset: String, CaseIterable, Identifiable, Sendable`:
  - `unread` (`is:unread`), `vip` (`is:vip`), `attachment` (`has:attachment`), `starred` (`is:starred`), `pinned` (`is:pinned`), `muted` (`is:muted`), `last7Days` (`after:7d`)。
  - 提供 `token: String`、`systemImage: String`、`static func togglingToken(_ token: String, in query: String) -> String`（已有则移除并规整空白，没有则追加，保证幂等无重复）与 `static func isTokenActive(_ token: String, in query: String) -> Bool`。
- `SavedViewFormDraft: Equatable, Sendable`:
  - `id: String`、`name: String`、`query: String`、`icon: String`、`color: String`；
  - 提供 `isValid: Bool`、`sanitizedSavedSearch() -> SavedSearch?`、`static let iconOptions: [String]`、`static let colorOptions: [String]`（与 `SidebarView+Sections.swift` 配色一一对应）。

### 3.2 `SearchHistoryL10n.swift`
- 独立 EN/ZH 词典（`SearchHistoryL10n.string(_:localeCode:)` 及 `allKeys`），不修改 `Localization.swift`。

## 4. 状态与交互设计（`PlumeApp`）
### 4.1 `AppStore+SearchHistory.swift`
- 维护隔离式内存缓存（`--demo` 使用 `DemoSearchHistorySession`，非 demo 读写 `UserDefaults`）并通过 `@MainActor` 方法暴露：
  - `recentSearchEntries() -> [RecentSearchEntry]`
  - `recordCurrentSearchHistory(_ query: String)`
  - `removeRecentSearchEntry(id: String)`
  - `clearRecentSearchHistory()`
  - `applyRecentSearchQuery(_ query: String)`
  - `toggleQuickSearchOperator(_ preset: QuickSearchOperatorPreset)`
  - `updateSavedSearchView(_ saved: SavedSearch) async -> Bool`（调用现有 `client.upsertSavedSearch` 并同步更新 `store.savedSearches` 与反馈 Toast）
  - `duplicateSavedSearchView(_ saved: SavedSearch) async`

### 4.2 `SavedViewEditorSheet.swift` & `SidebarView+Sections.swift`
- `SavedViewEditorSheet`：原生 macOS 紧凑弹窗（宽度 ~400pt），包含名称输入、查询条件输入、实时解析出的筛选胶囊只读预览、图标网格、6 色圆点选择器与取消/保存按钮。
- `SidebarView+Sections.swift`：`savedViewRow` 右键菜单新增「编辑视图…」「复制视图」（放在分隔线与「删除」上方），点击编辑弹出 `SavedViewEditorSheet`。

### 4.3 `SearchHistoryPopoverView.swift` & `MessageListView+Toolbar.swift`
- 在 `MessageListView+Toolbar.swift` 的搜索胶囊内，于清除按钮左侧添加紧凑历史按钮（`clock.arrow.circlepath`），点击弹出 `SearchHistoryPopoverView`：
  - 上半区：**快捷筛选运算符**（紧凑胶囊流式排布，当前已在搜索词中的运算符呈高亮激活态，点击即刻切换并触发搜索）；
  - 下半区：**最近搜索**（最多 12 条，点击立刻回填并执行检索，悬停显示单条移除按钮，右上角提供「清空」）。
- 用户在搜索框按回车提交时自动记录当前查询到历史列表。

## 5. 验收标准与测试
1. 单元测试 `SearchHistoryTests.swift` 覆盖：MRU 去重与 12 条上限裁剪、单条移除、运算符幂等追加/移除、`SavedViewFormDraft` 合法性校验、EN/ZH 词典 100% 对齐。
2. 所有修改/新建文件严格遵守 ≤ 800 行（测试 ≤ 1,000 行）红线。
3. 编译通过且 Zero-Hijack `--demo --view unified_inbox` 深浅色截图经 `decision-gate ui-qa` 验收通过。
