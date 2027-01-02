# Ticket: Menu Bar AI Bilingual Micro-Digest, Inline Translation & Quick Cross-Language Reply (`ai-menubar-bilingual-digest-and-quick-reply-studio-01`)

## Spec Reference
- [docs/specs/ai-menubar-bilingual-digest-and-quick-reply-studio.md](../../specs/ai-menubar-bilingual-digest-and-quick-reply-studio.md)

## Owned Paths (Strict)
- `apple/Sources/PlumeTriageKit/MenuBarAiModels.swift` (NEW)
- `apple/Sources/PlumeTriageKit/MenuBarAiEngine.swift` (NEW)
- `apple/Sources/PlumeTriageKit/MenuBarAiL10n.swift` (NEW)
- `apple/Sources/PlumeTriageUI/Views/MenuBarAiDigestStripView.swift` (NEW)
- `apple/Sources/PlumeTriageUI/Views/MenuBarAiQuickReplyPopoverView.swift` (NEW)
- `apple/Sources/PlumeApp/Views/MenuBarView+AiBilingual.swift` (NEW)
- `apple/Sources/PlumeApp/Views/MenuBarView.swift`
- `apple/Sources/PlumeApp/Views/MenuBarView+Rows.swift`

## Implementation Checklist
1. **Domain Models, Engine & L10n (`PlumeTriageKit`)**:
   - Create `MenuBarAiModels.swift` (`MenuBarAiTargetLanguage`, `MenuBarAiReplyTone`, `MenuBarAiRowTranslation`, `MenuBarAiPriorityUrgency`, `MenuBarAiMicroDigest`, `MenuBarAiQuickReplyDraft`).
   - Create `MenuBarAiEngine.swift` with language detection, `[SEG N]` batch subject translation payload/parser + cache key helper, `ai.complete_text` JSON prompt/parser for unread micro-digest and cross-language quick reply, plus deterministic bilingual `--demo` / offline fallbacks.
   - Create `MenuBarAiL10n.swift` with complete symmetric EN / ZH-Hans keys.
2. **Menu Bar AI UI (`PlumeTriageUI`)**:
   - Create `MenuBarAiDigestStripView.swift` (compact Atelier micro-digest card with urgency badge, bilingual summary, Top Priority Pick jump & quick-reply triggers, refresh & collapse controls).
   - Create `MenuBarAiQuickReplyPopoverView.swift` (inline quick-reply studio with auto-detected sender language pill, tone selector, native-language intent field, generated reply in sender's language, back-translation verification strip, Copy & Open in Compose buttons).
3. **App Wiring (`PlumeApp`)**:
   - Create `MenuBarView+AiBilingual.swift` wiring `translation.cache_get`/`set` + `ai.translate_text` (with active Glossary) for inline row translations, `ai.complete_text` (`scenario: "triage"`) for the micro-digest, `ai.complete_text` (`scenario: "compose"`) + `ai.translate_text` back-translation for Quick Reply, and pre-filled Compose handoff.
   - Update `MenuBarView.swift` (staying strictly ≤ 740 lines) to expose header bilingual translate & AI digest controls, mount `MenuBarAiDigestStripView`, and present `MenuBarAiQuickReplyPopoverView`.
   - Update `MenuBarView+Rows.swift` to show inline translated subject + `SRC→TGT` micro-badge when translation is toggled on, and add a hover sparkle Quick Reply icon button.

## Fast Zero-Compile Dev Mode Constraints
- **Do NOT write unit tests** in this round.
- **Do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA round; write clean, compilable production code with every file strictly ≤ 800 lines, explicit imports (`import PlumeTriageKit`, `import PlumeTriageUI`), symmetric EN/ZH-Hans copy, and rich `--demo` behavior.
- Never write real API keys anywhere in code, docs, or fixtures.
