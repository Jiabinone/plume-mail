<div align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="Plume App Icon" />
  <h1>Plume Mail</h1>
  <p>
    <strong>Local-first native macOS email client (SwiftUI + Rust daemon) with Split Inbox 2.0, Sender Screener, <code>G</code> Chords, Spotlight Search, Local Inbox Insights, Action Checklist + Apple Reminders, Read-Aloud TTS, MCP Server 2.0 (<code>plume mcp</code>) &amp; AI Agent CLI.</strong>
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
    <img src="docs/assets/screenshot-en-dark.png" alt="Plume Mail — Native macOS SwiftUI Client" width="100%" />
  </picture>
</p>

---

## Visual Tour

<table>
  <tr>
    <td width="50%">
      <img src="docs/assets/feature-security.png" alt="Phishing & Security Shield" width="100%" />
      <br />
      <strong>Phishing &amp; Security Shield</strong> — SPF/DKIM/DMARC verification, Punycode &amp; spoof detection, tracker counter, and suspicious link interception.
    </td>
    <td width="50%">
      <img src="docs/assets/feature-search-views.png" alt="Search 2.0 & Saved Smart Views" width="100%" />
      <br />
      <strong>Search 2.0 &amp; Saved Smart Views</strong> — Structured filter chips (<code>is:vip</code>, <code>is:pinned</code>, <code>has:attachment</code>), AI query parsing, and 1-click sidebar views.
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/feature-attachments.png" alt="Cross-Account Attachments & Receipts Hub" width="100%" />
      <br />
      <strong>Attachments &amp; Receipts Hub</strong> — SQLite-indexed PDFs, invoices, images, and archives across all accounts with embedded QuickLook preview.
    </td>
    <td width="50%">
      <img src="docs/assets/feature-dark-reader.png" alt="HTML Dark Reader 2.0 & Split Inbox" width="100%" />
      <br />
      <strong>HTML Dark Reader 2.0</strong> — Automatic Atelier Light Paper for baked-graphic commercial emails plus hue-preserving dark contrast lift.
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/assets/feature-calendar-labels.png" alt="Calendar Invites, Custom Labels & Inline Quick Reply" width="100%" />
      <br />
      <strong>Calendar Invites, Color Labels &amp; Quick Reply</strong> — Local RFC 5545 <code>.ics</code> invite cards with RSVP &amp; Join Meeting guard, color labels with IMAP/Gmail sync, and docked Quick Reply bar.
    </td>
    <td width="50%">
      <img src="docs/assets/feature-shortcuts-sheet.png" alt="Keyboard Shortcuts Cheat Sheet" width="100%" />
      <br />
      <strong>Keyboard Shortcuts Cheat Sheet (<code>?</code> / <code>⌘/</code>)</strong> — Zero-latency Atelier reference overlay showing navigation, triage, zoom, AI, and live global OTP paste hotkeys.
    </td>
  </tr>
</table>

---

## Why Plume?

Plume is a **local-first Electron alternative** built for speed, privacy, and keyboard fluency: a memory-safe **Rust mail engine (`#![forbid(unsafe_code)]`)** paired with a **zero-dependency native SwiftUI macOS app** and an **AI Agent-first CLI**.

| Capability | **Plume Mail** | Electron Clients | Webmail |
| --- | --- | --- | --- |
| **Native Footprint** | Pure SwiftUI + Rust daemon, zero third-party Swift deps | Heavy Chromium runtime | Browser tab overhead |
| **Multi-Protocol Sync** | IMAP/SMTP, Gmail REST API, Microsoft Graph, JMAP | Usually IMAP only | Single provider |
| **Split Inbox & Triage** | 6-way Split Inbox (`Primary/VIP/Updates/Digests/Promos/All`), Sender Screener, Focus Mode, Retention Policies, Rules | Basic or paid add-on | Provider-locked |
| **Local AI & RAG** | FTS5 RAG Daily Briefing & Cited Q&A, streaming summary/reply/polish | Cloud-heavy / none | Cloud-only |
| **Security & Privacy** | SPF/DKIM/DMARC shield, link mismatch guard, dual-layer tracker blocking | Basic image blocking | Server-side |
| **Per-Account Proxy** | Independent `http://`, `socks5://`, `socks5h://` per account | Global or unsupported | Browser-wide only |
| **AI Agent Automation** | Native MCP Server (`plume mcp`) + `--json` CLI + `SKILL.md` with zero credential exposure | None | Cookie / OAuth scraping |
| **Self-Hosted Remote Mode** | Docker daemon (`HTTP JSON-RPC + SSE`) + native Mac client | Local only | SaaS only |

