# Ticket: AI Credential Leak Blast-Radius Auditor & Bilingual Rotation/Notice Studio

- **ID**: `ai-credential-leak-audit-and-bilingual-rotation-studio-01`
- **Spec**: `docs/specs/ai-credential-leak-audit-and-bilingual-rotation-studio.md`
- **Target Modules**: `PlumePrivacyKit`, `PlumePrivacyUI`

## Fast-Dev Zero-Compile Delivery Contract (MUST FOLLOW)
- **DO NOT** write unit tests or test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Focus on producing clean, warning-free, Swift 6 compilable production code with strict `Sendable` / `@MainActor` discipline, exact EN/ZH-Hans L10n key symmetry, and rich `--demo` offline fixtures.
- Self-check line counts with `wc -l` across every modified/created file to guarantee **every file is <= 800 lines** (keep `CredentialLeakRadarSheetView.swift` <= 715 lines and all new files <= 750 lines).

## Owned Paths (Strict — Do Not Modify Any Other Files)
1. `apple/Sources/PlumePrivacyKit/CredentialLeakAiModels.swift` (NEW)
2. `apple/Sources/PlumePrivacyKit/CredentialLeakAiEngine.swift` (NEW)
3. `apple/Sources/PlumePrivacyKit/CredentialLeakAiL10n.swift` (NEW)
4. `apple/Sources/PlumePrivacyUI/Views/CredentialLeakRadarSheetView.swift` (MODIFY — minimal wiring only!)
5. `apple/Sources/PlumePrivacyUI/Views/CredentialLeakRadarSheetView+AiAudit.swift` (NEW)
6. `apple/Sources/PlumePrivacyUI/Views/CredentialLeakAiAuditDrawerView.swift` (NEW)
7. `apple/Sources/PlumePrivacyUI/Views/CredentialLeakAiNoticeSheetView.swift` (NEW)

## Implementation Checklist

### 1. `PlumePrivacyKit` Pure Domain Layer
- **`CredentialLeakAiModels.swift`**:
  - Define `public` `Sendable`, `Codable`, `Equatable` types:
    - `CredentialLeakOverallRisk` (`criticalExposure`, `elevatedRisk`, `mostlyNoise`, `clean`)
    - `CredentialLeakAiClassification` (`likelyLiveCredential`, `needsVerification`, `likelyPlaceholder`)
    - `CredentialLeakRotationUrgency` (`immediateP0`, `urgent24h`, `standardReview`)
    - `CredentialLeakAiFindingAssessment` (`fingerprint`, `classification`, `urgency`, `confidence`, `blastRadius`, `rationale`, `rotationSteps`, `auditLogHint`)
    - `CredentialLeakAiAuditReport` (`overallRisk`, `headline`, `summary`, `assessments`, `targetLanguage`, `redactedTokenCount`, `generatedAtTs`, `isDemoFallback`) with helper `assessment(for fingerprint: String) -> CredentialLeakAiFindingAssessment?`
    - `CredentialLeakNoticeIntent` (`senderRevokeAlert`, `vendorKeyRevocation`, `secOpsEscalation`, `colleagueSafeChannelReminder`)
    - `CredentialLeakNoticeTone` (`urgentDirect`, `professionalCalm`, `formalCompliance`)
    - `CredentialLeakSecretEchoCheck` (`isClean`, `flaggedSnippets`)
    - `CredentialLeakNoticeDraft` (`recipientEmail`, `subject`, `body`, `backTranslation`, `targetLanguage`, `intent`, `tone`, `echoCheck`, `isDemoFallback`)
    - `CredentialLeakAiCacheEnvelope` (`cachedAtTs`, `report`).
- **`CredentialLeakAiEngine.swift`**:
  - **Pre-AI Secret Redaction Shield**: Implement `scrubSecretsFromText(_:)` and `buildRedactedAuditPayload(findings:)` that strips any high-entropy token/secret patterns (Bearer/JWT/AWS/Stripe/OpenAI/private-key/password assignments) and replaces them with `[REDACTED_SECRET]`, returning both the scrubbed compact digest (cap <= 24 findings) and `redactedTokenCount`. NEVER pass raw credentials into prompts.
  - **Zero-Secret-Echo Guard**: Implement `verifyZeroSecretEcho(subject:body:finding:)` checking that neither raw secret regex patterns nor unmasked token substrings appear in the outbound notice, plus `scrubEchoedTokens(in:)` for one-click safe cleanup.
  - Deterministic FNV-1a 64-bit hash & cache key `auditCacheKey(findings:targetLanguage:glossaryFingerprint:)` with 12-hour TTL.
  - Responses API prompt builders (`buildAuditPrompt(...)`, `buildNoticePrompt(...)`) injecting `TranslationGlossaryEntry` rules and strict JSON output schema.
  - Fault-tolerant JSON parsers (`parseAuditReport(...)`, `parseNoticeDraft(...)`) stripping markdown fences / reasoning preambles, plus deterministic local heuristic fallback.
  - Language auto-detector (`detectTargetLanguage(for:fallbackLocale:)`), Markdown playbook exporter (`exportAuditMarkdown(...)`), and rich `--demo` offline fixtures (`demoAuditReport(...)`, `demoNoticeDraft(...)`) using purely synthetic placeholder labels (never real secret formats that trip secret scanners).
