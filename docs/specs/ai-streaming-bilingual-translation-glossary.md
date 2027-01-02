# 沉浸式流式双语翻译与专业术语词库（Streaming Bilingual Translation & Glossary Studio）

## 1. 背景与痛点
当前 Plume Mail 阅读器的 AI 翻译链路（`ai.translate` / `ai.translate_text`）采用同步阻塞调用（`AiClient::complete`）：
1. 翻译较长的外文邮件或富文本 HTML 分段时，用户必须等待全部段落/分块返回后才能看到任何译文，无法享受 Responses API (`/responses`) 的流式逐段输出体验；
2. 缺少专业术语词库（Glossary）与译文风格控制，导致品牌名、产品名、技术缩写（如 `Plume Mail`、`Responses API`、`SLA`、`ARR`）被随意意译或前后译法不统一；
3. 翻译进行中无法主动中止，也无法直观看到段落流式进度。

## 2. 产品目标
1. **端到端流式段落翻译**：新增 `ai.translate_stream` RPC，底层复用 `AiClient::complete_stream`（原生兼容 OpenAI `Responses API (/responses)` SSE `response.output_text.delta` 与 Chat Completions SSE），按 `SUBJECT:` + `[SEG N]` 行协议实时流式输出，SwiftUI 阅读器每收到一段即刻更新双语对照 / 纯译文视图，并支持一键停止流式生成。
2. **专业术语词库（Glossary Studio）**：用户可在阅读器翻译胶囊菜单一键打开「术语词库」弹窗，维护「保留原文（不翻译）」或「强制映射为指定译文」的术语条目，内置技术研发 / 商业财务 / 法务合同三套一键预设，并在请求 `ai.translate_stream` 时注入系统提示词严格约束大模型。
3. **译文风格与智能缓存**：支持 4 种译文风格（自然地道 `natural` / 正式商务 `formal` / 专业技术 `technical` / 忠实直译 `literal`）；SQLite 持久化缓存键包含 `target_language` + `tone` + `glossary_fingerprint` + AI 后端指纹，切换风格或更新词库后自动重新翻译，再次打开零延迟命中缓存。
4. **完整 `--demo` 体验与 EN/ZH 双语对称**：在 `--demo` 未启用真实 AI 时，Daemon 提供真实的逐块流式模拟推送并在模拟译文中应用当前生效的术语词库规则；所有新增 UI 文案集中在独立 `TranslationGlossaryL10n` 中实现完整英文与简体中文双语覆盖。

## 3. 架构设计

### 3.1 Rust `plume-ai` (`crates/plume-ai/src/translation.rs`)
- 新增数据结构：
  - `TranslationGlossaryItem { source: String, target: Option<String>, preserve_original: bool, note: Option<String> }`
  - `TranslationStreamOutput { translated_subject: String, translated_body: String }`
- 新增 `AiClient::translate_stream<F>(&self, subject: &str, body: &str, target_language: &str, tone: &str, glossary: &[TranslationGlossaryItem], on_delta: F) -> Result<TranslationStreamOutput>`：
  - 构造清晰的流式输出系统提示词：
    - 当输入含 `[SEG N]` 标记时，强制输出格式：
      ```text
      SUBJECT: <translated subject if non-empty>
      [SEG 0] <translated segment 0>
      [SEG 1] <translated segment 1>
      ```
    - 严禁输出 JSON、代码块围栏或多余解释文字，保证每个 `[SEG N]` 独立成行，便于客户端实时增量解析。
    - 注入 `tone` 风格指令（`natural` / `formal` / `technical` / `literal`）。
    - 当 `glossary` 非空时，列出最多 40 条生效术语规则（`preserve_original == true` 要求严格保留原文大小写；否则要求统一译为指定 `target`，并附带 `note` 语境提示）。
  - 底层调用 `self.complete_stream(&system, &prompt, on_delta).await`，天然复用 Responses API (`/responses`) 流式事件解析。
  - 提供纯函数 `parse_streaming_translation_output(raw: &str, fallback_subject: &str) -> TranslationStreamOutput`，兼容模型偶发返回纯文本或缺失 `SUBJECT:` 行的降级场景。

### 3.2 Rust `plume-protocol` & `plume-daemon`
- `crates/plume-protocol/src/params.rs` 新增：
  - `TranslationGlossaryParam { source: String, target: Option<String>, preserve_original: bool, note: Option<String> }`
  - `AiTranslateStreamParams { message_id: Option<MessageId>, subject: String, body: String, target_language: Option<String>, tone: Option<String>, glossary: Vec<TranslationGlossaryParam>, stream_id: Option<String>, force_refresh: bool }`
- `crates/plume-protocol/src/results.rs` 新增：
  - `AiTranslateStreamResult { stream_id: String, cached: Option<AiTranslateResult> }`
