# Spec: Plume Atelier — Next-Generation High-Craft macOS UI Redesign

## Problem Statement

Plume Mail already has a fast, privacy-first local Rust IMAP/SMTP/AI engine and rich macOS features (unified inbox, OTP auto-extraction, instant offline/AI translation, concurrent multi-account sync, temporary aliases, undo/scheduled send, command palette, and menu bar popover). However, its current visual presentation feels like a collection of functional, stock SwiftUI views rather than a cohesive, flagship macOS email client:

1. **Fragmented visual language**: Styling is scattered across individual views with ad-hoc opacities, hardcoded corner radii, raw 1px dividers, and stock `.bordered` controls instead of a unified design token system.
2. **Flat depth hierarchy**: Light mode lacks tactile separation between navigation chrome, message scanning list, and the reading surface; dark mode collapses into flat charcoal planes without multi-tier physical elevation or specular edge definition.
3. **Noisy reading chrome**: In the message detail header, the subject competes directly with a dense horizontal strip of nine bordered icon buttons, while OTP cards, translation bars, and AI panels appear as flat tinted strips rather than crafted material surfaces.
4. **Sluggish scanning & missing hover ergonomics in the message list**: The top search/filter bar consumes excessive vertical space, rows lack date-group rhythm and hover quick-action rails (forcing right-click or opening an email just to archive/star/delete), and selection/unread contrast feels generic.
5. **Inconsistent secondary surfaces**: The Compose window, Command Palette, Menu Bar popover, Settings, and Add Account Wizard each drift slightly in spacing, typography scale, focus rings, and press/motion feel—especially on compact 13-inch MacBook displays.

For a daily-driver macOS desktop email client where users spend hours triaging and reading ("颜值即正义"), visual craft, typographic calm, and physical responsiveness are not decoration—they are the product.

## Solution

Introduce **Plume Atelier**—a cohesive, bespoke macOS native design language built specifically for Plume Mail that fuses **macOS Liquid Glass translucency**, **Linear-grade typographic rigor**, **Things 3 tactile warmth and restraint**, and **Mimestream-class native fluidity**.

The redesign establishes a single centralized **Design System & Token Layer** (color palettes, 3-tier light/dark elevation surfaces, optical typography scale, spacing/radius grid, glass/material recipes, and a disciplined motion & press-feedback contract) and systematically upgrades every user-facing surface across the macOS app:

- **Three-column atmospheric hierarchy**: Translucent vibrant sidebar → calm recessed message list with date grouping and hover quick-triage actions → distraction-free elevated editorial reading canvas with floating translucent controls and refined HTML/plain-text presentation.
- **Tactile micro-interactions with zero latency**: Instant press feedback (`scale(0.97)` on pointer-down), zero animation on high-frequency keyboard shortcuts (`⌘K`, `j`/`k`/arrow navigation), critically damped springs for structural reveals, and full accessibility adaptation (Reduce Motion, Reduce Transparency, Increased Contrast).
- **Unified craft across every window**: Cohesive upgrades to the Reading Pane (header, OTP card, translation bar, AI drawer, attachments, empty state), Message List (unified compact search+filter header, date sections, hover action rail, refined badges), Sidebar (luminous active pills, balanced account rows, sleek bottom status/sync capsule), Compose Window (clean writing canvas + recipient tokens + floating glass footer), Command Palette (Raycast-grade glass overlay + keycap hints), Menu Bar Popover (jewel-box quick-triage card), and Settings / Onboarding Wizard (crisp grouped cards sized cleanly for 13-inch screens).

## User Stories

