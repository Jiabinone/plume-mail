# Spec: AI SaaS Renewal Spend Coach & Cross-Language Cancellation/Negotiation Studio

## 1. Problem & Opportunity
`RenewalRadarSheetView` automatically scans messages and billing attachments to surface upcoming SaaS renewals, expiring free trials, domain renewals, and suspected duplicate subscriptions across currencies (`RenewalRadarItem`). However, multilingual professionals and founders subscribing to global SaaS tools (US, EU, Japan, China) still face two major friction points:
1. **Unprioritized Spend & Hidden Renewal Traps**: A list of renewals across USD/EUR/JPY/CNY does not highlight which renewal carries the highest annual-lock-in risk, where seats or overlapping tools can be consolidated, or what foreign-language vendor billing subjects actually mean.
2. **High-Friction Cross-Language Cancellation & Negotiation**: Cancelling an auto-renewing trial before the cutoff window, negotiating a 20% annual retention discount, downgrading unused seats, or disputing an unexpected renewal charge requires writing a firm, culturally calibrated email in the vendor's language with exact dates, plan names, and billing amounts — currently the sheet only provides a static hardcoded cancellation snippet.

This feature equips `RenewalRadarSheetView` with an **AI Renewal Spend Coach Drawer** and a **Cross-Language Renewal Negotiation & Cancellation Studio**, backed by `Responses API (/responses)` (`store.client.aiDraftReply` + `store.client.aiTranslateText`), `TranslationGlossaryStore`, SQLite KV caching (`translation.cache_get` / `translation.cache_set`), deterministic factual preservation verification, and one-click Compose handoff.

## 2. User Experience & Functional Scope

### 2.1 Collapsible AI Renewal Spend Coach Drawer (`RenewalAiAuditDrawerView`)
Mounted directly inside `RenewalRadarSheetView` via a header ✨ **AI Spend Coach** toggle button:
1. **Controls**:
   - Output language selector (`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`, defaulting to `store.settings.ai.targetLanguage` or UI locale).
   - **Run AI Audit** / **Refresh** button + cache indicator pill (`Cached` / `Demo`).
   - **Copy Audit Brief** button exporting a clean Markdown spend & action report.
2. **AI Spend & Risk Synthesis**:
   - **Executive Spend Summary**: 2–3 sentence strategic summary of renewal exposure and urgent trial cutoffs.
   - **Estimated Annual Savings Pill**: AI-estimated potential annual savings opportunity (e.g., `$1,440 / yr` or equivalent based on detected duplicates/trials/annual renewals).
   - **Top Priority Action Cards (up to 4)**: Ranked recommendations (`cancelTrial`, `negotiateDiscount`, `downgradeSeats`, `consolidateDuplicate`) with urgency badge (`critical`/`high`/`normal`), vendor name, concise leverage rationale, and a one-click ✨ **Draft Email** CTA that launches the Negotiation Studio pre-configured with the matching playbook intent!
   - **Auto-Renew & Billing Risk Alerts**: Concise warnings about short notice windows, duplicate plans, or foreign-currency FX/price-hike signals.
   - **Inline Bilingual Plan/Subject Subtitles**: Displays a subtle translated note beneath foreign-language renewal card subjects in the main list when AI audit results are loaded.

### 2.2 AI Cross-Language Negotiation & Cancellation Studio (`RenewalAiNegotiationSheetView`, 780×580)
Opened from any `RenewalRadarRowCard`'s ✨ **AI Negotiate** button or from an Audit Drawer action card:
1. **Vendor Context Strip**: Displays vendor name, plan hint, cadence, formatted amount, renewal date, and countdown badge.
2. **Playbook Intent Picker (4 Intents)**:
   - `cancelBeforeRenewal` (到期前退订并索要书面确认)
   - `requestDiscount` (续费砍价 / 申请年付或留存折扣)
   - `downgradeSeats` (缩减席位 / 降级套餐)
   - `disputeCharge` (争议自动扣费 / 申请退款)
3. **Tone & Target Language Controls**:
   - 4 Cultural Tones: `firm`, `diplomatic`, `concise`, `formal`.
   - Auto-detected vendor language (`EmailTranslationHelper.detectSourceLanguageIdentifier` on `item.sourceSubject` / `item.vendorName` with manual override across `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`).
   - **User Leverage / Context Note**: Free-text input in the user's native language (e.g., "团队缩减为 5 人，预算上限 $180/月，若不给 25% 折扣则下周取消") that AI weaves idiomatically into the target-language email.
