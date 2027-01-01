# Ticket 01: Scheduled Outbox Body Preview & Settings Card Wrap Polish

- **ID**: `scheduled-detail-preview-and-card-wrap-01`
- **Spec**: `docs/specs/scheduled-detail-preview-and-card-wrap.md`
- **Type**: Cleanup / UI Polish (`is_cleanup: true`)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view scheduled`, `--open-settings accounts`)

## Owned Paths
- `apple/Sources/PlumeModels/ScheduledOutboxPreviewFormatter.swift`
- `apple/Sources/PlumeModels/Resources/en.lproj/Localizable.strings`
- `apple/Sources/PlumeModels/Resources/zh-Hans.lproj/Localizable.strings`
- `apple/Sources/PlumeApp/Views/ScheduledOutboxBodyPreviewCardView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+States.swift`
- `apple/Sources/PlumeApp/Views/OutOfOfficeStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift`
- `apple/Tests/PlumeModelsTests/ScheduledOutboxPreviewTests.swift`

## Must NOT Touch
- `apple/Sources/PlumeApp/State/AppStore+OutboxRecovery.swift` (in-flight)
- `apple/Sources/PlumeClient/PlumeClient+Messages.swift` (in-flight)
- Any Rust crate or unrelated Settings/Sidebar files.

## Implementation Steps
1. Create `ScheduledOutboxPreviewFormatter.swift` with `ScheduledOutboxPreviewContent` and deterministic `build(from:maxCharacters:)` + `stripHTML(_:)`.
2. Add matched EN & ZH-Hans `scheduled.preview.*` keys to both `Localizable.strings` files:
   - `scheduled.preview.title`: `"Message Preview"` / `"邮件内容预览"`
   - `scheduled.preview.loading`: `"Loading preview…"` / `"正在加载预览…"`
   - `scheduled.preview.empty`: `"No message body."` / `"此邮件暂无正文内容。"`
   - `scheduled.preview.unavailable`: `"Body preview is unavailable for this queued item."` / `"暂时无法加载此待发邮件的正文预览。"`
   - `scheduled.preview.truncated`: `"Preview truncated for display."` / `"内容较长，此处仅显示前部预览。"`
   - `scheduled.preview.attachments`: `"Attachments (%lld)"` / `"附件（%lld）"`
   - `scheduled.preview.cc`: `"Cc"` / `"抄送"`
   - `scheduled.preview.bcc`: `"Bcc"` / `"密送"`
3. Create `ScheduledOutboxBodyPreviewCardView.swift` using `store.client.getOutboxRequest(outboxId: item.id)` inside `.task(id: item.id)`. Handle loading, loaded (CC/BCC summary, selectable plain-text body, truncation hint, attachment pills), empty, and error states cleanly using `PlumePalette`, `PlumeTypography`, and `PlumeGlassCard`.
4. Wire `ScheduledOutboxBodyPreviewCardView(store: store, item: item)` into `MessageDetailView+States.swift` inside `scheduledDetailView` for `item.status != .failed` (right between the metadata card and the delivery status card).
5. In `OutOfOfficeStudioSheetView.swift` (`OutOfOfficeSettingsCard`) and `ContactsDirectorySheetView.swift` (`ContactsDirectorySettingsCard`), replace `.lineLimit(2)` on the subtitle with `.fixedSize(horizontal: false, vertical: true)` and add `.layoutPriority(1)` to the text `VStack`, matching `SignatureStudioSettingsCard`.
6. Create `ScheduledOutboxPreviewTests.swift` covering plain text preference, HTML stripping & entity decoding, truncation flag, empty content, CC/BCC/attachment extraction, and key parity.

## Acceptance Criteria
- [ ] Non-failed scheduled items display a clean, selectable read-only message preview card with optional CC/BCC and attachment chips.
- [ ] Failed items continue displaying `OutboxRecoveryDetailCard` unchanged.
- [ ] RPC failures or demo items without payloads degrade gracefully with no crash or error alert.
- [ ] Rapidly switching scheduled items cancels stale preview loads and never flashes the wrong body.
- [ ] `OutOfOfficeSettingsCard` and `ContactsDirectorySettingsCard` subtitles wrap cleanly without truncating in EN and ZH-Hans.
- [ ] All EN/ZH `scheduled.preview.*` keys exist with identical placeholders.
- [ ] All touched/new files pass `bash scripts/check-file-lines.sh` and compile cleanly.
