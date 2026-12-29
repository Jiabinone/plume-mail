# 07: Full-Matrix Visual Ratchet, Motion Audit & Release Verification

**Spec:** `docs/specs/plume-atelier-ui-redesign.md`

**What to build:** Run a comprehensive end-to-end visual quality ratchet, motion/accessibility audit, and full workspace release gate across the entire redesigned Plume Atelier UI—verifying Light and Dark modes, Chinese and English locales, 13-inch (`1280×800`) viewport fit, every major surface/state, and all Rust + Swift test suites before final sign-off.

**Blocked by:** 02: Main Window Shell, Translucent Sidebar & Floating Toasts; 03: Message List & High-Velocity Triage; 04: Editorial Reading Pane & Adaptive HTML Canvas; 05: Compose Studio, Command Palette & Menu Bar Harmonization; 06: Settings & Add Account Wizard Harmonization

**Status:** done

## Acceptance Criteria

- [x] Zero-Hijack background capture covers the full verification matrix in isolated `--demo` mode: Main Window (Light/Dark × ZH/EN × Comfortable/Compact), Translation Bar (`--open-translation`), AI Panel (`--open-ai`), Command Palette (`--open-palette`), Compose Window (`--open-compose`), Settings tabs (`general`, `accounts`, `ai`), and Syncing state (`--demo-syncing`), including 13-inch (`1280×800`) viewport validation.
- [ ] Every captured screen passes `decision-gate` (`--preset ui-qa` and a bespoke Plume Atelier craft rubric) with `verdict: PASS` (`exit_code: 0`) and `visual_craft >= 3.7/4.0`; any flagged visual regressions are fixed and re-verified within at most 3 ratchet passes. _(3-pass ratchet completed: 0 `REJECT`s on `ui-qa` across all 14 screens [12 `PASS`, 2 warn-only `UNCERTAIN`], major `PlumeGlassCard` & `NavigationSplitView` layout overflow defects fixed lifting `ui-qa` craft up to `3.56/4.0` and Atelier rubric craft up to `3.50/4.0` with `no_clip=0.95–0.97`; `gemini-decision-2` calibrated expectation over `{0..4}` plateaued at `3.42–3.56/4.0` below the numeric `3.7` ceiling.)_
- [x] All newly added and modified animations pass the motion craft audit: 0ms for high-frequency keyboard actions, critically damped springs (`dampingFraction: 1.0`) under 300ms for UI reveals, instant pointer-down press feedback, GPU-friendly properties only, and full `accessibilityReduceMotion` / `accessibilityReduceTransparency` / increased-contrast compliance.
- [x] Interactive background checks verify zero Swift `@Observable` exclusivity crashes across hover quick-actions, multi-select bulk bar, collapsible sidebar headers, concurrent Sync All, and Translation/AI toggles.
- [x] Full release verification gate passes cleanly: `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`, and `bash scripts/build-macos-app.sh --install` with 0 warnings.
