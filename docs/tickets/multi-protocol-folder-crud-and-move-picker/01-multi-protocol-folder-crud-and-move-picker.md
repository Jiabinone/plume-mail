# 01: Multi-Account Custom Folder Management & Keyboard Move-to-Folder Picker (`v`)

**What to build:** End-to-end custom folder lifecycle (Create, Rename, Delete) across Rust multi-protocol providers (IMAP MUTF-7, Gmail Labels API, Microsoft Graph MailFolders, JMAP `Mailbox/set`), atomic SQLite store, daemon JSON-RPC (`folders.create`, `folders.rename`, `folders.delete`) with interactive `--demo` support, plus macOS Sidebar folder management and a keyboard-first `v` Move-to-Folder fuzzy picker with inline "+ Create & Move".

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `plume-core` (`MailProvider` trait) defines default-implemented `create_folder`, `rename_folder`, and `delete_folder` methods with strict `#![forbid(unsafe_code)]` and zero panics.
- [ ] `plume-imap`, `plume-gmail`, `plume-graph`, and `plume-jmap` implement remote folder create/rename/delete (including IMAP Modified UTF-7 encoding and non-destructive JMAP destroy), guarding system folders (`INBOX` and `SpecialUse != Custom`).
- [ ] `plume-store` implements atomic `create_folder`, `rename_folder` (updating both `folders` and cached `messages.folder` in one transaction), and `delete_folder` with duplicate/system-folder validation.
- [ ] `plume-protocol` and `plume-daemon` expose `folders.create`, `folders.rename`, and `folders.delete` JSON-RPC endpoints, validate names (rejecting control chars, `..`, empty, `INBOX`), and support full interactive create/rename/delete in `--demo` mode with pre-seeded custom folders.
- [ ] `PlumeModels` adds `FolderManagementModels` (`FolderNameValidator`, `FolderPickerRanker`, and self-contained `FolderManagementL10n` with 100% EN/ZH parity) and `PlumeClient+Folders` adds typed RPC methods.
- [ ] `AppStore`, `SidebarView`, `MainSplitView`, `MessageListView`, and `MoveToFolderSheet` deliver Sidebar New/Rename/Delete folder flows (system folders protected) and the `v` keyboard-first Move-to-Folder picker (fuzzy search, `↑`/`↓`/`↩`/`Esc`, single & multi-select move, inline "+ Create & Move", Reduce Motion compliant).
- [ ] Rust unit/store tests, `cargo clippy --workspace --all-targets -- -D warnings`, Swift unit tests (`FolderManagementTests`), and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
