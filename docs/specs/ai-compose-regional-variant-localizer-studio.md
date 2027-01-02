# Compose AI Regional Locale, Lexical Variant & Convention Localizer Studio

## 1. Problem & Opportunity
Standard translation ("Chinese", "English", "Spanish", "German", "French") misses critical **regional business localization**:
- Writing Mainland Simplified Chinese (`zh-CN`) to a Taipei or Hong Kong partner (`zh-TW` / `zh-HK`) requires genuine lexical adaptation (`软件→軟體`, `项目→專案`, `信息→資訊`, `质量→品質`, `接口→介面`, `服务器→伺服器`, `优化→最佳化`, `合同→合約`), not naïve character mapping.
- Writing US English (`en-US`) to London/Singapore (`en-GB`) or vice versa involves spelling (`color/colour`, `authorize/authorise`), vocabulary (`vacation/annual leave`, `check/cheque`, `sales tax/VAT`), and **date disambiguation** (`03/04/2027` means March 4 in US vs April 3 in UK/EU — a classic cross-border scheduling disaster!).
- Writing DACH German (`de-DE` vs `de-CH`, e.g., `ß` vs `ss` and CHF/EUR formatting), Spain vs LATAM Spanish (`es-ES` vs `es-MX`), France vs Québec French (`fr-FR` vs `fr-CA`), or Japanese business standards (`ja-JP` Reiwa/ISO dates, JPY formatting) requires consistent currency, tax, unit, and date conventions.

## 2. Goals & Non-Goals
### Goals
1. **Precision Regional Locale Scanner & AI Localizer (`PlumeComposeKit`)**:
   - Support 10 business regional variants (`ComposeRegionalLocale`): `zhCN`, `zhTW`, `zhHK`, `enUS`, `enGB`, `jaJP`, `deDE`, `deCH`, `esES`, `esMX`, `frFR`, `frCA` (12 crisp regional profiles grouped by language family).
   - Provide an instant **Deterministic Regional Pre-Scanner** that detects:
     - Ambiguous numeric dates (`MM/DD/YYYY` or `DD/MM/YYYY`),
     - Known cross-region lexical pairs (Greater China `zh-CN` ↔ `zh-TW`/`zh-HK`, `en-US` ↔ `en-GB`, `de-DE` ↔ `de-CH` `ß/ss`, `es-ES` ↔ `es-MX`, `fr-FR` ↔ `fr-CA`),
     - Currency / tax / measurement markers (`VAT/GST/销售税`, `12h/24h`, imperial/metric),
     - Recommended target regional locale inferred from recipient email TLD (`.tw`, `.hk`, `.uk`, `.jp`, `.ch`, `.de`, `.mx`, `.es`, `.ca`, `.fr`) + draft script.
   - Call `store.api.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary:...)` with active `TranslationGlossaryStore` terms and `localOnly` privacy enforcement to produce:
     - Localized `localizedSubject` and `localizedBody`,
     - Itemized `adaptations: [RegionalAdaptationItem]` (each with `id`, `category`: `.vocabulary` / `.dateTime` / `.currencyTax` / `.spelling` / `.businessConvention` / `.units`, `originalText`, `localizedText`, `explanation`, and `isEnabled: Bool` toggle),
     - `ambiguousDateAlerts: [AmbiguousDateAlert]` highlighting every ambiguous date and its unambiguous regional rewrite,
     - `factGuard: RegionalFactGuardReport` verifying that no numeric value, amount, or locked glossary term was accidentally altered during localization.
   - Support selective application (`applySelectedAdaptations`) so users can toggle individual adaptation cards on/off before applying to the live Compose draft, preserving the user's email signature via `ComposeSignatureHelper.splitBodyAndSignature`.
   - Provide high-fidelity deterministic offline/demo localization (performing real lexical table conversions, date disambiguation, and `ß→ss` / spelling transformations) so `--demo` and offline mode are genuinely functional.
2. **Modular Atelier Studio UI (`PlumeComposeUI` + `PlumeApp`)**:
   - Follow the exact singleton coordinator + sheet host pattern of `ComposeWindowView+HonorificsAi.swift` (`ComposeRegionalLocalizerCoordinator`) to avoid duplicate sheets across `ViewThatFits` toolbar tiers and keep `ComposeWindowView.swift` untouched.
   - Hook a single clean menu entry (`Regional Locale Localizer` / `地区用词与惯例本地化`) + sheet host modifier in `ComposeWindowView+Polish.swift`.
   - `ComposeRegionalLocalizerStudioSheetView` + `ComposeRegionalLocalizerCardsView`:
     - Source → Target Regional Locale selector pills (auto-highlighted recipient TLD suggestion),
     - Ambiguous Date & Convention Warning Banner,
     - Fact & Number Guard status pill,
     - Interactive Adaptation Diff Cards with category chips and per-item checkboxes,
     - Side-by-side / unified Subject + Body localized preview,
     - Actions: **Apply Selected to Draft** (preserves signature), **Apply Subject & Body**, **Copy Localized Text**, and **Regenerate**.
3. **Full EN/ZH Parity & File-Size Hygiene**:
   - Dedicated `ComposeRegionalLocalizerL10n` with 100% EN/ZH parity.
   - Every file ≤ 680 lines (`ComposeWindowView+Polish.swift` stays ~660 lines, well below 800).

### Non-Goals
- Does not replace full cross-language translation (`ComposeWindowView+Translation.swift`) or salutation etiquette (`ComposeHonorificsStudioCoordinator`).
- Does not modify Rust backend or `ComposeWindowView.swift`.

## 3. Architecture & File Layout
- `apple/Sources/PlumeComposeKit/ComposeRegionalLocalizerModels.swift`: `ComposeRegionalLocale`, `RegionalAdaptationCategory`, `RegionalAdaptationItem`, `AmbiguousDateAlert`, `RegionalFactGuardReport`, `ComposeRegionalLocalizerReport`.
- `apple/Sources/PlumeComposeKit/ComposeRegionalLocalizerL10n.swift`: Complete EN & ZH-Hans strings + `format(...)`.
- `apple/Sources/PlumeComposeKit/ComposeRegionalLocalizerEngine.swift`: TLD & script locale recommender, deterministic lexical/date/spelling scanner & offline localizer, JSON prompt builder & tolerant parser, fact-guard verifier, and selective adaptation applier.
- `apple/Sources/PlumeComposeUI/Views/ComposeRegionalLocalizerCardsView.swift`: Ambiguous date alert card, Fact Guard strip, interactive adaptation diff rows, and localized draft preview card.
- `apple/Sources/PlumeComposeUI/Views/ComposeRegionalLocalizerStudioSheetView.swift`: Studio sheet layout with locale pickers, category filter pills, AI telemetry badge, privacy notice, and apply/copy footer.
- `apple/Sources/PlumeApp/Views/ComposeWindowView+RegionalLocalizerAi.swift`: `ComposeRegionalLocalizerCoordinator`, sheet host modifier, `openRegionalLocalizerStudio()`, `runRegionalLocalization()`, and signature-preserving apply helpers.
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift`: Add menu button in `polishMenu` + `.composeRegionalLocalizerSheetHost(...)` modifier.
