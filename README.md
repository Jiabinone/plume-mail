<div align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="Plume App Icon" />
  <h1>Plume Mail</h1>
  <p>
    <strong>Local-first native macOS email client (SwiftUI + Rust daemon) with Split Inbox 2.0, Workspace Spaces, Recurring &amp; OOO Automation, Mail Merge, Touch ID App Lock, MCP Server 4.0 (<code>plume mcp</code>) &amp; AI Agent CLI.</strong>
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
    <img src="docs/assets/screenshot-en-dark.png" alt="Plume Mail with the unified inbox, a pinned conversation and the message body below its attachments" width="100%" />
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

### Reading and reviewing mail

| Task | In the Mac app |
| --- | --- |
| Read a message in a narrow window | The reader keeps the body in view. **More details** advances through header sections without moving the body. Expand the recipient line to check the full To and Cc addresses. |
| Check a reply | Quick Reply shows the resolved recipients. When Plume flags a message or sender as risky, it shows the destination address and hides suggested replies. |
| Review old drafts | In **Drafts**, choose **Review** to see drafts last edited at least seven days ago, including any hidden by the current draft filter. Confirm **Move to Trash** or cancel. |
| Check a batch of subscriptions | **Select** shows the full addresses and message counts for selected senders, including those hidden by a filter. In **Feed**, the mark-read count follows the current source. |
| Find a file | Select an account in **Attachments**. Turn on **Content** to include text already indexed on this Mac. |
| Check a pending change | In **Settings → Connection**, visible retry times count down in seconds during the last minute. When the deadline passes, the waiting state remains until the service reports a new result. |

