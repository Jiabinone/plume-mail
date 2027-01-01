# contacts-duplicate-hygiene-studio-01 — 通讯录重复联系人检测、安全合并与群组重指向工坊

## Goal
在通讯录管理弹窗（`ContactsDirectorySheetView`）的 `controlsBar` 新增「去重合并」入口与 `700×520` Atelier 工坊弹窗，智能识别 Gmail 点号/+别名/姓名归一化重复联系人，支持选择主记录、自动无损重指向 `@group` 群组成员并保留置顶/VIP 标记。

## Owned Paths
- `apple/Sources/PlumeModels/ContactsDuplicateModels.swift` (new)
- `apple/Sources/PlumeModels/ContactsDuplicateEngine.swift` (new)
- `apple/Sources/PlumeModels/ContactsDuplicateL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ContactsDuplicateStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift` (modify, keep <= 800 lines)
- `apple/Tests/PlumeModelsTests/ContactsDuplicateTests.swift` (new)

## Acceptance Criteria
1. **复用既有存储 API**：直接调用 `ContactAutocompleteStore`（`allContacts`/`upsertManualContact`/`removeContact`）与 `ContactGroupsStore`（`allGroups`/`save`），不修改这两个文件。
2. **高精度去重算法**：支持 `gmailCanonical`（去点号 + `googlemail.com` 归一）、`plusAlias`（剥离 `+tag` 匹配并优先选主地址）及 `normalizedName`（过滤 `info`/`support`/`noreply` 等泛用词避免误报；支持多词英文及 `>=2` 字符中文名）。
3. **无损安全合并**：合并按「写入主记录 → 更新并去重所有引用被吸收邮箱的 `@group` → 删除被吸收邮箱」顺序执行，绝不误删主记录；如被吸收邮箱为 VIP 且主邮箱尚非 VIP，通过回调保留 VIP 状态。
4. **工坊与最小接线**：在 `ContactsDirectorySheetView.swift` 的 `controlsBar` 挂载紧凑去重按钮与数量徽章（不拥挤 `headerBar`）；提供 `700×520` `ContactsDuplicateStudioSheetView`，支持逐组选主记录/改显示名、忽略、仅高置信度批量合并与空态 `--demo` 示例加载按钮。
5. **双语与测试**：`ContactsDuplicateL10n` 100% EN/ZH-Hans 键与占位符对齐；`ContactsDuplicateTests` 全部通过。

## Verification Commands
- `bash scripts/check-file-lines.sh`
- `swift test --package-path apple --disable-xctest --filter ContactsDuplicateTests`
- `swift build --package-path apple --target PlumeApp`
