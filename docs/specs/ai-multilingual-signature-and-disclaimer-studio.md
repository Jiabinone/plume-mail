# AI Multilingual Signature Localizer, Title & Legal Disclaimer Studio

## 1. Background & Problem
Professionals communicating across borders maintain multiple email signatures for English, Simplified Chinese, Japanese, Korean, German, French, and Spanish recipients. However, literal machine translation of email signatures often produces awkward job titles, wrong business etiquette sign-offs, corrupted dynamic tokens (`{{name}}`, `{{email}}`, `{{date}}`), mangled phone numbers/URLs, or missing regional legal confidentiality footers.

`SignatureStudioSheetView` currently lets users create, edit, preview, and assign signature profiles per account and compose context (`newMessage` vs `reply/forward`), but lacks AI-powered cross-language localization and bilingual compliance disclaimer drafting:
- Users cannot turn an existing signature profile into culturally authentic target-language variants (e.g., adapting *Principal Product Architect* + *Best regards,* into natural Japanese keigo, formal German, or executive Chinese) while preserving `{{name}}` / `{{email}}` / `{{date}}` tokens and contact coordinates verbatim.
- Users cannot synthesize clean **Bilingual Dual-Stack Signatures** (e.g., English + Chinese or Japanese + English separated cleanly) and inspect a **Back-Translation** before saving.
- Users cannot generate tailored, localized **Confidentiality & Legal Disclaimers** (Standard Corporate, Strict NDA, GDPR Privacy Notice, Financial/Regulatory, Concise Reply Footer) and append them cleanly to any signature profile.

## 2. Goals & Non-Goals
### Goals
1. **Collapsible AI Multilingual Signature Localizer Drawer**:
   - Smoothly expand `SignatureStudioSheetView` (`760 → 1060` width) with a trailing AI Localizer drawer toggled from the header bar.
   - Localize the currently selected `SignatureProfile` into any `TranslationTargetLanguage` (`zh-CN`, `en`, `ja`, `ko`, `fr`, `de`, `es`) with selectable **Cultural Register** (*Executive Formal*, *Modern Tech*, *Warm Diplomatic*, *Ultra-Compact Reply*) and **Output Format** (*Target Language Only* vs. *Bilingual Dual-Stack*).
   - Uses Responses API via `store.client.aiDraftReply` (when an anchor message exists) or `store.client.aiTranslateText` (when mailbox is empty), honoring `TranslationGlossaryStore.shared.enabledEntries` (so company/brand/product names stay verbatim!) and caching results in SQLite via `translation.cache_get` / `translation.cache_set` (`sig_ai_loc:<fnv1a>:<lang>:<register>:<format>:<glossaryFp>`, 24h TTL).
2. **Token & Identity Fact Guard**:
   - Before sending to AI, shield dynamic placeholders (`{{name}}`, `{{email}}`, `{{date}}`) via `[[SIG_TOK_N]]` and restore them deterministically afterward.
   - Run `verifyIdentityFactGuard(sourceBody:localizedBody:)` to verify that every dynamic token, email address, URL, phone number, and social handle from the source signature is preserved with zero mutation, surfacing green verified pills or amber missing-token warnings with one-click re-sync.
3. **Cultural Adaptation Notes + Back-Translation Verification + One-Click Store Persistence**:
   - Display localized **Title Suggestion**, localized **Signature Body** (editable + live rendered preview using `SignatureStudioEngine.renderBody` against the active preview account), **Back-Translation** in the user's UI language, and concise **Cultural Etiquette Notes** (explaining why a specific salutation or title phrasing was chosen).
   - Provide two one-click actions backed directly by `SignatureStudioStore.shared`:
     - **Save as New Profile** (`studioStore.addProfile(title:body:isCompact:)` and auto-select the newly created profile in the sidebar!)
     - **Apply to Current Profile** (`studioStore.updateProfile(id:body:)`, with a one-click **Undo Last AI Apply** safety button!).
4. **AI Bilingual Legal & Confidentiality Disclaimer Studio**:
   - Dedicated modal sheet (`SignatureAiDisclaimerSheetView`) accessible from the AI Localizer drawer.
   - Lets users pick a compliance template (*Standard Corporate Confidentiality*, *Strict NDA / Privileged*, *GDPR / Data Protection*, *Financial / Investment Advice*, *Minimalist Eco & Security Footer*), target language, optional **Bilingual Dual-Language Disclaimer** toggle, and company/entity name override.
   - Generates concise, jurisdiction-aware disclaimer copy + Back-Translation, verifies entity name preservation, and provides **Append to Current Signature** (replacing any prior separator block cleanly or appending under a subtle `---` divider) or **Copy Disclaimer**.
