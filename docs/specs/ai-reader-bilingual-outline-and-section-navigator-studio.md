# Spec: Reader AI Bilingual Semantic Outline, Section TL;DR & Deep-Read Navigator Studio

## 1. Problem & Opportunity
`ReaderOutlinePopoverView` currently extracts only literal HTML `<h1>..<h4>` headings via `ReaderOutlineExtractor`. In real cross-language email workflows—long vendor proposals, legal terms updates, quarterly investor memos, engineering RFCs, or lengthy plain-text escalations—emails either lack explicit HTML heading tags or contain foreign-language headings without takeaways. Readers must scroll through hundreds of lines or translate the entire email just to find the one financial term, deadline, or decision buried in section 4.

## 2. Goals & Non-Goals
### Goals
1. **Pure Semantic Outline & Section Translation Engine (`PlumeReaderKit`)**:
   - `ReaderOutlineAiModels.swift`: models for `ReaderOutlineAiSection` (`id`, `index`, `originalTitle`, `translatedTitle`, `sectionTldr`, `importance: ReaderOutlineAiImportance`, `readingSharePercent`, `matchedHeadingAnchorId: String?`, `sourceExcerpt`, `translatedExcerpt: String?`, `keyFacts: [String]`), `ReaderOutlineAiMap`, `ReaderOutlineAiFactGuardReport`, `ReaderOutlineAiCacheEnvelope` (12h TTL).
   - `ReaderOutlineAiEngine.swift`:
     - Segments email text (or HTML-stripped paragraphs + existing `ReaderOutlineHeading` anchors) cleanly into bounded chunks and builds a Responses API prompt that extracts 3–7 semantic chapters with bilingual section titles, 1-line target-language TL;DR, importance tag (`Decision`, `Action Required`, `Financial / Terms`, `Risk / Warning`, `Context`), key facts, and exact source excerpts matched back to local `ReaderOutlineHeading.anchorId` when available.
     - Supports **on-demand single-section translation** and **batch `[SEG N]` section translation** integrating `TranslationGlossaryStore` terms via `ai.translate_text` (structured `glossary` + `tone` parameters!).
     - Implements **Fact Guard** verifying numeric figures, dates, currency amounts, clause identifiers, URLs, and emails survive section translation intact.
     - Deterministic FNV-1a cache keys (`reader_outline_ai:<hash>`) with 12h SQLite KV cache envelope (`translation.cache_get` / `translation.cache_set`).
     - Deterministic local heuristic sectionizer (splits by headings or paragraphs into readable chapters when AI is disabled) + rich `--demo` bilingual semantic outline fixtures for seeded demo emails in `en` and `zh-Hans`.
   - `ReaderOutlineAiL10n.swift`: 100% symmetric EN and `zh-Hans` strings.
2. **Upgraded `ReaderOutlinePopoverView` (`PlumeReaderUI`)**:
   - Preserves zero-latency `Local Headings` mode as default when HTML headings exist, and adds a sleek segmented mode switch (`Headings` | `AI Outline`) plus target-language globe selector and **"Deep-Read Studio"** expand button.
   - In `AI Outline` mode: displays AI semantic chapters with importance tint dots, bilingual title (translated title + subtle original title when different), 1-line TL;DR, reading share badge, and click-to-jump (scrolls to matched HTML heading anchor when available).
   - Works smoothly even on long emails that have **0 literal HTML headings** (so `MessageDetailView+Outline.swift` shows the Outline capsule whenever `outlineSummary.shouldDisplay` OR the email body has ≥ 100 words / ≥ 320 CJK chars).
3. **Bilingual Section-by-Section Deep-Read Navigator Sheet (`ReaderOutlineAiNavigatorSheetView`, 880×620)**:
   - Master-detail reading room:
     - **Left Chapter Map**: filterable by importance (`All`, `Decision`, `Action`, `Financial`, `Risk`), showing chapter index, bilingual title, importance badge, and translated-status indicator.
     - **Right Section Stage**:
       - Header with bilingual chapter title, importance badge, target language menu, Glossary badge, `Translate Section` / `Translate All Sections` actions, and `Jump in Email` button.
       - Side-by-side **Original Passage ↔ Translated Passage** cards with Fact Guard verification strip and extracted Key Facts bullets.
       - Footer actions: `Copy Bilingual Outline (Markdown)`, `Copy Section Summary`, and **`Quote Section to Reply`** (hands off a clean bilingual quote + takeaway into Compose via callback).

### Non-Goals
- Do not touch `MessageLinkInspectorPopoverView.swift`, `MessageDetailView+Translation.swift`, `ReaderImageLightboxSheetView.swift`, or `ThreadCopilotSheetView.swift`.
- Do not add Rust backend changes or third-party Swift dependencies.
- Do not write unit tests or run compilation/test commands during this zero-compile fast-dev round.

## 3. Visual & Interaction Design
- Strictly follow Plume Atelier visual hierarchy (`PlumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion.adaptive`).
- Popover expands gracefully from 316pt (`Headings` mode) to 388pt (`AI Outline` mode) with smooth adaptive animation and crisp typography.
- Importance badges use semantic palette tints: `Decision` -> `accentPrimary`, `Action Required` -> `accentWarning`, `Financial / Terms` -> `accentAi`, `Risk / Warning` -> `accentDanger`, `Context` -> `inkSecondary`.
