# 01: Local Structured Entity Extraction Cards (Bills, Parcels & Travel)

**What to build:** End-to-end local, zero-token Structured Entity Extraction (Bills/Invoices, Parcels/Logistics, Flights/Trains) in `PlumeModels` with persisted user preferences and a native macOS Atelier summary card rendered in `MessageDetailView` with one-click copy actions, full EN/ZH localization, and immediate `--demo` showcase.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Pure-Swift `StructuredEntityExtractor` deterministically extracts EN & ZH bills/receipts (merchant, amount/currency, invoice #, status), parcels (carrier, tracking #, status), and travel itineraries (flight/train #, route, date, PNR) with strict false-positive suppression.
- [ ] `StructuredEntityPreferences` persists user enable/collapse state via `UserDefaults` with sensible defaults.
- [ ] `StructuredEntityCardView` renders a compact, Atelier-styled card in `MessageDetailView` with one-click copy buttons (invoice #, amount, tracking #, PNR) and instant "Copied" feedback, matching dark and light themes cleanly.
- [ ] All card labels, statuses, and tooltips support both `en` and `zh-Hans` with 100% parity verified by unit tests.
- [ ] Works immediately in `--demo` mode on existing demo receipt/invoice messages without external network calls.
- [ ] Swift unit tests and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass.
