# Smart Mail Rules Engine (Deterministic Conditions/Actions + AI Rule Authoring + Live Preview)

## Problem Statement

Plume Mail currently classifies emails into `Primary`, `Promotions`, and `Newsletters` via deterministic heuristics plus per-sender overrides (`sender_preferences`), and provides a Subscription Hub for bulk unsubscribing. However, power users still cannot define multi-condition automated mail workflows—such as starring invoices from a specific domain, auto-archiving CI notifications with specific subject patterns, marking automated receipts as read, or routing VIP senders to `Primary` with `needs_reply`—nor can they preview how a rule will affect existing inbox messages before enabling it.

## Solution

Build a local-first **Smart Mail Rules Engine** that runs 100% deterministically without requiring AI, while layering an optional **AI Natural-Language Rule Builder** on top:

1. **Deterministic Rule Engine & Persistence (`plume-core`, `plume-store`)**: Structured `MailRule` definitions (account scope, `All`/`Any` match mode, multi-field conditions, non-destructive actions, priority order, `stop_processing`, and hit counters) stored in SQLite (`mail_rules`). Evaluates incoming Inbox messages automatically and supports read-only dry-run previews (`rules.preview`) plus retroactive Inbox execution (`rules.run`).
2. **Daemon RPC, Sync Hook & Optional AI Authoring (`plume-ai`, `plume-daemon`)**: Expose `rules.list`, `rules.upsert`, `rules.delete`, `rules.preview`, `rules.run`, and `ai.parse_rule` (converts a plain Chinese/English sentence into a validated draft `MailRule` + live dry-run preview—never auto-saving without user confirmation). Hook enabled rules into newly arrived Inbox messages during sync and demo incoming simulation, suppressing desktop notifications for auto-archived or auto-read messages.
3. **Native macOS Settings → Rules UI & Detail Quick Entry (`PlumeModels`, `PlumeClient`, `PlumeApp`)**: Add a dedicated `Rules / 规则` tab in Settings with an inline AI rule bar, scannable rule cards (enable toggle, hit badge, Run Now, Edit, Delete), a clean visual Rule Editor sheet with live matched-email preview before saving, and a `"Create Rule for Sender"` quick action in `MessageDetailView` and the Command Palette.

## User Stories

1. As a daily email user, I want to create deterministic local mail rules combining sender, domain, recipient, subject, body, attachment, category, and unsubscribe-header conditions, so that recurring mail is organized automatically without manual triage.
2. As a user managing multiple accounts, I want to scope a rule either to all accounts or to one specific account, so that work rules never accidentally archive personal emails.
3. As a user creating a new rule, I want to see a live dry-run preview showing exactly how many existing Inbox emails match (with sample sender + subject rows) *before* I save, so that I never accidentally archive important mail due to an overly broad condition.
4. As a user with an existing cluttered Inbox, I want to click "Run Now" on a rule to apply its actions retroactively to matching Inbox messages and immediately see how many messages were updated.
5. As a user with an AI provider configured, I want to type a single sentence in Chinese or English (e.g., `"把所有来自 Stripe 且主题含 Invoice 的邮件标星并归类为主要"`) and have Plume convert it into a structured, editable rule draft with live matched-email preview, so that I can build multi-condition rules in seconds without AI ever mutating my mailbox autonomously.
6. As a user without an AI provider configured, I want the entire deterministic rule builder, live preview, automatic sync execution, and retroactive Run Now to work 100% locally with zero degradation.
7. As a user reading an email from a noisy or important sender, I want a one-click `"Create Rule for Sender"` action in the message detail menu that opens the Rule Editor pre-populated with that sender's address/domain and live matches.
8. As a user who auto-archives or auto-marks-read certain incoming emails via a rule, I want Plume Mail to suppress redundant desktop notifications for those messages and prevent default heuristics from overwriting categories assigned by my rules.
9. As a user with multiple overlapping rules, I want rules to execute in deterministic priority order and support a `"Stop processing further rules"` flag, so that VIP rules take precedence over broader cleanup rules.

## Implementation Decisions

- **Pure Rule Domain Model & Evaluator (`plume-core::rules`)**:
  - `MailRule`: `id`, `name`, `enabled`, `account_id: Option<AccountId>`, `match_mode: RuleMatchMode` (`all` | `any`), `conditions: Vec<RuleCondition>`, `actions: Vec<RuleAction>`, `stop_processing: bool`, `priority: i32`, `hit_count: u64`, `last_hit_ts: Option<i64>`, `created_at_ts: i64`, `updated_at_ts: i64`.
  - `RuleCondition`: `{ field: RuleConditionField, op: RuleConditionOp, value: String }`:
    - Fields: `from`, `from_domain`, `to`, `subject`, `body`, `has_attachment`, `category`, `has_unsubscribe`.
    - Ops: `contains`, `not_contains`, `equals`, `ends_with`, `is`.
    - Domain matching (`from_domain` with `equals`): extracts the domain after `@` (lowercased, trimmed) and matches exact domain or subdomain suffix (`.example.com`), preventing false positives like `evilstripe.com` matching `stripe.com`.
  - `RuleAction`: `{ kind: RuleActionKind, value: Option<String> }`:
    - Kinds (strictly non-destructive in v1): `mark_read`, `star`, `archive`, `move_to_folder` (requires non-empty target folder), `set_category` (`primary` | `promotions` | `newsletters`), `mark_needs_reply` (`true` | `false`).
    - Hard deletion is intentionally excluded from v1 automated rules.
  - `validate_rule(&MailRule) -> Result<(), String>`: enforces non-empty name (≤ 120 chars), 1..=10 conditions, 1..=6 actions, valid field/op/value combinations, and non-empty values where required.
  - `evaluate_rule(&MailRule, &RuleEvalInput) -> bool`: pure deterministic evaluation.
