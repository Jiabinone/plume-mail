# Ticket: attachment-safety-guard-01

## 目标
实现 `docs/specs/attachment-safety-guard.md` 中的离线附件安全风险体检与高危打开二次确认防护。

## Owned Paths
- `apple/Sources/PlumeModels/AttachmentSafetyModels.swift` (new)
- `apple/Sources/PlumeModels/AttachmentSafetyL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentSafetyView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift` (edit)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (edit)
- `apple/Tests/PlumeModelsTests/AttachmentSafetyTests.swift` (new)

## 实现步骤
1. **附件安全引擎（`AttachmentSafetyModels.swift`）**：
   - 定义 `AttachmentRiskLevel`（`safe`, `caution`, `highRisk`）、`AttachmentRiskReason`（`bidiOverride`, `doubleExtension`, `executableOrScript`, `macroEnabledDocument`, `archiveContainer`, `activeWebContent`, `mimeMismatch`）、`AttachmentSafetyReport`。
   - 实现 `AttachmentSafetyAnalyzer.assess(filename:contentType:sizeBytes:)`，正确处理大小写、前后空白、隐藏点号、多段扩展名、Unicode 双向控制字符以及 MIME 规范化比对。
2. **双语本地化（`AttachmentSafetyL10n.swift`）**：
   - 提供 EN / `zh-Hans` 完整文案：风险等级标题、各 `AttachmentRiskReason` 的人类可读解释、安全检查通过文案、以及高危确认弹窗的标题/正文/按钮文案。
3. **Atelier 安全 UI 组件（`AttachmentSafetyView.swift`）**：
   - 实现 `AttachmentSafetyBadge`（紧凑圆角徽章/盾牌图标，严格使用 `plumePalette` 语义色：`accentDanger`、`accentWarning`、`accentSuccess`）。
   - 实现 `AttachmentSafetyBannerView`（用于附件中心详情页的体检条，支持展示安全通过或逐条风险列表）。
   - 实现高危附件确认弹窗辅助数据结构与 `.alert(...)` ViewModifier，避免在两个视图中重复弹窗逻辑。
4. **阅读区附件条接入（`MessageDetailView+Controls.swift`）**：
   - 在 `attachmentsStrip` 处封装轻量私有容器视图 `MessageAttachmentsStripView`（持有 `@State private var pendingRiskyAttachment`），对每个附件调用 `AttachmentSafetyAnalyzer.assess(...)`：
     - 安全附件保持原有清爽外观；
     - 中/高危附件显示风险图标徽章并丰富 help 提示；
     - 点击高危附件时弹出二次确认 Alert，确认后再调用 `store.downloadAndPreviewAttachment(...)`。
5. **附件中心详情接入（`AttachmentsHubView+Detail.swift`）**：
   - 在 `attachmentStudioCard` 中嵌入 `AttachmentSafetyBannerView`；
   - 在 Quick Look 与打开按钮处对 `.highRisk` 附件先弹出确认 Alert，确认后再继续执行。
6. **单元测试（`AttachmentSafetyTests.swift`）**：
   - 覆盖所有风险类别与组合场景（RTLO + 双扩展名、大写 `.PDF.EXE`、`.xlsm` 宏文档、`.zip` 归档、`application/pdf` + `invoice.html` MIME 失配、正常 `report.pdf`/`photo.png`）；
   - 验证 `sanitizedDisplayName` 剥离了 RTLO 控制字符；
   - 验证 EN / ZH L10n 键 100% 一致性。

## 验证要求
- 编译与测试：`swift build --package-path apple` 与 `swift test --package-path apple --filter AttachmentSafetyTests --disable-xctest`；
- 行数检查：`bash scripts/check-file-lines.sh` 全部通过（确保 `MessageDetailView+Controls.swift` 与 `AttachmentsHubView+Detail.swift` 均 ≤ 800 行）；
- UI 验收：构建 `--fast --install` 后使用 Zero-Hijack 流程在 `--demo` 模式下抓取 `--view unified_inbox --lang en --appearance light` 与 `--view unified_inbox --lang zh-Hans --appearance dark` 截图并通过 `decision-gate ui-qa`。
