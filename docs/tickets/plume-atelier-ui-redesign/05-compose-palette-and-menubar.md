# 05: Compose Studio, Command Palette & Menu Bar Harmonization

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Bring the three high-frequency companion surfaces—Compose Window, Command Palette (`⌘K`), and Menu Bar Popover—into complete visual and tactile harmony with Plume Atelier: a distraction-free writing studio with tokenized recipient chips and a frosted floating footer bar, a Raycast-grade 0ms glass Command Palette with keycap shortcuts, and a jewel-box Menu Bar quick-triage popover.

**Blocked by:** 01: Plume Atelier Design System Tokens, Shared Primitives & Visual Preview Seam

**Status:** done

## Acceptance Criteria

- [x] The Compose window renders on an elevated reading/writing canvas with quiet hairline header dividers, clean field label alignment, tokenized recipient pill chips for committed addresses (supporting comma/Enter commit, individual chip removal, and backspace editing), and comfortable body typography/margins.
- [x] The Compose footer renders as a refined translucent floating bar housing Send, Schedule, Follow-up, and Translate controls, while preserving all Compose Translation privacy badges (`On-Device Offline`, `Local AI`, `Cloud · host`), cloud confirmation guard, preview card styling, and one-click Undo restoration.
- [x] The Command Palette (`⌘K`) opens and closes with strictly 0ms animation, rendered in deep frosted glass with a 1px specular inner border, crisp active row pill, monospaced keycap badges (`⌘N`, `⇧⌘N`, etc.), and lag-free keyboard navigation.
- [x] The Menu Bar popover adopts Plume Atelier card elevation, typography, hover rows, and tactile OTP copy-checkmark morphing across Light and Dark modes.
- [x] All three surfaces fit comfortably on 13-inch displays (`1280×800`) with zero control clipping or overflow.
- [x] Clean 0-warning build and Light/Dark visual verification (`--open-compose` and `--open-palette`) via `decision-gate` (`ui-qa`) passes (0 `REJECT`s; `palette-dark` PASS 3.27, `compose-light` PASS 3.37; `palette-light` 2.93 / `compose-dark` 3.34 warn-only `UNCERTAIN` on Pass 3 after passing on Pass 2).
