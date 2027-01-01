# settings-cards-wrap-and-detail-bar-polish-01: 设置卡片描述防截断与阅读器操作栏窄宽单行优化

## 目标
消化挂账 `[24]` 与 `[41]`：修复两张账户设置卡片的 `.lineLimit(2)` 截断风险，以及阅读器顶部操作栏在 1200×710 英文深色模式下的 2 行折行问题。

## 对应规格
- `docs/specs/settings-cards-wrap-and-detail-bar-polish.md`

## 所有权路径（owned_paths）
- `apple/Sources/PlumeApp/Views/OutOfOfficeStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift`

## 实现步骤
1. `OutOfOfficeStudioSheetView.swift`：在 `OutOfOfficeSettingsCard` 中将副标题 `.lineLimit(2)` 改为 `.fixedSize(horizontal: false, vertical: true)`，并对包裹标题/副标题的 `VStack` 添加 `.layoutPriority(1)`（对齐 `SignatureStudioSettingsCard`）。
2. `ContactsDirectorySheetView.swift`：在 `ContactsDirectorySettingsCard` 中做同样调整（`.fixedSize(horizontal: false, vertical: true)` + `.layoutPriority(1)`）。
3. `MessageDetailView+Header.swift`（当前 789 行，**严禁突破 800 行红线**）：
   - 将 `.padding(.horizontal, PlumeMetrics.space5)` 移入 `ViewThatFits` 分支内部；
   - 给 `singleLineDetailActionBar` 增加极简 `compact: Bool = false` 参数（`spacing: compact ? 1 : PlumeMetrics.space1`、`Spacer(minLength: compact ? PlumeMetrics.space1 : PlumeMetrics.space2)`、`.padding(.horizontal, compact ? PlumeMetrics.space3 : PlumeMetrics.space5)`）；
   - 在 `ViewThatFits` 的 `showPaperToggleLabel: false` 与 2 行 `VStack` 之间插入 `compact: true` 单行分支（注意控制代码行数净增 ≤ 8 行）。

## 验证清单
- [ ] `bash scripts/check-file-lines.sh` 通过（重点确认 `MessageDetailView+Header.swift` ≤ 800 行）
- [ ] `swift build --package-path apple` 编译通过
- [ ] 合入后可通过 Zero-Hijack 视觉快检复核 `--view unified_inbox --appearance dark --lang en`（1200×710 单行）与 `--open-settings accounts`（中英文卡片完整换行）

## 关联挂账
- `[24] [UI QA #3] OutOfOfficeSettingsCard 与 ContactsDirectorySettingsCard 仍保留 .lineLimit(2)，如后续英文描述加长出现截断可按需同步改为 .fixedSize(horizontal: false, vertical: true)。`
- `[41] [UI QA #4] [unified_inbox / EN 深色] inbox_en_dark.png（1200×710）中阅读器顶部操作栏因英文「Light Paper」等标签宽度略大折成 2 行（中文浅色 inbox_zh_light.png 为单行），功能可用但视觉紧凑度略降。`
