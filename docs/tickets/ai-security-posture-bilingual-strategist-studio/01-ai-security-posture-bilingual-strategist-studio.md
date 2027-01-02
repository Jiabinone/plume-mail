# Ticket: ai-security-posture-bilingual-strategist-studio-01

## Objective
Implement the **AI Mailbox Security & Domain Trust Posture Strategist and Bilingual IT/Vendor Compliance Studio** in `PlumePrivacyKit` and `PlumePrivacyUI`, cross-correlating `SecurityAuditReport`, `DomainTrustPolicy`, and `PrivacyShieldStats` inside `PrivacyPolicyDashboardView` (`Settings → Privacy`) to surface policy contradictions, apply one-click domain hardening, and draft verified 7-language vendor DMARC / IT escalation / compliance attestation emails.

## Strictly Owned Paths (Do Not Modify Other Files)
- `apple/Sources/PlumePrivacyKit/SecurityPostureAiModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/SecurityPostureAiEngine.swift` (new)
- `apple/Sources/PlumePrivacyKit/SecurityPostureAiL10n.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/PrivacyPolicyDashboardView.swift` (edit — keep ≤ 715 lines)
- `apple/Sources/PlumePrivacyUI/Views/PrivacyPolicyDashboardView+AiStrategist.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SecurityPostureAiDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/SecurityPostureAiComplianceSheetView.swift` (new)

## Zero-Compile Fast-Dev Rules (Mandatory)
- **Do NOT write unit tests** and **do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`**. Compilation, tests, line-count gate, and Peekaboo UI QA are deferred to the consolidated 3-round verification batch.
- Before committing, self-audit thoroughly:
  1. Confirm every owned `.swift` file is **≤ 780 lines** (`wc -l`).
  2. Confirm access levels across `PrivacyPolicyDashboardView.swift` and `PrivacyPolicyDashboardView+AiStrategist.swift` (promote `auditReport`, `stats`, `policies`, `busyDomains`, `isDemoActive`, `effectiveStats`, `applyAuditRemediation(domain:level:)` from `private` to internal where accessed in the extension!).
  3. Confirm 100% EN / ZH-Hans key parity in `SecurityPostureAiL10n.swift`.
  4. Confirm zero hardcoded secrets/API keys and zero third-party imports.

## Implementation Plan

### 1. `PlumePrivacyKit` Pure-Swift Models, Engine & L10n
- **`SecurityPostureAiModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
  - `SecurityPostureAiUrgency` (`critical`, `elevated`, `steady`).
  - `SecurityPostureAiConflict` (`id`, `domain`, `currentPolicyLevel: DomainTrustLevel`, `findingCategory`, `findingCount`, `explanation`).
  - `SecurityPostureAiPolicyAction` (`id`, `domain`, `recommendedLevel: DomainTrustLevel`, `rationale`, `urgency: SecurityPostureAiUrgency`, `affectedFindingsCount: Int`).
  - `SecurityPostureAiTermExplanation` (`id`, `term`, `plainLanguageSummary`).
  - `SecurityPostureAiReport` (`urgency`, `headline`, `executiveSummary`, `secondarySummary: String?`, `conflicts: [SecurityPostureAiConflict]`, `recommendations: [SecurityPostureAiPolicyAction]`, `glossaryNotes: [SecurityPostureAiTermExplanation]`, `outputLanguage`, `isHeuristicFallback`, `generatedAtTs`).
  - `SecurityComplianceIntent` (`vendorAuthFixRequest`, `itSecurityIncidentBrief`, `executiveComplianceAttestation`) & `SecurityComplianceTone` (`formal`, `urgent`, `collaborative`).
  - `SecurityComplianceDraft` (`intent`, `tone`, `targetLanguage: TranslationTargetLanguage`, `targetDomain: String?`, `suggestedRecipient: String`, `subject`, `body`, `backTranslationSubject: String?`, `backTranslationBody: String?`, `isHeuristicFallback`, `generatedAtTs`).
  - `SecurityComplianceFactGuardItem` (`label`, `token`, `isViolation`, `isPreserved`) & `SecurityComplianceFactGuardReport` (`requiredItems`, `leakedPrivateNotes: [String]`, `isClean`, `preservedCount`, `totalRequiredCount`).
- **`SecurityPostureAiEngine.swift`** (`public enum SecurityPostureAiEngine: Sendable`):
  - FNV-1a 64-bit stable fingerprint & cache key builders (`security_posture_ai:<hash>:<lang>` and `security_compliance_ai:<hash>:<lang>:<intent>:<tone>`) with 24h TTL envelope.
  - `detectPolicyContradictions(report:policies:) -> [SecurityPostureAiConflict]`: deterministically identifies domains marked `.trusted` in `policies` that also appear in `report.findings` (high/medium severity or auth failure / punycode), plus domains with repeated findings missing any `.blocked`/`.suspicious` policy.
  - `buildPostureDigest(report:stats:policies:localeCode:)`: compact, privacy-safe digest summarizing grade/score, summary counters (`scannedMessages`, `highRiskCount`, `authFailureCount`, `punycodeCount`, `trackersBlocked`), top 12 findings, and policy counts/domains (**never** embeds private `policy.note` free-text into outbound prompts).
  - Responses API prompt builders (`buildAuditInstruction`, `buildComplianceInstruction`, `buildBackTranslationPrompt`) requesting strict JSON + tolerant JSON/code-fence extractor (`extractJsonObject(from:)`).
  - `verifyZeroLeakFactGuard(targetDomains:report:privateNotes:subject:body:)`: verifies required domain/grade/count citations are preserved in Subject+Body AND flags any accidental leakage of non-empty private `DomainTrustPolicy.note` strings (length ≥ 6 chars) into outbound text!
  - Deterministic `heuristicAudit(report:stats:policies:localeCode:)` and `heuristicComplianceDraft(...)` plus rich `--demo` fixtures covering EN/ZH-Hans and all 7 target languages.
