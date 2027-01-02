# Spec: AI Bilingual Out-of-Office Auto-Responder & Cultural Etiquette Studio

## 1. Problem & Opportunity
Cross-border teams and global professionals rarely send single-language Out-of-Office (OOO) auto-replies: an executive traveling between Shanghai, Tokyo, and San Francisco needs a single well-structured bilingual OOO notice (e.g., `English + 简体中文` or `日本語 + English`) with accurate locale-formatted return dates, clear delegate handoff contact, emergency escalation channel, and appropriate cultural etiquette (formal client-facing vs. warm internal vs. executive brief vs. strict legal/compliance).

Today `OutOfOfficeStudioSheetView` (`PlumeProductivityUI`, launched from `Settings -> Accounts`) only offers static monolingual presets and a raw `TextEditor`. This feature adds a dedicated **AI Bilingual Studio** tab inside `OutOfOfficeStudioSheetView` powered by `Responses API (/responses)` (`ai.translate_text` and `ai.draft_reply`) with deterministic `--demo` offline generation, factual preservation checks (dates, delegate email, phone/urgent contact), and one-click apply to the active account's OOO `subjectPrefix` and `bodyTemplate`.

## 2. User Experience & Functional Scope

### 2.1 AI Bilingual Studio Tab (`WorkspaceTab.aiBilingual`)
Mounted as a 3rd pill in `OutOfOfficeStudioSheetView.workspaceTabBar` (`Settings` | `AI Bilingual` | `Preview`):
1. **Structured Context Inputs (Pre-filled from active OOO schedule & account)**:
   - **Scenario Preset**: Vacation / Business Travel / Conference / Parental & Medical Leave / National Holiday / Custom Note.
   - **Tone & Audience**: Client-Facing Professional / Executive Concise / Warm & Friendly / Formal Legal-Compliance.
   - **Primary Language & Optional Secondary Language**: Choose Primary (`zh-CN`, `en`, `ja`, `ko`, `de`, `fr`, `es`) + Secondary (`none` or any of the 7 languages) + **Layout Style** (`Stacked Bilingual` with clean `---` divider, or `Single Language`).
   - **Handoff & Escalation Details**: Optional Delegate Name, Delegate Email, Emergency Contact / Channel, and Additional Context / Special Instructions (e.g., "Limited email access; invoices go to finance@acme.com").
   - Automatically reflects `useStartDate` / `startDate` and `useEndDate` / `endDate` from the Settings tab (with locale-aware date formatting).
2. **AI Actions (Live Responses API + `--demo`)**:
   - **Generate Bilingual OOO**: Produces a cohesive primary + secondary OOO `subjectPrefix`, primary body, secondary body, and combined ready-to-send `combinedBody`.
   - **Translate Current Draft**: Takes whatever the user already typed in Settings (`draft.subjectPrefix` + `draft.bodyTemplate`) and translates it into the selected secondary language via `store.client.aiTranslateText` (always available even when inbox has zero messages!) to assemble a bilingual reply without overwriting the user's original phrasing.
3. **Bilingual Preview & Factual Guard Card (`OutOfOfficeAiPreviewCardView`)**:
   - Side-by-side Primary / Secondary preview panes with language badges and character counts.
   - **Factual Preservation Guard Strip**: Automatically verifies that return date digits, delegate email address, and emergency contact tokens appear consistently in BOTH the primary and secondary drafts (flagging any missing token with an amber verification badge).
   - **Cultural Etiquette Note**: Short 1-line AI tip explaining register/politeness choices (e.g., honorific level in JA/ZH or concise directness in EN/DE).
   - **One-Click Actions**:
     - **Apply Bilingual to OOO** (writes `subjectPrefix` and `combinedBody` into `draft`, switches to `.settings` tab or stays with confirmation toast so user can Save).
     - **Apply Primary Only** / **Copy Combined Text**.

### 2.2 Real AI Execution & `--demo` Mode
- **Live AI (`store.settings.ai.enabled == true`)**:
  - **Generate Bilingual OOO**:
    - If an anchor message exists (`store.selectedMessageId ?? store.messages.first?.id`), calls `store.client.aiDraftReply(messageId: anchorId, instruction: ..., outputLanguage: primaryLang)` requesting strict JSON `{primary_subject_prefix, primary_body, secondary_subject_prefix, secondary_body, etiquette_note}` — single fast `Responses API (/responses)` round-trip!
    - If `anchorId == nil` (empty mailbox) or secondary translation is requested standalone, builds/polishes primary draft and calls `store.client.aiTranslateText(subject: ..., body: ..., targetLanguage: secondaryLang)` (`AiScenario::Translation` on `Responses API (/responses)`) — guaranteed zero-dependency execution even in brand-new accounts!
  - **Translate Current Draft**: Directly calls `store.client.aiTranslateText(subject: draft.subjectPrefix, body: draft.bodyTemplate, targetLanguage: secondaryLang)` and combines into stacked bilingual output.
  - Caches generated results per account + input fingerprint in SQLite via `store.client.getTranslationCache` / `setTranslationCache`.
- **Demo Mode (`store.isDemoMode || store.launchDemoMode` when live AI disabled)**:
  - Rich deterministic offline generator supporting all scenarios, tones, date windows, delegate handoff details, and EN/ZH-Hans/JA/KO/DE/FR/ES localized templates + factual preservation audit.
- **AI Disabled (non-demo)**:
  - Clear inline notice with an **"Open AI Settings"** shortcut (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## 3. Architecture & File Plan
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiModels.swift` (new): `public` `Sendable` `Codable` models (`OutOfOfficeAiScenario`, `OutOfOfficeAiTone`, `OutOfOfficeAiLanguage`, `OutOfOfficeAiLayoutMode`, `OutOfOfficeAiRequest`, `OutOfOfficeAiFactCheckItem`, `OutOfOfficeAiDraftResult`).
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine.swift` (new): Pure Swift prompt builder, resilient JSON parser, `[SEG N]`/stacked bilingual assembler, factual consistency verifier (emails, dates, phone/numbers across both languages), cache key builder, and rich `--demo` multilingual generator.
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiL10n.swift` (new): Complete EN and ZH-Hans localization tables with strict key parity.
- `apple/Sources/PlumeProductivityUI/Views/OutOfOfficeStudioSheetView.swift` (edit): Add `.aiBilingual` case to `WorkspaceTab`, adjust sheet width to `820×620` for comfortable bilingual preview, promote minimal shared properties (`draft`, `startDate`, `endDate`, `useStartDate`, `useEndDate`, `selectedAccount`, `activeTab`, `locale`, `palette`, `reduceMotion`) from `private` to `internal`, and mount `aiBilingualWorkspaceContent`. Keep file strictly ≤ 740 lines.
- `apple/Sources/PlumeProductivityUI/Views/OutOfOfficeStudioSheetView+AiBilingual.swift` (new): Full AI Bilingual Studio form, action bar, Responses API + cache + demo orchestration, and Apply-to-Draft handlers.
- `apple/Sources/PlumeProductivityUI/Views/OutOfOfficeAiPreviewCardView.swift` (new): Dedicated Atelier preview card showing side-by-side bilingual panes, factual preservation pills, etiquette note, and Apply/Copy action strip.

## 4. Constraints & Non-Goals
- Strictly avoid touching any in-flight `PlumeProductivityKit/UI` files (`AiMeetingPrep*`, `CalendarInviteCardView*`, `MeetingsAgenda*`).
- Zero third-party Swift dependencies; every file ≤ 800 lines; no Rust changes required.
- Never write real API keys in code or documentation.
