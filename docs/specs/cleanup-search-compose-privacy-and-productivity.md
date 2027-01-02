# Remote OR-Search, Compose, Privacy & Productivity Studios Cleanup Hardening Spec

## Goal
Resolve the remaining 10 queued cleanup items spanning Rust remote provider search (`plume-imap`, `plume-gmail`, `plume-graph`) and Swift Compose, Privacy, and Productivity AI studios, strictly honoring `#![forbid(unsafe_code)]`, ≤ 800-line file limits, EN/ZH key parity, and zero-overlap module ownership.

## Scope & Functional Requirements

### 1. Remote IMAP / Gmail / Graph OR-Group Query Expansion (`[1]`)
- Parse pipe-separated OR-groups (`a|b|c`, e.g., `invoice|发票|請求書` or mixed tokens `from:alice invoice|发票`) in provider `search_remote`:
  - **IMAP (`crates/plume-imap/src/sync.rs`)**: For standard IMAP servers, translate each `a|b|c` group into RFC 3501 nested `OR TEXT "a" (OR TEXT "b" TEXT "c")` criteria combined with other terms; for Gmail IMAP (`X-GM-RAW`), expand `a|b|c` into `(a OR b OR c)`.
  - **Gmail API (`crates/plume-gmail/src/sync.rs`)**: Rewrite `a|b|c` tokens into Gmail search syntax `(a OR b OR c)` (quoting alternatives containing spaces) before sending `q`.
  - **Microsoft Graph (`crates/plume-graph/src/search.rs` + `crates/plume-graph/src/lib.rs`)**: Add a small `search.rs` helper module (keeping `lib.rs` ≤ 800 lines) that formats `a|b|c` tokens into KQL `("a" OR "b" OR "c")` inside `$search`.

### 2. Chinese Numeral Idiom Disambiguation & Cross-Language Draft Evolution Guard (`[3]`, `[21]`)
- In `ComposeCrossLangEngine+NumberMatching.swift`, keep the exact `matchesSpelledNumber(token:in:)` API signature while guarding single-character Chinese numerals (`一`..`九`, `十`, `百`, `千`, `万`) against non-numeric idioms/fixed phrases (e.g., `一起`, `一定`, `一般`, `一直`, `一样`, `一切`, `一致`, `一下`, `一些`, `一边`, `万一`, `不一`, `唯一`, `统一`, `不二`, `独一无二`, `三番五次`, `五花八门`, `七上八下`, `十全十美`, `百忙`, `千万`) unless accompanied by numeric/quantifier context (measure words, dates, currency, `%`, `第`, adjacent numerals).
- In `DraftEvolutionAiEngine.swift`, verify both directions of `verifyFactPreservation`: Arabic digits in source matching spelled EN/ZH numbers in target (already calling `ComposeCrossLangEngine.matchesSpelledNumber`), plus reverse matching when a source draft uses spelled numbers and the localized/evolved draft converts them to Arabic digits.

### 3. Mail Merge Debounced Auto-Refresh Back-Translation (`[6]`)
- Extract back-translation refresh helpers into `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView+BackTranslation.swift` (keeping `ComposeMailMergeAiStudioSheetView.swift` safely ≤ 800 lines).
- Add a compact "Auto-refresh" toggle (default off or persisted per-session) paired with the existing stale back-translation badge: when enabled, editing subject/body schedules a 1.2s debounced `onRefreshBackTranslation(lang)` task (canceled on further edits, language change, or sheet disappear) and clears the dirty badge upon completion.

### 4. Recurring Email Strategist Cache-First Option Switching (`[12]`)
- In `RecurringAiMultilingualSheetView.swift` and `RecurringEmailsStudioSheetView+AiStrategist.swift`, separate `onOptionChanged: () -> Void` (cache-first `forceRefresh: false`) from `onRegenerate: () -> Void` (`forceRefresh: true`).
- Switching `targetLanguage` or `tone` calls `onOptionChanged()` so previously generated `(language, tone)` variants load instantaneously from SQLite KV cache, while clicking the explicit Regenerate button still forces fresh AI generation.

### 5. Bounce/NDR Forensics Native 7-Language Offline Templates (`[13]`)
- Extract `composeLocalizedTemplate(...)` from `BounceAiForensicsEngine.swift` into `apple/Sources/PlumePrivacyKit/BounceAiForensicsEngine+Templates.swift` (bringing `BounceAiForensicsEngine.swift` well below 750 lines).
- Implement full native offline templates for `ja`, `ko`, `fr`, `de`, and `es` (alongside `en` and `zhHans`) across all 4 `BounceAiOutreachIntent` cases instead of English text prefixed with `[日本語]`.

### 6. Compose Per-Language Automatic Signature Selection Hint (`[17]`)
- In `SignatureAiLocalizerEngine.swift`, add `suggestedLocalizedProfile(forText:profiles:activeSignatureText:) -> (profile: SignatureProfile, language: TranslationTargetLanguage)?` that detects the active thread/draft language and checks whether `SignatureStudioStore.shared.profiles` contains a saved localized signature matching that language whose body differs from the currently active signature.
- Add `apple/Sources/PlumeApp/Views/ComposeWindowView+SignatureHint.swift` and mount a subtle dismissible one-click hint chip in `ComposeWindowView+Header.swift` ("Match [Language] signature · Switch") that swaps the trailing signature via `ComposeSignatureHelper.swapSignature(in:from:to:)` and updates `mirroredDraftSignature`.

### 7. Tracker Radar Quick Opt-Out Shortcut Symmetry (`[18]`)
- In `TrackerRadarRowViews.swift` and `TrackerRadarSheetView.swift`, complement the existing Host-row quick Opt-Out shortcut by adding an optional `onQuickOptOut: ((TrackerVendorRollup) -> Void)? = nil` capsule shortcut on `TrackerRadarVendorRowView` wired to open the AI Opt-Out studio pre-targeted at that vendor's primary domain/senders.

### 8. Compose Deliverability Short-Link Remediation Helper (`[24]`)
- In `ComposeDeliverabilityAiEngine.swift`, `ComposeDeliverabilityAiL10n.swift`, and `ComposeDeliverabilityAiCoachSheetView.swift`, detect when a rewritten variant still contains a preserved URL shortener (e.g. `bit.ly`, `tinyurl.com`, `t.co`, `goo.gl`, `ow.ly`, `is.gd`) that causes a remaining deliverability score penalty.
- Render an inline "Replace Short Link" remediation bar allowing the user to paste a canonical primary-domain URL, immediately replacing the short link in the active variant and recomputing its deliverability score (able to reach 100/100) and Fact Guard status cleanly.

### 9. Daily Briefing Bilingual Missing `[SEG N]` Auto-Retry Recovery (`[26]`)
- Create `apple/Sources/PlumeProductivityKit/DailyBriefingAiBilingualEngine+Recovery.swift` (keeping `DailyBriefingAiBilingualEngine.swift` ≤ 800 lines) with helpers to detect omitted `[SEG N]` indices from a raw translation response, build a compact targeted retry payload containing ONLY the missing segments, and merge recovered segment translations into the final `BriefingBilingualTranslation`.
- Wire one automatic targeted retry in `InboxBriefingSheet+BilingualStudio.swift` inside `loadBilingualTranslation` whenever live `aiTranslateText` omits any `[SEG N]` markers before caching.

## Constraints
- Rust `#![forbid(unsafe_code)]`; no third-party Swift packages.
- Every `.rs` and `.swift` file must remain strictly ≤ 800 lines.
- Symmetric EN/ZH localization keys and clean `--demo` isolation.
