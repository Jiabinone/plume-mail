# Spec: AI Studio UX Polish, Deep Thread Hydration, Number Matching & File-Size Hygiene

## Background & Goals
Five high-leverage UX, accuracy, and maintainability items in `CLOSING_CLEANUP_QUEUE` span Plume Mail's Reader, Security Forensic, Triage Sprint, and Compose Cross-Language studios—including three SwiftUI files sitting near the 800-line ceiling (`AiStructuredFactsSheetView.swift` 783 lines, `ThreadCopilotSheetView.swift` 779 lines, `TriageSprintSheetView.swift` 764 lines):

1. **Inline Output Language Switcher in Structured Facts Studio (`[32]`)**: Users inspecting extracted commitments/deadlines/costs in `AiStructuredFactsSheetView` currently cannot switch output language inline without closing the sheet and changing Settings.
2. **Thread Copilot Deep Local Body Hydration (`[15]`)**: `ThreadCopilotSheetView` currently injects full body text only for `store.selectedDetail`, leaving earlier/later messages in long threads as short snippets even when their full bodies are already cached locally in SQLite.
3. **Clean Security Popover Auto-Dismiss on Forensic Studio Launch (`[41]`)**: Launching the Security Forensic Studio from the shield popover's `.popoverAction` currently mounts the modal `.sheet` inside the popover rather than cleanly dismissing the parent popover first.
4. **Spelled-Out EN/ZH Number Recognition in Cross-Language Factual Verification (`[4]`)**: `ComposeCrossLangEngine.verifyFactualPreservation` flags false-positive warnings when a natural translation renders a small Arabic numeral such as `3` as `"three"` or `"三"`, or `2` as `"two"` / `"二"` / `"两"`.
5. **Proactive File-Size Hygiene (`[38]` + Reader Studio headroom)**: Splitting `TriageSprintSheetView.swift`, `AiStructuredFactsSheetView.swift`, and `ThreadCopilotSheetView.swift` into clean sibling extension files lowers all three well below the 800-line redline while keeping every module idiomatic and readable.

## Functional Design

### 1. Inline Output Language Switcher & Header Split in `AiStructuredFactsSheetView`
- **`apple/Sources/PlumeReaderUI/Views/AiStructuredFactsController.swift`**:
  - Add `package var outputLanguageOverrideByMessageId: [String: String] = [:]` and `package func effectiveOutputLanguage(for messageId: String, store: AppStore) -> String` (returning override if non-empty, else `resolvedOutputLanguage(store: store)`).
  - Extend `extract(detail:store:outputLanguageOverride:forceRefresh:)` with `outputLanguageOverride: String? = nil` (backward-compatible default): when provided (empty string clears override back to Auto), update `outputLanguageOverrideByMessageId[messageId]` and run extraction using that effective output language (hitting SQLite cache `facts:<messageId>:<outLang>` first when `!forceRefresh`).
- **`apple/Sources/PlumeReaderUI/Views/AiStructuredFactsSheetView+Header.swift`** *(new file)* & **`AiStructuredFactsSheetView.swift`** & **`AiStructuredFactsL10n.swift`**:
  - Move `headerBar` and related helper controls out of `AiStructuredFactsSheetView.swift` into `AiStructuredFactsSheetView+Header.swift` (reducing `AiStructuredFactsSheetView.swift` from 783 to ~680 lines).
  - Add a compact globe `Menu` in `headerBar` offering `Auto` + common output languages (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), highlighted when overridden. Selecting a language immediately calls `controller.extract(detail: detail, store: store, outputLanguageOverride: choice, forceRefresh: false)`.
  - Add symmetric EN / ZH-Hans keys in `AiStructuredFactsL10n.swift` for the language picker label and `"Auto"` option.

### 2. Bounded Local Deep Body Hydration in `ThreadCopilotSheetView`
- **`apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+Hydration.swift`** *(new file)* & **`ThreadCopilotSheetView.swift`** & **`ThreadCopilotL10n.swift`**:
  - Add `@State var hydratedDetailsById: [String: MessageDetail] = [:]` and `@State var isHydratingThreadBodies: Bool = false` in `ThreadCopilotSheetView.swift` (keeping `ThreadCopilotSheetView.swift` under ~715 lines by moving `nodes`, `hydratedCount`, `hydrateThreadBodiesIfNeeded()`, and the compact hydration status pill into `ThreadCopilotSheetView+Hydration.swift`).
  - When `ThreadCopilotSheetView` opens (`.task(id: effectiveThreadId)`), run `hydrateThreadBodiesIfNeeded()` asynchronously after loading cached conversation:
    - Seed `hydratedDetailsById` with `store.selectedDetail` if present.
    - For up to 8 non-selected messages in `store.threadMessages` (prioritizing most recent messages first), fetch full local bodies via `try? await store.client.readMessage(id: msg.id, allowRemote: false)` with `Task.isCancelled` checks so sheet presentation stays instant and zero remote network calls occur.
  - Pass merged `hydratedDetailsById` into `ThreadCopilotEngine.buildNodes(...)` so all multi-turn Copilot prompts and `--demo` synthesis leverage full thread bodies rather than truncated snippets.
  - Show a subtle, calm capsule pill in `threadIndexStrip` indicating `"Full text N/M"` (localized EN/ZH in `ThreadCopilotL10n.swift`) when the thread has > 1 message.

