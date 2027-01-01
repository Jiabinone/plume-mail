# 写信附件机密水印工坊（Compose Confidential PDF & Image Watermark Studio）

## 1. 背景与痛点
Plume Mail 已交付 `compose-image-privacy-scrubber-01` 解决出站图片 EXIF/GPS 隐私脱敏，但创始人、法务、财务、HR 与销售在发送商业计划书、条款清单（Term Sheet）、合同扫描件、薪资单、身份证/执照照片时，仍需跳出邮件客户端到外部工具手动加水印，以防收件人二次泄露或追溯来源。

利用 macOS 原生 `PDFKit`、`CoreGraphics`、`ImageIO` 与 `AppKit`（零第三方依赖），在写信附件栏内置 **机密水印工坊**，一键在全部 PDF 页面与图片上渲染矢量级防外泄水印，并支持自动带入收件人邮箱与发送日期戳，形成 Plume Mail 出站隐私保护双闭环。

## 2. 产品目标与核心能力
1. **水印配置模型（`ComposeWatermarkModels.swift`）**：
   - `WatermarkPreset`: `.confidential`（机密 / CONFIDENTIAL）| `.draft`（草稿 / DRAFT）| `.doNotForward`（禁止转发 / DO NOT FORWARD）| `.internalOnly`（仅供内部 / INTERNAL ONLY）| `.custom`
   - `WatermarkPlacement`: `.diagonalTiled`（斜向平铺）| `.centerDiagonal`（居中大字斜印）| `.bottomBanner`（底部溯源条）
   - `WatermarkTint`: `.slate` | `.crimson` | `.amber` | `.blue`
   - `WatermarkOptions`: `preset`, `customText`, `includeRecipient`（默认 `true`）, `includeDate`（默认 `true`）, `placement`, `tint`, `opacity`（`0.08...0.60`，默认 `0.22`）, `angleDegrees`（`-60...60`，默认 `-32`）, `fontScale`（`0.6...1.8`，默认 `1.0`）
   - `WatermarkResult`: `data: Data`, `filename: String`, `contentType: String`, `pageCount: Int`, `byteSize: Int`, `renderedText: String`
   - `ComposeWatermarkHelper`: `isWatermarkSupported(_ attachment: ComposeAttachment) -> Bool`（PDF 与常见光栅图 `jpg/jpeg/png/heic/heif/tiff/tif/webp`）、`resolveText(options:recipientHint:date:localeCode:) -> String`（自动拼接如 `CONFIDENTIAL · alice@fund.vc · 2027-01-01`，对超长收件人列表智能截断）、`watermarkedFilename(from:) -> String`（避免重复 `_watermarked_watermarked` 后缀）。
2. **原生矢量 PDF 与光栅图片水印引擎（`ComposeWatermarkEngine.swift`）**：
   - **PDF 矢量水印 (`applyToPDF(data:options:recipientHint:date:localeCode:)`)**：
     - 基于 `PDFDocument` 读取原始每页 `mediaBox` 与 `rotation`，通过 `CGContext` 创建新 PDF 数据（保留每页原始宽高、多页完整遍历、矢量文字清晰无锯齿、零位图膨胀）；
     - 正确处理 `rotation`（0/90/180/270）确保水印始终朝向读者正向倾斜；
     - 输出保持 `application/pdf` 与合法多页结构。
   - **图片水印 (`applyToImage(data:filename:contentType:options:recipientHint:date:localeCode:)`)**：
     - 基于 `ImageIO` (`CGImageSourceCreateThumbnailAtIndex` / `withTransform: true` 固化方向) + `CGContext` 绘制原图与半透明水印，使用 `CGImageDestinationCreateWithData` 输出（PNG 保透明、JPEG/HEIC/TIFF 输出高质量 JPEG 或原格式）；
     - 异常/非支持字节安全返回 `nil`，绝不崩溃。
   - **轻量缩略图预览 (`renderPreviewImage(sourceData:isPDF:options:recipientHint:maxEdge:)`)**：在浮层内实时生成 ≤ 360px 预览图（纯 CoreGraphics），调整文字/位置/颜色/透明度即时响应。
   - **Demo 样本**：提供 `makeDemoConfidentialPDF()`（生成 2 页清晰美观的 "Series A Term Sheet" 矢量 PDF，含标题与条款行），确保 `--demo` 与单测都能在真 PDF 字节上完整验证多页矢量水印渲染！
3. **会话安全 AppStore 扩展（`AppStore+ComposeWatermark.swift`）**：
   - 严格遵循 `AppStore+ImagePrivacy.swift` 模式（不修改 `AppStore.swift` 与 `AppStore+Compose.swift`）：
     - 使用轻量私有 `ComposeWatermarkSessionTracker` 记录已加水印附件 ID 与最近结果（按 `sessionId` 自动清理）；
     - `applyWatermarkToComposeAttachment(id:options:) async -> WatermarkResult?`：在后台线程读取本地附件路径并执行渲染 → 校验 `composeState.sessionId` 未变化 → `client.uploadAttachment(...)` → 原子替换 `composeState.attachments[idx]` 并尽最大努力清理旧 `uploadId`；
     - `watermarkRecipientHint() -> String?`：从 `composeState.to` 中提取首个收件人邮箱作为溯源水印提示；
     - `isComposeAttachmentWatermarked(id:) -> Bool`。
4. **Atelier 浮层与附件栏接线**：
   - `ComposeWatermarkPopoverView.swift`（约 360pt 宽）：
     - 顶部实时预览缩略图框（显示水印后的真实页面/图片效果）；
     - 目标附件选择（当有多个支持水印的附件时可切换或一键批处理提示）；
     - 预设芯片（机密/草稿/禁转/内部/自定义）、自定义输入框、「附带收件人邮箱」与「附带日期」开关、布局分段（斜向平铺 / 居中 / 底部条）、色板圆点与透明度/角度滑块；
     - 主按钮「应用水印 / Apply Watermark」及成功徽章（显示页数/体积）。
   - `ComposeAttachmentBudgetBarView.swift`（现 554 行，仅新增约 40 行）：在 `ComposeImagePrivacyChipButton` 旁当存在 PDF 或图片附件时显示紧凑水印按钮（已加水印呈绿色对勾盾牌），全部新增回调均带 `= nil` 默认值确保向后源码兼容；
   - `ComposeWindowView+Toolbar.swift`（现 470 行，仅新增约 10 行）：接入 `AppStore+ComposeWatermark` 回调与 `watermarkRecipientHint`。
5. **独立双语本地化（`ComposeWatermarkL10n.swift`）**：
   - 独立 `en` / `zh-Hans` 字典，键值与格式占位符 100% 对称。

## 3. 非目标（Non-Goals）
- 不引入第三方 PDF 或图像处理依赖包；
- 不修改 `ComposeWindowView+Header.swift`、`ComposeRecipientTimezoneStripView.swift`、`AppStore.swift`、`AppStore+Compose.swift` 或共享 `Localizable.strings`；
- 不涉及加密密码保护 PDF 或数字证书签名。

## 4. 关键约束与行数红线
- `ComposeAttachmentBudgetBarView.swift` 现 554 行 → 改后 ≤ 605 行（≤ 800）；
- `ComposeWindowView+Toolbar.swift` 现 470 行 → 改后 ≤ 490 行（≤ 800）；
- 所有新建生产 `.swift` 文件 ≤ 800 行，测试文件 ≤ 1,000 行；
- `ComposeWindowView+Toolbar.swift` 新增回调均保持向后兼容可选默认值，确保编译零回归。
