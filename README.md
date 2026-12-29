<div align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="Plume App Icon" />
  <h1>Plume</h1>
  <p>
    <strong>Lightweight native macOS email client (SwiftUI + Rust daemon) with multi-protocol sync, auto OTP extraction, per-account proxy, offline translation, Docker self-hosting &amp; AI Agent CLI.</strong>
  </p>
  <p>
    <strong>English</strong> · <a href="README_zh.md">简体中文</a>
  </p>
  <p>
    <a href="https://github.com/Jiabinone/plume-mail/actions/workflows/ci.yml">
      <img src="https://github.com/Jiabinone/plume-mail/actions/workflows/ci.yml/badge.svg" alt="CI" />
    </a>
    <a href="https://github.com/Jiabinone/plume-mail/releases">
      <img src="https://img.shields.io/github/v/release/Jiabinone/plume-mail?include_prereleases&amp;label=release" alt="Release" />
    </a>
    <img src="https://img.shields.io/badge/platform-macOS%2015%2B-0071E3?logo=apple&amp;logoColor=white" alt="macOS 15+" />
    <img src="https://img.shields.io/badge/Rust-2024%20%7C%20forbid(unsafe)-DEA584?logo=rust&amp;logoColor=white" alt="Rust" />
    <img src="https://img.shields.io/badge/UI-SwiftUI%20(Zero%20Deps)-F05138?logo=swift&amp;logoColor=white" alt="SwiftUI" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/license-MIT-22C55E" alt="MIT License" />
    </a>
  </p>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshot-en-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/screenshot-en-light.png" />
    <img src="docs/assets/screenshot-en-light.png" alt="Plume macOS Email Client" width="100%" />
  </picture>
</p>

---

## Why Plume?

Plume is an **Electron alternative** built for speed, privacy, and modern workflows: a memory-safe **Rust mail daemon** paired with a **zero-dependency native SwiftUI macOS client** and an **AI Agent-first CLI**.

| Capability | **Plume** | Electron Mail Clients | Webmail |
| --- | --- | --- | --- |
| **Native macOS UI & Footprint** | Pure SwiftUI + Rust daemon, low RAM | Heavy Chromium runtime | Browser tab overhead |
| **Multi-Protocol Sync** | IMAP/SMTP, Gmail API, Microsoft Graph, JMAP | Usually IMAP only | Single provider |
| **Per-Account Proxy** | Built-in `http://`, `socks5://`, `socks5h://` per account | Global or unsupported | Browser-wide only |
| **Auto OTP Extraction** | High-precision EN/ZH detection + one-click / auto copy | Plugin or unsupported | Manual copy |
| **Offline Translation** | macOS native Translation framework + bilingual reader | Cloud API only | Cloud only |
| **AI Agent Automation** | `--json` CLI + `SKILL.md`, zero credential exposure | None | OAuth/cookie scraping |
| **Self-Hosted Remote Mode** | Docker daemon (`HTTP JSON-RPC + SSE`) + Mac client | Local only | SaaS only |

---

## Key Features

### Native macOS SwiftUI Client (`apple/`)
- **Zero third-party Swift dependencies** — built purely on Apple frameworks for macOS 15+.
- **Three-pane `NavigationSplitView`** with Smart Views (*Unified Inbox, Needs Reply, Follow-ups, Verification Codes, Snoozed, Starred, Scheduled, Drafts, Sent, Temp Mail*).
- **Keyboard-first workflow**: `⌘K` Command Palette, `j`/`k` navigation, `⌘N` standalone compose window with 2.5s auto-save drafts, `⌘R` reply, `⌘E` archive.
- **Menu bar & Dock integration**: `MenuBarExtra` quick access to unread emails and recent OTP codes + live Dock unread badge.
- **Native offline bilingual translation**: Powered by macOS's built-in Translation framework with original / translated / side-by-side bilingual reading modes.
- **Multi-language UI (i18n)**: Standard Apple `.lproj/Localizable.strings` architecture. Follows macOS system language by default, ships with **English** and **Simplified Chinese**, and supports instant switching in **Settings → General**.

### Ultra-Lightweight Rust Mail Engine (`crates/*`)
- **`#![forbid(unsafe_code)]`** across the entire workspace, pure `rustls` TLS, and bundled SQLite WAL + FTS5 `trigram` full-text search (zero CGO, zero OpenSSL, fast Chinese & English substring search).
- **Actor-per-Account architecture** with multi-protocol support:
  - **IMAP/SMTP**: Implicit TLS & STARTTLS, `IMAP IDLE` push, RFC 6154 `SPECIAL-USE`, Modified `UTF-7` folder decoding.
  - **OAuth2 PKCE (`XOAUTH2`)**: Google & Microsoft authentication.
  - **REST & Modern Protocols**: Gmail REST API v1, Microsoft Graph API v1.0, and JMAP (RFC 8620/8621).
- **Dual-mode transport**: Local `Unix Domain Socket (0600)` NDJSON RPC/event stream, or remote `HTTP JSON-RPC + SSE` with constant-time Bearer Token authentication.

