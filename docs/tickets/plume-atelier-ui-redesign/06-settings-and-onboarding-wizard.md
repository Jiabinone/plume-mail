# 06: Settings & Add Account Wizard Harmonization

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Align the Preferences window (General, Accounts, Connection, Privacy, AI) and the Add Account Onboarding Wizard to the Plume Atelier token system, add the List Density (`Comfortable` / `Compact`) control to General Settings, and ensure every settings tab and wizard step maintains balanced inset card rhythm and clean fit on 13-inch MacBook screens.

**Blocked by:** 01: Plume Atelier Design System Tokens, Shared Primitives & Visual Preview Seam

**Status:** done

## Acceptance Criteria

- [x] General Settings exposes a clean `List Density` selector (`Comfortable` / `Compact`) backed by persisted user preference and immediately reflected in the message list.
- [x] All five Settings tabs (`General`, `Accounts`, `Connection`, `Privacy`, `AI`) use consistent Plume Atelier spacing, card surfaces, typography hierarchy, button press styles, and clean form alignment with zero label truncation or height overflow on 13-inch screens.
- [x] The Add Account Wizard uses Plume Atelier card elevation, crisp provider tiles/badges, clear step progress rhythm, and clean feedback states for connection testing and OAuth/App-Password onboarding without changing any backend authentication or IMAP/SMTP contracts.
- [x] All newly introduced or updated settings labels maintain 100% EN/ZH localization parity.
- [x] Clean 0-warning build and Light/Dark visual verification (`--open-settings general|accounts|ai`) via `decision-gate` (`ui-qa`) passes.
