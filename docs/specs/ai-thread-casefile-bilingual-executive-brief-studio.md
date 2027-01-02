# AI Thread Case File Bilingual Executive Brief & Multilingual Dossier Studio

## 1. Problem & Opportunity
`ThreadCaseFileSheetView` lets users compile multi-message email threads into formal light-paper PDF, HTML, and Markdown archival dossiers—with optional PII redaction, participant roster, and attachment manifest. However, real-world executive handoffs, legal disputes, procurement audits, and cross-border project sign-offs suffer from two major gaps:
1. Exporting a 10+ message thread produces a raw chronological dump with **no executive synthesis**, **no decision/commitment ledger**, and **no stance summary**.
2. Multilingual threads remain untranslated inside the exported PDF/Markdown dossier, forcing recipients to translate messages manually before review.

This feature adds an **AI Bilingual Executive Case Brief, Inline Multilingual Turn Translator, and Cross-Language Stakeholder Handoff Studio** directly into `ThreadCaseFileSheetView`—honoring PII redaction boundaries and injecting AI executive covers and translated turns straight into the live WebKit preview and exported PDF/HTML/Markdown files.

## 2. User Experience & Capabilities

### 2.1 AI Executive Case Brief Generator (`ThreadCaseFileAiBriefDrawerView`)
- **Entry Point**: Compact Atelier sparkle toggle button (`AI Case Brief` / `AI 卷宗简报`) in `ThreadCaseFileSheetView`'s header bar.
- **Strict PII Redaction Alignment**:
  - Builds its AI input strictly from `document.entries` (already redacted when `options.redactPII == true`), guaranteeing redacted emails/phones/IDs are **never** leaked to AI when redaction is enabled, and displays a subtle "PII-Redacted Input" badge when active.
