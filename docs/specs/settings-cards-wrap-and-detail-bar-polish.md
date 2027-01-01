# 设置卡片描述防截断与阅读器操作栏窄宽单行优化

## 背景与目标
近期两轮 UI 视觉快检发现两处轻量化排版隐患：
1. `OutOfOfficeSettingsCard` 与 `ContactsDirectorySettingsCard` 副标题仍保留 `.lineLimit(2)`，英文长文案或窄窗口下可能发生截断（同区的 `SignatureStudioSettingsCard` 已采用 `.fixedSize(horizontal: false, vertical: true)` + `.layoutPriority(1)`）。
2. 在 1200×710 窗口、英文深色模式下，阅读器顶部操作栏（`MessageDetailView+Header.swift` 的 `detailActionBar`）因暗色 HTML 邮件额外显示「Light Paper」切换按钮，整体宽出少量像素导致 `ViewThatFits` 直接退化至 2 行布局，视觉紧凑度下降。

## 范围与设计

### 1. Settings → Accounts 卡片副标题防截断
对照 `SignatureStudioSheetView.swift` 的既有做法，分别更新：
- `apple/Sources/PlumeApp/Views/OutOfOfficeStudioSheetView.swift`（`OutOfOfficeSettingsCard` 约第 53–62 行）：
  - 将副标题 `Text` 的 `.lineLimit(2)` 替换为 `.fixedSize(horizontal: false, vertical: true)`；
  - 给包含标题与副标题的 `VStack(alignment: .leading, spacing: 2)` 加上 `.layoutPriority(1)`。
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift`（`ContactsDirectorySettingsCard` 约第 31–40 行）：
  - 同样将副标题 `Text` 的 `.lineLimit(2)` 替换为 `.fixedSize(horizontal: false, vertical: true)`；
  - 给包含标题与副标题的 `VStack(alignment: .leading, spacing: 2)` 加上 `.layoutPriority(1)`。

### 2. 阅读器顶部操作栏紧凑单行档位（`apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift`）
- **注意行数红线**：该文件当前为 **789 行**（红线 800 行），改动必须极简且净增不超过 8 行（改动后严禁超过 800 行）。
- 在 `detailActionBar` 与 `singleLineDetailActionBar` 中：
  1. 将 `.padding(.horizontal, PlumeMetrics.space5)` 移入 `ViewThatFits` 各分支内，使标准单行档位维持 `space5` 留白不变；
  2. 在「纯图标单行」与「2 行折叠」之间插入一档紧凑单行分支：`singleLineDetailActionBar(..., showPaperToggleLabel: false, compact: true)`，内部使用 `HStack(spacing: 1)`、`Spacer(minLength: PlumeMetrics.space1)` 与 `.padding(.horizontal, PlumeMetrics.space3)`，在 1200×710 EN 深色模式下释放约 60pt 横向余量，避免无谓换行；
  3. 仅在真正窄宽的窗口下才退化到既有 2 行 `VStack` 分支。
- 保持所有现有按钮动作、tooltip、accessibilityLabel、动画与 `reduceTransparency` 背景逻辑完全不变。

## 非目标
- 不调整调色板 Token 或 `PlumeIconButton` 全局尺寸。
- 不修改 `SignatureStudioSheetView.swift`（经源码核实已修复为 `.fixedSize(horizontal: false, vertical: true)` + `.layoutPriority(1)`）。
- 不新增第三方依赖包，不改动 Rust 代码或数据模型。

## 验收标准
1. `OutOfOfficeSettingsCard` 与 `ContactsDirectorySettingsCard` 副标题在中英文与窄宽窗口下均完整换行展示，不再受 `.lineLimit(2)` 截断。
2. `MessageDetailView+Header.swift` 总行数 ≤ 800 行，`bash scripts/check-file-lines.sh` 通过。
3. 1200×710 窗口、英文深色模式（`--demo --view unified_inbox --appearance dark --lang en`）下选中 HTML 邮件时，阅读器顶部操作栏保持单行不折行，所有按钮无遮挡或裁切。
4. `swift build --package-path apple` 编译通过。