### Design System, Surfaces & Appearance
1. As a macOS Plume Mail user, I want a refined Light Mode ("Warm Alabaster & Ink") with subtle warmth and distinct paper-like reading elevation, so that reading long emails feels calm and effortless rather than clinical or washed out.
2. As a macOS Plume Mail user, I want a deeply layered Dark Mode ("Obsidian Studio") with 3 distinct surface tiers and subtle 1px top-edge specular highlights, so that panes, cards, and popovers feel physically elevated instead of flat black/gray slabs.
3. As a user switching between Light, Dark, and System appearance, I want every custom surface, badge, border, shadow, and HTML email canvas to adapt seamlessly without jarring contrast failures or leftover white boxes.
4. As a user with macOS Reduce Motion, Reduce Transparency, or Increase Contrast enabled, I want Plume Mail to automatically substitute cross-fades for slides/springs, solidify frosted materials, and sharpen surface borders, so that the interface remains comfortable and accessible.
5. As a user on a 13-inch MacBook display, I want every window (main split view, compose, settings, add-account wizard) to fit comfortably with zero clipping, cramped toolbars, or unexpected horizontal overflow.
6. As a bilingual user (Chinese / English), I want CJK and Latin typography to use harmonious optical sizing, line-height, and tabular numerals across every list, badge, and header, so that mixed Chinese-English emails look editorial and crisp.

### Main Window & Navigation Sidebar
7. As a user glancing at the sidebar, I want translucent native vibrancy behind the navigation rail and a softly glowing, high-craft active selection pill, so that my current location is unmistakable without dull system gray/blue washout.
8. As a user managing multiple smart views and accounts, I want collapsible sidebar sections with clean left-aligned chevrons, hover affordance, and zero AppKit hover-triangle overlap, so that I can collapse or expand any section by clicking its header row.
9. As a user scanning unread counts, I want muted, right-aligned tabular count badges that recede visually when calm and stand out subtly for high-priority views (Unified Inbox, Needs Reply, Verification Codes), so that numbers inform without screaming.
10. As a user syncing all accounts from the sidebar, I want a restrained sync-all button (`↻`) beside the Accounts header that smoothly spins in the signature accent color during concurrent sync, paired with per-account spinning indicators and a frosted bottom progress capsule.
11. As a user checking connection status at the bottom of the sidebar, I want a minimal, high-craft footer showing a subtle live status dot (local engine / remote node / offline) alongside refined appearance-toggle and settings icon buttons with tactile hover pills.
12. As a user looking at the top window chrome, I want a serene, minimal toolbar with only the high-value global triggers (Command Palette `⌘K` and Compose `⌘N`) and no redundant chrome or white titlebar seams.

### Message List & High-Velocity Triage
13. As a user opening my inbox, I want a compact, unified search-and-filter header bar that takes minimal vertical space while giving one-click access to Unread filter, local/remote search toggle (when searching), and Empty Trash (in Trash), so that more emails fit above the fold.
14. As a user scanning dozens of messages, I want subtle sticky/inline date-group separators (Today, Yesterday, This Week, Earlier) in the message list, so that temporal rhythm is immediately scannable without reading every timestamp.
15. As a user triaging emails with a trackpad or mouse, I want a frosted hover quick-action rail (Archive, Delete, Star, Mark Read/Unread) to appear cleanly over the top-right corner of the hovered message row, so that I can clear mail in one click without right-clicking or opening it.
16. As a user viewing a multi-account unified inbox, I want a refined sender monogram avatar (or subtle color-coded account edge bar) paired with bold unread sender typography and muted snippet copy, so that unread mail and account origin register in under half a second.
17. As a user who prefers either high information density or airy breathing room, I want a List Density preference (Comfortable / Compact) in General Settings, so that I can tailor row spacing and snippet lines to my workflow.
18. As a user receiving OTP verification codes, I want the inline OTP pill in the message row to look crisp and jewel-like with instant press feedback and a brief copied-checkmark morph on click, so that copying a code feels effortless and unmistakable.
19. As a user selecting multiple emails (`⌘`-click / `⇧`-click), I want a clean multi-selection highlight and a floating bottom bulk-action bar (Mark Read, Star, Archive, Delete, Clear Selection), so that batch triage feels modern and obvious instead of hidden inside context menus.
20. As a user viewing an empty folder or zero search matches, I want a serene, bespoke empty state with tasteful iconography and contextual hints instead of a bare stock placeholder.

