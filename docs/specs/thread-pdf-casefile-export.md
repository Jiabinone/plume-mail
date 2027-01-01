# 整串邮件会话 PDF 案卷导出工坊（Thread PDF Case File Studio）

## 1. 背景与痛点
现有 `print-and-export` 仅支持将**单封**邮件打印或导出为 PDF/Markdown/EML。但在法务纠纷、供应商议价、财务报销审核、HR 沟通留痕与项目交接等真实高频场景下，用户需要将**整串多封往来会话**打包成一份版式严谨、浅色纸面、带封面摘要与页码的归档级 PDF 案卷。手动逐封打印拼接既耗时又容易漏掉参与人、时间线、附件清单或泄露敏感 PII 信息。

## 2. 目标与非目标
### 目标
- **纯本地零第三方依赖**：使用内置 `WKWebView.createPDF` + `NSPrintOperation` + `NSSavePanel`，全程 `allowsContentJavaScript = false` 并屏蔽所有远程 `http(s)` 资源。
- **可直接复用 `MessageRedactionEngine`**：一键开启「隐私脱敏模式」，自动打码邮箱/电话/卡号/密钥等敏感信息，且不修改 `MessageRedactionEngine.swift`。
- **820×580 双栏导出工坊（`ThreadCaseFileSheetView`）**：
  - **左侧配置栏**：
    - 3 套版式预设：`legal`（严谨归档/等宽头部）、`briefing`（清爽纪要）、`reimbursement`（财务报销凭证）；
    - 开关选项：包含封面摘要页、目录索引、参与者名册、附件清单、邮件技术头（时间/Message-ID/收抄送）、PII 隐私脱敏；
    - 会话消息勾选列表（支持全选/反选，可剔除无关抄送或噪音回执）；
    - 增量水合提示（通过 `store.client.readMessage(id:allowRemote:false)` 安全拉取缺失正文，带上限保护并在失败时平滑回退至 `summary.snippet`）。
  - **右侧实时浅色纸面预览**：沙盒 `WKWebView` 实时渲染即将导出的 HTML5 案卷（无论应用处于浅色还是深色模式，PDF 始终使用高对比浅色纸面排版），底部展示预计消息数、参与人数、附件数与脱敏命中计数。
  - **导出与打印**：支持「导出 PDF…」(`NSSavePanel` + `WKWebView.createPDF`)、「打印…」(`NSPrintOperation`) 与「复制 HTML 摘要」或纯成功 Toast 反馈。
- **干净入口**：在 `ThreadTimelineFilterBarView` 紧邻「简报」与「复制纪要」旁新增紧凑按钮「案卷 PDF / Case File」，由 `ThreadTimelineView` 挂载 `.sheet(isPresented:)`。
- **100% EN / ZH-Hans 双语对齐**：独立 `ThreadCaseFileL10n.swift`，不修改 `Localizable.strings`。

### 非目标
- 不修改 `MessageExportHelper.swift`、`MessageRedactionEngine.swift`、`MessageDetailView*.swift`、`Localizable.strings` 或 Rust 代码。
- 不将二进制附件文件本体合并进 PDF（仅生成清晰的附件名/类型/大小清单表）。

## 3. 架构设计
1. `apple/Sources/PlumeModels/ThreadCaseFileModels.swift`
   - `ThreadCaseFilePreset`: `.legal` / `.briefing` / `.reimbursement`
   - `ThreadCaseFileOptions`: `preset`, `includeCover`, `includeTOC`, `includeParticipants`, `includeAttachments`, `includeHeaders`, `redactPII`, `caseTitle`, `referenceNote`
   - `ThreadCaseFileParticipant`: `displayName`, `email`, `domain`, `messageCount`, `isExternal`
   - `ThreadCaseFileAttachmentRow`: `messageIndex`, `filename`, `contentType`, `sizeBytes`
   - `ThreadCaseFileEntry`: `id`, `index`, `subject`, `from`, `to`, `cc`, `dateTs`, `messageIdHeader`, `bodyText`, `attachments`, `redactionCount`
   - `ThreadCaseFileDocument`: `title`, `preset`, `generatedAtTs`, `dateRangeText`, `participants`, `entries`, `attachmentManifest`, `totalRedactionCount`, `html`
2. `apple/Sources/PlumeModels/ThreadCaseFileEngine.swift`
   - `buildParticipants(from:) -> [ThreadCaseFileParticipant]`（按发件频次降序、域名归类）
   - `sanitizeFilename(title:) -> String`（复用安全路径清洗规则，防 `/`、`..`、控制字符、超长 Unicode 截断，固定 `.pdf` 后缀）
   - `escapeHTML(_:) -> String`（彻底转义 `& < > " '`，杜绝标题/发件人/正文 XSS 注入）
   - `buildDocument(messages:detailsById:options:nowTs:localeCode:) -> ThreadCaseFileDocument`
     - 按时间升序排列选中消息；
     - 开启 `redactPII` 时调用 `MessageRedactionEngine.scanText` + `applyRedaction` 对主题与正文脱敏并累计命中数；
     - 生成自包含浅色纸面 HTML5 文档（`@page` 打印边距、封面、TOC 锚点、参与者表格、附件清单表、`break-inside: avoid` 防断页卡片、无 JS、无外部 URL）。
3. `apple/Sources/PlumeModels/ThreadCaseFileL10n.swift`
   - 完整 EN / ZH-Hans 字符串表。
4. `apple/Sources/PlumeApp/Views/ThreadCaseFileSheetView.swift`
   - 820×580 Atelier 工坊视图（左侧配置 + 消息勾选，右侧 `WKWebView` 沙盒预览，`allowsContentJavaScript = false` + `WKContentRuleList` 拦截外链），导出 PDF / 打印。
5. `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift`（630 行）& `ThreadTimelineFilterBarView.swift`（439 行）
   - 最小接线（各 ≤ 20 行）。

## 4. 验收标准与测试
- `apple/Tests/PlumeModelsTests/ThreadCaseFileTests.swift` 覆盖：
  - 按时间升序编排与消息子集勾选过滤；
  - 参与者聚合排序与附件清单汇总；
  - 开启 `redactPII` 时自动脱敏邮箱/电话/令牌并正确累计 `totalRedactionCount`；
  - XSS 转义验证（恶意 `<script>` / `onerror=` 主题与发件人被完全转义，HTML 不含 `<script`）；
  - 3 套预设渲染差异与封面/目录/附件清单开关有效性；
  - `sanitizeFilename` 安全性与 `ThreadCaseFileL10n` EN / ZH-Hans 键 100% 对齐。
- `bash scripts/check-file-lines.sh`、`swift build --package-path apple --build-tests` 与 `swift test --package-path apple --filter ThreadCaseFileTests` 全绿。
- Zero-Hijack UI 快检：`--demo --view unified_inbox`（Light/Dark × EN/ZH-Hans）展开多封会话时间轴确认按钮排版无裁切与折行错位。
