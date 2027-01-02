# Ticket 01: AI Contacts Discovery & Domain Clusters Bilingual Qualifier Studio

## Goal
在 `PlumeProductivityKit` 与 `PlumeProductivityUI` 中完整实现 `docs/specs/ai-contacts-discovery-bilingual-qualifier-studio.md`，为 `ContactsDiscoverySectionView` 的 Discover 与 Domains 标签页补齐 AI 双语资格甄别、域名组织画像、一键采纳与回译破冰邮件闭环。

## Owned Paths (Strict)
- `apple/Sources/PlumeProductivityKit/ContactsDiscoveryAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/ContactsDiscoveryAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/ContactsDiscoveryAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDiscoveryAiDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDiscoveryAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDiscoverySectionView+AiQualifier.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDiscoverySectionView.swift` (edit minimal hooks)
- `docs/specs/ai-contacts-discovery-bilingual-qualifier-studio.md` (already written by orchestrator)
- `docs/tickets/ai-contacts-discovery-bilingual-qualifier-studio/01-ai-contacts-discovery-bilingual-qualifier-studio.md` (already written by orchestrator)

## Implementation Plan
1. **Domain Models (`ContactsDiscoveryAiModels.swift`)**
   - Define `DiscoveryAiTier` (`promoteVip`, `saveContact`, `needsReview`, `automatedNoise`), `DiscoveryAiTone` (`formal`, `warm`, `concise`), `DiscoveryAiCandidateVerdict` (`email`, `displayName`, `domain`, `tier`, `inferredLanguage`, `recommendedTone`, `roleHint`, `rationale`, `confidence`), `DiscoveryAiDomainBrief` (`domain`, `orgLabel`, `inferredLanguage`, `etiquetteHint`, `relationshipSummary`, `recommendedAction`, `memberCount`, `vipCount`), `DiscoveryAiWarmIntroIntent` (`warmCheckIn`, `relationshipIntro`, `vendorSync`, `executiveBriefing`), `DiscoveryAiWarmIntroDraft` (`recipientEmail`, `recipientName`, `targetLanguage`, `subject`, `body`, `backTranslatedSubject`, `backTranslatedBody`, `tone`), `DiscoveryAiFactCheck`, and `ContactsDiscoveryAiReport`.
   - Conform all types to `Codable, Sendable, Equatable` (and `Identifiable` where needed).

2. **Local Qualifier, Prompt/Parser, Cache & Demo Engine (`ContactsDiscoveryAiEngine.swift`)**
   - Implement FNV-1a 64-bit cache key (`contacts_disc_ai_qual_v1_<hex>`) covering sorted candidate emails/counts, domain group summaries, `AppLanguage`, and `TranslationGlossaryEntry.fingerprint(for:)`, plus 6h TTL SQLite KV envelope encode/decode.
   - Implement `qualifyLocally(candidates:domainGroups:localeCode:isDemo:)`:
     - Uses `ContactsDiscoveryEngine.isAutomatedAddress` / `personalWebmailDomains`, message frequency, unread backlog, TLD/script heuristics (`.jp`/CJK/Kana/Hangul/`.de`/`.fr`/`.es`) to infer language, tone, and tier deterministically.
   - Implement `buildQualifierPrompt(...)`, resilient `parseQualifierResponse(...)`, and `verifyFacts(report:candidates:domainGroups:)` discarding any hallucinated emails/domains not present in inputs.
   - Implement `buildWarmIntroPrompt(recipientName:recipientEmail:domainBrief:intent:tone:targetLanguage:note:glossary:)` and resilient `parseWarmIntroResponse(...)`, plus rich EN/ZH-Hans `demoReport(candidates:domainGroups:localeCode:)` and `demoWarmIntroDraft(...)`.

3. **Localization (`ContactsDiscoveryAiL10n.swift`)**
   - Provide `public enum ContactsDiscoveryAiL10n: Sendable` with 100% key-identical `en` and `zhHans` dictionaries.

4. **Section Hooks & Live AI Orchestration (`ContactsDiscoverySectionView.swift` & `ContactsDiscoverySectionView+AiQualifier.swift`)**
   - Inspect existing `saveCandidate`, `promoteDomainGroupToVip`, and `sectionBanner` in `ContactsDiscoverySectionView.swift` before editing; keep edits strictly ≤ 45 lines (add `@State` hooks, AI trigger button in `sectionBanner`, collapsible `ContactsDiscoveryAiDrawerView`, and `.sheet(isPresented: $showAiStudio)`), keeping file ≤ 655 lines.
   - In `ContactsDiscoverySectionView+AiQualifier.swift`, implement:
     - `runAiQualification(forceRefresh:)` with 6h SQLite KV cache + `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` (`TranslationGlossaryStore.shared.rpcGlossaryParams`) + clean offline/`--demo` fallback;
     - `applyRecommendedSaves(promoteVips:)` invoking existing `contactStore` persistence and `await store.setSendersVip(...)`, then calling `onContactsChanged()` and `onFeedback(...)`;
     - `generateWarmIntro(...)` generating target-language draft + back-translation (`aiTranslateText` with `tone: "literal"` into UI locale);
     - `openWarmIntroInCompose(_ draft:)` calling `store.prepareNewCompose()`, populating `store.composeTo`, `store.composeSubject`, `store.composeBody`, and calling `openWindow(id: "compose")` (verify exact `AppStore` compose property names before writing!).

5. **Drawer & Studio Views (`ContactsDiscoveryAiDrawerView.swift`, `ContactsDiscoveryAiStudioSheetView.swift`)**
   - `ContactsDiscoveryAiDrawerView`: Compact Atelier card showing VIP/Save/Noise counts, Fact Guard badge, top qualified highlights with inferred language chips, 1-click "Apply Recommended" CTA, and "Open Qualifier Studio" button.
   - `ContactsDiscoveryAiStudioSheetView` (780×580): 3-tab studio (`Candidates`, `Domain Profiles`, `Warm Intro`):
     - Candidates tab: tier filters, language & role chips, per-row Save / Save + VIP buttons, bulk Apply Recommended;
     - Domain Profiles tab: enterprise domain bilingual briefs, etiquette hints, 1-click Promote Domain VIP, and "Draft Intro" handoff to Tab 3;
     - Warm Intro tab: recipient picker, intent/tone/7-language controls, optional user note, generated target-language Subject/Body side-by-side with Back-Translation Verification card, Copy, and Open in Compose.
   - Respect `palette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion.adaptive`, and Swift 6 concurrency.

## Fast Dev Mode & Quality Constraints
- **极速零编译模式**：严禁编写单元测试文件，严禁执行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- 务必先核对 `ContactsDiscoverySectionView.swift` 内现有 `saveCandidate` / `contactStore` 调用及 `AppStore+Compose.swift` 的 compose 字段名，确保零编译错误。
- 所有新建/修改文件严格 ≤ 800 行，严禁触碰 `ContactsGroupsSectionView*` 与 `ContactsDirectorySheetView.swift`，严禁写入真实 API Key，保证 EN/ZH 键对称及 `--demo` 体验完整。
