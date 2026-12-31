# Ticket 01: 已保存智能视图编辑与搜索历史建议浮层

- **ID**: `saved-views-editor-and-search-history-01`
- **Spec**: `docs/specs/saved-views-editor-and-search-history.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)

## 任务范围与文件清单（Owned Paths）
1. **新建** `apple/Sources/PlumeModels/SearchHistoryModels.swift`
   - 实现 `RecentSearchEntry`、`RecentSearchHistoryStore`、`QuickSearchOperatorPreset`、`SavedViewFormDraft`。
2. **新建** `apple/Sources/PlumeModels/SearchHistoryL10n.swift`
   - 实现独立 EN/ZH 本地化词典及 `allKeys`。
3. **新建** `apple/Sources/PlumeApp/State/AppStore+SearchHistory.swift`
   - 实现搜索历史记录/读取/删除/清空（`--demo` 内存隔离）、快捷运算符切换，以及已保存视图更新/复制方法。
4. **新建** `apple/Sources/PlumeApp/Views/SavedViewEditorSheet.swift`
   - 实现已保存视图编辑器弹窗（名称、查询、实时胶囊预览、图标与配色选择）。
5. **新建** `apple/Sources/PlumeApp/Views/SearchHistoryPopoverView.swift`
   - 实现搜索历史与快捷筛选运算符浮层。
6. **修改** `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`
   - 为 `savedViewRow` 右键菜单增加「编辑视图…」与「复制视图」并挂载编辑器 Sheet，保持文件 < 550 行。
7. **修改** `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`
   - 在搜索框胶囊接入历史浮层按钮并在提交搜索时记录历史，保持文件 < 550 行。
8. **新建** `apple/Tests/PlumeModelsTests/SearchHistoryTests.swift`
   - 覆盖 MRU 去重/上限、运算符幂等切换、表单校验与 EN/ZH 词典一致性测试。

## 约束与红线
- 严禁触碰 `MessageListView+Actions.swift`、`Localization.swift`、`AppStore.swift` 及其他非 `owned_paths` 文件。
- `--demo` 模式绝不写入真实 `UserDefaults`。
- 零第三方 Swift 依赖；生产文件 ≤ 800 行，测试文件 ≤ 1,000 行。

## 完成定义（DoD）
- `swift test --package-path apple --filter SearchHistoryTests` 通过；
- `bash scripts/build-macos-app.sh --fast --install` 编译安装通过；
- `bash scripts/check-file-lines.sh` 通过；
- Zero-Hijack 后台截图验收 `--demo --view unified_inbox`（浅色/深色）经 `decision-gate ui-qa` 判定通过。
