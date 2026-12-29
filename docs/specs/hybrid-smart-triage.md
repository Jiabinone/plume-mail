# Spec: Hybrid Smart Triage & Ad Filtering

## Problem Statement

Modern inboxes are crowded with promotional blasts, coupons, cold sales pitches, automated digests, and transactional alerts mixed directly alongside genuine human conversations. Users either miss important messages under promotional noise or waste time manually archiving dozens of ads every day. Pure cloud-AI inbox classifiers are slow, burn tokens on every incoming message, expose sensitive mail bodies to external servers, and create unacceptable false-positive risks if they delete messages automatically.

## Solution

Deliver **Hybrid Smart Triage & Ad Filtering**, a local-first, non-destructive classification and inbox-splitting system that combines zero-cost deterministic Rust rules, remembered per-sender routing rules, and optional on-demand AI semantic re-classification:

1. **Four Clear Mail Categories (`MailCategory`)**:
   - `primary`: Human conversations, direct questions, personal/work mail, and urgent security/OTP notices.
   - `promotions`: Marketing ads, discounts, promotional campaigns, and commercial cold outreach.
   - `newsletters`: Subscribed digests, weekly issues, and bulk mailing lists.
   - `updates`: Automated transactional receipts, invoices, shipping alerts, and CI/system notifications.
2. **Deterministic Precedence Chain (Zero-Token Default)**:
   - **Manual per-message override** > **Remembered per-sender routing preference** (`sender_preferences.default_category`) > **Layer 1 deterministic local Rust classifier** (headers, bulk/list signals, sender patterns, bilingual ZH/EN promotional/newsletter/update heuristics).
   - Existing locally stored messages are backfilled automatically at zero cost during database initialization.
3. **Optional Layer 2 AI Deep Classification (`ai.classify_message`)**:
   - Invoked explicitly on demand (never silently sending every background-synced email to a cloud LLM), returning a structured category plus a concise one-line rationale, with realistic offline Demo mode support.
   - Strictly non-destructive: Plume Mail never deletes ads automatically; it routes them out of the Focused view and lets users rescue a sender or bulk-archive promotions in one click.
4. **Split Inbox & Transparent Controls**:
   - Inside Unified Inbox, a compact 3-tab filter bar lets users switch instantly between **Focused (`聚焦`: primary + updates)**, **All (`全部`)**, and **Promotions & Newsletters (`推广与订阅`: promotions + newsletters)** with live count badge.
   - Message rows show subtle category micro-badges for non-primary mail; the Promotions & Newsletters tab offers a one-click **Archive All Promotions** action (non-destructive Archive).
   - The Reading Pane shows a calm one-line triage banner on promotional/newsletter emails ("Not an ad · Always Focus this sender") plus a toolbar triage menu ("Move to Focused", "Mark as Promotion", "Move to Newsletters", "Move to Updates", "AI Re-classify") that optionally remembers the sender's routing preference.

## User Stories

