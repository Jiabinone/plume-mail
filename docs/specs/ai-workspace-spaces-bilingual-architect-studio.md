# AI Bilingual Workspace Space Architect, Cross-Language Policy & Handover Brief Studio

## 1. Problem & User Value
Cross-language professionals using Plume Mail often manage 3–6 accounts spanning different regions, employers, and languages (e.g., Global HQ in English, APAC Clients in Chinese/Japanese, EU Suppliers in German, Personal inbox). While `WorkspaceSpaceStudioSheetView` lets users manually create spaces and assign accounts, two high-leverage workflows are missing:
1. **Natural-Language Space & Cross-Language Policy Compilation**: Users want to describe their work setup in plain Chinese or English (e.g., "把公司邮箱和东京客户账号划入 APAC 出海空间，默认译为简体中文、敬语正式、开启列表摘要自动翻译、夜间静默") and have AI compile a concrete, grounded space blueprint with per-space translation/tone/glossary defaults.
2. **Portfolio Overlap Audit & Bilingual Handover Brief**: Users easily leave newly added accounts unassigned, accidentally mix personal and corporate accounts in one space, or lack a clean EN/ZH onboarding summary explaining each workspace's scope and communication rules.

## 2. Core Capabilities

### 2.1 Per-Space Cross-Language Policy Persistence (`WorkspaceSpaceLanguagePolicyStore`)
- Observable `@MainActor` store keyed by `spaceId: String`, storing `WorkspaceSpaceLanguagePolicy`:
  - `defaultTargetLanguage`: `auto`, `zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`
  - `preferredReplyTone`: `executive`, `formal`, `warm`, `concise`
  - `autoTranslateListPreviews: Bool`
  - `glossaryDomainTag: String` (e.g., `General`, `Legal & SaaS`, `Finance`, `Engineering`, `APAC Client`)
  - `bilingualLabelZh: String` / `bilingualLabelEn: String`
  - `updatedAtTs: Int64`
- Persists to `UserDefaults` in normal mode and enforces **strict in-memory `--demo` isolation** (never reads/writes user defaults in demo sessions, pre-seeded with realistic bilingual policies for demo spaces).

### 2.2 Instant Cross-Space Audit & Blind-Spot Radar (`WorkspaceSpaceAiEngine`)
- Audits `WorkspaceSpaceStore.shared.spaces` against actual `store.accounts`, unread rollups, and `WorkspaceSpaceLanguagePolicyStore.shared`:
  - **Unassigned Account Blind Spots**: Identifies accounts not belonging to any space and suggests the best target space or a new isolated space.
  - **Personal / Corporate Cross-Contamination Risk**: Detects spaces mixing freemail personal domains (`gmail.com`, `icloud.com`, `qq.com`, `outlook.com`) with corporate domains when quiet-focus isolation is disabled.
  - **Empty / Overlapping Spaces & Missing Language Policies**: Flags spaces with 0 accounts, 100% duplicate account sets, or no configured cross-language policy.
- Produces a deterministic **Workspace Hygiene Score (0–100)** + actionable remediation cards with 1-click fixes (`Assign Account`, `Apply Recommended Policy`, `Create Suggested Space`).

### 2.3 Natural-Language AI Space Architect & Bilingual Handover Brief (Responses API Streaming)
- **Natural-Language Blueprint Compiler**:
  - User enters a prompt in ZH or EN (or picks one of 4 localized quick-start templates: APAC Client Desk, Executive Focus, EU Vendor Ops, Personal/Work Split).
  - Streams via `store.client.aiPolishTextStream` (Responses API `/responses` with collapsible `<thinking>` reasoning trace) + 6-hour SQLite KV cache (`workspace_space_ai_v1:<hash>`) + high-fidelity deterministic fallback in `--demo` or offline mode.
  - **Strict Account Grounding Guard**: Every proposed `accountIds` assignment is verified against real `store.accounts.map(\.id)` so AI can never fabricate invalid account IDs; unmapped account hints are surfaced cleanly.
  - **One-Click Apply Blueprint**: Creates the new `WorkspaceSpace` in `WorkspaceSpaceStore.shared` (with icon, accent color, member accounts, `focusQuietHint`, `defaultSignatureHint`) and immediately saves its `WorkspaceSpaceLanguagePolicy` in `WorkspaceSpaceLanguagePolicyStore.shared`, selecting the new space in the studio.
- **Bilingual Workspace Operating Brief**:
  - Generates an EN + ZH side-by-side workspace handbook summarizing every space, its member accounts, unread load, language/tone policy, and focus posture, with back-translation verification and 1-click **Copy Markdown Brief**.

## 3. Architecture & File Hygiene
- **Zero third-party dependencies**; pure Swift 6 + SwiftUI inside `PlumeTriageKit` and `PlumeTriageUI`.
- **Strict File-Size Redlines (≤ 800 lines)**:
  - `WorkspaceSpaceStudioSheetView.swift` is currently **772 lines**. Edits to it MUST stay ultra-minimal (net growth ≤ 15 lines — or extract `runExportPanel`/`runImportPanel` into `WorkspaceSpaceStudioSheetView+AiArchitect.swift` so `WorkspaceSpaceStudioSheetView.swift` stays ≤ 760 lines!).
  - All AI drawer, architect sheet, policy badge strip, and streaming orchestration live in dedicated new files.
- **EN/ZH 100% Localization Parity** in `WorkspaceSpaceAiL10n.swift`.