### Reading Pane & Editorial Experience
21. As a user reading an email, I want the subject line to have full horizontal breathing room with editorial display typography (tight tracking, balanced leading) decoupled from the action buttons, so that long subjects never collide with toolbar chrome.
22. As a user acting on the currently open email, I want a refined, borderless action bar above the message (Reply, Reply All, Forward | Snooze, Star, Archive, Delete | Translate, AI) with subtle hover pills, press-scale feedback, and clear active tints—replacing the noisy row of nine gray bordered boxes.
23. As a user inspecting sender details, I want a clean sender header card with a refined gradient monogram avatar (with subtle inner border), crisp sender name/address hierarchy, collapsible recipient summary, and tabular timestamp.
24. As a user viewing an email with a detected verification code, I want a frosted, high-contrast OTP highlight card with large monospaced spaced digits and a tactile one-click Copy button that morphs to a green checkmark on copy.
25. As a user translating an email, I want the translation bar to render as an elevated translucent control strip with the `Translated | Bilingual | Original` segmented control, compact language/engine pickers, and a clean translated-subject banner that visually pairs with the body without harsh solid color blocks.
26. As a user reading HTML emails in Dark Mode, I want the embedded web view to provide generous horizontal margins, crisp typography defaults, refined blockquote/code styling, and an optional "Light Paper / Adaptive" frame treatment when remote or complex HTML layouts have hardcoded light colors, so that newsletters remain readable and visually pleasing.
27. As a user opening the AI Assistant panel, I want it to slide/materialize smoothly as an elevated translucent inspector card (or clean collapsible card with specular border, crisp section rhythm for Summary / Todos / Smart Replies) that never feels bolted onto the email body.
28. As a user inspecting email attachments, I want clean file-type cards showing icon, filename, formatted size, and instant Quick Look / Download triggers with inline download progress.
29. As a user with no message selected, I want an inviting, quiet Plume Atelier empty reading canvas displaying a subtle emblem and 3 scannable keyboard shortcuts (`⌘K`, `⌘N`, `⇧⌘N`).

### Compose Window, Command Palette, Menu Bar & Settings
30. As a user writing an email, I want the Compose window to feel like a calm, distraction-free writing studio with quiet hairline field dividers, clean recipient pill tokens for completed email addresses, comfortable body measure/line spacing, and a frosted floating footer toolbar housing Send, Schedule, Follow-up, and Translate.
31. As a user using the Compose Translation preview, I want the preview drawer to present as a crisp elevated glass card with a clear privacy badge (`On-Device Offline` / `Local AI` / `Cloud · host`), readable diff/preview typography, and tactile Apply / Undo controls.
32. As a user invoking the Command Palette (`⌘K`), I want it to open and close instantaneously (0ms animation) with Raycast-grade deep frosted glass, a crisp 1px inner light rim, high-contrast active row pill, monospaced keycap badges (`⌘N`, `⇧⌘N`), and zero visual lag while filtering.
33. As a user clicking the macOS Menu Bar icon, I want a jewel-box popover with elevated frosted OTP cards, crisp unread email rows with hover states, and clean footer actions (Sync All, Open Plume, New Message).
34. As a user configuring Preferences or adding a new email account, I want Settings tabs and the Add Account Wizard to share the exact same Plume Atelier tokens (card radius, spacing rhythm, segmented controls, accent tint, provider icon badges) and fit comfortably inside a compact macOS window.

### Motion & Interaction Craft
35. As a keyboard-first user navigating emails with arrow keys or `j`/`k`, I want list selection and reading-pane switching to respond immediately with zero sluggish transition delay.
36. As a user clicking buttons, pills, or segmented controls, I want immediate pointer-down tactile feedback (`scale(0.97)` on press) and smooth hover transitions (`140ms ease-out`), so that every control feels physically alive.
37. As a user triggering overlays, banners, undo-send toasts, or sync progress bars, I want them to enter and exit symmetrically along the same spatial path using critically damped springs (`dampingFraction: 1.0`, under 300ms) with subtle scale (`0.96 -> 1.0`) rather than popping in from nothing or bouncing cartoonishly.

## Implementation Decisions

### 1. Centralized Design System & Token Layer ("Plume Atelier")
Replace the minimal theme utility with a structured, semantic design-token layer inside the macOS app UI module so no view hardcodes arbitrary opacities, radii, or animations:

