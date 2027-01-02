# Compose Outbound Link AI Bilingual Pre-Send Auditor & Access-Guide Studio

## Problem Statement
`ComposeLinkSanitizerBarView` currently performs regex-level URL hygiene (stripping UTM/click-ID parameters and flagging plain HTTP, punycode hosts, and overly long URLs). In real cross-border work email, users repeatedly hit higher-order outbound link failures that regex alone cannot solve:
1. **Internal / Secret Leak Hazards**: pasting `localhost`, staging/intranet hosts (`staging.*`, `10.x`, `internal.*`), or URLs carrying sensitive auth query parameters (`?token=`, `?key=`, `?sig=`, `?session=`) to external recipients.
2. **External Recipient Access Walls**: sharing private Google Docs, Notion, Figma, Jira, Confluence, or GitHub URLs with external partners who will hit a "Request Access" wall, delaying deals across timezones.
3. **Deliverability & Reputation Risks**: URL shorteners (`bit.ly`, `tinyurl.com`, `t.co`) and plain HTTP / lookalike links that trigger enterprise spam filters.
4. **Messy Raw URL Dumps Across Languages**: dumping raw tracking-heavy URLs into an English/Japanese/German/Chinese email without clear localized link labels or access instructions ("View-only, no login required").

## Goals
- Provide a pure-Swift deterministic pre-send link analyzer (`ComposeLinkAiEngine`) in `PlumeComposeKit` that evaluates every URL in the draft body against external recipient domains and detects internal/staging hosts, secret-bearing query params, external access-wall hosts (Docs/Notion/Figma/Confluence/Jira/Drive/GitHub), URL shorteners, and tracking parameters.
- Layer live AI reasoning via `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json", glossary:...)` to produce a bilingual pre-send link risk verdict (`ready` / `caution` / `block`), per-link actionable recommendations, and a clean localized **Reference Links & Access Guide** block in the recipient's target language (`EN`, `ZH`, `JA`, `KO`, `FR`, `DE`, `ES`).
- Verify the generated localized Reference Links & Access Guide via genuine back-translation through `store.client.aiTranslateText(...)` so the sender can verify meaning and access notes in their native language before inserting.
- Support one-click **Clean Links & Insert Bilingual Link Guide** into `bodyText` with full undo compatibility (`undoBeforeBody`), plus **Copy Clean Links** and **Copy Bilingual Guide**.
- Surface cleanly from `ComposeLinkSanitizerBarView` (zero height on clean drafts; compact AI pill button + collapsible `ComposeLinkAiDrawerView` + full `ComposeLinkAiStudioSheetView`) with full EN/ZH-Hans localization parity and rich `--demo` showcase behavior.

## Design
### 1. Domain Kit (`PlumeComposeKit`)
- **`ComposeLinkAiModels.swift`**:
  - `ComposeLinkAiVerdict`: `.ready`, `.caution`, `.block`.
  - `ComposeLinkHazardKind`: `.internalOrStaging`, `.secretQueryParam`, `.externalAccessWall`, `.urlShortener`, `.insecureHttp`, `.punycodeHost`, `.trackingNoise`.
  - `ComposeLinkAiItemAssessment`: `id`, `rawUrl`, `cleanUrl`, `host`, `hazards: [ComposeLinkHazardKind]`, `severity` (`.low`, `.medium`, `.high`), `displayLabel`, `accessNote`, `recommendation`.
  - `ComposeLinkAiGuideTone`: `.concise`, `.formal`, `.clientFriendly`.
  - `ComposeLinkAiAuditReport`: `verdict`, `summary`, `secondarySummary`, `items: [ComposeLinkAiItemAssessment]`, `suggestedGuideMarkdown`, `suggestedGuidePlainText`, `backTranslation`, `source` (`.ai` / `.localFallback`), `targetLanguage: TranslationTargetLanguage`, `tone: ComposeLinkAiGuideTone`.
