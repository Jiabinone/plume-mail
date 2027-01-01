# compose-pdf-encrypt-guard-01 — 写信附件 PDF 密码加密与权限锁定工坊

## Goal
在写信窗附件预算条（`ComposeAttachmentBudgetBarView`）内提供原生零依赖 PDF 密码加密、打印/复制权限锁定、随机强口令生成与“防密码同信外泄”检测预警，全链路端到端闭环且支持 `--demo`（`PLUME_DEMO_ATTACHMENTS=budget`）交互演示。

## Owned Paths
- `apple/Sources/PlumeModels/PdfEncryptModels.swift` (new)
- `apple/Sources/PlumeModels/PdfEncryptEngine.swift` (new)
- `apple/Sources/PlumeModels/PdfEncryptL10n.swift` (new)
- `apple/Sources/PlumeApp/State/AppStore+ComposePdfEncrypt.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposePdfEncryptPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeAttachmentBudgetBarView.swift` (modify, keep <= 800 lines)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (modify, keep <= 800 lines)
- `apple/Tests/PlumeModelsTests/ComposePdfEncryptTests.swift` (new)

## Acceptance Criteria
1. **模型与加密引擎**：实现 `PdfEncryptionOptions`、`PdfPasswordStrength`、`PdfEncryptResult`、`PdfPasswordLeakMatch`、`PdfEncryptError` 与 `PdfEncryptEngine`（纯 `PDFKit` + `Security` `SecRandomCopyBytes`）。
2. **强制二次校验**：`encryptPdf` 写入后必须重新用 `PDFDocument(data:)` 打开并确认 `isEncrypted && isLocked` 且空密码无法解锁，再返回加密字节；拒绝已加密 PDF 与不足 6 位或纯空白密码。
3. **口令生成与强度评估**：提供 `generateStrongPassphrase` / `generateRandomToken`（严格使用 `SecRandomCopyBytes`）与 0..100 强度评分。
4. **防密码同信外泄护栏**：实时检测 `composeSubject` 与 `composeBody` 是否误包含已加密附件的密码；命中时在浮层与预算条下方展示 danger 预警横幅（预警文案不回显明文密码）。
5. **零落盘会话追踪**：`AppStore+ComposePdfEncrypt.swift` 仿照 `ComposeWatermarkSessionTracker` 模式，不修改 `AppStore.swift`；明文密码仅驻留内存并在 `sessionId` 变更时自动清空。
6. **最小接线与兼容**：`ComposeAttachmentBudgetBarView` 新增参数均提供默认 `nil` / `""` 值，保持向后兼容；`ComposeWindowView+Toolbar.swift` 透传 `subject`/`body` 与回调。
7. **双语与 Demo**：`PdfEncryptL10n` 达成 100% EN/ZH-Hans 键与占位符对齐；在 `--demo` 且 `PLUME_DEMO_ATTACHMENTS=budget` 下可直接操作演示 PDF 加密与复制口令。
8. **红线与测试**：无第三方依赖；所有新建/修改文件严格符合行数红线（生产 `<= 800`，测试 `<= 1000`）；`ComposePdfEncryptTests` 全部通过。

## Verification Commands
- `bash scripts/check-file-lines.sh`
- `swift test --package-path apple --disable-xctest --filter ComposePdfEncryptTests`
- `swift build --package-path apple --target PlumeApp`
