# Reader Thread Participants Radar & External-Domain Strip

## Problem Statement

In active multi-person email threads, participants are frequently added to `To` or `Cc` mid-conversation—including external company domains mixed into internal work threads. Currently, `MessageDetailView` only displays the single message's raw `From` / `To` / `Cc` lines, making it easy to miss who else is on the thread or whether an external organization is copied before hitting Reply All.

## Solution

Add a deterministic, zero-token **Thread Participants Radar** to `MessageDetailView`:
1. **Pure-Swift Analyzer (`ThreadParticipantsAnalyzer`)**:
   - Aggregates and deduplicates (case-insensitive normalized email) all participants across `detail.summary.from`, `detail.to`, `detail.cc`, and `store.threadMessages` (falling back gracefully to single-message recipients when there is only 1 message).
   - Classifies each participant relative to the owning account's domain:
     - **External** (when the owning account uses a corporate/custom domain and the participant's domain differs, ignoring case and subdomains of the same organization root where appropriate; freemail-to-freemail accounts treat participants as standard/neutral rather than noisy external alerts).
     - **Internal** (matches owning account domain).
     - **Self** (matches owning account email).
     - **VIP** (cross-referenced against `store.senderPreferences`).
   - Tracks each participant's roles (`from`, `to`, `cc`) and message count in the thread.
2. **Compact Atelier Strip (`MessageDetailView+Participants.swift`)**:
   - Rendered cleanly right below `detailHeader(detail)` whenever the email/thread has `>= 2` unique participants (excluding drafts).
   - Displays overlapping initials micro-avatars, total participant count (e.g., `4 participants`), and—when external participants are present on a corporate account—a crisp amber **External** badge (`1 external` / `1 位外部`) for instant situational awareness.
   - Clicking the strip opens the interactive **Thread Participants Popover**.
3. **Interactive Participants Popover (`ThreadParticipantsPopoverView.swift`)**:
   - Groups participants with **External** surfaced first (when present), followed by **Internal / Participants**, showing display name, email address, role pills (`From` / `To` / `CC` / `VIP`), and quick row actions:
     - **Copy Address** (with instant checkmark feedback)
     - **Compose to Person** (opens Compose window pre-filled to that participant)
     - **Filter Emails** (runs `from:<address>` search in the message list)
   - Header includes a 1-click **Copy All Emails** button (formatted as clean comma-separated addresses).

## User Stories

1. As a professional reading a group thread, I want a compact "Who's on this thread" strip below the header showing how many people are on the thread and immediately flagging if any external domains are copied.
2. As a user about to Reply All on a sensitive thread, I want to click the participants strip to inspect every participant grouped by External vs Internal, see their roles (`From`/`To`/`CC`/`VIP`), and verify no unintended recipient is included.
3. As a user coordinating a group follow-up, I want 1-click buttons in the popover to copy a single email, copy all participant emails, compose directly to one person, or filter all messages from that person.
4. As a personal freemail user (`gmail.com` / `icloud.com` / `qq.com`), I want the participants strip to remain calm and helpful without falsely flagging every friend's domain as an "External Alert".
5. As a bilingual user in `--demo` mode (Light/Dark & EN/ZH), I want the participants strip and popover to render cleanly with 100% EN/ZH parity and zero layout clutter.

## Implementation Decisions

- **Pure-Swift Analyzer (`apple/Sources/PlumeModels/ThreadParticipantsAnalyzer.swift`)**:
  - Pure static `analyze(detail:threadMessages:accountEmail:vipAddresses:) -> ThreadParticipantsSummary`.
  - Built-in freemail domain set (`gmail.com`, `googlemail.com`, `outlook.com`, `hotmail.com`, `live.com`, `icloud.com`, `me.com`, `mac.com`, `yahoo.com`, `qq.com`, `foxmail.com`, `163.com`, `126.com`, `sina.com`, `proton.me`, `protonmail.com`, `fastmail.com`) so corporate-vs-external highlighting only triggers when the owning account is a custom/work domain.
  - Deterministic sorting: External first, then VIP, then message count DESC, then display name / address ASC.
  - Pure helper `copyAllString(excludingSelf:)` producing clean comma-separated email addresses.
- **Self-Contained L10n (`apple/Sources/PlumeModels/ThreadParticipantsL10n.swift`)**:
  - 100% EN/ZH key and format-placeholder parity without editing `Localizable.strings`.
- **Atelier UI (`ThreadParticipantsPopoverView.swift` + `MessageDetailView+Participants.swift`)**:
  - Keep `MessageDetailView.swift` changes minimal (~6–10 lines: `@State var showParticipantsPopover = false` + `threadParticipantsStrip(detail)` call), staying well below 800 lines.
  - Respect `accessibilityReduceMotion` and Light/Dark `PlumePalette`.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/ThreadParticipantsAnalyzerTests.swift`)**:
  - Test deduplication across `From`, `To`, `Cc`, and multiple `threadMessages` (case-insensitive email matching, preserving best non-empty display name).
  - Test corporate account internal vs external classification (external flagged, same domain internal, self flagged).
  - Test freemail account neutrality (no noisy external alert when owning account is `gmail.com` or `qq.com`).
  - Test VIP tagging, role badges, message count aggregation, deterministic ordering, and `copyAllString`.
  - Test `ThreadParticipantsL10n` 100% EN/ZH key and placeholder parity.
- **Visual QA**: Zero-Hijack Peekaboo capture of `--view unified_inbox` in `--demo` mode across Light/Dark & EN/ZH verifying the participants strip renders cleanly below the detail header without clipping, scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Modifying Rust backend RPCs or SQLite schema.
- Editing `AppStore.swift`, `MessageDetailView+Header.swift`, or `Localizable.strings`.