4. **Dual-Pane Output & Verification**:
   - **Target-Language Email Pane (Editable Subject + Body)**: Polished vendor-ready draft respecting `TranslationGlossaryStore.shared.enabledEntries`.
   - **Back-Translation Verification Pane**: Side-by-side translation back into the user's UI language via `store.client.aiTranslateText`.
   - **Deterministic Factual Preservation Pill**: Checks that critical facts (`vendorName`, `formattedRenewalDate()`, numeric billing amount if present) appear accurately in the generated draft, flagging any omitted fact for review.
5. **One-Click Execution**:
   - **Copy Subject & Body** to clipboard.
   - **Open in Compose**: Calls `store.prepareNewCompose()`, sets `store.composeState.to = item.sourceSender`, `store.composeState.subject`, `store.composeState.body`, and opens the Compose window via `@Environment(\.openWindow)` (`openWindow(id: "compose")`).

### 2.3 Real AI Execution, SQLite Cache & `--demo` Mode
- **Live AI (`store.settings.ai.enabled == true`)**:
  - **Spend Audit**: Serializes up to 24 active `RenewalRadarItem` entries into a token-budgeted digest and calls `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: lang)` (resolving `anchorId` from active items matching `store.messages`, else `store.messages.first?.id`), caching in SQLite under `renewal_ai_audit:<fingerprint>:<lang>:<glossaryFp>`.
  - **Negotiation Draft**: Calls `store.client.aiDraftReply` for the target-language email and `store.client.aiTranslateText` for back-translation verification (falling back cleanly to `aiTranslateText` if mailbox has zero anchor messages).
- **Demo Mode (`store.isDemoMode || store.launchDemoMode` when live AI disabled)**:
  - Deterministic, dataset-aware EN & `zh-Hans` spend audit computed from actual `allItems` (urgent trials, duplicates, burn rates) plus realistic multi-language negotiation/cancellation drafts (`en`, `zh-Hans`, `ja`, `de`, `fr`, `es`, `ko`) and back-translations.
- **AI Disabled (non-demo)**:
  - Clean empty-state prompt with an **"Open AI Settings"** button (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## 3. Architecture & File Layout
- `apple/Sources/PlumeReaderKit/RenewalAiStudioModels.swift` (new): Public `Sendable`/`Codable` models (`RenewalAiLanguage`, `RenewalAiPlaybookIntent`, `RenewalAiTone`, `RenewalAiUrgencyTier`, `RenewalAiActionRecommendation`, `RenewalAiItemTranslation`, `RenewalAiAuditReport`, `RenewalAiNegotiationDraft`).
- `apple/Sources/PlumeReaderKit/RenewalAiStudioL10n.swift` (new): Complete EN & `zh-Hans` localization dictionary (`renewal_ai.*`) with exact 1:1 key parity.
- `apple/Sources/PlumeReaderKit/RenewalAiStudioEngine.swift` (new): Digest serializer, SQLite cache key/fingerprint helpers, Responses API prompt builders & resilient JSON parsers, deterministic factual-preservation checker, Markdown brief exporter, vendor language auto-detector, and rich `--demo` offline generators.
- `apple/Sources/PlumeReaderUI/Views/RenewalAiAuditDrawerView.swift` (new): Collapsible Atelier AI Spend Coach card with savings pill, ranked action cards, risk alerts, language menu, copy brief, and AI-disabled CTA.
- `apple/Sources/PlumeReaderUI/Views/RenewalAiNegotiationSheetView.swift` (new): 780×580 cross-language negotiation & cancellation studio with playbook/tone/language pickers, native leverage note, editable target draft + back-translation panes, factual check pill, Copy, and Open in Compose.
- `apple/Sources/PlumeReaderUI/Views/RenewalRadarSheetView+AiStudio.swift` (new): Cache hydration, `runAiSpendAudit(forceRefresh:)`, `openNegotiationStudio(for:intent:)`, Compose handoff helper, and copy brief helper.
- `apple/Sources/PlumeReaderUI/Views/RenewalRadarSheetView.swift` (edit): Add `@Environment(\.openSettings)` & `@Environment(\.openWindow)`, AI drawer & active negotiation `@State` properties, header ✨ AI Spend Coach toggle button, collapsible `RenewalAiAuditDrawerView`, inline bilingual note + ✨ AI Negotiate button on `RenewalRadarRowCard`, and `.sheet(item: $activeAiNegotiationRequest)` (keeping file comfortably ≤ 750 lines).

## 4. Constraints & Non-Goals
- Zero third-party Swift dependencies.
- Keep every modified and new `.swift` file strictly ≤ 800 lines.
- Do not modify `MessageRedaction*`, `PlumeModels`, `PlumeAppCore`, `PlumeApp`, or Rust files.
- Never write real API keys in code or documentation.