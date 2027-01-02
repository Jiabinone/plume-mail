# Ticket 01: AI Translation Memory, Cache Audit & Auto-Translation Policy Hub

## 模式与严格纪律（必读）
- **极速零编译模式**：**严禁编写任何单元测试，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。专注交付高质量、可直接通过编译的生产代码，严格核对 Rust/Swift 类型、import、访问控制（Swift 6 `package`/`public`）和所有 `owned_paths` 文件行数 ≤ 800 行。
- **严禁写入任何真实 API Key**；严禁引入第三方 Swift 依赖；Rust 严禁 `unsafe`。
- 严禁修改 `owned_paths` 以外的任何文件。

## 实施步骤

### 1. Rust Store 层（`crates/plume-store`）
1. 新建 `crates/plume-store/src/ops/translation_memory.rs`（≤ 360 行）：
   - 定义内部行结构与查询函数，全部基于 `ai_cache` 表中翻译记录过滤条件：`kind IN ('email_translation', 'ai.translate_stream') OR cache_key LIKE 'list_row|%'`。
   - `translation_memory_summary(conn)`：查询总条数、总字节数（`COALESCE(SUM(LENGTH(CAST(content_json AS BLOB))), 0)`）、按逻辑分类（`reader` / `stream` / `list_row`）计数与字节数、目标语种分布（从 `cache_key` 或 `content_json` 解析常见 target language）、最早/最新 `created_at_ts`，并从 `sender_preferences` 查询所有 `auto_translate IS NOT NULL OR display_mode IS NOT NULL OR engine IS NOT NULL` 的记录。
   - `translation_memory_list(conn, query, kind, target_language, limit, offset)`：参数化 SQL 查询并提取可读摘要（`cache_key`, `kind`, `target_language`, `source_language`, `subject_preview`, `body_preview`, `byte_size`, `created_at_ts`）。
   - `translation_memory_delete(conn, cache_keys: &[String]) -> StoreResult<(u64, u64)>`：删除指定 `cache_key` 列表并返回 `(deleted_count, reclaimed_bytes)`。
   - `translation_memory_purge(conn, kind, target_language, older_than_days, now_ts) -> StoreResult<(u64, u64)>`：按条件安全删除翻译缓存并返回 `(deleted_count, reclaimed_bytes)`。
2. 在 `crates/plume-store/src/ops/mod.rs` 注册 `mod translation_memory;` 并 re-export 对应函数与结构体。
3. 新建 `crates/plume-store/src/store_translation_memory.rs`（≤ 120 行），在 `impl Store` 上暴露异步封装方法（`translation_memory_summary`、`translation_memory_list`、`translation_memory_delete`、`translation_memory_purge`）。
4. 在 `crates/plume-store/src/lib.rs` 中仅增加 `mod store_translation_memory;` 与必要类型 re-export（确保 `lib.rs` 保持 ≤ 780 行）。

### 2. Rust Protocol & Daemon RPC 层（`crates/plume-protocol`, `crates/plume-daemon`）
1. 新建 `crates/plume-protocol/src/translation_memory.rs`（≤ 180 行）并在 `crates/plume-protocol/src/lib.rs` 导出：
   - `TranslationMemoryKindBreakdown`, `TranslationMemoryLangBreakdown`, `SenderTranslationOverride`, `TranslationMemorySummaryResult`
   - `TranslationMemoryListParams`, `TranslationMemoryEntry`, `TranslationMemoryListResult`
   - `TranslationMemoryDeleteParams`, `TranslationMemoryPurgeParams`, `TranslationMemoryMutationResult`
2. 新建 `crates/plume-daemon/src/rpc/ai_translation_memory.rs`（≤ 360 行）：
   - 实现 `dispatch(state, id, method, params)` 处理：
     - `"ai.translation_memory_summary"`
     - `"ai.translation_memory_list"`
     - `"ai.translation_memory_delete"`
     - `"ai.translation_memory_purge"`
   - 当 `state.demo_mode` 为真且真实 `ai_cache` 暂无翻译条目时，返回丰富的多语种（EN/JA/DE/FR → ZH-Hans/EN）演示记忆条目与演示发件人翻译覆盖，确保 `--demo --open-settings ai` 开箱即有真实数据可浏览、筛选与审计。
3. 在 `crates/plume-daemon/src/rpc/mod.rs` 注册 `mod ai_translation_memory;` 并将上述 4 个 RPC method 路由至 `ai_translation_memory::dispatch`。

