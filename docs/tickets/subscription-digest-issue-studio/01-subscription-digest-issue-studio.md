# Ticket: subscription-digest-issue-studio-01

- **Spec**: `docs/specs/subscription-digest-issue-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--view unified_inbox"]`
- **Owned Paths**:
  - `apple/Sources/PlumeModels/SubscriptionDigestModels.swift` (new)
  - `apple/Sources/PlumeModels/SubscriptionDigestEngine.swift` (new)
  - `apple/Sources/PlumeModels/SubscriptionDigestL10n.swift` (new)
  - `apple/Sources/PlumeApp/Views/SubscriptionDigestIssueSheetView.swift` (new)
  - `apple/Sources/PlumeApp/Views/SubscriptionHubView.swift` (minimal wiring <= 28 lines; current 601 lines, must stay <= 800)
  - `apple/Tests/PlumeModelsTests/SubscriptionDigestTests.swift` (new)

## 任务清单
1. 新建 `SubscriptionDigestModels.swift`（时间窗、分组模式、导出格式、主题桶、文章条目、分节与合刊模型）。
2. 新建 `SubscriptionDigestEngine.swift`（基于 `SubscriptionSenderSummary` 与 `MessageSummary` 聚合去重、HTML/页脚/追踪参数清洗、中英混合阅读时长、确定性关键句提取、来源/主题分组、Markdown 与防 XSS 浅色纸面 HTML 导出器、高质量 `--demo` 合刊样本）。
3. 新建 `SubscriptionDigestL10n.swift`（EN 与 ZH-Hans 键值/占位符 100% 对称）。
4. 新建 `SubscriptionDigestIssueSheetView.swift`（820×600 Atelier 杂志风合刊 Sheet：报头、时间窗/分组/仅未读切换、可折叠 `ScrollViewReader` 目录、阅读流卡片、打开原邮件、复制 Markdown、导出 HTML、全部标记已读并归档且 `--demo` 安全隔离）。
5. 在 `SubscriptionHubView.swift` 顶栏紧邻 `ai_digest` 按钮左侧挂载紧凑「合刊」按钮（`.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)` 防折行）并接入 `.sheet(isPresented: $showDigestIssue)`。严禁修改 `SubscriptionFeedView.swift`。
6. 新建 `SubscriptionDigestTests.swift` 覆盖时间窗、过滤、清洗、时长、分组守恒、Markdown/HTML XSS 防护、`--demo` 样本与 EN/ZH 本地化对齐校验。

## 验收命令
- `swift test --package-path apple --disable-xctest --filter SubscriptionDigestTests`
- `bash scripts/check-file-lines.sh`
