# Ticket: CLI Knowledge-Base Export `plume export --format markdown` (`cli-export-markdown-and-notes-01`)

## Objective
Add `--format markdown` (alias `md`) to `plume export` so users and AI pipelines can export messages or grouped threads directly into clean YAML-frontmatter Markdown notes (`--output <file.md>` or `--output-dir <dir>` with `manifest.json`), with optional `--group-threads` and `--strip-quotes`.

## Owned Paths
- `crates/plume-cli/src/archive/markdown.rs` (new)
- `crates/plume-cli/src/archive/markdown_tests.rs` (new)
- `crates/plume-cli/src/archive/mod.rs` (edit)
- `crates/plume-cli/src/commands.rs` (edit — keep strictly ≤ 800 lines)
- `crates/plume-cli/src/export_backup.rs` (edit)
- `crates/plume-cli/src/lib.rs` (edit)
- `docs/specs/cli-export-markdown-and-notes.md`
- `docs/tickets/cli-export-markdown-and-notes/01-cli-export-markdown-and-notes.md`

## Implementation Checklist
1. **Markdown Renderer & Exporter (`crates/plume-cli/src/archive/markdown.rs`)**
   - Enforce `#![forbid(unsafe_code)]` and zero new dependencies.
   - Implement YAML frontmatter serializer with safe escaping for quotes, colons, and newlines.
   - Implement deterministic HTML-to-Markdown fallback when `text_body` is empty (strip `<style>`/`<script>`, convert `<h1>..<h6>`, `<p>`, `<br>`, `<li>`, `<a href>`, `<blockquote>`, `<pre>`/`<code>`, decode `&amp;`, `&lt;`, `&gt;`, `&quot;`, `&#39;`, `&nbsp;`).
   - Implement `--strip-quotes` cleaner (strip trailing `On ... wrote:`, `-----Original Message-----`, `From: ... Sent: ...` attribution chains and quoted `>` reply tails while preserving inline content).
   - Implement `render_message_markdown` and `render_thread_markdown` (chronological grouping by `thread_id`), including an `## Attachments` Markdown table when attachments exist.
   - Implement `export_markdown_file` (single `.md` file) and `export_markdown_dir` (one `.md` per message or thread + SHA-256 `manifest.json`).
2. **CLI & Wiring (`archive/mod.rs`, `commands.rs`, `export_backup.rs`, `lib.rs`)**
   - Add `#[value(alias = "md")] Markdown` to `ExportFormat`.
   - Add `--group-threads` and `--strip-quotes` boolean flags to `CliCommand::Export`.
   - In `export_backup.rs`, dispatch `ExportFormat::Markdown` to `export_markdown_file` (when `--output` is set) or `export_markdown_dir` (when `--output-dir` is set), returning usage error if neither is provided.
3. **Unit Tests (`crates/plume-cli/src/archive/markdown_tests.rs`)**
   - Cover YAML frontmatter escaping (colons/quotes/unicode), HTML-to-Markdown conversion, `--strip-quotes` behavior, `--group-threads` chronological ordering, attachments Markdown table, single-file export SHA-256 report, directory export + `manifest.json` verification, and Clap CLI flag parsing (`--format markdown` and `--format md`).

## Acceptance Criteria
- `#![forbid(unsafe_code)]` maintained; zero new dependencies.
- All modified and new files comply with `AGENTS.md` line limits (`commands.rs` stays ≤ 800 lines).
- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with zero warnings.
- `cargo test -p plume-cli archive::markdown_tests` passes.
- `bash scripts/check-file-lines.sh` passes.
