# AI Snoozed Queue Wake-Up Strategist & Bilingual Re-Entry Studio

## 1. Goal & User Value

`--view snoozed` (`SnoozedQueueBarView`) and `SmartSnoozePaletteView` currently provide purely time-bucket filtering (`All`, `Waking Today`, `Tomorrow`, `This Week`, `Later`) and manual reschedule buttons with zero AI or cross-language support. In real cross-border work, users snooze foreign-language emails across timezones ("reply to Tokyo partner Tuesday", "review German NDA next week") and hit three chronic pain points:

1. **Snooze-Drift Risk**: An email containing an embedded deadline or RSVP cutoff was snoozed *past* or dangerously close to its actual due date.
2. **Cold Re-Entry Friction**: When a foreign-language thread wakes up days later, the user wastes minutes re-reading to remember *why* they snoozed it, what was promised, and what numbers/dates matter.
3. **Cross-Language Restart Overhead**: Writing a polite, culturally appropriate "picking this back up / asking for a short extension / confirming deliverable" reply in the counterparty's language requires switching tools.

This feature adds an end-to-end **AI Snoozed Queue Wake-Up Strategist & Bilingual Re-Entry Studio** directly inside `SnoozedQueueBarView` and an **AI Smart-Wake Suggestion Chip** inside `SmartSnoozePaletteView`.

## 2. Architecture & Module Boundaries

- **Pure-Swift Domain Kit (`PlumeTriageKit`, depends only on `PlumeModels` + `Foundation` + `NaturalLanguage`)**:
  - `SnoozedAiReentryModels.swift`: Data models (`SnoozedWakeVerdict`, `SnoozedReentryIntent`, `SnoozedReentryTone`, `SnoozedAiAuditItem`, `SnoozedAiQueueAuditResult`, `SnoozedAiReentryDraftResult`, `SnoozedAiSmartWakeHint`, `SnoozedAiFactGuardReport`, `SnoozedAiCacheEnvelope`).
  - `SnoozedAiReentryL10n.swift`: Full symmetric EN + ZH-Hans localization tables (`snoozed_ai.*` keys).
  - `SnoozedAiReentryEngine.swift`:
    - Language auto-detection (EN/ZH/JA/KO/FR/DE/ES) via Unicode scalar + `NLLanguageRecognizer` + `EmailTranslationHelper`.
    - Deterministic deadline/snooze-drift extractor (detects ISO/natural dates, currencies, amounts, IDs, URLs) for fast offline pre-analysis & Fact Guard verification.
    - Prompt builders for: (a) Queue Wake-Up & Snooze-Drift Audit, (b) Selected-Message Bilingual Re-Entry Brief & Cross-Language Reply with Side-by-Side Back-Translation, (c) Smart-Snooze Optimal Wake Hint.
    - Resilient JSON/Markdown response parser with fallback recovery.
    - Active Glossary prompt injection (`TranslationGlossaryEntry` -> preserve/map rules) & `TranslationGlossaryParam` conversion.
    - FNV-1a 64-bit cache key builder (`snoozed_ai_audit_v1:*`, `snoozed_ai_reply_v1:*`, `snoozed_ai_hint_v1:*`) with 6-hour TTL envelope serialization.
    - Deterministic **Fact Guard** verifying numbers, currencies, dates, percentages, emails, and URLs are preserved between source email and AI re-entry brief/reply.
    - Rich realistic `--demo` mode engine generating authentic multilingual snoozed scenarios (EN/JA/DE/ZH threads including a snooze-drift contract deadline, an upcoming Tokyo partner check-in, and a safe-to-defer quarterly invoice).