### Productivity, Privacy & Provider Presets
- **OTP Verification Code Assistant**: Extracts verification codes from incoming emails and temp mail with one-click copy, optional auto-copy, and macOS notification action buttons.
- **Two-Phase Idempotent Outbox**: Every send uses an `idempotency_key`, supporting configurable **Undo Send** windows and **Scheduled Send** without duplicate delivery.
- **Snooze & Follow-up Reminders**: Defer messages to resurface later and track sent emails awaiting replies.
- **Dual-Layer Tracker Blocking**: Server-side HTML sanitization (`ammonia`) + sandboxed `WKWebView` with `WKContentRuleList` blocking remote images, tracking pixels, and JavaScript by default.
- **Temp Mail Gateway**: Built-in Cloudflare Email Worker webhook integration (`deploy/cloudflare-worker/worker.js`) for disposable aliases.
- **AI Assistant**: OpenAI-compatible email summarization, translation, and action-item extraction.
- **Per-Account Proxy & 10+ Built-in Presets**: Independent `http://` / `socks5://` / `socks5h://` proxy per account, with one-click presets for **Gmail / Google Workspace**, **Outlook / Microsoft 365**, **iCloud (Apple Mail)**, **Fastmail (JMAP/IMAP)**, **QQ / Foxmail**, **Tencent Exmail**, **NetEase 163 / 126**, **Alibaba Enterprise Mail**, **LINUX DO Mail**, and **Custom IMAP/SMTP/JMAP**.

---

## AI Agent-First Email (`plume --json` & Agent Skill)

Plume is designed so AI agents (Claude Code, Gemini, OpenClaw, Codex, etc.) can safely triage, search, extract OTPs, draft, and send emails **without ever accessing your passwords or OAuth tokens**:

- **Zero Credential Exposure**: Secrets stay encrypted inside `plume-daemon`'s AES-256-GCM vault (`0600`). Agents only talk to the local Unix Socket or authenticated HTTP RPC.
- **Safe Retries & Undo Window**: `plume send` requires `--idempotency-key` and supports `--undo-secs` so agents never double-send.
- **Structured JSON & Event Streaming**: Every subcommand supports `--json`; `plume watch` streams real-time NDJSON events.

```bash
# Health & unread counts
plume --json status

# List smart folders & search locally (FTS5 trigram) or remotely
plume --json list --smart unified_inbox --limit 20
plume --json search "verification code"
plume --json otp

# Idempotent send with a 5-second undo window
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>

# Stream real-time mail & OTP events (NDJSON)
plume watch
```

Install the bundled Agent Skill ([`skills/plume/SKILL.md`](skills/plume/SKILL.md)):

```bash
ln -sfn "$PWD/skills/plume" ~/.gemini/config/skills/plume
```

---

## Quick Start

### 1. Build & Run the Native macOS App (macOS 15+)

```bash
# Build Rust release engine + SwiftUI app, assemble dist/Plume Mail.app, and install to /Applications/Plume Mail.app
bash scripts/build-macos-app.sh
# Options: --no-install (keep in dist/), --install-dir <path>, --open (launch after install)

# Optional: create a 10-year local signing cert so macOS permissions persist across rebuilds
bash scripts/create-local-signing-cert.sh

# Option A: Try immediately with built-in Demo data (no real account needed)
PLUME_DEMO=1 open "/Applications/Plume Mail.app"

# Option B: Launch for real accounts (add accounts in Settings -> Accounts)
open "/Applications/Plume Mail.app"
```

### 2. Run the Standalone Daemon & CLI

```bash
# Start local daemon (supports --demo preview mode)
cargo run --release --bin plume -- daemon --mode both --listen 127.0.0.1:7878 --demo
```

### 3. Self-Host with Docker + Connect from macOS

```bash
cp .env.example .env
# Generate a 32-byte key: openssl rand -base64 32 -> set PLUME_MASTER_KEY in .env
docker compose up -d --build
```

Then open `Plume Mail.app` → **Settings → Connection**, switch to **Remote Self-Hosted Node**, and enter your node URL and Bearer Token.

---

## Documentation

- [Architecture Overview](docs/architecture.md) — Engine internals, security invariants, and outbox state machine.
- [Email Provider Setup Guide](docs/provider-setup.md) — IMAP/SMTP/JMAP/OAuth2 settings for supported providers.
- [AI Agent Skill Reference](skills/plume/SKILL.md) — Guardrails, CLI commands, and HTTP JSON-RPC examples.
- [Security Policy](SECURITY.md) — Threat model and vulnerability reporting.
- [Contributing Guide](CONTRIBUTING.md) — Development workflow, adding `.lproj` translations, and adding provider presets.

---

## Development & Verification

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
swift test --package-path apple
```

## Contributing

Contributions are warmly welcome! Especially:
- **New UI languages**: Add a `<locale>.lproj/Localizable.strings` folder under `apple/Sources/PlumeModels/Resources/`.
- **More email provider presets**: Add entries in `crates/plume-core/src/presets.rs`.

See [CONTRIBUTING.md](CONTRIBUTING.md) for details.

## License

[MIT License](LICENSE)
