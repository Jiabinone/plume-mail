# Instant Context-Aware Smart Reply Chips in Quick Reply Bar

## Problem Statement
In daily email triage, a huge share of replies are short, predictable acknowledgments, scheduling confirmations, or document-review updates ("Sounds good, I'll be there", "Thanks, I'll review and follow up today", "收到，今天内确认回复"). Today users must click into Quick Reply and type or open a templates popover every time. Adding zero-latency, context-aware EN/ZH Smart Reply Chips directly above the Quick Reply Bar lets users respond in 1 click + `⌘↩` without waiting for an LLM round-trip.

## Goals & Non-Goals
- **Goals**:
  - **Zero-Latency Deterministic Smart Reply Engine (`PlumeModels`)**:
    - Detect message language (`zh` if CJK characters cross threshold in subject/body, else `en`).
    - Automatically **suppress chips** when replying makes no sense: `no-reply` / `noreply` / `donotreply` / `mailer-daemon` / `notifications@` senders, OTP/verification emails (`otpCode != nil`), newsletters/promotions (`category == .newsletter || category == .promotion`), drafts, or messages in Trash/Sent.
    - Classify reply intent deterministically from subject, snippet/body text, attachment presence, and calendar invite presence:
      1. `.calendarInvite` (`.ics` invite or meeting/calendar keywords)
      2. `.scheduling` (time proposal / reschedule / availability questions)
      3. `.documentReview` (attachments present or PR/doc/invoice/contract review keywords)
      4. `.questionOrApproval` (question marks / "could you" / "confirm" / "是否" / "确认" / "审批")
      5. `.generalFollowUp` (fallback for normal human emails)
    - Return 3 concise, natural, distinct chips per intent in the detected language (each chip has a short capsule `label` for the pill UI and a clean `body` with optional sender greeting).
  - **1-Click Expand & Fill in `QuickReplyBarView`**:
    - Render a compact, single-row horizontal Atelier pill strip (`QuickReplySmartChipsView`) cleanly integrated at the top of `QuickReplyBarView` (visible when `draftText.isEmpty` and chips are non-empty, automatically tucking away once the user starts typing or after inserting so the bar stays uncluttered!).
    - Clicking any chip expands `QuickReplyBarView` (if collapsed), inserts the chip's reply body into `draftText`, and focuses the editor ready for immediate `⌘↩` send.
    - Full `accessibilityReduceMotion` support, hover border/tint polish, and zero third-party dependencies.
  - **Seamless `--demo` Showcase**:
    - Existing demo messages (human colleague emails, meeting invites, document reviews) immediately trigger rich EN/ZH chips when viewed in `--view unified_inbox` while demo OTP/newsletter/promo emails cleanly suppress chips.
- **Non-Goals**:
  - Touching `MessageDetailView.swift`, `ComposeWindowView.swift`, `PlumeClient`, or Rust daemon code.
  - Making blocking network/AI calls on every message selection (all chip generation is 0ms local deterministic Swift).

## Architecture & File Layout
1. `apple/Sources/PlumeModels/SmartReplyChipsModels.swift` *(new)*:
   - `SmartReplyLanguage: String, Equatable, Sendable` (`.en`, `.zh`).
   - `SmartReplyIntent: String, Equatable, Sendable` (`.calendarInvite`, `.scheduling`, `.documentReview`, `.questionOrApproval`, `.generalFollowUp`).
   - `SmartReplyChip: Identifiable, Equatable, Sendable` (`id`, `label`, `body`, `icon`, `intent`).
   - `SmartReplyChipEngine`:
     - `shouldSuppress(detail: MessageDetail, selfEmail: String?) -> Bool`
     - `detectLanguage(subject: String, body: String) -> SmartReplyLanguage`
     - `detectIntent(detail: MessageDetail) -> SmartReplyIntent`
     - `suggestions(for detail: MessageDetail, selfEmail: String?, fallbackLocaleCode: String) -> [SmartReplyChip]`
2. `apple/Sources/PlumeModels/SmartReplyChipsL10n.swift` *(new)*:
   - Complete EN/ZH strings for UI header/accessibility labels (`quick_reply.smart_chips.accessibility_group`, `quick_reply.smart_chips.insert_hint`) and the 3×5 intent chip labels & bodies in both EN and ZH with full key parity.
3. `apple/Sources/PlumeApp/Views/QuickReplySmartChipsView.swift` *(new)*:
   - Clean horizontal scrollable pill bar using `PlumePalette`, `PlumeMetrics`, `PlumeTypography`, and `PlumePressButtonStyle` (subtle capsule background, SF Symbol icon, 1-line label, hover highlight, tooltip showing full reply preview).
4. `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`:
   - Minimal ~20-line integration hook: compute `smartReplyChips` via `SmartReplyChipEngine.suggestions(...)`, display `QuickReplySmartChipsView` above `collapsedBar` / inside `expandedComposer` when `!smartReplyChips.isEmpty && draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty`, and handle chip tap by setting `draftText = chip.body` and calling `expandAndFocus(consumeLaunchFlag: false)`. Keeps `QuickReplyBarView.swift` (~680 lines) well below the 800-line redline.
5. `apple/Tests/PlumeModelsTests/SmartReplyChipsTests.swift` *(new)*:
   - Unit tests verifying:
     - Suppression on `noreply@`, OTP emails, newsletters/promotions, drafts, and self-sent emails.
     - Language detection (ZH vs EN vs mixed).
     - Intent classification across all 5 categories.
     - Non-empty, distinct 3-chip output and EN/ZH localization key parity.

## Acceptance Criteria
1. Opening a normal human email in `--view unified_inbox` displays 3 context-aware Smart Reply Chips directly above the Quick Reply Bar in the email's language (EN or ZH).
2. Opening an OTP, newsletter, promotion, or `no-reply` email cleanly suppresses Smart Reply Chips.
3. Clicking a chip expands Quick Reply, fills the draft text, focuses the editor, and hides the chip strip until the draft is cleared.
4. Zero third-party dependencies; all files ≤ 800 lines; `swift test --package-path apple --disable-xctest` and `bash scripts/build-macos-app.sh --fast --install` pass.
5. Visual QA via Zero-Hijack combo + `decision-gate` passes in light/dark & EN/ZH modes.
