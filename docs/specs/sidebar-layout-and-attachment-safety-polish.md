# 侧边栏底部防遮挡排版修复与附件安全一致性抛光（`sidebar-layout-and-attachment-safety-polish`）

## 1. 背景与目标
近期 UI 自动质检与附件安全功能交付后，存在 3 项明确且独立的 UI/细节挂账：
1. **侧边栏底部重叠/裁切缺陷（高优）**：在默认 710px 窗口高度下，`SidebarView` 通过 `.safeAreaInset(edge: .bottom, spacing: 0)` 将使用 `.ultraThinMaterial` 的 `sidebarFooter`（含 `SidebarSyncActivityBar` 离线队列提示卡）悬浮叠加在 `ScrollView` 之上，导致 `Smart Tools` 底部条目透出在半透明卡片后方，被 `decision-gate ui-qa` 判定为 `layout_overlap_or_clip=0.4174`。
2. **附件中心列表行缺少风险徽章**：`AttachmentsHubView.swift` 的 `AttachmentRowView` 尚未对 caution / high-risk 附件（例如 `.zip`、宏文档、可执行文件）展示紧凑版 `AttachmentSafetyBadge`，与阅读器内 `AttachmentChipButton` 视觉体验不统一。
3. **附件大小未跟随应用内语言切换**：`MessageDetailView+Controls.swift` 中 `AttachmentChipButton` 的 `sizeText` 使用静态 `ByteCountFormatter.string(...)`，始终跟随系统 Locale 而非 `store.effectiveLocale`。

## 2. 技术设计

### 2.1 修复 `SidebarView` 底部与滚动区重叠（`SidebarView.swift`、`SyncProgressViews.swift`）
- 在 `SidebarView.swift` 中移除 `.safeAreaInset(edge: .bottom, spacing: 0) { sidebarFooter }`，改为清晰的 `VStack(spacing: 0)` 纵向分区布局：
  - 上方为 `ScrollView(.vertical)`，设置 `.frame(maxWidth: .infinity, maxHeight: .infinity)` 与 `.clipped()`，确保滚动内容严格裁剪在底部 footer 之上，绝不透出或重叠到离线队列卡片后方；
  - 下方紧接 `sidebarFooter`，使用不透明背景 `palette.canvasSidebar`（顶部已有 1pt `palette.borderSubtle` 分隔线），保持暗色/浅色与 Reduce Transparency 模式下的视觉一致性。
- 在 `SyncProgressViews.swift` 中适度收紧 `SidebarSyncActivityBar` 的外边距（如 `padding(.horizontal, PlumeMetrics.space2).padding(.top, 6).padding(.bottom, 4)`），在离线队列卡片出现时为上方侧边栏列表多留出可视空间，避免 710px 默认高度下过度挤压。

### 2.2 `AttachmentsHubView` 列表行紧凑安全徽章（`AttachmentsHubView.swift`）
- 在 `AttachmentRowView` 中调用 `AttachmentSafetyAnalyzer.assess(filename: item.filename, contentType: item.contentType, sizeBytes: item.sizeBytes)` 获取 `safetyReport`。
- 将文件名行改为 `HStack(spacing: 5)`：左侧显示 `Text(safetyReport.sanitizedDisplayName)`（保持 `lineLimit(1)` + `.truncationMode(.middle)`），当 `safetyReport.level != .safe` 时右侧紧跟现有 `AttachmentSafetyBadge(level: safetyReport.level, localeCode: store.effectiveLocaleCode).layoutPriority(1)`，确保中英文环境下徽章绝不被长文件名挤出或裁切。

### 2.3 应用内 Locale 感知的附件字节格式化（`AttachmentSizeFormatter.swift`、`MessageDetailView+Controls.swift`）
- 新建零第三方依赖工具 `apple/Sources/PlumeModels/AttachmentSizeFormatter.swift`：
  ```swift
  public enum AttachmentSizeFormatter {
      public static func format(bytes: UInt64, locale: Locale) -> String {
          let clamped = Int64(min(bytes, UInt64(Int64.max)))
          return clamped.formatted(.byteCount(style: .file).locale(locale))
      }
  }
  ```
- 在 `MessageDetailView+Controls.swift` 的 `MessageAttachmentsStripView` 中将 `ByteCountFormatter.string(fromByteCount: Int64(att.sizeBytes), countStyle: .file)` 替换为 `AttachmentSizeFormatter.format(bytes: att.sizeBytes, locale: store.effectiveLocale)`。
- 在 `apple/Tests/PlumeModelsTests/AttachmentSizeFormatterTests.swift` 补齐单元测试，覆盖 0 B、KB、MB、GB 以及 `en` / `zh-Hans` 不同 `Locale` 的稳定输出与大值防溢出。

## 3. UI 视觉验收标准
- 使用 Zero-Hijack 后台截图流程分别验证：
  - `--view unified_inbox`（浅色英文 & 深色中文，默认 710px 窗口高度）：确认侧边栏底部离线队列卡片与上方滚动列表边界清晰、零重叠穿透，`decision-gate ui-qa` 通过且 `layout_overlap_or_clip` 显著下降至安全阈值内。
  - `--view attachments`（浅色英文 & 深色中文）：确认 `.zip` 等 caution 附件行内展示紧凑 `AttachmentSafetyBadge`，无文字重叠或右侧裁切。
