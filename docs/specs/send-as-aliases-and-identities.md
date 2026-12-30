# Send-As Aliases, Per-Alias Identities & Reply-To Routing

## Problem Statement

Heavy email users frequently receive and send mail across multiple addresses hosted under a single mailbox account — such as `hi@customdomain.com`, `billing@company.com`, Google Workspace aliases, Fastmail/iCloud+ custom domain aliases, or role-based addresses with distinct display names, Reply-To headers, and signatures.

Today, Plume Mail hardcodes each account's primary login email as the only `From` address across the Rust engine, SMTP builder, Settings, and Compose window. Users cannot configure Send-As aliases, cannot choose which identity to send from in Compose, cannot attach a per-alias signature or Reply-To address, and cannot have replies automatically match the alias an incoming email was addressed to.

## Solution

Add end-to-end **Send-As Aliases & Per-Alias Identities** across the Rust daemon (`plume-core`, `plume-protocol`, `plume-store`, `plume-smtp`, `plume-daemon`) and native macOS SwiftUI client:

1. **Persistent Per-Account Send-As Aliases**: Users can add, edit, set default, and delete Send-As aliases per account in **Settings → Accounts**, specifying alias email, display name, optional Reply-To address, and optional per-alias signature.
2. **Compose Identity Picker & Smart Reply Matching**: The Compose window replaces the static account-only `From` selector with an identity picker listing every account's primary identity and configured Send-As aliases. Replying to a message addressed to one of the user's aliases automatically selects that alias and applies its signature.
3. **Safe End-to-End Delivery**: Outbox persistence and SMTP MIME generation honor the selected `From` alias, display name, and `Reply-To` header while continuing to authenticate with the owning account's encrypted Vault credentials (zero credential exposure, strict header-injection validation, `#![forbid(unsafe_code)]`).
4. **Interactive Demo Mode**: `--demo` seeds realistic Send-As aliases under the demo work account so both Settings → Accounts and Compose immediately demonstrate identity switching and smart reply matching.

## User Stories

1. As a custom-domain email user, I want to register Send-As aliases under an existing account so that I can send mail from `hi@mydomain.com` or `billing@mydomain.com` without adding duplicate accounts.
2. As a user managing multiple roles, I want each Send-As alias to have its own display name, optional Reply-To address, and optional signature so that outgoing mail reflects the right identity automatically.
3. As a user configuring my primary sending address, I want to mark one Send-As alias as the default identity for an account so that new drafts from that account pre-select my preferred alias.
4. As a user replying to an email sent to `billing@mydomain.com`, I want Plume Mail to automatically pre-select my matching `billing@mydomain.com` alias in Compose so that I never accidentally reply from the wrong address.
5. As a user writing an email in Compose, I want to switch between my primary account and any configured Send-As alias from the `From` picker and have my signature update cleanly without clobbering the message body I already wrote.
6. As a user sending Markdown rich email with a Send-As alias, I want both plain-text and Markdown HTML sends to preserve my chosen `From` alias, display name, and `Reply-To` header through undo-send and scheduled-send queues.
7. As a security-conscious user, I want invalid email addresses, CRLF header-injection characters, and duplicate aliases per account to be rejected at both the Rust core and Swift UI validation layers.
8. As a user evaluating Plume Mail in `--demo` mode, I want pre-seeded Send-As aliases to appear in Settings → Accounts and Compose immediately so I can test alias management and identity switching without real credentials.
9. As a bilingual user (EN / ZH-Hans), I want all Send-As alias labels, validation messages, empty states, and picker badges to render with 100% EN/ZH localization parity.

## Implementation Decisions

- **Rust Core Domain & Validation (`plume-core`)**:
  - Introduce `SendAsAlias` and `SendAsAliasInput` domain structs under `#![forbid(unsafe_code)]`, with fields `id`, `account_id`, `email`, `display_name`, `reply_to`, `signature`, `is_default`, `created_at_ts`, and `updated_at_ts`.
  - Provide deterministic normalization and validation (`normalize_and_validate_alias_input`): trims whitespace, lowercases email local/domain comparison key, rejects empty/malformed addresses, rejects any `\r`/`\n`/`\0` control characters across `email`, `display_name`, and `reply_to`, and enforces bounded field lengths (display name ≤ 120 chars, signature ≤ 4000 chars).
  - Extend `SendRequest` / `OutboxItem` with optional `from_email`, `from_name`, and `reply_to` fields (`#[serde(default)]` for full backward compatibility with existing callers and queued outbox rows).
