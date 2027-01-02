# Compose Identity & External Audience AI Bilingual Persona/Leak-Guard Studio

## 1. Problem & User Value

`ComposeIdentityBannerView` (mounted inside `ComposeWindowView+Header.swift`) currently detects two deterministic states via `ComposeIdentityMatcher`:
1. `IdentitySwitchRecommendation` — sending from the wrong account domain (e.g., personal Gmail when emailing `@studio.example.com`), and
2. `AudienceDomainBreakdown` — mixed internal + external recipients (`internalDomain` vs `externalDomains`).

In real cross-border email workflows, knowing there is an external domain or mismatched `From` identity is only half the battle. Users still accidentally:
1. **Leak Internal-Only Context to External Domains**: Leaving candid internal remarks, margin/discount discussions, internal ticket codes, or "internal only / 内部讨论" notes in a mixed internal + external thread.
2. **Send in the Wrong Persona or Language Register**: Replying to a Tokyo, Berlin, or overseas partner from an informal personal alias or mixing languages without a clear bilingual routing introduction when looping in external stakeholders.
3. **Lack a Clean Bilingual External Disclosure Header**: Manually writing *"Note: Adding Alex (@acme-partner.com) as an external partner / 提示：外部合作方已加入本邮件"* in both languages slows down urgent replies.

This feature embeds a zero-dependency **AI Identity & External Audience Bilingual Persona/Leak-Guard Studio** directly inside `ComposeIdentityBannerView`.

## 2. Core Capabilities

### 2.1 Pure-Swift Domain Engine (`PlumeComposeKit`)
- **`ComposeIdentityAiModels.swift`**:
  - `ComposeAudienceRiskLevel`: `safe`, `caution`, `highRisk`
  - `ComposeAudienceFindingKind`: `identityAccountMismatch`, `mixedInternalExternalAudience`, `internalJargonLeak`, `sensitivePricingOrMarginMention`, `personaLanguageMismatch`, `bccOrExternalDomainExposure`
  - `ComposeAudienceFinding`: `id`, `severity`, `kind`, `titleZh`, `titleEn`, `detailZh`, `detailEn`, `excerpt: String?`, `suggestedActionTitleZh`, `suggestedActionTitleEn`
  - `ComposeAudienceAuditReport`: `safetyScore` (0–100), `riskLevel`, `detectedDraftLanguage`, `recommendedRecipientLanguage`, `externalDomainCount`, `findings: [ComposeAudienceFinding]`, `executiveSummaryZh`, `executiveSummaryEn`, `isDemoFallback`
  - `ComposeAudienceRewriteResult`: `targetLanguage`, `sanitizedBody`, `backTranslation`, `removedLeakHighlights: [String]`, `bilingualSummaryZh`, `bilingualSummaryEn`, `factGuard: ComposeIdentityAiFactGuardReport`, `reasoningSummary`, `isDemoFallback`
  - `ComposeDisclosureNoticeDraft`: `style` (`conciseRouting`, `formalExternalBoundary`, `confidentialPartner`), `noticeTargetLanguage`, `noticeBilingualText`, `backTranslation`, `isDemoFallback`
  - `ComposeIdentityAiFactGuardReport`: deterministic verifier ensuring explicit recipient domains, amounts/currencies, dates, and URLs in the original draft remain accurate after external-safe rewriting.
- **`ComposeIdentityAiL10n.swift`**:
  - Complete `en` and `zh-Hans` dictionaries with strict 1:1 key parity under `identity_ai.*`.
