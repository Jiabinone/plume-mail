# Spec: 智能规则执行命中审计日志与活动台 (`rule-hit-audit-log-studio`)

## 1. 背景与痛点
Plume Mail 的智能邮件规则引擎（`mail_rules`）已经支持自动执行（`apply_enabled_rules_to_message`）、手动立即运行（`apply_mail_rule_to_existing`）、Sieve 双向迁移与离线冲突模拟器（`RulesAuditorAndSimulatorView`），但 SQLite 中**仅保留了规则维度的聚合计数器 `hit_count` 与 `last_hit_ts`**，缺少逐条可审计的执行历史。

当用户疑惑：*“刚才那封发票去哪了？”*、*“是哪条规则把我老板的邮件标为已读并归档的？”* 或 *“这条新规则最近到底命中了哪些邮件？”* 时，完全无法回溯排障。本票补齐从 Rust 核心模型、SQLite v14 持久化、JSON-RPC 控制面到 SwiftUI 原生规则活动台的全链路闭环。

## 2. 后端设计（Rust `#![forbid(unsafe_code)]`，严格遵循 sibling 扩展模式）
### 2.1 核心类型（`crates/plume-core/src/rule_audit.rs` + `lib.rs` 1 行重导出）
- `RuleTriggerSource`: `AutoSync` (`"auto_sync"`), `ManualRun` (`"manual_run"`), `Unknown`
- `RuleExecutionLogEntry`:
  - `id: String`
  - `rule_id: String`
  - `rule_name: String`
  - `message_id: String`
  - `account_id: String`
  - `message_subject: String`
  - `from_addr: String`
  - `actions_summary: String`（确定性可读摘要，如 `"mark_read, move:Archive, label:Finance"`）
  - `trigger_source: RuleTriggerSource`
  - `executed_at_ts: i64`
- `RuleHitStat`: `{ rule_id, rule_name, hit_count_logged, last_hit_ts }`

### 2.2 协议（`crates/plume-protocol/src/rule_audit.rs` + `lib.rs` 1 行重导出）
- `RuleAuditLogListParams`: `{ rule_id: Option<String>, account_id: Option<String>, limit: Option<usize> }`（`limit` 钳制 `1..=200`，默认 `50`）
- `RuleAuditLogClearParams`: `{ rule_id: Option<String>, older_than_days: Option<u32> }`
- `RuleAuditLogClearResult`: `{ deleted_count: u64 }`

### 2.3 SQLite v14 迁移与持久化（`schema.rs`, `ops/rule_audit.rs`, `store_rule_audit.rs`）
- 在 `crates/plume-store/src/schema.rs` 新增幂等迁移 `v14`：
  ```sql
  CREATE TABLE IF NOT EXISTS rule_execution_logs (
      id TEXT PRIMARY KEY,
      rule_id TEXT NOT NULL,
      rule_name TEXT NOT NULL,
      message_id TEXT NOT NULL,
      account_id TEXT NOT NULL,
      message_subject TEXT NOT NULL DEFAULT '',
      from_addr TEXT NOT NULL DEFAULT '',
      actions_summary TEXT NOT NULL DEFAULT '',
      trigger_source TEXT NOT NULL DEFAULT 'auto_sync',
      executed_at_ts INTEGER NOT NULL
  );
  CREATE INDEX IF NOT EXISTS idx_rule_exec_logs_ts ON rule_execution_logs(executed_at_ts DESC);
  CREATE INDEX IF NOT EXISTS idx_rule_exec_logs_rule ON rule_execution_logs(rule_id, executed_at_ts DESC);
  INSERT OR IGNORE INTO schema_version(version) VALUES (14);
  ```
- 在 `crates/plume-store/src/ops/rule_audit.rs` 实现：
  - `record_rule_execution_in_tx(...)`（写完后自动按 `executed_at_ts DESC` 裁剪保留最新 1,000 条，防止库无限膨胀）；
  - `list_rule_execution_logs(conn, rule_id, account_id, limit)`；
  - `list_rule_hit_stats(conn)`（按 `rule_id` 聚合命中数与最近命中时间）；
  - `clear_rule_execution_logs(conn, rule_id, older_than_days, now_ts)`；
  - `format_rule_actions_summary(actions: &[RuleAction]) -> String`。
