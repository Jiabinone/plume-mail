# Daily Briefing Bilingual Executive Translation & Team Handover Studio

## Problem & Motivation
Daily Briefing (`InboxBriefingSheet`) is one of Plume Mail's highest-frequency flagship AI views, but today it is strictly monolingual (locked to the app UI locale) and purely read/triage-only:
1. Cross-border executives and bilingual teams who receive English/Japanese/Chinese emails cannot toggle a **side-by-side bilingual executive translation** of their Daily Briefing in 7 languages (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) to read or share with overseas colleagues.
2. Users cannot synthesize their Daily Briefing (plus handled/remaining status) into a **Bilingual Team Standup, Executive Status Update, or OOO Shift Handover Email** with back-translation verification and Fact Guard directly from the briefing sheet.

## Product Solution
Upgrade `InboxBriefingSheet` with a seamless **Daily Briefing Bilingual Executive Translation & Team Handover Studio**:
1. **Inline Bilingual Executive Companion (`DailyBriefingAiBilingualDrawerView`)**:
   - Triggered via a compact **"Bilingual / 双语简报"** pill in `InboxBriefingSheet`'s header bar (visible whenever `store.briefingMode == .briefing` and a briefing is loaded).
   - Allows selecting any of 7 target languages (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) and translating the entire Daily Briefing (headline, section titles, and every item summary) in a single batched `[SEG N]` request via `store.client.aiTranslateText` (injecting active Translation Glossary terms) with **12h SQLite KV Caching** (`briefing_bi:<fnv1a>`).
   - Displays an Atelier collapsible bilingual companion panel right beneath `briefingHeroCard` showing:
     - Translated Executive Headline + original headline toggle (`Bilingual` / `Translated Only`)
     - Section-by-section bilingual executive digest with urgency badges, sender/subject grounding, and handled-state markers
     - **Deterministic Briefing Fact Guard** verifying zero lost numbers, currency amounts, dates, or sender/item counts across translation
     - One-click **Copy Bilingual Markdown** and **Compose Team Handover / 生成交接邮件** CTA.
2. **Bilingual Team Standup & Shift Handover Composer (`DailyBriefingAiHandoverSheetView`)**:
   - Opened from the bilingual companion panel or header action.
   - Four executive formats:
     - `dailyStandup` (Morning/Evening Team Standup bullets: Urgent Blockers, Completed, Pending)
     - `executiveRollup` (Leadership 3-bullet status summary with risks & decisions)
     - `shiftHandover` (Cross-Timezone Shift / OOO Handover assigning open items)
     - `clientUpdate` (External-safe polite progress digest stripping internal noise)
   - Scope toggles: *All Briefing Items* vs *Remaining Unhandled Only* (respecting `handledOutcomes` from `InboxBriefingSheet`!).
   - Target language (7 languages) + Cultural Tone (*Executive Crisp*, *Warm Team*, *Formal Board*, *Action-First Bullet*) + optional custom focus note.
   - Calls real daemon AI (`store.client.aiDraftReply` anchored to the first briefing item's `messageId`, with `aiTranslateText` fallback if needed) via Responses API to generate:
     - Ready-to-send **Subject + Body** in the target language
     - **Side-by-Side Back-Translation Verification** in the user's UI language
     - **Briefing Fact Guard** (verifying dates, amounts, counts, and sender/project identifiers against the source briefing)
     - **1-Click Open in Compose** (`store.prepareNewCompose()` + pre-filled subject/body + `openWindow(id: "compose")`) and **Copy Markdown / Slack Update**.
   - Persists handover drafts in SQLite KV cache (`briefing_ho:<fnv1a>`, 12h TTL; skips `--demo` writes).

## Architecture & Owned Files
- **`PlumeProductivityKit`** (depends only on `PlumeModels`):
  - `DailyBriefingAiBilingualModels.swift`: `BriefingBilingualDisplayMode` (`bilingual`, `translatedOnly`), `BriefingTranslatedItem`, `BriefingTranslatedSection`, `BriefingFactGuardReport`, `BriefingBilingualTranslation`, `BriefingHandoverFormat` (`dailyStandup`, `executiveRollup`, `shiftHandover`, `clientUpdate`), `BriefingHandoverTone`, `BriefingHandoverScope` (`allItems`, `remainingOnly`), `BriefingHandoverDraft`, `DailyBriefingAiCacheEnvelope` (12h TTL), `DailyBriefingBilingualStudioState` (single bundled `@State` struct).
  - `DailyBriefingAiBilingualEngine.swift`:
    - Deterministic FNV-1a 64-bit cache key builders (`briefing_bi:<hex>`, `briefing_ho:<hex>`) + 12h TTL codec.
    - `[SEG N]` batch encoder & tolerant segment aligner translating `headline` + all section titles + all item summaries in one fast Responses API call.
    - Prompt builder & tolerant JSON parser for `BriefingHandoverDraft` (subject, body, backTranslation, keyCallouts).
    - Deterministic `evaluateBriefingFactGuard(sourceBriefing:translatedText:)` checking numeric amounts, dates, item counts, and key identifiers.
    - Bilingual Markdown exporter (`exportBilingualMarkdown(briefing:translation:handledIds:localeCode:)`) and Slack-friendly standup formatter.
    - Rich offline `--demo` bilingual translations & handover drafts across EN and ZH-Hans (and all 7 target languages).
  - `DailyBriefingAiBilingualL10n.swift`: Complete `en` and `zh-Hans` localization tables with 100% key parity.
- **`PlumeProductivityUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeProductivityKit`):
  - `DailyBriefingAiBilingualDrawerView.swift`: Compact Atelier card/drawer mounted inside `InboxBriefingSheet`'s scroll view showing 7-language picker, display mode switch (`Bilingual`/`Translated`), Fact Guard pill, translated headline + section/item digest, Copy Bilingual Markdown, Regenerate, and **Team Handover Studio** CTA.
  - `DailyBriefingAiHandoverSheetView.swift`: 820×580 Atelier sheet with format/scope/language/tone controls, optional guidance input, editable Subject & Body, side-by-side Back-Translation Verification card, Fact Guard pill, Copy Update, and **Open in Compose** handoff.
- **`PlumeApp`**:
  - `InboxBriefingSheet+BilingualStudio.swift`: Implements the header trigger pill, inline bilingual companion insertion, live AI translation & handover dispatch, SQLite KV caching, `--demo` offline path, and Compose handoff (`store.prepareNewCompose()` + `openWindow(id: "compose")`).
  - `InboxBriefingSheet.swift`: Ultra-minimal hook (strictly ≤ 25 lines added, keeping the 727-line file ≤ 755 lines!) adding `@Environment(\.openWindow) var openWindow`, `@State var bilingualStudioState = DailyBriefingBilingualStudioState()`, header pill call, inline drawer call inside `briefingTabContent`, and `.sheet` binding for handover studio; relaxes `handledOutcomes` and `dismiss` visibility to internal so `+BilingualStudio.swift` accesses them cleanly.

## Hard Constraints
- Zero third-party Swift dependencies; explicit module imports only.
- All production files strictly ≤ 800 lines; `InboxBriefingSheet.swift` MUST stay ≤ 760 lines!
- 100% EN/ZH-Hans L10n key parity; complete offline `--demo` support with zero network calls and zero `UserDefaults` writes.
- Fast zero-compile mode: do not write tests or invoke build/test/line-check scripts.