- **`SecurityPostureAiL10n.swift`** (`public enum SecurityPostureAiL10n: Sendable`):
  - Complete `en` and `zh-Hans` tables with 100% key parity (`string(_:localeCode:)` and `format(_:localeCode:_:)`) covering drawer UI, contradiction alerts, remediation actions, compliance studio intents/tones, back-translation, Zero-Leak Fact Guard, and Settings → AI CTA.

### 2. `PlumePrivacyUI` Integration & Studio Views
- **`PrivacyPolicyDashboardView.swift`** (keep ≤ 715 lines):
  - Add `@Environment(\.openWindow) var openWindow`.
  - Promote `auditReport`, `stats`, `policies`, `busyDomains`, `isDemoActive`, `effectiveStats`, `applyAuditRemediation(domain:level:)` to internal access for `+AiStrategist.swift`.
  - Add internal `@State` properties for AI posture strategist (`isAiPostureExpanded`, `isRunningAiPosture`, `aiPostureReport`, `aiPostureError`, `showAiBilingualSecondary`, `isApplyingBatchRemediation`, `showAiComplianceSheet`, `complianceInitialDomain`, `complianceInitialIntent`).
  - Inside `body`'s top-level `VStack`, render `aiSecurityPostureSection` between `SecurityAuditCardView` and `privacyShieldOverviewCard`.
  - Attach `.sheet(isPresented: $showAiComplianceSheet)` presenting `SecurityPostureAiComplianceSheetView`.
- **`PrivacyPolicyDashboardView+AiStrategist.swift`**:
  - Implements `aiSecurityPostureSection`, `runAiPostureAudit(forceRefresh:)` with SQLite KV cache (`store.client.getTranslationCache` / `setTranslationCache`), live Responses API call (`store.client.aiDraftReply` using `store.messages.first?.id` with `store.client.aiTranslateText` fallback), `--demo` fixtures, and AI-disabled heuristic fallback.
  - Implements `applyRecommendedPolicy(domain:level:)` and `applyAllRecommendedBlocks()` calling `await applyAuditRemediation(domain: domain, level: level)` sequentially with busy state.
  - Implements `openComplianceInCompose(recipient:subject:body:targetLanguage:)`:
    ```swift
    store.prepareNewCompose()
    let cleanRecipient = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
    if !cleanRecipient.isEmpty {
        store.composeState.to = cleanRecipient
    }
    store.composeState.subject = subject
    store.composeState.body = body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
    store.composeState.suggestedTranslateLanguage = targetLanguage
    showAiComplianceSheet = false
    openWindow(id: "compose")
    ```
- **`SecurityPostureAiDrawerView.swift`**:
  - Settings-native Atelier collapsible card (`SettingsSectionCard`-consistent styling) displaying:
    - Header with `sparkles` AI icon, urgency pill, Bilingual toggle, **Analyze / Refresh** button, and **Compliance Studio** button.
    - Executive bilingual posture summary.
    - **Policy Contradictions** warning cards (if any) with 1-click downgrade/block button.
    - **Recommended Domain Hardening** list with per-domain 1-click Apply button (showing already-applied checkmark when `policies` already matches `recommendedLevel`) + **Apply All Blocks** button + per-domain **Draft DMARC / IT Notice** shortcut.
    - Plain-language bilingual security term glossary pills + Settings → AI CTA when AI is disabled outside `--demo`.
- **`SecurityPostureAiComplianceSheetView.swift`** (`820×600`):
  - Left pane (~280pt): Intent selector (`Vendor SPF/DKIM/DMARC Fix`, `IT Security Incident Brief`, `Executive Compliance Attestation`), Tone chips (`Formal`, `Urgent`, `Collaborative`), Target Domain picker (seeded from findings/policies or "All Flagged Domains"), 7-language `TranslationTargetLanguage` selector, optional recipient input, and **Generate / Regenerate** button.
  - Right pane: editable Subject & Body, live **Back-Translation Verification** card (with Refresh trigger), **Zero-Leak Domain & Finding Fact Guard** strip (showing preserved domain/metric checks + green zero-private-note-leak confirmation or warning), and footer with **Copy Bilingual Report** + **Open in Compose**.

## Acceptance Checklist (Self-Audit Only — No Build/Test Execution)
- [ ] All 7 files created/updated within `owned_paths`; zero overlap with `TrackerRadar*`, `CredentialLeak*`, or any other ticket.
- [ ] Every file ≤ 780 lines (`wc -l`).
- [ ] 100% EN / ZH-Hans key parity in `SecurityPostureAiL10n.swift`.
- [ ] Swift 6 `Sendable` and access-level consistency verified across `PlumePrivacyKit` and `PlumePrivacyUI`.
- [ ] Works seamlessly in `--demo`, AI-disabled heuristic mode, and live Responses API (`/responses`) mode with SQLite KV cache.