- **Color & Surface Elevation Tokens (`PlumePalette`)**:
  - Three semantic surface tiers adapting automatically to Light ("Warm Alabaster & Ink") and Dark ("Obsidian Studio"), plus `colorSchemeContrast == .increased` and `accessibilityReduceTransparency`:
    - `canvasSidebar`: Translucent vibrancy base (or solid fallback when Reduce Transparency is on).
    - `canvasList`: Recessed neutral surface (warm off-white in Light, deep obsidian in Dark).
    - `canvasDetail`: Elevated reading canvas (pure crisp paper in Light, elevated slate in Dark).
    - `surfaceCard` / `surfaceFloating`: Elevated card and floating bar fills with `borderSubtle` and `borderSpecular` (1px inner rim highlight on dark glass/cards).
    - `accentPrimary`: Signature Plume Cobalt-Indigo tint replacing raw default blue across selection pills, primary buttons, active indicators, and progress tracks.
    - Semantic tones (`accentOtp`, `accentStar`, `accentAi`, `accentSuccess`, `accentWarning`, `accentDanger`) tuned for balanced perceptual luminance in both Light and Dark modes.
- **Typography Scale (`PlumeTypography`)**:
  - Built on native SF Pro / PingFang SC optical sizing with explicit tracking and line-height pairings:
    - `detailSubject`: Semibold display scale (`20–21pt`) with tight negative tracking (`-0.015em`).
    - `rowSender` / `rowSubject` / `rowSnippet`: Clear 3-step contrast & weight hierarchy (`semibold primary` → `medium/regular primary` → `regular secondary`) with tabular digits (`.monospacedDigit()`) for all timestamps and counters.
    - `sectionHeader`: `11pt semibold`, slightly positive tracking (`+0.02em`), secondary ink.
    - `otpCode` / `keycap`: Monospaced semibold with airy tracking for instant legibility.
- **Spacing, Radii & Shadows (`PlumeMetrics`)**:
  - Strict 4pt spacing grid (`4 / 8 / 12 / 16 / 20 / 24`).
  - Continuous-curvature corner radii (`radiusSm: 6`, `radiusMd: 10`, `radiusLg: 14`, `radiusPill: 999`).
  - Calibrated two-tier ambient/contact shadows (subtle in Light, deeper + paired with specular border in Dark).
- **Motion & Interaction Primitives (`PlumeMotion` + Reusable Styles)**:
  - `PlumeMotion.snappy` (`spring(response: 0.22, dampingFraction: 1.0)`) for micro-reveals and hover rails.
  - `PlumeMotion.standard` (`spring(response: 0.30, dampingFraction: 1.0)`) for drawers, banners, and panels.
  - `PlumeMotion.hover` (`easeOut(duration: 0.14)`) for hover fill/tint changes.
  - Zero animation enforced on keyboard-driven selection changes and `⌘K` Command Palette show/hide.
  - Reusable `PlumePressButtonStyle` (pointer-down `scale(0.97)`), `PlumeIconButton` (borderless hover pill with active tint), `PlumeGlassCard`, `PlumeKeycapBadge`, and `PlumeDateDivider`.

### 2. Core Component & Layout Architecture Decisions
- **Three-Column Shell (`MainSplitView`)**:
  - Preserve `NavigationSplitView` with `.windowToolbarStyle(.unified)` and balanced column widths tuned to look spacious on large monitors and never clip on 13-inch MacBooks (`1280×800`).
  - Keep top-right window toolbar minimal (`Command Palette` + `Compose` only); global Sync All lives cleanly in the Sidebar Accounts header (`↻`) + `⇧⌘N` + Menu Bar.
  - Surface transient Undo-Send and Action Error banners as refined floating glass toasts anchored at the bottom-center of the reading pane with symmetric slide-up/down transitions (cross-fade under Reduce Motion).
- **Sidebar (`SidebarView` + `SyncProgressViews`)**:
  - Retain our custom non-`Section` collapsible header rows (left rotating chevron, wide clickable target, zero `NSOutlineView` disclosure bugs).
  - Upgrade selected row state to a crisp rounded pill with subtle tinted accent background and high-contrast label/icon hierarchy.
  - Refine account monogram avatars (soft tinted squircle with 1px inner border) and bottom engine status / sync progress capsule.
