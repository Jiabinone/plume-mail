# Ticket: ai-contact-groups-bilingual-architect-studio-01

## Goal
Build the **AI Multilingual Contact Group Architect, Cross-Language Audience Audit & Bilingual Broadcast Studio** in `PlumeProductivityKit` and `PlumeProductivityUI`, integrated cleanly into `ContactsGroupsSectionView`.

## Strict Fast-Dev Constraints (MUST FOLLOW)
- **极速零编译模式**：严禁编写单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- 专注一次写出高质量、可直接通过 Swift 6 编译的生产代码；严禁引入第三方依赖；严禁留假按钮或占位 stub。
- **单文件行数红线 ≤ 800 行**：`ContactsGroupsSectionView.swift` 当前为 645 行，仅做轻量接线改动（总行数严控 ≤ 690 行），所有 AI 视图逻辑放入 `ContactsGroupsSectionView+AiArchitect.swift`、`ContactGroupsAiDrawerView.swift` 和 `ContactGroupsAiStudioSheetView.swift`。
- **严禁修改 `ContactsDirectorySheetView.swift`**（无需改动，所需依赖均已传入 `ContactsGroupsSectionView`）。

## Owned Paths
- `apple/Sources/PlumeProductivityKit/ContactGroupsAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/ContactGroupsAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityKit/ContactGroupsAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsGroupsSectionView.swift` (edit, minimal wiring only)
- `apple/Sources/PlumeProductivityUI/Views/ContactsGroupsSectionView+AiArchitect.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactGroupsAiDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactGroupsAiStudioSheetView.swift` (new)
- `docs/specs/ai-contact-groups-bilingual-architect-studio.md` (already written by coordinator)
- `docs/tickets/ai-contact-groups-bilingual-architect-studio/01-ai-contact-groups-bilingual-architect-studio.md` (already written by coordinator)

## Implementation Plan

### 1. Models & L10n (`PlumeProductivityKit`)
- Create `ContactGroupsAiModels.swift` (`public`, `Sendable`, `Codable`, `Equatable`):
  - `ContactGroupAiBroadcastFormat`: `.dualLanguage`, `.targetWithBackTranslation`, `.localizedSingle`
  - `ContactGroupAiBroadcastTone`: `.executive`, `.partnerWarm`, `.formalNotice`, `.conciseUpdate`
  - `ContactGroupAiAuditSeverity`: `.high`, `.medium`, `.info`
  - `ContactGroupAiAuditKind`: `.externalMultiDomainExposed`, `.mixedLanguageAudience`, `.oversizedGroup`, `.singleMemberGroup`, `.missingDisplayNames`
  - `ContactGroupAiLanguageBucket`: `languageCode`, `displayName`, `memberCount`
  - `ContactGroupAiAuditFinding`: `id`, `groupId: UUID`, `groupHandle: String`, `kind`, `severity`, `title`, `detail`, `canAutoSwitchToBcc: Bool`
  - `ContactGroupAiPortfolioAudit`: `hygieneScore: Int`, `totalGroups: Int`, `totalMembers: Int`, `externalExposedCount: Int`, `mixedLanguageGroupCount: Int`, `languageBuckets: [ContactGroupAiLanguageBucket]`, `findings: [ContactGroupAiAuditFinding]`, `summaryText: String`
  - `ContactGroupAiBlueprint`: `name`, `handle`, `color: ContactGroupColor`, `recommendedRole: ContactGroupDefaultRole`, `groundedMembers: [String]`, `droppedHallucinatedCount: Int`, `languageSummary: String`, `rationaleTarget: String`, `rationaleBackTranslation: String`, `reasoningTrace: String?`, `isDemoFallback: Bool`
  - `ContactGroupAiBroadcastDraft`: `groupId: UUID`, `groupHandle: String`, `targetLanguage: String`, `format: ContactGroupAiBroadcastFormat`, `tone: ContactGroupAiBroadcastTone`, `subjectTarget: String`, `bodyTarget: String`, `backTranslationSummary: String`, `factGuardPassed: Bool`, `unmatchedTokens: [String]`, `glossaryAppliedCount: Int`, `reasoningTrace: String?`, `isDemoFallback: Bool`
- Create `ContactGroupsAiL10n.swift`:
  - Complete `en` and `zh-Hans` localization dictionary with 100% key parity across drawer, audit findings, NL group architect, broadcast studio, format/tone pickers, quick-start presets, and confirmation toasts.

### 2. Core Engine (`ContactGroupsAiEngine.swift` in `PlumeProductivityKit`)
- `auditPortfolio(groups:contacts:localeCode:) -> ContactGroupAiPortfolioAudit`:
  - Inspects every group's member emails & domains:
    - Flags `.externalMultiDomainExposed` when distinct domains ≥ 2 (or mixed freemail + external domains) and `group.defaultRole != .bcc`, setting `canAutoSwitchToBcc = true`.
    - Infers member languages (from CJK/Kana/Hangul script in display names, TLD cues like `.jp`, `.cn`, `.de`, `.fr`, `.kr`, and `SenderLanguageProfileStore.shared` if configured) and detects `.mixedLanguageAudience` when ≥ 2 languages coexist.
    - Flags `.oversizedGroup` (> 25 members) and `.singleMemberGroup` (≤ 1 member).
  - Computes Hygiene Score (`0...100`) and bilingual summary text.