- **SQLite Schema v11 & Store Operations (`plume-store`)**:
  - Add idempotent migration to schema v11 creating `send_as_aliases` (with `UNIQUE(account_id, email_lower)` and cascade delete on `accounts(id)`) and adding nullable `from_alias_email`, `from_display_name`, and `reply_to` columns to `outbox`.
  - Implement transactional store methods: `list_send_as_aliases(account_id: Option<AccountId>)`, `upsert_send_as_alias(...)`, `delete_send_as_alias(alias_id)`, and `set_default_send_as_alias(account_id, alias_id)`. Setting a default alias atomically clears `is_default` on sibling aliases for the same account.
- **Protocol, Daemon RPC, Scheduler & SMTP (`plume-protocol`, `plume-daemon`, `plume-smtp`)**:
  - Add JSON-RPC methods `alias.list`, `alias.upsert`, `alias.delete`, and `alias.set_default`, plus optional `from_email`, `from_name`, and `reply_to` parameters on `send.enqueue`.
  - Validate on `send.enqueue` that any supplied `from_email` either matches the account's primary email or belongs to a registered `SendAsAlias` for that account (preventing arbitrary spoofed `From` headers via RPC), and reject control characters in `from_name`/`reply_to`.
  - Update the outbox delivery path in `plume-daemon` (`scheduler.rs`) and `plume-smtp` so MIME `From:` uses `from_email` + `from_name` (falling back to account primary email/display name) and sets RFC 5322 `Reply-To:` when present, while SMTP authentication remains bound to the owning account's Vault credentials.
  - Seed 2 realistic Send-As aliases in `--demo` mode (e.g., `hi@plume.dev` and `billing@plume.dev` under the demo work account) so both Settings → Accounts and Compose demonstrate the workflow out of the box.
- **Native macOS SwiftUI Models, Client & Views (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - Add pure-Swift `SendAsAlias`, `ComposeIdentityOption`, `SendAsAliasValidation`, and `SendAsIdentityMatcher` (matches incoming `To`/`Cc` recipient addresses against configured aliases for smart reply pre-selection, falling back to account default alias, then primary account).
  - Add self-contained `SendAsAliasL10n` with 100% EN/ZH key and format-placeholder parity.
  - Add `PlumeClient+SendAsAlias.swift` wrapping `alias.list`, `alias.upsert`, `alias.delete`, `alias.set_default`, and identity-aware `enqueueSendWithIdentity(...)` (supporting both plain-text and Markdown `html_body` sends).
  - Add `SendAsAliasesSectionView` inside **Settings → Accounts** showing per-account aliases with inline Add/Edit form, validation feedback, Set Default star/badge toggle, and Delete action.
  - Upgrade **ComposeWindowView**'s `From` row to a unified identity picker displaying primary account + aliases, applying smart reply-alias matching on open, swapping per-alias signatures cleanly (preserving user body text), and passing `from_email`/`from_name`/`reply_to` on send.

## Testing Decisions

- Test external behavior at the highest pure seams without mocking internal SQLite or SwiftUI implementation details:
  - **Rust (`plume-core`, `plume-store`, `plume-smtp`, `plume-daemon`)**:
    - Alias validation & CRLF/header-injection rejection.
    - Schema v11 idempotent migration, unique `(account_id, email_lower)` constraint, single-default invariant, and outbox round-trip with `from_alias_email`/`from_display_name`/`reply_to`.
    - SMTP MIME construction verifying custom `From:` display name/address and `Reply-To:` header formatting.
    - Daemon RPC tests for `alias.list`/`alias.upsert`/`alias.delete`/`alias.set_default`, `send.enqueue` alias authorization check, and `--demo` seeded aliases.
  - **Swift (`PlumeModelsTests/SendAsAliasTests.swift`)**:
    - `SendAsAliasValidation` (valid/invalid email, CRLF rejection, duplicate detection).
    - `SendAsIdentityMatcher` (reply-to-alias auto-matching across `To`/`Cc`, case-insensitive matching, default alias fallback, primary account fallback).
    - Signature swap preservation (replacing old signature without losing drafted body text).
    - `SendAsAliasL10n` 100% EN/ZH key & placeholder parity.

## Out of Scope

- Automatic remote synchronization of Gmail "Send mail as" or Fastmail/JMAP identity lists from provider APIs (aliases are managed locally in Plume Mail and sent via standard SMTP/provider headers).
- S/MIME or PGP key binding per alias.

## Further Notes

- All Rust code must remain strictly `#![forbid(unsafe_code)]` with zero non-test `.unwrap()`/`.expect()`/`panic!`.
- Zero third-party Swift dependencies.
- Visual QA must verify both Settings → Accounts (`--open-settings accounts`) and the Compose window in Light & Dark modes across EN & ZH-Hans.
