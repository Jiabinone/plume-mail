# Spec: MCP 3.5 Calendar, Thread Markdown Export & Contacts Ops（`plume mcp` 日程提取、线程归档与联系人治理）

## 1. 背景与痛点
Plume Mail 的原生 MCP 服务（`plume mcp`）已成为 AI Agent（Claude Desktop、Cursor、Antigravity、Codex）安全操作邮箱的核心接口，但当前仍有三类高频 Agent 场景存在明显缺口：
1. **会议与日程感知缺失**：Agent 无法直接列出近期收件箱中的会议邀请、参会链接（Zoom / Google Meet / Teams / 飞书 / 腾讯会议）及时间冲突，做「会前准备简报」时只能暴力逐封读正文。
2. **线程知识沉淀导出缺失**：Agent 虽能调用 `plume_read_thread` 读取原始 JSON，但缺少一步到位的「去引用块 + 标准化时间轴 Markdown 导出」工具（`plume_export_thread_markdown`），难以直接写入 Notion / Obsidian / Linear。
3. **联系人与 VIP 名录读写不闭环**：CLI 已有 `plume contacts list/vip/prefs`，但 MCP 尚未暴露 `plume_list_contacts`（只读）、`plume_upsert_contact_pref`（`--allow-triage`）及 `plume://contacts/vip` 资源，导致 Agent 无法主动查询 VIP 通讯录或批量维护发件人偏好。

## 2. 产品目标与核心能力
在不修改 `plume-core`、`plume-store` 与 `plume-daemon` 现有 RPC 协议的前提下，全部复用守护进程既有 RPC（`messages.list`、`messages.read`、`messages.thread`、`sender_prefs.list`、`sender_prefs.upsert`），在 `crates/plume-cli/src/mcp/` 新增 `calendar_dossier_ops` 子模块：

1. **只读 MCP 工具（`ToolTier::ReadOnly`，默认开启）**：
   - `plume_list_meetings`: 扫描最近 `limit` 封邮件（默认 30，上限 50），自动聚合邮件详情中的 `calendar_invites` 及正文会议链接（Zoom/Meet/Teams/Feishu/Tencent Meeting），输出结构化会议清单（标题、起止时间、组织者、地点/会议链接、状态、来源 `message_id`）及时间重叠冲突提示。
   - `plume_export_thread_markdown`: 根据 `message_id` 拉取完整会话（`messages.thread`），支持 `strip_quotes`（默认 `true`，剥离 `>` 与 `On ... wrote:` 引用尾注）与 `include_frontmatter`（默认 `true`，输出 YAML frontmatter 含主题、参与者、时间跨度与 `plume://message/<id>` 深度链接），返回干净可直接落盘的 Markdown 文本。
   - `plume_list_contacts`: 调用 `sender_prefs.list` 并支持 `vip_only: bool`、`query: Option<String>`、`limit: usize`（1..=200）过滤，返回结构化联系人/发件人偏好清单。
2. **分拣级 MCP 工具（`ToolTier::Triage`，需 `--allow-triage`）**：
   - `plume_upsert_contact_pref`: 调用 `sender_prefs.upsert`，允许 Agent 为指定发件人设置默认分类（`primary`/`updates`/`newsletters`/`promotions`）或 VIP 状态，严格校验邮箱格式与参数合法性。
3. **只读 MCP 资源（Resources）**：
   - `plume://contacts/vip`: 直接返回全部 VIP 发件人列表（JSON）。
   - `plume://meetings/upcoming`: 返回扫描出的近期会议与日程邀请摘要（JSON）。
4. **参数化 MCP Prompt（`prompts.rs`）**：
   - 新增 `meeting_prep_briefing` Prompt（可选参数 `window_days`、`focus_attendee`），引导 AI Agent 组合调用 `plume_list_meetings`、`plume_sender_profile` 与 `plume_export_thread_markdown` 生成结构化会前简报。

## 3. 技术与架构约束
- 严格遵守 `#![forbid(unsafe_code)]`，零新增第三方 crate。
- 严格遵守文件行数红线：`calendar_dossier_ops.rs` 控制在 ≤ 500 行，`calendar_dossier_ops_tests.rs` 控制在 ≤ 600 行；`crates/plume-cli/src/mcp/tools.rs`（当前 775 行）仅做极简委托挂载，必须保持 **≤ 795 行**（绝不超过 800 行）。
- 全量单元测试使用 mock `RpcBackend`，零真实网络或守护进程依赖，覆盖权限分级门禁（默认只读拦截 `plume_upsert_contact_pref`、`--allow-triage` 放行）、会议链接提取与重叠检测、Markdown 引用剥离与 YAML frontmatter 格式化、联系人筛选、以及 `meeting_prep_briefing` Prompt 渲染。
