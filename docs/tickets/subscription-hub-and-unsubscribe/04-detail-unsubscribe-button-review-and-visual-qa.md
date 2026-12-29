# 04: Reading Pane Quick Unsubscribe, Settings Badge, Review & Visual QA

**What to build:** Add a compact one-click **"Unsubscribe" / "退订"** button directly onto `MessageDetailView`'s triage banner for emails with unsubscribe metadata, display an **"Unsubscribed" / "已退订"** badge inside `SettingsView`'s Remembered Senders list, run an independent read-only code review + fix pass, and verify full Rust/Clippy/Swift release suites + Release build/install + Zero-Hijack `decision-gate` visual QA of the Subscription Hub and Reading Pane.

**Blocked by:** 03 (Swift Subscription Models, RPC Client & Subscription Hub View)

**Status:** ready-for-agent

- [ ] `MessageDetailView` displays a non-truncating **"退订" / "Unsubscribe"** button on `triageBanner` whenever `detail.summary.hasUnsubscribeAction` is true (or `已退订` badge if already unsubscribed), invoking `store.unsubscribeFromMessage(...)` with clear feedback toast.
- [ ] `SettingsView` displays an `已退订` / `Unsubscribed` pill badge in the Remembered Senders list when `pref.unsubscribedAtTs != nil` and clears it cleanly on Reset.
- [ ] Independent read-only review subagent audits the full Stage 2 diff with zero unresolved blockers.
- [ ] Full release gates pass (`cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`, `bash scripts/build-macos-app.sh --install`).
- [ ] Zero-Hijack background screenshots of `--view subscriptions` (dark, AI Digest triggered, light) pass `decision-gate --preset ui-qa` (`PASS`, `visual_craft >= 3.2/4`).