---

## Key Features

### Smart Inbox, Triage & Productivity
- **Split Inbox 2.0 & VIP Senders**: Six-way adaptive category bar (**Primary / VIP / Updates / Digests / Promos / All**) with `⌃1`–`⌃6` shortcuts, deterministic zero-token local classification, remembered per-sender routing, on-demand AI re-classification, and per-tab batch actions (*Archive All Promos*, *Mark All Read*).
- **First-Time Sender Screener**: HEY-style consent gatekeeper for unknown first-time senders with a compact inbox banner, Pending/Reviewed queue, one-click reset, and `Y` / `F` / `N` keyboard triage (*Approve to Inbox / Route to Feed / Screen Out*).
- **Focus Mode, Quiet Hours & VIP/OTP Break-Through**: Toolbar Focus Mode toggle and scheduled Quiet Hours that hold routine desktop notifications in a review queue while allowing VIP senders and OTP verification codes to break through.
- **Auto-Expiry & Inbox Retention Policies**: Configurable inbox hygiene sweeps (e.g., expired OTPs, old read promotions, digests, or updates) with read-only dry-run preview, starred/pinned/VIP safety guardrails, and policy management in **Settings → Rules**.
- **Bilingual Natural-Language Smart Snooze (`h`)**: Press `h` to open a natural-language snooze palette supporting English and Chinese phrases (*"tomorrow morning"*, *"next Monday 9am"*, *"下周一上午9点"*, *"2小时后"*) with live timestamp preview and customizable preset hours.
- **`plume://` Deep Links, `mailto:` Handler & Rich Reference Copy (`⇧⌘C`)**: Open messages, searches, views, or compose windows via `plume://` URLs and standard `mailto:` links, and copy deep links, Markdown links, or task-list references from the message header.
- **Pinned Emails & Interactive Thread Timeline**: Pin critical emails to a dedicated section above *Today*, and expand/step through multi-message conversations inline without losing context.
- **Sender Dossier Popover**: Click any sender's avatar or name to inspect message/unread/attachment metrics, recent correspondence, VIP status, remote-image trust, and 1-click sender filtering or rule creation.
- **Search 2.0, Recent History & Saved Smart Views**: Instant SQLite FTS5 `trigram` search (fast EN/ZH & Unicode case-insensitive matching) with structured operators (`from:`, `to:`, `label:`, `has:attachment`, `is:unread`, `is:starred`, `is:vip`, `is:pinned`, `is:muted`, `category:`, `after:`, `before:`, `account:`), editable chips, a recent search history popover with 7 quick operator chips, AI natural-language query parsing, and editable Sidebar Saved Views.
- **macOS Spotlight (`⌘Space`) Integration**: Native CoreSpotlight indexing with privacy controls in **Settings → General** so you can find and open emails directly from macOS Spotlight.
- **Custom Color Labels & IMAP/Gmail Sync**: Multi-label organization with 10 Atelier colors, sidebar counts, bulk labeling, `label:` filtering, and bidirectional protocol sync via RFC 3501 IMAP keywords (`$plume_*`) and Gmail user labels.
- **Calendar `.ics` Invite Cards & RSVP**: Local Rust RFC 5545 parser renders structured meeting cards with timezone-aware schedules, conference link phishing guard, 1-click **Add to Calendar** / **Export `.ics`**, and Accept/Tentative/Decline RSVP replies attaching `METHOD:REPLY` `.ics`.
- **Inline Quick Reply Bar, Smart Reply Chips & Markdown Rich Compose**: Docked bottom quick reply bar with zero-latency EN/ZH intent-aware **Smart Reply Chips** (1-click expand-and-fill, auto-suppressed on OTP/automated mail), Reply/Reply All toggle, `/shortcut` template expansion (`{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`), and `⌘↩` undo-send outbox queueing; standalone Compose adds **Markdown Rich Compose** (formatting toolbar & sandboxed live HTML preview), keyboard-first **Frequent Contact Autocomplete**, **Crash-Safe Offline Draft Recovery** (with remote conflict detection), attachments, Bcc, per-account signatures, and Scheduled Send.
- **Email Action Checklist & Apple Reminders Bridge**: Zero-latency EN/ZH action-item extraction card in the reader with due-date hints, Markdown checklist export (`plume://` deep links), and 1-click sync to native **Apple Reminders** via EventKit.
- **`G` Two-Key Go-To Chords, Live `⌘K` Command Palette & Customizable Swipe Triage**: Gmail/Superhuman-style `G` + key chords covering 13 views & Settings with a floating keycap HUD; live `⌘K` Command Palette with `>` / `#` / `@` scope filters, instant FTS5 email jump, label/view jump, and MRU history; 25-step Triage Undo (`⌘Z`); and customizable left/right trackpad swipe gestures with full-swipe protection in **Settings → General**.
- **Local Inbox Insights Dashboard**: Single-pass SQLite analytics modal (7d / 30d / 90d) displaying KPI cards, daily volume chart, category breakdown, 24-hour local arrival strip, and clickable Top Senders drill-down (`from:<sender>`).
- **Contacts & VIP Directory (+ vCard / CSV Portability)**: Native Contacts & VIP manager in **Settings → Accounts** with inline add/edit/VIP/pin controls, quick compose/filter, and RFC 6350 `.vcf` / RFC 4180 `.csv` import/export.
- **Menu Bar Quick Triage & Interactive Notifications**: Segmented `MenuBarExtra` popover (*Unread / VIP / Needs Reply*) with inline hover actions (Read / Archive / Star) and Mark All Read, plus interactive macOS Notification Center actions that triage in the background without stealing focus.
- **Local Structured Entity Cards**: Zero-token local extraction cards in the reader for **bills/invoices, parcel tracking, and flight/train itineraries** with 1-click copy and collapse controls.
- **Offline Mutation Queue, Storage Manager & Sync Health Diagnostics**: Failed remote mutations (flags, moves, deletes, labels) queue locally in SQLite with capped exponential-backoff auto-replay and a sidebar pending-sync indicator; **Settings → Connection** provides live per-account sync health diagnostics, queue retry/discard controls, metadata-preserving attachment/AI cache pruning, and SQLite `VACUUM`.
- **Thread Muting (`⇧⌘M`)**: Silence noisy discussion threads so future replies are automatically marked read and suppress desktop notifications, filterable anytime via `is:muted`.
- **Native Print (`⌘P`), Multi-Format Export & Reader Preferences**: Print or export emails to light-paper PDF (with remote-tracker blocking), YAML-frontmatter Markdown, or RFC 5322 `.eml`, alongside persistent reading zoom (`85%`–`140%`), Standard/Wide reading width, and configurable mark-as-read delay.
- **Smart Mail Rules Engine, Templates Gallery & JSON Portability**: Multi-condition/action automation with dry-run preview, hit stats, natural-language AI rule generation, 6 curated non-destructive rule templates, and versioned JSON import/export with deduplication.
- **Subscription Hub & Bulk Cleanup Workbench**: Aggregates newsletters and promotions with search, noise-frequency sorting, read-health meters, multi-select bulk archive / silent RFC 8058 unsubscribe, 1-click auto-archive rule creation, and AI Newsletter Digest.
- **Attachments & Receipts Hub + Safety Guard**: Cross-account SQLite attachment index grouped by *PDF & Invoices*, *Images*, *Documents*, and *Archives*, with embedded native macOS `QLPreviewView` QuickLook sheet plus offline attachment risk inspection, caution/high-risk badges, and high-risk open confirmation guards.
- **OTP Verification Code Assistant, Snooze & Follow-up**: Automatic EN/ZH verification code extraction (with 1-click / auto-copy and `MenuBarExtra` quick access), Snooze wakeups, and reply tracking.

