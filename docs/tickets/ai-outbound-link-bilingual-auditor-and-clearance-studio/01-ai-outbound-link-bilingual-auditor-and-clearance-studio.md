# Ticket: Outbound Link AI Bilingual Destination Auditor, Tracker-Param Decoder & Safe-Click Clearance Studio (`ai-outbound-link-bilingual-auditor-and-clearance-studio-01`)

## Objective
Add an AI-powered, zero-network bilingual destination auditor, tracking/PII query-parameter decoder, and cross-language sender verification studio to Plume Mail's Reader Outbound Link Inspector (`MessageLinkInspectorPopoverView`), wired cleanly from `MessageDetailView+Outline.swift`.

## Fast Zero-Compile Mode Notice (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Focus on producing clean, idiomatic, Swift 6 concurrency-safe (`Sendable`, `@MainActor`), directly compilable production code with ≤ 800 lines per file, complete EN/ZH localization parity, and rich `--demo` data.

## Owned Paths (Strict — Do Not Touch Files Outside This List)
1. `apple/Sources/PlumeReaderKit/LinkInspectorAiModels.swift` (new)
2. `apple/Sources/PlumeReaderKit/LinkInspectorAiL10n.swift` (new)
3. `apple/Sources/PlumeReaderKit/LinkInspectorAiEngine.swift` (new)
4. `apple/Sources/PlumeReaderUI/Views/LinkInspectorAiDrawerView.swift` (new)
5. `apple/Sources/PlumeReaderUI/Views/LinkInspectorAiAuditSheetView.swift` (new)
6. `apple/Sources/PlumeReaderUI/Views/MessageLinkInspectorPopoverView+AiAuditor.swift` (new)
7. `apple/Sources/PlumeReaderUI/Views/MessageLinkInspectorPopoverView.swift` (minimal hook ≤ 25 lines)
8. `apple/Sources/PlumeApp/Views/MessageDetailView+Outline.swift` (minimal hook ≤ 12 lines)
9. `docs/specs/ai-outbound-link-bilingual-auditor-and-clearance-studio.md`
10. `docs/tickets/ai-outbound-link-bilingual-auditor-and-clearance-studio/01-ai-outbound-link-bilingual-auditor-and-clearance-studio.md`

## Implementation Checklist

### 1. `PlumeReaderKit` (depends ONLY on `PlumeModels` & Foundation/`NaturalLanguage`)
- **`LinkInspectorAiModels.swift`**:
  - Define `LinkClearanceVerdict` (`safe`, `verifyFirst`, `suspicious`, `doNotClick`), `LinkPiiExposureKind` (`emailHashOrLiteral`, `campaignTracker`, `sessionOrAuthToken`, `nestedRedirect`, `userIdentifier`), `LinkLocalForensicSignal`, `LinkAiItemAudit`, `LinkAuditBilingualReport`, `LinkVerificationReplyTone` (`politeVendorCheck`, `securityEscalation`, `conciseConfirm`), `LinkVerificationDraftResult`, `LinkFactGuardReport`, and `LinkInspectorAiCacheEnvelope`.
  - All public types must conform to `Sendable` (and `Codable`, `Equatable`, `Identifiable` where appropriate).
- **`LinkInspectorAiL10n.swift`**:
  - Implement `LinkInspectorAiL10n.string(_:localeCode:)` and `format(_:localeCode:_:)` with full EN & ZH-Hans parity for verdicts, PII exposure kinds, safe alternatives, verification reply tones, defang badges, Fact Guard status, buttons, and error/empty states.
- **`LinkInspectorAiEngine.swift`**:
  - **Zero-network local forensics** `buildLocalBaselineReport(summary:subject:senderAddress:bodyExcerpt:localeCode:)`:
    - Inspects every `InspectedOutboundLink` in `summary.links` (capped at top 25 prioritized by risk severity): extracts URL query items, identifies nested redirect params (`redirect`, `url`, `next`, `continue`, `return_to`, `target`, `dest`), classifies PII/tracker query leaks, flags sender-domain vs. target-host mismatches, flags credential/billing path patterns (`/login`, `/oauth`, `/verify`, `/reset`, `/billing`, `/invoice`), detects Punycode/shorteners/HTTP.
    - Provides `defangUrl(_:)` (`https://` → `hxxps://`, `.` in host → `[.]`) so verification replies and security reports never leak clickable malicious links.
    - Detects email language via `NLLanguageRecognizer` for auto-matching sender verification replies.
  - **Live AI prompt builders & parsers**:
    - `buildAuditPrompt(...)` producing compact structured JSON request for per-link clearance verdict, intent summary, mismatch analysis, query-param privacy summary, and safe alternative guidance.
    - `parseAuditResponse(_:fallback:targetLanguage:)` resiliently extracting JSON (stripping code fences) and merging with local baseline.
    - `buildVerificationReplyPrompt(...)` instructing AI to write a polite out-of-band link verification reply using ONLY defanged host references.
    - `verifyFactGuard(sourceContext:generatedReply:glossary:)` verifying domain names, invoice/order numbers, monetary amounts, and active glossary terms.
  - **SQLite KV cache helpers** (`link_audit_ai_v1:<fnv1a64>`, 6h TTL; never caches demo or fallback).
  - **Markdown bilingual security report exporter** & rich `--demo` multilingual fixtures.

