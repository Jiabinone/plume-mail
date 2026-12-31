# Thread Timeline 2.0: In-Thread Search, Participant/Attachment Filters & Markdown Digest

## Problem Statement

Long email threads (5–20+ replies across multiple participants and days) are one of the highest-friction reading experiences in daily email. Currently, `ThreadTimelineView` displays a collapsed count bar that expands into a flat chronological list. Users cannot see at a glance how many unread replies or attachments exist in the thread, cannot filter the thread to a single participant's messages or attachment-bearing replies, cannot search within the thread for a keyword, and cannot copy a clean chronological thread summary for notes or team chat.

## Solution

Upgrade `ThreadTimelineView` with a lightweight, zero-dependency **Thread Timeline Insights & Filter Bar**:

1. **Pure-Swift Thread Insights & Filter Engine (`ThreadTimelineInsightsEngine.swift`)**:
   - `ThreadSnapshotMetrics`: computes total messages, unread count, attachment-bearing message count, deduplicated `ThreadParticipantSummary` list (normalized email, display label, message count, VIP status, ordered by message count desc then recency), and compact date span metadata.
   - `ThreadTimelineFilterState`: supports `mode` (`.all`, `.unread`, `.withAttachments`), optional `participantAddress: String?`, and case-insensitive `query: String` (matching sender name, sender address, subject, and snippet).
   - `exportMarkdownDigest(messages:localeCode:)`: generates a clean chronological Markdown timeline (subject header, participant count, bullet per message with timestamp, sender, `[Attachment]` marker when applicable, and snippet) for one-click clipboard copy.
2. **Collapsed Header Badges + Expanded Filter Bar (`ThreadTimelineFilterBarView.swift` & `ThreadTimelineView.swift`)**:
   - **Collapsed Header**: adds subtle, non-intrusive metadata pills when present (unread dot + count, paperclip + attachment message count) next to the `current / total` capsule so users immediately know what's inside the thread.
   - **Expanded Filter Bar**: compact horizontal strip above the timeline rows containing:
     - Filter pills: `All`, `Unread (N)` (shown when unread > 0), `Attachments (N)` (shown when attachment messages > 0)
     - Compact inline search field (`Filter thread…`) with clear button
     - One-click **Copy Digest** icon button (copies Markdown timeline to `NSPasteboard` with transient checkmark feedback)
     - Scrollable participant filter chips (avatar/name + count; clicking toggles filtering to that participant's messages in the thread)
   - **Empty Filter State**: when active filters match zero messages, shows a concise empty state with a one-click **Reset Filters** button.
   - Automatically resets active filters when switching to a different thread (`threadMessages` root/ids change) so stale filters never hide messages in the next email.

## User Stories

1. As a user opening a long work thread, I want to see unread and attachment counts directly on the thread timeline bar, so I know immediately if there are attachments or unread replies without expanding every message.
2. As a user looking for a file in a 10-message thread, I want to click the **Attachments** filter pill to show only messages with attachments and jump straight to the right reply.
3. As a user reviewing what a specific teammate said, I want to click their participant chip or type a keyword in the inline thread search box to narrow the timeline instantly.
4. As a user documenting a decision in Notion, Linear, or Slack, I want to click **Copy Digest** to copy a clean chronological Markdown summary of the thread.
5. As a bilingual user, I want all filter pills, tooltips, empty states, and Markdown digest headings localized in both English and Simplified Chinese (`en` and `zh-Hans`).

## Implementation Decisions

- **Strict File-Size & Ownership Boundaries**:
  - Keep `ThreadTimelineView.swift` (currently 351 lines) well below 800 lines by placing the filter toolbar and participant chips in a dedicated sibling view `ThreadTimelineFilterBarView.swift`.
  - Do not modify `MessageDetailView.swift`, `MessageDetailView+Header.swift`, or `MessageListView.swift` (zero conflict with in-flight tickets).
- **Pure-Swift Models (`ThreadTimelineInsightsEngine.swift`)**:
  - Deterministic, side-effect-free functions operating directly on `[MessageSummary]` (already loaded in `store.threadMessages`), requiring no new daemon RPCs.
- **Accessibility & Motion**:
  - Respect `accessibilityReduceMotion` for filter/copy feedback transitions and provide full `help` / `accessibilityLabel` strings in EN and ZH-Hans.

## Testing Decisions

- **Unit Tests (`apple/Tests/PlumeModelsTests/ThreadTimelineInsightsEngineTests.swift`)**:
  - Metrics computation (total, unread, attachment counts, participant deduplication & ordering)
  - Filter combinations (`.all`, `.unread`, `.withAttachments`, participant filter, case-insensitive query matching sender/subject/snippet, combined AND logic)
  - Markdown digest output in EN and ZH-Hans (chronological order, attachment markers, empty-input handling)
  - 100% EN/ZH localization key parity
- **Visual QA**:
  - Verify `--demo --view unified_inbox --expand-thread` in Light/Dark × EN/ZH-Hans via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Full-body (HTML) search across unloaded messages in the thread (operates on `MessageSummary` metadata & snippet for instant zero-latency filtering).
- External domain warning banners (already covered separately).