### Local-First AI, Reader & Security
- **Daily Inbox Briefing & Ask Your Inbox (Local FTS5 RAG)**: Generates structured daily briefings and answers natural-language questions over your mailbox with clickable citations jumping straight to source emails — zero external vector DB required.
- **Streaming AI & Offline Bilingual Translation**: OpenAI-compatible & local CLI AI backends for streaming summaries, action-item extraction, draft replies, and writing polish; native macOS offline Translation framework with Original / Translated / Bilingual modes and per-sender auto-translate memory.
- **Smart Reader Outline, Reading Time & Native Read-Aloud TTS**: Zero-dependency EN/ZH reading-time estimate and interactive heading outline popover for long emails with smooth anchor scrolling (`allowsContentJavaScript=false`), paired with a pure Apple `AVFoundation` **Read-Aloud TTS Player** featuring quote/signature stripping and automatic EN/ZH voice selection.
- **HTML Dark Reader 2.0**: Hue-preserving contrast lift for dark-navy commercial typography, light gradient neutralization, and automatic Atelier Light Paper for baked-graphic HTML emails (with per-sender override memory).
- **Phishing Shield, Domain Trust Policies & Privacy Control Center**: Evaluates SPF/DKIM/DMARC authentication headers, display-name spoofing, `Reply-To` domain mismatches, Punycode/IDN homographs, and mismatched HTML link targets with an interactive confirmation guard; supports 1-click per-domain trust rules (*Trusted / Suspicious / Blocked*), aggregated Tracker Shield analytics in **Settings → Privacy**, `ammonia` HTML sanitization, and `WKContentRuleList` remote-tracker blocking.