### 3. Swift Models & Client 层（`PlumeModels`, `PlumeClient`）
1. 新建 `apple/Sources/PlumeModels/TranslationMemoryModels.swift`（≤ 280 行）：
   - 与 Rust protocol 精确对齐的 `public struct` Codable 模型（snake_case `CodingKeys`）。
   - 域名级自动翻译规则模型 `DomainTranslationRule`（`id`, `pattern`, `matchScope`: `.domain`/`.sender`, `action`: `.autoTranslate`/`.neverTranslate`, `targetLanguage`, `displayMode`, `tone`, `note`, `updatedAt`）以及轻量持久化存储 `TranslationPolicyStore`（demo 模式使用内存态并预置 3 条典型跨语种规则，不污染真实 `UserDefaults`）。
2. 新建 `apple/Sources/PlumeClient/PlumeClient+TranslationMemory.swift`（≤ 120 行）：
   - 实现 `aiTranslationMemorySummary()`, `aiTranslationMemoryList(...)`, `aiTranslationMemoryDelete(cacheKeys:)`, `aiTranslationMemoryPurge(...)`。

### 4. Swift AI 引擎与双语本地化（`PlumeProductivityKit`）
1. 新建 `apple/Sources/PlumeProductivityKit/TranslationMemoryAiModels.swift`（≤ 220 行）：
   - 自然语言策略编译结果 `CompiledTranslationPolicyDraft`、`TranslationPolicyCompileResult`；
   - 术语一致性漂移审计结果 `TranslationTermDriftItem`（`term`, `variants: [String]`, `recommendedTarget`, `rationale`, `affectedCacheKeys: [String]`, `severity`）、`TranslationGlossaryCandidate`、`TranslationConsistencyAuditResult`。
2. 新建 `apple/Sources/PlumeProductivityKit/TranslationMemoryAiL10n.swift`（≤ 340 行）：
   - 完整 EN / ZH-Hans 键对称词典，覆盖卡片、3 个标签页、筛选、导出、自然语言编译与漂移审计全部文案。
3. 新建 `apple/Sources/PlumeProductivityKit/TranslationMemoryAiEngine.swift`（≤ 420 行）：
   - `compileNaturalLanguagePolicies(instruction:existingRules:localeCode:client:isDemo:aiEnabled:)`：优先调用 `client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json")`（Responses API），解析 JSON 并做结构校验与去重；demo 且未开 AI 时返回贴合输入指令的确定性本地解析结果。
   - `auditConsistencyAndDrift(entries:glossaryTerms:localeCode:client:isDemo:aiEnabled:)`：调用 `client.aiCompleteText(...)` 审计缓存译文一致性与术语漂移；demo 且未开 AI 时返回高可信演示漂移报告（含真实可一键锁定的术语与可清除的 `cache_key`）。
   - `exportEntriesAsTSV(_:)` 与 `exportEntriesAsJSON(_:)` 导出辅助方法。

### 5. SwiftUI 工作室与设置挂载（`PlumeProductivityUI`, `PlumeApp`）
1. 新建 `apple/Sources/PlumeProductivityUI/Views/TranslationMemorySettingsCardView.swift`（≤ 240 行）：
   - 在 `Settings -> AI` 展示缓存条数、占用体积、语言数、活跃策略数，并提供一键打开 `TranslationMemoryHubSheetView` 的 Atelier 按钮。
2. 新建 `apple/Sources/PlumeProductivityUI/Views/TranslationMemoryHubSheetView.swift`（≤ 560 行）：
   - 3-Tab Studio Sheet（翻译记忆库 / 自动翻译策略 & NL 编译器 / AI 术语一致性审计），支持搜索、语种/类型筛选、展开预览、单条删除、按天/语种清理、TSV/JSON 复制导出、自然语言编译并一键应用策略。
3. 新建 `apple/Sources/PlumeProductivityUI/Views/TranslationMemoryAiAuditDrawerView.swift`（≤ 320 行）：
   - 展示 AI 术语一致性得分、漂移术语对比卡片、建议词条，支持一键「锁定至术语词库并失效漂移缓存」（联动 `TranslationGlossaryStore` + `aiTranslationMemoryDelete`）。
4. 在 `apple/Sources/PlumeApp/Views/SettingsView+AI.swift` 的 `Translation Engine` `SettingsSectionCard` 之后挂载 `TranslationMemorySettingsCardView(store: store)`（仅增 2-4 行，确保文件总行数 ≤ 760 行）。

## 完成标准（零编译自检清单）
- 所有新建与修改文件均在 `owned_paths` 范围内且每个文件 ≤ 800 行。
- Rust 新增类型、serde 字段名与 Swift `CodingKeys` 100% 一致，无 `unsafe`，无未使用导入/语法错误。
- Swift 跨模块符号正确使用 `public`（`PlumeModels`/`PlumeClient`）或 `package`（`PlumeProductivityKit`/`PlumeProductivityUI`），调用方 `SettingsView+AI.swift` 已有 `import PlumeProductivityUI`。
- EN 与 ZH-Hans 本地化键完全对称，`--demo --open-settings ai` 下所有标签页与按钮均真实可交互、无占位 stub。
