# Ticket 01: Compose Outbound Link AI Bilingual Pre-Send Auditor & Access-Guide Studio

## Objective
Upgrade `ComposeLinkSanitizerBarView` with an end-to-end AI Bilingual Pre-Send Outbound Link Risk Auditor and Recipient Access-Guide Studio (`PlumeComposeKit` + `PlumeComposeUI`) that catches internal/staging/secret-token URL leaks and external recipient access walls (Google Docs/Notion/Figma/Confluence/Jira), and generates a back-translated localized Reference Links & Access Guide insertable into the draft with full undo.

## Scope & Owned Paths
- `docs/specs/ai-compose-outbound-link-bilingual-auditor-studio.md`
- `docs/tickets/ai-compose-outbound-link-bilingual-auditor-studio/01-ai-compose-outbound-link-bilingual-auditor-studio.md`
- `apple/Sources/PlumeComposeKit/ComposeLinkAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeLinkAiEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeLinkAiL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeLinkSanitizerBarView.swift` (edit, keep ≤ 775 lines)
- `apple/Sources/PlumeComposeUI/Views/ComposeLinkSanitizerBarView+AiAuditor.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeLinkAiDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeLinkAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (minimal wiring, keep ≤ 790 lines)

## Implementation Checklist
1. **Models & L10n (`PlumeComposeKit`)**:
   - Create `ComposeLinkAiModels.swift` defining `ComposeLinkAiVerdict`, `ComposeLinkHazardKind`, `ComposeLinkAiItemAssessment`, `ComposeLinkAiGuideTone`, `ComposeLinkAiSource`, and `ComposeLinkAiAuditReport` (all `Sendable`, `Equatable`).
   - Create `ComposeLinkAiL10n.swift` with complete EN and ZH-Hans dictionaries (`compose_link_ai.*`) and helper `string(_:localeCode:)` / `format(_:localeCode:_:)`.
2. **Engine (`PlumeComposeKit/ComposeLinkAiEngine.swift`)**:
   - Implement deterministic URL extraction & classification reusing `OutboundLinkSanitizerEngine.analyze(in:)` plus checks for:
     - internal/staging hosts (`localhost`, `127.0.0.1`, `10.*`, `192.168.*`, `staging.`, `internal.`, `.local`);
     - secret-bearing query params (`token`, `key`, `api_key`, `apikey`, `auth`, `sig`, `signature`, `secret`, `password`, `access_token`);
     - external access-wall platforms (`docs.google.com`, `drive.google.com`, `notion.so`, `figma.com`, `atlassian.net`, `linear.app`, `github.com`) when external recipients are present;
     - URL shorteners (`bit.ly`, `tinyurl.com`, `t.co`, `ow.ly`, `goo.gl`, `rb.gy`).
   - Implement `buildDeterministicReport(...)` generating accurate per-link assessments and a clean localized Reference Links & Access Guide block (Markdown + Plain Text) in `EN/ZH/JA/KO/FR/DE/ES`.
   - Implement `buildAuditPrompt(...)` and `parseAuditResponse(rawText:fallback:)` expecting strict JSON (`verdict`, `summary`, `items`, `guide_markdown`, `guide_plain`) for `ai.complete_text`.
   - Implement `buildGuideInsertionBody(originalBody:cleanLinks:guideBlock:)` cleanly sanitizing tracked URLs and appending the guide without duplicating an existing guide block.
3. **UI Wiring & Studio Views (`PlumeComposeUI` + `ComposeWindowView.swift`)**:
   - In `ComposeWindowView.swift`, pass `store: store`, `draftSubject: store.composeState.subject`, and parsed `recipientAddresses` into `ComposeLinkSanitizerBarView` (keep file ≤ 790 lines).
   - In `ComposeLinkSanitizerBarView.swift`, accept optional `store: AppStore? = nil`, `draftSubject: String = ""`, `recipientAddresses: [String] = []`; add a compact AI Link Audit pill button inside `activeAuditStrip` (plus support displaying the strip when AI-detected hazards like internal/staging or access-wall links exist even if no UTM params are present) and attach `.sheet(isPresented: $showAiLinkStudio)`. Keep `ComposeLinkSanitizerBarView.swift` ≤ 775 lines.
   - In `ComposeLinkSanitizerBarView+AiAuditor.swift`, implement async AI orchestration:
     - Call `store.client.aiCompleteText(system:..., prompt:..., scenario: "analysis", outputLanguage: targetLang.aiLanguageCode, responseFormat: "json", glossary: activeGlossaryParams)` when AI is enabled and not in pure offline fallback;
     - Call `store.client.aiTranslateText(subject: "", body: guideText, targetLanguage: nativeLang.aiLanguageCode, tone: "natural", glossary: activeGlossaryParams)` ONLY for back-translation verification when target language differs from native language;
     - Fall back cleanly to `ComposeLinkAiEngine.buildDeterministicReport(...)` in `--demo` or when AI is disabled/unavailable.
   - Build `ComposeLinkAiDrawerView.swift` (compact collapsible inline summary below `activeAuditStrip` with hazard pills and quick CTA) and `ComposeLinkAiStudioSheetView.swift` (full Atelier modal with Risk Audit list, Bilingual Reference Links & Access Guide editor, Target Language + Tone selectors, Back-Translation card, Copy Guide, and Clean & Insert with Undo).

## Guardrails & Constraints
- **Fast-Dev Zero-Compile Mode**: Do **NOT** write unit tests and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA round.
- Keep every single `.swift` file strictly ≤ 800 lines; no third-party Swift dependencies; no `@_exported import`.
- Never embed any real API key anywhere.
- Never route structured JSON prompts through `ai.translate_text` — always use `store.client.aiCompleteText(...)`.
- Ensure full EN/ZH-Hans localization parity and rich `--demo` showcase behavior.