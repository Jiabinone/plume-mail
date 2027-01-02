# Ticket: ai-contacts-vip-bilingual-strategist-and-outreach-studio-01

## Goal
Enhance `ContactsDirectorySheetView` with an **AI Contacts & VIP Relationship Strategist Drawer** (VIP promotion recommendations, key organization clusters, cross-language & cultural etiquette profiles) and an **AI Bilingual Outreach & Warm Intro Studio** with instant back-translation verification, Fact Guard, and one-click Compose handoff.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeProductivityKit/ContactsAiStrategistModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/ContactsAiStrategistEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/ContactsAiStrategistL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDirectorySheetView.swift` (edit — minimal hook only, keep <= 710 lines)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDirectorySheetView+AiStrategist.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsAiStrategistDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsAiOutreachSheetView.swift` (new)

## Implementation Requirements

### 1. Domain Models & Engine (`PlumeProductivityKit`)
- Create `ContactsAiStrategistModels.swift` (`public` + `Sendable` + `Codable`):
  - `ContactsAiDrawerTab` (`network`, `language`), `ContactsAiFormalityLevel` (`executiveFormal`, `warmProfessional`, `casualPeer`).
  - `ContactsAiVipRecommendation` (`id`, `email`, `displayName`, `domain`, `confidence: Int`, `rationale`, `suggestedTag`).
  - `ContactsAiOrgClusterInsight` (`id`, `domain`, `organizationLabel`, `memberCount`, `roleSummary`, `recommendedAction`).
  - `ContactsAiLanguageProfile` (`id`, `email`, `displayName`, `domain`, `inferredLanguageCode`, `formality`, `etiquetteNote`, `greetingExample`).
  - `ContactsAiNetworkReport` (`executiveSummary`, `vipRecommendations`, `orgClusters`, `languageProfiles`, `outputLanguage`, `generatedAt`, `isDemo`, `isHeuristic`, `fromCache`).
  - `ContactsAiOutreachTarget` (`Identifiable`: `id`, `title`, `recipients: [String]`, `domainHint: String?`, `suggestedLanguage: TranslationTargetLanguage`, `isGroup: Bool`).
  - `ContactsAiOutreachScenario` (`warmCheckIn`, `bilingualIntro`, `vipFollowUp`, `groupAnnouncement`), `ContactsAiOutreachTone` (`executiveFormal`, `warmProfessional`, `conciseDirect`).
  - `ContactsAiFactGuardReport` (`preservedTokens: [String]`, `missingTokens: [String]`, `isClean: Bool`), `ContactsAiOutreachDraft`.
- Create `ContactsAiStrategistEngine.swift`:
  - Deterministic FNV-1a cache key (`contacts_ai_net:<hash>:<lang>`) + 6-hour TTL JSON cache envelope.
  - Compact digest serializer summarizing top contacts (`DirectoryContactRecord`), `FrequentSenderCandidate`, `ContactDomainGroup`, and `ContactGroupRecord` (bounded size to keep Responses API fast).
  - Prompt builders for (a) Network + VIP + Language Etiquette JSON analysis, (b) Bilingual Outreach drafting (with `TranslationGlossaryStore.shared` active terms), and (c) Back-Translation into UI locale.
  - Fault-tolerant JSON fence stripper & decoder.
  - `verifyOutreachFacts(target:talkingPoints:subject:body:)` checking recipient names/organization/numeric tokens/dates/URLs from user talking points.
  - Deterministic EN/ZH-Hans `demoNetworkReport`, `demoOutreachDraft`, `heuristicNetworkReport`, `heuristicOutreachDraft`, and `exportNetworkBriefMarkdown`.
- Create `ContactsAiStrategistL10n.swift`:
  - 100% symmetric EN and `zh-Hans` tables under `contacts_ai.*`.

### 2. SwiftUI Integration (`PlumeProductivityUI`)
- In `ContactsDirectorySheetView.swift`:
  - Add `@Environment(\.openSettings) var openSettings` (note: `@Environment(\.openWindow)` already exists!).
  - Add internal `@State` properties for drawer visibility (`showAiDrawer`), tab (`aiDrawerTab`), target language (`aiOutputLanguage`), `aiNetworkReport`, loading/error states, `aiOutreachTarget: ContactsAiOutreachTarget?`, and cancellable `Task`.
  - Add `aiStrategistToggleButton` in `headerBar`, expand sheet width smoothly when `showAiDrawer` is active, mount trailing `aiStrategistDrawerPane`, attach `.sheet(item: $aiOutreachTarget) { aiOutreachSheetContent($0) }`, and cancel task on `onDisappear`.
- In `ContactsDirectorySheetView+AiStrategist.swift`:
  - Implement `toggleAiDrawer`, `runAiNetworkAnalysis(forceRefresh:)`, `promoteRecommendedVip(_:)`, `filterDirectoryByDomain(_:)`, `openOutreachForContact(...)`, `openOutreachForDomain(...)`, `openGeneralOutreach()`, `copyAiNetworkBriefMarkdown()`, `openAiSettings()`.
  - Anchor live `aiDraftReply` to the most recent message from any listed contact or `store.messages.first?.id` (gracefully merging `heuristicNetworkReport` when mailbox is empty). Never persist cache entries in `--demo` mode.
- In `ContactsAiStrategistDrawerView.swift`:
  - Plume Atelier 320pt trailing drawer: output language picker, Refresh/Close controls, `Network | Language` segmented bar, Executive Summary card, VIP Recommendations list with live **Promote VIP** / **VIP** status pill (reacts to `vipEmailSet`), Organization Clusters list with **Filter** and **Outreach** buttons, Language & Etiquette cards with inferred language chip + formality pill + cultural tip + greeting preview + **Draft** button, AI-disabled CTA card, and sticky footer (**Copy Brief** + **Bilingual Outreach**).
- In `ContactsAiOutreachSheetView.swift`:
  - Clean `840×600` sheet: recipient summary bar (with option to switch/pick from directory contacts if launched generically), Scenario + Tone + 7-language Target pickers, mother-tongue talking points editor + Generate/Regenerate CTA, side-by-side editable Target Subject/Body and Back-Translation Verification pane, **Outreach Fact Guard** status bar, **Copy Bilingual Draft**, and **Open in Compose** (`store.prepareNewCompose()`, fill `to`, `subject`, `body`, `openWindow(id: "compose")`).

## Fast-Dev Zero-Compile Mode Constraints (MANDATORY)
- **DO NOT** write unit tests, **DO NOT** run `swift test` / `cargo test`, **DO NOT** run `swift build` / `cargo check`, and **DO NOT** run `scripts/check-file-lines.sh`.
- Self-verify every file is `<= 800` lines (`wc -l`), every EN & `zh-Hans` L10n key is 100% symmetric, all Swift 6 types/imports/access modifiers are strictly compile-clean, and no API keys or placeholders exist.
- Commit cleanly on your branch and deliver.
