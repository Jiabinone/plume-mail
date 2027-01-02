# Ticket: AI Multilingual Signature Harvester, Cultural Title Normalizer & Bilingual CRM Outreach Studio (`ai-signature-harvester-bilingual-crm-studio-01`)

## Objective
Implement the end-to-end **AI Multilingual Signature Harvester & Bilingual CRM Studio** in `PlumeProductivityKit` and `PlumeProductivityUI` per `docs/specs/ai-signature-harvester-bilingual-crm-studio.md`.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeProductivityKit/SignatureHarvesterAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/SignatureHarvesterAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityKit/SignatureHarvesterAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/SignatureHarvesterAiDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/SignatureHarvesterAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/SignatureHarvesterSheetView+AiEnricher.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/SignatureHarvesterSheetView.swift` (modify — keep strictly ≤ 775 lines)

## Implementation Checklist
1. **Models (`SignatureHarvesterAiModels.swift`)**:
   - Define `SignatureAiSeniorityTier`, `SignatureAiFormalityLevel`, `SignatureAiIntroPurpose`, `SignatureAiDeltaKind`, `SignatureAiFieldDelta`, `SignatureAiFactGuardReport`, `SignatureAiEnrichedProfile`, `SignatureAiPortfolioAudit`, and `SignatureAiIntroDraft` (all `Codable`, `Sendable`, `Equatable`, explicit `public` access).
2. **Localization (`SignatureHarvesterAiL10n.swift`)**:
   - Implement `public enum SignatureHarvesterAiL10n` with complete `en` and `zh-Hans` dictionaries (100% key parity), `string(_:localeCode:)`, and `format(_:localeCode:_:)`.
3. **Engine (`SignatureHarvesterAiEngine.swift`)**:
   - Implement `auditPortfolio(cards:bodiesByMessageId:localeCode:)` for instant local multilingual/enrichment profiling.
   - Implement `buildEnrichmentPrompt(card:rawSignature:glossary:outputLocale:)` and `parseEnrichmentResponse(_:card:rawSignature:localeCode:)`.
   - Implement `buildIntroPrompt(card:profile:purpose:targetLanguage:formality:glossary:outputLocale:)` and `parseIntroResponse(_:card:profile:targetLanguage:formality:localeCode:)`.
   - Implement deterministic `computeDeltas(card:profile:localeCode:)` and `verifyFactGuard(sourceText:email:proposedPhones:proposedText:)`.
   - Implement 6h SQLite KV cache key/encode/decode helpers (FNV-1a 64-bit hash).
   - Implement `exportBilingualMarkdown(card:profile:localeCode:)` and rich `--demo` fixtures (`demoEnrichedProfile(for:localeCode:)`, `demoIntroDraft(for:profile:purpose:targetLanguage:formality:localeCode:)`).
4. **Inline Drawer (`SignatureHarvesterAiDrawerView.swift`)**:
   - Collapsible drawer showing multilingual script count, enrichable count, seniority pills, top candidate highlight, Refresh button, and **"Open AI Bilingual CRM Studio"** CTA.
5. **Studio Sheet (`SignatureHarvesterAiStudioSheetView.swift`)**:
   - 2-pane `860×620` macOS native sheet (left contact selector with language pill + enriched badge; right 3-tab workspace: **AI Bilingual Parser**, **CRM Delta & Apply**, **Bilingual Intro Composer**).
   - Live AI pipeline: check `store.client.getTranslationCache(key:)` → call `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` with `TranslationGlossaryStore.shared.rpcParams()` → parse JSON + run Fact Guard + store `setTranslationCache(key:contentJson:)`; graceful fallback to deterministic `--demo` / local parser when in `--demo` or AI disabled.
   - Back-translation verification for the generated native-language intro note via `aiTranslateText`, plus 1-click **"Apply AI Enrichment"** write-back callback updating `HarvestedContactCard` in `SignatureHarvesterStore` + `ContactAutocompleteStore` (`onContactsChanged()`), 1-click **"Open in Compose"** (`store.prepareNewCompose()`, `store.composeState.to/subject/body/suggestedTranslateLanguage`, `openWindow(id: "compose")`), and **"Copy Bilingual Card (Markdown)"**.
6. **Host Wiring & Line Budget (`SignatureHarvesterSheetView.swift` + `SignatureHarvesterSheetView+AiEnricher.swift`)**:
   - Extract `kpiStrip`, `kpiTile`, and `feedbackBar` (~45 lines) from `SignatureHarvesterSheetView.swift` into `SignatureHarvesterSheetView+AiEnricher.swift` (making the necessary properties `internal` instead of `private`) so `SignatureHarvesterSheetView.swift` stays well under 775 lines.
   - Wire header AI trigger pill, inline `SignatureHarvesterAiDrawerView`, per-row quick AI inspect button, and `.sheet(isPresented: $showAiStudioSheet)` presenting `SignatureHarvesterAiStudioSheetView`.

## Fast Zero-Compile Mode Constraints
- **严禁编写单元测试文件**，**严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build`、`scripts/check-file-lines.sh`**（编译、行数红线与实景 AI/UI 验收将在每 3 轮的集中验收轮统一执行）。
- 自觉保证每个新增与修改的 `.swift` 文件严格 ≤ 800 行，无任何第三方依赖包，无假按钮/占位 stub，无未定义符号或访问控制错误（遵循 Swift 6 `public` / `package` / `internal` 边界），EN/ZH 词条 1:1 对称。
