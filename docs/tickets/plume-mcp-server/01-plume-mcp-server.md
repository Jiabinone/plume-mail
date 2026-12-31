# Ticket `plume-mcp-server-01`: Native MCP Server (`plume mcp`) & AI Settings Agent Setup Card

## Goal
Implement a zero-credential-exposure native **MCP stdio server** (`plume mcp`) in `plume-cli` with tiered safety permissions (`read-only` default, `--allow-triage`, `--allow-send`), `--print-config` JSON export, and a one-click **MCP Agent Setup Card** in macOS **Settings → AI**.

## Spec Reference
- `docs/specs/plume-mcp-server.md`

## Strictly Owned Paths
- `crates/plume-cli/src/mcp/mod.rs`
- `crates/plume-cli/src/mcp/tools.rs`
- `crates/plume-cli/src/mcp/config.rs`
- `crates/plume-cli/src/mcp/tests.rs`
- `crates/plume-cli/src/commands.rs`
- `crates/plume-cli/src/lib.rs`
- `skills/plume/SKILL.md`
- `apple/Sources/PlumeModels/McpConfigModels.swift`
- `apple/Sources/PlumeModels/McpConfigL10n.swift`
- `apple/Sources/PlumeApp/Views/McpAgentSetupCardView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`
- `apple/Tests/PlumeModelsTests/McpConfigTests.swift`

## Implementation Checklist
1. **Rust MCP Server (`crates/plume-cli/src/mcp/`)**:
   - Add `CliCommand::Mcp` with `--allow-triage`, `--allow-send`, `--max-body-chars` (default 8000), and `--print-config <claude|cursor|generic>` in `commands.rs` and dispatch in `lib.rs`.
   - Implement JSON-RPC 2.0 stdio transport in `mcp/mod.rs` (`initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call`, `resources/list`, `resources/read`).
   - Implement tiered tools and resources in `mcp/tools.rs`, enforcing read-only by default, tier checks on call, body truncation, and `plume_send_message` idempotency key + `undo_secs >= 5` guardrails.
   - Implement `--print-config` JSON generator in `mcp/config.rs`.
   - Write comprehensive unit tests in `mcp/tests.rs` (initialize handshake, tool list filtering by tier, permission denial for triage/send in read-only mode, send safety enforcement, config JSON validity).
   - Document `plume mcp` in `skills/plume/SKILL.md`.
2. **Swift Models & AI Settings Card**:
   - Add `McpConfigModels.swift` and `McpConfigL10n.swift` (100% EN/ZH-Hans key & placeholder parity).
   - Add `McpAgentSetupCardView.swift` with Plume Atelier styling, client preset picker, permission toggles, JSON snippet preview, and Copy Config button.
   - Embed `McpAgentSetupCardView(store: store)` cleanly in `SettingsView+AI.swift` (keep `SettingsView+AI.swift` strictly ≤ 800 lines!).
   - Add Swift unit tests in `McpConfigTests.swift` covering JSON generation for all client targets, permission flags, local vs remote mode, and EN/ZH L10n parity.

## Acceptance Criteria & Verification
- `cargo clippy --workspace --all-targets -- -D warnings` passes cleanly.
- `cargo test -p plume-cli mcp` passes.
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (all production files ≤ 800 lines, test files ≤ 1000 lines).
- Zero-Hijack UI QA (`--demo --open-settings ai` in EN/ZH × Light/Dark via `peekaboo` + `decision-gate ui-qa`) passes cleanly.