- **`ComposeIdentityAiEngine.swift`**:
  - Deterministic local risk & leak pre-scanner (`auditLocally(evaluation:subject:body:localeCode:)`): scores Audience Safety (0–100), inspects `evaluation.recommendation` (account mismatch), `evaluation.audience` (mixed internal + external), detects internal-only markers (e.g. `internal only`, `confidential`, `margin`, `cost price`, `内部`, `底价`, `别转发`, `FYI internally`) when external domains are present, infers draft language vs recipient domain/name cues (`zh-Hans`, `en`, `ja`, `de`, `fr`), and outputs structured bilingual findings.
  - Prompt builders (`buildSafeRewritePrompt(...)`, `buildDisclosureNoticePrompt(...)`) targeting strict JSON output via `store.client.aiTranslateText(...)` (Responses API compatible + Glossary locking).
  - Resilient JSON parsers + deterministic Fact Guard verifier (`verifyFactGuard(original:rewritten:externalDomains:)`).
  - FNV-1a 64-bit 6-hour SQLite KV cache codec (`compose_identity_ai_rewrite_v1_<hash>`, `compose_identity_ai_notice_v1_<hash>`).
  - Deterministic `--demo` fallback so opening Compose with `PLUME_DEMO_IDENTITY_MISMATCH=1` or mixed recipients delivers rich bilingual leak findings, safe rewrites, and disclosure blocks offline or in `--demo`.

### 2.2 Native SwiftUI Studio (`PlumeComposeUI` + `PlumeApp/Views/ComposeWindowView+Header.swift`)
- **`ComposeIdentityAiDrawerView.swift`**:
  - Compact collapsible inline Audience Guard card rendered inside `ComposeIdentityBannerView` when toggled, showing Audience Safety Score pill, top leak/mismatch finding in current UI language, 1-click **"Switch Account"** (when mismatched), and **"Open AI Audience Guard"** CTA.
- **`ComposeIdentityAiGuardSheetView.swift`** (`820×580` modal sheet):
  - 3 segmented tabs:
    1. **Identity & Audience Risk Radar**: Visual `From` vs `Internal` vs `External` domain matrix, ZH/EN risk findings with highlighted draft excerpts, and 1-click **"Switch Sending Account"** (`onSwitchAccount`).
    2. **External-Safe Bilingual Rewrite**: Target language picker (`zh-Hans`, `en`, `ja`, `de`, `fr`, `ko`, `es`) + tone selector → invokes `store.client.aiTranslateText(...)` (Responses API + 6h SQLite KV cache + Glossary locking) → shows external-safe rewritten draft, back-translation verification, removed internal-leak highlights, Fact Guard badge, and 1-click **"Replace Draft Body"** (`onReplaceBody`).
    3. **Bilingual External Disclosure & Routing Note**: 3 style chips (`Concise Routing`, `Formal Boundary`, `Confidential Partner`) → generates crisp bilingual external-recipient disclosure/Cc-intro block with 1-click **"Prepend to Draft"** (`onPrependNote`) or Copy.
- **`ComposeIdentityBannerView+AiGuard.swift` & `ComposeIdentityBannerView.swift` & `ComposeWindowView+Header.swift`**:
  - Extend `ComposeIdentityBannerView` with backwards-compatible optional parameters (`store: AppStore? = nil`, `subject: String = ""`, `bodyText: String = ""`, `onPrependNote: ((String) -> Void)? = nil`, `onReplaceBody: ((String) -> Void)? = nil`) and wire them in `ComposeWindowView+Header.swift` (setting `store.composeState.body` and scheduling draft autosave).
  - Add a compact sparkle **"AI Guard"** pill right alongside the mismatch banner actions and alongside `audiencePill`, toggling `ComposeIdentityAiDrawerView` and opening `ComposeIdentityAiGuardSheetView`.
  - Keep both `ComposeIdentityBannerView.swift` (~390 lines) and `ComposeWindowView+Header.swift` (~710 lines) well below the 800-line redline.

## 3. Privacy, Caching & Demo Isolation
- Uses existing `PlumeAPIClient` AI RPCs (`aiTranslateText`, `getTranslationCache`, `setTranslationCache`) and in-memory Compose state (`store.composeState`).
- Works seamlessly in `--demo` mode (and with `PLUME_DEMO_IDENTITY_MISMATCH=1`) with deterministic bilingual fallbacks and zero external side effects.
