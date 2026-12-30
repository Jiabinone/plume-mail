# 01: Attachments Hub Multi-Sort, Size-Tier Filtering & Batch Save-All Export

**What to build:** Upgrade Plume's Attachments & Receipts Hub with multi-criteria sorting (Newest, Oldest, Largest, Smallest, Name A–Z), size-tier filtering (`All`, `> 1 MB`, `> 5 MB`, `> 10 MB`), aggregate file count & total size summary, and multi-select batch export to a chosen folder with collision-safe sanitized filenames and Reveal in Finder.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Acceptance Criteria

- [ ] `AttachmentsHubOrganizer` in `PlumeModels` implements deterministic sorting (`newest`, `oldest`, `largest`, `smallest`, `nameAsc`), size-tier filtering (`all`, `over1MB`, `over5MB`, `over10MB`), aggregate count/size summary, path-traversal-safe filename sanitization, case-insensitive collision-safe filename deduplication, and `UserDefaults` preference persistence (isolated in `--demo`).
- [ ] `AttachmentsHubOrganizerL10n` in `PlumeModels` provides 100% EN/ZH key and format-placeholder parity without modifying `Localizable.strings`.
- [ ] `AttachmentsHubBatchExportBar` renders a Reduce-Motion-compliant multi-select & batch export bar showing selected count/size, Select All / Clear, Save to Folder…, cancellable progress, and Reveal in Finder completion banner.
- [ ] `AttachmentsHubView` integrates sort & size-tier controls, aggregate size display, multi-select mode (auto-pruning stale selections on filter change), and cancellable batch download/export via `NSOpenPanel` + `store.client.downloadAttachment` with partial-failure reporting.
- [ ] `AttachmentsHubOrganizerTests` passes all unit tests, and Zero-Hijack `--demo` UI QA (`--view attachments`) passes in Light/Dark × EN/ZH.