1. As an everyday email user, I want promotional ads and marketing blasts automatically separated from my Focused inbox, so that I see real conversations and important updates first without manual sorting.
2. As an everyday email user, I want zero emails silently deleted by automatic filtering, so that I never lose an important receipt, flight confirmation, or colleague email to a false positive.
3. As a user reviewing Unified Inbox, I want compact filter pills (`Focused`, `All`, `Promotions & Newsletters`) with a live count on the filtered noise tab, so that I can see at a glance how many promos/newsletters were held aside and inspect them in one click.
4. As a user who receives a misclassified promotional email in Focused, I want to click "Mark as Promotion (Always for this sender)" from the reading pane, so that this email and all future emails from that sender are automatically routed out of Focused at zero AI cost.
5. As a user who spots a genuine or wanted email inside `Promotions & Newsletters`, I want a one-click "Not an Ad · Always Focus" action in the reading pane banner, so that the email returns to Focused immediately and the sender is permanently whitelisted.
6. As a user cleaning up marketing clutter, I want a one-click "Archive All Promotions" button when viewing `Promotions & Newsletters`, so that I can clear promotional noise in bulk without permanently deleting anything.
7. As a user encountering an ambiguous cold outreach email that slipped past simple rules, I want to trigger "AI Re-classify" on demand, so that my configured local or cloud AI evaluates the semantic intent and explains its classification in one concise sentence.
8. As a privacy-conscious user, I want deterministic local rules and remembered sender rules to run 100% offline with zero network calls, and I want AI classification to remain strictly opt-in / on-demand.
9. As a user who has previously synced hundreds of emails, I want existing inbox messages to receive deterministic categories automatically on upgrade without re-downloading my mailbox.
10. As a user managing remembered sender overrides, I want Settings to display any remembered routing category alongside translation/paper overrides so I can inspect or reset any sender in one click.
11. As a user switching rapidly between folders or accounts, I want the Split Inbox category pills to appear only inside Unified Inbox, so that Sent, Drafts, Snoozed, Follow-up, Trash, and individual folders remain clean and uncluttered.
12. As a bilingual user, I want all triage categories, filter pills, banners, actions, and AI explanations to render cleanly in both Simplified Chinese and English with full localization parity.
13. As a user trying Plume Mail in Demo Mode, I want sample promotional, newsletter, transactional, and primary emails pre-populated so that Focused filtering, ad rescue, and Demo AI re-classification work out of the box.

## Implementation Decisions

### Domain Types & Classification Engine
- Introduce a `MailCategory` enum (`primary`, `promotions`, `newsletters`, `updates`) shared across the Rust core/protocol/store/daemon crates and Swift `PlumeModels`.
- Implement a dedicated deterministic classifier module in `plume-core` returning a category and confidence level (`high` / `low`). Reuse and generalize the bilingual promotional, newsletter, automated-sender, and transactional heuristics already proven in `needs_reply`.
- Preserve full backwards compatibility for serialized `MessageSummary`, `SenderPreference`, and `SmartFolderCounts` payloads by defaulting new fields cleanly when absent.

### Database Schema & Backfill
- Extend `messages` with `mail_category TEXT NOT NULL DEFAULT 'primary'` and `category_source TEXT NOT NULL DEFAULT 'rule'` via safe idempotent column migrations during schema initialization (never dropping or resetting user data).
- Extend `sender_preferences` with `default_category TEXT` via idempotent column migration.
- When upserting synced messages: preserve existing `category_source = 'manual'` overrides; otherwise apply `sender_preferences.default_category` if present; otherwise apply the deterministic `plume-core` classifier.
- Run a fast, idempotent startup backfill for legacy rows where `mail_category` is still unset/defaulted without a manual or sender override.

### RPC & AI Contracts
- Extend `messages.list` params with an optional `category_filter` (`"focused"` = `primary` + `updates`; `"noise"` = `promotions` + `newsletters`; or an exact category name; omitted = all messages, preserving 100% existing callers).
- Extend `SmartFolderCounts` with `inbox_promotions: u64` and `inbox_newsletters: u64` (counting non-snoozed, non-draft, non-trash, non-archive inbox messages in those categories so the UI can show accurate live counts on the Split Inbox pills).
- Add `messages.set_category` RPC accepting `{ message_id, category, apply_to_sender: bool }`:
  - Updates the message's `mail_category` and sets `category_source = "manual"`.
  - When `apply_to_sender` is true, persists `sender_preferences.default_category = Some(category)` for the normalized sender address and updates existing non-manual messages from that sender.
  - Emits `DaemonEvent::MessageUpdated` and `counts_updated`.
- Extend `sender_prefs.upsert` and `SenderPreference` to support setting or clearing `default_category` using the existing explicit-null partial merge semantics.
- Add `ai.classify_message` RPC accepting `{ message_id, output_language? }`:
  - Uses `AiClient::classify_message` returning structured `{ category, reason }`, persists `mail_category` with `category_source = "ai"`, emits `MessageUpdated` + `counts_updated`, and returns the updated summary plus concise reason string.
  - In Demo Mode when AI is disabled, provides realistic bilingual semantic classification without external calls.
  - When AI is disabled in non-demo mode, returns a clear actionable error.

