# 03: Compose Attachments/BCC/Signature UI, Settings Editor & Visual QA

**What to build:** Wire attachments (Finder file picker, drag-and-drop, clipboard image paste, compact removable pill strip with 25 MB limit feedback), collapsible BCC row, and per-account automatic signatures (Settings editor + smart insert/swap + AI polish signature preservation) into the macOS PlumeApp UI, verified end-to-end and visually gated.

**Blocked by:** 02: Swift Models, Signature Engine, Client Upload/BCC Contract & Localization

**Status:** done

- [x] `AppStore` manages `composeState.bcc`, `composeState.attachments`, upload/remove lifecycle (`attachments.upload` / `attachments.delete`), Undo-Send restoration of `bcc` and `attachments`, automatic initial signature insertion on new/reply/forward, clean signature swapping on From-account change, and AI Polish preserving trailing signatures.
- [x] `ComposeWindowView` provides a quiet collapsible `密送 / Bcc` toggle on the `抄送 / Cc` row, a paperclip attach button with count badge in the bottom action bar, drag-and-drop file attachment onto the window with a subtle drop highlight, and a compact attachment pill strip with remove buttons and clear error feedback when exceeding 25 MB.
- [x] `SettingsView` Accounts editor allows viewing, editing, and saving per-account plain-text signatures cleanly in both light and dark modes.
- [x] Full Rust tests (123/123), Clippy (`-D warnings`), Swift tests (57/57 including EN/ZH parity and zero orphaned keys), `/Applications/Plume Mail.app` build/sign/install, and Zero-Hijack `decision-gate` (`ui-qa`) Visual QA all PASS (`compose_dark` 3.485/4, `compose_light` 3.464/4, `settings_accounts_dark` 3.387/4, `settings_accounts_light` 3.293/4).