- **SQLite Storage & Category Precedence (`plume-store`)**:
  - Add `mail_rules` table (`schema_version = 4`, idempotent `CREATE TABLE IF NOT EXISTS`).
  - Category precedence: rules setting a category write `category_source = 'user_rule'`. Preserve `'manual'`, `'ai'`, and `'user_rule'` against default heuristic overwrites in `upsert_message` and `backfill_mail_categories` (while explicit `'manual'` still outranks `'user_rule'` when users manually reclassify a message).
  - `preview_mail_rule(&MailRule, limit)`: read-only query over Inbox messages (scoped to `account_id` if set, excluding Trash/Drafts/Sent/Archive), returning `{ matched_count, samples: Vec<MessageSummary> }` with zero DB writes.
  - `apply_mail_rule_to_existing(&MailRule, now_ts)`: runs only against Inbox messages, reuses UID-collision-safe archive/move logic (mirroring `archive_sender_messages`), updates `hit_count` and `last_hit_ts`, and returns affected message IDs + account IDs + action delta metadata.
  - `apply_enabled_rules_to_message(message_id, now_ts)`: loads enabled rules ordered by `priority ASC, created_at_ts ASC`, evaluates sequentially respecting `stop_processing`, applies matching actions atomically, updates rule hit counters, and returns a summary (`matched_rule_ids`, `marked_read`, `archived_or_moved`, `starred`, `target_folder`).
- **Daemon RPC, Sync Hook & AI Authoring (`plume-ai`, `plume-daemon`)**:
  - RPC endpoints: `rules.list`, `rules.upsert`, `rules.delete`, `rules.preview`, `rules.run`, and `ai.parse_rule`.
  - `sync_folder` hook: run `apply_enabled_rules_to_message` ONLY on newly synced Inbox messages (`is_inbox && !is_initial_sync`, when message was not already present in SQLite before this upsert — check existence before upsert so re-syncing an existing UID never re-triggers rules!). Also run on `demo.simulate_incoming`. Propagate best-effort remote flag/move actions in real mode, suppress `NewMessage` notification if a rule marked the message read or archived/moved it out of Inbox, and emit `MessageUpdated` + `CountsUpdated`.
  - `ai.parse_rule` (`plume-ai::AiClient::parse_mail_rule`): prompts the configured AI provider for strict JSON matching `{ name, match_mode, conditions, actions, stop_processing, explanation }`, parses/strips markdown fences, validates via `plume_core::validate_rule`, runs `preview_mail_rule` automatically, and returns `{ rule, explanation, preview }` without saving. In `--demo` mode, provide a realistic deterministic bilingual demo parser so AI rule authoring can be previewed and verified offline.
- **macOS UI & Interaction (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - Add `SettingsTab.rules` (`规则` / `Rules`, SF Symbol `slider.horizontal.3`) and `--open-settings rules` launch flag support.
  - `RulesSettingsTab` in `SettingsView.swift`: AI natural-language rule bar at top, rule list card (name, concise condition→action summary, hit badge, enable toggle, Run Now button, Edit, Delete), empty state with 1-click starter templates, and `MailRuleEditorSheet` with live debounced `rules.preview` card before saving.
  - Quick action `"Create Rule for Sender"` in `MessageDetailView` (context/more menu) opens Settings → Rules with a pre-filled editor draft targeting that sender's domain/address.
  - Command Palette (`⌘K`) adds `"Manage Mail Rules / 管理邮件规则"`.

## Testing Decisions

- **Public seams tested (strict TDD, Red→Green)**:
  1. **Rust `plume-core::rules` seam**: Unit tests for validation edge cases, domain exact/subdomain boundary matching (`stripe.com` matches `billing@mail.stripe.com` and rejects `billing@evilstripe.com`), `All` vs `Any` logic, `not_contains`, `has_attachment`, `has_unsubscribe`, and `category`.
  2. **Rust `plume-store` seam**: SQLite CRUD (`upsert`/`list`/`delete`), read-only `preview_mail_rule` guarantee (mutates zero rows), `apply_mail_rule_to_existing` (archive UID collision safety, mark read, star, `set_category` with `user_rule` preservation on subsequent upsert/backfill), and `apply_enabled_rules_to_message` priority order + `stop_processing` semantics.
  3. **Rust `plume-ai` & `plume-daemon` seam**: `AiClient::parse_mail_rule` mock-server tests (valid JSON, fenced JSON, invalid action rejection), `rules.*` and `ai.parse_rule` RPC round-trips, incoming sync / `demo.simulate_incoming` automatic execution + non-retrigger on re-sync + notification suppression when archived/read.
  4. **Swift `PlumeModels` & `PlumeClient` seam**: Codable round-trips for `MailRule`, `RuleCondition`, `RuleAction`, `RulePreviewResult`, `RuleRunResult`, `AiParseRuleResult`, `--open-settings rules` launch option, human-readable rule summary formatting, EN/ZH localization parity + zero orphaned keys, and real `AF_UNIX` socket contract tests for all `rules.*` & `ai.parse_rule` RPCs.
  5. **Visual QA seam**: Zero-Hijack `peekaboo` capture + `decision-gate` (`ui-qa`) scoring on Settings → Rules (dark & light modes) and Rule Editor sheet.

## Out of Scope

- Permanent hard deletion (`Delete Permanently`) or automatic forwarding/auto-reply actions in v1 rules (avoids accidental data loss and mail-loop risks).
- Server-side Sieve script compilation/upload (Plume rules execute locally and mirror standard IMAP/Gmail/Graph/JMAP flag/archive actions).
- Regex matching in v1 (substring, exact, suffix, domain, and boolean/category predicates cover everyday workflows cleanly without ReDoS risk).
