# Ticket: `sidebar-layout-and-attachment-safety-polish-01`

## 目标
修复 `SidebarView` 在 710px 默认窗口高度下底部离线队列卡片与滚动列表重叠的 UI 缺陷（`layout_overlap_or_clip=0.4174`），并补齐 `AttachmentsHubView` 行级紧凑 `AttachmentSafetyBadge` 与 `AttachmentChipButton` 的 `store.effectiveLocale` 体积格式化。

## 允许修改的文件（`owned_paths`）
- `apple/Sources/PlumeApp/Views/SidebarView.swift`
- `apple/Sources/PlumeApp/Views/SyncProgressViews.swift`
- `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift`
- `apple/Sources/PlumeModels/AttachmentSizeFormatter.swift`（新建）
- `apple/Tests/PlumeModelsTests/AttachmentSizeFormatterTests.swift`（新建）

> 注意：严禁修改 `SidebarView+Sections.swift`（正由其他在途 Ticket 占用）。

## 实现步骤
1. **修复 `SidebarView` 底部重叠与穿透**：
   - 将 `SidebarView.swift` 主体改为 `VStack(spacing: 0)`：上方 `ScrollView(.vertical)` 配合 `.frame(maxWidth: .infinity, maxHeight: .infinity)` 与 `.clipped()`，下方紧接 `sidebarFooter`，移除 `.safeAreaInset(edge: .bottom, spacing: 0)`。
   - `sidebarFooter` 改用不透明 `palette.canvasSidebar` 背景，避免任何滚动行透出在离线队列卡片背后。
   - 在 `SyncProgressViews.swift` 适度精简 `SidebarSyncActivityBar` 外侧垂直留白，提升 710px 高度下的可视条目数。
2. **`AttachmentsHubView` 行级安全徽章**：
   - 在 `AttachmentRowView` 中调用 `AttachmentSafetyAnalyzer.assess(filename: item.filename, contentType: item.contentType, sizeBytes: item.sizeBytes)`。
   - 当 `safetyReport.level != .safe` 时，在文件名右侧紧跟 `AttachmentSafetyBadge(level: safetyReport.level, localeCode: store.effectiveLocaleCode).layoutPriority(1)`，并对长文件名保持 `.truncationMode(.middle)`。
3. **Locale 感知附件体积格式化**：
   - 新建 `apple/Sources/PlumeModels/AttachmentSizeFormatter.swift`，基于 Foundation `ByteCountFormatStyle` 按传入 `Locale` 格式化字节数。
   - 更新 `MessageDetailView+Controls.swift` 中 `AttachmentChipButton` 调用点改用 `AttachmentSizeFormatter.format(bytes: att.sizeBytes, locale: store.effectiveLocale)`。
   - 新建 `apple/Tests/PlumeModelsTests/AttachmentSizeFormatterTests.swift` 覆盖边界值与中英 Locale 行为。

## 验收标准
- [ ] `bash scripts/check-file-lines.sh` 通过（所有修改与新建文件远低于 800/1000 行红线）。
- [ ] `swift test --package-path apple --disable-xctest --filter AttachmentSizeFormatterTests` 通过。
- [ ] `bash scripts/build-macos-app.sh --fast --install` 编译安装成功。
- [ ] Zero-Hijack 后台截图 + `decision-gate ui-qa` 验收 `--view unified_inbox` 与 `--view attachments`（浅色英文 / 深色中文）均为 `PASS`，且 `unified_inbox` 不再出现侧边栏底部卡片重叠裁切告警。
