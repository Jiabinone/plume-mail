# 02: Main Window Shell, Translucent Sidebar & Floating Toasts

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Elevate the main three-column macOS shell and navigation sidebar to Plume Atelier craft—combining native translucent vibrancy, luminous active selection pills, refined collapsible sidebar sections, squircle account monograms, a sleek bottom engine/sync progress capsule, and floating frosted glass toasts for Undo Send and action errors—while preserving comfortable proportions on 13-inch MacBook screens.

**Blocked by:** 01: Plume Atelier Design System Tokens, Shared Primitives & Visual Preview Seam

**Status:** done

## Acceptance Criteria

- [x] The three-column main window clearly expresses the 3-tier surface hierarchy (vibrant translucent sidebar → recessed list column → elevated reading canvas) with zero titlebar white-bar artifacts and clean proportions at both standard desktop and 13-inch (`1280×800`) dimensions.
- [x] Top-right toolbar remains minimal (`Command Palette` and `Compose` only) with tactile hover/press states and clear tooltips.
- [x] Sidebar selected rows use a bespoke continuous-rounded pill with subtle signature accent tint and crisp icon/label contrast in both active and unfocused window states, across Light and Dark modes.
- [x] All four sidebar collapsible section headers (`Focus`, `Smart Tools`, `Mailboxes`, `Accounts`) retain smooth full-row click-to-collapse/expand behavior with zero macOS `NSOutlineView` hover-triangle overlap, refined typography, and balanced `Sync All` + `Add Account` buttons.
- [x] Account rows display elevated squircle monogram badges with subtle inner borders, clean email truncation, tabular unread badges, and synchronized blue spinning indicators during concurrent multi-account sync.
- [x] The sidebar footer status strip and sync activity bar use frosted glass tokens with smooth critically damped entrance/exit (cross-fade under Reduce Motion) and clear partial-failure retry presentation.
- [x] Undo-Send and Action Error overlays render as floating glass toasts at the bottom-center of the reading pane with symmetric enter/exit motion.
- [x] Clean 0-warning build and Zero-Hijack Light/Dark visual verification via `decision-gate` (`ui-qa`) passes with zero layout clipping or overlap.
