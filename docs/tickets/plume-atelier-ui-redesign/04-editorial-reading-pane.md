# 04: Editorial Reading Pane & Adaptive HTML Canvas

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Upgrade the email reading pane into a calm, magazine-grade editorial canvas by separating the action bar from the subject headline, replacing the nine bordered stock buttons with a borderless grouped translucent action strip, elevating OTP, Translation, AI Assistant, and Attachment surfaces into cohesive frosted glass cards, refining HTML email typography with a dark-mode "Original Light Paper" toggle, and crafting an inviting empty reading state with keyboard shortcut hints.

**Blocked by:** 01: Plume Atelier Design System Tokens, Shared Primitives & Visual Preview Seam

**Status:** done

## Acceptance Criteria

- [x] The reading action bar sits in a dedicated top translucent strip decoupled from the subject headline, using borderless hover-pill icon buttons organized into three clear clusters (Reply/Reply All/Forward | Snooze/Star/Archive/Delete | Translate/AI) with tactile press feedback and distinct active tints.
- [x] The subject headline spans full horizontal width directly below the action bar using display-scale semibold typography with tight tracking and balanced line-height so long CJK/Latin subjects read cleanly without colliding with controls.
- [x] The sender header displays a refined gradient monogram avatar with subtle inner ring, clear sender name/address hierarchy, recipient summary, and tabular timestamp.
- [x] The OTP highlight card, Translation control bar (`Translated | Bilingual | Original` segmented picker + compact target/engine menus), Translated Subject strip, Attachment cards, and AI Assistant panel all use unified Plume Atelier frosted glass card styling with crisp contrast and specular borders in Dark Mode.
- [x] Clicking Copy on the OTP highlight card provides immediate tactile press and checkmark confirmation feedback.
- [x] The sandboxed HTML email canvas provides generous horizontal reading margins, refined blockquote/code/bilingual styling, and a subtle dark-mode toggle to view complex hardcoded-light newsletters on a crisp light-paper frame when desired, while keeping remote image blocking and JavaScript disabling 100% intact.
- [x] When no message is selected, the reading pane shows a quiet Plume Atelier emblem and 3 scannable keyboard shortcut keycap hints (`⌘K`, `⌘N`, `⇧⌘N`).
- [x] Clean 0-warning build and Light/Dark visual verification (including `--open-translation` and `--open-ai` preview states) via `decision-gate` (`ui-qa`) passes.
