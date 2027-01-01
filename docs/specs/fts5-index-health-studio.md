# Spec: SQLite FTS5 搜索索引健康诊断与安全重建工坊 (`fts5-index-health-studio`)

## 1. 背景与痛点
Plume Mail 的核心差异化卖点之一是本地毫秒级全文检索（含 SQLite `messages_fts` 虚表与 `tokenize='trigram'` 中文子串检索）。但随着批量同步、`.eml/.mbox` 导入、跨版本迁移或异常断电，FTS5 索引可能悄然出现行数漂移、碎片膨胀或内部不一致，导致用户“明明有邮件却搜不到”。目前 `storage.stats` 仅汇报数据库与附件缓存总字节，**用户与排障流程完全无法观测 `messages_fts` 的健康状态、按账户覆盖率与影子表占用，也无法在不动用删库重置的前提下安全执行 `integrity-check`、`rebuild` 或 `optimize`**。

本票全栈补齐 Rust `#![forbid(unsafe_code)]` 后端 + JSON-RPC + Swift `PlumeClient` + macOS Atelier 诊断工坊。

## 2. 后端设计（纯 Rust `#![forbid(unsafe_code)]`）
### 2.1 领域模型 (`crates/plume-core/src/search_health.rs`)
- `SearchIndexStatus`: `Healthy` | `Drift` | `Corrupt`
- `SearchIndexAction`: `IntegrityCheck` | `Rebuild` | `Optimize`（`snake_case` 序列化）
- `AccountIndexCoverage`: `account_id`, `display_name`, `message_count`, `body_cached_count`, `indexed_count`, `missing_count`, `coverage_pct`
- `FtsShadowTableStat`: `table_name`（如 `messages_fts_data`, `messages_fts_idx`, `messages_fts_content`, `messages_fts_docsize`, `messages_fts_config`）, `estimated_bytes`（优先读取 `dbstat`，不支持时安全回退 `0` 并置 `size_available: false`）
- `SearchIndexHealthReport`: `status`, `tokenizer`（`"trigram"`）, `message_count`, `body_cached_count`, `fts_row_count`, `orphan_fts_count`, `missing_fts_count`, `drift_count`, `coverage_pct`, `fts_total_bytes`, `dbstat_available`, `integrity_ok: Option<bool>`, `integrity_detail: Option<String>`, `accounts: Vec<AccountIndexCoverage>`, `shadow_tables: Vec<FtsShadowTableStat>`, `checked_at_ts: i64`
- `SearchIndexMaintenanceResult`: `action`, `succeeded`, `duration_ms`, `message: Option<String>`, `before: SearchIndexHealthReport`, `after: SearchIndexHealthReport`

### 2.2 协议参数 (`crates/plume-protocol/src/search_health.rs`)
- `SearchIndexHealthParams`: `{ run_integrity_check: Option<bool> }`（默认 `false`，保持轻量只读快检）
- `SearchMaintainIndexParams`: `{ action: SearchIndexAction }`
- 在 `crates/plume-protocol/src/lib.rs` re-export 参数与核心结果类型。

### 2.3 SQLite 操作 (`crates/plume-store/src/ops/search_health.rs`)
基于既有 `messages`、`message_bodies` 与 `messages_fts`（`schema.rs` 115 行，`tokenize='trigram'`）：
1. `compute_search_index_health(conn, run_integrity_check, now_ts)`:
   - 精确统计 `messages` 总数、`message_bodies` 缓存数、`messages_fts` 行数；
   - 计算 `missing_fts_count`（在 `messages` 中但不在 `messages_fts`）与 `orphan_fts_count`（在 `messages_fts` 中但不在 `messages`），`drift_count = missing + orphan`；
   - 按 `account_id` 关联 `accounts` 汇总覆盖率并按 `message_count` 降序；
   - 检测影子表存在性，若当前 SQLite 构建支持 `dbstat` 则统计 `SUM(pgsize)`，否则安全降级 `dbstat_available = false` 绝不报错；
   - 若 `run_integrity_check == true`，执行 `INSERT INTO messages_fts(messages_fts) VALUES('integrity-check')` 捕获错误详情并标记 `Corrupt`。