### Smart Inbox, Triage & Productivity
- **Sidebar Quick Filter & Multi-Account Unread Rollup**: Instant bilingual quick filter bar in the sidebar across Smart Folders, Saved Views, Custom Labels, and account folders (with temporary filter auto-expansion), paired with a compact multi-account unread rollup strip respecting Focus Mode.
- **Workspace Spaces & Native Drag-and-Drop Triage**: Switch between isolated multi-account **Workspace Spaces** directly from the sidebar (manage profiles in **Settings → Accounts**), and drag messages natively onto sidebar folders, smart views, or custom labels for instant triage.
- **Quick Action Macros Studio**: Build reusable multi-step triage macros (12 step kinds, 4 curated starter presets) with a toolbar popover runner, destructive-action guard, 680×520 studio sheet, and `⌘K` Command Palette triggers.
- **Split Inbox 2.0 & VIP Senders**: Six-way adaptive category bar (**Primary / VIP / Updates / Digests / Promos / All**) with `⌃1`–`⌃6` shortcuts, deterministic zero-token local classification, remembered per-sender routing, on-demand AI re-classification, and per-tab batch actions (*Archive All Promos*, *Mark All Read*).
- **First-Time Sender Screener 2.0**: HEY-style consent gatekeeper for unknown first-time senders with a compact inbox banner, domain-grouped batch screening, smart intent tags, Pending/Reviewed queues, one-click reset, and `Y` / `F` / `N` keyboard or batch triage (*Approve to Inbox / Route to Feed / Screen Out*).
- **Inbox Zero Speed-Triage Deck**: Keyboard-first 760×580 sprint deck for clearing unread mail rapidly card-by-card with a two-tier responsive action footer (`E`/`U`/`H`/`S`/`R`/`D` primary triage + `Space`/`Z`/`Esc` deck controls), non-wrapping keycap badges, fade-masked scrollable previews, and progress tracking.
- **Needs Reply SLA, Follow-Up, Snoozed, Sent & Drafts Readiness Triage Bars**: Dedicated triage bars across **Needs Reply** (SLA urgency buckets & batch cleanup), **Follow-ups** (Overdue / Due Today / Upcoming filters, urgency sort, auto-focus on the most urgent item, 1-click polite Nudge drafts in Gentle/Direct/Check-in tones, `+2d`/`+1w` extensions), **Snoozed** (wake-up timeline buckets with 1-click early wake-up or reschedule), **Sent** (replied / awaiting / overdue status radar with `Track +3d` and 1-click Nudge), and **Drafts** (readiness scoring & batch stale-draft cleanup).
- **Focus Mode, Quiet Hours & Catch-Up Triage**: Toolbar Focus Mode toggle and scheduled Quiet Hours that hold routine desktop notifications in a tiered **Focus Catch-Up Triage** queue for batch sorting while allowing VIP senders and OTP verification codes to break through.
- **Auto-Expiry & Inbox Retention Policies**: Configurable inbox hygiene sweeps (e.g., expired OTPs, old read promotions, digests, or updates) with read-only dry-run preview, starred/pinned/VIP safety guardrails, and policy management in **Settings → Rules**.
- **Bilingual Natural-Language Smart Snooze (`h`)**: Press `h` to open a natural-language snooze palette supporting English and Chinese phrases (*"tomorrow morning"*, *"next Monday 9am"*, *"下周一上午9点"*, *"2小时后"*) with live timestamp preview and customizable preset hours.
- **`plume://` Deep Links, `mailto:` Handler & Rich Reference Copy (`⇧⌘C`)**: Open messages, searches, views, or compose windows via `plume://` URLs and standard `mailto:` links, and copy deep links, Markdown links, or task-list references from the message header.
- **Pinned Emails, Thread Timeline 2.0, Participant Radar & Batch Workbench**: Pin critical emails above *Today*; filter multi-message conversations by unread/attachments/participants, search within threads, copy Markdown digests, and inspect the **Thread Participants Radar** (external-domain warning strip & interactive participant popover); select multiple messages to open the **Batch Intelligence Workbench** with per-sender breakdown & refinement chips, batch triage/snooze/labeling, and Markdown digest export.
- **Sender Dossier 2.0 (Full-Mailbox Colleagues & Private Notes)**: Click any sender's avatar or name to inspect relationship cadence tiers, unread/attachment ratios, full-mailbox cross-folder `@domain` colleagues (with 1-click domain/colleague filtering), local private contact notes, 1-click Markdown brief copy, VIP/trust toggles, and rule creation.
- **Search 2.0, Visual Saved-View Query Builder & Recent History**: Instant SQLite FTS5 `trigram` search (fast EN/ZH & Unicode case-insensitive matching) with structured operators (`from:`, `to:`, `label:`, `has:attachment`, `is:unread`, `is:starred`, `is:vip`, `is:pinned`, `is:muted`, `category:`, `after:`, `before:`, `account:`), editable chips, recent search history, AI natural-language query parsing, and a **Visual Saved-View Query Builder** featuring 6 curated templates, boolean/time-window toggles, and live local hit-count previews.
- **macOS Spotlight (`⌘Space`) Integration**: Native CoreSpotlight indexing with privacy controls in **Settings → General** so you can find and open emails directly from macOS Spotlight.
- **Custom Color Labels, Consolidation Studio & IMAP/Gmail Sync**: Multi-label organization with 10 Atelier colors, sidebar counts, bulk labeling, `label:` filtering, a **Label Manager & Consolidation Studio** (health diagnostics, rename, merge, reorder, and delete), and bidirectional protocol sync via RFC 3501 IMAP keywords (`$plume_*`) and Gmail user labels.
- **Meetings Agenda Hub, Unified Schedule Calendar & `.ics` Invites**: Local Rust RFC 5545 parser renders structured meeting cards with timezone-aware schedules, conference link phishing guard, 1-click **Add to Calendar** / **Export `.ics`**, and Accept/Tentative/Decline RSVP replies attaching `METHOD:REPLY` `.ics`. Sidebar **Meetings Agenda Hub** (780×590) aggregates `.ics` invites and meeting links with EventKit conflict detection, clearable conflict filters, wrapping bucket pills, and HTTPS join-link guards, while **Unified Schedule Calendar** brings meetings, scheduled sends, recurring sends, snoozed items, and follow-ups into one week/month/agenda cockpit with a responsive toolbar and compact Month side-pane cards.
- **Recurring Scheduled Emails & Per-Account Out-of-Office**: Rust Gregorian **Recurring Emails** scheduler (6 cadences, leap-year/month-end clamping, UTC offset handling, idempotent SQLite v13 dispatch) paired with a responsive 820×590 studio sheet (status-capsule sidebar, separated Cadence/Time & stacked End Date / Max Sends stop conditions, delivery history pills, and validation footer); plus per-account **Out-of-Office Auto-Responder** with RFC 3834 loop-prevention headers across SMTP/Gmail/JMAP/Graph, CR/LF injection protection, live sync dispatch, dry-run preview, and per-sender cooldown log governance.
- **Inline Quick Reply, Compose Productivity & Attachment Protection**: Docked bottom quick reply bar with EN/ZH **Smart Reply Chips**, Reply/Reply All toggle, and `⌘↩` undo-send queueing. Standalone Compose adds:
  - **Personalized Mail Merge Studio** (RFC 4180 CSV/TSV & Contacts import, 100-recipient cap, `{{var|fallback}}` guard, skipped-row diagnostics, HTML preview, idempotent staggered queue) and **Draft Version History** (auto-checkpoints, CJK/Latin word-level LCS diff, pre-restore snapshots).
  - **`/` Slash Snippet Autocomplete** & **Reply Templates Studio** (categories, shortcut conflict detection, live variable preview, starter packs, JSON import/export), **Markdown Rich Compose** with **Compose Table Studio** (TSV/CSV/Markdown paste converter), and **RFC 5545 Calendar Invite Builder** (direct `.ics` attachment send).
  - **Deliverability & Spam Radar**, **Recipient Timezone & Polite Send Advisor**, **Quote & Disclaimer Cleaner**, **Outbound Link Sanitizer**, **Merged `@group` & Contact Autocomplete** (with BCC privacy routing), **Clarity & Reading Coach**, **Identity Mismatch Guard**, **Multi-Signature Studio**, and crash-safe offline draft recovery.
  - **Compose Attachment Protection**: **Image EXIF/GPS Scrubber & Resize**, **Confidential PDF & Image Watermark Studio** (vector PDF & raster preview), and **PDF Password Encryption & Permission Lock** with a same-email password-leak guard.
