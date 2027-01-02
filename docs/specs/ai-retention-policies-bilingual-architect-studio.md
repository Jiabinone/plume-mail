# AI Natural-Language Retention Policy Architect, Bilingual Compliance Auditor & Safe-Hardening Studio

## 1. Problem & User Value

`RetentionPoliciesView` (Settings → Rules & Automation → Retention & Auto-Sweep Policies) lets users configure automatic archive/trash policies (`RetentionPolicy`: `scope`, `olderThanDays`, `onlyIfRead`, `excludeStarred`, `excludePinned`, `excludeVip`, `action`). Because retention policies automatically move or delete email, users face three major friction points:

1. Translating everyday housekeeping or compliance intent in Chinese or English (e.g., *"90天后自动归档已读促销邮件，但绝不碰星标、置顶和 VIP 发件人"* or *"Trash OTP codes older than 3 days, keep starred"*) into exact `RetentionScope`, day thresholds, and exclusion flags;
2. Understanding the real blast radius of active policies — especially aggressive `.trash` rules with short windows (`<= 7` days), disabled `onlyIfRead`, or disabled `excludeVip` / `excludeStarred` / `excludePinned`, as well as overlapping policies targeting the same `RetentionScope`;
3. Producing a clean bilingual ZH/EN retention governance summary for personal archiving discipline or enterprise IT/legal compliance review.

This feature embeds a zero-dependency **AI Retention Policy Bilingual Architect & Safe-Hardening Studio** directly inside `RetentionPoliciesView`.

## 2. Core Capabilities

### 2.1 Pure-Swift Domain Engine (`PlumeTriageKit`)
- **`RetentionAiArchitectModels.swift`**:
  - `RetentionAiRiskSeverity` (`safe`, `caution`, `highRisk`)
  - `RetentionAiRiskKind` (`aggressiveTrashShortWindow`, `missingVipProtection`, `missingStarredOrPinnedProtection`, `unreadSweepRisk`, `overlappingScopeConflict`, `redundantDisabledPolicy`)
  - `RetentionAiPatchAction`: concrete 1-click remediation patch (`enableAllProtections`, `switchToArchive`, `widenWindow30Days`, `requireReadOnly`, `disableDuplicate`) with localized title, bilingual rationale, and deterministic `apply(to: RetentionPolicy) -> RetentionPolicy`.
  - `RetentionAiRiskFinding`: `id`, `policyId`, `policyName`, `severity`, `kind`, `titleZh`, `titleEn`, `detailZh`, `detailEn`, `recommendedPatch: RetentionAiPatchAction?`
  - `RetentionAiAuditReport`: overall `score` (0–100), `overallSeverity`, `activePolicyCount`, `destructivePolicyCount`, `protectedPolicyCount`, `findings: [RetentionAiRiskFinding]`, `bilingualExecutiveSummaryZh`, `bilingualExecutiveSummaryEn`, `isDemoFallback`
  - `RetentionAiCompiledDraft`: `policy: RetentionPolicy`, `plainSummaryZh`, `plainSummaryEn`, `blastRadiusNoteZh`, `blastRadiusNoteEn`, `safetyWarnings: [String]`, `factGuard: RetentionAiFactGuardReport`, `reasoningSummary`, `isDemoFallback`
  - `RetentionAiFactGuardReport`: deterministic verification that compiled `olderThanDays` (clamped `1...365`), `action`, `scope` / `senderDomain`, and safety exclusions match any explicit numbers/domains/actions stated in the user's prompt.
  - `RetentionAiIntentPreset`: 4 curated bilingual quick-intent chips (OTP 3-day cleanup, Promotions 30-day archive, Newsletters 90-day read-only archive, Custom sender-domain housekeeping).
- **`RetentionAiArchitectL10n.swift`**:
  - Complete `en` and `zh-Hans` dictionaries with strict 1:1 key parity under `retention_ai.*`.
