# 03: Sidebar Docked Footer Backdrop Fix, Scroll Clearance & Reduce-Transparency Polish

**What to build:** Fix the sidebar bottom-left visual overlap where `SidebarSyncActivityBar` (sync status / offline-queue banner) floats transparently over scrolling sidebar rows such as *Attachments* and *Temp Mail*, by docking the entire `sidebarFooter` inside a unified translucent/opaque surface with crisp top separation and clean Light/Dark + EN/ZH presentation.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `SidebarView` encloses the entire `sidebarFooter` (including `SidebarSyncActivityBar` and the engine-status row) in a unified backdrop (`.ultraThinMaterial`, or solid `palette.canvasSidebar` when `accessibilityReduceTransparency` is enabled) with a crisp 1pt top hairline divider (`palette.borderSubtle`) and clean clipping so scrolling rows never bleed behind the offline-queue or sync-status banners.
- [ ] `SidebarView` scroll content has clean bottom breathing room above the docked footer, and `SyncProgressViews` (`SidebarSyncActivityBar`) integrates with the docked footer without duplicate dividers, awkward gaps, or text truncation in EN or ZH.
- [ ] Unit tests in `SidebarFooterLayoutTests.swift` verify offline-queue / sync-activity footer presentation and EN/ZH localization parity without truncation regressions.
- [ ] Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) visual verification passes across Light/Dark and EN/ZH in `--demo` mode with `visual_craft >= 3.2/4` and no overlap between the sidebar footer banner and *Attachments* / *Temp Mail* rows.
- [ ] `swift test --package-path apple` passes with zero regressions.
