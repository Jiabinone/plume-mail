# attachment-nested-eml-viewer-01 — 嵌套 .eml（message/rfc822）附件安全透视工坊

## Goal
在附件中心详情操作栏（`AttachmentsHubView+Detail.swift`）中为 `.eml` / `message/rfc822` 附件增加安全透视与内嵌附件提取弹窗，直接复用 `LocalArchiveParser`，达成与 PDF / ZIP / EXIF / CSV 透视器一致的原生 Atelier 体验。

## Owned Paths
- `apple/Sources/PlumeModels/NestedEmlViewerModels.swift` (new)
- `apple/Sources/PlumeModels/NestedEmlViewerEngine.swift` (new)
- `apple/Sources/PlumeModels/NestedEmlViewerL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/NestedEmlViewerSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (modify, keep <= 800 lines — ~20 lines only)
- `apple/Tests/PlumeModelsTests/NestedEmlViewerTests.swift` (new)

## Acceptance Criteria
1. **复用与零修改**：直接调用 `LocalArchiveParser.parse(data:fileName:maxFileBytes:maxMessages:localeCode:)`，不修改 `LocalArchiveParser.swift` 或 `LocalArchiveModels.swift`。
2. **安全与深度护栏**：限制 `maxParseBytes = 16 MiB` 与 `maxNestingDepth = 3`；正确提取并标记安全/认证头，检测 `From` 与 `Reply-To` 域名不一致与 Punycode (`xn--`) 提示，透出已拦截追踪图与脚本计数。
3. **四视图交互弹窗**：`NestedEmlViewerSheetView`（`820×580`）提供 Clean Preview / Headers / Attachments / Raw Source 四个页签、关键词检索、复制 Markdown 摘要、导出 `.eml`、嵌套附件安全保存（使用 `safeFilename`）以及在深度未超限时下钻查看多层 `.eml`。
4. **Demo 闭环**：在 `--demo` 模式下载失败或无实时字节时平滑回退至 `NestedEmlViewerEngine.makeDemoEml()` 并展示 demo 提示条。
5. **最小接线**：`AttachmentsHubView+Detail.swift`（当前 718 行）仅新增状态、`.sheet(item:)` 与按钮入口，确保最终严格 `<= 800` 行。
6. **双语与测试**：`NestedEmlViewerL10n` 100% EN/ZH-Hans 键与占位符对齐；`NestedEmlViewerTests` 全部通过。

## Verification Commands
- `bash scripts/check-file-lines.sh`
- `swift test --package-path apple --disable-xctest --filter NestedEmlViewerTests`
- `swift build --package-path apple --target PlumeApp`
