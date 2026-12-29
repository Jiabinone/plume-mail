# 01: Core Mail Rules Engine & SQLite Store Execution

**What to build:** Provide a pure, validated deterministic mail rule evaluator (`plume-core::rules`) and SQLite persistence/execution layer (`plume-store`) supporting CRUD, read-only dry-run previews, retroactive Inbox execution, priority-ordered single-message evaluation with `stop_processing`, and `user_rule` category protection.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core::rules` defines `MailRule`, `RuleMatchMode`, `RuleCondition` (`from`, `from_domain`, `to`, `subject`, `body`, `has_attachment`, `category`, `has_unsubscribe` × `contains`, `not_contains`, `equals`, `ends_with`, `is`), `RuleAction` (`mark_read`, `star`, `archive`, `move_to_folder`, `set_category`, `mark_needs_reply`), `validate_rule`, and pure `evaluate_rule` with safe domain boundary matching (`stripe.com` matches `mail.stripe.com`, rejects `evilstripe.com`).
- [x] `plume-store` adds idempotent `mail_rules` schema migration (`schema_version = 4`) and CRUD methods (`list_mail_rules`, `get_mail_rule`, `upsert_mail_rule`, `delete_mail_rule`).
- [x] `preview_mail_rule` evaluates a draft or saved rule strictly read-only against Inbox messages (scoped by `account_id` when set) and returns `{ matched_count, samples }` without modifying any message or rule hit counter.
- [x] `apply_mail_rule_to_existing` and `apply_enabled_rules_to_message` execute actions deterministically (reusing UID-collision-safe archive/move logic), respect `priority ASC` and `stop_processing`, update `hit_count`/`last_hit_ts`, and protect `category_source = 'user_rule'` from default heuristic overwrites while keeping `'manual'` highest precedence.
- [x] Rust unit & store tests (Red→Green) and `cargo clippy --workspace --all-targets -- -D warnings` pass cleanly.
