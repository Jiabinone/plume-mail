# 04: Reading Pane Quick Unsubscribe, Settings Badge, Review & Visual QA

**What to build:** Add a compact one-click **"Unsubscribe" / "退订"** button directly onto `MessageDetailView`'s triage banner for emails with unsubscribe metadata, display an **"Unsubscribed" / "已退订"** badge inside `SettingsView`'s Remembered Senders list, run an independent read-only code review + fix pass, and verify full Rust/Clippy/Swift release suites + Release build/install + Zero-Hijack `decision-gate` visual QA of the Subscription Hub and Reading Pane.

**Blocked by:** 03 (Swift Subscription Models, RPC Client & Subscription Hub View)

**Status:** done

- [x] `MessageDetailView` displays a non-truncating **"退订" / "Unsubscribe"** button on `triageBanner` whenever `detail.summary.hasUnsubscribeAction` is true (or `已退订` badge if already unsubscribed), invoking `store.unsubscribeFromMessage(...)` with clear feedback toast.
- [x] `SettingsView` displays an `已退订` / `Unsubscribed` pill badge in the Remembered Senders list when `pref.unsubscribedAtTs != nil` and clears it cleanly on Reset.
- [x] Independent read-only review subagent audits the full Stage 2 diff with zero unresolved blockers.
- [x] Full release gates pass (`cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`, `bash scripts/build-macos-app.sh --install`).
- [x] Zero-Hijack background screenshots of `--view subscriptions` (dark, AI Digest triggered, light) pass `decision-gate --preset ui-qa` (`PASS`, `visual_craft >= 3.2/4`).

**Visual QA Scores (2026-12-30, `gemini-decision-2`, `ui-qa`):**
- `subscriptions_dark.png`: `PASS` (exit 0), `visual_craft: 3.432/4`, `broken_media: 0.007`, `layout_overlap_or_clip: 0.027`, `dev_jargon_leak: 0.003`, `contrast_readability_issue: 0.118`
- `subscriptions_digest_dark.png`: `PASS` (exit 0), `visual_craft: 3.242/4`, `broken_media: 0.009`, `layout_overlap_or_clip: 0.028`, `dev_jargon_leak: 0.005`, `contrast_readability_issue: 0.103`
- `subscriptions_light.png`: `PASS` (exit 0), `visual_craft: 3.483/4`, `broken_media: 0.007`, `layout_overlap_or_clip: 0.022`, `dev_jargon_leak: 0.004`, `contrast_readability_issue: 0.065`