- **Controls**:
  - **Audience Preset** (`ThreadCaseFileAiAudience`): `executiveHandoff`, `legalAudit`, `vendorDispute`, `projectSignoff`.
  - **Target Language**: 7 `TranslationTargetLanguage` choices (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`).
  - **Bilingual Cover Toggle**: Optional parallel cover block showing Target Language alongside a secondary UI-locale reference translation (via `aiTranslateText`) for cross-border boardrooms/legal teams.
  - **Inject into Case File Export Toggle**: Automatically embeds the AI Executive Brief cover section into the live preview AND exported PDF / Print / HTML / Markdown dossier!
- **Structured AI Output (`ThreadCaseFileAiBrief`)**:
  - **Case Headline & Executive Narrative** (concise, high-signal overview).
  - **Chronological Key Decisions & Turning Points** (each citing `[#N]` message index, speaker, and impact).
  - **Commitments, Amounts & Deadlines Ledger** (owner, obligation, amount/deadline, `[#N]` citation).
  - **Open Risks & Unresolved Questions** (severity + concise description).
  - **Participant Stance Matrix** (participant name/role + position summary).
  - **Numeric/Date/Citation Fact Guard** (`ThreadCaseFileAiFactCheck`): Verifies that cited `[#N]` indices exist in `document.entries` and key monetary amounts / dates in the ledger trace back to source messages.
- **Caching & Glossary**:
  - Uses `TranslationGlossaryStore.shared` for domain/legal/product term consistency.
  - Caches results in SQLite KV (`casefile_ai_brief:<fnv1a>:<audience>:<lang>:<redacted>:<glossaryFp>`, 24h TTL; skips persisting demo fixtures).

### 2.2 Inline Multilingual Turn Translation (`[SEG N]` Batch Injection)
- One-click **"Translate Turns Inline"** action in the AI drawer (with Toggle to show/hide translated turn callouts in the dossier).
- Identifies selected messages whose language differs from the chosen target language, batches them with `[SEG N]` markers via `store.client.aiTranslateText` (with Glossary params & SQLite cache `casefile_ai_turns:<fnv1a>:<lang>:<redacted>:<glossaryFp>`), and injects clean light-paper **Bilingual Translation Callout Boxes** right beneath each corresponding message in the WebKit preview, PDF export, Print output, and Markdown summary!

### 2.3 Cross-Language Stakeholder Handoff Cover Email Studio (`ThreadCaseFileAiHandoffSheetView`)
- Triggered via **"Draft Handoff Email"** button inside the AI Brief drawer.
- Generates a ready-to-send cross-language cover email referencing the exported Case File title, key decisions, and open actions across 4 intents (`executive_briefing`, `legal_escalation`, `client_signoff`, `vendor_audit_followup`), 3 tones (`formal`, `concise`, `diplomatic`), and 7 target languages.
- Includes **Back-Translation Verification** (`aiTranslateText`), **Fact Guard**, editable Subject/Body, Copy, and **Open in Compose** (`store.prepareNewCompose()` + `openWindow(id: "compose")`).

### 2.4 Offline `--demo` Showcase
- Works seamlessly with `ThreadCaseFileEngine.demoSampleThread` (and any `--demo` thread), delivering realistic EN/ZH-Hans executive case briefs, translated turns, fact-guard badges, and handoff cover emails with zero network calls when AI is off in `--demo`.

## 3. Architecture & Module Boundaries
- **Pure Domain Layer (`PlumeReaderKit`, depends only on `PlumeModels`)**:
  - `ThreadCaseFileAiModels.swift`: Sendable/Codable models for audience presets, brief sections, fact check, per-message translations, handoff intents/drafts, and cache envelopes.
  - `ThreadCaseFileAiEngine.swift`: Digest builder from `ThreadCaseFileDocument` entries (respecting redaction), FNV-1a cache keys, Responses API prompt builders (with Glossary), fault-tolerant JSON parser, `[SEG N]` batch encoder/decoder, Citation & Numeric Fact Guard, and rich `--demo` fixtures.
  - `ThreadCaseFileAiL10n.swift`: Complete EN & ZH-Hans localized string tables with 100% key parity.
  - `ThreadCaseFileEngine+AiBrief.swift`: Pure extension providing `injectAiIntoHTML(baseHTML:brief:bilingualSecondary:translatedTurnsByMessageId:options:localeCode:)` and `buildAugmentedMarkdown(document:brief:bilingualSecondary:translatedTurnsByMessageId:localeCode:)` — safely HTML-escaping all AI content via `ThreadCaseFileEngine.escapeHTML` so exported PDFs stay 100% XSS-safe and print-clean without modifying `ThreadCaseFileEngine.swift`.
- **UI Layer (`PlumeReaderUI`)**:
  - `ThreadCaseFileSheetView.swift` (currently 702 lines): Keep edits strictly minimal (<= 35 lines added: `@State` hooks, header AI Brief toggle button, drawer slot, handoff sheet binding, and augmented HTML/Markdown helper call) so file stays <= 740 lines.
  - `ThreadCaseFileSheetView+AiBrief.swift`: Live Responses API calls, `[SEG N]` batch turn translation, SQLite cache reads/writes, Glossary configuration, and augmented preview/export pipeline.
  - `ThreadCaseFileAiBriefDrawerView.swift`: Compact Plume Atelier collapsible drawer displaying audience picker, language & bilingual cover toggles, inject-to-PDF toggle, inline turn translation button, structured brief tabs/sections, Fact Guard badge, and Handoff Email trigger.
  - `ThreadCaseFileAiHandoffSheetView.swift`: Dedicated 740x560 modal studio for drafting cross-language stakeholder cover emails with back-translation verification and Open in Compose.

## 4. Non-Goals & Redlines
- Do NOT touch `ThreadCaseFileEngine.swift`, `ReceiptExpenseLedger*`, `PlumeModels`, `PlumeAppCore`, or Rust crates.
- All HTML injected into Case File PDF/preview MUST pass through `ThreadCaseFileEngine.escapeHTML` (zero raw unescaped HTML, zero remote scripts/images).
- Every file strictly <= 800 lines; zero third-party packages; never write real API keys.
