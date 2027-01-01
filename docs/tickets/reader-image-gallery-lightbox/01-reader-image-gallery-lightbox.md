# Ticket 01: 阅读器图片附件画廊与全屏灯箱预览工坊

- **ID**: `reader-image-gallery-lightbox-01`
- **Spec**: `docs/specs/reader-image-gallery-lightbox.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--view unified_inbox`
- **Owned Paths**:
  - `apple/Sources/PlumeModels/ReaderImageGalleryModels.swift`
  - `apple/Sources/PlumeModels/ReaderImageGalleryEngine.swift`
  - `apple/Sources/PlumeModels/ReaderImageGalleryL10n.swift`
  - `apple/Sources/PlumeApp/Views/ReaderImageGalleryStripView.swift`
  - `apple/Sources/PlumeApp/Views/ReaderImageLightboxSheetView.swift`
  - `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift`
  - `apple/Tests/PlumeModelsTests/ReaderImageGalleryTests.swift`

## 实现步骤
1. 新建 `ReaderImageGalleryModels.swift`、`ReaderImageGalleryEngine.swift` 与 `ReaderImageGalleryL10n.swift`（纯 Swift、零第三方依赖、EN/ZH-Hans 100% 键与占位符对齐）。
2. 新建 `ReaderImageGalleryStripView.swift`：横向紧凑缩略图条，复用 `store.cachedAttachmentURLs` / `store.client.downloadAttachment(messageId:partId:)` 异步加载并缓存图片；`--demo` 模式下若拉取结果为 64×64 极小占位 PNG 或离线态，平滑渲染本地合成高清 `NSImage` 卡片预览（含图片格式徽章与尺寸信息）以便直观验收；支持「打开画廊」与「保存全部」。
3. 新建 `ReaderImageLightboxSheetView.swift`：920×640 原生 Atelier 灯箱，支持 `←`/`→` 切换、`+`/`-`/`0` 缩放、放大后拖拽平移、`R` 顺时针旋转 90°、`⌘C` 复制到剪贴板、`NSSavePanel` 保存当前、`NSOpenPanel` 批量防重名保存、底部胶片条与 `Esc` 关闭；严格遵从 `accessibilityReduceMotion`。
4. 在 `MessageDetailView+Controls.swift`（当前 472 行）的 `MessageAttachmentsStripView` 中做最小接线（≤25 行），当消息含图片附件时展示画廊条并挂载灯箱 sheet。
5. 新建 `ReaderImageGalleryTests.swift` 覆盖图片检测（含拒绝 SVG）、索引循环、缩放/旋转状态机、批量导出防重名消毒与 L10n 双语一致性。

## 验收与红线
- 严禁修改 `owned_paths` 以外的文件（尤其避让 `AttachmentsHubView+Detail.swift`、`Localizable.strings`）。
- 严格遵守 `#![forbid(unsafe_code)]`、零第三方 Swift 依赖与文件行数红线（生产 ≤ 800 行，测试 ≤ 1000 行）。
- 执行 `bash scripts/check-file-lines.sh` 与 `swift build --package-path apple --build-tests` 及定向 `swift test --package-path apple --filter ReaderImageGalleryTests` 全绿。
