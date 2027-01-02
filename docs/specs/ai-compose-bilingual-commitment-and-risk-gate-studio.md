# Spec: Compose AI Bilingual Commitment, Over-Promise & Pre-Send Risk Gate Studio

## Problem Statement

When drafting business emails in a non-native language (English, Japanese, German, French, etc.), users frequently make **unintentional binding promises or commercial over-commitments** before clicking Send:
- Writing overly strong warranty/liability phrases (`"we guarantee"`, `"binding"`, `"unconditionally"`, `"will definitely deliver"`) when they meant a tentative estimate or subject-to-approval condition;
- Quoting prices without tax/currency/scope boundaries (`"total $12,000"`, `"free of charge"`, `"all-inclusive"`);
- Promising deadlines without a timezone or approval caveat (`"by Friday 5pm"`, `"within 24 hours"`);
- Introducing numeric or currency discrepancies between the subject line and the email body.

Existing Compose AI tools cover tone diplomacy (`ComposeDiplomaticLadder`), spam deliverability (`ComposeDeliverabilityAi`), persuasion/objection rehearsal (`ComposePersuasionLab`), and question coverage (`ComposeReplyCoverageAi`), but none provides a **pre-send commitment & commercial risk gate with safe-conditioning rewrites and native back-translation verification**.

## Solution

Add a native **Compose AI Bilingual Commitment & Pre-Send Risk Gate Studio** mounted directly inside `ComposeWindowView+Toolbar.swift` (`secondaryActionButtons`), completely orthogonal to `ComposeWindowView+EditorAndActions.swift`:

1. **Zero-Latency Local Commitment Scanner (`ComposeCommitmentGateEngine`)**:
   - Strips quoted reply lines (`> ...`) and signature blocks so only the user's new text is audited.
   - Deterministically flags 5 risk dimensions: `liabilityWarranty`, `pricingScope`, `deadlineTimezone`, `authorityApproval`, and `factMismatch` (e.g., subject vs body numeric/currency conflicts).
   - Computes a live **Commitment Risk Score (`0–100`)** and **Gate Verdict** (`safe`, `caution`, `highRisk`) surfaced immediately as a subtle badge on the Compose toolbar trigger button.
2. **Real AI Bilingual Risk Audit & Safe-Conditioning Rewriter (`ai.complete_text`)**:
   - Calls `store.client.aiCompleteText` (`scenario: "analysis"`, `responseFormat: "json"`, `glossary: TranslationGlossaryStore.shared.rpcGlossaryParams`) to audit the draft in its writing language and return:
     - Structured risk findings (`originalQuote`, `riskCategory`, `severity`, `bilingualRiskExplanation`, `saferReplacement`, `backTranslation` in user's native language);
     - A complete **Safe-Conditioned Draft** (`safeDraftBody`) + **Bilingual Back-Translation Summary**;
     - Optional **Standard Caveat Footer** (e.g., non-binding / subject-to-written-agreement disclaimer localized in the draft's language + native explanation).
3. **Selective Per-Clause Toggle & One-Click Apply to Compose**:
   - Users toggle individual commitment softeners on/off, preview exact `Original -> Safer Wording` diffs alongside native back-translation, optionally append the localized caveat footer, and click **Apply Selected Fixes** or **Apply Full Safe Draft** directly into `store.composeState.body` with `onDraftMutated()`.
4. **Rich `--demo` Preview & Glossary Fidelity**:
   - In `--demo` mode (or when the draft is short/empty), users can inspect a realistic cross-border commercial proposal risk audit (e.g., hard warranty `"guarantee 100% uptime"`, `"free of charge"`, timezone-less `"by Friday"`, and subject/body price mismatch) with working toggles and one-click draft insertion.

## Non-Goals & Guardrails

- Zero third-party Swift dependencies; pure SwiftUI + Foundation (`PlumeComposeKit` / `PlumeComposeUI`).
- Never touch `ComposeWindowView+EditorAndActions.swift` or Rust crates (occupied by concurrent tracks).
- Every `.swift` file stays strictly `<= 800` lines with 100% EN / `zh-Hans` key parity.