- `buildGroupArchitectPrompt(userPrompt:contacts:existingGroups:localeCode:) -> String`:
  - Feeds up to 40 ranked local contacts (name, email, domain, VIP flag, inferred language) and existing handles so the AI proposes a clean non-colliding `@handle`, color, BCC/CC/To role, and strictly grounded member list.
- `parseGroupBlueprint(raw:contacts:existingGroups:localeCode:) -> ContactGroupAiBlueprint?`:
  - Extracts `<thinking>` reasoning trace, parses JSON resiliently, validates every member email against `contacts` (exact case-insensitive match), drops any hallucinated addresses and records `droppedHallucinatedCount`, deduplicates `@handle` against `existingGroups`.
- `buildBroadcastPrompt(group:topicPrompt:targetLanguage:format:tone:glossaryEntries:localeCode:) -> String` + `parseBroadcastDraft(...)` + deterministic `verifyFactGuard(sourcePrompt:generatedBody:)` checking numeric/date/URL token fidelity.
- FNV-1a 6-hour SQLite KV cache keys (`contact_groups_ai_v1:...`) + high-fidelity deterministic `--demo`/offline fallbacks (`buildFallbackGroupBlueprint(...)`, `buildFallbackBroadcastDraft(...)`) + 4 localized quick-start architect prompts.

### 3. UI Integration (`PlumeProductivityUI`)
- Edit `ContactsGroupsSectionView.swift` (keep strictly **≤ 690 lines**):
  - Remove `private` on helpers/state needed by the extension (`localeCode`, `displayedGroups`, `palette`, `reduceMotion`, `l(_:)`).
  - Add `@State var showAiDrawer: Bool = false` and `@State var showAiStudioSheet: Bool = false` and `@State var aiStudioInitialGroupId: UUID? = nil`.
  - Add `aiHeaderTriggerButton` in `bannerHeader` trailing edge.
  - Render `if showAiDrawer { aiDrawerSection }` between `controlsBar` and `listBody`.
  - Add a compact sparkles icon button on each group row (or via helper in `+AiArchitect.swift`) to jump straight into Bilingual Broadcast for that group.
  - Attach `.sheet(isPresented: $showAiStudioSheet) { aiStudioSheetContent }`.
- Create `ContactsGroupsSectionView+AiArchitect.swift`:
  - `aiHeaderTriggerButton`, `aiDrawerSection`, `aiStudioSheetContent`, `switchGroupToBcc(groupId:)`, `createGroupFromBlueprint(_:)`, and `composeBroadcastToGroup(group:draft:)` (sets `store.composeState.subject` and `store.composeState.body` after calling `onComposeToGroup(group)` so recipients + verified bilingual broadcast land in Compose seamlessly!).
- Create `ContactGroupsAiDrawerView.swift`:
  - Compact collapsible inline radar banner showing Hygiene Score, external BCC-risk count, mixed-language group count, top 2–3 findings with 1-click **"Switch to BCC"** remediation button, and **"Open AI Group Studio"** CTA.
- Create `ContactGroupsAiStudioSheetView.swift` (780×600 Atelier sheet):
  - Two-tab studio:
    1. **Smart Group Architect**: Natural-language prompt input + 4 localized preset chips → live streaming via `store.client.aiPolishTextStream` (Responses API with collapsible `<thinking>` reasoning trace & 6h KV cache, auto-fallback in `--demo`/offline) → Blueprint Card (name, `@handle`, color dot, To/CC/BCC recommendation badge, grounded member pills + zero-hallucination verification badge, bilingual rationale) → **1-Click "Save Group"**.
    2. **Bilingual Broadcast Composer**: Group picker + audience language mix chips + Format (`Dual-Language EN+ZH` / `Target + Back-Translation` / `Localized Single`), Target Language, Tone, Glossary Lock toggle, and Topic/Key-Points field → streaming bilingual draft with side-by-side back-translation & Fact Guard badge → **1-Click "Compose to Group"** & **Copy Draft**.

## Definition of Done
- Compiles cleanly under Swift 6 with zero third-party packages and explicit imports (`PlumeModels`, `PlumeAppCore`, `PlumeClient`, `PlumeProductivityKit`).
- Every file strictly ≤ 800 lines (`ContactsGroupsSectionView.swift` ≤ 690 lines).
- EN and ZH-Hans localization keys are 100% symmetric.
- Works end-to-end both with live Responses API streaming and offline/`--demo` without mutating real user data.
