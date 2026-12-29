# 03: Message List & High-Velocity Triage

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Transform the middle message list column into a fast, editorial triage stream with a compact unified search-and-filter header, calendar date-group separators, frosted hover quick-action pills for one-click archiving/deleting/starring/read toggling, tactile OTP copy-checkmark morphing, a floating bottom multi-select bulk-action bar, Comfortable/Compact density adaptation, and a serene bespoke empty state.

**Blocked by:** 01: Plume Atelier Design System Tokens, Shared Primitives & Visual Preview Seam

**Status:** done

## Acceptance Criteria

- [x] The search and filter header occupies a tighter vertical footprint with a refined search capsule (inline loading indicator and clear button), compact Unread toggle pill, conditional Local/Remote search scope selector, and Trash-only Empty Trash trigger.
- [x] Messages are visually grouped under subtle calendar recency headers (`Today`, `Yesterday`, `This Week`, `Earlier`) without altering backend queries or breaking multi-select / keyboard navigation.
- [x] Message rows adopt the Plume Atelier 3-step typographic hierarchy (bold unread sender, crisp subject, muted snippet, tabular timestamps), refined unread indicator, and subtle account origin marker in multi-account views.
- [x] Hovering over a message row reveals a frosted quick-action pill rail (`Archive / Move to Inbox`, `Delete`, `Star`, `Mark Read / Unread`) over the top-right corner with zero row height shift or text jitter, and immediate press feedback.
- [x] Clicking an inline OTP pill copies the code immediately and morphs cleanly into a brief green copied-checkmark state before returning.
- [x] Selecting two or more messages surfaces a floating glass bulk-action bar at the bottom of the list (`Mark Read/Unread`, `Star`, `Archive/Restore`, `Delete`, `Clear Selection`) with symmetric enter/exit transition.
- [x] Switching between `Comfortable` and `Compact` list density visibly adjusts row padding and snippet line count cleanly with zero text clipping.
- [x] Empty folder and empty search states display a calm, bespoke Plume Atelier empty view rather than a bare stock placeholder.
- [x] Keyboard arrow navigation remains instantaneous (0ms animation); clean 0-warning build and Light/Dark visual verification via `decision-gate` (`ui-qa`) passes.
