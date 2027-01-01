# Ticket: `rule-hit-audit-log-studio-01`

## 目标
实现全栈智能规则执行命中审计日志与活动台（SQLite v14 `rule_execution_logs` + `rules.audit_log` / `rules.hit_stats` / `rules.clear_audit_log` JSON-RPC + SwiftUI `RuleExecutionLogView`），让用户清晰回溯每条规则何时、因何触发、作用于哪封邮件以及执行了哪些动作。

## 边界与 Owned Paths
- Rust 后端：
  - `crates/plume-core/src/rule_audit.rs`（新建）
  - `crates/plume-core/src/lib.rs`（1 行 mod + pub use）
  - `crates/plume-protocol/src/rule_audit.rs`（新建）
  - `crates/plume-protocol/src/lib.rs`（1 行 mod + pub use）
  - `crates/plume-store/src/schema.rs`（新增 v14 表与索引）
  - `crates/plume-store/src/ops/rule_audit.rs`（新建）
  - `crates/plume-store/src/ops/rules_apply.rs`（保持现有公共签名不变，在命中时写入日志）
  - `crates/plume-store/src/ops/mod.rs`（声明并重导出 `rule_audit`）
  - `crates/plume-store/src/store_rule_audit.rs`（新建）
  - `crates/plume-store/src/lib.rs`（仅加 1 行 `mod store_rule_audit;`）
  - `crates/plume-store/src/ops/tests/rule_audit_tests.rs`（新建）
  - `crates/plume-store/src/ops/tests/mod.rs`（声明 `mod rule_audit_tests;`）
  - `crates/plume-daemon/src/rpc/rule_audit.rs`（新建）
  - `crates/plume-daemon/src/rpc/mod.rs`（路由 3 个新 RPC）
  - `crates/plume-daemon/src/demo/rule_audit.rs`（新建）
  - `crates/plume-daemon/src/demo/mod.rs`（调用 demo 种子函数）
- Apple 客户端：
  - `apple/Sources/PlumeModels/RuleExecutionLogModels.swift`（新建）
  - `apple/Sources/PlumeModels/RuleExecutionLogL10n.swift`（新建）
  - `apple/Sources/PlumeClient/PlumeClient+RuleAuditLog.swift`（新建）
  - `apple/Sources/PlumeApp/Views/RuleExecutionLogView.swift`（新建）
  - `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`（最小增量嵌入 `RuleExecutionLogView`）
  - `apple/Tests/PlumeModelsTests/RuleExecutionLogTests.swift`（新建）

严禁修改 `crates/plume-cli/`、`crates/plume-daemon/src/rpc/rules.rs` 或其他未列出文件。

## 验收标准
1. 严格保持 `#![forbid(unsafe_code)]`，所有生产文件 ≤ 800 行、测试 ≤ 1,000 行。
2. SQLite v14 迁移幂等，不破坏既有 `assert!(version >= 10/13)` 测试；日志表自动保留最新 1,000 条。
3. 手动执行（`apply_mail_rule_to_existing`）与自动规则（`apply_enabled_rules_to_message`）均准确写入执行记录并区分 `manual_run` / `auto_sync`。
4. `--demo --open-settings rules` 开箱展示 6 条拟真规则执行日志，支持按规则筛选、按来源筛选、搜索、刷新与带确认清空。
5. `RuleExecutionLogL10n` 实现 100% EN / ZH-Hans 键集对称。
6. 定向 Rust clippy/test、Swift build/test 与 `bash scripts/check-file-lines.sh` 全部通过。

## UI QA 启动参数
- `--open-settings rules`（Light/Dark × EN/ZH-Hans，滚动验收规则执行活动日志卡片）