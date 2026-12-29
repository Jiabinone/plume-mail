# 05: End-to-End Integration, Visual Hill-Climb Gate & Release Build

**What to build:** Verify that per-sender reading preferences and end-to-end AI streaming work harmoniously together across every Reading Pane, Compose, and Settings workflow, complete animation and heterogeneous code audits, pass all Rust/Swift/Clippy and visual `ui-qa` gates, and build, sign, and install `/Applications/Plume Mail.app`.

**Blocked by:** 02: Per-Sender Translation & Light-Paper Memory UX + Settings Management, 04: macOS Live Streaming AI Summary & Streaming Draft Reply UX

**Status:** done

- [x] Combined workflow verification confirms a message with both a remembered sender preference (Light Paper / auto-translate) and live streaming AI summary/draft reply operates smoothly with zero state conflicts, focus glitches, or stale cache regressions.
- [x] Animation and interaction audit (`review-animations`) verifies 0ms keyboard responsiveness, critically damped transitions (<300ms), and full Reduce Motion compliance for streaming indicators and preference controls.
- [x] Heterogeneous model read-only code audit resolves all P1/P2 findings across Rust crates and Swift targets.
- [x] Release gate passes cleanly: `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple` (including EN/ZH parity & zero orphaned keys), and `bash scripts/build-macos-app.sh --install` with zero warnings.
- [x] Zero-Hijack visual capture + `decision-gate --preset ui-qa` achieves `PASS` (`exit_code: 0`) across Dark & Light Reading Pane streaming, Compose streaming, Sender Preference menu, and Settings management views, with all temp processes and `PLUME_HOME` directories cleaned up.