- **Message List (`MessageListView`)**:
  - Collapse the current 2-row search+filter header into a sleeker unified control cluster (search capsule with inline clear/loading indicator + compact filter pills on a tighter vertical footprint).
  - Group messages by calendar recency (`Today`, `Yesterday`, `This Week`, `Earlier`) using pure view-layer grouping derived from the existing sorted message array (zero backend/RPC changes required).
  - Add an overlay hover quick-action pill rail on each row (`Archive / Restore`, `Delete`, `Star`, `Toggle Read`) that fades in cleanly over the timestamp corner on pointer hover without shifting row layout, plus a floating bottom bulk-action bar when `selectedMessageIds.count > 1`.
  - Add a user preference `listDensity` (`comfortable` default, `compact` optional) stored in `UserDefaults` and exposed in General Settings.
- **Reading Pane (`MessageDetailView` + `EmailWebView`)**:
  - Separate the Reading Action Bar from the Subject Line: place a sleek, borderless translucent action strip at the top of the detail pane (grouped cleanly into Reply cluster | Triage cluster | Intelligence cluster with subtle separators), giving the editorial subject headline full width directly below it.
  - Upgrade the OTP Highlight Card, Translation Control Bar, Translated Subject Strip, Attachment Strip, and AI Assistant Panel to use `PlumeGlassCard` styling with consistent padding, subtle semantic left-accent or tinted tinting, and crisp typography.
  - Enhance `EmailWebView` CSS with refined reading measure/padding, cleaner blockquote/code styling, smooth dark-mode contrast safeguards, and an optional quick "Original Light Paper" toggle pill when viewing complex dark-mode HTML newsletters with hardcoded colors.
  - Replace the stock empty-selection placeholder with a bespoke Plume Atelier emblem + 3 keyboard shortcut keycap hints.
- **Compose, Command Palette, Menu Bar & Settings**:
  - **Compose Window**: Upgrade header fields with cleaner alignment, tokenized recipient chips for committed addresses (while preserving raw typing/comma entry and full backspace editing), comfortable body padding/typography, and a frosted floating footer bar; preserve all Compose Translation privacy badges and undo flows verbatim.
  - **Command Palette**: Apply `PlumeGlassCard` (`ultraThickMaterial` + 1px specular border), crisp active row pill, monospaced `PlumeKeycapBadge` shortcuts, and strictly 0ms open/close.
  - **Menu Bar Popover**: Align typography, OTP card elevation, hover rows, and copied-state morph with the main app tokens.
  - **Settings & Onboarding Wizard**: Apply shared token spacing, card elevation, and compact 13-inch height discipline without altering any backend settings contracts.

### 3. Backend & Persistence Compatibility
- Zero breaking changes to Rust daemon RPC methods, SQLite schema, or existing `UserDefaults` keys.
- Only one lightweight client-side UI preference added (`plume.listDensity`, defaulting to `"comfortable"`), plus optional launch-flag overrides for deterministic visual testing.

### 4. Visual Verification Seam Extension (Minimal & High-Leverage)
Extend the existing `PlumeLaunchOptions` / demo launch harness (the single highest testing seam in the app) with minimal in-memory preview flags that never touch real `UserDefaults`:
- `--open-palette` (opens Command Palette on launch in demo mode)
- `--open-translation` (opens Translation Bar on the selected demo message)
- `--open-ai` (opens AI panel on the selected demo message)
- `--density comfortable|compact` (previews list density in-memory)

This keeps all visual verification on **one single seam** (direct isolated `PlumeApp` launch + `peekaboo` background capture + `decision-gate`).

## Testing Decisions

### Guiding Principle
Verify **external visual and behavioral outcomes**, not SwiftUI internal view hierarchies:
- Does every key surface look elevated, balanced, legible, and free of overlap/clipping in both Light and Dark modes, in both Chinese and English, and at compact 13-inch window dimensions?
- Do all existing user flows (selection, multi-select, hover quick-actions, concurrent Sync All, collapsible sidebar sections, translation mode switching, compose translation, AI panel, settings) remain 100% functional with zero regressions?

