# AI RFC 5228 Sieve Bilingual Architect, Logic Auditor & Cross-Server Migration Studio

## Background & Problem
`SieveStudioSheetView` (`Settings → Rules → Sieve Studio`, `PlumeTriageUI`) compiles local `MailRule` items to RFC 5228 Sieve scripts and parses imported `.sieve` scripts via `SieveRulesParser`. However, power users migrating across international mail servers (Fastmail, Dovecot/Pigeonhole, Proton Mail, Cyrus, Roundcube) face two major friction points:
1. **Opaque RFC 5228 Scripts & Silent Server Pitfalls**: Imported or exported Sieve scripts filled with `require [...]`, nested `allof`/`anyof`, `header :contains`, `fileinto`, `addflag`, and `stop;` statements are hard to review quickly—especially when migrating legacy filters authored in another language or checking for subtle bugs (`stop` shadowing downstream rules, missing `require` extensions, redirect loop risks, or server-unsupported extensions like `imap4flags` vs `vacation`).
2. **Writing Portable Sieve From Natural Language**: Users want to describe complex multilingual routing policies in plain Chinese, English, or Japanese (e.g., routing overseas vendor invoices, VIP domains, or bilingual alerts to specific folders) and immediately obtain a validated RFC 5228 script that can be live-parsed by `SieveRulesParser` into Plume rules OR handed off to an overseas IT/mail admin with a bilingual migration note.

## Goals
1. **AI Sieve Logic Auditor & Bilingual Explainer Drawer (`SieveAiAuditorDrawerView`)**:
   - Collapsible Plume Atelier drawer embedded in `SieveStudioSheetView` (works on whichever tab is active: audits the Export tab's `compileResult.script` OR the Import tab's `importScriptText`), cached in SQLite KV (`sieve_ai_audit:<fnv1a>:<lang>:<server>`) with 24h TTL.
   - Uses Plume's live Responses API (`/responses`) path (`store.client.aiDraftReply` with `aiTranslateText` fallback when mailbox has no anchor message) to produce:
     - **Bilingual Policy Summary & Health Grade (`A`–`F`)**: plain-language explanation of what the entire Sieve script actually does, with optional EN/ZH bilingual toggle.
     - **Rule-by-Rule Bilingual Breakdown Cards**: translates each `if`/`elsif` block into readable Condition → Action cards in the user's language.
     - **Server Compatibility & Pitfall Radar**: flags RFC 5228 hazards (`missing_require`, `stop_shadowing`, `redirect_loop`, `server_capability`, `case_sensitivity`) across selectable target servers (`Generic RFC 5228`, `Fastmail`, `Dovecot / Pigeonhole`, `Proton Mail`, `Cyrus`).
     - **One-Click Safe-Normalized Sieve Rewrite**: when issues are found, offers a cleaned RFC 5228 script that can be loaded directly into the **Import Tab** (`activeTab = .import; importScriptText = rewrittenScript`) for immediate `SieveRulesParser` live preview and one-click rule import!
