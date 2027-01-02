# Ticket: AI Bounce/NDR Bilingual Forensics & Recovery Studio

- **ID**: `ai-bounce-ndr-bilingual-forensics-and-recovery-studio-01`
- **Spec**: `docs/specs/ai-bounce-ndr-bilingual-forensics-and-recovery-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast Zero-Compile Delivery Rules (Mandatory)
- **DO NOT** write unit tests or test files in this turn.
- **DO NOT** run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.
- Focus on clean, compiling Swift 6 production code with zero third-party dependencies, every `.swift` file strictly **≤ 800 lines**, 100% EN/ZH-Hans `BounceAiForensicsL10n` key parity, and complete `--demo` offline behavior.
- Never hardcode any API key or secret anywhere.

## Owned Paths (Strict — Do Not Touch Anything Outside)
1. `apple/Sources/PlumePrivacyKit/BounceAiForensicsModels.swift` (new)
2. `apple/Sources/PlumePrivacyKit/BounceAiForensicsL10n.swift` (new)
3. `apple/Sources/PlumePrivacyKit/BounceAiForensicsEngine.swift` (new)
4. `apple/Sources/PlumePrivacyUI/Views/BounceAiForensicsDrawerView.swift` (new)
5. `apple/Sources/PlumePrivacyUI/Views/BounceAiOutreachSheetView.swift` (new)
6. `apple/Sources/PlumePrivacyUI/Views/BounceDiagnosticCardView.swift` (edit — currently 323 lines, keep ≤ 365 lines)
7. `apple/Sources/PlumePrivacyUI/Views/BounceDiagnosticCardView+AiForensics.swift` (new)
8. `apple/Sources/PlumeApp/Views/BounceRecoverySheetView.swift` (edit — currently 707 lines, keep ≤ 750 lines!)
9. `apple/Sources/PlumeApp/Views/BounceRecoverySheetView+AiForensics.swift` (new)

## Implementation Plan

### 1. `PlumePrivacyKit` Domain Layer
- **`BounceAiForensicsModels.swift`**:
  - Build cleanly on existing `BounceDiagnosticItem` (`messageId`, `accountId`, `bounceSender`, `failedRecipient`, `originalSubject`, `smtpStatusCode`, `enhancedStatusCode`, `remoteMta`, `failureKind: BounceFailureKind`, `diagnosticReason`, `resolutionState`, `isDemoSample`).
  - Define `Sendable`, `Codable`, `Equatable`, `Hashable` types:
    - `BounceAiAudience`: `plainLanguageUser`, `mailAdminDns`
    - `BounceAiRootCauseOwner`: `recipientInvalid`, `recipientQuota`, `senderAuthDmarc`, `senderReputationBlocklist`, `messageSizeOrAttachment`, `transientGreylistServer`
    - `BounceAiRetryVerdict`: `doNotRetrySuppress`, `retryAfterDelay`, `fixDnsThenRetry`, `verifyAddressAndResend`
    - `BounceAiOutreachIntent`: `recipientVerifyAlternate`, `postmasterDnsEscalation`, `resendReducedSize`, `internalOpsIncidentSummary`
    - `BounceAiRecoveryStep`: `id`, `title`, `detail`, `commandOrSnippet: String?`
    - `BounceAiForensicReport`: `itemId`, `owner: BounceAiRootCauseOwner`, `retryVerdict: BounceAiRetryVerdict`, `headline`, `plainExplanation`, `bilingualCounterpart: String?`, `suggestedTypoFix: String?`, `steps: [BounceAiRecoveryStep]`, `batchPatternNote: String?`, `targetLanguage`, `audience`, `isFromCache`, `isDemoFallback`, `generatedAtTs`
    - `BounceAiFactGuardResult`: `expectedTokens: [String]`, `matchedTokens: [String]`, `missingTokens: [String]`, `var isAllPreserved: Bool`
    - `BounceAiOutreachDraft`: `intent`, `targetLanguage`, `suggestedTo`, `subject`, `body`, `backTranslation`, `bilingualAppendix`, `factGuard: BounceAiFactGuardResult`, `isDemoFallback`
    - `BounceAiCacheEnvelope`: versioned SQLite KV wrapper with 7-day TTL.
- **`BounceAiForensicsL10n.swift`**:
  - `public enum BounceAiForensicsL10n: Sendable` with 100% symmetric `en` and `zh-Hans` dictionaries (`bounce_ai.*`).
- **`BounceAiForensicsEngine.swift`**:
  - Deterministic FNV-1a 64-bit cache key (`bounce_ai_forensic:<hash>`).
  - Deterministic RFC 3463 / SMTP classifier + domain typo detector (e.g., `gmial.com`, `gmal.com`, `outlok.com`, `hotmial.com`) + safe read-only DNS lookup command hints (`dig TXT _dmarc.<domain>`, `dig TXT <domain>`).
  - Prompt builders (with `TranslationGlossaryStore` glossary injection) + tolerant JSON parser with deterministic heuristic fallback (`heuristicForensicReport(for:allItems:...)`).
  - `verifyBounceFactPreservation(item:draftText:intent:)`: validates SMTP code, enhanced status code, remote MTA (for IT/admin/ops intents), and failed recipient address.
  - `buildForensicMarkdown(item:report:localeCode:)`: exportable bilingual diagnostic summary.
  - Rich `--demo` bilingual fixtures covering `hardBounce`, `policyBlock`, `mailboxFull`, `softBounce` and all 4 outreach intents.

### 2. `PlumePrivacyUI` Reusable Views & Inline Reader Card
- **`BounceAiForensicsDrawerView.swift`** (`package struct`):
  - Atelier card/drawer displaying:
    - Target language menu (7 languages) + Audience toggle (`Plain Language` / `Mail Admin & DNS`) + Refresh & Copy Markdown buttons.
    - Root-Cause Owner badge + Retryability Verdict pill + Cache/Demo indicator.
    - Plain-language diagnosis + collapsible bilingual counterpart box.
    - Optional suggested email typo fix chip (with 1-click Copy) and batch pattern callout when multiple bounces share a domain/policy issue.
    - Ranked recovery checklist with copyable DNS/CLI snippets.
    - Primary CTA: `Draft Bilingual Outreach / Escalation`.
- **`BounceAiOutreachSheetView.swift`** (`package struct`):
  - 720×560 Atelier sheet with:
    - 4 intent pills + 7-language target selector + Regenerate button.
    - Editable `To`, `Subject`, and localized `Body` alongside Mother-Tongue Back-Translation Verification pane.
    - **Forensic Fact Guard** bar showing verified vs. missing SMTP/DSN/recipient tokens with 1-click insert.
    - Toggle: "Include bilingual reference appendix", plus `Copy Draft` and `Open in Compose` actions (sets `store.composeState`, dismisses, and calls `openWindow(id: "compose")`).
- **`BounceDiagnosticCardView.swift`** + **`BounceDiagnosticCardView+AiForensics.swift`**:
  - Add compact Sparkles pill button (`AI Decode`) in `actionRow` (opening an inline expandable `BounceAiForensicsDrawerView` inside the card) and a `.sheet` presenting `BounceAiOutreachSheetView`.
  - Orchestrate SQLite KV cache (`getTranslationCache` / `setTranslationCache`), live Responses API (`aiDraftReply` / `aiTranslateText`), and offline `--demo` fallback cleanly inside `BounceDiagnosticCardView+AiForensics.swift`.

### 3. `PlumeApp` Cross-Mailbox Bounce Radar Integration
- **`BounceRecoverySheetView.swift`** (707 lines — keep edits minimal, ≤ 35 lines added!):
  - Make `store`, `localeCode`, `isDemoActive`, `allItems`, `filteredItems`, `setFeedback` internal (remove `private` where needed by the sibling extension).
  - Add compact `@State` properties (`showAiForensicsDrawer`, `aiSelectedItemId`, `aiTargetLanguage`, `aiAudience`, `aiReport`, `aiIsRunning`, `aiErrorMessage`, `aiOutreachItem`, `aiTask`).
  - Add `aiForensicsHeaderButton` in `headerBar`, render `aiForensicsDrawerSlot` in main VStack when active, cancel `aiTask` on disappear, and attach `.sheet(item: $aiOutreachItem)` presenting `BounceAiOutreachSheetView`.
- **`BounceRecoverySheetView+AiForensics.swift`**:
  - Implement `aiForensicsHeaderButton`, `aiForensicsDrawerSlot`, item selector strip (letting the user switch which bounce item in `filteredItems` is being analyzed), `runAiForensicDecode(for:forceRefresh:)`, `copyAiForensicMarkdown()`, and Compose handoff closure.
  - Ensure `import PlumePrivacyUI` is present in `BounceRecoverySheetView+AiForensics.swift` (and `BounceRecoverySheetView.swift` if needed).

## Verification Checklist (Static / Zero-Compile Mode)
- Verify every file is strictly ≤ 800 lines (`BounceRecoverySheetView.swift` ≤ 750 lines, `BounceDiagnosticCardView.swift` ≤ 365 lines).
- Verify Swift 6 `package` / `public` visibility across `PlumePrivacyKit` -> `PlumePrivacyUI` -> `PlumeApp` (`BounceAiForensicsDrawerView` and `BounceAiOutreachSheetView` MUST be `package struct` with `package init` so `PlumeApp` can instantiate them!).
- Verify 1:1 `en` / `zh-Hans` key parity in `BounceAiForensicsL10n.swift` and complete `--demo` offline usability.