5. **100% `--demo` Offline Fidelity & EN/ZH-Hans Parity**:
   - Full offline `--demo` coverage in EN & ZH-Hans for all 7 target languages (authentic localized sign-offs, titles, cultural notes, back-translations, and disclaimers) without requiring network access.

### Non-Goals
- No changes to Rust daemon RPCs, `SignatureStudioPersistence` JSON schema, or `PlumeApp/Views/SettingsView+Accounts.swift`.
- Strictly keep `SignatureStudioSheetView.swift` (currently 742 lines) at `<= 780` lines by placing all AI logic, helpers, and subviews in new sibling files.

## 3. Architecture & File Layout
- **Pure Domain Logic (`PlumeComposeKit`)**:
  - `SignatureAiLocalizerModels.swift`: `SignatureAiRegister`, `SignatureAiOutputFormat`, `SignatureAiFactGuardResult`, `SignatureAiLocalizationResult`, `SignatureAiDisclaimerKind`, `SignatureAiDisclaimerResult`, `SignatureAiCacheEnvelope`.
  - `SignatureAiLocalizerEngine.swift`:
    - FNV-1a 64-bit deterministic fingerprint for SQLite cache keys (`sig_ai_loc:...`, `sig_ai_disc:...`, 24h TTL).
    - Dynamic placeholder shield (`shieldTokens` / `restoreTokens` for `{{name}}`, `{{email}}`, `{{date}}`, handling minor spacing/casing variations).
    - `verifyIdentityFactGuard(sourceBody:localizedBody:)`: extracts `{{...}}` tokens, email addresses, URLs, and phone-like digit sequences and verifies verbatim preservation.
    - `composeBilingualDualStack(original:localized:isCompact:)` and `appendDisclaimer(to:disclaimerText:)`: clean formatting helpers avoiding duplicate separators.
    - Responses API structured JSON prompts & tolerant fence/prose parsers for signature localization (with `TranslationGlossaryEntry` support) and legal disclaimer generation.
    - Authentic offline `--demo` / fallback generators for signature localization (covering `en`, `zh-CN`, `ja`, `ko`, `fr`, `de`, `es`) and all 5 disclaimer kinds.
  - `SignatureAiLocalizerL10n.swift`: Complete EN & ZH-Hans bilingual dictionary (100% key parity).
- **Native SwiftUI Layer (`PlumeComposeUI`)**:
  - `SignatureStudioSheetView.swift`: Minimal surgical hooks ONLY (add `<= 25` lines total so file stays `<= 770` lines!): minimal `@State` properties, header AI Localizer toggle button, trailing `aiLocalizerDrawerPane` mount (`width: showAiDrawer ? 1060 : 760`), and `.sheet(isPresented: $showAiDisclaimerSheet)`.
  - `SignatureStudioSheetView+AiLocalizer.swift`: All orchestration (`runAiSignatureLocalization`, `applyLocalizedToCurrentProfile`, `undoLastAiApply`, `saveLocalizedAsNewProfile`, `appendDisclaimerToCurrentProfile`, SQLite cache read/write skipping demo entries, live rendered preview helper, task cleanup, Settings → AI deep-link).
  - `SignatureAiLocalizerDrawerView.swift`: 310pt trailing Atelier drawer with target language picker, cultural register pills, output format toggle (*Target Only* / *Bilingual Stack*), cache/demo badge + Regenerate button, editable localized title & body preview, live token-rendered preview card, Back-Translation verification box, Identity Fact Guard badge strip, Cultural Etiquette Notes, Undo pill, **Save as New Profile** / **Apply to Current** buttons, and **Legal Disclaimer Studio** launcher button.
  - `SignatureAiDisclaimerSheetView.swift`: 720×520 modal sheet with disclaimer preset grid, target language + bilingual dual-language toggle, entity/company input, Generate via Responses API / `--demo`, editable preview + Back-Translation, Copy, and **Append to Current Signature** CTA.

## 4. Visual & Interaction Polish
- Native macOS Atelier aesthetic matching `SignatureStudioSheetView` (`accentAi`, `accentAiSoft`, `PlumeMetrics`, `PlumeTypography`, `PlumeMotion.snappy`, `accessibilityReduceMotion`).
- Clear inline guidance + Settings → AI shortcut when cloud AI is disabled outside `--demo`, while still letting users preview deterministic localized scaffolds & standard disclaimers.
