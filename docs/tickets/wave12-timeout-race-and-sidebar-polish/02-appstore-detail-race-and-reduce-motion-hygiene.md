# 02: AppStore Message-Detail Race Guard, Weak Timer Tasks & Complete Reduce-Motion Compliance

**What to build:** Eliminate stale message-detail / stale-error races during rapid keyboard navigation, ensure all state-driven animations in `AppStore` honor macOS Reduce Motion, and fix strong `self` capture in the sync-activity dismiss timer — with zero third-party Swift dependencies.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `AppStore` tracks a monotonic `loadMessageDetailGeneration` counter incremented on each `loadMessageDetail(id:allowRemote:)` call and verified after reading the message, after fetching thread messages, and inside the `catch` error path so stale completions or stale errors from an earlier selection never overwrite `selectedDetail`, `threadMessages`, `statusError`, or flash an error toast.
- [ ] All raw `withAnimation(...)` calls in `AppStore` are migrated to `PlumeMotion.perform(..., reduceMotion: shouldReduceMotion)` so macOS Reduce Motion is consistently respected across sync banners, error banners, message removals, and undo toasts.
- [ ] `scheduleSyncActivityDismiss(afterSeconds:)` captures `[weak self]` instead of strongly retaining `AppStore`, and transient timer tasks are cleanly cancelled when disconnected/reset.
- [ ] Unit tests in `AppStoreHygieneTests.swift` verify stale detail-load generation suppression (both success and error paths) and Reduce Motion compliance helpers.
- [ ] `swift test --package-path apple` passes with zero regressions.