- **Email Action Checklist, Cross-Inbox Action Items Hub & Thread Decisions Brief**: Zero-latency EN/ZH action-item extraction in the reader with due-date hints, Markdown export (`plume://` deep links), and 1-click **Apple Reminders** sync; a cross-inbox **Action Items Hub** (Overdue / Today / This Week / No Date buckets); and a zero-token **Thread Decisions & Q&A Brief** extracting decisions, open questions, deadlines, amounts, and participant pulse.
- **Reader Intelligence Tools (Related Threads, Revision Diff, Tables, Code & Lightbox)**: Zero-token local **Related Threads Radar** (TF-IDF + weighted Jaccard jump-to-context), **Email Revision Diff Studio** (Unified/Side-by-Side/Changes Only with CJK/Latin word-level LCS diff), **Email Table Extractor** (multi-row `thead` merging, numeric stats, formula-safe CSV/TSV/Markdown/JSON export), **Code / JSON / Diff / Stack-Trace Inspector**, and **Reader Image Gallery & Fullscreen Lightbox** (`←`/`→`, `+`/`-`/`0`, `R`, `⌘C`, batch save).
- **Custom Keyboard Shortcuts Studio, Dynamic Menus, `G` Chords & `⌘K` Palette**: 4 conflict-free presets (**Plume Default**, **Gmail Classic**, **Superhuman Flow**, **Vim Minimal**) with live key recording, conflict detection, JSON import/export, full runtime routing across 22 main actions, and dynamic native macOS menu bar sync. Pair with Gmail/Superhuman-style `G` + key chords (floating HUD), `⌘K` Command Palette with `>`/`#`/`@` scopes and natural-language actions, 25-step Triage Undo (`⌘Z`), and customizable trackpad swipes.
- **Notification Rules Matrix & Outbound Webhooks**: Per-category/account/domain notification matrix with lock-screen privacy preview simulator in **Settings → General**, plus a real-time **Outbound Webhook & Multi-Channel Alert Studio** supporting **Slack, Discord, Bark, ntfy, and HMAC-SHA256 JSON** with SSRF-safe URL validation and cooldown logs.
- **Local Inbox Insights 2.0 (Health Grade & Digest Export)**: Single-pass SQLite analytics modal (7d / 30d / 90d) featuring an **A–F Inbox Health Score** card, actionable recommendations, noisy-sender quick-filter/VIP chips, KPI cards, daily volume chart, category breakdown, 24-hour arrival strip, and 1-click Markdown / JSON digest export.
- **Contacts 2.0, Groups, Signature Harvester & Service Footprint Atlas**: Native Contacts & VIP manager in **Settings → Accounts** with **Contact Groups** (for `@group` compose expansion with BCC privacy routing), **Signature Contact Harvester** (extracts phone/title/company/social cards from email signatures with `.vcf`/CSV export), **Frequent Unlisted Senders** discovery, same-domain batch VIP promotion, and RFC 6350 `.vcf` / RFC 4180 `.csv` import/export. Also includes a **Service & Email Alias Footprint Atlas** inventorying registered services and `+tag` aliases across your inbox.
- **Menu Bar Quick Triage & Interactive Notifications**: Segmented `MenuBarExtra` popover (*Unread / VIP / Needs Reply*) with inline hover actions (Read / Archive / Star) and Mark All Read, plus interactive macOS Notification Center actions that triage in the background without stealing focus.
- **Packages, Trips & Bills Hub + Local Entity Cards**: Zero-token local extraction cards in the reader plus a cross-inbox **Packages, Trips & Bills Hub** (780×590) aggregating parcel tracking, flight/train itineraries, and bills/invoices with a responsive search & category-tab filter bar (with active filter count & reset), non-truncating ETA/departure/amount highlights, 1-click copy, and quick navigation.
- **Outbox Failed-Delivery Recovery, Bounce/NDR Radar & Offline Queue**: Diagnose failed sends across 7 error categories with RPC retry, discard, and recover-to-draft actions; **Bounce / NDR Recovery Radar** parses RFC 3464 DSN delivery failures with contact hygiene tracking and audit export; failed remote mutations queue locally in SQLite with capped exponential-backoff auto-replay. **Settings → Connection** also provides per-account sync diagnostics, a **Sync Activity Log Studio** (credential-redacted ring buffer & Markdown export), **FTS5 Search Index Health & Safe Rebuild Studio**, a **Storage Space Hogs Analyzer**, a **Last-Copy-Protected Duplicate Message Cleaner**, and SQLite `VACUUM`.
- **Thread Muting (`⇧⌘M`)**: Silence noisy discussion threads so future replies are automatically marked read and suppress desktop notifications, filterable anytime via `is:muted`.
- **Native Print (`⌘P`), Local Archive Viewer, Obsidian Vault & Thread PDF Case File**: Print or export emails to light-paper PDF, YAML-frontmatter Markdown, or `.eml`; open offline `.eml`/`.mbox` archives in the **Local Archive Viewer** with tracker stripping; batch-export threads into an **Obsidian Markdown Knowledge Vault** (YAML frontmatter, `[[Wikilinks]]`, `index.md` MOC, optional PII masking); or render whole threads into archival PDFs via the **Thread PDF Case File Studio**. Persistent reading zoom (`85%`–`140%`), Standard/Wide width, and configurable mark-as-read delay included.
- **Smart Mail Rules Engine, Sieve Portability & Hit Audit Log**: Multi-condition/action automation with a **Conflict Auditor**, **Live Sandbox Simulator**, dry-run preview, **SQLite v14 Rule Execution Hit Audit Log & Activity Console**, natural-language AI rule generation, 6 curated templates, versioned JSON import/export, and an **RFC 5228 Sieve Bidirectional Studio** (compile/export rules or import Fastmail/Dovecot scripts with fidelity diagnostics).
- **Subscription Hub, Feed Reader & Digest Issue Studio**: Switch between **Manage** mode (noise sorting, read-health meters, bulk archive / RFC 8058 unsubscribe, auto-archive rules, AI Digest), HEY-style **Feed Reader** mode (single-column sanitized reading stream), and the magazine-style **Subscription Digest Issue Studio** (periodic rollup, collapsible TOC, 1-click mark-read archive, Markdown & tracker-free HTML export).
- **Attachments Hub, OCR Search, Version Diff, Safety Inspectors & Renewal Radar**: Cross-account SQLite attachment index with embedded QuickLook preview, **Cross-Inbox Attachment Full-Text Search** (PDFKit/text/HTML/RTF) with on-device **Apple Vision OCR** for scanned PDFs and images, **Attachment Version Diff Studio** (smart pairing + line/CSV diff), **CSV/TSV Safe Data Explorer & Formula Shield**, **ZIP Safe Inspector** (Zip-Slip/bomb/executable radar & isolated extraction), **PDF Metadata & Annotation Scrubber**, **Incoming Image EXIF/GPS Inspector**, and **Nested `.eml` (`message/rfc822`) Viewer**. Also includes the **Receipt Expense Ledger** paired with a **SaaS Renewal & Trial Countdown Radar** (duplicate detection & multi-currency burn rate).
- **OTP Vault Command Bar & TempMail Hub 2.0**: Automatic EN/ZH verification code extraction with an **OTP Vault** live-countdown hero card, auto-archive after copy, batch expired cleanup, and `MenuBarExtra` quick access; **TempMail Hub 2.0** adds a latest-OTP hero banner, lifecycle filters, generate-and-copy workflow, and expired alias cleanup.

