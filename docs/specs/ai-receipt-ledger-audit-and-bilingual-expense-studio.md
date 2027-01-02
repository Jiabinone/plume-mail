# Receipt & Expense Ledger AI Multi-Currency Auditor & Bilingual Reimbursement Studio

## 1. Problem & Opportunity
`ReceiptExpenseLedgerSheetView` aggregates emailed invoices and receipts with period/category filtering, inline overrides, and CSV/ZIP export. For international travelers, founders, freelancers, and cross-border finance teams, emailed receipts arrive in multiple currencies (`USD`, `JPY`, `EUR`, `GBP`, `CNY`, `HKD`) and foreign languages (Japanese Shinkansen/ANA receipts, European VAT invoices, US SaaS bills). Users still manually inspect rows for duplicates, missing amounts/tax fields, misclassified categories, translate foreign vendor descriptions for local accounting, and write bilingual reimbursement cover emails to finance or clients.

This feature adds an **AI Multi-Currency Receipt Auditor & Bilingual Reimbursement Studio** directly inside `ReceiptExpenseLedgerSheetView`, powered by Plume Mail's Responses API (`/responses`) RPCs, persistent SQLite caching (`translation.cache_get` / `translation.cache_set`), and rich offline `--demo` fixtures.

## 2. Core User Capabilities
1. **AI Multi-Currency Audit & Smart Categorization Drawer (Inline Collapsible Panel)**:
   - Triggered from a compact **AI Audit** button in `ReceiptExpenseLedgerSheetView`'s header bar.
   - Supports choosing reporting language across all 7 `TranslationTargetLanguage` values (`zhHans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), defaulting to the current UI language.
   - Scans the currently filtered/included `ReceiptLedgerEntry` rows and produces a structured `ReceiptLedgerAiAuditReport`:
     - **Audit Health Score & Executive Bilingual Summary**: Total included items, multi-currency totals summary, tax-readiness indicator, and 2–3 sentence plain-language summary.
     - **Anomaly & Compliance Flags**: Detects potential duplicate charges (same vendor + similar amount/date), missing amounts (`amount == nil`), currency/vendor mismatches, and missing invoice/VAT evidence — with severity (`warning` / `attention` / `info`) and actionable guidance.
     - **AI Category Reclassification Suggestions**: Suggests better `ExpenseCategory` mappings with plain-language bilingual reasoning and a **one-click "Apply Category" / "Apply All Suggestions"** action that writes directly through the existing `ReceiptLedgerOverrideStore` and immediately updates the ledger!
     - **Bilingual Line-Item Descriptions**: Translates/normalizes foreign-language receipt subjects & vendor descriptions into crisp accounting-ready line items in the chosen reporting language (e.g., `ANA 航空 羽田-旧金山 商务舱机票` / `AWS Cloud Services — March Compute`).
     - **SQLite Persistent Cache**: Keyed by `receipt_ledger_ai:<period>:<category>:<targetLang>:<entriesFingerprint>` via `store.client.getTranslationCache` / `setTranslationCache`, with one-click Refresh.
2. **Bilingual Reimbursement Cover Email & Finance Memo Studio (Dedicated Sheet)**:
   - Launchable directly from the AI Audit Drawer (`Draft Reimbursement` / `生成双语报销函`).
   - Supports 3 reimbursement/submission templates:
     - `financeReimbursement` (Submit Expense Claim to Finance / HR)
     - `clientPassThrough` (Bill Reimbursable Expenses to Client)
     - `accountantTaxPack` (Quarterly Tax / Bookkeeping Summary for Accountant)
   - Supports selecting recipient language (7 `TranslationTargetLanguage` options) and tone (`formal`, `concise`, `friendly`), plus optional recipient email/name and cost-center/project code field.
   - Generates:
     - **Target-Language Cover Email Subject & Body** (including structured itemized multi-currency expense table in plain text/Markdown),
     - **Native-Language Back-Translation Verification** (side-by-side check before sending),
     - **Multi-Currency Numeric Fidelity Guard** (deterministic verifier checking that every currency total, receipt count, and key amount from the active `ReceiptLedgerSummary` is preserved faithfully in the generated email).
   - One-click actions: **Open in Compose** (`store.prepareNewCompose()` prefilled with recipient, subject, body with `ComposeSignatureHelper.applyInitialSignature`, and `store.composeState.suggestedTranslateLanguage`), **Copy Bilingual Expense Memo (Markdown)**, and **Copy Email**.

## 3. Architecture & File Hygiene
- **Strictly Disjoint from `RenewalRadarSheetView`**: Does not modify `RenewalRadarSheetView.swift` or any `RenewalAiStudio*` file.
- **Zero Rust / Zero PlumeAppCore changes**: Reuses `store.client.aiDraftReply` (anchored on the first ledger entry's `messageId` or `store.messages.first?.id`), falling back to `store.client.aiTranslateText`, plus `translation.cache_get` / `translation.cache_set`.
- **Module Boundaries**: `PlumeReaderKit` depends only on `PlumeModels`; `PlumeReaderUI` depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`.
- **File-size redline compliance (`<= 800` lines)**: `ReceiptExpenseLedgerSheetView.swift` is 730 lines; keep edits in `ReceiptExpenseLedgerSheetView.swift` minimal (~35–45 lines net, keeping it strictly `<= 785` lines) and place all orchestration, caching, and override-application helpers in `ReceiptExpenseLedgerSheetView+AiAudit.swift`. Every new file strictly `<= 750` lines.
- **Offline `--demo` & AI-Disabled Behavior**:
  - In `--demo` mode, returns rich bilingual audit flags, category suggestions, translated vendor line-items, and bilingual reimbursement drafts tailored to the actual filtered ledger entries.
  - Outside `--demo` mode when `!store.settings.ai.enabled`, computes deterministic local anomaly detection (duplicates, missing amounts, currency summary) + shows an inline CTA button navigating to `store.selectedSettingsTab = .ai`.

## 4. Localization & Visual Craft
- 100% EN / ZH-Hans parity in `ReceiptLedgerAiL10n.swift`.
- Native macOS Atelier surfaces, monospaced financial figures, crisp severity/category pills, adaptive Light/Dark contrast, and reduced-motion transitions.