2. `maintain_search_index(conn, action, now_ts)`:
   - 执行前采集 `before` 快照；
   - `IntegrityCheck`：执行 FTS5 完整性检查；
   - `Rebuild`：在事务内安全依据 `messages` + `LEFT JOIN message_bodies` 同步重建 `messages_fts`（注意：`messages_fts` 在当前 schema 中为独立 contentful FTS5 虚表，**非 external-content 表**，因此不可只跑 `VALUES('rebuild')` 否则不会补齐漏行！必须先 `DELETE FROM messages_fts` 再按现有 `messages` + `message_bodies` 的 `COALESCE(text_body, '')` 批量 `INSERT INTO messages_fts(message_id, account_id, subject, from_name, from_addr, snippet, text_body)` 重建，并在出错时自动回滚事务，保证零数据丢失！）；
   - `Optimize`：执行 `INSERT INTO messages_fts(messages_fts) VALUES('optimize')` 合并 B-Tree 分段；
   - 执行后采集 `after` 快照并记录 `duration_ms`。
3. 在 `crates/plume-store/src/lib.rs`（当前 736 行）新增 `StoreHandle::get_search_index_health` 与 `StoreHandle::maintain_search_index` 两个薄封装方法（控制在 ~25 行内，远离 800 行红线）。

### 2.4 Daemon RPC (`crates/plume-daemon/src/rpc/storage_security.rs` & `mod.rs`)
- 新增两个方法路由：`search.index_health` 与 `search.maintain_index`；
- 在 `--demo` 模式下因为守护进程本身运行真实 SQLite 演示库，天然返回真实的 FTS5 统计与按账户覆盖率，并支持无风险实测检查/优化/重建！

## 3. Swift 客户端与 Atelier UI
1. `apple/Sources/PlumeClient/PlumeClient+SearchHealth.swift`：封装 `getSearchIndexHealth(runIntegrityCheck:)` 与 `maintainSearchIndex(action:)`。
2. `apple/Sources/PlumeModels/SearchIndexHealthModels.swift`：严格 `Codable` 镜像模型、状态配色/语义辅助、格式化工具与 `exportMarkdownReport()`（零明文邮件正文，纯诊断元数据）。
3. `apple/Sources/PlumeModels/SearchIndexHealthL10n.swift`：100% `en` / `zh-Hans` 双语键对齐。
4. `apple/Sources/PlumeApp/Views/SearchIndexHealthSheetView.swift`（720×540 Atelier 弹窗）：
   - 顶部健康状态横幅（Healthy 绿 / Drift 橙 / Corrupt 红 + Tokenizer `trigram` 徽章）；
   - KPI 指标条（总邮件 / 已索引 / 漏索引 / 孤儿项 / FTS 占用）；
   - 按账户索引覆盖率进度条列表；
   - 影子表结构明细（优雅处理 `dbstat_available == false` 提示）；
   - 运维按钮栏：「完整性检查」、「优化分段」、「重建索引」（Rebuild 带二次确认弹框，操作完成后展示前后对比提示条）+ 「复制 Markdown 诊断报告」。
5. `apple/Sources/PlumeApp/Views/StorageAndSyncHealthView.swift`（当前 501 行）：在存储卡片下方挂载紧凑的入口行/卡片，展示当前状态徽章与「搜索索引健康…」按钮。

## 4. 非目标（Non-Goals）
- 不修改 SQLite schema 版本，不改动既有搜索分词器或查询语义；
- 不新增第三方 Rust/Swift 依赖，严守 `#![forbid(unsafe_code)]`；
- 不修改在途占用的任何文件。

## 5. 验证标准
- Rust：`crates/plume-store/src/ops/tests/search_health.rs` 覆盖健康库检测、人为删行/插孤儿行触发 `Drift` 判定、事务性 `Rebuild` 精确消除漂移并保留全文检索可用性（含中文 trigram 检索命中）、`Optimize` 与 `IntegrityCheck` 正常执行。
- Swift：`apple/Tests/PlumeModelsTests/SearchIndexHealthTests.swift` 覆盖 JSON 解码（含 `dbstat_available=false`）、状态计算、Markdown 报告导出、EN/ZH 100% 双语键对齐。
- `cargo clippy -p plume-core -p plume-protocol -p plume-store -p plume-daemon --all-targets -- -D warnings`、`cargo test -p plume-store search_health`、`swift test --package-path apple --disable-xctest --filter SearchIndexHealthTests` 与 `bash scripts/check-file-lines.sh` 全绿。
