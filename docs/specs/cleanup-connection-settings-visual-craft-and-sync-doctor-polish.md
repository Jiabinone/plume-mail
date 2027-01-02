# Spec: Connection Settings Dark-Mode Visual Craft & Sync Storage AI Doctor Polish

## 1. Background & Problem Statement
Fast QA #6 flagged three interconnected quality gaps in `Settings -> Connection` (`connection_zh_dark.png`, 756×616 Settings window):
1. **Visual Craft Below Threshold (`visual_craft = 2.9384 < 3.0`, `contrast_readability_issue = 0.101`)**:
   - `StorageAndSyncHealthView` defaults `isAiDoctorDrawerExpanded = true`, placing a ~340pt tall AI Doctor card packed with double-nested bordered boxes (`summaryEn` box + `flagged` account boxes) above `Sync Health Diagnostics`, pushing actual account rows down and creating heavy dark-mode grey-on-grey card stacking.
   - `SyncStorageAiDoctorDrawerView`'s section header crowds 4 elements onto a 519pt line (`title` + full-text `"运行 AI 诊断"` + full-text `"打开 AI 双语诊断工作室"` + chevron).
   - `syncHealthCard` immediately below repeats `aiDoctorHeaderPill` (`"AI 诊断医生"`) next to Refresh, creating redundant competing CTAs.
   - `summaryStrip` mixes 3–4 pills with a long `"最大存储占用：..."` sentence and a trailing source badge, forcing awkward 2-line wrapping with manual leading indent.
2. **Copy & Data Precision Gaps**:
   - `SyncStorageAiDoctorDrawerView` and `SyncStorageAiDoctorEngine.buildExecutiveSummaries` interpolate the action title (`"压缩 SQLite 数据库与 WAL 日志"` / `"Compact SQLite Database & WAL Journal"`) into `"最大存储占用：%@"` (`Top Storage Driver: %@`), reading awkwardly as an action verb rather than a storage category noun (`"数据库、WAL 与索引"` / `"DB, WAL & Index"`).
   - `buildStorageRecommendations` can display `100%` share even when other non-zero segments exist (`bytes < total`) because rounding is clamped to `100` rather than `99` for strict subsets, and should strictly cap recommendation `bytes <= total`.
   - `SyncStorageAiDoctorEngine.buildDiagnosisPrompt` still injects raw `acct.protocolName` (`imap_smtp`, `gmail_api`, `microsoft_graph`) into the LLM prompt instead of `SyncStorageAiAccountDiagnosis.formatProtocolName(acct.protocolName)`, allowing raw wire tokens to resurface in live AI responses.
3. **Visual Re-Verification Readiness**:
   - Ensure `--open-settings connection --lang zh-Hans --appearance dark` and `--open-settings connection --lang en --appearance light` render with crisp hierarchy, high contrast, consistent demo storage numbers, and clean human-readable protocol badges for the next scheduled QA cycle.

## 2. Design & Functional Requirements

### 2.1 Storage Category Display Names & Share Consistency (`PlumePrivacyKit`)
- In `SyncStorageAiDoctorModels.swift` (currently 403 lines):
  - Add a `public func segmentLabel(localeCode: String) -> String` helper on `SyncStorageAiStorageRecommendation` (or `StorageSegmentKind` extension inside `PlumePrivacyKit`) that returns the clean category noun from `SyncStorageAiDoctorL10n` (`sync_doctor_ai.storage.segment.bodies|attachments|ai_cache|metadata`).
  - Keep `displayProtocolName` / `formatProtocolName(_:)` as the single source of truth for human-readable protocol names (`IMAP / SMTP`, `Gmail API`, `Microsoft Graph`, `JMAP`, `IMAP`).
- In `SyncStorageAiDoctorEngine.swift` (currently **793 lines — strict ≤ 800-line ceiling!**):
  - Clamp each recommendation's `bytes` to `min(rawBytes, total)` so no top storage driver can ever exceed `effectiveTotalBytes`.
  - Compute `sharePercent` cleanly: when `bytes == 0` -> `0`; when `bytes >= total` -> `100`; otherwise `min(99, max(1, Int((Double(bytes) / Double(total) * 100.0).rounded())))`, preventing misleading `100%` labels when other segments are present.
  - Use `rec.segmentLabel(localeCode: ...)` in `buildExecutiveSummaries` for the top storage driver noun (`"首要占用为「...」"` / `"top driver is \"...\""`).
  - Replace `protocol=\(acct.protocolName)` with `protocol=\(SyncStorageAiAccountDiagnosis.formatProtocolName(acct.protocolName))` in `buildDiagnosisPrompt`.
  - **Line-count discipline**: keep `SyncStorageAiDoctorEngine.swift` strictly ≤ 800 lines (aim for net ≤ 0 added lines).
