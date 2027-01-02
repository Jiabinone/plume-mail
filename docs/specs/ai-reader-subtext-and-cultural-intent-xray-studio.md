# Reader Cross-Language Subtext, Cultural Pragmatics & Hidden Intent X-Ray Studio

## 1. Background & Problem
When reading foreign-language business emails across cultures—such as Japanese polite soft-declines ("前向きに検討させていただきます"), British/US passive-aggressive escalation ("Per my last email", "With all due respect", "Let's circle back"), German directness that sounds harsh when literally translated into Chinese, or indirect Chinese/Korean hierarchy cues—literal translation accurately converts words while **completely missing the real pragmatic intent, emotional temperature, hidden objection, or unstated deadline**.

Plume Mail already provides literal/multi-register translation (`TranslationCompareStudio`), idiom learning (`BilingualPhrasebook`), and outgoing tone calibration (`ComposeDiplomaticLadder`). What is missing on the **incoming Reader side** is an AI-powered **Cross-Language Subtext & Cultural Intent X-Ray** that reads between the lines, diagnoses cultural pragmatics and hidden asks, warns against cross-cultural misreading traps, and hands the user calibrated cross-language response blueprints ready to send.

## 2. Goals & Non-Goals
### Goals
1. **5-Layer Cross-Language Pragmatic X-Ray Analysis (`SubtextIntentXrayEngine`)**:
   - **Emotional Temperature & Urgency Radar**: Classifies overall tone (`calmConstructive`, `warmCollaborative`, `guardedCautious`, `firmEscalating`, `politeDecline`, `urgentBlunt`), pragmatic urgency score (`0–100`), directness style (`highContextIndirect` vs `lowContextDirect`), and detected cultural/language communication norm (e.g., Japanese Business Keigo, US/UK Corporate, DACH Direct, Chinese Formal).
   - **Literal vs. Real Subtext Decoder ("Between the Lines")**: Extracts 2–6 exact quoted phrases from the email body alongside:
     - `quotedPhrase`: exact verbatim snippet from the email
     - `literalMeaning`: what the words say on the surface (in user's UI/output language)
     - `pragmaticSubtext`: what the sender actually means in their cultural context
     - `signalType`: `softNo | hiddenUrgency | powerBoundary | politeHedge | sincerePraise | riskWarning | directNormal`
   - **Hidden Asks, Unstated Objections & Implicit Deadlines**: Lists concrete actions or decisions the sender expects next even when not stated as a bullet list.
   - **Cross-Cultural Misreading Traps ("Don't Misread This")**: Explicitly flags false alarms (e.g. "German brevity here is standard efficiency, not anger") or dangerous under-reactions (e.g. "This phrasing is a polite rejection, not an open negotiation").
   - **3 Calibrated Cross-Language Response Blueprints**: Generates 3 actionable reply strategies (e.g. `De-escalate & Align`, `Confirm Commitment Politely`, `Clarify Boundary Without Friction`), each containing:
     - `targetLanguageReply`: idiomatic reply in the sender's language (respecting active `TranslationGlossaryStore` terms)
     - `nativeBackTranslation`: faithful back-translation in the user's native language so you verify every nuance before sending
     - `whyItWorks`: 1-line cultural rationale
     - One-click **"Open in Compose"** (pre-filling reply recipients, subject, and body via `store.openReplyCompose` / `store.composeState`) or **"Copy Reply"**.
2. **Real AI Execution + Deterministic Heuristic Fallback + `--demo` Showcase**:
   - Calls `store.client.aiCompleteText(system:user:scenario: "analysis")` requesting strict JSON output (Responses API & Chat Completions compatible), with resilient JSON extraction (stripping markdown fences) and deterministic local pragmatic signal fallback if AI is unconfigured or returns malformed output.
   - Includes rich, domain-authentic `--demo` X-Ray fixtures tailored to English, Japanese, German, and Chinese demo messages so users immediately see the full X-Ray experience in `--demo`.
   - Caches X-Ray results in memory per `(messageId, outputLanguage)` with a manual **"Re-Analyze"** refresh action.
3. **Zero-Clutter Reader Toolbar Integration**:
   - Mount `SubtextIntentXrayButtonView` cleanly in `MessageDetailView+Toolbar.swift` (`detailActionSharing` right next to `BilingualPhrasebookButtonView`, keeping `MessageDetailView+Toolbar.swift` well under 450 lines).
   - Displays a subtle indicator dot when the current message has a cached X-Ray or detected high-context/hedging pragmatic signals.
4. **EN & ZH-Hans Parity**:
   - Complete symmetric localization in `SubtextIntentXrayL10n.swift`.

### Non-Goals
- No Rust/daemon changes required; leverages existing `ai.complete_text` RPC (`scenario: "analysis"`).
- No third-party Swift packages; every file strictly ≤ 800 lines.

## 3. UI & Craft Guidelines
- Atelier native macOS sheet (`minWidth: 780, minHeight: 580`) using `PlumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeGlassCard`, `PlumePressButtonStyle`.
- Top Hero Summary Strip: Tone badge, Cultural Norm pill, Urgency meter bar (`0–100`), Directness spectrum pill, and 1-sentence Executive Subtext Verdict.
- Segmented/stacked clean sections:
  1. **Between the Lines** (`SubtextIntentXraySignalsSectionView`): quote-to-subtext cards with color-coded signal pills.
  2. **Hidden Asks & Misreading Traps**: two-column balanced cards (`Unstated Asks` | `Cultural Misreading Traps`).
  3. **Calibrated Cross-Language Replies**: selectable 3-strategy cards with target-language draft, native back-translation toggle/preview, Copy, and **"Reply in Compose"** button.
