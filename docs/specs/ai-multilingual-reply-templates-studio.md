# Spec: AI Multilingual Reply Templates & Playbook Lab Studio

## 1. Problem & Opportunity
`ReplyTemplatesStudioSheetView` (`PlumeComposeUI`, accessible from `Settings -> General -> Reply Templates` and from Compose's `ReplyTemplatesPopover`) lets users create and organize `/slash` templates with `{{variable}}` tokens (`{{recipient_name}}`, `{{subject}}`, `{{my_name}}`, `{{date}}`, etc.). However, multilingual professionals must manually write and maintain parallel Chinese, English, Japanese, German, French, and Spanish variants of every workflow template — and naive translation routinely corrupts `{{variable}}` tokens (e.g., translating `{{recipient_name}}` into `{{收件人姓名}}`), breaking interpolation at send time.

This feature introduces an **AI Multilingual Lab** directly integrated into `ReplyTemplatesStudioSheetView` (`PlumeComposeKit` + `PlumeComposeUI`), offering:
1. **Prompt → Structured Template Generator**: Describe a communication scenario in any language → AI generates a title, `/shortcut`, category suggestion, and body complete with valid `{{variable}}` placeholders.
2. **Multilingual Variant Cloner with `{{variable}}` Preservation Guard**: One-click culturally localized translation of any template into ZH / EN / JA / KO / DE / FR / ES via `Responses API (/responses)` (`ai.translate_text`) with placeholder masking/restoration and automated token integrity verification + one-click **"Save as Linked Variant"** (auto-suffixing `/shortcut-zh`, `/shortcut-en`, `/shortcut-ja` and tagging language metadata).
3. **AI Tone & Brevity Rewriter**: Rewrite the active template draft into 4 distinct communication registers (Concise / Diplomatic / Executive / Warm) with before/after comparison and one-click Apply to Editor.

## 2. User Experience & Functional Scope

### 2.1 Entry Points in `ReplyTemplatesStudioSheetView`
- **Header Bar Button**: Compact `AI Lab` pill button (`sparkles` icon, tinted `palette.accentAi`) next to `Starter Pack` opening `ReplyTemplateAiLabSheetView` (780×560) with the active template context preloaded.
- **Inline Editor Quick Strip**: Directly above `ReplyTemplatesStudioVariableChips` inside the template editor pane, a sleek 1-row AI action strip with:
  - **Clone to Language…** (opens AI Lab directly on the `.translateVariant` mode with current draft),
  - **Rewrite Tone…** (opens AI Lab on `.rewriteTone`),
  - **Generate with AI** (opens AI Lab on `.generate`).

### 2.2 AI Multilingual Lab Sheet (`ReplyTemplateAiLabSheetView`, 780×560)
Three focused segmented modes:
1. **Generate from Brief (`.generate`)**:
   - Prompt text field + 4 quick-scenario chips (e.g., "Polite vendor price pushback", "Cross-timezone meeting confirm", "Customer issue apology & ETA", "Warm partnership intro").
   - Target Language picker (`zh-CN`, `en`, `ja`, `ko`, `de`, `fr`, `es`) + Tone picker (`executive`, `warm`, `concise`, `diplomatic`, `support`) + toggle **"Include `{{variables}}`"**.
   - Outputs structured card: Title, `/shortcut` suggestion, Category badge, Body preview with highlighted `{{variable}}` chips, and two buttons: **Load into Editor** or **Save as New Template**.
2. **Multilingual Variant Cloner (`.translateVariant`)**:
   - Displays current template title, `/shortcut`, detected `{{variable}}` tokens, and body.
   - Target language chip bar (`zh-CN`, `en`, `ja`, `ko`, `de`, `fr`, `es`) + cultural register note.
   - **Token Shield Pipeline**: Before calling `store.client.aiTranslateText`, replaces every `{{token}}` with sentinel placeholders (`__PLUME_VAR_0__`, ...), translates title + body via `[SEG 0]` / `[SEG 1]` markers (`AiScenario::Translation` on `Responses API (/responses)`), restores verbatim `{{token}}` strings, and runs `ReplyTemplateAiEngine.auditVariables(source:translated:)` to display green/amber **Variable Integrity Badges** (100% preserved vs. missing/altered tokens).
   - Auto-computes non-conflicting variant shortcut (e.g. `followup` → `followup-ja`, using `ReplyTemplatesStudioEngine.sanitizeShortcut`) and language tag (`lang:ja`).
   - Side-by-side Original vs. Localized Variant preview + **Save as New Variant** (persists immediately via `persistTemplate` + copies category/favorite/tags) and **Replace Current Draft**.
3. **Tone & Brevity Rewriter (`.rewriteTone`)**:
   - Pick target tone (`Concise`, `Diplomatic`, `Executive`, `Warm`) while keeping the template's original language and `{{variable}}` placeholders intact.
   - Shows side-by-side Before vs. After preview with word/character delta badge + variable integrity check + **Apply to Editor** button.

### 2.3 Real AI Execution & `--demo` Mode
- **Live AI (`store.settings.ai.enabled == true`)**:
  - **Multilingual Variant Cloner**: Always uses `store.client.aiTranslateText(subject: title, body: maskedBody, targetLanguage: targetLang.rawValue)` — routes directly through `AiScenario::Translation` on `Responses API (/responses)` with zero `message_id` dependency!
  - **Generate from Brief & Tone Rewriter**:
    - When `let anchorId = store.selectedMessageId ?? store.messages.first?.id` is present, uses `store.client.aiDraftReply(messageId: anchorId, instruction: ..., outputLanguage: ...)` (`AiScenario::Compose` on `Responses API (/responses)`).
    - When `anchorId == nil` (brand-new empty mailbox), gracefully uses `store.client.aiTranslateText` on a structured scaffold (or local tone transform + AI localization) so every mode works even without existing inbox messages.
  - Caches variant translations in SQLite via `store.client.getTranslationCache` / `setTranslationCache` (`tpl_ai_var:<fingerprint>:<lang>`).
- **Demo Mode (`store.isDemoMode || store.launchDemoMode` when live AI disabled)**:
  - Deterministic, rich offline generation, multilingual variant cloning across EN/ZH-Hans/JA/KO/DE/FR/ES, and 4-tone rewriting that strictly preserve all `{{variable}}` placeholders and demonstrate the Variable Integrity Guard cleanly.
- **AI Disabled (non-demo)**:
  - Friendly inline card with **"Open AI Settings"** button (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## 3. Architecture & File Plan
- `apple/Sources/PlumeComposeKit/ReplyTemplateAiModels.swift` (new): `public` `Sendable` `Codable` models (`ReplyTemplateAiMode`, `ReplyTemplateAiLanguage`, `ReplyTemplateAiTone`, `ReplyTemplateVariableAudit`, `ReplyTemplateAiGeneratedResult`, `ReplyTemplateAiVariantResult`, `ReplyTemplateAiRewriteResult`).
- `apple/Sources/PlumeComposeKit/ReplyTemplateAiEngine.swift` (new): Pure Swift `{{variable}}` extractor, sentinel masker/unmasker, post-translation integrity auditor, variant shortcut suggester, prompt builders, resilient JSON parser, cache key helpers, and deterministic `--demo` generators for all 3 modes.
- `apple/Sources/PlumeComposeKit/ReplyTemplateAiL10n.swift` (new): Complete EN and ZH-Hans localization tables with strict 1:1 key parity.
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplatesStudioSheetView+Portability.swift` (new): Extract existing `openExportPanel`, `openImportPanel`, and `applyImport` (~75 lines) from `ReplyTemplatesStudioSheetView.swift` so the main sheet drops from 766 lines to ~715 lines (strictly ≤ 800!).
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplatesStudioSheetView+AiMultilingual.swift` (new): Inline editor AI quick strip, AI Lab sheet presenter, and callbacks (`applyAiGeneratedTemplate`, `saveAiVariantTemplate`, `applyAiRewrittenBody`).
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplateAiLabSheetView.swift` (new): Complete 780×560 Atelier AI Lab sheet implementing all 3 modes, side-by-side previews, variable integrity badges, live Responses API calls, SQLite cache, and `--demo` fallback.
- `apple/Sources/PlumeComposeUI/Views/ReplyTemplatesStudioSheetView.swift` (edit): Add `aiLabMode: ReplyTemplateAiMode?` state, header `AI Lab` button, inline quick strip mount, `.sheet(item: $aiLabMode)` hook, and promote minimal needed properties/helpers to `internal` for sibling extensions.

## 4. Constraints & Non-Goals
- Zero third-party Swift dependencies; keep every file strictly ≤ 800 lines.
- Do not modify `PlumeModels`, `PlumeAppCore`, `PlumeClient`, `PlumeApp`, or any Rust crate.
- Never write real API keys in code or documentation.