### Local-First AI, Reader & Security
- **Daily Briefing 2.0 (Action Deck) & Scoped Ask Your Inbox 2.0 (Local FTS5 RAG)**: Interactive morning catch-up action deck with backend-hydrated flag sync, persisted handled-progress tracking, section batch triage (protecting high-urgency items), and Markdown export with `plume://` deep links; **Ask Your Inbox 2.0** adds `1..=8760`h time-window, VIP, attachment, and sender filters with contact autocomplete, interactive scope chips for 1-click rerun, and zero external vector DB.
- **Streaming AI, Custom Prompts Library, Provider Presets & Offline Translation**: OpenAI-compatible & local CLI AI backends with 1-click presets (**Ollama, LM Studio, DeepSeek, OpenAI, OpenRouter, etc.**) and a **Local Privacy Endpoint Badge** in **Settings → AI**, supporting streaming summaries, action items, draft replies, and writing polish. Add and run reusable prompts via the **Custom AI Prompts Library** (6 multilingual starters, safe variable substitution, JSON import/export, reader capsule menu), plus native macOS offline Translation (Original / Translated / Bilingual).
- **Smart Reader Outline, Reading Time & Native Read-Aloud TTS**: Zero-dependency EN/ZH reading-time estimate and interactive heading outline popover for long emails with smooth anchor scrolling (`allowsContentJavaScript=false`), paired with a pure Apple `AVFoundation` **Read-Aloud TTS Player** featuring quote/signature stripping and automatic EN/ZH voice selection.
- **HTML Dark Reader 2.0**: Hue-preserving contrast lift for dark-navy commercial typography, light gradient neutralization, and automatic Atelier Light Paper for baked-graphic HTML emails (with per-sender override memory).
- **Phishing Shield, Biometric App Lock, Credential Leak & Tracker Radars**: Native **Touch ID App Lock (`⌃⌘L`)** with idle/sleep timeout and inactive privacy veil (`LocalAuthentication`); SPF/DKIM/DMARC, display-name spoof, `Reply-To`, and Punycode checks; **PII Redaction Studio**; **Reader Outbound Link Inspector**; **Tracker Surveillance Radar Studio** (70+ vendor attribution rules, A–F exposure grades, wrapping category legend, two-layer domain/vendor cards, and exact/inherited per-domain policy controls); **Inbox Credential Leak Radar** (zero-plaintext 6-category secret scanner with SHA-256 fingerprints & rotation ledger); batch **Security Audit Card (Grade A–F)** in **Settings → Privacy**; `ammonia` HTML sanitization; and `WKContentRuleList` tracker blocking.

