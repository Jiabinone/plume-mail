# Ticket: 邮件列表标题与摘要一键双语翻译（inbox-list-inline-translation-01）

## 目标
在邮件列表顶部工具栏新增一键「列表翻译」开关与模式菜单（译文 / 双语对照 / 目标语言），自动检测列表中的外文邮件，通过 `[SEG N]` 批量调用现有 `ai.translate_text` RPC 与 SQLite 持久化缓存（`translation.cache_get`/`set`），并在 `MessageRowView` 中优雅渲染翻译后的标题与摘要。

## 规格文档
详见 `docs/specs/inbox-list-inline-translation.md`。

## 允许修改/新建的文件（严格限定在 `owned_paths` 内）
- `apple/Sources/PlumeTriageKit/ListTranslationModels.swift`（新建）
- `apple/Sources/PlumeTriageKit/ListTranslationEngine.swift`（新建）
- `apple/Sources/PlumeTriageKit/ListTranslationL10n.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/ListTranslationControlView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`
- `apple/Sources/PlumeApp/Views/MessageListView+Row.swift`

## 实现步骤
1. **模型、批量编解码与本地化 (`PlumeTriageKit`)**
   - 新建 `ListTranslationModels.swift`：定义 `ListTranslationDisplayMode`（`translated` / `bilingual`）、`ListRowTranslation`（`Codable`, `Sendable`, `Equatable`）与持久化键构造器 `list_row|<messageId>|<targetLang>`。
   - 新建 `ListTranslationEngine.swift`：
     - `needsTranslation(message:target:)` 使用 `EmailTranslationHelper.detectSourceLanguageIdentifier` 判断是否与目标语言不同；
     - `encodeBatchPayload` 将最多 6 封邮件的 `subject` 与 `snippet` 编码为 `[SEG 0]`、`[SEG 1]`…；
     - `decodeBatchPayload` 复用 `EmailHtmlTranslator.decodeAiSegmentPayload` 还原每封邮件的 `ListRowTranslation`；
     - 提供高质量 `--demo` 演示译文回退（仅当 `store.isDemoMode && !store.settings.ai.enabled` 时使用）。
   - 新建 `ListTranslationL10n.swift`：提供完整 EN / ZH-Hans 双语文案。
2. **批量翻译控制器与工具栏控件 (`PlumeTriageUI`)**
   - 新建 `InboxListTranslationController.swift`（`@Observable @MainActor package final class`）：
     - 管理开关状态、显示模式、目标语言、内存缓存、进行中进度与错误提示；
     - `syncVisibleMessages(_:store:)`：筛选最多前 24 封需要翻译的外文邮件 → 先查内存缓存与 `store.client.getTranslationCache` → 对未命中项按 6 封/批调用 `store.client.aiTranslateText(subject: "", body: payload, targetLanguage: target.aiLanguageCode)` → 解码并回写 `store.client.setTranslationCache`；
     - 若用户开启了列表翻译但未启用 AI 且不在 `--demo` 模式，展示清晰内联提示引导前往「设置 → AI 助手」。
   - 新建 `ListTranslationControlView.swift`：
     - 打造紧凑、不挤压工具栏的胶囊按钮（含翻译中 `ProgressView` 进度与下拉菜单切换显示模式/目标语言/重新翻译）；
     - 通过 `.task(id:)` 观察当前列表邮件 IDs、开关状态与目标语言变化自动同步翻译。
3. **接入邮件列表工具栏与列表行 (`PlumeApp`)**
   - 在 `MessageListView+Toolbar.swift` 的 `filterTools` 中挂载 `ListTranslationControlView(store: store)`，确保窄列宽下不截断、不换行错位。
   - 在 `MessageListView+Row.swift` 中读取 `InboxListTranslationController.shared.displayTranslation(for: message)`：
     - 有译文时，在 `translated` 模式下展示译文标题 + `译`/`TR` 微徽标 + 译文摘要（tooltip 显示原主题与日期）；
     - 在 `bilingual` 模式下主标题展示译文，其下方展示紧凑单行 `inkTertiary` 原文标题对照，摘要展示译文，且正确兼容悬停快捷操作栏的尾部留白。

## 硬性约束与验收标准（高速开发模式：不写/不跑单测）
- 严禁编写单元测试文件或运行 `cargo test` / `swift test`；
- 严禁修改 `MessageListView.swift`、`MessageListView+Actions.swift` 或任何 Rust 文件；
- 严禁引入第三方 Swift 依赖；所有修改/新建文件行数 ≤ 800 行；
- 验收命令（必须全部通过）：
  1. `bash scripts/check-file-lines.sh`
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`
