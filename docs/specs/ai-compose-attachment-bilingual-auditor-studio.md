# Compose Attachment Package AI Bilingual Pre-Send Auditor, Missing-Reference Guard & Cover-Note Studio

## 1. Problem & User Value
Cross-language email senders frequently hit three costly mistakes right before clicking Send on messages with attachments:
1. **Multilingual Missing-Attachment / Unmatched Deliverable References**: The body says "见附件 / 详见报价单 / attached please find / 添付ファイルをご確認ください / siehe Anhang", yet a promised file is missing or its filename does not correspond to what was promised.
2. **Unlocalized or Embarrassing Internal Filenames**: Sending `最终版_v3_修改2_内部.pdf` or `Q1_Pricing_DRAFT_confidential.xlsx` to international clients creates encoding friction, reveals internal draft history, or leaks sensitivity cues.
3. **Missing Recipient-Language Deliverable Manifest**: Recipients in another language receive 3–5 cryptic files without a clear bilingual cover list summarizing each file's role, expected review action, and exact file reference.

`ComposeAttachmentBudgetBarView` already audits byte budgets, sensitive extensions, EXIF, watermarks, and PDF password leaks, but lacks semantic cross-language inspection and AI-generated multilingual cover notes. This feature adds a zero-third-party-dependency **AI Bilingual Attachment Auditor & Cover-Note Studio** integrated seamlessly into the compose attachment bar.

## 2. Core Capabilities

### 2.1 Deterministic + AI Hybrid Pre-Send Package Audit (`ComposeAttachmentAiAuditorEngine`)
- **Inputs**: `attachments: [ComposeAttachment]`, `composeSubject: String`, `composeBody: String`, `recipientHint: String?`, `budgetReport: ComposeAttachmentBudgetReport`, privacy/security flags (watermarked, PDF-encrypted, EXIF-cleaned), and active `TranslationGlossaryStore` entries.
- **Deterministic Instant Findings** (zero latency, runs locally on every open/refresh):
  - **Missing-Attachment / Unmatched Reference Check**: Detects multilingual attachment intent phrases (`zh-Hans`, `en`, `ja`, `de`, `fr`, `ko`, `es`) and deliverable keywords (`invoice/发票`, `contract/合同`, `proposal/报价单`, `deck/PPT`, `schedule/日程`) vs. attached filenames.
  - **Filename Localization & Hygiene Audit**: Flags internal markers (`draft`, `final_final`, `内部`, `修改`, `副本`, `v2_new`), non-ASCII filenames when recipient/draft language is Latin-script (or vice versa), overly long/space-heavy names, and duplicate stems.
  - **Security & Size Readiness**: Surfaces unencrypted confidential PDFs, uncleaned photos with EXIF risk, unwatermarked external proposals, and >10 MB / >20 MB provider-limit advisories.
  - **Readiness Score (0–100)** & Status Pill (`Ready` / `Polish Recommended` / `Action Required`).

### 2.2 AI Bilingual Attachment Manifest & Executive Cover-Note Studio
- **Live Streaming via Responses API (`/responses`)**:
  - Uses `store.client.aiPolishTextStream` (or structured prompt routed through existing streaming RPC) with `<thinking>` reasoning extraction (`AiReasoningStreamParser`) shown in a collapsible reasoning disclosure.
  - Persists 6-hour FNV-1a keyed cache via `store.client.getTranslationCache` / `setTranslationCache` (`compose_attachment_ai_v1:<hash>`).
  - Gracefully falls back to high-fidelity deterministic bilingual synthesis when offline or in `--demo` mode (so `--demo` with `PLUME_DEMO_ATTACHMENTS=budget` works immediately without API credentials).
- **Controls**:
  - Target Recipient Language selector (`Auto`, `en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`).
  - Cover-Note Tone selector (`Executive`, `Client-Friendly`, `Legal & Formal`, `Concise`).
  - Glossary Lock toggle (injects matching terms from `TranslationGlossaryStore.shared` into prompt & verifies preservation).
- **Structured Output**:
  - **Per-File Bilingual Breakdown**: Original filename, suggested clean international filename, recipient-language 1-line summary, sender-language back-translation, and risk tags.
  - **Deliverable Cover Note (Target Language) + Side-by-Side Back-Translation**: Polished bulleted/numbered attachment manifest ready to paste into the email body.
  - **Deterministic Fact & Filename Fidelity Guard**: Verifies every attached filename (or suggested display name), file count, and key numeric tokens/sizes referenced in the cover note match the actual attachment list.

### 2.3 One-Click Compose Loop
- **Insert Cover Note into Draft**: Appends (or inserts cleanly with blank-line separation) the target-language or bilingual cover note directly into `store.composeState.body` via `onInsertCoverNote` callback wired from `ComposeWindowView+Toolbar.swift`.
- **Copy Actions**: Copy Target Cover Note, Copy Bilingual Manifest, Copy Rename Checklist (Markdown).
- **Inline Collapsible AI Drawer**: Compact expandable strip directly below the attachment pills inside `ComposeAttachmentBudgetBarView`, showing readiness badge, top finding, and quick button to launch the full `ComposeAttachmentAiStudioSheetView`.

## 3. Architecture & File Hygiene
- **Zero third-party dependencies**; pure Swift 6 + SwiftUI + `NaturalLanguage`.
- **Strict File-Size Redlines (≤ 800 lines)**:
  - `ComposeAttachmentBudgetBarView.swift` is currently 709 lines — keep edits minimal (≤ 30 lines: optional `store: AppStore? = nil`, `onInsertCoverNote: ((String) -> Void)? = nil`, 2 `@State` toggles, trigger chip call, drawer placement, `.sheet` modifier) and place all AI wiring/helpers into `ComposeAttachmentBudgetBarView+AiAuditor.swift`.
  - New files split cleanly across `PlumeComposeKit` (Models, L10n, Engine) and `PlumeComposeUI` (Extension, Drawer, Studio Sheet).
- **EN/ZH Full Localization Parity**: Every UI label, badge, risk description, and prompt/fallback copy lives in `ComposeAttachmentAiAuditorL10n.swift` with 100% key parity between `en` and `zh-Hans`.
- **Demo Mode Isolation**: Full deterministic demo fixtures work seamlessly with `--demo` and `PLUME_DEMO_ATTACHMENTS=budget` without mutating user defaults or real drafts.