- **UI Kit (`PlumeTriageUI`, depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`)**:
  - `SnoozedAiReentryDrawerView.swift`: Compact Atelier drawer card (collapsible inline or embedded inside the studio) showing Queue Snooze-Drift summary pills (`Wake Early`, `On Track`, `Safe to Defer`), per-item bilingual rationale, and one-click `Wake Now` / `Apply Suggested Wake` buttons.
  - `SnoozedAiReentrySheetView.swift` (`package struct` with `package init` for `PlumeApp`): Full two-pane Atelier Studio Sheet (`820x600`):
    - **Left Pane (Queue Wake-Up Audit)**: Lists snoozed messages with verdict badges (`Wake Early` / `On Track` / `Safe to Defer`), embedded deadline pill, detected language pill, current vs. AI-suggested wake timestamp, and quick apply button.
    - **Right Pane (Bilingual Re-Entry & Cross-Language Reply)**:
      - **Bilingual Re-Entry Brief Card**: "Why Snoozed / Original Ask", "Key Facts & Deadlines", "Suggested Next Step" with toggleable source/target or side-by-side bilingual display + Fact Guard verification pill + Glossary lock badge.
      - **Cross-Language Restart Composer**: Target language picker (auto-matched to sender language, supports EN/ZH/JA/DE/FR/ES/KO), Re-Entry Intent segmented pills (`Pick Back Up`, `Confirm Deliverable`, `Polite Extension`, `Close Loop`), Cultural Tone selector (`Executive`, `Warm`, `Diplomatic`), Generate/Regenerate button (with cancellation support), editable target-language draft + **Side-by-Side Back-Translation** in the user's UI language.
      - **Actions**: `Open in Compose & Wake`, `Open in Compose`, `Copy Bilingual`, `Apply Suggested Wake Time`, `Wake Now`.
  - `SmartSnoozePaletteView.swift` + `SmartSnoozePaletteView+AiWakeHint.swift`:
    - Adds a compact, non-intrusive **AI Smart-Wake Chip** below the natural-language input bar in `SmartSnoozePaletteView` that analyzes the target message(s) (deadline + sender timezone/language) and suggests an optimal wake date/time with a 1-line bilingual rationale and one-click Apply (which immediately snoozes to that timestamp).
- **App Shell Wiring (`PlumeApp`)**:
  - `SnoozedQueueBarView.swift` + `SnoozedQueueBarView+AiReentry.swift`:
    - Adds a sleek Atelier `AI Re-Entry` trigger pill in `SnoozedQueueBarView`'s action row (showing drift alert badge when snooze-drift risk is detected) plus an optional compact collapsible AI Wake-Up summary strip (`SnoozedAiReentryDrawerView`) and `.sheet` binding to `SnoozedAiReentrySheetView`.
    - Explicit `import PlumeTriageUI` and `import PlumeTriageKit` (no `@_exported import`).

## 3. Live AI & Caching Contract

- **Live AI Transport**: When `!isDemoActive && store.aiConfig.enabled`, calls `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` (backed by Rust `plume-ai` Responses API `/responses` with structured tone & glossary support).
- **SQLite Persistent Cache**: Reads/writes FNV-1a keyed JSON envelopes via `store.client.getTranslationCache(key:)` and `store.client.setTranslationCache(key:contentJson:)` (6-hour TTL, skipped for demo results, bypassable via Refresh).
- **Glossary Synchronization**: Calls `store.configureTranslationGlossaryForCurrentMode()` and includes `TranslationGlossaryStore.shared.glossaryFingerprint` in cache keys so glossary edits invalidate stale AI outputs.
- **Demo & Unconfigured Fallback**: When `--demo` is active or AI is not configured, seamlessly renders deterministic high-fidelity bilingual demo outputs (with a clear Demo/Local indicator badge — never disabled dead buttons or empty errors).

## 4. Visual & UX Guardrails

- Strict adherence to Atelier palette tokens (`palette.surfaceCard`, `palette.accentAi`, `palette.accentWarning`, `palette.borderSubtle`), `PlumeTypography`, `PlumeMetrics`, and `PlumeMotion.adaptive(..., reduceMotion: reduceMotion)`.
- All text buttons use `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)` where appropriate to avoid cramped wrapping in both EN and ZH-Hans.
- Every production file stays strictly **≤ 800 lines** (split cleanly across Models / L10n / Engine / Drawer / Sheet / Extension).
