# Spec: Compose Window Translation (V1)

## Goal
Add privacy-first email translation directly inside the macOS Compose window (`ComposeWindowView`) so users can translate draft body (and optionally subject) into a target language before sending, without leaking email headers, recipients, or attachments, and defaulting to 100% on-device offline translation.

## Calibrated Design Decisions (`decision-gate` PASS)
1. **Default engine (`system_offline`)**: Always default to Apple on-device `Translation` framework (zero network upload). Never silently route compose drafts to a cloud AI even if global reading translation prefers AI.
2. **Cloud privacy policy (`explicit_opt_in_with_guard`)**:
   - Users may explicitly select AI translation in the Compose menu.
   - Clearly label whether the configured AI is **Local AI** (`localhost` / `127.0.0.1` / `::1` / `.local`, zero upload) or **Cloud AI** (shows target host/provider).
   - First time a user invokes Cloud AI translation in Compose, show a confirmation alert explaining that only the draft subject and body are sent (no recipients, headers, or attachments), with an option to remember confirmation (`plume.composeCloudTranslateConfirmed`).
   - Add a Privacy Settings hard toggle (`plume.composeTranslateLocalOnly`, default `false`): **"Only allow on-device / local engines for compose translation"**. When enabled, cloud AI is disabled/blocked in Compose.
3. **Minimal upload surface (`strip_headers_and_attachments`)**:
   - Cloud/AI compose translation uses a dedicated RPC method `ai.translate_text` accepting **only** `{ subject, body, target_language }` — structurally excluding `from`, `to`, `cc`, headers, and attachments.
4. **UI placement (`footer_toolbar_menu`)**:
   - Place a compact `翻译 ▾` (`Translate ▾`) menu button in the `ComposeWindowView` footer toolbar (between follow-up checkbox and Schedule/Send), keeping the editor clean and uncluttered.
5. **Non-destructive apply flow (`preview_replace_bilingual_undo`)**:
   - Never overwrite the user's draft body silently.
   - Display a compact translation preview panel above the footer bar with:
     - Engine & privacy badge (`本机离线` / `本地 AI` / `云端 · <host>`) + target language
     - Translated text preview (scrollable, bounded height)
     - Actions: **Replace Body**, **Insert Bilingual (Original + Translated)**, and **Close**
   - After applying replacement or bilingual insertion, show a subtle **Undo / Restore Original** strip so the user can revert to the pre-translation text in one click.
6. **Auto-detect reply target language (`auto_detect_reply_lang`)**:
   - When opening Compose via `prepareReply(detail:replyAll:)`, detect the incoming email's dominant language via `NaturalLanguage.NLLanguageRecognizer` and pre-select that language as the Compose translation target (still manually switchable).
7. **Out of scope for V1**:
   - Partial text-selection translation (`NSTextView` range bridging) is deferred to V2.

## Verification
- Compile & install macOS app: `bash scripts/build-macos-app.sh --install` (per `AGENTS.md` default dev loop).
- Zero-Hijack visual verification of Compose window (`--open-compose`) and Privacy Settings (`--open-settings privacy`) scored with `decision-gate` (`ui-qa`).
- Read-only diff audit against this spec.