### Verification Seams & Matrix
1. **Primary Seam — Zero-Hijack Background Visual Verification + `decision-gate` Hill-Climb**:
   - Launch isolated `PlumeApp` with temp `PLUME_HOME` and `--demo` across a deterministic capture matrix:
     - Main 3-column window: Light ZH, Dark ZH, Light EN, Dark EN (including Reading Pane with Translation Bar & AI Panel, and List with Date Groups & Syncing state)
     - Compact 13-inch viewport check (`1280×800`) for Main Window, Compose Window (`--open-compose`), and Settings (`--open-settings general|accounts|ai`)
     - Command Palette (`--open-palette`) in Light and Dark
   - Score every screenshot with `decision-gate` (`--preset ui-qa` **plus** a dedicated Plume Atelier visual craft rubric checking 3-tier surface depth, typography hierarchy, button/chrome restraint, dark-mode specular definition, and zero overlap/clipping), targeting **`PASS` (`exit_code: 0`) and `visual_craft >= 3.7/4.0`**.
   - Any `REJECT` or sub-threshold dimension triggers targeted refinement and re-scoring (capped at 3 ratchet passes per surface).
2. **Behavioral & Unit Seam — `PlumeAppTests` & Compilation Gate**:
   - Follow existing prior art in `PlumeAppTests` (localization EN/ZH key parity, launch option parsing, pure helper tests):
     - Add unit tests for any new pure helpers (date-group bucketing logic, list density option parsing, new `PlumeLaunchOptions` preview flags, and 100% EN/ZH localization key parity for all newly added UI strings).
   - Routine dev loop verifies clean 0-warning build (`bash scripts/build-macos-app.sh --install`); final milestone gate runs `swift test --package-path apple` and `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`.
3. **Interactive Motion & Accessibility Audit**:
   - Verify via background `peekaboo` clicks that hover quick-actions, multi-select bulk bar, collapsible sidebar headers, and translation/AI toggles operate cleanly without Swift `@Observable` exclusivity errors.
   - Audit all new/modified animation code against the animation craft bar (reduced-motion fallbacks, 0ms keyboard actions, critically damped springs, GPU-friendly properties only).

## Out of Scope

- Changing Rust backend mail protocols, IMAP/SMTP/JMAP/Graph sync logic, database schema, or daemon RPC contracts.
- Rewriting `EmailWebView` away from sandboxed `WKWebView` or enabling JavaScript inside untrusted email HTML.
- Building a custom theme editor / arbitrary user color-picker plugin system (Plume Atelier ships one iconic, meticulously tuned Light + Dark design system rather than half-baked custom skins).
- Adding new non-UI mail features (e.g., calendar, contacts, S/MIME, PGP, rule builders) unrelated to UI craft and triage ergonomics.
- iOS / iPadOS port (this spec targets macOS 15+ native desktop experience).

## Further Notes

- **Recommended Execution Sequence**: Break this spec into vertical, independently verifiable tracer-bullet tickets via `/to-tickets` so each layer builds cleanly on the last without massive risky diffs:
  1. **Ticket 01 — Plume Atelier Design System & Reusable Primitives** (tokens, surface tiers, typography, motion, press/icon button styles, glass cards, launch preview flags).
  2. **Ticket 02 — Main Shell & Sidebar Craft Upgrade** (translucent depth, luminous selection pills, refined account rows, footer capsule, floating toasts).
  3. **Ticket 03 — Message List & High-Velocity Triage Upgrade** (compact search/filter bar, date-group headers, hover quick-action rail, multi-select bulk bar, list density preference).
  4. **Ticket 04 — Reading Pane & Editorial Canvas Upgrade** (borderless action bar decoupled from editorial subject, glass OTP/translation/AI cards, refined `EmailWebView` styling & dark-mode paper toggle, bespoke empty state).
  5. **Ticket 05 — Compose Studio, Command Palette, Menu Bar & Settings Harmonization** (tokenized compose recipients, writing studio polish, Raycast-grade 0ms `⌘K` palette, jewel-box menu bar popover, 13-inch Settings/Wizard alignment).
  6. **Ticket 06 — Full Light/Dark/EN/ZH/13-Inch Visual Ratchet & Animation Audit** (full matrix capture, `decision-gate` aesthetic gate, `review-animations` audit, full release test suite).
- **Aesthetic North Star**: Calm confidence over visual noise. Every pixel of chrome should recede when reading and respond instantly when acting—combining the physical polish of Apple's native macOS craft with the crisp editorial precision of Linear and Things 3.