### Rust Engine, Protocols & Provider Presets
- **`#![forbid(unsafe_code)]`** across all 13 Rust crates, pure `rustls` TLS, bundled SQLite WAL + FTS5 (zero CGO, zero OpenSSL), encrypted AES-256-GCM credential vault (`0600`).
- **Actor-per-Account multi-protocol sync**: IMAP/SMTP (Implicit TLS / STARTTLS, `IMAP IDLE`, RFC 6154 `SPECIAL-USE`, Modified UTF-7), OAuth2 PKCE (`XOAUTH2`), Gmail REST API v1, Microsoft Graph API v1.0, and JMAP (RFC 8620/8621).
- **Per-Account Proxy & 10 Presets**: Independent `http://` / `socks5://` / `socks5h://` proxy per account with built-in presets for **Gmail / Google Workspace**, **Outlook / Microsoft 365**, **iCloud**, **QQ / Foxmail**, **Tencent Exmail**, **NetEase 163 / 126**, **Alibaba Enterprise Mail**, **LINUX DO Mail**, and **Custom IMAP/SMTP/JMAP**, plus a Cloudflare Email Worker Temp Mail gateway (`deploy/cloudflare-worker/worker.js`).

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘K` | Open Live Command Palette (`>` commands, `#` labels/views, `@` messages/senders, MRU & smart actions like `snooze tomorrow 9am`, `followup 3d`, `label`, `move`, `compose`) |
| `g` then `i`/`r`/`f`/`z`/`o`/`s`/`c`/`d`/`t`/`a`/`u`/`m`/`,` | Two-key Go-To chords with floating keycap HUD (Inbox, Needs Reply, Follow-ups, Snoozed, OTP, Starred, Scheduled, Drafts, Sent, Attachments, Subscriptions, Temp Mail, Settings) |
| `?` / `⌘/` | Toggle Keyboard Shortcuts Cheat Sheet (0ms) |
| `⌃1` – `⌃6` | Switch Split Inbox tab (*Primary / VIP / Updates / Digests / Promos / All*) |
| `⌘1` – `⌘5` | Jump to Smart Views (*Unified Inbox / Needs Reply / OTP / Starred / Temp Mail*) |
| `j` / `k` | Next / previous message in the visible list, respecting filters, groups and pinned rows |
| `⌘N` / `⌘R` / `⇧⌘R` / `⇧⌘F` | New message / Reply / Reply All / Forward |
| `⌘↩` | Send quick reply or composed message (with undo window) |
| `⌘E` / `⌘U` / `⇧⌘L` / `⇧⌘M` / `⌘⌫` | Archive / Toggle Read / Toggle Star / Mute Thread / Delete |
| `⌘Z` | Undo last triage action (Archive / Delete / Read / Star / Mute, up to 25 steps) |
| `⌘=` / `⌘-` / `⌘0` / `⌘P` | Zoom In / Zoom Out / Reset Reader Zoom / Print Message |
| `⇧⌘C` | Copy message reference / `plume://` deep link |
| `t` / `s` / `h` | Cycle Translation / AI Summarize / Natural-Language Smart Snooze |
| `⌃⌘L` | Lock Plume Mail immediately (Touch ID biometric App Lock; customizable in Settings → General) |
| `Y` / `F` / `N` *(in Screener)* | Approve to Inbox / Route to Feed / Screen Out first-time sender |
| `E` / `U` / `H` / `S` / `R` / `D`, `Space` / `Z` / `Esc` *(in Speed-Triage Deck)* | Archive / Mark Read / Snooze / Star / Reply / Delete, plus Skip / Undo / Exit sprint |
| `/` or `@group` *(in Compose)* | Slash snippet autocomplete (with `{{var}}` studio) or expand Contact Groups (BCC privacy routing) |
| `←`/`→`, `+`/`-`/`0`, `R`, `⌘C` *(in Lightbox)* | Navigate, zoom/reset, rotate 90°, or copy image in the Reader Image Gallery Lightbox |

