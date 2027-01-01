# Per-Category, Per-Account & Privacy-Aware Notification Rules Matrix

## Problem Statement

Plume Mail currently exposes only a global notifications ON/OFF switch plus Focus Mode quiet hours. Multi-account users still suffer from notification fatigue because promotions, newsletters, and automated updates ring with full sound and expose full body snippets on the lock screen unless Focus Mode is active. Users have no way to:

- Configure alert modes (`Banner + Sound` / `Silent Banner` / `Off`) per mail category (`Primary`, `VIP`, `Updates`, `Newsletters`, `Promotions`, `OTP`).
- Override notification policy per account (e.g., Work = `Primary + VIP`, Personal = `Inherit`, Alerts mailbox = `VIP Only` or `Off`).
- Add exact email or `@domain` exceptions (`Always Notify` / `Always Silence`).
- Redact lock-screen notification content (`Full` / `Sender + Subject` / `Minimal`).

## Solution

Deliver a pure-Swift **Notification Rules Matrix** hooked directly into `NotificationService` and `AppStore+Events.swift`, surfaced cleanly in **Settings → General**:

1. **Deterministic Rules Engine (`NotificationRulesModels.swift`)**:
   - `NotificationDeliveryMode`: `bannerAndSound`, `silentBanner`, `off`.
   - `NotificationContentPrivacy`: `full`, `senderAndSubject`, `minimal`.
   - `AccountNotificationMode`: `inherit`, `primaryAndVip`, `vipOnly`, `off`.
   - `SenderNotificationRule`: `pattern` (normalized exact email or `@domain`), `action` (`always` / `muted`).
   - `NotificationRulesConfig`: per-category defaults (sensible out-of-the-box: `primary` / `vip` / `otp` = `bannerAndSound`, `updates` = `silentBanner`, `newsletters` / `promotions` = `off`), `accountModes`, `senderRules`, `contentPrivacy` (default `.full`).
   - `NotificationRulesEngine.evaluate(config:input:focusDecision:)`: deterministic precedence order:
     1. Exact email / `@domain` `muted` rule → suppress (`reason: .senderMuted`).
     2. Exact email / `@domain` `always` rule → deliver (respecting privacy preview, bypassing non-strict category silences).
     3. OTP fast-path → follows `otp` category rule & Focus Mode bypass.
     4. Account override (`off`, `vipOnly`, `primaryAndVip`) → suppress when not matched.
     5. Category matrix (`bannerAndSound`, `silentBanner`, `off`).
     6. Existing `FocusModeController` hold decision (never breaks existing Focus Catch-Up Triage).
     7. Privacy redaction transforming `(title, subtitle, body)` according to `contentPrivacy`.
2. **Persistence & Demo Isolation (`NotificationRulesStore.swift`)**:
   - `@Observable @MainActor` store backed by injectable `UserDefaults` (automatically isolated in-memory when `--demo` is active so real user preferences are never mutated).
   - Provides realistic demo defaults and sample sender exceptions (`@promo.example`, `ceo@acme.io`) so Settings → General looks sharp immediately.
3. **Bilingual Localization (`NotificationRulesL10n.swift`)**:
   - Self-contained EN / ZH-Hans dictionary with 100% key and format-placeholder parity verified by unit tests.
4. **Notification Pipeline Integration (`NotificationService.swift`, `AppStore+Events.swift`)**:
   - Extend `notifyNewMail(...)` and `notifyOtp(...)` with optional `accountId`, `senderAddress`, `category` parameters (preserving backwards compatibility).
   - Apply `NotificationRulesEngine.evaluate(...)` to suppress muted items, omit `content.sound` on `.silentBanner`, and redact banner content per `contentPrivacy`.
5. **Atelier Settings UI (`NotificationRulesSectionView.swift` + 1-line mount in `SettingsView+General.swift`)**:
   - Compact `SettingsSectionCard` in **Settings → General** showing active summary pills (e.g., `Promotions Off`, `Privacy: Sender+Subject`) and a button to open the 680×560 **Notification Rules Studio** sheet.
   - Studio sheet includes: Category Alert Matrix, Per-Account overrides, Content Privacy picker with a live mock macOS notification banner preview, Sender/Domain exception chips (add/remove/toggle), and a live Rule Simulator ("Test whether a sender/category/account would notify").

## Constraints

- Zero third-party Swift dependencies; pure SwiftUI + Foundation.
- Keep `SettingsView+General.swift` ≤ 650 lines (only mount `NotificationRulesSettingsCard`).
- Never bypass or regress `FocusModeController` held-notification triage.
- Full `accessibilityReduceMotion` support and Plume Atelier palette tokens.
