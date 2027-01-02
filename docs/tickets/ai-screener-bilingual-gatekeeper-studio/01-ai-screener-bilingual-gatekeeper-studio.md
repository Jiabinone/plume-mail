# Ticket: AI Screener First-Contact Decoder & Bilingual Gatekeeper Studio (`ai-screener-bilingual-gatekeeper-studio-01`)

## Objective
Implement the **AI Screener First-Contact Decoder & Bilingual Gatekeeper Studio** per `docs/specs/ai-screener-bilingual-gatekeeper-studio.md`, upgrading `ScreenerSheetView` with batch AI first-contact decoding, inline bilingual translation of foreign unknown senders, AI verdict filtering & confirmed batch-apply, and a cross-language AI Polite Decline sheet.

## Owned Paths (Exclusive — Do Not Touch Any Other Files)
- `apple/Sources/PlumeTriageKit/ScreenerAiGatekeeperModels.swift` (new)
- `apple/Sources/PlumeTriageKit/ScreenerAiGatekeeperEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/ScreenerAiGatekeeperL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/ScreenerAiGatekeeperStripView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/ScreenerAiVerdictBadgeView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/ScreenerAiPoliteDeclineSheetView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/ScreenerSheetView+AiGatekeeper.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/ScreenerSheetView.swift` (minimal wiring, keep ≤ 660 lines)
- `apple/Sources/PlumeTriageUI/Views/ScreenerDomainGroupView.swift` (minimal wiring, keep ≤ 680 lines)

## Implementation Checklist
1. **Models & L10n (`PlumeTriageKit`)**:
   - Create `ScreenerAiGatekeeperModels.swift` with `ScreenerAiIntent`, `ScreenerAiVerdictFilter`, `ScreenerAiSenderVerdict`, `ScreenerPoliteDeclinePreset`, and `ScreenerPoliteDeclineDraft` (`Sendable`, `Codable`).
   - Create `ScreenerAiGatekeeperL10n.swift` with 100% EN / ZH-Hans key parity.
2. **Engine (`PlumeTriageKit`)**:
   - Create `ScreenerAiGatekeeperEngine.swift` implementing:
     - SQLite cache key & JSON encode/decode (`screener_ai:<sender>:<latestMsgId>:<lang>:<glossaryFp>`).
     - Language detection (`detectCandidateLanguage`), batch decode JSON prompt builder (`buildBatchDecodePrompt`, max 12 candidates per call, embedding active `TranslationGlossaryStore` entries), and resilient parser (`parseBatchDecodeResponse`).
     - Polite decline JSON prompt builder (`buildPoliteDeclinePrompt`) and parser (`parsePoliteDeclineResponse`).
     - Filtering & safe batch target partitioning (`filterCandidates`, `safeBatchTargets`).
     - Rich bilingual `--demo` fixtures (`demoVerdict`, `demoPoliteDecline`) and AI-off heuristic fallback (`heuristicFallbackVerdict`).
3. **UI Components (`PlumeTriageUI`)**:
   - Create `ScreenerAiGatekeeperStripView.swift`: "AI Decode Pending" / "Refresh" controls, verdict summary counts, AI verdict filter pills, and confirmed "Apply AI Feed/Block (N)" popover.
   - Create `ScreenerAiVerdictBadgeView.swift`: Semantic intent badge, AI recommended decision + confidence score pill, bilingual translated subject + 1-line core ask (shown cleanly when translated text differs from original), 1-line rationale, "Accept AI" quick button, and "Polite Decline" button.
   - Create `ScreenerAiPoliteDeclineSheetView.swift`: Preset selector, optional custom note, target language override (defaulting to sender's detected language), editable subject/body, Mother-Tongue Back-Translation card, Copy Reply, and "Open in Compose & Block" action (`openWindow(id: "compose")`).
   - Create `ScreenerSheetView+AiGatekeeper.swift`: Loads SQLite cache on appear/candidate change, executes batch `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLang.aiLanguageCode)` when `store.settings.ai.enabled` is true, persists per-sender verdicts to SQLite cache, and handles confirmed batch apply.
4. **Minimal Wiring**:
   - Wire `ScreenerAiGatekeeperStripView`, verdict filter, and polite decline sheet into `ScreenerSheetView.swift`.
   - Pass optional `aiVerdicts: [String: ScreenerAiSenderVerdict] = [:]` and `onAiDecline` through `ScreenerDomainGroupCard` and `ScreenerCandidateCardView` in `ScreenerDomainGroupView.swift` to render `ScreenerAiVerdictBadgeView` inline.

## Strict Fast-Dev Constraints (Zero-Compile Mode)
- **DO NOT** write unit test files or modify any test targets.
- **DO NOT** run `swift build`, `swift test`, `cargo check`, `cargo test`, or `scripts/check-file-lines.sh` in this non-verification round.
- Carefully self-verify Swift 6 concurrency (`Sendable`, `@MainActor`), imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`, `SwiftUI`), access levels (`public` in Kit, internal/`package` in UI), EN/ZH L10n symmetry, and every file ≤ 800 lines before committing.
- Never write any real API key or hardcoded secret anywhere.
