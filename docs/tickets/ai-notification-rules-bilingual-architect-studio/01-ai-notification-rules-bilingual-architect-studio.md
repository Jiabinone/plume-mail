# Ticket: ai-notification-rules-bilingual-architect-studio-01

## Goal
Implement the **AI Notification Rules Bilingual Noise Auditor & NL Matrix Architect Studio** in `PlumeTriageKit` and `PlumeTriageUI`, embedded cleanly in `NotificationRulesSettingsCard` and `NotificationRulesStudioSheetView` (`--open-settings general`).

## Scope & Owned Paths
- `docs/specs/ai-notification-rules-bilingual-architect-studio.md`
- `docs/tickets/ai-notification-rules-bilingual-architect-studio/01-ai-notification-rules-bilingual-architect-studio.md`
- `apple/Sources/PlumeTriageKit/NotificationRulesAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/NotificationRulesAiL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/NotificationRulesAiEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NotificationRulesAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NotificationRulesAiArchitectSheetView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NotificationRulesSectionView+AiArchitect.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NotificationRulesSectionView.swift` (modified — extract `liveRuleSimulatorCard` + `NotificationPillFlowLayout` into `+AiArchitect.swift` so this file shrinks below ~630 lines)

## Implementation Plan
1. **Domain Models (`PlumeTriageKit/NotificationRulesAiModels.swift`)**:
   - Define `NotificationAiRiskSeverity`, `NotificationAiFindingKind`, `NotificationAiPatchAction` (with deterministic `apply(to: NotificationRulesConfig) -> NotificationRulesConfig`), `NotificationAiFinding`, `NotificationAiAuditReport`, `NotificationAiCompiledPatch` (with deterministic `apply(to: NotificationRulesStore)` helper), `NotificationAiFactGuardReport`, and `NotificationAiIntentPreset` (4 presets).
2. **Bilingual L10n (`PlumeTriageKit/NotificationRulesAiL10n.swift`)**:
   - Provide `NotificationRulesAiL10n` with 100% 1:1 key parity across `en` and `zh-Hans` under `notif_ai.*`.
3. **Pure-Swift Engine (`PlumeTriageKit/NotificationRulesAiEngine.swift`)**:
   - Implement `auditLocally(config:accounts:localeCode:)` scoring Calm Score (0–100) and detecting noisy marketing/newsletters, lock-screen OTP exposure (`.full` privacy), VIP suppression, and stale disabled exceptions.
   - Implement strict-JSON prompt builders for `aiTranslateText` (Responses API compatible + Glossary locking), resilient JSON parser (validating sender patterns with `SenderNotificationRule.normalizePattern`), deterministic Fact Guard (`verifyFactGuard(prompt:patch:)`), FNV-1a 64-bit 6h SQLite KV cache codec, bilingual Markdown policy brief exporter, and high-fidelity `--demo` deterministic compiler/auditor fallbacks.
4. **SwiftUI Drawer & Studio Sheet (`PlumeTriageUI`)**:
   - Create `NotificationRulesAiDrawerView.swift`: collapsible inline audit banner with Calm Score pill, finding summary, 1-click **"Apply Safe Patch"**, and **"Open AI Matrix Architect"** button.
   - Create `NotificationRulesAiArchitectSheetView.swift` (`840×600`): 3 tabs (NL → Bilingual Matrix Compiler with 4 quick chips + diff preview + Fact Guard + 1-click Apply; Bilingual Noise & Privacy Auditor with ZH/EN rationales + 1-click Patch; Bilingual Alert Policy Brief Markdown preview + Copy). Integrate real `store.client.aiTranslateText`, `getTranslationCache`, `setTranslationCache`, and deterministic `--demo` fallback.
   - Create `NotificationRulesSectionView+AiArchitect.swift` and update `NotificationRulesSectionView.swift`: move `liveRuleSimulatorCard` and `NotificationPillFlowLayout` into `+AiArchitect.swift` (adjusting `private` → `internal` on shared members as needed), add the compact AI Calm Score pill & sparkle button on `NotificationRulesSettingsCard` (visible directly in `--open-settings general`) and inside `NotificationRulesStudioSheetView`, and wire `NotificationRulesAiDrawerView` + `NotificationRulesAiArchitectSheetView`.

## Guardrails (Fast Zero-Compile Dev Mode)
- **Zero tests & zero build/check commands**: Do NOT write unit test files and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA turn; focus purely on clean, compilable Swift 6 production code.
- Keep every new and modified `.swift` file strictly ≤ 800 lines; keep zero third-party dependencies and zero hardcoded API keys.
- Ensure every button is wired end-to-end with real state mutations and `--demo` in-memory isolation (never mutating real `UserDefaults` in `--demo`).
