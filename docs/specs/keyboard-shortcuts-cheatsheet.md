## Problem Statement

Plume Mail offers extensive keyboard-first shortcuts across navigation, Split Inbox tabs, triage actions, reader zoom, printing, AI tools, and global OTP auto-paste, yet users have no unified visual reference inside the app to discover or recall them.

## Solution

Add an Atelier frosted-glass **Keyboard Shortcuts Cheat Sheet** (`ShortcutsCheatSheetView`) triggered instantly (`0ms` keyboard feel matching `CommandPaletteView`) by pressing `?` when not editing text, via `Go → Keyboard Shortcuts (⇧⌘/)`, or from the Command Palette. It dynamically reflects the user's configured custom OTP auto-paste hotkey.

## User Stories

1. As a keyboard-first user, I want to press `?` in the main window to pop open a clean two-column cheat sheet of all active shortcuts, and press `?` or `Esc` to dismiss it immediately.
2. As a user typing in the search box, quick reply bar, or compose window, I want pressing `?` to type a literal question mark without triggering the cheat sheet.
3. As a user who customized my global OTP auto-paste shortcut in Settings, I want the cheat sheet to display my live configured hotkey rather than a hardcoded default.
4. As a user running automated visual QA, I want `--open-shortcuts` launch flag support so the overlay can be verified cleanly in Light and Dark modes without modifying user preferences.

## Implementation Decisions

- **Pure Data Descriptor (`PlumeModels/ShortcutsCatalog.swift`)**: Structured groups (`Navigation`, `Message Actions`, `Reading & Export`, `AI & Productivity`) with localized titles and exact keycap sequences matching `PlumeApp.swift` and `MainSplitView.swift`, accepting `otpShortcutDisplay: String` dynamically.
- **UI Overlay (`ShortcutsCheatSheetView.swift`)**: Hosted in `MainSplitView` alongside `CommandPaletteView` (`store.showShortcutsSheet`, strictly mutually exclusive with `showCommandPalette`, `0ms` open/close, Esc or backdrop tap to close, two-column `PlumeGlassCard` grid using `PlumeKeycapBadge`).
- **Triggers**: `?` key in `MainSplitView`'s local key monitor (respecting text-input & modal guards), `Go` menu entry (`⇧⌘/`), Command Palette item, and `--open-shortcuts` / `PLUME_OPEN_SHORTCUTS` launch flag.

## Testing Decisions

- **Swift**: Unit tests verifying catalog completeness (all groups non-empty, dynamic OTP shortcut substitution, `--open-shortcuts` launch flag parsing) + localization parity and Zero-Hijack visual QA in Light & Dark modes.

## Out of Scope

- Custom rebinding of non-OTP in-app keyboard shortcuts.