- **`CredentialLeakAiL10n.swift`**:
  - Complete `en` and `zh-Hans` string tables with 100% matching key sets and `string(_:localeCode:)` / `format(_:localeCode:_:)` helpers.

### 2. `PlumePrivacyUI` Views & Wiring
- **`CredentialLeakRadarSheetView.swift`** (currently 645 lines — keep additions <= 55 lines!):
  - Read lines 160–500 of `CredentialLeakRadarSheetView.swift` first to locate row card rendering cleanly and change needed `private` members (`effectiveFindings`, `filteredFindings`, `statusOverrides`, `leakStore`, `localeCode`, `isDemoActive`, `palette`, `reduceMotion`, `dismiss`, `showFeedback`, `badgePill`) to `internal`.
  - Add compact `@State` hooks (`showAiAuditDrawer`, `aiAuditReport`, `isRunningAiAudit`, `aiAuditError`, `aiTargetLanguage`, `aiAuditTask`, `activeNoticeFinding`).
  - Place `aiAuditHeaderButton` in `headerBar`, `aiAuditDrawerSlot` inside the top controls/content area, per-finding `aiAssessmentPills(for:)` + `aiBlastRadiusRow(for:)` + `aiRotationNoticeButton(for:)` on each finding row, cancel `aiAuditTask` in `onDisappear`, and attach `.sheet(item: $activeNoticeFinding)` presenting `CredentialLeakAiNoticeSheetView`.
- **`CredentialLeakRadarSheetView+AiAudit.swift`**:
  - Implement `runAiCredentialAudit(forceRefresh:)`:
    1. Configure `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)`.
    2. If `isDemoActive && !store.settings.ai.enabled`, return `CredentialLeakAiEngine.demoAuditReport(...)`.
    3. If `!store.settings.ai.enabled` (non-demo), compute local heuristic report + show AI Settings CTA.
    4. Check SQLite cache via `store.client.translationCacheGet(key:)` unless `forceRefresh`.
    5. Build scrubbed payload via `CredentialLeakAiEngine.buildRedactedAuditPayload(findings:)` and invoke Responses API via `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLang.code)` (anchored to first finding's `messageId` or `store.messages.first?.id`, with `store.client.aiTranslateText` fallback if empty mailbox).
    6. Parse, cache non-demo result via `store.client.translationCacheSet(...)`, and update state.
  - Implement `dismissAiFlaggedPlaceholders()` updating `leakStore` & `statusOverrides` with feedback toast, and `markFindingRotated(_:)` callback passed to the notice studio.
- **`CredentialLeakAiAuditDrawerView.swift`**:
  - Compact Plume Atelier collapsible card displaying:
    - **"Zero-Raw-Secret Shield"** trust pill, overall exposure badge, target language selector (7 languages), Refresh / Copy MD / Collapse buttons.
    - Executive security summary + counts for P0 Immediate / Needs Review / Likely Placeholders.
    - One-click **"Dismiss Placeholders"** batch CTA when placeholders exist, plus disabled-AI Settings CTA (`store.selectedSettingsTab = .ai; dismiss(); openSettings()`).
- **`CredentialLeakAiNoticeSheetView.swift`**:
  - 760x580 modal studio with:
    - Finding context banner (masked preview, category, severity, AI blast-radius note) + interactive checkable **Provider Rotation Checklist** + **"Mark as Rotated"** toggle button.
    - Notice intent pills, tone chips, 7-language picker, Generate / Regenerate button.
    - Editable Subject & Body, prominent **Zero-Secret-Echo Guard** badge (blocking Copy/Compose with a one-click **"Scrub Echoed Tokens"** button if flagged), and collapsible **Back-Translation Verification** panel (`store.client.aiTranslateText`).
    - Footer: Copy Playbook MD, Copy Draft, **Open in Compose** (`store.prepareNewCompose()`, fill draft fields matching `ServiceFootprintAiDsarSheetView.swift`, call `openWindow(id: "compose")`), and Close.

## Verification (Zero-Compile Mode)
- Read `CredentialLeakRadarSheetView.swift` (lines 160–500) and `CredentialLeakModels.swift` / `ServiceFootprintAiDsarSheetView.swift` before coding to match exact types and `AppStore` compose properties.
- Verify every modified/created file is <= 800 lines via `wc -l`.
- Verify 100% key parity between `en` and `zh-Hans` in `CredentialLeakAiL10n.swift`.
- **Do NOT** run `swift build`, `swift test`, `cargo check`, or `scripts/check-file-lines.sh`.
