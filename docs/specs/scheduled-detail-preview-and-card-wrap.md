# Scheduled Outbox Body Preview & Settings Card Wrap Polish

## 1. Context & Problem
UI QA #3 surfaced two small polish gaps that remain open after commits `9c3af57` and `b189268`:
1. In the Scheduled view (`02_scheduled_zh_dark.png`), non-failed `scheduledDetailView` only renders `OutboxItem` metadata and a status strip, leaving significant blank space and earning `visual_craft=2.9372` (just below 3.0). Meanwhile `PlumeAPIClient.getOutboxRequest(outboxId:)` already exists in `PlumeClient+OutboxRecovery.swift` and is backed by the daemon RPC `outbox.get_request` (`crates/plume-daemon/src/rpc/compose.rs:219`).
2. `SignatureStudioSettingsCard` already uses `.fixedSize(horizontal: false, vertical: true)` with `.layoutPriority(1)` to prevent English subtitle truncation, while `OutOfOfficeSettingsCard` (`OutOfOfficeStudioSheetView.swift:58`) and `ContactsDirectorySettingsCard` (`ContactsDirectorySheetView.swift:38`) still use `.lineLimit(2)` without `.layoutPriority(1)`.

## 2. Goals
- Add a clean, read-only message preview card (`ScheduledOutboxBodyPreviewCardView`) below the metadata card for non-failed scheduled items, loaded lazily via `.task(id: item.id)` using the existing `store.client.getOutboxRequest(outboxId: item.id)`.
- Provide a pure, unit-tested formatter (`ScheduledOutboxPreviewFormatter`) that:
  - Prefers trimmed `textBody`, otherwise converts `htmlBody` to readable plain text (stripping `<script>`/`<style>` blocks, converting `<br>` and block closing tags to newlines, stripping remaining tags, decoding common HTML entities, and collapsing excess blank lines).
  - Caps displayed preview length cleanly with a truncation flag if needed (e.g., 4,000 chars) so extremely long outgoing payloads never stall layout.
  - Exposes concise summaries for `cc`/`bcc` recipients and attachment names/counts.
- Preserve existing failed-state behavior (`OutboxRecoveryDetailCard` unchanged) and degrade gracefully on transient RPC errors or empty payloads without blocking metadata or Cancel Send.
- Remove `.lineLimit(2)` from `OutOfOfficeSettingsCard` and `ContactsDirectorySettingsCard` subtitles, replacing with `.fixedSize(horizontal: false, vertical: true)` and `.layoutPriority(1)` on the enclosing `VStack` to match `SignatureStudioSettingsCard`.
- Add matching EN and ZH-Hans localization keys (`scheduled.preview.*`) in `Localizable.strings`.

## 3. Non-Goals
- Do not modify `AppStore+OutboxRecovery.swift`, `PlumeClient+Messages.swift`, or any Rust crate.
- Do not introduce a `WKWebView` inside the scheduled preview card (keep it ultra-lightweight native SwiftUI `Text` with `.textSelection(.enabled)`).
- Do not alter scheduled send/cancel RPC semantics or failed delivery recovery actions.

## 4. Architecture & File Plan
- **`apple/Sources/PlumeModels/ScheduledOutboxPreviewFormatter.swift`** (new, < 180 lines)
  - `public struct ScheduledOutboxPreviewContent: Equatable, Sendable` with `bodyText: String`, `isEmpty: Bool`, `isTruncated: Bool`, `attachmentNames: [String]`, `ccAddresses: [String]`, `bccAddresses: [String]`.
  - `public enum ScheduledOutboxPreviewFormatter` with `static func build(from payload: OutboxSendRequestPayload, maxCharacters: Int = 4_000) -> ScheduledOutboxPreviewContent` and `static func stripHTML(_ html: String) -> String`.
- **`apple/Sources/PlumeApp/Views/ScheduledOutboxBodyPreviewCardView.swift`** (new, < 180 lines)
  - Renders a `PlumeGlassCard` titled `scheduled.preview.title` with states: loading (subtle compact progress indicator + `scheduled.preview.loading`), loaded (optional `cc`/`bcc` chips, selectable monospace/body preview text, optional truncation hint, and attachment filename chips when non-empty), empty (`scheduled.preview.empty`), and error/unavailable (`scheduled.preview.unavailable`).
  - Fetches via `store.client.getOutboxRequest(outboxId: item.id)` inside `.task(id: item.id)`; respects cancellation cleanly (`Task.isCancelled`) and guards against stale writes across rapid row selection.
- **`apple/Sources/PlumeApp/Views/MessageDetailView+States.swift`** (currently 362 lines)
  - Insert `ScheduledOutboxBodyPreviewCardView(store: store, item: item)` in `scheduledDetailView` when `item.status != .failed`, directly between the metadata `PlumeGlassCard` and the delivery status `PlumeGlassCard`.
- **`apple/Sources/PlumeApp/Views/OutOfOfficeStudioSheetView.swift`** (currently 674 lines)
  - Replace `.lineLimit(2)` on the subtitle `Text` in `OutOfOfficeSettingsCard` with `.fixedSize(horizontal: false, vertical: true)` and add `.layoutPriority(1)` to its `VStack`.
- **`apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift`** (currently 608 lines)
  - Same change in `ContactsDirectorySettingsCard`.
- **`apple/Sources/PlumeModels/Resources/{en,zh-Hans}.lproj/Localizable.strings`**
  - Add matching keys: `scheduled.preview.title`, `scheduled.preview.loading`, `scheduled.preview.empty`, `scheduled.preview.unavailable`, `scheduled.preview.truncated`, `scheduled.preview.attachments`, `scheduled.preview.cc`, `scheduled.preview.bcc`.
- **`apple/Tests/PlumeModelsTests/ScheduledOutboxPreviewTests.swift`** (new, < 200 lines)
  - Tests plain text preference, HTML stripping (scripts/styles/blocks/entities), truncation behavior, empty body handling, attachment/CC/BCC extraction, and EN/ZH `scheduled.preview.*` parity.

## 5. Verification Plan
- `bash scripts/check-file-lines.sh` passes with all touched/new files well under 800 lines.
- `swift test --package-path apple --disable-xctest --filter ScheduledOutboxPreview` (plus EN/ZH parity test) passes when run during integration.
- Incremental macOS build check succeeds with zero errors.
- Visual QA (`--demo --view scheduled` and `--demo --open-settings accounts`, Light/Dark, EN/ZH-Hans) confirms richer Scheduled detail hierarchy and zero subtitle truncation on Accounts settings cards.
