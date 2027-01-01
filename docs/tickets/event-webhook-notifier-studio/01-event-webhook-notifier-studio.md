# Ticket: event-webhook-notifier-studio-01 — 实时出站 Webhook 与多通道告警推送工坊

- **Slug**: `event-webhook-notifier-studio`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-settings general`)
- **Blocking edges**: none

## Owned Paths
- `apple/Sources/PlumeModels/WebhookNotifierModels.swift` (new)
- `apple/Sources/PlumeModels/WebhookNotifierEngine.swift` (new)
- `apple/Sources/PlumeModels/WebhookNotifierL10n.swift` (new)
- `apple/Sources/PlumeModels/WebhookNotifierStore.swift` (new)
- `apple/Sources/PlumeApp/Services/WebhookNotifierService.swift` (new)
- `apple/Sources/PlumeApp/State/AppStore+Events.swift` (minimal event dispatch hooks, currently 376 lines)
- `apple/Sources/PlumeApp/Views/WebhookNotifierSettingsCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/WebhookNotifierStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+General.swift` (mount settings card, currently 631 lines)
- `apple/Tests/PlumeModelsTests/WebhookNotifierTests.swift` (new)

## Acceptance Criteria
1. Implement `WebhookChannelKind` (`genericJson`, `slack`, `discord`, `bark`, `ntfy`), `WebhookEventKind`, `WebhookRule`, `WebhookEventPayload`, `WebhookDeliveryRecord`, and SSRF-safe `validateEndpointUrl` in `PlumeModels`.
2. Enforce strict URL safety: allow `https://`; allow `http://` only for loopback/RFC1918 LAN hosts when `allowInsecureLocalHttp == true`; always reject `file://`, embedded userinfo, `169.254.169.254`, `metadata.google.internal`, and public plaintext `http://`. Mask endpoint secrets/paths/queries in logs.
3. Support HMAC-SHA256 signing (`X-Plume-Signature-256: sha256=<hex>`) via `CryptoKit`, per-rule privacy toggles (`includeSnippet` defaulting to `false`, `maskOtpCode` defaulting to `true`), and cooldown rate-limiting.
4. Isolate `--demo` completely in memory with zero outbound network requests (`isSimulated: true` test pings & demo rules/logs).
5. Provide 100% EN / ZH-Hans parity in `WebhookNotifierL10n` (verified by unit tests).
6. Wire `WebhookNotifierSettingsCardView` into `SettingsView+General.swift` and non-blocking dispatch calls into `AppStore+Events.swift` for `.verificationCodeDetected` and `.newMessage`.
7. Keep all production files ≤ 800 lines and test files ≤ 1,000 lines (`bash scripts/check-file-lines.sh`), with zero third-party Swift dependencies.
8. Verify with `swift build --package-path apple`, `swift test --package-path apple --disable-xctest --filter WebhookNotifierTests`, and `bash scripts/check-file-lines.sh`.
