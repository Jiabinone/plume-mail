# AI Context-Aware Bilingual Smart Reply Chips & Intent Studio

## Problem & Motivation
Above Plume Mail's Quick Reply bar, `QuickReplySmartChipsView` currently renders only deterministic static templates (`SmartReplyChipEngine` in `PlumeProductivityKit/SmartReplyChipsModels.swift`) limited strictly to English and Simplified Chinese. Those static chips cannot reference concrete dates, deliverables, questions, or figures from the email, cannot reply in Japanese/Korean/German/French/Spanish/Portuguese, and do not provide a native-language gloss so the user can be certain what a foreign-language chip says before inserting it.

## Product Goals
1. **Zero-Latency Baseline + Instant AI Upgrade**:
   - Keep deterministic `SmartReplyChipEngine` chips visible immediately with zero latency (and strictly preserve all security/risk suppression rules: `detail.security.requiresReplyReview`, drafts, OTPs, newsletters/promotions, automated/noreply senders).
   - Add a sleek compact `✨ AI Chips` pill right at the end of `QuickReplySmartChipsView` (and auto-show AI chips once generated/cached for the current message) that upgrades the strip into **4 context-aware bilingual AI chips** tailored directly to the open email's concrete questions, dates, and commitments.
2. **8+ Language Sender Matching & Bilingual Gloss**:
   - Automatically detect the sender's language across `EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`, `PT` (honoring any saved per-sender preference in `SenderLanguageProfileStore` when present).
   - Each `QuickReplyAiChip` carries:
     - `label`: crisp 2–5 word action label in the **user's UI language** (so even when replying in Japanese or German, the user immediately understands every chip at a glance);
     - `targetLanguage`: matched reply language;
     - `replyBody`: ready-to-send natural reply in the target language referencing real facts/dates from the email;
     - `nativeGloss`: concise meaning verification in the user's native language (when target language differs from UI language);
     - `intentBadge`: `affirm`, `clarify`, `negotiate`, or `defer` + SF Symbol;
     - `preservedFacts`: extracted key dates/numbers/entities anchored from the email.
3. **Interactive AI Smart Chips Studio Popover (`QuickReplyAiChipsPopoverView`)**:
   - Clicking the `✨ AI Chips` trigger opens an Atelier popover where users can:
     - Switch response stance (`Fast & Concise`, `Executive Diplomatic`, `Warm Collaborative`, `Firm Boundary`);
     - Override the target reply language (`TranslationTargetLanguage.allCases`);
     - Inspect all 4 AI-generated options as full bilingual cards (UI label + intent badge + target-language body + native-language gloss + preserved facts);
     - Click **Insert into Quick Reply** or **Expand to Full Compose** on any card, or click **Regenerate**.
4. **Per-Message Caching & Clean Cancellation**:
   - Cache generated chip sets in-memory keyed by `(messageId, targetLanguage, stance)` so revisiting an email renders AI chips instantaneously without duplicate API calls.
   - Cancel in-flight requests cleanly on message switch or view disappear.

## Architecture & File Plan
- `apple/Sources/PlumeProductivityKit/QuickReplyAiChipsModels.swift`: `QuickReplyAiStance`, `QuickReplyAiIntentKind`, `QuickReplyAiChip`, `QuickReplyAiChipSet`, `QuickReplyAiChipsState`, and bounded in-memory `QuickReplyAiChipsCache`.
- `apple/Sources/PlumeProductivityKit/QuickReplyAiChipsEngine.swift`: Multi-script language detector (`EN`/`ZH`/`JA`/`KO`/`DE`/`FR`/`ES`/`PT`), prompt builder for `ai.complete_text` (`scenario: "draft_reply"`), resilient JSON parser (with fenced-JSON tolerance), fact-anchor extractor, and context-aware `--demo` bilingual chip generator (tailored to the actual email subject/sender/body).
- `apple/Sources/PlumeProductivityKit/QuickReplyAiChipsL10n.swift`: Complete EN & ZH-Hans localization strings.
- `apple/Sources/PlumeProductivityUI/Views/QuickReplySmartChipsView.swift`: Extend the existing compact 103-line view to render either deterministic chips or AI-upgraded bilingual chips (with subtle sparkle tint, target-language badge, and hover help showing both reply body and native gloss), plus the `✨ AI Chips` studio trigger pill & popover presentation.
- `apple/Sources/PlumeProductivityUI/Views/QuickReplyAiChipsPopoverView.swift`: Rich Atelier popover with stance selector, language picker, loading/error states, and 4 bilingual preview cards with Insert & Expand actions.
- `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiSmartChips.swift`: `@MainActor` orchestration on `QuickReplyBarView` invoking `store.client.aiCompleteText(...)` (applying `TranslationGlossaryStore` terms and honoring local-only privacy guard & `--demo` fallback), managing cache & cancellation.
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`: Minimal surgical hook (~10 lines) storing `@State var aiChipsState = QuickReplyAiChipsState()` / `@State var aiChipsTask: Task<Void, Never>?` and delegating `smartReplyStrip` to `aiEnhancedSmartReplyStrip`.

## Constraints & Hygiene
- Zero third-party Swift packages; explicit imports only; every file strictly ≤ 800 lines (`QuickReplyBarView.swift` stays ~755 lines).
- Preserve all security suppression guards (`SmartReplyChipEngine.shouldSuppress`).
- Full EN + ZH-Hans localization parity and instant `--demo` support.
