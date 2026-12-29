# 01: Plume Atelier Design System Tokens, Shared Primitives & Visual Preview Seam

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Establish the centralized Plume Atelier design system so every macOS view shares one cohesive visual language—Warm Alabaster & Ink in Light Mode and 3-tier Obsidian Studio elevation in Dark Mode—along with shared optical typography, spacing/radius/shadow metrics, accessibility-aware materials and motion curves, reusable tactile UI primitives, the list density preference model, localized strings, and in-memory launch preview flags that enable deterministic visual verification of all surfaces without touching user preferences.

**Blocked by:** None (can start immediately)

**Status:** done

## Acceptance Criteria

- [x] A centralized design-token layer defines semantic Light and Dark surface tiers (translucent sidebar canvas, recessed message list surface, elevated reading canvas, elevated card/floating surface, subtle hairline borders, and 1px dark-mode specular inner rim), signature Plume Cobalt-Indigo accent, and balanced semantic status tones (OTP teal, star amber, AI indigo, success, warning, danger).
- [x] Tokens automatically adapt to `accessibilityReduceTransparency` (solidifying frosted backgrounds), `colorSchemeContrast == .increased` (sharper borders and higher foreground contrast), and `accessibilityReduceMotion` (cross-fade / static fallbacks).
- [x] Shared typography, 4pt spacing/radius/shadow metrics, and critically damped motion presets (`snappy`, `standard`, `hover`) are available across the macOS app module, with explicit 0ms no-animation discipline for keyboard-initiated actions.
- [x] Reusable UI primitives exist and compile cleanly: pointer-down tactile press button style (`scale(0.97)`), borderless hover-pill icon button with active tint, elevated glass card container, monospaced shortcut keycap badge, and calendar date-group section divider.
- [x] A `ListDensity` model (`comfortable` default, `compact` optional) and pure date-group bucketing helper (`Today`, `Yesterday`, `This Week`, `Earlier`) exist with full EN/ZH localization key parity.
- [x] The isolated launch harness supports in-memory preview overrides (`--open-palette`, `--open-translation`, `--open-ai`, `--density comfortable|compact`) without mutating persisted `UserDefaults`.
- [x] Unit tests cover `ListDensity`, date-group bucketing, new launch preview flag parsing, and 100% EN/ZH localization key parity; existing macOS views remain green with 0-warning build and install.
