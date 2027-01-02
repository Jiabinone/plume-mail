# Spec: Reader AI Bilingual Jargon, Acronym & Domain Term Decoder Studio

## Problem Statement

Cross-border professionals routinely receive emails packed with domain acronyms, regulatory codes, and localized business jargon (`INCOTERMS FOB`, `SOC 2 Type II`, `DPA`, `MSA`, `SOW`, `L/C`, `PO`, `ARR/NRR`, `VAT reverse-charge`, `稟議書`, `検収`, `GmbH`). Even when full-email translation is enabled, opaque abbreviations often remain untranslated or get mis-expanded out of context (for example, `PO` as *Product Owner* instead of *Purchase Order*, or `CS` as *Computer Science* instead of *Customer Success*). Existing Reader tools cover idiomatic phrasing (`BilingualPhrasebook`), emotional subtext (`SubtextIntentXray`), and numeric/timezone normalization (`BilingualMetricsNormalizer`), leaving a clear gap for **in-context technical/commercial jargon & acronym decoding linked directly to the translation glossary**.

## Solution

Add a native **Reader AI Bilingual Jargon, Acronym & Domain Term Decoder Studio** mounted directly in `MessageDetailView+Toolbar.swift` (`detailActionSharing`). It combines:

1. **Zero-Latency Local Pre-Scanner**: Deterministically extracts candidate acronyms (`2–7` uppercase tokens filtered against common stop-words), slash compounds (`FOB/CIF`, `B2B/B2C`), regulatory/standard identifiers (`ISO 27001`, `SOC 2`, `GDPR`, `RFC 5322`, `IFRS`), and CJK/European corporate/trade jargon from the email subject and body, flagging ambiguous multi-meaning abbreviations (`PO`, `PM`, `CS`, `DR`, `AP`, `AR`, `SLA`, `NDA`) and checking whether each term is already locked in `TranslationGlossaryStore.shared`.
2. **Real AI Context-Aware Decoding (`ai.complete_text`)**: Calls `store.client.aiCompleteText` (`scenario: "analysis"`, `responseFormat: "json"`, `glossary: TranslationGlossaryStore.shared.rpcGlossaryParams`) to explain every detected term **in the exact context of this email**: full expansion, domain classification (`legal`, `finance`, `engineering`, `logistics`, `business`, `regional`), plain-language native explanation, email-specific implication, disambiguation note, recommended glossary translation / preserve-original rule, and a polite bilingual clarification question if a term is vague or undefined.
3. **Closed-Loop Glossary Lock & Clarification Reply**:
   - **One-click "Lock to Glossary"** per term (and **"Lock All Unlocked"**) persists directly via `TranslationGlossaryStore.shared.addEntry(source:target:preserveOriginal:note:)` so future translations immediately honor the decoded terminology.
   - **One-click "Ask Sender to Clarify"** opens Compose via `store.prepareReply(detail:replyAll:false)` pre-filled with selected clarification questions in the sender's language alongside native back-translation reference.
   - **One-click "Copy Bilingual Cheat-Sheet (Markdown)"** exports a clean reference table.
4. **Session Cache & Rich `--demo` Mode**: Caches reports by `(messageId, outputLocaleCode)` for instant reopening; `--demo` renders a rich cross-border enterprise email jargon decode (`SOC 2 Type II`, `DPA`, `FOB Shenzhen`, `PO`, `Net 45`, `SLA 99.95%`) with live domain filter pills, keyword search, glossary locking, and clarification reply wiring.

## Non-Goals & Guardrails

- Zero third-party Swift dependencies; pure SwiftUI + Foundation (`PlumeReaderKit` / `PlumeReaderUI`).
- Never modify `MessageDetailView+Translation.swift` or Rust crates (occupied by concurrent tracks).
- Every `.swift` file stays strictly `<= 800` lines with 100% EN / `zh-Hans` localization key parity.