> All 22 main-window actions and 23 native menu bar commands follow your active preset (**Plume Default**, **Gmail Classic**, **Superhuman Flow**, or **Vim Minimal**) configured in **Settings → General → Keyboard Shortcuts**.

---

## AI Agent-First Email (`plume mcp`, `plume --json` & Agent Skill)

The review screens and filters above belong to the Mac app. CLI and MCP requests use their own explicit targets and filters.

AI agents (Claude Desktop, Cursor, Antigravity, Windsurf, Zed, Claude Code, Codex, etc.) can triage, search, extract OTPs, draft, and send emails **without ever touching your passwords or OAuth tokens**:

- **Zero Credential Exposure**: Credentials remain encrypted inside `plume-daemon`'s vault; agents communicate solely over `Unix Domain Socket (0600)` or Bearer-authenticated HTTP JSON-RPC.
- **Native MCP Server 4.0 (`plume mcp`)**: Built-in JSON-RPC 2.0 stdio server with strict 3-tier permissions — **50 ReadOnly tools by default**, **92 with `--allow-triage`**, and **97 full (`--allow-triage --allow-send`)**, plus **30 read-only `plume://` resources** and **8 native MCP prompts** (`morning_briefing`, `inbox_zero_triage`, `draft_reply`, `extract_action_items`, `receipts_expense_digest`, `security_privacy_review`, `sender_briefing`, `automation_maintenance_audit`). Beyond core inbox/RAG/briefing/screener/subscriptions/security/attachments/outbox/rules/retention tools, MCP 3.5–4.0 adds control planes for:
  - **Recurring & Out-of-Office**: `plume_list_recurring`, `plume_upsert_recurring`, `plume_run_recurring_now`, `plume_list_ooo`, `plume_set_ooo`, `plume_preview_ooo`, `plume_list_ooo_log`, `plume_clear_ooo_log` (`plume://automation/recurring`, `plume://accounts/ooo`)
  - **Storage Hygiene, Duplicates & Outbox Recovery**: `plume_storage_space_hogs`, `plume_evict_message_cache`, `plume_scan_duplicates`, `plume_cleanup_duplicates`, `plume_prune_cache`, `plume_vacuum_storage`, `plume_list_muted_threads`, `plume_get_outbox_request`, `plume_retry_outbox` (`Send` tier), `plume_discard_outbox` (`plume://storage/duplicates`, `plume://threads/muted`)
  - **Rule Audit, Preview & Templates**: `plume_list_rule_audit_log`, `plume_list_rule_hit_stats`, `plume_clear_rule_audit_log`, `plume_list_templates`, `plume_preview_rule`, `plume_set_message_category` (`plume://rules/audit-log`, `plume://rules/hit-stats`, `plume://templates`)
  - **Account Sync, Rule CRUD & Sender Governance**: `plume_sync_account`, `plume_upsert_rule`, `plume_delete_rule`, `plume_list_screener_decisions`, `plume_reset_screener`, `plume_reset_sender_prefs`, `plume_unsubscribe_sender` (`Send` tier; `plume://screener/decisions`)
  - **Search Index Health & Sender Trust**: `plume_search_index_health`, `plume_maintain_search_index`, `plume_list_trusted_senders`, `plume_trust_sender`, `plume_untrust_sender`, `plume_list_sender_prefs`, `plume_get_sender_pref`, `plume_upsert_sender_pref` (`plume://search/index-health`, `plume://privacy/trusted-senders`)
  - **Sync Activity & Label Consolidation**: `plume_list_sync_activity`, `plume_clear_sync_activity`, `plume_upsert_label`, `plume_delete_label`, `plume_merge_labels`, `plume_reorder_labels` (`plume://sync/activity`)
  Generate ready-to-paste configs via `--print-config` or one-click copy in **Settings → AI**.
