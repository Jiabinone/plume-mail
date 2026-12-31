# Spec: `plume` CLI 会话脉络、标签、规则与效能洞察子命令

## 背景与痛点
Plume Daemon 已经通过 JSON-RPC 2.0 完整支持了会话脉络（`messages.thread`）、自定义彩色标签（`labels.list`/`labels.upsert`/`labels.delete`/`messages.set_labels`）、智能邮件规则（`rules.list`/`rules.run`）以及本地收件箱效能洞察（`inbox.insights`），但 `plume` CLI 尚未将这些高频能力暴露为原生子命令。极客用户、Shell 自动化脚本和外部 AI Agent 目前无法在终端里一次性拉取整条会话、批量管理标签、触发过滤规则或输出本地收件箱效能报告。

## 目标与范围
在 `crates/plume-cli` 中以独立模块新增 4 组一级子命令，全部严格遵循现有 `plume` CLI 的 `--json` 机器可读输出与人类可读排版约定，同时支持本地 Unix Socket 与远程 HTTP (`--url` / `--token-file`) 模式：

1. **`plume thread <message_id>`**
   - 调用 `messages.thread` RPC 获取消息所属整条会话（按时间顺序）；
   - 人类模式：打印会话标题、消息总数与按时间线排列的每条消息（序号、状态标记、发件人、日期、摘要与短 ID）；
   - `--json` 模式：透传结构化 JSON 响应。
2. **`plume labels <action>`**
   - `plume labels list` -> `labels.list`：列出所有自定义标签（ID、名称、颜色、关联消息数）；
   - `plume labels create <name> [--color <token>]` -> `labels.upsert`：创建标签；
   - `plume labels delete <label_id>` -> `labels.delete`：删除标签；
   - `plume labels set <message_id> [--label <id>]... [--clear]` -> `messages.set_labels`：为指定邮件设置或清空标签。
3. **`plume rules <action>`**
   - `plume rules list` -> `rules.list`：列出所有智能邮件规则（ID、名称、启用状态、条件数、动作摘要）；
   - `plume rules run [--rule-id <id>] [--account <id>]` -> `rules.run`：对现有邮件追溯执行指定规则或全部启用规则，输出匹配数与更新数。
4. **`plume insights [--days <7|30|90>] [--account <id>]`**
   - 调用 `inbox.insights` RPC 获取本地收件箱效能与通信洞察；
   - 人类模式：清晰打印统计周期、收发总量、未读/待回复数、中位响应耗时、智能分拣占比与 Top 发件人排行；
   - `--json` 模式：透传结构化 JSON 响应。

## 架构与红线约束
- 严格 `#![forbid(unsafe_code)]`，零新增第三方 crate 依赖；
- `commands.rs`（当前 621 行）仅添加 4 个简洁 `CliCommand` 枚举变体并委托给 `workflow_cmds.rs` 中定义的子命令枚举，确保 `commands.rs` 与新文件均远低于 800 行红线；
- 不修改 `plume-daemon`、`plume-store` 或任何 Swift 文件，与前端开发票 100% 物理正交。

## 验收标准
- `cargo clippy -p plume-cli --all-targets -- -D warnings` 零警告；
- `cargo test -p plume-cli` 全部通过，包含针对 4 组命令的 clap 参数解析测试、本地 mock RPC 端到端测试、人类可读格式化与 `--json` 输出校验测试；
- `bash scripts/check-file-lines.sh` 全部通过。