### macOS Client UI & Interactions
- `MessageListView` displays a compact segmented filter pill strip (`Focused` / `All` / `Promotions & Newsletters` with count badge) directly under the search bar when `Unified Inbox` is active. Default selection is `Focused` so promotional noise is filtered immediately while the badge makes filtered items one click away.
- Non-primary rows render a subtle micro-badge (`Ad` / `Newsletter` / `Update`, localized) consistent with Plume Atelier typography and contrast tokens.
- Viewing `Promotions & Newsletters` shows a non-destructive `Archive All` pill action when items are present.
- `MessageDetailView` renders:
  - A calm triage banner on `promotions` / `newsletters` emails with a primary rescue button ("Not an Ad · Move to Focused") that sets `category = primary` with `apply_to_sender = true`.
  - A compact triage menu button in the detail action toolbar allowing explicit reassignment (`Primary`, `Promotions`, `Newsletters`, `Updates`, remembering sender preference) and on-demand `AI Re-classify`, surfacing the AI rationale in a transient status toast.
- `SettingsView` includes any saved `default_category` in the existing Remembered Senders list so users can view or reset sender routing overrides alongside translation and paper overrides.

## Testing Decisions

Good tests verify observable behavior at public module seams without coupling to internal helpers:

1. **Core Classifier Seam (`plume-core`)**: Pure unit tests covering ZH/EN promotional blasts, newsletters with unsubscribe/digest signals, transactional receipts/CI alerts, genuine human messages, and OTP/security messages (ensuring security/OTP messages remain `primary` and are never hidden as ads).
2. **Store & Migration Seam (`plume-store`)**: Integration tests against real SQLite databases verifying idempotent migration on legacy tables, precedence (`manual` > `sender_pref` > `rule`), `category_filter` (`focused`, `noise`, exact), `SmartFolderCounts` noise counts, and `apply_to_sender` retroactive update.
3. **AI & Daemon RPC Seam (`plume-ai`, `plume-daemon`)**:
   - Local mock HTTP server tests for `AiClient::classify_message` validating JSON parsing, invalid-category fallback, and prompt structure.
   - `dispatch_rpc` integration tests for `messages.set_category` (single + `apply_to_sender` + `MessageUpdated` event), `messages.list` with `category_filter`, and `ai.classify_message` (enabled mock AI, disabled error, and Demo mode).
4. **Swift Model, Client Contract & Localization Seam (`PlumeAppTests`)**:
   - `MailCategory` decoding/defaulting and localization resolution (EN + ZH, zero orphaned keys, full format-specifier parity).
   - Unix socket round-trip contract test for `messages.set_category` and `ai.classify_message`.
5. **Visual Verification Seam**:
   - Zero-Hijack background screenshots of Unified Inbox (`Focused` and `Promotions & Newsletters` tabs) and Reading Pane triage banner scored with `decision-gate --preset ui-qa` (`PASS`, `>= 3.2/4`).

## Out of Scope

- RFC 8058 background HTTP `POST` unsubscribe execution and dedicated Subscription Hub view (scheduled cleanly as Stage 2 building on this spec's categories and sender preferences).
- Automatic deletion or moving to Trash based on AI or rule classification (strictly forbidden by design).
- Automatic background cloud-LLM calls for every synced email.
- Natural-language rule compiler and vector/RAG semantic search.

## Further Notes

- Decision Gate calibration (`decision-gate`, `exit_code: 0`) selected `triage_and_ad_filter_only` (`0.6272`) and `rules_always_ai_opt_in_or_on_demand` (`0.9556`) as the highest-value, lowest-risk first milestone.
- Security codes / OTP messages MUST classify as `primary` (or remain visible in Focused) so login verification emails are never accidentally buried under Promotions.
