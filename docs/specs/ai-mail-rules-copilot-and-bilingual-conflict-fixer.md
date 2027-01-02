# AI Mail Rules Conflict Auto-Fixer, Bilingual Policy Explainer & Adversarial Simulator Studio

## 1. Problem & Opportunity
`RulesAuditorAndSimulatorView` (mounted inside `Settings -> Rules`) already runs deterministic static rule auditing (duplicate rules, `stop_processing` shadowing, conflicting actions, no-op rules) and a manual dry-run email simulator. However, users managing growing multilingual rule sets across work/personal/foreign-vendor mail still struggle with three critical gaps:
1. **Cryptic Rule Conflicts**: Static warnings tell users that Rule A shadows Rule B or conflicts on folder/label mutations, but don't explain *real-world consequences* in plain language or offer safe one-click repairs.
2. **Multilingual Rule Authoring & Verification**: Writing rules for foreign-language newsletters, invoices, or VIP clients requires guessing exact condition keywords, priorities, and stop-processing order — and testing them against realistic multilingual edge-case emails is tedious.
3. **No Plain-Language Bilingual Rulebook**: Users cannot easily review or export what their entire automation pipeline actually does in clear Chinese, English, or another language.

This feature equips `RulesAuditorAndSimulatorView` with an **AI Mail Rules Copilot, Conflict Auto-Fixer & Bilingual Rulebook Studio**, leveraging Plume Mail's Responses API (`/responses`) RPCs (`ai.parse_rule`, `ai.draft_reply` / `ai.translate_text`), SQLite translation cache, and existing `store.saveMailRule(_:)` / `store.deleteMailRule(id:)` mutations.

## 2. Core User Capabilities
1. **AI Conflict Explainer, Auto-Fix Advisor & Bilingual Rulebook Drawer (Inline inside `RulesAuditorAndSimulatorView`)**:
   - Triggered from a compact **AI Copilot** button in the `auditHealthCard` header accessory.
   - Language selector across all 7 `TranslationTargetLanguage` options (`zhHans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), defaulting to UI language.
   - Produces a cached `MailRuleAiAuditAnalysis`:
     - **Plain-Language Bilingual Rulebook Summary**: Concise explanation of how the active rules interact in priority order + per-rule human-readable one-line translations (so rules written in English are explained in Chinese or Japanese, and vice versa).
     - **Conflict Root-Cause Explanations & One-Click Auto-Fix Actions**: For each detected `MailRuleAuditFinding` (or AI-spotted overlap), explains the exact real-world failure scenario and proposes a concrete, inspectable `MailRuleAutoFixProposal`:
       - `disableStopProcessing(ruleId:)` — clears `stopProcessing = false` on an over-broad blocker rule so downstream rules can fire,
       - `reorderPriority(ruleId:, newPriority:)` — moves a specific rule ahead of a broader rule,
       - `disableDuplicateRule(ruleId:)` — safely pauses a redundant duplicate rule instead of destructive deletion,
       - `openRuleEditor(ruleId:)` — jumps straight into `store.openEditRuleEditor(rule)` for manual refinement.
       - Every auto-fix mutates via `await store.saveMailRule(updatedRule)` with immediate live re-audit feedback and an Undo toast/button!
     - **AI Adversarial Multilingual Test-Email Generator**: Generates 3–4 realistic edge-case test emails (e.g., Japanese vendor invoice, VIP English escalation, bilingual newsletter with unsubscribe header) targeting the user's actual rules — each with a one-click **"Load into Simulator"** button that populates `sample` in `RulesAuditorAndSimulatorView` and runs `MailRuleAuditor.simulate(...)` live!
     - **SQLite Persistent Cache**: Keyed by `mail_rules_ai:<targetLang>:<rulesFingerprint>` via `translation.cache_get` / `translation.cache_set`.
2. **Multilingual AI Rule Architect & Dry-Run Verification Sheet (Dedicated Sheet)**:
   - Launchable directly from the AI Copilot Drawer (`AI Rule Architect` / `AI 规则架构师`).
   - Users describe an automation intent in any language (Chinese, English, Japanese, etc.) or pick from curated cross-border starter prompts (e.g., Foreign Invoice Auto-Triage, VIP Bilingual Escalation, Overseas Shipping Tracker Routing, Newsletter Digest Archiver).
   - Calls `store.client.aiParseMailRule(prompt:accountId:targetLanguage:)` (real Responses API `/responses` backend; deterministic smart synthesis in `--demo` mode) to generate a structured `MailRule`.
   - Before saving, the sheet automatically runs **Live Impact Verification** using `MailRuleAuditor.audit(rules: existing + [candidate])` and `MailRuleAuditor.simulate(...)` against sample emails, displays a bilingual plain-language explanation of the proposed rule + any newly introduced conflict warnings, lets the user tweak name/priority/stopProcessing, and offers **Save Rule** (`await store.saveMailRule(candidate)`) or **Open in Full Editor** (`store.openNewRuleEditor(template: candidate)`).

## 3. Architecture & File Hygiene
- **Zero Rust / Zero PlumeAppCore / Zero `SettingsView+Rules.swift` changes**: Everything mounts cleanly inside `PlumeTriageKit` + `PlumeTriageUI` (`RulesAuditorAndSimulatorView.swift` + new sibling files).
- **Module Boundaries**: `PlumeTriageKit` depends only on `PlumeModels`; `PlumeTriageUI` depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`.
- **File-size redline compliance (`<= 800` lines)**: `RulesAuditorAndSimulatorView.swift` is 556 lines; keep edits compact (~40–55 lines net, strictly `<= 625` lines) and place AI orchestration, caching, and auto-fix mutation logic in `RulesAuditorAndSimulatorView+AiCopilot.swift`. Every new file strictly `<= 750` lines.
- **Offline `--demo` & AI-Disabled Behavior**:
  - In `--demo` mode, both the AI Conflict/Rulebook Copilot Drawer (including realistic multilingual adversarial test emails and actionable auto-fix proposals for the active rules) and the AI Rule Architect Sheet work instantaneously offline with authentic EN/ZH bilingual content.
  - Outside `--demo` mode when `!store.settings.ai.enabled`, computes deterministic local rulebook summaries + safe auto-fix proposals for every `MailRuleAuditFinding` + multilingual test presets, and shows an inline CTA button setting `store.selectedSettingsTab = .ai`.

## 4. Localization & Visual Craft
- 100% EN / ZH-Hans parity in `MailRuleAiCopilotL10n.swift`.
- Directly verifiable via `--demo --open-settings rules --lang zh-Hans` and `--demo --open-settings rules --lang en`.
- Follows Atelier card hierarchy (`SettingsSectionCard`, `SettingsActionButtonStyle`, `PlumePalette`, `PlumeTypography`, adaptive Light/Dark contrast, reduced-motion transitions).
