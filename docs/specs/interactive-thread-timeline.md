# Spec: Interactive Thread Conversation Timeline

## Problem Statement
`MessageDetailView` already loads `store.threadMessages` via `messages.get_thread`, but renders only a static non-interactive banner (`Conversation · N messages`), forcing users to hunt for earlier replies in the message list.

## Solution
Upgrade the thread strip in `MessageDetailView` into an interactive, collapsible/expandable **Thread Conversation Timeline** (`ThreadTimelineView`).

### Capabilities
- **Collapsed Bar**: Interactive pill/strip showing `Conversation · N messages`, current position (`2 / 2`), quick previous/next thread message stepper buttons, and an animated chevron to expand/collapse (`PlumeMotion.snappy`, 0ms when `reduceMotion`).
- **Expanded Timeline**: Chronological list of every message in `store.threadMessages` connected by a subtle 1.5pt vertical timeline spine:
  - Compact avatar monogram, sender display name (with gold VIP crown if `isVip`), relative timestamp, unread dot, attachment count badge, and 2-line preview snippet.
  - Current open message highlighted with subtle selection border & `"当前 / Viewing"` micro-pill.
  - Clicking any sibling message loads and focuses that message immediately via `store.openThreadMessage(id:)`.
- **Launch Flag for Zero-Hijack QA**: Support `--expand-thread` launch flag to deterministically inspect the expanded timeline state during automated visual QA.
