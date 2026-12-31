# Ticket 01: MCP 工作流参数补全与 Rust Demo 样本库加固

- **ID**: `mcp-workflows-and-demo-seed-hardening-01`
- **Spec**: `docs/specs/mcp-workflows-and-demo-seed-hardening.md`
- **Cleanup Targets**: `[10]`, `[22]`, `[24]`
- **Touches UI**: `false`

## Owned Paths
- `crates/plume-cli/src/mcp/workflows.rs`
- `crates/plume-cli/src/mcp/workflows_tests.rs`
- `crates/plume-daemon/src/demo/messages.rs`
- `crates/plume-daemon/src/demo/attachments.rs`
- `crates/plume-daemon/src/demo/tests.rs`

## 实现步骤
1. **MCP `plume_list_attachments` 分页 `offset` 支持**：
   - 在 `crates/plume-cli/src/mcp/workflows.rs` 的 `plume_list_attachments` `inputSchema` 新增可选非负整数参数 `offset`。
   - 在 `dispatch_list_attachments` 中校验并透传 `offset`（默认 `0`，非法类型或负数返回明确错误）。
2. **MCP `plume_save_draft` 的 `html_body` 与 `references` 支持**：
   - 在 `plume_save_draft` `inputSchema` 新增可选 `html_body`（string）与 `references`（string array）。
   - 在 `dispatch_save_draft` 中校验并透传至 `DraftRequest.html_body` 与 `DraftRequest.references`（确保非字符串或空 reference 项返回明确参数错误）。
   - 在 `crates/plume-cli/src/mcp/workflows_tests.rs` 新增正向与非法参数单测，验证 RPC payload 字段准确透传且向后兼容省略这些可选参数的旧调用。
3. **Rust `--demo` 样本库补齐长篇技术周报与高危附件**：
   - 在 `crates/plume-daemon/src/demo/attachments.rs` 新增 `"suspicious-double-ext"` 演示附件（文件名 `Payment-Notice-2026.pdf.exe`，无害占位文本字节）。
   - 在 `crates/plume-daemon/src/demo/messages.rs` 新增：
     - `work:INBOX:208`（`uid: 208`）：含 4+ 个 `<h2>` 与多个 `<h3>` 子章节的长篇双语技术架构周报；
     - `gmail:INBOX:111`（`uid: 111`）：带有 `spf=fail; dkim=none; dmarc=fail` 与 `Payment-Notice-2026.pdf.exe` 高危附件的可疑账单样本。
   - 在 `crates/plume-daemon/src/demo/tests.rs` 补充针对上述两条新样本与附件字节的单元测试。

## 验收命令
- `cargo clippy -p plume-cli -p plume-daemon --all-targets -- -D warnings`
- `cargo test -p plume-cli mcp::`
- `cargo test -p plume-daemon demo::`
- `bash scripts/check-file-lines.sh`
