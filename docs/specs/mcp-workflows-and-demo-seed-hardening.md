# MCP 工作流参数补全与 Rust Demo 样本库加固（`mcp-workflows-and-demo-seed-hardening`）

## 1. 背景与目标
近期交付 `mcp-server-agent-workflows-01`、`reader-outline-and-reading-time-01` 与 `attachment-safety-guard-01` 后，Rust 后端在 `CLOSING_CLEANUP_QUEUE` 中有 3 项清晰、低风险的收口项：
1. **MCP Agent 工作流参数补齐**：
   - `plume_save_draft` 当前未暴露 `html_body`（富文本草稿）与 `references`（RFC 5322 线程引用链），导致 Agent 起草多轮回复或富文本草稿时无法完整保留线程引用头；
   - `plume_list_attachments` 当前写死 `offset: 0`，无法分页拉取超过单页上限（50 条）的附件索引。
2. **Rust `--demo` 缺少长篇多章节技术周报样本**：`crates/plume-daemon/src/demo/messages.rs` 中暂无具备多层 `<h2>`/`<h3>` 标题与长正文的技术周报邮件，长邮件大纲目录与阅读时长估算在纯 Rust daemon 演示数据中缺少开箱即用的原生样本。
3. **Rust `--demo` 缺少高危附件演示样本**：`crates/plume-daemon/src/demo/` 当前仅有安全附件（`.pdf`/`.png`/`.txt`/`.md`/`.ics`）与谨慎附件（`.zip`），缺少高危附件样本（如双扩展名伪装文件 `Invoice-2026-Q4.pdf.exe` 或未签名安装脚本），不利于直接端到端演示与验证 `AttachmentSafetyGuard` 高危拦截弹窗。

## 2. 技术设计

### 2.1 MCP 工作流工具参数增强（`crates/plume-cli/src/mcp/workflows.rs`）
- **`plume_list_attachments`**：
  - 在 `inputSchema.properties` 中新增可选字段 `offset`: `{ "type": "integer", "minimum": 0, "description": "Optional pagination offset (default 0)." }`。
  - 在 `dispatch_list_attachments` 中解析 `offset`：缺失或 `null` 时默认为 `0`；非负整数解析为 `usize`（若为负数或非整数类型返回明确参数错误），传入 `AttachmentsListParams.offset`。
- **`plume_save_draft`**：
  - 在 `inputSchema.properties` 中新增两个可选字段：
    - `html_body`: `{ "type": "string", "description": "Optional HTML draft body." }`
    - `references`: `{ "type": "array", "items": { "type": "string" }, "description": "Optional RFC 5322 Message-ID references chain." }`
  - 在 `dispatch_save_draft` 中：
    - 解析 `html_body`：缺失或 `null` 为 `None`；字符串（若非空）转为 `Some(String)`；非字符串类型返回清晰错误。
    - 解析 `references`：缺失或 `null` 为空 `Vec`；数组内每个元素必须为非空字符串（修剪空白），否则返回清晰错误，传入 `DraftRequest.references`。
- 保持 `plume_save_draft` 的 Triage 权限门控与“永不发信”安全边界不变，且不改动 MCP tool 总数（不破坏 `mcp/tests.rs` 断言）。

### 2.2 Rust `--demo` 样本库补齐（`crates/plume-daemon/src/demo/messages.rs`、`attachments.rs`、`tests.rs`）
- **长篇多章节技术周报样本**（`work:INBOX:208`，`uid: 208`）：
  - 在 `build_primary_demo_messages` 中新增一条面向工程师的《Plume Engine Q4 架构与性能深度周报 / Architecture & Performance Weekly》，包含清晰的多级 HTML 标题（至少 4 个 `<h2>` + 若干 `<h3>` 子节，如同步引擎并发模型、SQLite WAL/FTS5 索引基准、原生 macOS 渲染帧率、下周里程碑）与对应结构化纯文本正文（约 600–900 字/词），开箱即可在阅读器中展示完整大纲目录与分钟级阅读时长估算。
- **高危附件演示样本**（`gmail:INBOX:111`，`uid: 111` + `attachments.rs` 中的 `"suspicious-double-ext"`）：
  - 在 `demo_attachment_bytes` 中新增 `"suspicious-double-ext"` 分支，返回文件名 `"Payment-Notice-2026.pdf.exe"`、MIME `"application/octet-stream"` 及无害纯文本占位字节（绝不含真实可执行二进制，仅用于演示文件名/双扩展名风险识别）。
  - 在 `build_primary_demo_messages` 中新增一条明显标注为可疑仿冒账单的演示邮件（`authentication_results` 标注 `spf=fail; dkim=none; dmarc=fail`），挂载该高危附件，便于在阅读器与附件中心直接体验 `AttachmentSafetyGuard` 的高危红标与二次确认防护。
- **Demo 完整性测试**（`crates/plume-daemon/src/demo/tests.rs`）：
  - 校验 `work:INBOX:208` 存在、含多级 `<h2>`/`<h3>` 章节标题且正文长度达标；
  - 校验 `gmail:INBOX:111` 存在、携带双扩展名高危附件 `Payment-Notice-2026.pdf.exe` 且 `demo_attachment_bytes("suspicious-double-ext")` 返回匹配字节与文件名；
  - 确认原有所有引用完整性与结构化实体断言继续全绿通过。

## 3. 非目标
- 不新增或删除 MCP tool 名称（保持工具总数不变）；
- 不修改 Swift 客户端代码；
- 严格遵守 `#![forbid(unsafe_code)]` 与 800/1000 行文件红线。
