# Ticket: mcp-cli-calendar-and-dossier-ops-01 — MCP 3.5 日程会议、线程 Markdown 归档与联系人治理工具集

## 所属规格
- `docs/specs/mcp-cli-calendar-and-dossier-ops.md`

## 目标范围（Owned Paths）
- `crates/plume-cli/src/mcp/calendar_dossier_ops.rs`（新建）
- `crates/plume-cli/src/mcp/calendar_dossier_ops_tests.rs`（新建）
- `crates/plume-cli/src/mcp/mod.rs`（注册模块与测试模块）
- `crates/plume-cli/src/mcp/tools.rs`（轻量接入工具层级、列表、调用与资源分派，严控 ≤ 795 行）
- `crates/plume-cli/src/mcp/prompts.rs`（新增 `meeting_prep_briefing` Prompt）

## 实施清单
1. **核心模块 (`crates/plume-cli/src/mcp/calendar_dossier_ops.rs`)**：
   - 导出 `calendar_dossier_tool_tier`, `calendar_dossier_tools`, `call_calendar_dossier_tool`, `calendar_dossier_resources`, `read_calendar_dossier_resource`。
   - 实现 `plume_list_meetings`（ReadOnly）：复用 `messages.list` + 限量 `messages.read`，提取已解析的 `calendar_invites` 字段与正文主流会议链接（`zoom.us` / `meet.google.com` / `teams.microsoft.com` / `vc.feishu.cn` / `meeting.tencent.com`），并做确定性时间区间重叠检测。
   - 实现 `plume_export_thread_markdown`（ReadOnly）：复用 `messages.thread`，支持 `strip_quotes`（移除 `>` 引用行与 `On ... wrote:` / `在 ... 写道：` 分隔尾注）与 `include_frontmatter`（生成含 `plume://message/<id>` 深度链接的 YAML 头）。
   - 实现 `plume_list_contacts`（ReadOnly）：复用 `sender_prefs.list`，支持 `vip_only`、`query` 大小写无关过滤与 `limit` 裁剪。
   - 实现 `plume_upsert_contact_pref`（Triage）：校验邮箱地址与分类枚举，调用 `sender_prefs.upsert`。
   - 实现只读资源 `plume://contacts/vip` 与 `plume://meetings/upcoming`。
2. **模块接入 (`mod.rs`、`tools.rs`、`prompts.rs`)**：
   - 在 `mod.rs` 中声明 `pub mod calendar_dossier_ops;` 与 `#[cfg(test)] mod calendar_dossier_ops_tests;`。
   - 在 `tools.rs` 中按现有 `automation_ops` 模式接入 5 处分派；注意 `tools.rs` 当前 775 行，接入后须保持 **≤ 795 行**（可精简连续空行或合并 import 语句以确保严格低于 800 行红线）。
   - 在 `prompts.rs` 中新增 `meeting_prep_briefing` Prompt 定义与渲染逻辑。
3. **单元测试 (`calendar_dossier_ops_tests.rs`)**：
   - 使用内存 mock `RpcBackend` 覆盖：`list_tools` 权限分级（只读 vs `--allow-triage`）、`plume_list_meetings` 提取会议链接与重叠冲突识别、`plume_export_thread_markdown` 中英文引用剥离与 frontmatter、`plume_list_contacts` 过滤、`plume_upsert_contact_pref` 参数校验与权限拒绝、`plume://contacts/vip` 与 `plume://meetings/upcoming` 资源读取、以及 `meeting_prep_briefing` Prompt 渲染。

## 验收标准
- `cargo test -p plume-cli mcp::calendar_dossier_ops` 全绿。
- `cargo clippy -p plume-cli --all-targets -- -D warnings` 零警告通过。
- `bash scripts/check-file-lines.sh` 通过（尤其确认 `crates/plume-cli/src/mcp/tools.rs` ≤ 800 行）。
