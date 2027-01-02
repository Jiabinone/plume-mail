# Ticket 01: AI Studio UX Polish, Deep Thread Hydration, Number Matching & File-Size Hygiene

- **ID**: `ai-studio-reader-triage-security-ux-hardening-01`
- **Spec**: `docs/specs/ai-studio-reader-triage-security-ux-hardening.md`
- **Type**: Cleanup / Hardening (`is_cleanup: true`)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`, `--view needs_reply`)

## Owned Paths (Strict Exclusivity)
- `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine.swift`
- `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine+NumberMatching.swift` *(new)*
- `apple/Sources/PlumeReaderKit/AiStructuredFactsL10n.swift`
- `apple/Sources/PlumeReaderKit/ThreadCopilotL10n.swift`
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsController.swift`
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsSheetView+Header.swift` *(new)*
- `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView.swift`
- `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+Hydration.swift` *(new)*
- `apple/Sources/PlumePrivacyUI/Views/AiSecurityForensicTriggerView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Security.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView+AiCopilot.swift` *(new)*

> Do NOT modify any file outside this list (in particular, do NOT modify `MessageDetailView.swift`).

## Implementation Tasks

### 1. Inline Output Language Switcher & Header Split in `AiStructuredFactsSheetView`
1. Update `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsController.swift`:
   - Add `package var outputLanguageOverrideByMessageId: [String: String] = [:]`.
   - Add `package func effectiveOutputLanguage(for messageId: String, store: AppStore) -> String` (uses trimmed non-empty override if present, otherwise `resolvedOutputLanguage(store: store)`).
   - Add optional `outputLanguageOverride: String? = nil` parameter to `extract(detail:store:outputLanguageOverride:forceRefresh:)` (when non-nil, stores trimmed override or clears when empty, then resolves `outLang` via `effectiveOutputLanguage(for:store:)`).
   - Update `loadCachedIfAvailable(for:store:)` to also read `effectiveOutputLanguage(for:store:)`.
2. Create `apple/Sources/PlumeReaderUI/Views/AiStructuredFactsSheetView+Header.swift` and update `AiStructuredFactsSheetView.swift`:
   - Move `headerBar` into `AiStructuredFactsSheetView+Header.swift` (bringing `AiStructuredFactsSheetView.swift` well below 700 lines; promote only the needed helpers/properties from `private` to `internal`).
   - Add a compact globe language `Menu` in `headerBar` listing `Auto` (clears override) + `中文 (zh-Hans)`, `English (en)`, `日本語 (ja)`, `한국어 (ko)`, `Français (fr)`, `Deutsch (de)`, `Español (es)`, with checkmark on the active choice.
   - Selecting any option immediately calls `Task { await controller.extract(detail: detail, store: store, outputLanguageOverride: code, forceRefresh: false) }`.
3. Add symmetric EN / ZH-Hans keys in `apple/Sources/PlumeReaderKit/AiStructuredFactsL10n.swift` (`facts.sheet.language.menu`, `facts.sheet.language.auto`).

### 2. Bounded Local Deep Body Hydration in `ThreadCopilotSheetView`
1. Create `apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView+Hydration.swift` and update `ThreadCopilotSheetView.swift`:
   - Add `@State var hydratedDetailsById: [String: MessageDetail] = [:]` and `@State var isHydratingThreadBodies: Bool = false` on `ThreadCopilotSheetView`.
   - Move `nodes` and add `hydratedMessageCount`, `hydrateThreadBodiesIfNeeded()`, and `hydrationStatusPill` in `ThreadCopilotSheetView+Hydration.swift` (bringing `ThreadCopilotSheetView.swift` down to ~710 lines).
   - In `.task(id: effectiveThreadId)`, call `await loadCachedConversation()` and `await hydrateThreadBodiesIfNeeded()`:
     - Seed `hydratedDetailsById` with `store.selectedDetail`.
     - Iterate up to 8 non-selected `store.threadMessages` (newest first), calling `try? await store.client.readMessage(id: msg.id, allowRemote: false)` with `Task.isCancelled` guards and updating `hydratedDetailsById[msg.id]`.
   - Display `hydrationStatusPill` inside `threadIndexStrip` when `nodes.count > 1`, showing loading state or localized `"Full text %lld/%lld"` badge.
2. Add symmetric EN / ZH-Hans keys in `apple/Sources/PlumeReaderKit/ThreadCopilotL10n.swift` (`thread.copilot.hydration.loading`, `thread.copilot.hydration.ready`).

### 3. Clean Security Shield Popover Auto-Dismiss on Forensic Studio Launch
1. Update `apple/Sources/PlumePrivacyUI/Views/AiSecurityForensicTriggerView.swift`:
   - Add `@MainActor @Observable package final class AiSecurityForensicSheetHost` (`package static let shared = AiSecurityForensicSheetHost()`, `package var activeDetail: MessageDetail? = nil`, `package func present(_ detail: MessageDetail)`).
   - Add optional `package let onExternalPresent: (() -> Void)? = nil` to `AiSecurityForensicTriggerView` (default `nil`).
   - When `onExternalPresent != nil`, button tap calls `onExternalPresent?()` and skips presenting the internal `.sheet`; when `nil`, preserve current internal `.sheet(isPresented: $showSheet)` behavior unchanged.
2. Update `apple/Sources/PlumeApp/Views/MessageDetailView+Security.swift`:
   - In `securityShieldPopoverContent(_ detail:)`, pass `onExternalPresent:` to `AiSecurityForensicTriggerView(..., style: .popoverAction)` which sets `showSecurityShieldPopover = false` and dispatches `AiSecurityForensicSheetHost.shared.present(detail)` asynchronously on `@MainActor` (e.g. `Task { @MainActor in try? await Task.sleep(for: .milliseconds(120)); AiSecurityForensicSheetHost.shared.present(detail) }`) so the popover finishes dismissing cleanly before the modal sheet opens.
   - Attach a small `private struct AiSecurityForensicHostSheetModifier: ViewModifier` (holding `@Bindable var host = AiSecurityForensicSheetHost.shared`) onto the outer shield button view right alongside `.popover(isPresented: $showSecurityShieldPopover)` so the `.sheet(item: $host.activeDetail)` lives on the stable parent view rather than inside the popover!

### 4. Spelled-Out English & Chinese Number Matching in `ComposeCrossLangEngine`
1. Create `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine+NumberMatching.swift`:
   - Add `internal static func matchesSpelledNumber(token: String, in normalizedTranslated: String) -> Bool`:
     - Only triggers when `token` (after stripping commas) consists strictly of ASCII digits and parses to `Int` in `0...99` or `[100, 1000, 10000]`.
     - Computes English words (`"zero"`..`"ninety-nine"`, supporting both `"twenty-one"` and `"twenty one"`, `"hundred"`, `"thousand"`) and matches them with ASCII letter boundary checks so `"one"` does not match `"phone"` / `"done"`.
     - Computes Chinese numeral spellings (`"零"`, `"〇"`, `"一"`..`"九十九"`, `"两"` for `2`, `"十"` / `"一十"`, `"百"`, `"一百"`, `"千"`, `"一千"`, `"万"`, `"一万"`) and matches against `normalizedTranslated`.
2. Update `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine.swift`:
   - In `verifyFactualPreservation(original:translated:)`, check `|| matchesSpelledNumber(token: compactToken, in: normalizedTranslated)` alongside the literal and comma-stripped checks.

### 5. Modular File-Size Split of `TriageSprintSheetView.swift`
1. Create `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView+AiCopilot.swift` and update `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView.swift`:
   - Move AI Sprint Copilot UI sections and async helper methods (`scheduleNextCardPrefetch`, `publishAdvice`, `ensureAiAdvice`, `handleAcceptAiRecommendation`, `handleApplySuggestedLabel`, and AI copilot banner/advice card builders) into `TriageSprintSheetView+AiCopilot.swift`.
   - Change only the required `@State` / helper declarations from `private` to `internal` so both files compile cleanly in `PlumeTriageUI`, keeping both files comfortably around 300–520 lines with zero behavioral changes.

## Constraints & Zero-Compile Delivery Contract
- **极速零编译模式（必须严格遵守）**：**严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。全仓编译、行数红线与实景 AI/UI 验收将在集中验收轮统一执行。
- 工人交付前须人工逐文件核对：
  1. Swift 6 `Sendable` / `@MainActor` / `public` / `package` / `internal` 访问控制与 `import` 完整无缺（注意 `MessageDetail: Identifiable` 或使用轻量 wrapper `struct PresentedForensicDetail: Identifiable { let id: String; let detail: MessageDetail }` 若 `MessageDetail` 未直接遵循 `Identifiable`）；
  2. 所有新增与改动 `.swift` 文件严格控制 **≤ 800 行**（拆分后的 3 个大文件均应明显回落至 ≤ 720 行）；
  3. `AiStructuredFactsL10n.swift` 与 `ThreadCopilotL10n.swift` 新增键 EN / ZH-Hans 100% 对称；
  4. `--demo` 模式下语言切换、线程正文补齐、安全弹窗自动关闭再开鉴证台、Triage Sprint AI 建议与跨语言数字核验全部真实可用、无假按钮。
- 完成后直接按流式交付契约提交打包。