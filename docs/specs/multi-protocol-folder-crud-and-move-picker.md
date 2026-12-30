# Multi-Account Custom Folder Management & Keyboard Move-to-Folder Picker

## Problem Statement

Power email users organize multi-account mailboxes into project, client, and archive folders across IMAP, Gmail, Microsoft Graph, and JMAP. Today, Plume Mail only supports listing and syncing remote folders (`folders.list` / `folders.sync`) and moving messages to `INBOX` or `Archive`/`Trash`. Users cannot create, rename, or delete custom folders inside Plume Mail, nor can they rapidly file single or multi-selected messages into an arbitrary folder using a keyboard-first picker (`v`).

## Solution

Deliver a complete end-to-end custom folder lifecycle and keyboard-first Move-to-Folder workflow:
- **Multi-Protocol Remote Folder CRUD**: Extend the `MailProvider` trait and implement remote folder creation, renaming, and deletion across IMAP (RFC 3501 `CREATE` / `RENAME` / `DELETE` with Modified UTF-7 encoding), Gmail (Labels API create/patch/delete), Microsoft Graph (MailFolders API), and JMAP (`Mailbox/set`), while strictly protecting system `SPECIAL-USE` folders (`INBOX`, `Sent`, `Drafts`, `Trash`, `Archive`, `Junk`, `All`) from accidental rename or deletion.
- **Atomic SQLite Store & Daemon RPC**: Persist folder mutations transactionally in `plume-store` (updating cached message folder paths on rename), expose `folders.create`, `folders.rename`, and `folders.delete` JSON-RPC 2.0 endpoints in `plume-daemon`, and support full interactive create/rename/delete in `--demo` mode with pre-seeded custom folders.
- **Native macOS Sidebar Management & `v` Move-to-Folder Picker**: Add New Folder / Rename / Delete controls in the Sidebar with confirmation guards, plus a keyboard-first `MoveToFolderSheet` triggered by `v` (or context menu "Move to Folder…") that supports instant fuzzy search across the target account's folders, `↑`/`↓`/`↩`/`Esc` navigation, single or batch message moves, and inline "+ Create & Move" when the typed folder does not exist yet.

## User Stories

1. As a power user managing work and personal accounts, I want to create a new custom folder under any account directly from the Sidebar so that I do not have to switch to webmail to organize projects.
2. As a power user, I want to rename an existing custom folder and see both the remote mailbox and my local cached messages update seamlessly without losing message history.
3. As a power user, I want to delete an obsolete custom folder with a clear confirmation prompt while system folders (`Inbox`, `Sent`, `Drafts`, `Trash`, `Archive`, `Spam`) are protected from accidental deletion or renaming.
4. As a keyboard-first user triaging my inbox, I want to press `v` on a selected message (or a multi-selected batch of messages) to open a fast fuzzy-search Move-to-Folder picker, type a few characters, and press `↩` to file them immediately.
5. As a user filing an email into a brand-new project, I want the Move-to-Folder picker to offer an inline "+ Create & Move" option when my typed folder name does not match an existing folder so I can create and move in one keystroke.
6. As a user with Unicode/CJK folder names (e.g., `项目/2026`, `财务票据`), I want IMAP Modified UTF-7 encoding and SQLite storage to preserve my folder names accurately without mojibake.
7. As a user evaluating Plume Mail in `--demo` mode, I want custom demo folders and interactive create/rename/delete/move flows to work end-to-end without requiring live server credentials.
8. As a bilingual macOS user, I want all folder management menus, sheets, validation errors, and confirmations to render with 100% EN/ZH localization parity and Light/Dark visual craft.

## Implementation Decisions

- **Rust Core & Protocol Providers (`#![forbid(unsafe_code)]`)**:
  - Extend `MailProvider` with default-implemented `create_folder(&self, name: &str) -> Result<FolderInfo>`, `rename_folder(&self, old_path: &FolderPath, new_name: &str) -> Result<FolderInfo>`, and `delete_folder(&self, path: &FolderPath) -> Result<()>`, defaulting to `CoreError::Unsupported(...)` so any mock/stub provider compiles cleanly.
  - Validate folder names uniformly before network or DB execution: reject empty/whitespace-only names, control characters (`\r`, `\n`, `\0`), leading/trailing slashes, path traversal segments (`..`), excessive length (> 128 chars), and reserved system names (`INBOX` case-insensitively).
  - IMAP: encode folder paths with existing `mutf7` encoder, issue `CREATE`, `RENAME`, and `DELETE`, and enforce timeout/error propagation without `.unwrap()`.
  - Gmail: create/patch/delete user labels via `POST /users/me/labels`, `PATCH /users/me/labels/{id}`, `DELETE /users/me/labels/{id}` (resolving label ID from cached `FolderInfo` or listing labels; never mutating system labels).
  - Microsoft Graph: `POST /me/mailFolders`, `PATCH /me/mailFolders/{id}`, `DELETE /me/mailFolders/{id}` using `displayName`.
  - JMAP: `Mailbox/set` with `create`, `update` (`name`), and `destroy` (`removeEmails: false` so messages are not destroyed unexpectedly).