- **`ComposeLinkAiEngine.swift`**:
  - `extractAllUrls(in body: String) -> [String]` + `hasExternalRecipients(recipients: [String], senderDomain: String?) -> Bool`.
  - `buildDeterministicReport(subject:body:recipients:senderDomain:targetLanguage:tone:localeCode:) -> ComposeLinkAiAuditReport`: deterministic URL hazard classifier (detects `localhost`, RFC1918 IPs, `staging.`/`internal.`/`dev.`, secret param keys `token`/`key`/`api_key`/`auth`/`sig`/`signature`/`password`/`secret`, access-wall SaaS hosts `docs.google.com`/`drive.google.com`/`notion.so`/`figma.com`/`atlassian.net`/`confluence`/`github.com`, shorteners `bit.ly`/`tinyurl.com`/`t.co`/`goo.gl`/`ow.ly`, plus `OutboundLinkSanitizerEngine.analyze(in:)` findings) and builds clean localized Reference Links & Access Guide markdown/plain-text blocks in EN/ZH/JA/KO/FR/DE/ES.
  - `buildAuditPrompt(...)` & `parseAuditResponse(rawText:fallback:)`: builds strict JSON-schema prompt for `ai.complete_text` (never `ai.translate_text`) and defensively strips code fences / parses JSON with graceful fallback to deterministic fields.
  - `buildGuideInsertionBody(originalBody:cleanLinks:guideBlock:useMarkdown:)`: cleans tracked links (using `OutboundLinkSanitizerEngine.sanitizeAll(in:)`) and appends/updates a cleanly separated Reference Links & Access Guide section.
  - `demoSampleDraftBody(localeCode:)`: realistic multilingual demo draft containing a UTM-laden product link, a private Notion/Google Doc link, and a `staging.` URL so `--demo` immediately showcases full risk audit + bilingual access guide.
- **`ComposeLinkAiL10n.swift`**: complete EN & ZH-Hans string dictionary (`compose_link_ai.*`) covering drawer, studio sheet, hazard badges, verdicts, tones, actions, and accessibility labels.

### 2. Compose UI (`PlumeComposeUI` + minimal wiring in `ComposeWindowView.swift`)
- **`ComposeWindowView.swift`** (currently 782 lines — add only 2–3 lines passing `store: store`, `draftSubject: store.composeState.subject`, `recipientAddresses: ...` to `ComposeLinkSanitizerBarView`, staying strictly ≤ 790 lines).
- **`ComposeLinkSanitizerBarView.swift`** (currently 741 lines — add optional `store: AppStore? = nil`, `draftSubject: String = ""`, `recipientAddresses: [String] = []`, `@State var showAiLinkStudio: Bool = false`, `@State var showAiLinkDrawer: Bool = false`, and mount a compact AI audit pill button in `activeAuditStrip` + drawer/sheet helpers defined in the extension, staying strictly ≤ 775 lines).
- **`ComposeLinkSanitizerBarView+AiAuditor.swift`**: hosts AI state orchestration (`runAiLinkAudit`, `generateBilingualLinkGuide`, `runBackTranslation`, `applyCleanLinksAndGuide`), calling `store.client.aiCompleteText(...)` for JSON audit & localized guide drafting and `store.client.aiTranslateText(...)` only for back-translation verification, with active glossary params from `TranslationGlossaryStore.shared`.
- **`ComposeLinkAiDrawerView.swift`**: compact inline collapsible preview strip inside Compose showing verdict badge, hazard counts (Internal/Secret, Access Wall, Shortener/Tracking), concise summary, and one-click "Open Link Studio" / "Apply Clean Links" buttons.
- **`ComposeLinkAiStudioSheetView.swift`**: full Atelier modal studio (`700 × 560`) with:
  - Header (verdict badge, Live AI / Local Fallback / Demo badge, Refresh AI Audit button);
  - Tabbed or split layout: (1) **Link Risk & External Access Audit** list with per-link hazard chips, clean URL diff, and one-click remove/replace; (2) **Bilingual Reference Links & Access Guide** workbench with Target Language picker (`EN/ZH/JA/KO/FR/DE/ES`), Tone selector (`Concise`/`Formal`/`Client-Friendly`), Markdown vs Plain Text toggle, live editable guide preview, and **Native Back-Translation Verification** card;
  - Footer actions: Copy Guide, Clean Links Only, and primary **Clean Links & Insert Bilingual Guide** (preserving `undoBeforeBody`).

## Non-Goals
- Do not modify `ComposeWindowView+Header.swift`, `ComposeRecipientTimezoneStripView*`, `ComposeAttachment*`, `ComposeIdentity*`, `ComposeMeetingSlots*`, `ComposeQuote*`, or `ComposeSlash*`.
- Do not send structured JSON prompts through `ai.translate_text`.
- Do not write unit tests or run build/test commands in this fast-dev round.