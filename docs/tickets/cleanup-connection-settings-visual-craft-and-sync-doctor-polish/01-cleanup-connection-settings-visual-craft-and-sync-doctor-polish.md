# Ticket 01: Connection Settings Dark-Mode Visual Craft & Sync Storage AI Doctor Polish

## Goal
Resolve Fast QA #6 cleanup items `[2]`, `[3]`, and `[0]` (Connection side) by elevating `Settings -> Connection` (`connection_zh_dark.png`) visual craft above `3.0` and closing the remaining copy/data/protocol-token polish gaps in `SyncStorageAiDoctor*`.

## Owned Paths (Strict — Do Not Modify Other Files)
- `apple/Sources/PlumePrivacyKit/SyncStorageAiDoctorModels.swift`
- `apple/Sources/PlumePrivacyKit/SyncStorageAiDoctorEngine.swift`
- `apple/Sources/PlumePrivacyKit/SyncStorageAiDoctorL10n.swift`
- `apple/Sources/PlumePrivacyUI/Views/SyncStorageAiDoctorDrawerView.swift`
- `apple/Sources/PlumePrivacyUI/Views/StorageAndSyncHealthView.swift`
- `apple/Sources/PlumePrivacyUI/Views/StorageAndSyncHealthView+AiDoctor.swift`

## Implementation Checklist
1. **`SyncStorageAiDoctorL10n.swift`**:
   - Add symmetric EN & ZH keys:
     - `"sync_doctor_ai.drawer.run_diagnosis_short"` -> EN `"Diagnose"`, ZH `"重新诊断"`
     - `"sync_doctor_ai.drawer.open_studio_short"` -> EN `"Open Studio"`, ZH `"诊断工作室"`
   - Verify 100% key parity between `enTable` and `zhHansTable`.
2. **`SyncStorageAiDoctorModels.swift`**:
   - Add `public func segmentLabel(localeCode: String) -> String` on `SyncStorageAiStorageRecommendation` mapping `.bodies`, `.attachments`, `.aiCache`, `.metadata` to `SyncStorageAiDoctorL10n.string("sync_doctor_ai.storage.segment.<kind>", localeCode: localeCode)`.
3. **`SyncStorageAiDoctorEngine.swift`** (**CRITICAL: currently 793 lines — MUST stay ≤ 800 lines!**):
   - In `buildStorageRecommendations(from:localeCode:)`:
     - Clamp segment `bytes` with `min(rawBytes, total)` so a driver never reports more bytes than `effectiveTotalBytes`.
     - Compute `sharePercent`: `0` when `clampedBytes == 0`, `100` when `clampedBytes >= total`, else `min(99, max(1, Int((Double(clampedBytes) / Double(total) * 100.0).rounded())))`.
   - In `buildExecutiveSummaries(...)`:
     - Use `$0.segmentLabel(localeCode: "zh-Hans")` / `$0.segmentLabel(localeCode: "en")` instead of `$0.titleZh` / `$0.titleEn` so the summary cites the storage category noun rather than an action verb.
   - In `buildDiagnosisPrompt(...)` (around line 483):
     - Replace `protocol=\(acct.protocolName)` with `protocol=\(SyncStorageAiAccountDiagnosis.formatProtocolName(acct.protocolName))`.
4. **`StorageAndSyncHealthView.swift` & `StorageAndSyncHealthView+AiDoctor.swift`**:
   - Change `@State var isAiDoctorDrawerExpanded = true` -> `false` so the Connection Settings viewport opens with clean hierarchy (compact AI Doctor summary + immediately visible Sync Health accounts).
   - Remove the duplicate `aiDoctorHeaderPill` from `syncHealthCard`'s `headerAccessory` (and remove the unused property in `StorageAndSyncHealthView+AiDoctor.swift` after confirming no other caller uses it).
   - Upgrade dark-mode readability of key secondary metadata labels in `StorageAndSyncHealthView.swift` (e.g., `diagnostics.storage.per_account` and `accountMeta` from `inkTertiary` to `inkSecondary` where helpful for dark-mode legibility).
5. **`SyncStorageAiDoctorDrawerView.swift`**:
   - Update `headerControls` to use `sync_doctor_ai.drawer.run_diagnosis_short` and `sync_doctor_ai.drawer.open_studio_short` with clean spacing (`spacing: 6`), preserving full descriptive `.help(...)` tooltips.
   - Refine `summaryStrip` into a clean two-row layout:
     - Top row: grade icon + status pills (`score_badge`, `failing`/`backoff`/`all_synced`) + `Spacer(minLength: 6)` + `sourceBadge`.
     - Second row (when `report != nil`): primary-language concise summary (`lineLimit(isExpanded ? nil : 2)`) + compact top-driver metadata caption using `top.segmentLabel(localeCode: localeCode)` (noun, not verb!), `PlumeByteFormatter.format(top.bytes, localeCode: localeCode)`, and `top.sharePercent`.
   - Refine `expandedContent`:
     - Avoid duplicating the primary-language summary already rendered in `summaryStrip` (only show the bilingual counterpart box, flagged account cards with `acct.displayProtocolName`, and top reclaimable target row when expanded).
     - Replace low-contrast `palette.surfaceSubtle.opacity(0.55..0.65)` fills with `palette.isDark ? palette.surfaceCardElevated.opacity(0.85) : palette.surfaceSubtle.opacity(0.75)` and crisp `palette.borderSubtle` borders so dark-mode contrast is sharp and effortless to scan.

## Fast-Dev Mode Guardrails (Mandatory)
- **Do NOT write unit tests** and **do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this pass.
- Manually double-check Swift syntax, imports, `package`/`public` visibility, EN/ZH key parity, and line counts (every touched file strictly ≤ 800 lines, especially `SyncStorageAiDoctorEngine.swift`).
- Ensure `--demo` mode renders consistent disk footprint + category driver + human-readable protocol names (`IMAP / SMTP`, `Gmail API`, `JMAP`).
