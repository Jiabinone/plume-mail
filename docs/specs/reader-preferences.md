## Problem Statement

Plume Mail lets users toggle list density (`comfortable` / `compact`), yet long emails still lack ergonomic reading controls: users cannot adjust body text zoom for readability on high-DPI displays, widen the reading column for wide newsletters/tables, or prevent accidental "mark as read" mutations while rapidly arrowing through the inbox.

## Solution

Add persistent **Reader Preferences** in `Settings → General` backed by `UserDefaults` (with in-memory launch flag overrides for clean automated testing):
1. **Reader Zoom** (`85%`–`140%`, `10%` step, `⌘+` / `⌘-` / `⌘0` shortcuts) applied smoothly to both HTML `EmailWebView` (`pageZoom`) and plain-text message bodies.
2. **Reading Width** (`Standard` 780pt comfortable prose measure vs `Wide` full-canvas width for tables and dashboards).
3. **Mark-as-Read Delay** (`Immediate`, `1.5s`, `3s`, or `Manual only`), cancelling any pending auto-read timer when the user quickly moves to another email so fleeting previews stay unread.

## User Stories

1. As a user with a large monitor or smaller eyes, I want to scale message reading zoom between 85% and 140% via Settings or `⌘+` / `⌘-` / `⌘0`, so that both HTML and plain-text emails stay effortless to read.
2. As a user reading wide data tables or engineering digests, I want to toggle Reading Width between **Standard** and **Wide**, so that content isn't artificially cramped.
3. As a user skimming an inbox with arrow keys or `j`/`k`, I want to set **Mark as Read Delay** to 1.5s, 3s, or Manual, so that glancing at a message doesn't prematurely clear its unread badge.
4. As a user, I want my reader preferences to persist across launches in `UserDefaults`, while demo/automated screenshots can override them cleanly via launch flags without polluting saved preferences.
5. As a user viewing a single message, I want changing zoom or width to take effect instantaneously without reloading the email from the daemon.

## Implementation Decisions

- **Pure Models (`PlumeModels/ReaderPreferences.swift`)**:
  - `ReaderZoom`: static bounds (`min = 0.85`, `max = 1.40`, `default = 1.0`, `step = 0.10`), `clamp(_:)`, `stepUp(_:)`, `stepDown(_:)`, `percentageLabel(_:)`, `parseStrict(code:)`.
  - `ReaderWidthMode`: enum `standard` / `wide` (`maxWidth: CGFloat?` -> `780` vs `nil`), `parseStrict(code:)`, localized title key prefix `reader.width.<rawValue>`.
  - `MarkAsReadDelay`: enum `immediate` (`0.0s`), `short` (`1.5s`), `medium` (`3.0s`), `manual` (`nil`), `parseStrict(code:)`, localized title key prefix `reader.mark_read.<rawValue>`.
- **AppStore & Launch Flags**:
  - Persist `readerZoom`, `readerWidthMode`, and `markAsReadDelay` in `UserDefaults` (`plume.readerZoom`, `plume.readerWidthMode`, `plume.markAsReadDelay`), respecting optional launch overrides (`--reader-zoom`, `--reader-width`, `--mark-read-delay`).
  - Maintain a cancellable `pendingMarkReadTask: Task<Void, Never>?` in `AppStore`: cancel whenever selection changes or user manually toggles read status; when `delaySeconds == nil` (manual), skip auto-marking completely; when `0`, mark immediately as before; when `> 0`, sleep for `delaySeconds` and re-check that the same message is still selected and still unread before invoking `sendReadFlagInBackground`.
- **Views & Shortcuts**:
  - `EmailWebView`: accept `zoomLevel: Double = 1.0` and apply `webView.pageZoom = zoomLevel` (no HTML reload required).
  - `MessageDetailView`: apply `readerZoom` and `readerWidthMode` to plain-text body and pass `zoomLevel` to `EmailWebView` (also apply maxWidth nicely around plain-text body centered/leading cleanly).
  - `SettingsView` (`GeneralSettingsTab`): add a **Reading** section card with Reader Zoom stepper + percentage + Reset button, Reading Width segmented picker, and Mark as Read Delay picker.
  - `PlumeApp.swift`: add `⌘+` (Zoom In), `⌘-` (Zoom Out), `⌘0` (Reset Zoom) in the View/Mail menu commands.
  - `CommandPaletteView.swift`: add Zoom In / Zoom Out / Reset Zoom / Toggle Reading Width commands.

## Testing Decisions

- **Swift model seam**: Unit tests in `ReaderPreferencesTests` covering zoom clamping/stepping/formatting, `ReaderWidthMode` & `MarkAsReadDelay` parsing/durations/fallbacks, and strict launch-flag parsing.
- **Visual QA seam**: Zero-Hijack screenshot verification capturing `Settings → General` displaying the new Reading Preferences card alongside existing controls in light and dark modes.

## Out of Scope

- Per-sender custom font zoom overrides.
- Custom font family selector (Plume Mail uses the curated system/Atelier typography stack).

## Further Notes

- Pure client-side implementation with zero Rust daemon or schema changes.