- `crates/plume-daemon/src/rpc/ai_translate_stream.rs`（新建）并在 `rpc/mod.rs` 注册 `"ai.translate_stream"`：
  - 计算确定性缓存键（基于 `message_id` 或 `subject+body` 的 FNV-1a 哈希 + `target_language` + `tone` + `glossary` 排序指纹 + 后端指纹）；非 `force_refresh` 时若命中 `state.store.get_ai_cache`，立即返回 `cached: Some(...)`。
  - 若 `settings.ai.enabled`：后台 `tokio::spawn` 调用 `client.translate_stream(...)`，向 `state.events_tx` 发送：
    - `DaemonEvent::AiStreamDelta { stream_id, message_id, kind: "translate", delta }`
    - `DaemonEvent::AiStreamCompleted { stream_id, message_id, kind: "translate", result: AiTranslateResult }`（同时写入 `set_ai_cache`）
    - `DaemonEvent::AiStreamError { stream_id, message_id, kind: "translate", error, canceled }`
  - 注册到 `state.active_ai_streams`，天然支持现有 `ai.cancel_stream` 中止！
  - 若未启用 AI 但 `state.config.demo_mode == true`：构建带 `SUBJECT:` 与 `[SEG N]` 的高质量演示流式内容，按 `DEMO_AI_STREAM_CHUNK_DELAY_MS` 逐块推送，并真实演示术语保留/替换逻辑。

### 3.3 Swift 端模型、客户端、状态与阅读器 UI
- `apple/Sources/PlumeModels/Models.swift`：
  - 扩展 `DaemonEvent.aiStreamCompleted` 增加可选字段 `translateResult: AiTranslateResult? = nil`，在 `decode(from:)` 中对 `meta.kind == "translate"` 解码 `AiTranslateResult`。
- `apple/Sources/PlumeModels/TranslationGlossaryModels.swift`（新建）：
  - `TranslationTone`（`natural`, `formal`, `technical`, `literal`）及其双语标签；
  - `TranslationGlossaryEntry`（`id`, `source`, `target`, `preserveOriginal`, `note`, `isEnabled`）及指纹计算 `glossaryFingerprint`；
  - `TranslationGlossaryPreset`（技术研发 / 商业财务 / 法务合同预设词条）；
  - `TranslationGlossaryStore`（`@Observable @MainActor`，持久化至 `UserDefaults`，`--demo` 模式下自动加载隔离演示词库，不污染真实偏好）；
  - `StreamingTranslationParser`：从累积流式原始文本中实时提取 `subject` 与 `[SEG N]` 段落映射（支持尚未收尾的当前行实时显示）；
  - `TranslationGlossaryL10n`：完整 EN / ZH-Hans 字符串映射表。
- `apple/Sources/PlumeClient/PlumeClient+TranslationStream.swift`（新建）：
  - `aiTranslateStream(...) -> AiTranslateStreamResult`。
- `apple/Sources/PlumeAppCore/State/AppStore.swift` & `AppStore+TranslationStream.swift`（新建）& `AppStore+AIAndTranslation.swift` & `AppStore+Events.swift`：
  - `AppStore` 仅新增轻量流式翻译状态字段（严守 ≤ 800 行）；
  - `AppStore+TranslationStream.swift` 负责：
    - 将 HTML 邮箱的 `PreparedHtmlTranslation.uniqueTexts` 或纯文本段落打包为 `[SEG N]` 输入（控制在单次流式上限内，超长文本自动分批串联流式），发起 `aiTranslateStream`；
    - 收到 `kind == "translate"` 的 `aiStreamDelta` 时，调用 `StreamingTranslationParser` 实时解析已到达的 `SUBJECT` 与 `[SEG N]`，即时更新 `activeTranslation`（纯文本双语段落列表与 HTML `renderTranslatedHtml`/`renderBilingualHtml` 均实时刷新），并更新 `streamingTranslatedSegmentCount` / `streamingTotalSegmentCount`；
    - 支持 `cancelActiveTranslateStream()` 与切换邮件时自动取消旧流；
    - 收到 `aiStreamCompleted` 时做最终精确渲染并写入内存缓存。
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift`（新建）：
  - 精致 Atelier 风格术语词库管理弹窗：顶部搜索框 + 预设词包一键导入芯片 + 术语列表（启用开关、原文 → 保留原文徽章或指定译文、备注、删除）+ 底部快速新增表单 + 「应用并重新翻译」主按钮。
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`：
  - 流式翻译进行中在翻译胶囊内显示实时段落进度（如 `3/12`）与可点击的「停止」小按钮；
  - 在地球设置菜单中新增「译文风格（自然/商务/技术/直译）」分段与「术语词库（已启用 N 条）…」入口；
  - 当术语词库有生效词条时，在菜单按钮旁展示精致微徽标提示。

## 4. 非目标
- 不修改 Apple 系统离线翻译（`TranslationSession`）底层引擎逻辑；
- 不引入任何第三方 Swift 包或 Rust `unsafe` 代码；
- 不修改 `en.lproj` / `zh-Hans.lproj` 主表（使用独立 `TranslationGlossaryL10n` 避免跨票冲突）。
