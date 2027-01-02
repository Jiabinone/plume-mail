# Spec: AI Contacts & VIP Relationship Strategist, Language Etiquette Radar & Bilingual Outreach Studio

## 1. Background & User Problem
`ContactsDirectorySheetView` lets users browse local contacts, discover frequent senders from their mailbox, inspect organization domain groups, and manage custom contact groups. However, cross-border professionals face three daily friction points directly inside their Contacts Directory:
1. **VIP & Key-Account Prioritization**: Users have dozens of contacts across multiple domains, making it hard to identify which high-leverage executives/partners deserve VIP elevation, which domains form critical client/vendor clusters, or which dormant VIP relationships need a check-in.
2. **Cross-Language & Cultural Etiquette Guesswork**: When reaching out to international contacts or organization groups (e.g., Tokyo partner, Berlin vendor, Shanghai executive, US investor), users must guess the appropriate communication language, greeting formality, and cultural etiquette norms.
3. **Cold-Start Bilingual Outreach**: Drafting a warm check-in, cross-language introduction, or group announcement directly from Contacts still drops users into a blank compose window with no mother-tongue-to-target-language drafting, back-translation verification, or fact checking.

## 2. Goals & Non-Goals
### Goals
- Add a slide-in **AI Contacts & VIP Strategist Drawer** (`ContactsAiStrategistDrawerView`) to `ContactsDirectorySheetView` with two tabs:
  - **Network & VIP (`network`)**: Responses API-powered relationship analysis of `allRecords`, `discoverCandidates`, `domainGroups`, and `groupStore.allGroups()` (cached in SQLite KV `contacts_ai_net:<hash>:<lang>`, 6h TTL). Produces:
    - Executive Network Summary & Relationship Health Metrics;
    - **VIP Promotion Recommendations**: prioritized non-VIP contacts with AI rationale, confidence score, and **One-Click Promote to VIP** (wires directly to `store.toggleSenderVip(senderAddr:displayName:)` + refreshes directory state);
    - **Key Organization Clusters**: domain summaries with strategic role tags and **One-Click Filter Directory** (sets `activeMode = .directory` + `searchQuery = domain`) or **Draft Group Outreach**.
  - **Language & Etiquette (`language`)**: Cross-language communication radar mapping top contacts & organization domains to inferred preferred language (`TranslationTargetLanguage`), formality level (`executiveFormal` / `warmProfessional` / `casualPeer`), cultural greeting/etiquette tip, and **One-Click Bilingual Outreach** button for any entry.
- Add an **AI Bilingual Outreach & Warm Intro Studio** (`ContactsAiOutreachSheetView`) supporting either a **Single Contact** or an **Organization Domain / Contact Group**:
  - Scenarios: `warmCheckIn`, `bilingualIntro`, `vipFollowUp`, `groupAnnouncement`.
  - 7-language target selector (`TranslationTargetLanguage`), tone selector (`executiveFormal` / `warmProfessional` / `conciseDirect`), and a mother-tongue intent/talking-points input field.
  - Generates polished target-language Subject + Body + **Instant Back-Translation Verification** into the user's UI language + **Outreach Fact Guard** (verifying recipient name(s), organization/domain, and any numeric dates/amounts/IDs in the user's talking points are preserved accurately).
  - One-click **Copy Bilingual Draft** and **Open in Compose** (`store.prepareNewCompose()`, populates `to`/`cc`, `subject`, `body`, `openWindow(id: "compose")`).
- Complete `--demo` offline fixtures aligned with `ContactAutocompleteStore.seedDemoContactsIfEmpty`, plus local heuristic fallback and `Open AI Settings` CTA when AI is disabled.

### Non-Goals
- No third-party Swift packages, no Rust backend modifications, and no changes to `ContactAutocompleteStore` or `ContactsDiscoveryEngine`.