- **SQLite Store & Daemon RPC**:
  - Add atomic `create_folder`, `rename_folder`, and `delete_folder` operations on `StoreHandle` / `ops`.
  - `rename_folder` executes inside a single SQLite transaction updating `folders.path`, `folders.name`, and any matching `messages.folder` rows so cached messages remain immediately visible under the renamed folder.
  - `delete_folder` verifies the folder is not a `SpecialUse` system folder (`Custom` only) and removes the folder entry cleanly.
  - Expose `folders.create`, `folders.rename`, and `folders.delete` in `plume-protocol` and `plume-daemon` RPC dispatch. Reject rename/delete on any non-`Custom` (`SpecialUse != Custom`) folder with `ERR_INVALID_PARAMS`.
  - In `--demo` mode, seed representative custom folders (e.g., `Projects`, `Receipts`) and execute `folders.create`, `folders.rename`, and `folders.delete` against the local demo SQLite store so full UI interaction works offline.
- **macOS SwiftUI & Models (Zero Third-Party Dependencies)**:
  - Add `FolderManagementModels` in `PlumeModels` with pure `Sendable` folder name validation (`FolderNameValidator`), deterministic fuzzy ranking (`FolderPickerRanker`), and self-contained `FolderManagementL10n` (100% EN/ZH parity).
  - Add `PlumeClient+Folders` extension with `createFolder`, `renameFolder`, and `deleteFolder` RPC wrappers.
  - Wire `AppStore` actions (`createFolder`, `renameFolder`, `deleteFolder`, `openMoveToFolderPicker`) that refresh `folders` and `messages` cleanly after mutations.
  - Upgrade `SidebarView` with an account-level "New Folder…" action and custom-folder context menu ("Rename Folder…", "Delete Folder…") backed by native macOS alerts/sheets, while hiding rename/delete for system `SpecialUse` folders.
  - Add `MoveToFolderSheet` and bind the `v` shortcut in `MainSplitView` (guarded against active text input) and "Move to Folder…" in `MessageListView` context menu. Respect `accessibilityReduceMotion` for sheet/list transitions and keep all tasks cancellable.

## Testing Decisions

- **Rust Unit & Store Tests**:
  - Test `FolderNameValidator` / daemon validation rules (empty, control chars, `..`, `INBOX`, Unicode/CJK, max length).
  - Test `plume-store` transactional `create_folder`, `rename_folder` (verifying messages move to new folder path atomically), duplicate folder rejection, and `delete_folder`.
  - Test daemon RPC `folders.create`, `folders.rename`, `folders.delete` in demo mode, including rejecting rename/delete of `INBOX`/`Sent`/`Trash`.
- **Swift Unit Tests**:
  - Test `FolderNameValidator` parity with Rust rules (ASCII, CJK, invalid characters, reserved names, duplicate detection).
  - Test `FolderPickerRanker` exact/prefix/substring/CJK scoring and current-folder exclusion.
  - Test `FolderManagementL10n` 100% EN/ZH key and format-specifier parity.
- **Visual QA**:
  - Zero-Hijack Peekaboo capture of Sidebar custom folders and `MoveToFolderSheet` across Light/Dark & EN/ZH in `--demo` mode, scored by `decision-gate` (`ui-qa`).

## Out of Scope

- Nested drag-and-drop folder reparenting in the sidebar (flat or delimiter-named creation only in this wave).
- Purging remote messages when deleting a non-empty folder (remote providers that reject deleting non-empty folders surface a clear localized error).

## Further Notes

- All Rust changes must strictly preserve `#![forbid(unsafe_code)]`, zero non-test `.unwrap()`/`.expect()`, and clean `cargo clippy --workspace --all-targets -- -D warnings`.
- Swift UI must use zero third-party packages and keep all new localization keys self-contained in `FolderManagementL10n` to avoid merge conflicts.
