# Ticket: cross-language-ai-search-expansion-01

## 目标
端到端实现「跨语言 AI 语义搜邮件与查询翻译扩展」：让用户在 Plume Mail 搜索栏输入中文（如「发票」「合同」「续约」「会议」）或外文（如 `invoice`、`contract`）时，既能通过点击 AI 搜索自动产出跨语言 `OR` 联合召回，也能通过搜索栏下方的「跨语言扩展胶囊」一键开关英/中/日等价检索词，并在 SQLite 底层实现真正的跨语种联合匹配。

## 严格边界（Owned Paths）
只允许新建或修改以下 8 个文件，严禁修改任何其他文件（严禁碰 `crates/plume-ai/src/lib.rs`、`crates/plume-daemon/src/rpc/mod.rs`、`crates/plume-protocol/src/{lib,params}.rs`）：
- 修改 `crates/plume-store/src/ops/search.rs`（当前 216 行，严控 ≤ 290 行）
- 修改 `crates/plume-ai/src/rules_search.rs`（当前 248 行，严控 ≤ 330 行）
- 修改 `crates/plume-daemon/src/rpc/ai_parse_search.rs`（当前 407 行，严控 ≤ 490 行）
- 新建 `apple/Sources/PlumeTriageKit/CrossLanguageSearchModels.swift`
- 新建 `apple/Sources/PlumeTriageKit/CrossLanguageSearchEngine.swift`
- 新建 `apple/Sources/PlumeTriageKit/CrossLanguageSearchL10n.swift`
- 新建 `apple/Sources/PlumeTriageUI/Views/CrossLanguageSearchBarView.swift`
- 修改 `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`（当前 531 行，严控 ≤ 570 行）

## 实施清单
1. **升级 Rust SQLite 搜索 `OR` 同义词组召回（`crates/plume-store/src/ops/search.rs`）**
   - 检查 `parsed.text_terms`：对不含 `|` 的普通词保持原有 FTS5/LIKE `AND` 路径 100% 不变。
   - 对包含 `|` 且拆分出 ≥ 2 个非空词（取前最多 8 个）的 `term`，为每个备选词构建参数化 `LIKE` 匹配子句（覆盖 `subject` / `from_name` / `from_addr` / `snippet` / `messages_fts.text_body`），以 `OR` 连接并整体包裹 `(...)` 推入 `clauses`。
   - 保持 `#![forbid(unsafe_code)]` 与全参数化绑定，绝无 SQL 注入风险。
2. **升级 Rust AI 检索解析（`crates/plume-ai/src/rules_search.rs` & `crates/plume-daemon/src/rpc/ai_parse_search.rs`）**
   - 在 `AiParsedSearchDraft` 新增可选 `cross_language_terms: Vec<String>`（带 `#[serde(default, deserialize_with = "deserialize_null_or_string_or_vec")]`），升级 `parse_search_query` System Prompt 引导模型返回跨语种核心检索等价词并在 `explanation` 中说明。
   - 当存在主关键词和 `cross_language_terms` 时，将其安全清洗（去 `|`、去重、最多 4 词）组合为 `orig|alt1|alt2` 放入 `parsed.text_terms`；若用户查的是纯专有名词/人名则不强行污染。
   - 在 `ai_parse_search.rs` 的 `demo_parse_search_query` 补充 16+ 组常见办公双语同义词扩展（发票/账单/合同/续约/会议/机票/物流/验证码/报价/报销/安全/周报等），让 `--demo` 模式同样实现中文搜英文邮件。
3. **构建 Swift `PlumeTriageKit` 跨语言搜索引擎**
   - `CrossLanguageSearchModels.swift`：定义 `public` 的 `CrossLanguageSearchSuggestion`、`CrossLanguageSearchExpansion`。
   - `CrossLanguageSearchEngine.swift`：
     - 实现 `extractPrimaryKeyword(from:)`、`activeOrTerms(in:)`、`togglingExpandedTerm(_:in:)`、`applyingAllExpandedTerms(_:sourceTerm:in:)`、`clearingExpandedTerms(in:)`，确保修改文本词时 100% 保留现有结构化搜索芯片（`from:`、`after:`、`has:attachment` 等）。
     - 内置 20+ 组高频商务中/英/日词库用于秒级即时建议与 `--demo` 兜底。
     - 实现面向真实 AI 的跨语种检索词扩展 Prompt 构造、结果解析器与缓存键 `xlang_search:<normalizedKeyword>`。
   - `CrossLanguageSearchL10n.swift`：实现完整对称的 `en` / `zh-Hans` 双语词典。
4. **构建 `CrossLanguageSearchBarView.swift` 并挂载到 `MessageListView+Toolbar.swift`**
   - 在 `CrossLanguageSearchBarView.swift` 渲染紧凑优雅的跨语言搜索建议条：
     - 展示本地即时或 AI 扩展出的等价词胶囊（含语种标签如 `EN` / `ZH` / `JA`），点击即可将当前搜索词切换/追加为 `源词|扩展词` 并自动调用 `store.loadMessages()`；
     - 提供「联合全部」一键启用全部等价词、以及「AI 扩展」按钮（`store.settings.ai.enabled == true` 时调用 `store.client.aiTranslateText` 直通 `Responses API (/responses)` 并写入 `setTranslationCache`，`--demo` 时给出逼真扩展结果并标示 `Demo` 徽标）；
     - 当列表搜索结果为 0 且尚未启用任何跨语言扩展时，给出柔和提示引导用户一键跨语言召回。
   - 在 `MessageListView+Toolbar.swift` 的 `aiSearchExplanationPill` 下方轻量接入 `CrossLanguageSearchBarView(store: store)`（仅在存在搜索文本关键词时展示）。

## 验收与快速验证（高速开发模式）
- **不要编写单元测试，也不要运行 `cargo test` 或 `swift test`**。
- 必须执行并通过以下三项快速检查：
  1. `bash scripts/check-file-lines.sh`（所有新建/修改文件均 ≤ 800 行）
  2. `cargo check --workspace`（Rust 零错误、零 `unsafe` 违规）
  3. `swift build --package-path apple --disable-index-store -debug-info-format none`（Swift 零错误、零 Swift 6 并发告警）
- 核对 `CrossLanguageSearchL10n.swift` 中 `en` 与 `zh-Hans` 键完全一致。
- 严禁写入任何真实 API Key 或占位 stub。
