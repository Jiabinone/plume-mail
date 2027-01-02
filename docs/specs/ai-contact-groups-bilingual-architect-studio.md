# AI Multilingual Contact Group Architect, Cross-Language Audience Audit & Bilingual Broadcast Studio

## 1. Problem & User Value
Plume Mail's Contacts Directory already supports `@handle` Contact Groups (`ContactsGroupsSectionView`) and individual VIP contact outreach, yet **group-level multilingual distribution** still requires heavy manual effort and carries high communication/privacy risk:
1. **Manual Group Assembly**: Building `@apac-partners`, `@eu-vendors`, or `@board-updates` from dozens of contacts across domains and languages requires hand-picking members one by one.
2. **External-List `To:` / `CC:` Privacy Leaks & Mixed-Language Blind Spots**: Sending an announcement to a multi-company external group with `defaultRole == .to` exposes every customer's email address to competitors; meanwhile, mixed EN/ZH/JA audiences need either a dual-language message or split-language editions.
3. **Cross-Language Group Broadcast Drafting**: Writing a crisp, culturally calibrated bilingual group announcement that respects glossary terms and recipient roles takes repetitive translation and verification.

This feature adds an **AI Multilingual Contact Group Architect & Bilingual Broadcast Studio** directly inside `ContactsGroupsSectionView` (no edits required to `ContactsDirectorySheetView.swift`).

## 2. Core Capabilities

### 2.1 Deterministic Cross-Language Audience & Privacy Hygiene Auditor (`ContactGroupsAiEngine`)
- Audits all configured `ContactGroupRecord` items against `ContactAutocompleteStore` records and recent mailbox messages:
  - **External Multi-Domain `To:/CC:` Privacy Risk**: Flags groups whose members span ≥ 2 distinct external non-freemail/mixed domains while `defaultRole != .bcc`, offering a **1-Click "Switch Group to BCC"** safe-fix.
  - **Mixed-Language Audience Detection**: Infers likely preferred language per member (from contact display name script, domain TLD such as `.jp`/`.cn`/`.de`/`.fr`/`.kr`, and `SenderLanguageProfileStore` overrides when present) and surfaces language distribution badges (e.g., `EN 4 · ZH 3 · JA 1`).
  - **Stale / Unresolved / Duplicate-Domain Hygiene**: Highlights oversized groups (>25 recipients), single-member redundant groups, or members missing display names.
  - **Audience Readiness Score (0–100)** + prioritized actionable findings.

### 2.2 Natural-Language Smart Group Builder (Strictly Grounded in Local Contacts)
- User describes the desired distribution group in Chinese or English (or selects from 4 localized quick-start prompts: APAC Partners, Executive/VIP Circle, External Vendor BCC List, Engineering Leads).
- Streams via `store.client.aiPolishTextStream` (Responses API `/responses`, with collapsible `<thinking>` reasoning disclosure + 6-hour SQLite KV cache `contact_groups_ai_v1:<hash>`) + high-fidelity deterministic fallback in `--demo` / offline mode.
- **Zero-Hallucination Email Grounding Guard**: Every proposed member email is strictly validated against real emails in `contactStore.allContacts()` (plus demo seed contacts when in `--demo`); any non-existent address returned by the model is dropped and counted transparently in the grounding badge.
- Outputs a ready-to-save `ContactGroupAiBlueprint` (`name`, `@handle`, `color`, recommended `ContactGroupDefaultRole` — auto-selecting `.bcc` for multi-company external lists — grounded member list, audience language breakdown, and bilingual rationale).
- **1-Click "Create Group"** saves directly via `groupStore.save(...)`, bumps `groupsRevision`, and shows confirmation feedback.

### 2.3 Bilingual Group Broadcast & Dual-Language Announcement Studio
- Select any existing group (or freshly created group) + choose Broadcast Format (`Dual-Language EN+ZH`, `Primary Target + Back-Translation Check`, `Localized Single Edition`), Target Language (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`), Tone (`Executive`, `Partner Warm`, `Formal Notice`, `Concise Update`), and Topic/Key Points (in sender's native language).
- Streams a polished group announcement (`subject`, `body`, and sender-language `backTranslation`) honoring active `TranslationGlossaryStore` entries and a deterministic **Fact & Handle Fidelity Guard** (verifying dates, numbers, URLs, and group size/role advisories).
- **1-Click "Compose to Group with Draft"**: Pre-populates `store.composeState` (`subject`, `body`) and triggers `onComposeToGroup(group)` so the user immediately opens the compose window with the group recipients (To/CC/BCC) AND the verified bilingual announcement ready to send, plus **Copy Markdown / Plain Text**.

## 3. Architecture & File Hygiene
- **Zero third-party dependencies**; pure Swift 6 + SwiftUI inside `PlumeProductivityKit` and `PlumeProductivityUI`.
- **Strict File-Size Redlines (≤ 800 lines)**:
  - `ContactsGroupsSectionView.swift` is currently 645 lines — keep edits compact (≤ 35 lines: AI button in `bannerHeader`, inline collapsible drawer, `.sheet` modifier, and internal access for extension helpers) so total lines stay ≤ 680.
  - All AI logic, drawer UI, and studio sheet live in clean dedicated files.
- **EN/ZH 100% Localization Parity** in `ContactGroupsAiL10n.swift`.
- **Demo Mode**: Works seamlessly with `--demo` contacts and seeded demo groups without requiring live API credentials.
