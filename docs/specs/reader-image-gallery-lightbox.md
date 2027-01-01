# 阅读器图片附件画廊与全屏灯箱预览工坊（Reader Image Gallery & Lightbox Viewer）

## 1. 背景与痛点
当前在 `MessageDetailView+Controls.swift` 的 `MessageAttachmentsStripView` 中，用户收到包含多张截图、设计稿、票据照片或现场照片的邮件时，只能看到纯文字文件胶囊（`AttachmentChipButton`），必须逐个点击下载再打开 QuickLook 才能查看：
- 无法在邮件内直观浏览图片缩略图；
- 无法用键盘 `←/→` 快速翻页对比多张图片；
- 无法缩放拖拽查看细节、90° 旋转纠正手机横拍票据、一键复制图片到剪贴板，或一键安全批量保存全部图片。

现有 `compose-inline-images-and-gallery` 仅服务于写信窗，`image-exif-metadata-inspector` 仅服务于附件中心单图元数据透视；收件阅读器仍缺少高频直观的原生图片画廊与灯箱体验。

## 2. 目标与非目标
### 目标
- **纯 SwiftUI + AppKit 零第三方依赖**，完全复用现有 `store.client.downloadAttachment(messageId:partId:)` 与 `store.cachedAttachmentURLs`（无 Rust 或 RPC 变更）。
- **画廊缩略图条（`ReaderImageGalleryStripView`）**：当邮件含 ≥1 个图片附件（`png` / `jpg` / `jpeg` / `gif` / `webp` / `heic` / `heif` / `tiff` / `bmp`）时，在 `MessageAttachmentsStripView` 顶部渲染紧凑 Atelier 缩略图条，显示图片总数徽章、`打开画廊` 与 `保存全部` 按钮；缩略图按需异步懒加载，在 `--demo` 模式下对 `Plume-Icon-Preview.png` 等演示附件自动渲染高清本地 `NSImage` 卡片，避免离线出现空白框。
- **全屏/大图灯箱预览（`ReaderImageLightboxSheetView`，920×640）**：
  - 键盘快捷键：`←`/`→` 切换上一张/下一张，`+`/`-`/`0` 缩放与重置，`R` 顺时针旋转 90°，`⌘C` 复制图片，`Esc` 关闭；
  - 缩放与拖拽平移（`fit` / `100%` / `150%` / `200%`），配合 `PlumeMotion` 与 `accessibilityReduceMotion` 遵从；
  - 底部胶片缩略图条（选中态高亮环）与顶部元信息胶囊（安全净化后的文件名、像素宽高、格式化大小、格式徽章）；
  - 操作栏：复制图片、旋转、保存当前图片（`NSSavePanel`）、批量保存全部图片（`NSOpenPanel` + 重名自动防覆盖编号）。
- **安全护栏**：复用 `AttachmentSafetyAnalyzer` 净化展示文件名，拦截路径穿越/控制字符；对 `requiresConfirmation` 的异常伪装后缀仍走既有确认弹窗，绝不绕过安全提示。
- **100% EN / ZH-Hans 双语对齐**：独立 `ReaderImageGalleryL10n.swift`，不修改共享 `Localizable.strings`。

### 非目标
- 不修改 `AttachmentsHubView+Detail.swift`（避让在途工单）、`EmailWebView.swift`、`Localizable.strings` 或 Rust 代码。
- 不自动加载远程 `http(s)` 外链图片（严格遵守 Plume Mail 双层隐私拦截）。

## 3. 架构设计
1. `apple/Sources/PlumeModels/ReaderImageGalleryModels.swift`
   - `ReaderImageItem`: `id` (`messageId:partId`), `messageId`, `partId`, `displayName`, `safeExportName`, `contentType`, `sizeBytes`, `formatBadge`, `fileExtension`.
   - `ReaderImageZoomPreset`: `.fit` / `.x100` / `.x150` / `.x200`（对应缩放因子 `nil` / `1.0` / `1.5` / `2.0`）。
   - `ReaderImageGallerySummary`: `items`, `totalSizeBytes`, `formatCounts`.
   - `ReaderImageExportPlanEntry`: `itemId`, `sourcePartId`, `targetFilename`（防重名碰撞）。
2. `apple/Sources/PlumeModels/ReaderImageGalleryEngine.swift`
   - `isImageAttachment(filename:contentType:) -> Bool`（综合 MIME 与扩展名，排除 SVG 以防脚本/矢量歧义，严格仅收录位图图片）。
   - `extractImageItems(from detail: MessageDetail) -> [ReaderImageItem]`
   - `summarize(_ items: [ReaderImageItem]) -> ReaderImageGallerySummary`
   - `wrappedIndex(current:delta:count:) -> Int`（支持 `←/→` 循环翻页与越界安全处理）
   - `nextZoomPreset(from:delta:) -> ReaderImageZoomPreset`
   - `nextRotationDegrees(from:clockwise:) -> Int`（归一化到 `0 / 90 / 180 / 270`）
   - `formatDimensions(width:height:) -> String` 与 `formatFormatBadge(filename:contentType:) -> String`
   - `buildExportPlan(for items: [ReaderImageItem], existingFilenames: Set<String>) -> [ReaderImageExportPlanEntry]`（消毒文件名并自动追加 ` (2)`、` (3)` 避免覆盖）。
3. `apple/Sources/PlumeModels/ReaderImageGalleryL10n.swift`
   - 完整 EN / ZH-Hans 字符串表与格式化辅助函数。
4. `apple/Sources/PlumeApp/Views/ReaderImageGalleryStripView.swift`
   - 紧凑横向缩略图条 + 懒加载缓存（复用 `store.cachedAttachmentURLs` 与 `store.client.downloadAttachment`）+ `--demo` 高质感本地 `NSImage` 合成缩略图回退 + `打开画廊` / `保存全部`。
5. `apple/Sources/PlumeApp/Views/ReaderImageLightboxSheetView.swift`
   - 920×640 原生 Atelier 灯箱窗口（缩放/拖拽/旋转/键盘控制/胶片底栏/复制/单张及批量保存/错误重试状态）。
6. `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift`
   - 当前仅 472 行；在 `MessageAttachmentsStripView` 中新增 ≤25 行接线，在 `imageItems` 非空时展示 `ReaderImageGalleryStripView` 并挂载 `.sheet(isPresented:)`。

## 4. 验收标准与测试
- `apple/Tests/PlumeModelsTests/ReaderImageGalleryTests.swift` 覆盖：
  - `isImageAttachment` 识别常见位图 MIME/扩展名并拒绝 PDF、ZIP、SVG 与空值；
  - `extractImageItems` 与 `summarize` 正确提取元数据与总大小；
  - `wrappedIndex`、`nextZoomPreset`、`nextRotationDegrees` 边界与循环行为；
  - `buildExportPlan` 路径穿越消毒与重名自动编号（`photo.png`、`photo (2).png`、`photo (3).png`）；
  - `ReaderImageGalleryL10n` EN / ZH-Hans 键集与占位符 100% 对齐。
- `bash scripts/check-file-lines.sh` 通过（所有生产文件 ≤ 800 行，测试文件 ≤ 1000 行）。
- `swift build --package-path apple --build-tests` 与定向 `swift test --package-path apple --filter ReaderImageGalleryTests` 全绿。
- Zero-Hijack UI 快检：`--demo --view unified_inbox`（Light/Dark × EN/ZH-Hans）选中含 `Plume-Icon-Preview.png` 的演示邮件验证缩略图条排版无裁切。