2. **Natural-Language → RFC 5228 Sieve Architect & Bilingual Migration Handoff Sheet (`SieveAiArchitectSheetView`, `820×600`)**:
   - Dual-pane studio where users describe desired routing logic in plain Chinese/English/any language (with 4 quick-start cross-border preset chips: *Overseas Invoices & Receipts*, *VIP Bilingual Escalation*, *Newsletter & Promo Auto-Filing*, *Security / Alert High-Priority Routing*), choose a target server dialect (`Generic RFC 5228`, `Fastmail`, `Dovecot`, `Proton Mail`, `Cyrus`), and select a **Handoff Note Language** from all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`).
   - Compiles valid RFC 5228 Sieve script + line-by-line bilingual annotations + live `SieveRulesParser.parse(...)` importability preview badge (showing exact/partial/skipped counts before importing!).
   - **Identifier & Mailbox Fact Guard**: deterministically verifies that every email address, `@domain`, quoted folder path, and header keyword mentioned in the user's prompt is faithfully preserved in the generated Sieve script without hallucinated domains or broken quotes.
   - **Bilingual IT/Admin Migration Handoff Tab/Panel**: generates a ready-to-send migration summary email in the selected target language with **Live Back-Translation Verification** and one-click **Load Script into Import Tab**, **Copy Sieve Script**, or **Open Handoff in Compose** (`store.prepareNewCompose()` + `openWindow(id: "compose")`).
3. **Offline `--demo` & AI-Disabled Support**:
   - In `--demo` mode, compiles rich realistic RFC 5228 Sieve scripts, runs deterministic bilingual logic audits, and generates 7-language migration handoff notes with back-translation and zero network calls.
   - Outside `--demo` when cloud AI is disabled, provides a deterministic static Sieve pitfall analyzer (`heuristicAudit`) and deterministic natural-language keyword-to-Sieve generator (`heuristicArchitect`) alongside an inline Settings → AI CTA.

## Architecture & Module Boundaries
- **`PlumeTriageKit` (Pure Swift, `public`, `Sendable`)**:
  - `SieveAiArchitectModels.swift`: `SieveTargetServer` (`genericRfc5228`, `fastmail`, `dovecot`, `protonMail`, `cyrus`), `SieveAiRiskSeverity`, `SieveAiAuditFinding`, `SieveAiRuleExplanation`, `SieveAiAuditReport`, `SieveAiPresetKind`, `SieveAiGeneratedProposal`, `SieveAiFactGuardItem`, `SieveAiFactGuardReport`, `SieveAiHandoffDraft`.
  - `SieveAiArchitectEngine.swift`: FNV-1a 64-bit cache key builders + 24h TTL envelope, bounded script digest builder (capped at 12,000 chars), Responses API strict-JSON prompt builders (audit, NL-to-Sieve compiler, bilingual admin handoff), tolerant JSON & Sieve code-fence extractor, deterministic `verifyIdentifierPreservation(prompt:script:)` Fact Guard (extracting emails, domains, folder paths, and quoted tokens), server capability compatibility matrix (`supportedCapabilities(for:)`), deterministic `heuristicAudit(script:server:localeCode:)` and `heuristicCompile(prompt:server:localeCode:)`, and rich `--demo` fixtures.
  - `SieveAiArchitectL10n.swift`: Complete `en` and `zh-Hans` dictionaries with 100% key parity.
- **`PlumeTriageUI` (SwiftUI, `package` / internal)**:
  - `SieveStudioSheetView.swift` (currently 576 lines — keep ≤ 640 lines): Add `@Environment(\.openWindow) var openWindow`, promote `activeTab` (`enum StudioTab` internal), `importScriptText`, `locale`, `compileResult`, `importPreview`, `sheetStatusMessage`, `sheetErrorMessage` to internal access as needed by `+AiArchitect.swift`, add **AI Audit** & **AI Sieve Architect** trigger buttons in `headerBar`, render collapsible `sieveAiAuditorDrawerSection` above the active workspace, and present `SieveAiArchitectSheetView` via `.sheet`.
  - `SieveStudioSheetView+AiArchitect.swift`: Orchestrates AI script audit (switching cleanly between Export & Import script source), SQLite KV cache lookup/write, Responses API invocation (`aiDraftReply` with `aiTranslateText` fallback), applying normalized/generated Sieve scripts directly into the Import tab (`activeTab = .import; importScriptText = script`), and Compose handoff for bilingual IT/admin migration notes.
  - `SieveAiAuditorDrawerView.swift`: Compact Atelier drawer showing target server selector, health grade badge, bilingual policy summary (with EN/ZH toggle), pitfall cards with severity badges, rule-by-rule bilingual cards, and one-click **Load Cleaned Script into Import Tab**.
  - `SieveAiArchitectSheetView.swift`: Dual-pane 820×600 studio with natural-language prompt editor, 4 preset chips, target server selector, live RFC 5228 output with `SieveRulesParser` fidelity pill, Identifier Fact Guard strip, bilingual Admin Migration Handoff with 7-language selector + live Back-Translation Verification, **Load into Import Tab**, **Copy Script**, and **Open Handoff in Compose**.

## Constraints & Redlines
- Zero third-party Swift dependencies.
- Every `.swift` file **≤ 800 lines**.
- Swift 6 strict concurrency (`Sendable`, `@MainActor`).
- No hardcoded API keys or secrets.
- Full EN & ZH-Hans L10n parity, Light/Dark Atelier tokens, and `PlumeMotion` reduced-motion support.
