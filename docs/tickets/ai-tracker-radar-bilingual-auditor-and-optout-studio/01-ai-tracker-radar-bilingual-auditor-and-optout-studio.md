# Ticket: AI Tracker Surveillance Bilingual Auditor & Cross-Language Privacy Opt-Out Studio

- **ID**: `ai-tracker-radar-bilingual-auditor-and-optout-studio-01`
- **Spec**: `docs/specs/ai-tracker-radar-bilingual-auditor-and-optout-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast Zero-Compile Delivery Rules (MUST FOLLOW)
- **Do NOT write unit tests** and **do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. All compilation, file-size redline checks, and UI/Live-AI verification run in the consolidated verification round.
- Focus on clean, Swift 6–compliant, compilable production code:
  - Keep every modified/created file **≤ 800 lines**.
  - Use `public` access in `PlumePrivacyKit` and `package` / module-internal access in `PlumePrivacyUI` (never add `@_exported import`).
  - Ensure 100% key parity between `en` and `zh-Hans` in `TrackerRadarAiL10n.swift`.
  - Never include real API keys or secrets.

## Owned Paths (Strict Scope)
- `apple/Sources/PlumePrivacyKit/TrackerRadarAiModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/TrackerRadarAiEngine.swift` (new)
- `apple/Sources/PlumePrivacyKit/TrackerRadarAiL10n.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarAiAuditorDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarAiOptOutSheetView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView+AiAuditor.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView.swift` (edit)

## Implementation Checklist
1. **Models (`PlumePrivacyKit/TrackerRadarAiModels.swift`)**:
   - Define `Sendable`, `Codable`, `Equatable`, `Identifiable` types:
     - `TrackerOptOutFramework`: `gdprArt21Objection`, `ccpaCpraOptOut`, `piplConsentWithdrawal`, `politeTrackingRemoval`.
     - `TrackerAiProfilingVector` (`id`, `title`, `severity: TrackerVendorRisk`, `dataCollectedSummary`, `affectedVendors: [String]`, `blockedHits: Int`).
     - `TrackerAiPolicyRecommendation` (`id`, `domain`, `vendorName`, `recommendedLevel: DomainTrustLevel`, `rationale`, `blockedCount: Int`).
     - `TrackerAiAuditReport` (`targetLanguage: TranslationTargetLanguage`, `surveillanceRiskScore: Int`, `headline`, `executiveSummary`, `bilingualSummary: String?`, `profilingVectors: [TrackerAiProfilingVector]`, `policyRecommendations: [TrackerAiPolicyRecommendation]`, `topActionItems: [String]`, `fromCache: Bool`, `isHeuristicFallback: Bool`, `generatedAtIso: String`).
     - `TrackerAiEvidenceGuardReport` (`verifiedHost: Bool`, `verifiedVendor: Bool`, `verifiedBlockedCount: Bool`, `warnings: [String]`, `isVerified: Bool`).
     - `TrackerAiOptOutDraft` (`targetHost`, `vendorName`, `suggestedRecipient`, `framework: TrackerOptOutFramework`, `targetLanguage: TranslationTargetLanguage`, `subject`, `body`, `backTranslationSubject: String?`, `backTranslationBody: String?`, `evidenceGuard: TrackerAiEvidenceGuardReport`, `fromCache: Bool`).
2. **Engine (`PlumePrivacyKit/TrackerRadarAiEngine.swift`)**:
   - Implement FNV-1a 64-bit cache key hashing (`tracker_radar_ai:<hash>:<lang>` and `tracker_optout_ai:<hash>:<lang>:<framework>`).
   - Build compact audit digest from `TrackerRadarReport` (top 16 hosts, top 10 vendor rollups, category breakdown, current policy levels) and strict JSON prompt for Responses API.
   - Build strict JSON prompt for cross-language opt-out generation (including optional back-translation in user UI locale) and resilient JSON/fence parser.
   - Implement `verifyEvidencePreservation(host:vendorName:blockedCount:subject:body:)` validating hostname, vendor identity, and count citation accuracy.
   - Implement deterministic `heuristicAudit(report:targetLanguage:localeCode:)` (scores surveillance risk from high-risk spy-pixel/ad-network shares and recommends `.blocked` for unpolicied high-risk trackers and `.suspicious` for aggressive marketing domains) and `heuristicOptOutDraft(...)` + rich `--demo` fixtures for EN & ZH-Hans (and sample localized drafts across languages).
   - Suggest privacy contact address deterministically (e.g., `privacy@<registrableDomain>`) using `TrackerRadarEngine.registrableDomain(for:)` or normalized suffix.
3. **Localization (`PlumePrivacyKit/TrackerRadarAiL10n.swift`)**:
   - Complete `en` and `zh-Hans` tables with 100% key parity covering the AI Auditor drawer, risk score, profiling vectors, one-click policy apply states, opt-out frameworks, Evidence Fact Guard, back-translation verification, and compose handoff.
4. **UI (`PlumePrivacyUI`)**:
   - `TrackerRadarSheetView.swift` & `TrackerRadarSheetView+AiAuditor.swift`:
     - Add compact **AI Auditor** toggle button and **Opt-Out Studio** button in `headerBar`.
     - Render collapsible `TrackerRadarAiAuditorDrawerView` cleanly above/within the main content area (animated with `PlumeMotion.snappy` and `reduceMotion`).
     - Wire SQLite KV cache via `store.client.getTranslationCache(key:)` / `setTranslationCache(key:contentJson:)`, live Responses API (`store.client.aiDraftReply` anchored to `store.selectedMessageId ?? store.messages.first?.id` with `aiTranslateText` fallback), `--demo` offline mode (`report.isDemoSample || store.isDemoMode || store.launchDemoMode`), and AI-disabled fallback + Settings → AI CTA.
     - Wire **Apply Policy** and **Apply All High-Risk Blocks** buttons directly to `onApplyDomainPolicy(rec.domain, rec.recommendedLevel)` while showing busy/applied status feedback.
   - `TrackerRadarAiOptOutSheetView.swift`:
     - 820×580 dual-pane modal sheet with host/vendor selector, regulatory framework selector, 7-language `TranslationTargetLanguage` picker, Regenerate / Refresh Back-Translation controls, editable Subject & Body, side-by-side/collapsible Back-Translation Verification card, Evidence Fact Guard status pill, Copy button, and **Open in Compose** handoff (`store.prepareNewCompose()` -> populate `to`, `subject`, `body`, `suggestedTranslateLanguage` -> `dismiss()` -> `openWindow(id: "compose")`).

## Acceptance Criteria (Verified in Consolidated Verification Round)
- Every file in `owned_paths` is ≤ 800 lines, Swift 6 `Sendable`-safe, and has 100% EN/ZH-Hans L10n parity.
- In `--demo` mode (`--open-settings privacy` in EN & ZH-Hans, Light & Dark), opening Tracker Radar → AI Auditor produces a surveillance risk score, plain-language profiling vectors, and one-click domain policy recommendations that invoke `onApplyDomainPolicy` cleanly.
- Opening Opt-Out Studio generates formal GDPR/CCPA/PIPL/Polite tracking-objection drafts across all 7 languages, displays live back-translation + Evidence Fact Guard verification, and hands off cleanly to Compose.
- In Live AI mode (`Responses API /responses`), audit & opt-out generation hit the live endpoint, cache in SQLite KV, and surface errors or cancel gracefully.