- 在 `crates/plume-store/src/ops/rules_apply.rs` 内**保持现有公共函数签名不变**，分别在：
  - `apply_mail_rule_to_existing` 命中时记录 `trigger_source = ManualRun`；
  - `apply_enabled_rules_to_message` 命中时记录 `trigger_source = AutoSync`。
- 在 `crates/plume-store/src/store_rule_audit.rs` 封装 `PlumeStore` 异步方法（`lib.rs` 当前 735 行，仅加 1 行 `mod store_rule_audit;`）。

### 2.4 Daemon JSON-RPC 与 Demo 数据
- 新建 `crates/plume-daemon/src/rpc/rule_audit.rs`（避免膨胀 648 行的 `rpc/rules.rs`），并在 `rpc/mod.rs` 路由 3 个方法：
  - `rules.audit_log`
  - `rules.hit_stats`
  - `rules.clear_audit_log`
- 新建 `crates/plume-daemon/src/demo/rule_audit.rs`（在 `demo/mod.rs` 1 行调用），为 `--demo` 预置 6 条拟真规则执行日志（涵盖 GitHub 通知标已读、Stripe 发票打标财务、Newsletter 自动归档、VIP 告警星标等）。

## 3. 原生 SwiftUI 界面（`Settings → Rules`）
- `apple/Sources/PlumeModels/RuleExecutionLogModels.swift`：`Codable`/`Sendable` 模型镜像、动作令牌本地化摘要辅助函数与筛选工具。
- `apple/Sources/PlumeModels/RuleExecutionLogL10n.swift`：100% EN / ZH-Hans 双语对齐。
- `apple/Sources/PlumeClient/PlumeClient+RuleAuditLog.swift`：`listRuleAuditLog`、`listRuleHitStats`、`clearRuleAuditLog`。
- `apple/Sources/PlumeApp/Views/RuleExecutionLogView.swift`：嵌入 `RulesSettingsTab`（`SettingsView+Rules.swift`，当前 428 行）的 Atelier 规则执行活动日志卡片：
  - 顶部标题、总日志计数徽章、刷新按钮与「清空日志」（含二次确认 alert）；
  - 按规则名称快速筛选下拉 + 触发来源胶囊（全部 / 自动同步 / 手动执行）+ 搜索框；
  - 紧凑时间轴行：规则名胶囊、触发来源标签、邮件主题与发件人、动作摘要胶囊、相对时间、一键 **复制摘要**；
  - 完整加载态、错误条与零记录空态。

## 4. 非目标（Non-Goals）
- 不修改 `crates/plume-cli`（避免与排队中的 `mcp-cli-hygiene-and-outbox-ops-01` 冲突）；
- 不修改 `crates/plume-daemon/src/rpc/rules.rs`（新处理器独立放在 `rpc/rule_audit.rs`）；
- 不在本票内做服务端远程 IMAP 移动回滚（后续可基于 `rule_execution_logs` 按需扩展单条撤销）。

## 5. 验证标准
- `crates/plume-store/src/ops/tests/rule_audit_tests.rs` 覆盖：schema v14 表与索引、`apply_mail_rule_to_existing` 与 `apply_enabled_rules_to_message` 自动落库记录、按 `rule_id`/时间窗筛选与清理、1,000 条上限裁剪、`list_rule_hit_stats` 聚合准确性。
- `apple/Tests/PlumeModelsTests/RuleExecutionLogTests.swift` 覆盖：JSON 解码、动作令牌格式化、筛选逻辑、EN/ZH L10n 100% 键对称性。
- `cargo clippy -p plume-core -p plume-protocol -p plume-store -p plume-daemon --all-targets -- -D warnings`、`cargo test -p plume-store rule_audit_tests`、`swift build --package-path apple`、`swift test --package-path apple --disable-xctest --filter RuleExecutionLogTests` 与 `bash scripts/check-file-lines.sh` 全绿。