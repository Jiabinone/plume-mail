# Spec: Cross-Language AI Search Expansion & Bilingual Query Recall

## 1. 背景与用户痛点
对于跨语言重度办公用户，邮箱中往往混杂着中文、英文甚至日文邮件（例如中文沟通邮件 + 英文 Stripe/AWS `Invoice` / `Receipt` / `Contract Renewal` + 日文 `請求書`）。现有搜索链路存在一个致命痛点：
1. **语言隔离导致零召回**：用户在搜索栏输入「发票」「合同」「机票」「报销」时，SQLite FTS5 / LIKE 只按字面匹配，完全搜不到英文的 `"invoice"`, `"contract"`, `"flight"`, `"reimbursement"` 邮件；反之用英文搜 `"meeting"` 也搜不到纯中文「会议纪要」。
2. **多词默认 `AND` 无法联合召回**：当前 `crates/plume-store/src/ops/search.rs` 将所有 `parsed.text_terms` 用 `AND` 连接，因此即便 AI 或用户把「发票」和 `"invoice"` 同时放进搜索词，也会因为要求同一封邮件同时包含两个词而搜出 0 条结果。
3. **缺少直观的跨语言搜索扩展交互**：用户希望在搜索栏输入任意中文/外文关键词时，能一键用 AI 展开跨语言等价检索词胶囊（如搜 `发票` 出现 `+ invoice`、`+ receipt`、`+ 請求書`、`全部跨语种联合搜`），并随时开关单个扩展词。

## 2. 全栈架构设计（Rust + Swift 端到端，零改动 `lib.rs`/`mod.rs`/`params.rs`）

### 2.1 Rust 存储检索层：支持 `|` 跨语言同义词组 `OR` 联合召回（`crates/plume-store/src/ops/search.rs`）
- 保持原有单关键词和空格分隔多词的 `AND` 语义 100% 不变（零破坏性变更）。
- 当 `parsed.text_terms` 中的某个 `term` 包含管道符 `|` 且按 `|` 拆分、去空白后得到 ≥ 2 个非空备选词（`alts`，上限 8 个防滥用）时，将其识别为**跨语言同义词组（OR-group）**：
  - 对组内每个备选词 `alt` 生成单条匹配子句：
    - 使用安全参数绑定（绝不拼接裸 SQL 字符串）：匹配 `unicode_lower(m.subject) LIKE ? ESCAPE '\' OR unicode_lower(COALESCE(m.from_name, '')) LIKE ? ESCAPE '\' OR unicode_lower(m.from_addr) LIKE ? ESCAPE '\' OR unicode_lower(m.snippet) LIKE ? ESCAPE '\' OR EXISTS (SELECT 1 FROM messages_fts f_s WHERE f_s.message_id = m.id AND unicode_lower(f_s.text_body) LIKE ? ESCAPE '\')`；
  - 将组内子句以 `OR` 连接并整体加括号 `(cond1 OR cond2 OR ...)` 加入 `clauses`（与其他结构化筛选条件 `from:` / `after:` / `has:attachment` 仍保持 `AND` 关系）。
  - 这样 `发票|invoice|receipt` 即可在单次本地 SQLite 查询中同时精准命中 2 字中文词与英文/日文全文，毫秒级返回且完全兼容现有 `StructuredSearchQuery` 协议！

### 2.2 Rust AI 解析层与 Demo 语义同步升级（`crates/plume-ai/src/rules_search.rs` & `crates/plume-daemon/src/rpc/ai_parse_search.rs`）
- **`crates/plume-ai/src/rules_search.rs`**：
  - 在 `AiParsedSearchDraft` 新增可选字段 `#[serde(default, deserialize_with = "deserialize_null_or_string_or_vec")] cross_language_terms: Vec<String>`（零破坏外部兼容）。
  - 强化 `parse_search_query` 的 System Prompt：指示模型在识别到非专有名词的通用办公主题词（如中文搜发票/合同/账单/机票/会议/报价/报销/续约/快递，或英文搜 invoice/contract/meeting/receipt/flight 等）时，在 `cross_language_terms` 返回 1–3 个最核心的跨语言检索等价词（中文输入补英文核心词，英文输入补中文核心词），并在 `explanation` 中简明提及跨语言语义扩展。
  - 组装 `parsed.text_terms` 时：若存在主关键词和 `cross_language_terms`，将最核心的跨语言等价词合并为紧凑的 `orig|alt1|alt2` OR-group（最多 4 个词，去重、剔除 `|` 和多余引号），自动生效 `OR` 跨语言召回！