- **`RetentionAiArchitectEngine.swift`**:
  - Deterministic portfolio risk auditor (`auditLocally(policies:localeCode:)`): detects `.trash` rules with `olderThanDays <= 14`, missing `excludeVip`/`excludeStarred`/`excludePinned`, `onlyIfRead == false` on non-OTP scopes, and overlapping enabled scopes (e.g. two enabled `.promotions` or identical `.senderDomain` rules).
  - Prompt builders (`buildCompilePrompt(intent:existingPolicies:glossary:outputLocale:)`, `buildAuditPrompt(policies:localReport:glossary:outputLocale:)`) targeting strict JSON output via `aiTranslateText`.
  - Resilient JSON parser with automatic clamping (`RetentionPolicy.clampDays`) and domain normalization (`RetentionPolicy.normalizeDomain`).
  - Deterministic Fact Guard verifier (`verifyFactGuard(prompt:draft:)`).
  - FNV-1a 64-bit 6-hour SQLite KV cache codec (`retention_ai_compile_v1_<hash>`, `retention_ai_audit_v1_<hash>`).
  - Bilingual ZH/EN Governance Policy Brief Markdown exporter (`exportBilingualGovernanceBrief(policies:audit:localeCode:)`).
  - High-fidelity deterministic `--demo` compilation & audit fallback so `--open-settings rules` demonstrates realistic policy compilation, risk findings, and 1-click hardening even when offline or in `--demo`.

### 2.2 Native SwiftUI Studio (`PlumeTriageUI`)
- **`RetentionAiAuditorDrawerView.swift`**:
  - Compact collapsible inline drawer inside `RetentionPoliciesView` showing the Governance Health Score pill, destructive/overlap warning badges, top risk finding with 1-click **"Apply Safe Patch"**, and **"Open AI Policy Architect"** CTA.
- **`RetentionAiArchitectSheetView.swift`** (`840×600` modal sheet):
  - 3 segmented tabs:
    1. **NL → Bilingual Policy Compiler**: Multiline ZH/EN natural-language input + 4 quick-intent chips → invokes `store.client.aiTranslateText(...)` (Responses API compatible + SQLite 6h cache + Glossary locking) → renders structured `RetentionPolicy` preview card (scope, days, archive/trash badge, protection toggles), side-by-side ZH/EN plain-language rule explanation, Fact Guard pill, and 1-click **"Save Policy Directly"** (`controller.savePolicy(draft.policy, store: store)`) or **"Refine in Policy Editor"** (`controller.openNewEditor(preset: draft.policy, localeCode: locale)`).
    2. **Bilingual Risk & Overlap Auditor**: Lists all findings across active policies with ZH/EN side-by-side blast-radius explanations and 1-click **"Apply Safe Patch"** buttons that immediately persist hardened policies via `controller.savePolicy(...)` and re-score the portfolio.
    3. **Bilingual Governance Brief Export**: Live preview of the ZH/EN side-by-side Retention Compliance Brief (Markdown) covering all active policies, retention windows, exclusion guarantees, and audit score, with 1-click Copy.
- **`RetentionPoliciesView+AiArchitect.swift` & `RetentionPoliciesView.swift`**:
  - Adds a compact sparkle button next to `"+ New Policy"` toggling `RetentionAiAuditorDrawerView` and opening `RetentionAiArchitectSheetView`.
  - **File-size hygiene**: `RetentionPoliciesView.swift` is currently 782 lines; extract `feedbackStrip` and `emptyState` (~45 lines) into `RetentionPoliciesView+AiArchitect.swift` (adjusting access from `private` to `internal`) so `RetentionPoliciesView.swift` drops to ~750 lines (well below the 800-line redline).

## 3. Privacy, Caching & Demo Isolation
- Uses existing `PlumeAPIClient` AI calls (`aiTranslateText`, `getTranslationCache`, `setTranslationCache`) and `RetentionController` (`savePolicy`, `openNewEditor`, `refresh`).
- In `--demo` mode (or when AI is disabled), all compilation, risk auditing, 1-click safe-hardening, and Markdown export operate cleanly in memory using deterministic bilingual fixtures without mutating real user state.
