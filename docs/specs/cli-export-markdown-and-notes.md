# CLI Knowledge-Base Export: `plume export --format markdown`

## Problem
`plume export` currently supports only legacy email archive formats (`mbox` and `eml`). Developers, researchers, Obsidian/Notion users, and AI agent pipelines frequently need to export selected messages or full email threads into clean, readable Markdown notes with structured YAML frontmatter, attachment summaries, and optional quoted-reply stripping.

## Goals
1. Extend `plume export` with `--format markdown` (and alias `md` via Clap `#[value(alias = "md")]`).
2. Support both single-file export (`--output <file.md>`, concatenating exported messages/threads cleanly) and per-note directory export (`--output-dir <dir>`, writing one `.md` file per message or per thread plus a SHA-256 `manifest.json`).
3. Add two high-value optional flags on `plume export`:
   - `--group-threads`: group messages sharing a `thread_id` chronologically into a single thread note (useful for preserving full conversation context in Obsidian or LLM prompts).
   - `--strip-quotes`: remove trailing quoted reply chains (`>` quote blocks and standard `On ... wrote:` / `-----Original Message-----` separators) so notes contain only new content.
4. Keep 100% pure Rust `#![forbid(unsafe_code)]` with zero new crate dependencies and strict compliance with the 800-line file limit.

## Non-Goals
- No changes to daemon RPCs, `plume-core`, `plume-protocol`, or `plume-store`.
- No attachment binary extraction during Markdown export (metadata table only; binary download remains `plume download`).

## Architecture (`crates/plume-cli`)
### `crates/plume-cli/src/archive/markdown.rs` (new)
- `#[derive(Debug, Clone, Copy, Default)] pub struct MarkdownExportOptions { pub group_threads: bool, pub strip_quotes: bool }`
- `pub fn render_message_markdown(detail: &MessageDetail, opts: MarkdownExportOptions) -> String`
  - Emits valid YAML frontmatter (`id`, `thread_id`, `account_id`, `folder`, `subject`, `from`, `to`, `cc`, `date`, `labels`, `attachments_count`) with proper YAML string escaping.
  - Converts body cleanly: prefers `text_body` when non-empty; otherwise converts `sanitized_html` / `html_body` via a lightweight deterministic HTML-to-Markdown converter (headings, paragraphs, line breaks, lists, links `[text](href)`, blockquotes, code blocks, stripping `<style>`/`<script>` and decoding basic HTML entities).
  - Applies `--strip-quotes` when enabled (truncating standard reply attribution markers and collapsing quoted reply lines).
  - Appends an `## Attachments` Markdown table (filename, content-type, human-readable size) when attachments are present.
- `pub fn render_thread_markdown(messages: &[&MessageDetail], opts: MarkdownExportOptions) -> String`
  - Sorts messages chronologically by `date_ts`, emits unified thread YAML frontmatter (`thread_id`, `subject`, `message_count`, `participants`, `date_start`, `date_end`, `labels`), and renders each turn as a `## <Sender> — <ISO Date>` section separated by `---`.
- `pub fn export_markdown_file(details: &[MessageDetail], output: &Path, opts: MarkdownExportOptions) -> Result<ExportReport, String>`
- `pub fn export_markdown_dir(details: &[MessageDetail], output_dir: &Path, opts: MarkdownExportOptions) -> Result<ExportReport, String>`
  - Generates deterministic sanitized filenames (`YYYY-MM-DD_<sanitized-subject>_<short-id>.md`), computes per-file SHA-256, writes `manifest.json` using existing `ExportManifest` / `ExportedMessageEntry` structs, and returns `ExportReport` (`format: "markdown"`).

### CLI Wiring
- `crates/plume-cli/src/archive/mod.rs`: declare `mod markdown;`, `#[cfg(test)] mod markdown_tests;`, and re-export `MarkdownExportOptions`, `export_markdown_dir`, `export_markdown_file`, `render_message_markdown`, `render_thread_markdown`.
- `crates/plume-cli/src/commands.rs`: add `#[value(alias = "md")] Markdown` to `ExportFormat`, and add `--group-threads: bool` and `--strip-quotes: bool` to `CliCommand::Export` (keep `commands.rs` ≤ 785 lines).
- `crates/plume-cli/src/lib.rs` & `crates/plume-cli/src/export_backup.rs`: validate flag combinations (`--format markdown` accepts either `--output` or `--output-dir`; reject `--group-threads`/`--strip-quotes` on non-markdown formats or document clearly) and dispatch to `archive::export_markdown_file` / `archive::export_markdown_dir`.

## Verification
- `cargo clippy -p plume-cli --all-targets -- -D warnings`
- `cargo test -p plume-cli archive::markdown_tests`
- `bash scripts/check-file-lines.sh`