### Rust Engine, Protocols & Provider Presets
- **`#![forbid(unsafe_code)]`** across all 13 Rust crates, pure `rustls` TLS, bundled SQLite WAL + FTS5 (zero CGO, zero OpenSSL), encrypted AES-256-GCM credential vault (`0600`).
- **Actor-per-Account multi-protocol sync**: IMAP/SMTP (Implicit TLS / STARTTLS, `IMAP IDLE`, RFC 6154 `SPECIAL-USE`, Modified UTF-7), OAuth2 PKCE (`XOAUTH2`), Gmail REST API v1, Microsoft Graph API v1.0, and JMAP (RFC 8620/8621).
- **Per-Account Proxy & 10 Presets**: Independent `http://` / `socks5://` / `socks5h://` proxy per account with built-in presets for **Gmail / Google Workspace**, **Outlook / Microsoft 365**, **iCloud**, **QQ / Foxmail**, **Tencent Exmail**, **NetEase 163 / 126**, **Alibaba Enterprise Mail**, **LINUX DO Mail**, and **Custom IMAP/SMTP/JMAP**, plus a Cloudflare Email Worker Temp Mail gateway (`deploy/cloudflare-worker/worker.js`).

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘K` | Open Live Command Palette (`>` commands, `#` labels/views, `@` messages/senders, MRU) |
| `g` then `i`/`r`/`f`/`z`/`o`/`s`/`c`/`d`/`t`/`a`/`u`/`m`/`,` | Two-key Go-To chords with floating keycap HUD (Inbox, Needs Reply, Follow-ups, Snoozed, OTP, Starred, Scheduled, Drafts, Sent, Attachments, Subscriptions, Temp Mail, Settings) |
| `?` / `⌘/` | Toggle Keyboard Shortcuts Cheat Sheet (0ms) |
| `⌃1` – `⌃6` | Switch Split Inbox tab (*Primary / VIP / Updates / Digests / Promos / All*) |
| `⌘1` – `⌘5` | Jump to Smart Views (*Unified Inbox / Needs Reply / OTP / Starred / Temp Mail*) |
| `j` / `k` | Next / Previous message |
| `⌘N` / `⌘R` / `⇧⌘R` / `⇧⌘F` | New message / Reply / Reply All / Forward |
| `⌘↩` | Send quick reply or composed message (with undo window) |
| `⌘E` / `⌘U` / `⇧⌘L` / `⇧⌘M` / `⌘⌫` | Archive / Toggle Read / Toggle Star / Mute Thread / Delete |
| `⌘Z` | Undo last triage action (Archive / Delete / Read / Star / Mute, up to 25 steps) |
| `⌘=` / `⌘-` / `⌘0` / `⌘P` | Zoom In / Zoom Out / Reset Reader Zoom / Print Message |
| `⇧⌘C` | Copy message reference / `plume://` deep link |
| `t` / `s` / `h` | Cycle Translation / AI Summarize / Natural-Language Smart Snooze |
| `Y` / `F` / `N` *(in Screener)* | Approve to Inbox / Route to Feed / Screen Out first-time sender |

