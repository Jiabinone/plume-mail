# 03: macOS Atelier Daily Briefing & Ask My Inbox Sheet, Toolbar & Command Palette

**What to build:** macOS users can open the **Daily Briefing & Ask My Inbox** sheet from a clean main toolbar icon or the Command Palette (`⌘K`), switch between categorized Daily Briefing cards and grounded Ask My Inbox Q&A with starter prompts, click any verified citation to jump directly to the source email, and see a guided one-click **Open AI Settings** card whenever AI is unconfigured.

**Blocked by:** 01 (Core Briefing/Citation Grounding & Local SQLite FTS5 RAG Retrieval)

**Status:** done

- [x] `PlumeModels` adds `BriefingModels.swift` mirroring all Stage 4C types plus `BriefingDrawerMode` and `AiBriefingHelper.isNotConfiguredError(_:)`, and adds `--open-briefing`, `--briefing-tab`, and `--demo-ask` to `PlumeLaunchOptions`.
- [x] `PlumeClient` adds `aiDailyBriefing(locale:windowHours:forceRefresh:)` and `aiAskInbox(question:accountId:locale:)`, verified with real non-starving `AF_UNIX` socket contract tests.
- [x] `AppStore` manages briefing & Ask Inbox state with generation race guards, starter prompts, `openCitedMessage(id:)` (dismissing sheet and routing via `openMessageById`), and startup routing for `--open-briefing` / `--demo-ask`.
- [x] `InboxBriefingSheet.swift`, `MainSplitView.swift`, and `CommandPaletteView.swift` provide a serene, well-proportioned Plume Atelier modal sheet (`720 × 580`) with full EN/ZH localization parity, zero orphaned keys, `.focusEffectDisabled()`, and `reduceMotion` compliance.
- [x] `swift test --package-path apple && swift build --package-path apple` passes completely.
