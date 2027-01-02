# Ticket: AI Security & BEC/Phishing Forensic Explainer Studio (`ai-security-phishing-forensic-explainer-01`)

## Goal
Build the end-to-end **AI Security & BEC/Phishing Forensic Explainer Studio** anchored directly in `MessageDetailView+Security.swift` (both `securityWarningBanner` and `securityShieldPopoverContent`), giving users real-AI cross-language phishing/BEC forensic dissection, quoted-phrase translation, plain-language technical signal explanation, copyable out-of-band verification scripts, and one-click domain policy actions.

## Owned Paths (Strict — Do Not Modify Outside These Paths)
- `apple/Sources/PlumePrivacyKit/AiSecurityForensicModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/AiSecurityForensicEngine.swift` (new)
- `apple/Sources/PlumePrivacyKit/AiSecurityForensicL10n.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/AiSecurityForensicSheetView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/AiSecurityForensicTriggerView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Security.swift` (modify — currently 581 lines; keep final file ≤ 640 lines)

## Implementation Plan
1. **`PlumePrivacyKit/AiSecurityForensicModels.swift`**:
   - Define `AiForensicVerdict` (`safe`, `caution`, `likelyPhishing`, `highRiskBec`), `AiSocialEngineeringTactic` (`authorityImpersonation`, `artificialUrgency`, `linkSpoofing`, `paymentRedirect`, `credentialHarvest`, `attachmentLure`, `domainLookalike`), `AiForensicEvidenceQuote` (tactic, originalQuote, translatedQuote, explanation), `AiTechnicalSignalExplanation` (signalLabel, severity, plainExplanation), and `AiSecurityForensicReport` (verdict, riskScore: Int, headline, executiveSummary, detectedLanguage, evidenceQuotes, technicalExplanations, verificationChecklist: [String], outOfBandScript: String, generatedAtTs: Int64, fromCache: Bool, isDemoFallback: Bool).
2. **`PlumePrivacyKit/AiSecurityForensicEngine.swift`**:
   - Implement `buildForensicPrompt(detail:localeCode:)` assembling sender, Reply-To, subject, auth checks (SPF/DKIM/DMARC), mismatched links (`displayHost -> targetHost`), security signals, tracker count, and sanitized body excerpt (capped at ~3,200 chars), requesting strict JSON output in the user's `localeCode` with quoted evidence snippets from the source email + translations when source language differs from `localeCode`.
   - Implement resilient JSON parser (`parseForensicResponse(rawText:detail:localeCode:)`) that strips `<think>` blocks / markdown fences and merges deterministic local `translateTechnicalSignals(report:localeCode:)` if the LLM omits technical explanations.
   - Implement cache key helper (`cacheKey(messageId:localeCode:) -> "sec_forensic:\(messageId):\(localeCode)"`), Markdown report exporter (`formatMarkdownReport(...)`), and rich `--demo` offline report generator (`demoReport(for:localeCode:)`) handling high-risk phishing (e.g. PayPal link mismatch demo email), caution/external messages, and verified safe messages in both `en` and `zh-Hans`.
3. **`PlumePrivacyKit/AiSecurityForensicL10n.swift`**:
   - Provide complete `en` and `zh-Hans` localization tables for all verdicts, tactics, buttons, cards, checklist headers, domain actions, copy confirmations, and fallback/error states with 100% key parity.
4. **`PlumePrivacyUI/Views/AiSecurityForensicTriggerView.swift` & `AiSecurityForensicSheetView.swift`**:
   - `AiSecurityForensicTriggerView`: Supports `.bannerPill` (compact Atelier pill with `sparkles` + `shield.lefthalf.filled`) and `.popoverAction` (full-width card button inside the security shield popover), owning `@State private var showSheet = false` and presenting `AiSecurityForensicSheetView`.
   - `AiSecurityForensicSheetView` (780×580):
     - Header with shield/AI icon, email sender & domain subtitle, Force Refresh button, and Close button.
     - Verdict Hero Card: Risk Score badge (0–100), Verdict pill (`safe`/`caution`/`likelyPhishing`/`highRiskBec`), headline, and plain-language executive summary.
     - Social Engineering & Quoted Evidence Section: Each tactic card displays tactic badge, original foreign quote in monospaced/italic quote block, instant translated meaning in user's UI language, and forensic rationale.
     - Technical Signal Plain-Language Section: Clean cards explaining SPF/DKIM/DMARC, Reply-To mismatch, mismatched URLs, punycode, and trackers.
     - Defensive Playbook & Out-of-Band Verification Card: Actionable checklist + ready-to-copy verification script with one-click `Copy Script` button.
     - Footer bar: `Copy Markdown Report`, plus direct domain policy buttons (`Trust`, `Suspicious`, `Block`) calling `onApplyDomainPolicy(domain, level)` so users can immediately act on the verdict.
     - Real AI path: checks SQLite cache via `store.client.getTranslationCache`, calls `store.client.aiDraftReply(messageId:instruction:outputLanguage:)`, parses & persists to SQLite cache; uses `--demo` fixture path under `store.isDemoMode || store.launchDemoMode`.
5. **`PlumeApp/Views/MessageDetailView+Security.swift`**:
   - Import `PlumePrivacyUI` and `PlumePrivacyKit`.
   - Mount `AiSecurityForensicTriggerView(style: .bannerPill, ...)` in the top header `HStack` of `securityWarningBanner(_ detail:)` (after a `Spacer()`).
   - Mount `AiSecurityForensicTriggerView(style: .popoverAction, ...)` inside `securityShieldPopoverContent(_ detail:)`, passing a closure wired to `applyDomainPolicy(domain:level:detail:)`.

## Verification (Fast-Dev Mode — No Unit Tests)
- Do **not** write unit tests or run `swift test` / `cargo test`.
- Run and verify zero errors:
  1. `bash scripts/check-file-lines.sh` (all modified/created files strictly ≤ 800 lines)
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`