- **Idempotent Delivery, Diagnostics & Safe Batch Triage**: `plume send` enforces `--idempotency-key` and `--undo-secs`; `plume doctor [--strict]` runs an 8-point environment, vault, daemon, sync, and SQLite health check; `plume audit [--fail-on-high]` invokes the daemon batch security audit RPC (Grade A–F); `plume recurring` / `plume ooo` / `plume storage` / `plume outbox` / `plume muted` / `plume rules audit-log|stats|clear-log|preview` ship with `--json`, `--dry-run`, and `--yes` safety guards.

```bash
# Start native MCP 4.0 stdio server (read-only by default: 50 tools; --allow-triage: 92; --allow-send: 97)
plume mcp
plume mcp --allow-triage --print-config claude   # also supports: cursor, generic

# Full-stack diagnostics, sync health, security audit & local inbox insights
plume doctor --strict
plume --json health
plume --json insights --days 30
plume audit --format markdown --fail-on-high
plume security set newsletter.example.com --level trusted

# Ask your local mailbox with scoped FTS5 RAG filters
plume --json ask "Summarize Q2 invoices from Alice" --window-hours 168 --from alice --has-attachment

# List inbox, inspect threads, run Search 2.0, or extract/copy/wait for OTP codes
plume --json list --smart unified_inbox --limit 20
plume --json thread <message_id>
plume --json search "is:vip has:attachment invoice"
plume otp --service github --raw --copy --wait --timeout 60

# Screen first-time senders, manage subscriptions & query contact/VIP dossiers
plume --json screener pending
plume --json screener decide news@example.com --decision feed
plume --json subscriptions list
plume --json contacts list --vip
plume --json contacts dossier alice@example.com

# Manage drafts, labels, rules, audit logs, snooze/follow-up, and safe batch triage
plume --json drafts save --account work --to bob@example.com --subject "Update" --body "Draft..."
plume --json labels list
plume --json rules list
plume --json rules audit-log --limit 50
plume --json rules stats
plume --json rules preview <rule_id> --limit 20
plume --json rules clear-log --older-than-days 30 --yes
plume --json snooze <message_id> --until "tomorrow 9am"
plume --json followup <message_id> --in 2d
plume --json batch archive --query "category:promotions is:read" --dry-run

# Recurring schedules, per-account out-of-office, storage hygiene, outbox recovery & muted threads
plume --json recurring list
plume --json recurring preview --file ./schedule.json --count 5
plume --json recurring pause <schedule_id>
plume --json ooo get work
plume --json ooo preview work --limit 20
plume --json ooo log work --limit 20
plume --json storage hogs --limit 20
plume --json storage duplicates scan
plume --json storage duplicates cleanup <msg_id> --dry-run
plume --json storage vacuum
plume --json outbox list
plume --json outbox inspect <outbox_id>
plume --json outbox retry <outbox_id>
plume --json muted

# Idempotent send with a 5-second undo window
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>

# Stream real-time mail & OTP events with filters, wait modes, and local command hooks
plume watch --event new_message,otp_detected --from github --once --timeout-secs 60
plume watch --event otp_detected --exec 'jq -r .code | pbcopy'

# Search attachments, batch-download safely, and export receipt expense ledgers
plume --json attachments list --category pdf_invoice --from stripe --limit 20
plume attachments download <message_id> --all --out ./downloads
plume attachments receipts --days 30 --format csv --output ./expenses.csv

# Batch export to portable MBOX, EML (+ manifest.json), or knowledge-base Markdown notes
plume --json export --format mbox --smart unified_inbox --output ./inbox.mbox
plume --json export --format eml --query "has:attachment invoice" --output-dir ./invoices
plume --json export --format markdown --smart unified_inbox --group-threads --strip-quotes --output-dir ./notes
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

# Run the demo with a separate data directory and local socket
env -u PLUME_SOCKET PLUME_HOME="$(mktemp -d)" "/Applications/Plume Mail.app/Contents/MacOS/PlumeApp" --demo --lang en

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