## 3. Architecture & Module Ownership
### `PlumeProductivityKit` (depends only on `PlumeModels`)
- `ContactsAiStrategistModels.swift`:
  - `ContactsAiDrawerTab` (`network`, `language`)
  - `ContactsAiFormalityLevel` (`executiveFormal`, `warmProfessional`, `casualPeer`)
  - `ContactsAiVipRecommendation`, `ContactsAiOrgClusterInsight`, `ContactsAiLanguageProfile`, `ContactsAiNetworkReport`
  - `ContactsAiOutreachTarget` (supports single contact or multi-recipient group/domain with default role)
  - `ContactsAiOutreachScenario` (`warmCheckIn`, `bilingualIntro`, `vipFollowUp`, `groupAnnouncement`)
  - `ContactsAiOutreachTone` (`executiveFormal`, `warmProfessional`, `conciseDirect`)
  - `ContactsAiFactGuardReport` (`preservedTokens`, `missingTokens`, `isClean`)
  - `ContactsAiOutreachDraft`
- `ContactsAiStrategistEngine.swift`:
  - Deterministic FNV-1a cache key & 6h TTL JSON envelope (`contacts_ai_net:<hash>:<lang>`)
  - Compact directory/domain/recent-message digest builder + Responses API prompt builders for Network & Language Radar JSON and Bilingual Outreach + Back-Translation (respecting `TranslationGlossaryStore.shared`)
  - Fault-tolerant JSON fence stripper & decoder
  - Outreach Fact Guard (`verifyOutreachFacts(target:talkingPoints:subject:body:)`)
  - Rich deterministic EN/ZH-Hans `demoNetworkReport(...)`, `demoOutreachDraft(...)`, and heuristic fallbacks (`heuristicNetworkReport`, `heuristicOutreachDraft`)
  - `exportNetworkBriefMarkdown(...)`
- `ContactsAiStrategistL10n.swift`:
  - Complete symmetric EN / `zh-Hans` dictionary (`contacts_ai.*`).

### `PlumeProductivityUI`
- `ContactsDirectorySheetView.swift`:
  - Minimal hook: add `@Environment(\.openSettings)`, AI drawer/sheet `@State` properties, header **AI Strategist** sparkle toggle button, dynamic sheet width when drawer is open, trailing `aiStrategistDrawerPane`, `.sheet(item: $aiOutreachTarget)`, and `onDisappear` task cancellation. Keep file <= 710 lines.
- `ContactsDirectorySheetView+AiStrategist.swift`:
  - Orchestration: SQLite KV cache lookup/save, live Responses API call via `store.client.aiDraftReply` (anchored to matching contact message or `store.messages.first?.id`, with graceful `aiTranslateText` + heuristic fallback when mailbox is empty), one-click VIP promotion (`promoteRecommendedVip`), domain filter jump, Markdown copy, and `openAiSettings()`.
- `ContactsAiStrategistDrawerView.swift`:
  - Clean Plume Atelier 320pt trailing pane with target language menu, Refresh/Close, `Network | Language` segmented control, VIP recommendation cards with **Promote VIP** button (updating immediately when already VIP), Organization cluster cards with **Filter** & **Outreach** actions, Language & Etiquette cards with language badge + formality pill + cultural tip + **Draft Outreach** action, and sticky footer (`Copy Brief` + `Bilingual Outreach`).
- `ContactsAiOutreachSheetView.swift`:
  - Dedicated `840×600` sheet: recipient chip strip (single contact or group/domain members), Scenario & Tone selectors, 7-language Target picker, mother-tongue talking points editor + Generate/Regenerate CTA, side-by-side editable Target Draft (Subject + Body) and Back-Translation Verification pane, live **Outreach Fact Guard** strip, `Copy Bilingual Draft`, and `Open in Compose`.

## 4. File Size & Concurrency Compliance
- Every file strictly `<= 800` lines; Swift 6 strict concurrency (`Sendable` models, `@MainActor` views, cancellable tasks).
- Zero third-party dependencies; explicit module imports only.
