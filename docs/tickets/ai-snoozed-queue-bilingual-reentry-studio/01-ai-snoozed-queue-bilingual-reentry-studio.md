# Ticket: ai-snoozed-queue-bilingual-reentry-studio-01

## Objective

Implement the **AI Snoozed Queue Wake-Up Strategist & Bilingual Re-Entry Studio** across `PlumeTriageKit`, `PlumeTriageUI`, and `PlumeApp` (`SnoozedQueueBarView` + `SmartSnoozePaletteView`), following `docs/specs/ai-snoozed-queue-bilingual-reentry-studio.md`.

## Owned Paths (Strict — Do Not Modify Any Other Files)

- Create: `apple/Sources/PlumeTriageKit/SnoozedAiReentryModels.swift`
- Create: `apple/Sources/PlumeTriageKit/SnoozedAiReentryL10n.swift`
- Create: `apple/Sources/PlumeTriageKit/SnoozedAiReentryEngine.swift`
- Create: `apple/Sources/PlumeTriageUI/Views/SnoozedAiReentryDrawerView.swift`
- Create: `apple/Sources/PlumeTriageUI/Views/SnoozedAiReentrySheetView.swift`
- Modify: `apple/Sources/PlumeTriageUI/Views/SmartSnoozePaletteView.swift` (keep slim hook ≤ 25 lines)
- Create: `apple/Sources/PlumeTriageUI/Views/SmartSnoozePaletteView+AiWakeHint.swift`
- Modify: `apple/Sources/PlumeApp/Views/SnoozedQueueBarView.swift` (keep slim hook & wire sheet)
- Create: `apple/Sources/PlumeApp/Views/SnoozedQueueBarView+AiReentry.swift`
- Docs (pre-managed): `docs/specs/ai-snoozed-queue-bilingual-reentry-studio.md`, `docs/tickets/ai-snoozed-queue-bilingual-reentry-studio/01-ai-snoozed-queue-bilingual-reentry-studio.md`

## Implementation Checklist

1. **Models (`PlumeTriageKit/SnoozedAiReentryModels.swift`)**:
   - Define `Sendable`, `Codable`, `Equatable` types for:
     - `SnoozedWakeVerdict` (`.wakeEarly`, `.onTrack`, `.safeToDefer`)
     - `SnoozedReentryIntent` (`.pickBackUp`, `.confirmDeliverable`, `.politeExtension`, `.closeLoop`)
     - `SnoozedReentryTone` (`.executive`, `.warm`, `.diplomatic`)
     - `SnoozedAiAuditItem` (messageId, subject, senderDisplay, detectedLanguage, currentWakeTs, suggestedWakeTs, verdict, embeddedDeadlineLabel, rationaleSource, rationaleTranslated, confidenceScore)
     - `SnoozedAiQueueAuditResult` (items, executiveSummarySource, executiveSummaryTranslated, driftRiskCount, usedLiveAi, generatedAt)
     - `SnoozedAiFactGuardReport` (checkedCount, preservedCount, missingTokens, isClean)
     - `SnoozedAiReentryDraftResult` (messageId, sourceLanguage, targetLanguage, intent, tone, contextSummaryBilingual, keyFacts, nextStepBilingual, replySubject, replyBody, backTranslationBody, factGuard, appliedGlossaryCount, usedLiveAi, generatedAt)
     - `SnoozedAiSmartWakeHint` (suggestedDate, suggestedLabel, rationaleBilingual, confidence, isDeadlineDriven, usedLiveAi)
     - 6-hour TTL `SnoozedAiCacheEnvelope<T: Codable & Sendable>`

2. **Localization (`PlumeTriageKit/SnoozedAiReentryL10n.swift`)**:
   - Provide complete EN and ZH-Hans dictionaries (`public enum SnoozedAiReentryL10n`) with exact 1:1 key parity for all labels, verdicts, intents, tones, Fact Guard badges, Smart-Wake chip copy, and toast messages.

3. **Engine (`PlumeTriageKit/SnoozedAiReentryEngine.swift`)**:
   - Implement language detection, local deadline/drift heuristic pre-scoring, prompt builders (queue audit, bilingual re-entry brief + reply + back-translation, Smart-Wake hint), resilient JSON/code-fence parser, deterministic Fact Guard (dates, amounts, currencies, percentages, emails, URLs), FNV-1a 64-bit cache key + TTL encode/decode, active Glossary formatting, and rich `--demo` bilingual outputs for EN/JA/DE/ZH snoozed messages.

4. **UI Views (`PlumeTriageUI`)**:
   - `SnoozedAiReentryDrawerView.swift`: Compact inline Atelier strip displaying Snooze-Drift count, verdict pills, top urgent wake recommendation, and `Open AI Studio` button (`package struct` + `package init`).
   - `SnoozedAiReentrySheetView.swift`: Two-pane Atelier Studio (`820x600`, `package struct` + `package init`) with:
     - Left pane: Queue wake-up audit list with verdict filter/badges, current vs. suggested wake time, and one-click `Wake Now` / `Apply Suggested Time`.
     - Right pane: Selected snoozed thread's Bilingual Re-Entry Brief (original + translated + Fact Guard pill + Glossary badge) and Cross-Language Restart Reply studio (target language selector, intent pills, tone picker, Generate/Cancel, editable draft + live Side-by-Side Back-Translation, `Open in Compose & Wake`, `Open in Compose`, `Copy Bilingual`).
     - Live AI calls via `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` + SQLite KV cache via `getTranslationCache`/`setTranslationCache`, with clean `Task` cancellation on dismiss/re-run and graceful `--demo` / unconfigured fallback.
   - `SmartSnoozePaletteView.swift` & `SmartSnoozePaletteView+AiWakeHint.swift`: Add compact AI Smart-Wake suggestion bar inside `SmartSnoozePaletteView` that computes/fetches an optimal wake suggestion for `controller.targetMessages`, displays bilingual rationale, and applies the suggested wake timestamp on click.

5. **App Shell Wiring (`PlumeApp`)**:
   - Update `SnoozedQueueBarView.swift` & create `SnoozedQueueBarView+AiReentry.swift` (with explicit `import PlumeTriageUI` and `import PlumeTriageKit`):
     - Pass `store` (or scoped callbacks + `snoozedMessages`) cleanly from `MessageListView.snoozedQueueBar` (already inside `SnoozedQueueBarView.swift`).
     - Render an `AI Re-Entry` Atelier button in the action bar (with drift warning badge when applicable), toggleable inline `SnoozedAiReentryDrawerView`, and `.sheet` presenting `SnoozedAiReentrySheetView`.
     - Wire Compose handoff (`store.composeState` / `openWindow(id: "compose")`), Wake Now (`store.unsnoozeMessage`), and Apply Suggested Wake (`store.snoozeMessage(_:until:)`).

## Guardrails & Zero-Compile Fast Dev Mode

- **Zero-Compile Mode (Mandatory)**: Do **NOT** write unit tests and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on clean, type-checked, immediately compilable Swift 6 (`Sendable` / `@MainActor` / `package` access) production code and commit directly.
- Keep every single `.swift` file **strictly ≤ 800 lines** (split helpers cleanly if any file approaches 700 lines).
- Zero third-party Swift packages; no fake/placeholder buttons; never hardcode API keys; maintain exact EN/ZH-Hans L10n key parity and `--demo` richness.
