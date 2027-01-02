# Ticket: 沉浸式流式双语翻译与专业术语词库（ai-streaming-bilingual-translation-glossary-01）

## 目标
将阅读器的 AI 翻译全面升级为基于 `Responses API (/responses)` 的实时逐段流式双语翻译（`ai.translate_stream`），并内置「译文风格（自然/商务/技术/直译）」与「专业术语词库（Glossary Studio）」管理弹窗，确保真实 AI 接口与 `--demo` 模式下均可丝滑体验。

## 规格文档
详见 `docs/specs/ai-streaming-bilingual-translation-glossary.md`。

## 允许修改/新建的文件（严格限定在 `owned_paths` 内）
- `crates/plume-ai/src/lib.rs`
- `crates/plume-ai/src/translation.rs`（新建）
- `crates/plume-protocol/src/params.rs`
- `crates/plume-protocol/src/results.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/rpc/ai_translate_stream.rs`（新建）
- `apple/Sources/PlumeModels/Models.swift`
- `apple/Sources/PlumeModels/TranslationGlossaryModels.swift`（新建）
- `apple/Sources/PlumeClient/PlumeClient+TranslationStream.swift`（新建）
- `apple/Sources/PlumeAppCore/State/AppStore.swift`
- `apple/Sources/PlumeAppCore/State/AppStore+TranslationStream.swift`（新建）
- `apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift`
- `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`

## 实现步骤
1. **Rust AI 流式翻译引擎 (`crates/plume-ai/src/translation.rs` & `lib.rs`)**
   - 在 `crates/plume-ai/src/lib.rs` 中声明 `mod translation;` 并公开导出 `TranslationGlossaryItem`、`TranslationStreamOutput`、`parse_streaming_translation_output`。
   - 在 `crates/plume-ai/src/translation.rs` 中实现 `AiClient::translate_stream`：
     - 根据 `tone`（`natural`/`formal`/`technical`/`literal`）和 `glossary` 构建严谨的系统提示词（强制 `SUBJECT:` + 每段独立 `[SEG N]` 行输出，严禁 JSON 与代码围栏，严格保留 `preserve_original` 专有名词并遵守自定义译法）。
     - 调用 `self.complete_stream(&system, &prompt, on_delta).await` 直接复用 Responses API (`/responses`) 与 Chat Completions 流式通道。
     - 实现容错的 `parse_streaming_translation_output` 解析完整流输出。
2. **Protocol & Daemon RPC (`crates/plume-protocol` & `crates/plume-daemon`)**
   - 在 `params.rs` / `results.rs` 添加 `TranslationGlossaryParam`、`AiTranslateStreamParams`、`AiTranslateStreamResult`（注意不要超 800 行）。
   - 新建 `crates/plume-daemon/src/rpc/ai_translate_stream.rs` 实现 `handle_ai_translate_stream`，并在 `crates/plume-daemon/src/rpc/mod.rs` 路由 `"ai.translate_stream"`：
     - 构建含 `tone` 与排序后 `glossary` 指纹的 SQLite 缓存键；命中缓存且 `!force_refresh` 时直接返回 `cached: Some(...)`；
     - 启用 AI 时异步流式推送 `AiStreamDelta` / `AiStreamCompleted` / `AiStreamError`（`kind: "translate"`），注册 `active_ai_streams` 支持 `ai.cancel_stream`，完成后写入 `set_ai_cache`；
     - `--demo` 未启用 AI 时提供逐块流式模拟推送，并在模拟译文中应用当前生效术语规则（保留原文或替换目标译文）。
3. **Swift Models & Client (`PlumeModels`, `PlumeClient`)**
   - 更新 `apple/Sources/PlumeModels/Models.swift` 中的 `DaemonEvent.aiStreamCompleted` 支持可选 `translateResult: AiTranslateResult? = nil` 并解码 `kind == "translate"`。
   - 新建 `apple/Sources/PlumeModels/TranslationGlossaryModels.swift`：定义 `TranslationTone`、`TranslationGlossaryEntry`、`TranslationGlossaryPreset`、`TranslationGlossaryStore`（含 `--demo` 独立演示数据）、`StreamingTranslationParser`、`AiTranslateStreamResult` 与完整 EN/ZH `TranslationGlossaryL10n`。
   - 新建 `apple/Sources/PlumeClient/PlumeClient+TranslationStream.swift` 实现 `aiTranslateStream(...)`。
4. **AppStore 流式状态 & 事件闭环 (`PlumeAppCore`)**
   - 在 `AppStore.swift` 仅新增必要的流式翻译存储属性（确保总行数 ≤ 800）。
   - 新建 `AppStore+TranslationStream.swift` 实现 `startStreamingAiTranslation`、`handleTranslateStreamDelta`、`handleTranslateStreamCompleted`、`handleTranslateStreamError`、`cancelActiveTranslateStream`、`setTranslationTone`；HTML 与纯文本邮件均可边流式到达边渲染双语/纯译文内容（对 HTML 节流刷新避免 WKWebView 过度重载，每完成新段落或达到间隔刷新一次，完成时精确全量渲染）。
   - 更新 `AppStore+AIAndTranslation.swift`（AI 引擎分支改走流式、`dismissTranslation` 取消流）与 `AppStore+Events.swift`（分发 `kind == "translate"` 事件）。
5. **Reader UI & Glossary Studio (`PlumeReaderUI`, `PlumeApp`)**
   - 新建 `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift`：打造原生 macOS Atelier 风格术语词库管理窗口（搜索过滤、技术/商务/法务预设一键添加、术语增删改查与开关、保留原文 vs 指定译文模式切换、底部「应用并重新翻译」主 CTA）。
   - 更新 `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift`：流式翻译中展示实时段落进度与停止按钮；菜单栏新增「译文风格」选择与「专业术语词库…」入口（显示启用条数）并绑定展示 `TranslationGlossarySheetView`。

## 硬性约束与验收标准（高速开发模式：不写/不跑单测）
- 严禁编写单元测试文件或运行 `cargo test` / `swift test`；
- 严禁引入第三方 Swift 依赖或 Rust `unsafe` 代码；
- 所有生产文件行数必须 ≤ 800 行；
- 验收命令（必须全部通过）：
  1. `bash scripts/check-file-lines.sh`
  2. `cargo check --workspace`
  3. `swift build --package-path apple --disable-index-store -debug-info-format none`