- **`crates/plume-daemon/src/rpc/ai_parse_search.rs`**：
  - 在 `demo_parse_search_query` 内置 16+ 组高频办公双语同义词映射（如 `发票` ↔ `invoice|receipt`、`账单` ↔ `bill|invoice|billing`、`合同` ↔ `contract|agreement`、`续约` ↔ `renewal|subscription`、`会议` ↔ `meeting|invite|calendar`、`机票`/`航班` ↔ `flight|itinerary`、`快递`/`物流` ↔ `delivery|tracking|shipment`、`验证码` ↔ `otp|verification|code`、`报价` ↔ `quote|proposal|pricing`、`报销` ↔ `expense|reimbursement`、`安全` ↔ `security|alert`、`周报`/`简报` ↔ `digest|weekly|newsletter`）。
  - 确保 `--demo` 模式与真实 AI 模式（`Responses API /responses`）在点击 AI 搜索时都能立刻产出跨语言 `OR` 联合检索结果与清晰解释。

### 2.3 Swift 跨语言搜索扩展引擎（`PlumeTriageKit`）
- **`CrossLanguageSearchModels.swift`**：
  - `CrossLanguageSearchSuggestion`（`Codable, Sendable, Identifiable, Equatable`）：`term: String`、`languageTag: String`（如 `EN`/`ZH`/`JA`）、`isSelected: Bool`。
  - `CrossLanguageSearchExpansion`（`Codable, Sendable, Equatable`）：`sourceTerm: String`、`suggestions: [CrossLanguageSearchSuggestion]`、`latencyMs: Int`、`isDemoFallback: Bool`、`fromCache: Bool`。
- **`CrossLanguageSearchEngine.swift`**：
  - **搜索词提取与重组**：
    - `extractPrimaryKeyword(from searchText: String) -> String?`：跳过结构化 operator（`from:`, `to:`, `has:`, `is:`, `after:`, `before:`, `category:`, `label:`, `account:`），精准提取用户的自由文本核心词（若已是 `a|b|c` 形式则提取首个源词并识别已激活的扩展词）。
    - `togglingExpandedTerm(_ term: String, in searchText: String) -> String` 与 `applyingAllExpandedTerms(_ terms: [String], sourceTerm: String, in searchText: String) -> String`：无损保留所有结构化筛选器（如 `from:stripe.com after:2026-01-01`），仅对文本检索部分优雅增删 `|` OR 扩展词，保证查询幂等、不破坏现有 Search Chips！
    - `activeOrTerms(in searchText: String) -> [String]`：解析当前搜索框内已激活的跨语言扩展词集合。
  - **真实 AI 跨语言词扩展 + 缓存 + 本地词库加速**：
    - 构造轻量 Prompt 调用真实 `store.client.aiTranslateText(subject: keyword, body: prompt, targetLanguage: ...)`（直通 Rust `Responses API (/responses)`），请求返回 3–4 个最常用的跨语种（中/英/日）邮件检索等价词；
    - 容错解析返回词表（去重、过滤标点与过长句子、限 4 个词）；
    - SQLite 持久化缓存键：`xlang_search:<normalizedKeyword>`（复用 `translation.cache_get` / `translation.cache_set`）；
    - 内置本地高频商务中/英/日词库（同时作为秒级即时建议与 `--demo` 离线模式引擎），用户输入常见办公词（如「发票」「合同」「账单」「会议」「机票」「invoice」「contract」「meeting」）时零等待即可看到推荐，点击「AI 深度扩展」可为任意长尾专业词实时调用真实 AI 生成跨语种等价词！
- **`CrossLanguageSearchL10n.swift`**：独立 EN / `zh-Hans` 双语词典（100% 键对称）。

### 2.4 原生 SwiftUI 搜索栏扩展条（`PlumeTriageUI` + `PlumeApp`）
- **`CrossLanguageSearchBarView.swift`**（`PlumeTriageUI`）：
  - 当搜索框存在非空文本关键词时，优雅呈现紧凑的一行/自适应流式跨语言扩展条：
    - 左侧轻徽标「跨语言检索」+ 当前激活态指示；
    - 一排可一键点击的跨语言等价词胶囊（如 `+ invoice` `EN`、`+ receipt` `EN`、`+ 請求書` `JA`），已激活的词高亮为 `accentPrimarySoft` 并显示勾选，点击即刻切换 `a|b` 并触发 `store.loadMessages()` 实时召回；
    - 右侧紧凑按钮：「全部联合」一键激活全部建议词、「AI 扩展」调用真实 AI 挖掘更多跨语种同义词（带加载态与缓存/AI 徽标）；当搜索结果为空且尚未扩展时，以柔和强调边框提示用户一键跨语言召回！
- **`MessageListView+Toolbar.swift`**（当前 531 行，仅增 ≤ 25 行 → ~556 行，远低于 800 行红线）：
  - 在 `aiSearchExplanationPill` 下方挂载 `CrossLanguageSearchBarView(store: store)`。

## 3. 安全与约束
- Rust 严守 `#![forbid(unsafe_code)]`，SQL 全部使用参数绑定杜绝 SQL 注入，严格限制 `|` 拆分项数量（≤ 8）防止恶意超长查询。
- 严禁修改 `crates/plume-ai/src/lib.rs`、`crates/plume-daemon/src/rpc/mod.rs`、`crates/plume-protocol/src/{lib,params}.rs` 等已占用路径。
- 零第三方 Swift 依赖，所有文件 ≤ 800 行。