- In `SyncStorageAiDoctorL10n.swift` (EN/ZH 100% key parity):
  - Add concise header button labels for the inline drawer so the 519pt Settings header never feels cramped:
    - `sync_doctor_ai.drawer.run_diagnosis_short`: EN `"Diagnose"`, ZH `"重新诊断"`
    - `sync_doctor_ai.drawer.open_studio_short`: EN `"Open Studio"`, ZH `"诊断工作室"`

### 2.2 Connection Settings Hierarchy & Dark-Mode Craft (`PlumePrivacyUI`)
- In `StorageAndSyncHealthView.swift`:
  - Default `isAiDoctorDrawerExpanded = false` (matching `OfflineQueueSectionView`'s clean collapsed-by-default pattern) so `Settings -> Connection` immediately showcases:
    1. A sleek, compact **AI Sync & Storage Doctor** summary card (score badge, failing/backoff pill, 1-line top-driver metric, 1-line primary locale takeaway, and quick expand/Studio actions).
    2. **Sync Health Diagnostics** right in the prime upper viewport with full account rows visible without scrolling.
    3. **Offline Queue** and **Local Storage & Cache** cleanly below.
  - Remove the redundant `aiDoctorHeaderPill` from `syncHealthCard`'s `headerAccessory` (keeping just the crisp Refresh button), eliminating duplicate AI Doctor buttons stacked directly beneath each other.
  - Audit dark-mode secondary/tertiary labels in `StorageAndSyncHealthView` (`diagnostics.storage.per_account`, account metadata, `diagnostics.storage.note`): use `palette.inkSecondary` for key scannable metadata so `contrast_readability_issue` stays near zero in dark mode.
- In `StorageAndSyncHealthView+AiDoctor.swift`:
  - Remove unused `aiDoctorHeaderPill` (or keep it cleanly removed if no external callers exist — verify via grep).
- In `SyncStorageAiDoctorDrawerView.swift`:
  - Use the concise button labels (`run_diagnosis_short`, `open_studio_short`) in `headerControls` with `spacing: 6` so the header accessory aligns with Apple Settings rhythm and leaves generous breathing room beside `AI 同步与存储健康医生`.
  - Redesign `summaryStrip` into a clean two-tier structured layout (no fragile `ViewThatFits` with awkward manual `padding(.leading, 34)`):
    - **Row 1**: Grade icon (26×26) + status pills (`Score 88 · 健康`, `1 退避中` / `1 故障` / `全部账号同步正常`) + `Spacer` + source badge (`演示模式` / `实时 AI` / `已缓存`).
    - **Row 2 (compact metric + takeaway strip)**: Clean 1–2 line summary in the active UI language (`isZh ? report.summaryZh : report.summaryEn`) + subtle muted top-storage-driver metadata line (`externaldrive` icon + `top.segmentLabel(localeCode:)` + size + share%), with zero nested double-boxes in collapsed state!
  - In `expandedContent` (revealed when the user clicks the chevron):
    - Use `palette.surfaceCardElevated` (in dark mode) with clean `palette.borderSubtle` borders instead of muddy `surfaceSubtle.opacity(0.55..0.65)` overlays, ensuring crisp contrast between card surface, nested callout, and text.
    - Keep bilingual counterpart (`summaryEn` when ZH, `summaryZh` when EN), flagged account rows (with `acct.displayProtocolName`), and reclaimable storage hint neatly spaced (`PlumeMetrics.space2 + 2`).

## 3. Non-Goals & Constraints
- Zero third-party Swift packages; pure SwiftUI + existing `PlumeAppCore` / `PlumeModels` primitives.
- Fast-dev zero-compile mode: do **not** write unit tests or run `cargo test` / `swift test` / `swift build` / `scripts/check-file-lines.sh` in this pass; visual re-capture happens in the scheduled QA round.
- Every modified `.swift` file must remain strictly ≤ 800 lines (`SyncStorageAiDoctorEngine.swift` is at 793 lines — verify carefully).