### 2. `PlumeReaderUI` (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`)
- **`LinkInspectorAiDrawerView.swift`** (`package struct`):
  - Compact Atelier inline card inside `MessageLinkInspectorPopoverView` displaying overall `LinkClearanceVerdict` badge, risky/tracked link counts, top forensic finding, and **"Open AI Link Auditor"** button.
- **`LinkInspectorAiAuditSheetView.swift`** (`package struct`, ~780x620 Atelier sheet):
  - Top summary bar with overall clearance verdict, zero-network privacy badge, target translation language picker (`TranslationTargetLanguage`), side-by-side bilingual toggle, Refresh Live AI button, and **Copy Bilingual Report (Markdown)** button.
  - Scrollable per-link forensic cards showing anchor text vs. real destination host (defanged when suspicious/doNotClick), clearance badge, PII/tracker query-param exposure pills, bilingual destination & risk explanation, safe alternative action callout, and one-click Copy Clean URL (disabled/guarded with confirmation for `doNotClick`).
  - Bottom collapsible **Cross-Language Sender Verification Reply Lab**: tone selector (`Polite Vendor Check` / `Security Escalation` / `Concise Confirm`), recipient language picker (auto-detected), glossary badge (`TranslationGlossaryStore.shared.entries`), live AI draft (`store.client.aiDraftReply` + `store.client.aiTranslateText` for glossary-locked translation & back-translation into UI language), Fact Guard audit pill, side-by-side back-translation card, and one-click **Open in Compose** / **Copy Verification Reply**.
  - Persists live AI audits via `store.client.getTranslationCache` / `setTranslationCache`.
- **`MessageLinkInspectorPopoverView+AiAuditor.swift`**:
  - Extension implementing `aiAuditorTriggerPill`, `aiAuditorInlineDrawer`, and `.sheet(isPresented: $showAiAuditorSheet)` presenting `LinkInspectorAiAuditSheetView`.
- **`MessageLinkInspectorPopoverView.swift`** (currently 500 lines — keep total ≤ 530 lines):
  - Add defaulted properties (`package var store: AppStore? = nil`, `package var messageId: String = ""`, `package var senderAddress: String = ""`, `package var bodyExcerpt: String = ""`, `package var onOpenVerificationCompose: ((String, String) -> Void)? = nil`) with backwards-compatible `package init`, internal `@State var showAiAuditorDrawer: Bool = false`, `@State var showAiAuditorSheet: Bool = false`, and mount `aiAuditorTriggerPill` in `headerSection` + `aiAuditorInlineDrawer` above `contentSection` + sheet modifier.

### 3. `PlumeApp` Minimal Wiring
- **`MessageDetailView+Outline.swift`** (currently 264 lines — keep total ≤ 280 lines):
  - Update the `MessageLinkInspectorPopoverView(...)` call site to pass `store: store`, `messageId: detail.summary.id`, `senderAddress: detail.summary.from.address`, `bodyExcerpt: String(detail.textBody.prefix(2000))`, and `onOpenVerificationCompose: { subject, body in ... }` (populates `store.composeState` as a threaded reply to `detail.summary.from.address` with account signature and opens the `"compose"` window).

## Verification Criteria (Verified in Next Batch QA Round)
- Clean Swift 6 compilation with zero warnings and zero third-party packages.
- All files strictly ≤ 800 lines.
- Full EN & ZH-Hans localization parity.
- Zero external HTTP requests made to any inspected URL.
- In `--demo --view unified_inbox`, opening the Link Inspector popover reveals the AI Link Auditor strip & full bilingual forensic/verification sheet immediately; in live mode, invokes real daemon AI RPCs with Responses API & SQLite KV cache.
