# Ticket: fts5-index-health-studio-01

## 目标
全栈实现 SQLite FTS5（`messages_fts` / `trigram`）搜索索引健康诊断与安全维护能力，涵盖 `plume-core` 模型、`plume-protocol` 参数、`plume-store` SQLite 检查与事务重建、`plume-daemon` JSON-RPC、`PlumeClient` 及 macOS Atelier 诊断工坊。

## 关键实现提醒
- 经源码核查，`crates/plume-store/src/schema.rs` 中的 `messages_fts` 是 **独立 contentful FTS5 虚表**（非 external-content 表），因此 `Rebuild` **必须**在事务内 `DELETE FROM messages_fts` 后基于 `messages` + `LEFT JOIN message_bodies` 重新批量插入（含 `message_id, account_id, subject, from_name, from_addr, snippet, text_body`），避免漏行未补齐或中断丢索引。
- 若运行环境 SQLite 未启用 `dbstat`，影子表字节统计必须优雅降级为 `dbstat_available: false` 且不报错。

## 归属文件（严禁越界）
- `crates/plume-core/src/search_health.rs`（新建）
- `crates/plume-core/src/lib.rs`（仅注册模块与 re-export）
- `crates/plume-protocol/src/search_health.rs`（新建）
- `crates/plume-protocol/src/lib.rs`（仅注册模块与 re-export）
- `crates/plume-store/src/ops/search_health.rs`（新建）
- `crates/plume-store/src/ops/mod.rs`（仅注册模块与 re-export）
- `crates/plume-store/src/lib.rs`（仅新增 2 个 `StoreHandle` 薄方法，注意当前 736 行 ≤ 800 行）
- `crates/plume-store/src/ops/tests/search_health.rs`（新建）
- `crates/plume-store/src/ops/tests/mod.rs`（仅加 `mod search_health;`）
- `crates/plume-daemon/src/rpc/storage_security.rs`（新增 `search.index_health`、`search.maintain_index` 分支）
- `crates/plume-daemon/src/rpc/mod.rs`（仅将上述 2 个 method 路由至 `storage_security::dispatch`）
- `apple/Sources/PlumeClient/PlumeClient+SearchHealth.swift`（新建）
- `apple/Sources/PlumeModels/SearchIndexHealthModels.swift`（新建）
- `apple/Sources/PlumeModels/SearchIndexHealthL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/SearchIndexHealthSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/StorageAndSyncHealthView.swift`（仅最小接线：紧凑入口行与 sheet 宿主）
- `apple/Tests/PlumeModelsTests/SearchIndexHealthTests.swift`（新建）

## 验收清单
1. Rust 保持 `#![forbid(unsafe_code)]`，`crates/plume-store/src/lib.rs` 严控在 ≤ 800 行。
2. 正确检测健康态、漏索引、孤儿索引，事务性 `Rebuild` 后漂移归零且中英文 trigram 全文检索依然准确命中。
3. `SearchIndexHealthSheetView`（720×540）完整展示健康横幅、KPI、按账户覆盖率、影子表统计、维护操作（重建带二次确认）及 Markdown 诊断报告复制。
4. `SearchIndexHealthL10n` 实现 100% `en` / `zh-Hans` 双语键对齐。
5. 定向 Rust/Swift 单测、`cargo clippy`、`swift build` 及 `bash scripts/check-file-lines.sh` 全绿。
6. 合入主仓后由主控执行 Zero-Hijack `--demo --open-settings connection` 视觉快检。
