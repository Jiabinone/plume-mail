# Ticket: ai-compose-identity-audience-bilingual-guard-studio-01

## Goal
Implement the **Compose Identity & External Audience AI Bilingual Persona/Leak-Guard Studio** in `PlumeComposeKit`, `PlumeComposeUI`, and `ComposeWindowView+Header.swift`, giving users real-time cross-domain leak detection, external-safe bilingual rewriting with back-translation & Fact Guard, and 1-click bilingual external disclosure notes right from `ComposeIdentityBannerView`.

## Scope & Owned Paths
- `docs/specs/ai-compose-identity-audience-bilingual-guard-studio.md`
- `docs/tickets/ai-compose-identity-audience-bilingual-guard-studio/01-ai-compose-identity-audience-bilingual-guard-studio.md`
- `apple/Sources/PlumeComposeKit/ComposeIdentityAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeIdentityAiL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeIdentityAiEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeIdentityAiDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeIdentityAiGuardSheetView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeIdentityBannerView+AiGuard.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeIdentityBannerView.swift` (modified — currently 343 lines; stays ~390 lines)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift` (modified — currently 688 lines; pass `store`, `subject`, `bodyText`, `onPrependNote`, `onReplaceBody` into `ComposeIdentityBannerView`, stays ~710 lines)

## Implementation Plan
1. **Domain Models (`PlumeComposeKit/ComposeIdentityAiModels.swift`)**:
   - Define `ComposeAudienceRiskLevel`, `ComposeAudienceFindingKind`, `ComposeAudienceFinding`, `ComposeAudienceAuditReport`, `ComposeAudienceRewriteResult`, `ComposeDisclosureNoticeStyle`, `ComposeDisclosureNoticeDraft`, and `ComposeIdentityAiFactGuardReport`.
2. **Bilingual L10n (`PlumeComposeKit/ComposeIdentityAiL10n.swift`)**:
   - Provide `ComposeIdentityAiL10n` with 100% 1:1 key parity across `en` and `zh-Hans` under `identity_ai.*`.
3. **Pure-Swift Engine (`PlumeComposeKit/ComposeIdentityAiEngine.swift`)**:
   - Implement `auditLocally(evaluation:subject:body:localeCode:)` scoring Audience Safety (0–100), flagging `From`/recipient domain mismatch, mixed internal+external domains, internal-only jargon/pricing leaks when external domains are present, and persona/language cues.
   - Implement strict-JSON prompt builders for `aiTranslateText` (Responses API compatible + Glossary locking), resilient JSON parsers, deterministic Fact Guard (`verifyFactGuard(original:rewritten:externalDomains:)`), FNV-1a 64-bit 6h SQLite KV cache codec, and high-fidelity `--demo` deterministic fallbacks.
4. **SwiftUI Drawer, Studio Sheet & Wiring (`PlumeComposeUI` + `PlumeApp`)**:
   - Create `ComposeIdentityAiDrawerView.swift`: collapsible inline risk summary with Audience Safety Score pill, top finding, 1-click **"Switch Account"** (when mismatched), and **"Open AI Audience Guard"** button.
   - Create `ComposeIdentityAiGuardSheetView.swift` (`820×580`): 3 tabs (Identity & Audience Risk Radar with 1-click account switch; External-Safe Bilingual Rewrite with target language picker, `aiTranslateText` + 6h cache + back-translation + removed-leak list + Fact Guard + 1-click **"Replace Draft Body"**; Bilingual External Disclosure & Routing Note with 3 style chips + 1-click **"Prepend to Draft"** / Copy).
   - Create `ComposeIdentityBannerView+AiGuard.swift` and update `ComposeIdentityBannerView.swift` + `ComposeWindowView+Header.swift`: add backwards-compatible optional `store`, `subject`, `bodyText`, `onPrependNote`, `onReplaceBody` parameters, mount the compact sparkle **"AI Guard"** trigger on both `mismatchBanner` and the `audiencePill` row, and wire `ComposeIdentityAiDrawerView` + `ComposeIdentityAiGuardSheetView`.

## Guardrails (Fast Zero-Compile Dev Mode)
- **Zero tests & zero build/check commands**: Do NOT write unit test files and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA turn; focus purely on clean, compilable Swift 6 production code.
- Keep every new and modified `.swift` file strictly ≤ 800 lines; zero third-party dependencies; zero hardcoded API keys.
- Ensure every button is wired end-to-end with real Compose state updates (`store.switchComposeAccount`, `store.composeState.body`, `scheduleDraftAutosave()`) and `--demo` safety.
