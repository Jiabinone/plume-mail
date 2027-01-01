# Ticket: out-of-office-live-dispatch-01 — 假期自动回复后台实时派发与冷却日志治理

## 所属规格
- `docs/specs/out-of-office-live-dispatch.md`

## 目标范围（Owned Paths）
- `crates/plume-core/src/types/message.rs`
- `crates/plume-core/src/ooo.rs`
- `crates/plume-smtp/src/lib.rs`
- `crates/plume-gmail/src/mime.rs`
- `crates/plume-jmap/src/lib.rs`
- `crates/plume-graph/src/lib.rs`
- `crates/plume-store/src/ops/ooo.rs`
- `crates/plume-store/src/store_ooo.rs`
- `crates/plume-daemon/src/rpc/ooo.rs`
- `crates/plume-daemon/src/rpc/ooo_dispatch.rs`（新建）
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/rpc/sync_folder.rs`
- `apple/Sources/PlumeModels/OutOfOfficeModels.swift`
- `apple/Sources/PlumeModels/OutOfOfficeL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+OutOfOffice.swift`
- `apple/Sources/PlumeApp/Views/OutOfOfficeStudioSheetView.swift`
- `apple/Tests/PlumeModelsTests/OutOfOfficeTests.swift`

## 实施清单
1. **RFC 3834 发送头支持 (`plume-core` + 4 协议发送器)**：
   - 在 `SendRequest`（`crates/plume-core/src/types/message.rs`）中增加 `#[serde(default)] pub auto_submitted: Option<String>`。
   - 在 `crates/plume-core/src/ooo.rs` 中新增 `OutOfOfficeReplyLogEntry` 结构体与简单的 CR/LF 清洗辅助函数。
   - 在 `plume-smtp/src/lib.rs`、`plume-gmail/src/mime.rs`、`plume-jmap/src/lib.rs`、`plume-graph/src/lib.rs` 中：当 `req.auto_submitted` 有非空清洗值时，写入 `Auto-Submitted: <value>` 与 `X-Auto-Response-Suppress: All`。
2. **冷却日志存储与 RPC (`plume-store` + `plume-daemon`)**：
   - 在 `crates/plume-store/src/ops/ooo.rs` 与 `store_ooo.rs` 中实现 `list_ooo_reply_log(conn, account_id, limit)`（按 `last_replied_ts DESC`）与 `clear_ooo_reply_log(conn, account_id, sender_addr: Option<&str>)`。
   - 在 `crates/plume-daemon/src/rpc/ooo.rs` 与 `rpc/mod.rs` 中新增 `accounts.list_ooo_log` 和 `accounts.clear_ooo_log`（含 `--demo` 安全返回示例数据，确保 UI QA 可视化且不污染真实库）。
3. **后台同步实时派发 (`ooo_dispatch.rs` + `sync_folder.rs`)**：
   - 新建 `crates/plume-daemon/src/rpc/ooo_dispatch.rs`，导出 `maybe_dispatch_ooo_reply(...)`：
     - 校验配置启用、构造 `OutOfOfficeEvalInput`（查 `get_ooo_reply_ts` 与已知发件人判定）；
     - 仅当 `evaluate_ooo_eligibility` 返回允许时，调用 `render_ooo_reply`；
     - 先调用 `record_ooo_reply` 锁定冷却窗口防并发风暴，再以 `idempotency_key = format!("ooo:{}:{}", account_id.0, msg_id.0)`、`undo_window_secs = Some(0)`、`auto_submitted = Some(reply.auto_submitted)` 入队 `outbox`；
     - 若入队失败则记录警告日志并返回，不阻断 `sync_folder` 主流程。
   - 在 `sync_folder.rs` 中仅做轻量调用（保持总行数 ≤ 640 行），严格限定在 `is_inbox && !is_initial_sync && !existed_before && !is_draft && !effective_is_read && !thread_muted && !state.config.demo_mode && otp_code.is_none()` 时触发。
4. **SwiftUI 冷却日志与重置面板**：
   - 扩展 `OutOfOfficeModels.swift`、`OutOfOfficeL10n.swift`（100% EN/ZH 键与占位符对齐）与 `PlumeClient+OutOfOffice.swift`。
   - 在 `OutOfOfficeStudioSheetView.swift` 中新增紧凑的「已发送自动回复 / 冷却记录」区（展示收件人、相对时间、单条重置冷却按钮与清空全部按钮；确保文件总行数 ≤ 760 行，必要时精简排版）。
5. **单元测试**：
   - Rust：`plume-smtp` / `plume-gmail` / `plume-jmap` / `plume-graph` 断言 `Auto-Submitted: auto-replied` 与 `X-Auto-Response-Suppress: All` 输出（含 CR/LF 拦截）；`plume-store` 覆盖 `list_ooo_reply_log` / `clear_ooo_reply_log`；`plume-daemon` 覆盖 `ooo_dispatch` 命中/冷却跳过/自动发件头跳过/幂等键唯一性及新 RPC。
   - Swift：在 `OutOfOfficeTests.swift` 覆盖 `OutOfOfficeReplyLogEntry` 解码与新增 EN/ZH L10n 键对称性。

## 验收标准
- `cargo clippy --workspace --all-targets -- -D warnings` 零警告通过。
- 定向 Rust 测试与 `swift test --package-path apple --disable-xctest --filter OutOfOfficeTests` 全绿。
- `bash scripts/check-file-lines.sh` 通过（所有生产文件 ≤ 800 行、测试文件 ≤ 1,000 行）。
- `bash scripts/build-macos-app.sh --fast --install` 编译成功，在 `--demo --open-settings accounts` 中打开 OOO Studio 可正常查看冷却日志（EN/ZH、Light/Dark）。
