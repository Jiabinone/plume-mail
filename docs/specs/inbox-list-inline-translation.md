# 邮件列表标题与摘要一键双语翻译（Inbox List Inline Translation & Batch Cache）

## 1. 背景与痛点
跨语言重度办公用户每天在统一收件箱中会面对大量英文、日文、德文、法文邮件。目前 Plume Mail 仅在打开单封邮件后的阅读器中支持翻译，用户在邮件列表页快速扫视收件箱时，必须逐封点击打开才能读懂外文邮件的主题和摘要，严重拖慢 Triage 决策效率。

## 2. 产品目标
1. **列表工具栏一键翻译开关**：在邮件列表顶部筛选工具栏（`MessageListView+Toolbar.swift`）提供紧凑精致的「列表翻译」胶囊按钮与下拉菜单，支持切换：
   - 开启 / 关闭列表翻译；
   - 显示模式：**译文优先（Translated）** 或 **双语对照（Bilingual）**；
   - 目标语言（默认跟随应用语言：`zh-Hans` / `en` / `ja` / `ko` / `fr` / `de` / `es`）；
   - 显示当前批量翻译进度（如 `翻译中 4/12`）与错误重试入口。
2. **外文自动识别 + `[SEG N]` 批量真实 AI 翻译 + SQLite 持久缓存**：
   - 自动用 `EmailTranslationHelper.detectSourceLanguageIdentifier` 过滤出与目标语言不同的外文邮件，母语邮件保持原样零打扰；
   - 优先从内存与 Daemon SQLite 持久化缓存（现有 `translation.cache_get` / `translation.cache_set`，键 `list_row|<messageId>|<targetLang>`）秒级恢复；
   - 对未命中的可见外文邮件按每批最多 6 封（最多 12 个 `[SEG N]` 片段：每封含主题与摘要）打包调用现有真实 AI RPC `client.aiTranslateText(subject: "", body: segPayload, targetLanguage: target.aiLanguageCode)`（底层直连 `Responses API (/responses)`），利用 `EmailHtmlTranslator.decodeAiSegmentPayload` 精准还原并写入 SQLite 缓存。
3. **优雅不拥挤的列表行渲染**：
   - 在 `MessageRowView`（`MessageListView+Row.swift`）中无缝呈现列表译文：
     - **译文模式**：标题与摘要直接显示为清晰译文，并在标题行旁显示柔和微徽标（`译` / `TR`），悬停 tooltip 保留完整原文标题；
     - **双语模式**：主标题行展示译文，紧接一行轻量化 `inkTertiary` 原文副标题（单行省略），摘要展示译文，视觉层次克制、不破坏紧凑/舒适密度与悬停操作栏避让。
4. **`--demo` 高质量内置体验**：
   - 在 `--demo` 模式且未开启真实 AI 时，内置自然地道的中/英双语演示映射，开启「列表翻译」后立刻可以看到外文演示邮件标题与摘要优雅转为双语对照，无需配置 API Key 也能完整验收交互与视觉。

## 3. 模块划分与架构设计
- `apple/Sources/PlumeTriageKit/ListTranslationModels.swift`（新建）：
  - `ListTranslationDisplayMode`（`translated`, `bilingual`）；
  - `ListRowTranslation`（`messageId`, `targetLanguage`, `sourceLanguageCode`, `translatedSubject`, `translatedSnippet` — `Codable`, `Sendable`, `Equatable`）；
  - `ListTranslationBatchItem`（编码前的批量条目结构）。
- `apple/Sources/PlumeTriageKit/ListTranslationEngine.swift`（新建）：
  - `needsTranslation(message:target:) -> Bool`：基于主题+摘要检测源语言，避免对已是目标语言的邮件发多余请求；
  - `encodeBatchPayload(items:) -> (payload: String, indexMap: [Int: (messageId: String, isSubject: Bool)])`：构造 `[SEG N]` 批量协议文本；
  - `decodeBatchPayload(_:indexMap:target:sources:) -> [ListRowTranslation]`：复用 `EmailHtmlTranslator.decodeAiSegmentPayload` 解析回每封邮件的译文标题与摘要；
  - `demoTranslations(for:target:)`：为 `--demo` 未开 AI 场景提供高质量可读的本地演示译文（绝不堆砌丑陋 `[译文]` 前缀）。
- `apple/Sources/PlumeTriageKit/ListTranslationL10n.swift`（新建）：
  - 完整 EN / ZH-Hans 双语文案表（按钮标签、菜单项、模式说明、状态提示、错误/未配置 AI 引导）。
- `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`（新建）：
  - `@Observable @MainActor package final class InboxListTranslationController`（含 `package static let shared`）；
  - 管理 `isEnabled`、`displayMode`、`targetLanguage`、`translationsByKey`、`isTranslating`、`translatedCount`、`pendingCount`、`lastError`、`needsAiConfig`；
  - 持久化轻量开关偏好（`--demo` 下内存隔离不污染用户 `UserDefaults`）；
  - `syncVisibleMessages(_ messages: [MessageSummary], store: AppStore)`：取消过期任务、先查内存/SQLite 缓存、再按 6 封/批调用 `store.client.aiTranslateText`（或 `--demo` 回退）并逐批回写 SQLite 缓存。
- `apple/Sources/PlumeTriageUI/Views/ListTranslationControlView.swift`（新建）：
  - 轻量工具栏胶囊控件：主点击一键开/关列表翻译，右侧下拉菜单可切换目标语言、译文/双语模式、手动刷新当前列表；
  - 内部通过 `.task(id:)` 监听 `store.messages.map(\.id)` 与开关状态自动触发 `InboxListTranslationController.shared.syncVisibleMessages(...)`，无需修改 `MessageListView.swift`。
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`：
  - 在 `filterTools` 中挂载 `ListTranslationControlView(store: store)`（增量 ≤ 10 行）。
- `apple/Sources/PlumeApp/Views/MessageListView+Row.swift`：
  - 接入 `InboxListTranslationController.shared.displayTranslation(for: message)`，按 `translated` / `bilingual` 模式渲染标题、微徽标与摘要，完整保留无障碍与悬停操作栏布局。

## 4. 非目标
- 不修改任何 Rust 代码与 `MessageListView.swift` / `MessageListView+Actions.swift`；
- 不自动在后台全库批量翻译数千封历史邮件，仅按需翻译当前列表可见批次（最多前 24 封外文邮件）以控制 Token 与耗时。
