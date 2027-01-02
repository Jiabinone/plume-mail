# Spec: AI Life Trackers Bilingual Concierge & Cross-Language Support Studio

## 1. Problem & Opportunity
`TrackersHubSheetView` (accessible directly from the main Sidebar) aggregates active **Parcels/Shipments**, **Travel/Flights/Hotels**, and **Bills/Invoices** across all email accounts (`TrackerHubItem` wrapping `StructuredEntity`). For global travelers, cross-border shoppers, and remote executives, these emails routinely arrive in foreign languages (e.g., German DHL customs hold notices, Japanese Yamato/ANA schedule alerts, English airline/hotel confirmations, multi-currency vendor invoices).

Today users can view extracted tracking numbers, PNRs, and amounts, but they still have to manually decipher foreign status notices and compose support, reschedule, customs-inquiry, or billing-dispute emails in the carrier/merchant's language while carefully copying tracking numbers, booking PNRs, and invoice IDs without typos.

This feature adds a **Collapsible AI Bilingual Logistics & Travel Concierge Drawer** inside `TrackersHubSheetView`, **Inline Bilingual Card Annotations** on `TrackersHubCardView`, and a **Cross-Language Carrier / Airline / Billing Concierge Studio** (`TrackersAiOutreachSheetView`) powered by `Responses API (/responses)` (`store.client.aiDraftReply` + `store.client.aiTranslateText`), `TranslationGlossaryStore`, SQLite KV caching, deterministic identifier fact-checking, and one-click Compose handoff.

## 2. User Experience & Functional Scope

### 2.1 Collapsible AI Bilingual Concierge Drawer (`TrackersAiConciergeDrawerView`)
Mounted inside `TrackersHubSheetView` via a header ✨ **AI Concierge** toggle pill:
1. **Controls**:
   - Output language menu (`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`, defaulting to `store.settings.ai.targetLanguage` or UI locale).
   - **Analyze Trackers** / **Refresh** button + cache/demo status pill.
   - **Copy Concierge Brief** button exporting a structured Markdown summary of urgent deliveries, trips, and bills.
2. **AI Concierge Intelligence**:
   - **Bilingual Executive Status Brief**: 2–3 sentence summary of what needs attention today (e.g. parcels delayed/awaiting customs, upcoming departures/check-ins, bills due soon).
   - **Priority Action Queue (up to 4 items)**: Ranked recommendations with severity (`urgent`, `attention`, `ok`), concise next step, and a clickable ✨ **Draft Support Email** button that opens the Outreach Studio directly for that tracker with the best-fit intent preselected.
   - **Multi-Currency Bill & Delay Risk Strip**: Highlights unpaid bills across currencies and potential delivery/travel disruptions.
   - **Inline Bilingual Annotations on `TrackersHubCardView`**: When concierge results exist, foreign-language tracker cards render a subtle AI bilingual annotation strip (`translatedSummary` + optional `actionHint`) directly beneath the card's main details without mutating original carrier/merchant text.

### 2.2 AI Cross-Language Support & Dispute Studio (`TrackersAiOutreachSheetView`, 780×580)
Opened via a compact ✨ **AI Support** button on every `TrackersHubCardView` footer or from the Concierge Drawer:
1. **Tracker Context Header**: Shows entity category badge, merchant/carrier/airline, primary identifier (`trackingNumber` / flight `code` / bill amount), secondary identifier (`pnr` / `invoiceNumber` if present), and source email subject.
2. **4 Smart Support Intents** (with category-aware smart default: `.parcel`→`trackOrExpedite`, `.travel`→`rescheduleOrModify`, `.bill`→`disputeOrRefund`):
   - `trackOrExpedite` (催促物流 / 查询清关或延误状态)
   - `rescheduleOrModify` (改签航班 / 修改预订或收货地址)
   - `disputeOrRefund` (账单争议 / 破损理赔 / 申请退款)
   - `requestInvoiceOrConfirm` (索要正式发票 / 确认行程或签收)
3. **Tone, Target Language & Native Note**:
   - 4 Cultural Tones: `polite`, `firm`, `concise`, `formal`.
   - Auto-detected carrier/merchant language (`EmailTranslationHelper.detectSourceLanguageIdentifier` on `subject` + `senderName`, with manual override across `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`).
   - Native-language detail input (e.g., "包裹在法兰克福清关停留 3 天，请确认是否需要补充商业发票") woven naturally into the target-language email.