---

## AI Agent-First Email (`plume mcp`, `plume --json` & Agent Skill)

AI agents (Claude Desktop, Cursor, Antigravity, Windsurf, Zed, Claude Code, Codex, etc.) can triage, search, extract OTPs, draft, and send emails **without ever touching your passwords or OAuth tokens**:

- **Zero Credential Exposure**: Credentials remain encrypted inside `plume-daemon`'s vault; agents communicate solely over `Unix Domain Socket (0600)` or Bearer-authenticated HTTP JSON-RPC.
- **Native MCP Server 2.0 (`plume mcp`)**: Built-in JSON-RPC 2.0 stdio server with tiered permissions — **read-only by default** (tools including `plume_read_thread`, `plume_list_labels`, `plume_list_attachments`, `plume_daily_briefing`; resources `plume://status`, `plume://inbox/recent`, `plume://otps/recent`, `plume://labels`, `plume://briefing/daily`; and 4 native MCP prompts `morning_briefing`, `inbox_zero_triage`, `draft_reply`, `extract_action_items`), opt-in `--allow-triage` (adds `plume_apply_label`, `plume_save_draft` without sending, plus flag/move/snooze/follow-up), and opt-in `--allow-send` (enforcing `idempotency_key` and `undo_secs >= 5`). Generate ready-to-paste configs via `--print-config` or one-click copy in **Settings → AI**.
- **Idempotent Delivery, Diagnostics & Safe Batch Triage**: `plume send` enforces `--idempotency-key` and `--undo-secs`; `plume doctor [--strict]` runs an 8-point environment, vault, daemon, sync, and SQLite health check; `plume batch` previews changes with `--dry-run` and guards deletions with `--yes`.

```bash
# Start native MCP 2.0 stdio server (read-only by default; opt-in --allow-triage / --allow-send)
plume mcp
plume mcp --allow-triage --print-config claude   # also supports: cursor, generic

# Full-stack diagnostics, status & local inbox insights
plume doctor --strict
plume --json status
plume --json insights --days 30

# List inbox, inspect threads, run structured Search 2.0, or extract OTP codes
plume --json list --smart unified_inbox --limit 20
plume --json thread <message_id>
plume --json search "is:vip has:attachment invoice"
plume --json otp

# Manage drafts, labels, rules, human-friendly snooze/follow-up, and safe batch triage
plume --json drafts save --account work --to bob@example.com --subject "Update" --body "Draft..."
plume --json labels list
plume --json rules list
plume --json snooze <message_id> --until "tomorrow 9am"
plume --json followup <message_id> --in 2d
plume --json batch archive --query "category:promotions is:read" --dry-run

# Idempotent send with a 5-second undo window
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>

# Stream real-time mail & OTP events with filters, wait modes, and local command hooks
plume watch --event new_message,otp_detected --from github --once --timeout-secs 60
plume watch --event otp_detected --exec 'jq -r .code | pbcopy'

# Batch export to portable MBOX or EML (+ manifest.json) and inspect archives offline
plume --json export --format mbox --smart unified_inbox --output ./inbox.mbox
plume --json export --format eml --query "has:attachment invoice" --output-dir ./invoices
plume --json archive inspect ./inbox.mbox

# Vault-safe non-credential config backup & SHA-256 verified restore
plume --json backup --output ./plume-config.json
plume --json restore --input ./plume-config.json --dry-run
```

