# Ticket: `compose-reply-context-drawer-01`

- **Spec**: `docs/specs/compose-reply-context-drawer.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--view unified_inbox"]`
- **Owned Paths**:
  - `apple/Sources/PlumeModels/ComposeReplyContextModels.swift`
  - `apple/Sources/PlumeModels/ComposeReplyContextL10n.swift`
  - `apple/Sources/PlumeModels/ComposeModels.swift`
  - `apple/Sources/PlumeApp/Views/ComposeReplyContextDrawerView.swift`
  - `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
  - `apple/Sources/PlumeApp/State/AppStore+Compose.swift`
  - `apple/Tests/PlumeModelsTests/ComposeReplyContextTests.swift`

## 实施清单
1. **`apple/Sources/PlumeModels/ComposeReplyContextModels.swift`（新建）**：
   - 定义 `ComposeReplyContextKind` 与 `ComposeReplyContext`；
   - 实现 `normalizePlainBody(bodyText:bodyHtml:maxCharacters:)`（优先纯文本，回退纯 Swift HTML 剥离与常见实体解码 `&amp;`/`&lt;`/`&gt;`/`&nbsp;`/`&quot;`/`&#39;`，折叠连续空行并记录截断标志）；
   - 实现 `ComposeReplyContext.from(detail:kind:)`、`formattedQuoteBlock(maxLines:)`、`appendQuote(to currentBody:)` 及 `demoSample(localeCode:)`。
2. **`apple/Sources/PlumeModels/ComposeReplyContextL10n.swift`（新建）**：
   - 定义完整 EN/ZH 双语键（抽屉标题、回复/回复全部/转发徽章、展开/收起、插入引用、复制原文、已复制反馈、附件数提示、截断提示、快捷键提示等）。
3. **`apple/Sources/PlumeModels/ComposeModels.swift`**：
   - 在 `ComposeState` 新增 `public var replyContext: ComposeReplyContext? = nil` 字段，确保现有构造调用完全向后兼容。
4. **`apple/Sources/PlumeApp/State/AppStore+Compose.swift`**：
   - 在 `prepareReply(detail:replyAll:)` 与 `prepareForward(detail:)` 中设置 `composeState.replyContext`；
   - 在 `prepareNewCompose()` 与 `prepareEditDraft(detail:)` 中置 `nil`（仅增约 4–6 行，确保文件仍在 800 行红线以内）。
5. **`apple/Sources/PlumeApp/Views/ComposeReplyContextDrawerView.swift`（新建）**：
   - 实现可折叠原邮件参考抽屉：收起态为单行紧凑胶囊条（显示原件类型徽章、发件人、日期、附件数与展开按钮），展开态展示元数据摘要、附件名称列表、可选择文本的滚动原文以及「插入引用」「复制原文」按钮。
6. **`apple/Sources/PlumeApp/Views/ComposeWindowView.swift`**：
   - 新增 `@State var showReplyContextDrawer: Bool = false`；
   - 在 `composeHeaderFields` 与正文编辑区之间条件渲染 `ComposeReplyContextDrawerView`，接入「插入引用」回调（更新 `store.composeState.body` 并触发 `draftSaved = false; scheduleDraftAutosave()`），绑定 `⌥⌘O` 快捷切换，并在切换 `composeState.sessionId` 时重置折叠状态。
7. **`apple/Tests/PlumeModelsTests/ComposeReplyContextTests.swift`（新建）**：
   - 覆盖 `from(detail:kind:)` 纯文本优先、HTML 回退清洗与实体解码、长文截断、`formattedQuoteBlock` 与 `appendQuote(to:)` 换行拼接、`demoSample` 以及 `ComposeReplyContextL10n` EN/ZH 键 100% 对齐。

## 验证命令
```bash
swift test --package-path apple --disable-xctest --filter ComposeReplyContextTests
bash scripts/build-macos-app.sh --fast --install
bash scripts/check-file-lines.sh
```
并按 `AGENTS.md` 执行 Zero-Hijack 后台截图与 `decision-gate` `ui-qa` 验收。
