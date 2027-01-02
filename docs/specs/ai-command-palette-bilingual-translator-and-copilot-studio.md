# Spec: Command Palette (`Cmd+K`) Instant Bilingual AI Translator & Glossary-Locked Quick Rewrite Studio

## Problem & Product Opportunity
Cross-language knowledge workers frequently need a 2-second, keyboard-first translation or tone polish without opening a full Compose window or leaving their current inbox view — e.g. translating a quick phrase into Japanese/English/German while triaging, checking how a glossary term should be rendered, or grabbing a bilingual translation of the currently selected email's subject and snippet. Today, `CommandPaletteView` (`Cmd+K`) supports `#` Labels/Views, `@` Messages, and `>` Actions, plus natural-language snooze/label/move smart actions, but has **no instant AI translation or cross-language quick-draft mode**.

## Goals
1. Add a first-class **`tr:` / `翻译:` AI Translate Scope** (`.aiTranslate`) inside `CommandPaletteView` (`Cmd+K`) selectable via the scope chip strip or by typing natural shorthand prefixes:
   - `tr <text>`, `tr: <text>`, `翻译 <text>`, `翻译: <text>`
   - Explicit target-language shorthand: `tr->en <text>`, `tr->zh <text>`, `tr->ja <text>`, `tr->ko <text>`, `tr->fr <text>`, `tr->de <text>`, `tr->es <text>` (and `tr:ja ...`).
2. Render an inline, keyboard-friendly **`CommandPaletteAiTranslatorCardView`** directly inside the Command Palette floating glass panel (zero extra modal hop) featuring:
   - **Auto-Detected Source Language & Smart Target Default**: Chinese/Japanese/Korean input auto-targets English (`en`); English/Latin input auto-targets `zh-Hans` (unless overridden by shorthand `tr->xx` or the inline 7-language pill bar).
   - **Tone Selector**: `Executive`, `Natural`, `Diplomatic`, `Concise` passed directly to `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`.
   - **Active Glossary Lock Integration**: Matches entries from `TranslationGlossaryStore.shared` against the input text, sends `rpcGlossaryParams` to the Rust Responses API RPC, and renders matched term-lock pills.
   - **Back-Translation Confidence Check & Fact Guard**: Optional 1-click or auto back-translation into the source language plus deterministic Fact Guard verifying numbers, dates, currencies, URLs, and emails survive intact.
   - **Selected-Email Quick Translate**: When the input text is empty in `tr:` mode (or via a 1-click chip), translates the currently selected email's subject & snippet immediately right inside `Cmd+K`.
   - **1-Keystroke Delivery**: `Copy Translation`, `Copy Bilingual Pair`, `Swap Languages`, and `Send to Compose` (opens a new Compose draft prefilled with the translated text).
3. Cache live translations in SQLite KV (`translation.cache_get` / `translation.cache_set`, 24h TTL) strictly when `!store.isDemoMode`, and provide instant, rich deterministic translations in `--demo` mode (covering selected demo emails + common quick-translate samples).

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (depends only on `PlumeModels`):
  - `CommandPaletteJumpModels.swift`: Add `.aiTranslate` case to `CommandPaletteScope` with prefix `"tr:"` and parse `tr:`, `tr `, `tr->xx `, `翻译:`, `翻译 ` cleanly without interfering with normal searches.
  - `CommandPaletteJumpL10n.swift`: Add symmetric EN/ZH strings for `.aiTranslate` chip and empty/hint text.
  - `CommandPaletteAiTranslatorModels.swift`: `CommandPaletteAiTone`, `CommandPaletteAiParsedInput`, `CommandPaletteAiTranslationResult`, `CommandPaletteAiCacheEnvelope`.
  - `CommandPaletteAiTranslatorEngine.swift`: Shorthand parser (`tr->ja ...`), script/source language auto-detector, smart default target resolver, active `TranslationGlossaryEntry` matcher, Fact Guard verifier, FNV-1a SQLite KV cache key (`palette_tr_v1:<hash>`), and deterministic `--demo` bilingual translator across all 7 languages.
  - `CommandPaletteAiTranslatorL10n.swift`: Complete symmetric EN/ZH-Hans localization dictionary.
- **`PlumeTriageUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`):
  - `CommandPaletteAiTranslatorCardView.swift`: Compact, scannable Atelier card with target language pills, tone chips, matched glossary badges, live translated output + optional back-translation strip, Fact Guard status, selected-email shortcut chip, and Copy / Copy Bilingual / Swap / Open in Compose actions.
- **`PlumeApp`**:
  - `CommandPaletteView.swift`: Adds `@State` translator state, adds the `tr: AI Translate` chip to `scopeChipStrip`, renders `commandPaletteAiTranslatorPanel` when `parsed.scope == .aiTranslate`, and handles Return/Submit to trigger translation.
  - `CommandPaletteView+Items.swift` & `CommandPaletteView+LiveJump.swift`: Cleanly handle `case .aiTranslate:` in exhaustive `CommandPaletteScope` switches (keeping line counts well under 800).
  - `CommandPaletteView+AiTranslator.swift`: Debounced/on-submit live `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` + optional back-translation + SQLite KV caching (non-demo only) + selected-email quick-translate + Compose handoff.

## Non-Goals & Guardrails
- Zero overlap with in-flight `PlumeTriageKit` / `PlumeTriageUI` cleanup files (`FocusCatchUp*`, `Label*`, `MailRule*`, `RulesAuditor*`, `QuickMacro*`, `SavedView*`, `TriageSprint*`).
- Zero third-party Swift dependencies; never read/write SQLite KV cache in `--demo`.
- Every `.swift` file strictly ≤ 800 lines.
