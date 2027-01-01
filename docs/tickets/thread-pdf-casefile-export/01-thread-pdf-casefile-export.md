# Ticket 01: 整串邮件会话 PDF 案卷导出工坊

- **ID**: `thread-pdf-casefile-export-01`
- **Spec**: `docs/specs/thread-pdf-casefile-export.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--view unified_inbox`
- **Owned Paths**:
  - `apple/Sources/PlumeModels/ThreadCaseFileModels.swift`
  - `apple/Sources/PlumeModels/ThreadCaseFileEngine.swift`
  - `apple/Sources/PlumeModels/ThreadCaseFileL10n.swift`
  - `apple/Sources/PlumeApp/Views/ThreadCaseFileSheetView.swift`
  - `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift`
  - `apple/Sources/PlumeApp/Views/ThreadTimelineFilterBarView.swift`
  - `apple/Tests/PlumeModelsTests/ThreadCaseFileTests.swift`

## 实现步骤
1. 新建 `ThreadCaseFileModels.swift`、`ThreadCaseFileEngine.swift` 与 `ThreadCaseFileL10n.swift`（零第三方依赖；复用 `MessageRedactionEngine.scanText`/`applyRedaction` 实现可选 PII 脱敏；HTML 转义防 XSS；无外部资源/JS；EN/ZH-Hans 100% 键对齐）。
2. 新建 `ThreadCaseFileSheetView.swift`（820×580 双栏 Atelier 弹窗）：左侧提供 3 套预设、内容开关、可选案件备注与消息勾选列表（打开时异步调用 `store.client.readMessage(id:allowRemote:false)` 补齐正文并带上限与 snippet 回退）；右侧用沙盒 `WKWebView`（`allowsContentJavaScript = false` + `WKContentRuleList` 拦截外链）实时预览浅色纸面案卷；支持 `WKWebView.createPDF` + `NSSavePanel` 导出 PDF 及 `NSPrintOperation` 打印。
3. 在 `ThreadTimelineFilterBarView.swift`（439 行）新增紧凑「案卷 PDF / Case File」按钮，并在 `ThreadTimelineView.swift`（630 行）最小接线 `.sheet(isPresented:)`（各 ≤ 20 行）。
4. 新建 `ThreadCaseFileTests.swift` 覆盖时间排序、子集筛选、参与者与附件清单、PII 脱敏、XSS 防护、预设与开关、文件名消毒及 L10n 双语对齐。

## 验收与红线
- 严禁修改 `owned_paths` 以外的文件（尤其避让 `MessageDetailView+Controls.swift`、`MessageRedactionEngine.swift`、`MessageExportHelper.swift`、`Localizable.strings`）。
- 遵守零第三方 Swift 依赖与文件行数红线（生产 ≤ 800 行，测试 ≤ 1000 行）。
- 执行 `bash scripts/check-file-lines.sh`、`swift build --package-path apple --build-tests` 与定向 `swift test --package-path apple --filter ThreadCaseFileTests` 全绿。