4. **Dual-Pane Output & Deterministic Identifier Fact-Check**:
   - **Target-Language Support Email Pane (Editable Subject + Body)** respecting `TranslationGlossaryStore.shared.enabledEntries`.
   - **Back-Translation Verification Pane** (`store.client.aiTranslateText` into the user's UI language).
   - **Deterministic Identifier Preservation Pill**: Verifies that exact critical identifiers from `TrackerHubItem` (`primaryCopyValue` — tracking number / flight code / bill amount — plus `secondaryCopyField?.value` such as PNR or invoice number) appear verbatim in the generated draft, flagging any missing identifier before sending.
5. **One-Click Execution**:
   - **Copy Subject & Body** to clipboard.
   - **Open in Compose**: Calls `store.prepareNewCompose()`, sets `store.composeState.to = item.senderAddress`, `store.composeState.subject`, `store.composeState.body`, and opens Compose via `@Environment(\.openWindow)` (`openWindow(id: "compose")`).

### 2.3 Real AI Execution, SQLite Cache & `--demo` Mode
- **Live AI (`store.settings.ai.enabled == true`)**:
  - **Concierge Brief**: Serializes up to 24 active `TrackerHubItem` entries into a token-budgeted digest and invokes `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: lang)` (anchor = first item's `messageId` present in `store.messages`, else `store.messages.first?.id`), persisting to SQLite cache under `trackers_ai_concierge:<fingerprint>:<lang>:<glossaryFp>` (ignoring demo-flagged cache entries when live AI is enabled).
  - **Outreach Draft**: Calls `store.client.aiDraftReply` for the target-language support email and `store.client.aiTranslateText` for back-translation verification (falling back cleanly to `aiTranslateText` if mailbox has zero anchor messages).
- **Demo Mode (`store.isDemoMode || store.launchDemoMode` when live AI disabled)**:
  - Deterministic, item-aware EN & `zh-Hans` concierge briefing and per-card bilingual annotations computed from actual `allItems`, plus realistic multilingual carrier/airline/billing outreach drafts (`en`, `zh-Hans`, `ja`, `de`, `fr`, `es`, `ko`) and back-translations preserving real tracking numbers/PNRs/invoice IDs.
- **AI Disabled (non-demo)**:
  - Clean empty-state card inside the drawer/studio with an **"Open AI Settings"** button (`store.selectedSettingsTab = .ai`, dismiss, `openSettings()`).

## 3. Architecture & File Layout
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeModels.swift` (new): Public `Sendable`/`Codable` models (`TrackersAiLanguage`, `TrackersAiSupportIntent`, `TrackersAiTone`, `TrackersAiSeverity`, `TrackersAiActionItem`, `TrackersAiCardAnnotation`, `TrackersAiConciergeReport`, `TrackersAiOutreachDraft`, `TrackersAiOutreachRequest`).
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeL10n.swift` (new): Complete EN & `zh-Hans` localization dictionary (`trackers_ai.*`) with exact 1:1 key parity.
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeEngine.swift` (new): Digest serializer (inspecting `StructuredEntity.parcel` / `.travel` / `.bill`), cache key/fingerprint helpers, Responses API prompt builders & tolerant JSON parsers, carrier/merchant language auto-detector, deterministic identifier preservation verifier, Markdown brief exporter, and rich `--demo` offline generators.
- `apple/Sources/PlumePrivacyUI/Views/TrackersAiConciergeDrawerView.swift` (new): Collapsible Atelier AI Concierge card with language selector, executive status brief, priority action queue with ✨ Draft buttons, bill/delay risk strip, Copy Brief, and AI-disabled Settings CTA.
- `apple/Sources/PlumePrivacyUI/Views/TrackersAiOutreachSheetView.swift` (new): 780×580 cross-language support/dispute studio with intent/tone/language pickers, native note box, editable Target Draft + Back-Translation panes, identifier preservation pill, Copy, and Open in Compose.
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubSheetView+AiConcierge.swift` (new): SQLite cache hydration/persistence, `runAiConciergeBrief(forceRefresh:)`, `openAiOutreach(for:intent:)`, Compose handoff helper, and copy brief helper.
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubSheetView.swift` (edit): Add `@Environment(\.openSettings)` & `@Environment(\.openWindow)`, AI concierge `@State` properties, header ✨ AI Concierge toggle button, collapsible `TrackersAiConciergeDrawerView`, pass optional `aiAnnotation` & `onOpenAiSupport` into `TrackersHubCardView`, and present `.sheet(item: $activeAiOutreachRequest)`.
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubCardView.swift` (edit): Add optional `aiAnnotation: TrackersAiCardAnnotation? = nil` and `onOpenAiSupport: (() -> Void)? = nil` (preserving backward-compatible default params), render subtle bilingual annotation banner when present, and add compact ✨ AI Support button in `footerRow`.

## 4. Constraints & Non-Goals
- Zero third-party Swift dependencies.
- Keep every modified and new `.swift` file strictly ≤ 800 lines.
- Do not modify `ServiceFootprint*`, `PlumeModels`, `PlumeAppCore`, `PlumeApp`, or Rust files.
- Never write real API keys in code or documentation.