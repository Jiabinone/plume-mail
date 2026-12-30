# Local Structured Entity Extraction Cards (Bills, Parcels & Travel)

## Problem Statement

Heavy email users receive dozens of transactional messages every week—payment receipts, cloud invoices, parcel shipping notifications, and flight or high-speed train confirmations. While Plume already surfaces OTP verification codes and `.ics` calendar invitations as structured cards, users still have to scan dense HTML or plain-text email bodies to locate a billing amount, invoice number, courier tracking number, or flight/train booking code (PNR). Sending every transactional email to a cloud LLM for extraction adds latency, costs tokens, and risks exposing financial or travel PII.

## Solution

Build a **100% local, zero-token, deterministic Structured Entity Extractor** in Swift (`PlumeModels`) paired with a crisp Atelier-styled **Structured Entity Summary Card** (`PlumeApp`) rendered above the email body in the reading pane:

- Automatically extracts structured metadata from both English and Simplified Chinese emails across three high-frequency transactional domains:
  1. **Bills & Invoices**: merchant/issuer, formatted amount & currency (`$`, `¥`, `€`, `£`, `USD`, `CNY`, `RMB`, `EUR`), invoice/receipt number, payment/due date, and status (`Paid` / `Due`).
  2. **Parcels & Logistics**: courier/carrier (SF Express 顺丰, JD 京东物流, ZTO/YTO/STO, Cainiao, UPS, FedEx, DHL, USPS, Amazon), tracking number, shipment status (`Shipped` / `In Transit` / `Out for Delivery` / `Delivered`), and ETA if present.
  3. **Travel (Flights & Trains)**: flight number (e.g. `CA985`, `UA857`) or China high-speed rail number (`G123`, `D301`), route (`PEK → SFO`, `上海虹桥 → 北京南`), departure date/time, and confirmation/PNR code.
- Renders a compact, scannable native macOS card in `MessageDetailView` (with category icon, subtle accent tint, key-value fields, one-click Copy buttons for tracking numbers / PNR / invoice numbers / amounts with instant "Copied" feedback, and a persisted preference toggle to collapse or hide smart cards).
- Works immediately out of the box in `--demo` mode on existing demo transactional emails (e.g., Stripe receipt & CloudOps renewal quote) with full EN/ZH localization.

## User Stories

1. As a user opening a Stripe receipt or cloud invoice email, I want to immediately see a compact Bill Summary Card at the top of the email showing the merchant, amount paid/due, invoice number, and status, so that I don't have to hunt through the body.
2. As a user filing expense reports, I want a one-click Copy button next to the invoice number and billing amount on the Bill Card, so that I can paste them into my finance tool in one second.
3. As a user receiving a package shipping notification from SF Express, JD, UPS, FedEx, or DHL, I want a Parcel Card showing the carrier, tracking number, and delivery status, with one-click tracking number copy.
4. As a traveler opening a flight or high-speed train confirmation email, I want a Travel Card showing the flight/train number, route, departure date/time, and booking PNR code with one-click copy.
5. As a privacy-conscious user, I want all entity extraction to run 100% locally and deterministically with zero external network calls or LLM token usage.
6. As a user reading normal personal conversations, newsletters, or marketing blasts, I want the extractor to stay completely silent (zero false-positive cards cluttering my reading pane).
7. As a user who prefers a minimalist reading pane, I want to collapse or toggle smart entity cards cleanly and have my preference persisted across app launches.
8. As a bilingual user, I want every card header, field label, status pill, and "Copied" confirmation to render naturally in both English (`en`) and Simplified Chinese (`zh-Hans`).

## Implementation Decisions

- **Pure-Swift Deterministic Extractor (`apple/Sources/PlumeModels/StructuredEntityExtractor.swift`)**:
  - Zero third-party dependencies (`Foundation` regex/NSRegularExpression + deterministic heuristics).
  - Input: message subject, sender name/address, and plain-text body (with fallback HTML-tag stripping if plain text is absent).
  - Strict signal gating to prevent false positives:
    - **Bill**: requires a currency+amount match AND at least one billing/receipt/invoice keyword (EN or ZH, e.g. `invoice`, `receipt`, `amount paid`, `total due`, `账单`, `发票`, `实付`, `应付金额`).
    - **Parcel**: requires a recognized carrier/logistics keyword (EN or ZH) AND a valid tracking number pattern (rejecting bare dates/phone numbers/zip codes).
    - **Travel**: requires a flight/train code + travel context keyword (`flight`, `boarding`, `itinerary`, `PNR`, `航班`, `登机`, `车次`, `行程单`, `检票`).
  - Self-contained bilingual localization helper (`StructuredEntityL10n`) keyed by `localeCode` (`en` / `zh-Hans`) so all labels stay cleanly encapsulated with guaranteed EN/ZH parity.
  - Persisted `StructuredEntityPreferences` (`UserDefaults` backed: `isEnabled`, `isCollapsed`) for user control.
- **Native Atelier Card UI (`apple/Sources/PlumeApp/Views/StructuredEntityCardView.swift`)**:
  - Uses existing Plume design tokens (`plumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeGlassCard`, `PlumeMotion`) to match `CalendarInviteCardView` visual harmony.
  - Supports light and dark appearance seamlessly, with keyboard/accessibility labels and subtle copy-confirmation feedback.
- **Reading Pane Integration (`apple/Sources/PlumeApp/Views/MessageDetailView.swift`)**:
  - Extracts entities for the active message detail and mounts `StructuredEntityCardView` above the message body when non-empty and enabled.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeAppTests/StructuredEntityExtractorTests.swift`)**:
  - Test EN & ZH bills/receipts (including the exact `--demo` Stripe receipt format).
  - Test EN & ZH parcel notifications (SF Express, JD, UPS, FedEx, DHL).
  - Test EN & ZH flight & high-speed train itineraries (route, PNR, flight/train #).
  - Test negative cases (ordinary chat emails, newsletters, OTP codes, phishing alerts) to ensure zero false positives.
  - Test preference persistence and 100% EN/ZH bilingual label coverage.
- **Visual QA**:
  - Verify via Zero-Hijack macOS UI capture in `--demo` mode on the Stripe receipt email in both dark and light appearances, gated by `decision-gate` (`ui-qa`).

## Out of Scope

- Cloud LLM fallback extraction or live carrier tracking HTTP API lookups (strictly offline & privacy-preserving).
- Calendar event `.ics` parsing (already handled by `CalendarInviteCardView`).
- OTP verification code extraction (already handled by `otp.rs` and OTP banner).

## Further Notes

- Keeping extraction deterministic and local ensures sub-millisecond rendering when stepping through messages with `j`/`k` keys.
