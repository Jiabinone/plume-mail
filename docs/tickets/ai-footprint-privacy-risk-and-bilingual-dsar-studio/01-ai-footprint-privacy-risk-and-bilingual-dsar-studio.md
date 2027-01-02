# Ticket: AI Service Footprint Privacy Risk Auditor & Bilingual DSAR Studio

- **ID**: `ai-footprint-privacy-risk-and-bilingual-dsar-studio-01`
- **Spec**: `docs/specs/ai-footprint-privacy-risk-and-bilingual-dsar-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strict)
Create or edit ONLY these files:
- `apple/Sources/PlumePrivacyKit/ServiceFootprintAiModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/ServiceFootprintAiL10n.swift` (new)
- `apple/Sources/PlumePrivacyKit/ServiceFootprintAiEngine.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAtlasSheetView.swift` (edit — keep ≤ 775 lines)
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAtlasSheetView+AiDsar.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAiRiskCardView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAiDsarSheetView.swift` (new)

Do NOT touch `PlumeModels`, `PlumeApp`, `PlumeAppCore`, or any Rust crate.

## Implementation Requirements
1. **Models & L10n (`PlumePrivacyKit`)**:
   - Create `ServiceFootprintAiModels.swift` (`public`, `Sendable`, `Codable` where cached): `FootprintAiRiskLevel`, `FootprintJurisdiction`, `FootprintDsarRequestKind`, `ServiceFootprintAiServiceAssessment`, `ServiceFootprintAiAuditReport`, `ServiceFootprintAiDsarDraft`.
   - Create `ServiceFootprintAiL10n.swift` with complete EN and `zh-Hans` strings (`footprint_ai.*`) and exact 1:1 key parity.
2. **Engine (`ServiceFootprintAiEngine.swift`)**:
   - Deterministic cache key (`footprint_ai:<fnv1a>:<lang>`) + JSON encode/decode helpers for SQLite `translation.cache_get`/`cache_set`.
   - Service portfolio digest serializer (up to 24 services + alias concentration stats), Responses API risk audit prompt builder & tolerant JSON parser.
   - Cross-language DSAR legal letter prompt builder (`erasureDeletion`, `dataPortability`, `marketingOptOut`, `aliasMigration` × `auto`/`gdpr`/`ccpa`/`pipl`/`appi` × target language), tolerant response parser, recipient email suggester (`privacy@<domain>`), deterministic `verifyIdentityFacts(...)` checking registered alias & service domain verbatim, Markdown report exporter, and rich EN/ZH `--demo` & local heuristic fallback builders.
3. **Host Sheet Wiring (`ServiceFootprintAtlasSheetView.swift` + `+AiDsar.swift`)**:
   - Add `@Environment(\.openSettings)` and `@Environment(\.openWindow)` (same pattern as `ContactsDirectorySheetView`).
   - Add header ✨ "AI Risk Audit" toggle button, collapsible `aiRiskAuditCardSlot`, inline AI risk pill + rationale caption + ✨ "AI DSAR" button on `serviceRowCard`, and `.sheet(item: $activeDsarRecord)`.
   - Keep `ServiceFootprintAtlasSheetView.swift` safely ≤ 775 lines (move helper formatting/export methods into `+AiDsar.swift` if needed so `ServiceFootprintAtlasSheetView.swift` stays lean).
   - Wire SQLite caching (`store.client.getTranslationCache`/`setTranslationCache`) and live Responses API calls (`store.client.aiDraftReply` with valid anchor `messageId` resolved from discovered records or `store.messages.first?.id`).
4. **Risk Audit Card & DSAR Letter Studio (`PlumePrivacyUI`)**:
   - `ServiceFootprintAiRiskCardView.swift`: exposure score pill, bilingual executive brief, risk filter pills, explicit-confirmation safe batch-mark button for AI-recommended `close`/`migrate` domains, Copy Markdown, Refresh, and AI Settings CTA when AI is disabled outside demo.
   - `ServiceFootprintAiDsarSheetView.swift`: 780×580 sheet with DSAR request-kind chips, jurisdiction picker, target language picker, registered alias picker, editable recipient email (`privacy@<domain>`), Generate / Regenerate, side-by-side Formal Letter + Back-Translation Verification (`store.client.aiTranslateText`), Identity Fact Guard status pill, Copy Letter, and "Open in Compose" (`store.prepareNewCompose()` + prefill `to`, `subject`, `body` + `openWindow(id: "compose")`).

## Fast-Dev Zero-Compile Delivery Contract
- **Do NOT write unit tests** and **do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** (verification is batched in the consolidated verification round).
- Manually inspect imports, Swift 6 `Sendable`/`@MainActor`/access levels, `wc -l` on every touched file (strictly ≤ 800 lines), and 1:1 EN/`zh-Hans` L10n key symmetry before committing.
- Never hardcode any API key or secret.