### 3. Clean Parent Popover Dismiss When Launching Security Forensic Studio
- **`apple/Sources/PlumePrivacyUI/Views/AiSecurityForensicTriggerView.swift`**:
  - Add an optional `package let onExternalPresent: (() -> Void)? = nil` parameter to `AiSecurityForensicTriggerView.init` (default `nil` preserves 100% backward compatibility for `.bannerPill` and other callers).
  - When `onExternalPresent != nil`, tapping the trigger invokes `onExternalPresent?()` instead of presenting an internal `.sheet` inside a popover; when `nil`, keep the existing self-contained `.sheet(isPresented: $showSheet)`.
  - Also add a lightweight `@MainActor @Observable package final class AiSecurityForensicSheetHost` (`package static let shared`, `package var presentedDetail: MessageDetail? = nil`) so `MessageDetailView+Security.swift` can present the sheet on the stable shield button container without adding stored properties to `MessageDetailView.swift`.
- **`apple/Sources/PlumeApp/Views/MessageDetailView+Security.swift`**:
  - In `securityShieldPopoverContent(_ detail:)`, pass `onExternalPresent` to `AiSecurityForensicTriggerView(..., style: .popoverAction)` which sets `showSecurityShieldPopover = false` and schedules `AiSecurityForensicSheetHost.shared.presentedDetail = detail` on the next main run-loop tick (so the popover closes cleanly first).
  - Attach a single `.sheet(item: ...)` host modifier on the outer shield button container in `MessageDetailView+Security.swift` rendering `AiSecurityForensicSheetView(store: store, detail: targetDetail, onApplyDomainPolicy: ...)`.

### 4. Spelled-Out English & Chinese Number Matching in `ComposeCrossLangEngine`
- **`apple/Sources/PlumeComposeKit/ComposeCrossLangEngine+NumberMatching.swift`** *(new file)* & **`ComposeCrossLangEngine.swift`**:
  - Add `ComposeCrossLangEngine.matchesSpelledNumber(token: String, in normalizedTranslated: String) -> Bool`:
    - Applies strictly to pure non-negative integer tokens (optional `,` thousands separators stripped, no currency symbol, no decimal point, no URL/email/date punctuation) with integer value in `0...99` plus round landmarks `100`, `1_000`, `10_000`.
    - Generates English spelled forms (`"zero"`..`"ninety-nine"`, both hyphenated `"twenty-one"` and space-separated `"twenty one"`, `"hundred"`, `"thousand"`) and matches with ASCII word boundaries (`(?<![a-z])<word>(?![a-z])`) so `"one"` never false-matches `"phone"` or `"done"`.
    - Generates Chinese numeral forms (`"零"`, `"〇"`, `"一"`..`"九十九"`, including `"两"` for `2`, `"十"` / `"一十"`, `"二十"`..`"九十九"`, `"一百"` / `"百"`, `"一千"`, `"一万"`).
  - In `ComposeCrossLangEngine.verifyFactualPreservation(original:translated:)`, if a token is not found literally/without commas, also check `matchesSpelledNumber(token: compactToken, in: normalizedTranslated)` before reporting it as missing.

### 5. Structural Split of `TriageSprintSheetView.swift` (`764 -> ~480` lines)
- **`apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView+AiCopilot.swift`** *(new file)* & **`TriageSprintSheetView.swift`**:
  - Extract the AI Sprint Copilot UI sections and action/prefetch logic (`scheduleNextCardPrefetch`, `publishAdvice`, `ensureAiAdvice`, `handleAcceptAiRecommendation`, `handleApplySuggestedLabel`, plus the AI copilot recommendation/bilingual card view builders) into `TriageSprintSheetView+AiCopilot.swift`.
  - Keep 100% identical runtime behavior, keyboard shortcuts (`g` accept recommendation, `e`/`d`/`u`/`s`/`h`/`r`/`z`), and `--demo` experience while bringing both files well under 550 lines.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; pure SwiftUI + Foundation only.
- Do not edit `MessageDetailView.swift` (keep all security changes inside `MessageDetailView+Security.swift` and `AiSecurityForensicTriggerView.swift`).
- Keep every modified and newly created `.swift` file strictly `<= 800` lines (target `<= 720` lines on split files).
- 100% EN / ZH-Hans key parity in `AiStructuredFactsL10n.swift` and `ThreadCopilotL10n.swift`.
- Fast zero-compile development mode: do NOT write unit tests and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.