Install the bundled Agent Skill ([`skills/plume/SKILL.md`](skills/plume/SKILL.md)):

```bash
ln -sfn "$PWD/skills/plume" ~/.gemini/config/skills/plume
```

---

## Quick Start

### 1. Download Prebuilt Release (macOS Apple Silicon & Linux x86_64)

Download prebuilt binaries directly from [GitHub Releases](https://github.com/Jiabinone/plume-mail/releases/latest):

- **`Plume-Mail-macos-arm64.zip`** — Native macOS 15+ SwiftUI App + bundled Rust daemon
- **`plume-cli-macos-arm64.tar.gz`** — Standalone macOS `plume` CLI & daemon binary
- **`plume-linux-x86_64.tar.gz`** — Standalone Linux daemon & CLI binary
- **`SHA256SUMS.txt`** — Checksums for all release archives

After unzipping `Plume Mail.app` into `/Applications` (first launch on ad-hoc signed CI builds):

```bash
xattr -dr com.apple.quarantine "/Applications/Plume Mail.app"
open "/Applications/Plume Mail.app"
```

### 2. Build & Run from Source (macOS 15+)

```bash
# Build Rust release engine + SwiftUI app, assemble dist/Plume Mail.app, and install to /Applications/Plume Mail.app
bash scripts/build-macos-app.sh --install
# Options: --no-install (keep in dist/), --install-dir <path>, --open (launch after install)

# Optional: create a 10-year local signing cert so macOS permissions persist across rebuilds
bash scripts/create-local-signing-cert.sh

# Option A: Explore immediately with built-in Demo data (no real account required)
PLUME_DEMO=1 open "/Applications/Plume Mail.app"

# Option B: Launch for real mailboxes (add accounts in Settings -> Accounts)
open "/Applications/Plume Mail.app"
```

### 3. Standalone Daemon & CLI

```bash
cargo run --release --bin plume -- daemon --mode both --listen 127.0.0.1:7878 --demo
```

### 4. Self-Host with Docker + Connect from macOS

```bash
cp .env.example .env
# Generate a 32-byte key: openssl rand -base64 32 -> set PLUME_MASTER_KEY in .env
docker compose up -d --build
```

Then open `Plume Mail.app` → **Settings → Connection**, switch to **Remote Self-Hosted Node**, and enter your server URL and Bearer Token.

---

## Documentation

- [Architecture Overview](docs/architecture.md) — Engine internals, security invariants, and two-phase outbox state machine.
- [Email Provider Setup Guide](docs/provider-setup.md) — IMAP/SMTP/JMAP/OAuth2 setup for supported providers.
- [Feature Specs](docs/specs/) — Detailed SDD specifications for Split Inbox 2.0, First-Time Sender Screener, Focus Mode & Quiet Hours, `plume://` Deep Links, Auto-Expiry Retention, Native MCP Server (`plume mcp`), Natural-Language Smart Snooze, Search 2.0, Phishing Shield, Markdown Rich Compose, Offline Mutation Queue, Menu Bar Triage, Local Entity Cards, MBOX/EML Backup, Attachments Hub, FTS5 RAG Briefing, and more.
- [AI Agent Skill Reference](skills/plume/SKILL.md) — Guardrails, CLI commands, and HTTP JSON-RPC examples.
- [Security Policy](SECURITY.md) · [Contributing Guide](CONTRIBUTING.md)

---

## Development & Verification

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
swift test --package-path apple
```

## License

[MIT License](LICENSE)
