# Spec: Compose AI Streaming Bilingual Co-Writer & Thread-Grounded Continuation Studio

## Problem & Motivation
Cross-language professionals frequently know what they want to say next mid-draft (e.g., politely declining a slot while proposing Friday, asking for a revised PO number, or closing a client update naturally in Japanese/English/German/French), yet stall on idiomatic phrasing and transitions. Existing compose tools translate a finished draft, expand bullet notes from scratch, or proofread post-hoc — none provide a **live streaming, mid-draft bilingual co-writer** grounded in the current draft, replied-to thread context, active SQLite glossary, and personal Writing Voice DNA.

## Goals
1. **Live Streaming Responses API Continuation (`ai.complete_text_stream`)**:
   - Stream continuations live via `PlumeAPIClient.aiCompleteTextStream` + `AiCompleteStreamHub.shared` (with automatic SQLite glossary injection `injectStoredGlossary: true` and `scenario: .compose`), rendering real-time token output, live TTFT/throughput telemetry, collapsible Responses API reasoning trace (`reasoningText`), and instant Stop/Cancel.
2. **Thread-Grounded & Intent-Guided Co-Writing**:
   - Automatically read:
     * Current editable draft body (excluding trailing signature via `ComposeSignatureHelper.splitBodyAndSignature`) and subject
     * Replied-to thread context (`store.selectedDetail`, when replying/forwarding)
     * Recipient-inferred target language (`store.composeState.suggestedTranslateLanguage` or selectable `TranslationTargetLanguage`)
     * Active Writing Voice DNA profile (`WritingVoiceDnaStore.shared` if available) and active SQLite glossary terms
     * Optional short **native-language intent nudge** (e.g. "婉拒周三，建议周五上午 10 点，确认报价含税") + continuation goal chips (*Finish Current Thought*, *Add Next-Step & Timeline*, *Address Thread Open Question*, *Polite Cultural Sign-Off*).
3. **3 Distinct Bilingual Continuation Cards**:
   - Stream and parse 3 distinct, immediately usable continuations:
     1. **Smooth Direct Continuation / 自然承接续写**
     2. **Action & Timeline Bridge / 下一步推进与确认**
     3. **Warm Diplomatic Closing / 地道礼貌收尾**
   - Each card displays:
     * Idiomatic target-language continuation paragraph(s)
     * Instant **native-language back-translation gloss** for confident nuance verification
     * **Glossary & Fact-Preservation badges** (highlights locked terms & numbers preserved from the draft/thread)
     * **1-Click Append to Draft** (smartly inserts before trailing signature block), **Replace Last Paragraph**, **Copy**, and **1-Click Undo** restoring the exact pre-insertion draft snapshot.
4. **Rich `--demo` Experience & EN/ZH Parity**:
   - When AI is disabled in `--demo` mode, run a realistic progressive streaming demo (simulating reasoning trace + live cards tailored to the selected language and intent hint) so users and UI QA can test the full workflow end-to-end.
   - Complete EN and ZH localization in `ComposeBilingualCowriterL10n.swift`.

## Constraints
- Do NOT touch `ComposeWindowView+Polish.swift` or `ComposeWindowView+RegionalLocalizerAi.swift`.
- Mount cleanly via a compact trigger button in `ComposeWindowView+Toolbar.swift` (`secondaryActionButtons`), keeping `ComposeWindowView+Toolbar.swift` well under 800 lines.
- All new files ≤ 800 lines, zero third-party Swift dependencies, explicit module imports only.
