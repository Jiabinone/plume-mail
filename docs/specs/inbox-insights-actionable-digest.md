# Spec: Inbox Insights 2.0 — Actionable Health Digest & Report Export (`inbox-insights-actionable-digest`)

## 1. Problem & Product Value
`InboxInsightsSheetView` currently renders read-only 7d/30d/90d charts and a Top Senders table. Heavy email users can see who floods their inbox, but cannot immediately evaluate overall inbox health, spot high-volume low-read-rate noisy senders for one-click governance, or export a clean Markdown/JSON productivity digest for weekly reviews or archival.

This ticket upgrades `InboxInsightsSheetView` into an **Actionable Inbox Health & Digest Studio** while keeping all new computation and UI cleanly factored into dedicated modules so `InboxInsightsSheetView.swift` stays well below the 800-line redline.

## 2. Core Functional Requirements

### 2.1 Pure-Swift Engine (`PlumeModels/InboxInsightsDigestEngine.swift`)
- **Health Assessment (`InboxHealthAssessment`, `InboxHealthGrade` A–F)**:
  - Deterministic local 0–100 score computed from `InboxInsightsReport`:
    - Unread backlog ratio (`unreadReceived / max(1, totalReceived)`).
    - Automated/promotional noise ratio (sum of `newsletters` + `promotions` categories over total).
    - Low-read noisy senders count (`totalCount >= 3 && readRate < 0.40`).
    - Pending needs-reply/triage pressure if present on the report.
  - Maps score to grade `A` (>=90), `B` (>=80), `C` (>=70), `D` (>=55), `F` (<55).
  - Generates 1–3 concise, localized actionable recommendations (`InboxHealthRecommendation`) with severity and action hint.
- **Noisy Sender Detection (`NoisySenderCandidate`)**:
  - Identifies top senders with high volume (`totalCount >= 3`) and low read rate (`readRate < 0.45`), sorted by `unreadCount` desc then `totalCount` desc (up to 4 candidates).
- **Digest Exporters**:
  - `renderMarkdownDigest(report:assessment:localeCode:generatedAt:)`: produces a well-structured EN or ZH-Hans Markdown report with header metadata, Health Grade & Score, KPI summary table, Category breakdown, Top Senders table (properly escaping Markdown pipes `|`), and Actionable Recommendations.
  - `renderJSONDigest(report:assessment:generatedAt:)`: produces pretty-printed, deterministic UTF-8 JSON containing the report summary, health score/grade, noisy candidates, and recommendations.
  - `suggestedFilename(windowDays:format:generatedAt:)`: sanitized filename such as `plume-inbox-digest-30d-2026-12-31.md` or `.json`.

### 2.2 Localization (`PlumeModels/InboxInsightsDigestL10n.swift`)
- 100% EN and ZH-Hans key and format-placeholder parity for grade labels, metric badges, recommendation templates, noisy sender strip, copy/export buttons, and toast feedback.

### 2.3 SwiftUI Component (`PlumeApp/Views/InboxInsightsDigestCardView.swift`)
- **Health Grade & Export Card**:
  - Left: Atelier circular/pill grade badge (`A`–`F` with semantic palette tint) + numeric score (`86/100`) + 1–2 concise recommendation bullets.
  - Right: Compact action bar with **Copy Markdown** (copies to `NSPasteboard.general` with transient checkmark feedback) and **Export…** menu (`Markdown (.md)` / `JSON (.json)` via `NSSavePanel`).
- **Noisy Senders Quick-Action Strip** (shown when noisy candidates exist):
  - Displays up to 3 high-volume low-read-rate sender chips with read-rate badge and quick actions:
    - **Filter emails** (sets `store.searchText = candidate.searchFilterQuery`, dismisses sheet, reloads messages).
    - **Toggle VIP** (calls existing `store.setSenderPreference` / VIP toggle so users can promote or demote key senders directly).
- **Minimal Wiring (`InboxInsightsSheetView.swift`)**:
  - Embed `InboxInsightsDigestCardView` at the top of the loaded report scroll body (~20 lines added; keep `InboxInsightsSheetView.swift` <= 730 lines).

## 3. Non-Goals & Guardrails
- Zero third-party Swift dependencies.
- No changes to Rust crates or daemon RPCs; operates purely on existing `InboxInsightsReport`.
- Export operations must handle user cancellation gracefully without showing error banners.

## 4. Verification Plan
- Unit tests in `apple/Tests/PlumeModelsTests/InboxInsightsDigestTests.swift` covering:
  1. Health score & grade A–F boundaries across clean, moderate, and noisy inbox reports.
  2. Noisy sender detection & deterministic sorting.
  3. Markdown digest formatting (including pipe escaping and EN/ZH localization).
  4. JSON digest validity and round-trip decodability.
  5. Suggested filename sanitization.
  6. 100% EN/ZH-Hans L10n key and format-placeholder parity.
- Build & test verification: `swift test --package-path apple --filter InboxInsightsDigestTests --disable-xctest`, `swift build --package-path apple`, and `bash scripts/check-file-lines.sh`.
