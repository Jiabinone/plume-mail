use crate::{AccountId, FolderPath, MailCategory, MessageId, MessageSummary, MessageUid};
use serde::{Deserialize, Serialize};

/// Logical combinator determining whether all or any conditions in a [`MailRule`] must match.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleMatchMode {
    /// Every condition in the rule must evaluate to `true`.
    #[default]
    All,
    /// At least one condition in the rule must evaluate to `true`.
    Any,
}

/// Message attribute inspected by a [`RuleCondition`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleConditionField {
    /// Sender display name or email address.
    From,
    /// Sender email domain extracted after `@` (boundary-safe exact/subdomain matching).
    FromDomain,
    /// Recipient email addresses (`To` header).
    To,
    /// Message subject line.
    Subject,
    /// Message plain-text body (falling back to snippet).
    Body,
    /// Whether the message has one or more attachments (`"true"` / `"false"`).
    HasAttachment,
    /// Current message [`MailCategory`] (`primary`, `promotions`, `newsletters`, `updates`).
    Category,
    /// Whether the message advertises a `List-Unsubscribe` header (`"true"` / `"false"`).
    HasUnsubscribe,
}

/// Comparison operator applied by a [`RuleCondition`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleConditionOp {
    /// Case-insensitive substring match.
    Contains,
    /// Case-insensitive negated substring match.
    NotContains,
    /// Case-insensitive exact match (or boundary-safe exact/subdomain match for [`RuleConditionField::FromDomain`]).
    Equals,
    /// Case-insensitive suffix match (boundary-safe for [`RuleConditionField::FromDomain`]).
    EndsWith,
    /// Case-insensitive exact predicate match (primarily for boolean and enum fields).
    Is,
}

/// Single deterministic predicate evaluated against an incoming or existing message.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleCondition {
    /// Message attribute to inspect.
    pub field: RuleConditionField,
    /// Comparison operator.
    pub op: RuleConditionOp,
    /// Comparison target value.
    pub value: String,
}

/// Non-destructive action executed when a [`MailRule`] matches a message.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleActionKind {
    /// Mark the message as read.
    MarkRead,
    /// Add a star / flag to the message.
    Star,
    /// Move the message out of Inbox into the account's Archive / All Mail folder.
    Archive,
    /// Move the message into a specific destination folder (`value` = folder path).
    MoveToFolder,
    /// Assign a [`MailCategory`] with `category_source = 'user_rule'` (`value` = category name).
    SetCategory,
    /// Explicitly set or clear the `needs_reply` flag (`value` = `"true"` or `"false"`).
    MarkNeedsReply,
}

/// Configured action entry within a [`MailRule`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleAction {
    /// Kind of action to perform.
    pub kind: RuleActionKind,
    /// Optional parameter required by `move_to_folder`, `set_category`, and `mark_needs_reply`.
    #[serde(default)]
    pub value: Option<String>,
}

/// Deterministic user-defined mail automation rule stored in SQLite.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MailRule {
    /// Stable unique identifier for the rule.
    pub id: String,
    /// User-visible display name (non-empty, up to 120 characters).
    pub name: String,
    /// Whether the rule runs automatically on newly arrived Inbox messages.
    pub enabled: bool,
    /// Optional account scope; `None` applies across all accounts.
    #[serde(default)]
    pub account_id: Option<AccountId>,
    /// Whether all or any conditions must match.
    pub match_mode: RuleMatchMode,
    /// Non-empty list of conditions (1..=10).
    pub conditions: Vec<RuleCondition>,
    /// Non-empty list of actions (1..=6).
    pub actions: Vec<RuleAction>,
    /// When `true`, lower-priority rules are skipped after this rule matches.
    #[serde(default)]
    pub stop_processing: bool,
    /// Execution order (lower values run first).
    #[serde(default)]
    pub priority: i32,
    /// Cumulative number of messages matched by this rule.
    #[serde(default)]
    pub hit_count: u64,
    /// Unix timestamp (seconds) of the most recent match, if any.
    #[serde(default)]
    pub last_hit_ts: Option<i64>,
    /// Unix timestamp (seconds) when the rule was created.
    #[serde(default)]
    pub created_at_ts: i64,
    /// Unix timestamp (seconds) when the rule was last updated.
    #[serde(default)]
    pub updated_at_ts: i64,
}

/// Borrowed message snapshot evaluated by [`evaluate_rule`].
#[derive(Debug, Clone)]
pub struct RuleEvalInput<'a> {
    /// Account identifier owning this message.
    pub account_id: &'a str,
    /// Sender email address.
    pub from_addr: &'a str,
    /// Optional sender display name.
    pub from_name: Option<&'a str>,
    /// Recipient email addresses.
    pub to_addrs: &'a [String],
    /// Message subject line.
    pub subject: &'a str,
    /// Short preview snippet.
    pub snippet: &'a str,
    /// Cached plain-text body (may be empty if uncached).
    pub text_body: &'a str,
    /// Whether the message has attachments.
    pub has_attachments: bool,
    /// Current mail category of the message.
    pub category: MailCategory,
    /// Whether the message has a `List-Unsubscribe` URL or mailto header.
    pub has_unsubscribe: bool,
}

/// Read-only dry-run preview of how a [`MailRule`] matches existing Inbox messages.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RulePreviewResult {
    /// Total number of matching Inbox messages.
    pub matched_count: usize,
    /// Up to the requested limit of matching message summaries ordered newest-first.
    pub samples: Vec<MessageSummary>,
}

/// Aggregate state delta produced when applying rule actions to a single message.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleAppliedDelta {
    /// Whether any matched rule marked the message as read.
    #[serde(default)]
    pub marked_read: bool,
    /// Whether any matched rule starred the message.
    #[serde(default)]
    pub starred: bool,
    /// Whether any matched rule archived or moved the message to another folder.
    #[serde(default)]
    pub archived_or_moved: bool,
    /// Destination folder if archived or moved.
    #[serde(default)]
    pub target_folder: Option<FolderPath>,
    /// Final category if updated by a rule.
    #[serde(default)]
    pub category_changed: Option<MailCategory>,
    /// Final `needs_reply` value if updated by a rule.
    #[serde(default)]
    pub needs_reply_changed: Option<bool>,
}

/// Per-message outcome and remote-sync metadata emitted by retroactive rule execution.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleAffectedMessage {
    /// Local message ID affected by the rule.
    pub message_id: MessageId,
    /// Account owning the affected message.
    pub account_id: AccountId,
    /// Folder path before the rule ran.
    pub original_folder: FolderPath,
    /// Original folder UID for remote provider propagation.
    pub uid: MessageUid,
    /// Whether the message was marked read.
    pub marked_read: bool,
    /// Whether the message was starred.
    pub starred: bool,
    /// Destination folder if the message was archived or moved.
    #[serde(default)]
    pub moved_to_folder: Option<FolderPath>,
    /// Category assigned by the rule, if any.
    #[serde(default)]
    pub category_changed: Option<MailCategory>,
}

/// Result returned after retroactively running a single rule across existing Inbox messages.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleRunResult {
    /// Total number of Inbox messages matched by the rule.
    pub matched_count: usize,
    /// IDs of affected messages.
    pub affected_message_ids: Vec<MessageId>,
    /// Distinct account IDs touched by the run.
    pub affected_account_ids: Vec<AccountId>,
    /// Detailed per-message action hints for remote provider propagation.
    #[serde(default)]
    pub affected_messages: Vec<RuleAffectedMessage>,
}

/// Result returned after evaluating all enabled rules against a single incoming message.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleApplyMessageResult {
    /// IDs of all rules that matched, in execution order.
    pub matched_rule_ids: Vec<String>,
    /// Whether any matched rule marked the message as read.
    pub marked_read: bool,
    /// Whether any matched rule starred the message.
    pub starred: bool,
    /// Whether any matched rule archived or moved the message out of its original folder.
    pub archived_or_moved: bool,
    /// Final destination folder if archived or moved.
    #[serde(default)]
    pub target_folder: Option<FolderPath>,
    /// Final category if modified by a rule.
    #[serde(default)]
    pub category_changed: Option<MailCategory>,
    /// Final `needs_reply` value if explicitly set by a rule.
    #[serde(default)]
    pub needs_reply_changed: Option<bool>,
}

impl RuleApplyMessageResult {
    /// Returns the aggregated [`RuleAppliedDelta`] for this message evaluation.
    pub fn applied_delta(&self) -> RuleAppliedDelta {
        RuleAppliedDelta {
            marked_read: self.marked_read,
            starred: self.starred,
            archived_or_moved: self.archived_or_moved,
            target_folder: self.target_folder.clone(),
            category_changed: self.category_changed,
            needs_reply_changed: self.needs_reply_changed,
        }
    }
}

fn parse_bool_value(raw: &str) -> Option<bool> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "true" => Some(true),
        "false" => Some(false),
        _ => None,
    }
}

fn normalize_domain_target(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.chars().any(char::is_whitespace) {
        return None;
    }
    let stripped = trimmed.trim_start_matches(['@', '.']).trim_end_matches('.');
    if stripped.is_empty() || stripped.contains('@') || stripped.chars().any(char::is_control) {
        return None;
    }
    Some(stripped.to_ascii_lowercase())
}

fn validate_folder_path(raw: &str) -> std::result::Result<(), String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("move_to_folder action requires a non-empty folder path".to_owned());
    }
    if trimmed.chars().count() > 255 {
        return Err("move_to_folder path must be at most 255 characters".to_owned());
    }
    if trimmed.chars().any(|c| c == '\0' || c.is_control()) {
        return Err("move_to_folder path must not contain control characters".to_owned());
    }
    if trimmed.contains('\\')
        || trimmed
            .split('/')
            .any(|segment| segment == "..")
    {
        return Err("move_to_folder path must not contain path traversal segments".to_owned());
    }
    Ok(())
}

/// Canonicalizes a [`MailRule`] in-place so loose AI or client inputs align with strict UI pickers
/// and deterministic evaluation before validation or persistence.
///
/// Specifically:
/// - Trims `rule.name`.
/// - For `has_attachment` / `has_unsubscribe`: maps `Equals` to `Is` and lowercases valid booleans.
/// - For `category`: maps `Equals` to `Is` and canonicalizes loose aliases via [`MailCategory::parse_loose`].
/// - For `from_domain`: maps `Is` to `Equals` and strips leading `@`/`.` and trailing `.`, lowercasing valid domains.
/// - For `from` / `to` / `subject` / `body`: maps `Is` to `Equals` and trims values.
/// - For `mark_read` / `star` / `archive`: clears `value` to `None`.
/// - For `set_category`, `mark_needs_reply`, and `move_to_folder`: trims and canonicalizes valid values.
pub fn normalize_rule(rule: &mut MailRule) {
    rule.name = rule.name.trim().to_owned();

    for cond in &mut rule.conditions {
        match cond.field {
            RuleConditionField::HasAttachment | RuleConditionField::HasUnsubscribe => {
                if cond.op == RuleConditionOp::Equals {
                    cond.op = RuleConditionOp::Is;
                }
                if let Some(flag) = parse_bool_value(&cond.value) {
                    cond.value = if flag { "true" } else { "false" }.to_owned();
                } else {
                    cond.value = cond.value.trim().to_owned();
                }
            }
            RuleConditionField::Category => {
                if cond.op == RuleConditionOp::Equals {
                    cond.op = RuleConditionOp::Is;
                }
                if let Some(cat) = MailCategory::parse_loose(&cond.value) {
                    cond.value = cat.as_str().to_owned();
                } else {
                    cond.value = cond.value.trim().to_owned();
                }
            }
            RuleConditionField::FromDomain => {
                if cond.op == RuleConditionOp::Is {
                    cond.op = RuleConditionOp::Equals;
                }
                if let Some(norm) = normalize_domain_target(&cond.value) {
                    cond.value = norm;
                } else {
                    cond.value = cond.value.trim().to_owned();
                }
            }
            RuleConditionField::From
            | RuleConditionField::To
            | RuleConditionField::Subject
            | RuleConditionField::Body => {
                if cond.op == RuleConditionOp::Is {
                    cond.op = RuleConditionOp::Equals;
                }
                cond.value = cond.value.trim().to_owned();
            }
        }
    }

    for action in &mut rule.actions {
        match action.kind {
            RuleActionKind::MarkRead | RuleActionKind::Star | RuleActionKind::Archive => {
                action.value = None;
            }
            RuleActionKind::SetCategory => {
                if let Some(cat) = action.value.as_deref().and_then(MailCategory::parse_loose) {
                    action.value = Some(cat.as_str().to_owned());
                } else if let Some(raw) = &action.value {
                    action.value = Some(raw.trim().to_owned());
                }
            }
            RuleActionKind::MarkNeedsReply => {
                if let Some(flag) = action.value.as_deref().and_then(parse_bool_value) {
                    action.value = Some(if flag { "true" } else { "false" }.to_owned());
                } else if let Some(raw) = &action.value {
                    action.value = Some(raw.trim().to_owned());
                }
            }
            RuleActionKind::MoveToFolder => {
                action.value = action
                    .value
                    .as_deref()
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned);
            }
        }
    }
}

/// Validates a [`MailRule`] definition before persisting or previewing it.
pub fn validate_rule(rule: &MailRule) -> std::result::Result<(), String> {
    let name = rule.name.trim();
    if name.is_empty() {
        return Err("rule name must not be empty".to_owned());
    }
    if name.chars().count() > 120 {
        return Err("rule name must be at most 120 characters".to_owned());
    }

    if rule.conditions.is_empty() || rule.conditions.len() > 10 {
        return Err("rule must contain between 1 and 10 conditions".to_owned());
    }
    if rule.actions.is_empty() || rule.actions.len() > 6 {
        return Err("rule must contain between 1 and 6 actions".to_owned());
    }

    for (idx, cond) in rule.conditions.iter().enumerate() {
        match cond.field {
            RuleConditionField::HasAttachment | RuleConditionField::HasUnsubscribe => {
                if !matches!(cond.op, RuleConditionOp::Is | RuleConditionOp::Equals) {
                    return Err(format!(
                        "condition #{}: boolean field requires 'is' or 'equals' operator",
                        idx + 1
                    ));
                }
                if parse_bool_value(&cond.value).is_none() {
                    return Err(format!(
                        "condition #{}: boolean field value must be 'true' or 'false'",
                        idx + 1
                    ));
                }
            }
            RuleConditionField::Category => {
                if !matches!(cond.op, RuleConditionOp::Is | RuleConditionOp::Equals) {
                    return Err(format!(
                        "condition #{}: category field requires 'is' or 'equals' operator",
                        idx + 1
                    ));
                }
                if MailCategory::parse_loose(&cond.value).is_none() {
                    return Err(format!(
                        "condition #{}: invalid mail category '{}'",
                        idx + 1,
                        cond.value.trim()
                    ));
                }
            }
            RuleConditionField::FromDomain => {
                if normalize_domain_target(&cond.value).is_none() {
                    return Err(format!(
                        "condition #{}: from_domain requires a valid non-empty domain",
                        idx + 1
                    ));
                }
            }
            RuleConditionField::From
            | RuleConditionField::To
            | RuleConditionField::Subject
            | RuleConditionField::Body => {
                if cond.value.trim().is_empty() {
                    return Err(format!(
                        "condition #{}: condition value must not be empty",
                        idx + 1
                    ));
                }
            }
        }
    }

    for (idx, action) in rule.actions.iter().enumerate() {
        match action.kind {
            RuleActionKind::MarkRead | RuleActionKind::Star | RuleActionKind::Archive => {}
            RuleActionKind::MoveToFolder => {
                let raw = action.value.as_deref().unwrap_or("");
                validate_folder_path(raw)
                    .map_err(|e| format!("action #{}: {e}", idx + 1))?;
            }
            RuleActionKind::SetCategory => {
                let raw = action.value.as_deref().unwrap_or("");
                if MailCategory::parse_loose(raw).is_none() {
                    return Err(format!(
                        "action #{}: set_category requires a valid mail category",
                        idx + 1
                    ));
                }
            }
            RuleActionKind::MarkNeedsReply => {
                let raw = action.value.as_deref().unwrap_or("");
                if parse_bool_value(raw).is_none() {
                    return Err(format!(
                        "action #{}: mark_needs_reply requires 'true' or 'false'",
                        idx + 1
                    ));
                }
            }
        }
    }

    Ok(())
}

fn extract_sender_domain(from_addr: &str) -> Option<String> {
    let trimmed = from_addr.trim();
    let (_, domain) = trimmed.rsplit_once('@')?;
    let cleaned = domain.trim().trim_end_matches('.').to_ascii_lowercase();
    if cleaned.is_empty() {
        None
    } else {
        Some(cleaned)
    }
}

fn match_text_slice(haystacks: &[&str], op: RuleConditionOp, raw_value: &str) -> bool {
    let needle = raw_value.trim().to_lowercase();
    if needle.is_empty() {
        return false;
    }
    match op {
        RuleConditionOp::Contains => haystacks
            .iter()
            .any(|h| h.to_lowercase().contains(&needle)),
        RuleConditionOp::NotContains => haystacks
            .iter()
            .all(|h| !h.to_lowercase().contains(&needle)),
        RuleConditionOp::Equals | RuleConditionOp::Is => haystacks
            .iter()
            .any(|h| !h.trim().is_empty() && h.trim().to_lowercase() == needle),
        RuleConditionOp::EndsWith => haystacks
            .iter()
            .any(|h| h.trim().to_lowercase().ends_with(&needle)),
    }
}

fn domain_matches_boundary(sender_domain: &str, target_domain: &str) -> bool {
    sender_domain == target_domain
        || sender_domain
            .strip_suffix(target_domain)
            .is_some_and(|prefix| prefix.ends_with('.'))
}

fn evaluate_condition(cond: &RuleCondition, input: &RuleEvalInput<'_>) -> bool {
    match cond.field {
        RuleConditionField::From => {
            let mut haystacks = vec![input.from_addr];
            if let Some(name) = input.from_name
                && !name.trim().is_empty()
            {
                haystacks.push(name);
            }
            match_text_slice(&haystacks, cond.op, &cond.value)
        }
        RuleConditionField::FromDomain => {
            let Some(target) = normalize_domain_target(&cond.value) else {
                return false;
            };
            let Some(sender_domain) = extract_sender_domain(input.from_addr) else {
                return matches!(cond.op, RuleConditionOp::NotContains);
            };
            match cond.op {
                RuleConditionOp::Equals | RuleConditionOp::Is | RuleConditionOp::EndsWith => {
                    domain_matches_boundary(&sender_domain, &target)
                }
                RuleConditionOp::Contains => sender_domain.contains(&target),
                RuleConditionOp::NotContains => !sender_domain.contains(&target),
            }
        }
        RuleConditionField::To => {
            let haystacks: Vec<&str> = input.to_addrs.iter().map(String::as_str).collect();
            match_text_slice(&haystacks, cond.op, &cond.value)
        }
        RuleConditionField::Subject => match_text_slice(&[input.subject], cond.op, &cond.value),
        RuleConditionField::Body => {
            let haystacks = if input.text_body.trim().is_empty() {
                vec![input.snippet]
            } else {
                vec![input.text_body, input.snippet]
            };
            match_text_slice(&haystacks, cond.op, &cond.value)
        }
        RuleConditionField::HasAttachment => {
            matches!(cond.op, RuleConditionOp::Is | RuleConditionOp::Equals)
                && parse_bool_value(&cond.value)
                    .is_some_and(|expected| input.has_attachments == expected)
        }
        RuleConditionField::HasUnsubscribe => {
            matches!(cond.op, RuleConditionOp::Is | RuleConditionOp::Equals)
                && parse_bool_value(&cond.value)
                    .is_some_and(|expected| input.has_unsubscribe == expected)
        }
        RuleConditionField::Category => {
            matches!(cond.op, RuleConditionOp::Is | RuleConditionOp::Equals)
                && MailCategory::parse_loose(&cond.value)
                    .is_some_and(|expected| input.category == expected)
        }
    }
}

/// Deterministically evaluates whether a [`MailRule`] matches a [`RuleEvalInput`].
pub fn evaluate_rule(rule: &MailRule, input: &RuleEvalInput<'_>) -> bool {
    if rule.conditions.is_empty() {
        return false;
    }
    if let Some(aid) = &rule.account_id
        && aid.as_str() != input.account_id
    {
        return false;
    }
    match rule.match_mode {
        RuleMatchMode::All => rule
            .conditions
            .iter()
            .all(|cond| evaluate_condition(cond, input)),
        RuleMatchMode::Any => rule
            .conditions
            .iter()
            .any(|cond| evaluate_condition(cond, input)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn valid_rule() -> MailRule {
        MailRule {
            id: "rule-1".to_owned(),
            name: "Star Stripe invoices".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: RuleMatchMode::All,
            conditions: vec![RuleCondition {
                field: RuleConditionField::FromDomain,
                op: RuleConditionOp::Equals,
                value: "stripe.com".to_owned(),
            }],
            actions: vec![RuleAction {
                kind: RuleActionKind::Star,
                value: None,
            }],
            stop_processing: false,
            priority: 10,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 1_700_000_000,
            updated_at_ts: 1_700_000_000,
        }
    }

    #[test]
    fn validate_rule_rejects_invalid_names_counts_and_field_op_values() {
        assert!(validate_rule(&valid_rule()).is_ok());

        // Blank name and >120 char name
        let mut r = valid_rule();
        r.name = "   ".to_owned();
        assert!(validate_rule(&r).is_err());

        let mut r = valid_rule();
        r.name = "a".repeat(121);
        assert!(validate_rule(&r).is_err());

        // 120 Chinese characters is allowed
        let mut r = valid_rule();
        r.name = "规".repeat(120);
        assert!(validate_rule(&r).is_ok());

        // Empty or >10 conditions
        let mut r = valid_rule();
        r.conditions.clear();
        assert!(validate_rule(&r).is_err());

        let mut r = valid_rule();
        r.conditions = vec![
            RuleCondition {
                field: RuleConditionField::Subject,
                op: RuleConditionOp::Contains,
                value: "invoice".to_owned(),
            };
            11
        ];
        assert!(validate_rule(&r).is_err());

        // Empty or >6 actions
        let mut r = valid_rule();
        r.actions.clear();
        assert!(validate_rule(&r).is_err());

        let mut r = valid_rule();
        r.actions = vec![
            RuleAction {
                kind: RuleActionKind::Star,
                value: None,
            };
            7
        ];
        assert!(validate_rule(&r).is_err());

        // HasAttachment / HasUnsubscribe must use Is/Equals and true/false
        for field in [
            RuleConditionField::HasAttachment,
            RuleConditionField::HasUnsubscribe,
        ] {
            let mut bad_op = valid_rule();
            bad_op.conditions = vec![RuleCondition {
                field,
                op: RuleConditionOp::Contains,
                value: "true".to_owned(),
            }];
            assert!(validate_rule(&bad_op).is_err());

            let mut bad_val = valid_rule();
            bad_val.conditions = vec![RuleCondition {
                field,
                op: RuleConditionOp::Is,
                value: "yes".to_owned(),
            }];
            assert!(validate_rule(&bad_val).is_err());

            let mut ok_eq = valid_rule();
            ok_eq.conditions = vec![RuleCondition {
                field,
                op: RuleConditionOp::Equals,
                value: "FALSE".to_owned(),
            }];
            assert!(validate_rule(&ok_eq).is_ok());
        }

        // Category must use Is/Equals and valid MailCategory
        let mut bad_cat_op = valid_rule();
        bad_cat_op.conditions = vec![RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::EndsWith,
            value: "primary".to_owned(),
        }];
        assert!(validate_rule(&bad_cat_op).is_err());

        let mut bad_cat_val = valid_rule();
        bad_cat_val.conditions = vec![RuleCondition {
            field: RuleConditionField::Category,
            op: RuleConditionOp::Is,
            value: "unknown_bucket".to_owned(),
        }];
        assert!(validate_rule(&bad_cat_val).is_err());

        // FromDomain rejects empty/whitespace/dot-only and accepts leading @ or .
        for bad in ["   ", "@", ".", "bad domain.com"] {
            let mut r = valid_rule();
            r.conditions = vec![RuleCondition {
                field: RuleConditionField::FromDomain,
                op: RuleConditionOp::Equals,
                value: bad.to_owned(),
            }];
            assert!(validate_rule(&r).is_err(), "expected err for domain {bad:?}");
        }
        for ok in ["@stripe.com", ".stripe.com", "mail.stripe.com"] {
            let mut r = valid_rule();
            r.conditions = vec![RuleCondition {
                field: RuleConditionField::FromDomain,
                op: RuleConditionOp::Equals,
                value: ok.to_owned(),
            }];
            assert!(validate_rule(&r).is_ok(), "expected ok for domain {ok:?}");
        }

        // Text fields reject empty trimmed values
        for field in [
            RuleConditionField::From,
            RuleConditionField::To,
            RuleConditionField::Subject,
            RuleConditionField::Body,
        ] {
            let mut r = valid_rule();
            r.conditions = vec![RuleCondition {
                field,
                op: RuleConditionOp::Contains,
                value: "   ".to_owned(),
            }];
            assert!(validate_rule(&r).is_err());
        }

        // MoveToFolder rejects missing/blank/traversal/control chars
        for bad in [None, Some(""), Some("   "), Some("../Trash"), Some("A/..\0")] {
            let mut r = valid_rule();
            r.actions = vec![RuleAction {
                kind: RuleActionKind::MoveToFolder,
                value: bad.map(ToOwned::to_owned),
            }];
            assert!(validate_rule(&r).is_err());
        }
        let mut ok_move = valid_rule();
        ok_move.actions = vec![RuleAction {
            kind: RuleActionKind::MoveToFolder,
            value: Some("Projects/Invoices".to_owned()),
        }];
        assert!(validate_rule(&ok_move).is_ok());

        // SetCategory requires valid MailCategory
        let mut bad_set_cat = valid_rule();
        bad_set_cat.actions = vec![RuleAction {
            kind: RuleActionKind::SetCategory,
            value: Some("spam".to_owned()),
        }];
        assert!(validate_rule(&bad_set_cat).is_err());

        // MarkNeedsReply requires true/false
        for bad in [None, Some(""), Some("1")] {
            let mut r = valid_rule();
            r.actions = vec![RuleAction {
                kind: RuleActionKind::MarkNeedsReply,
                value: bad.map(ToOwned::to_owned),
            }];
            assert!(validate_rule(&r).is_err());
        }
        let mut ok_nr = valid_rule();
        ok_nr.actions = vec![RuleAction {
            kind: RuleActionKind::MarkNeedsReply,
            value: Some("true".to_owned()),
        }];
        assert!(validate_rule(&ok_nr).is_ok());
    }

    fn sample_input<'a>(to_addrs: &'a [String]) -> RuleEvalInput<'a> {
        RuleEvalInput {
            account_id: "work",
            from_addr: "billing@mail.stripe.com",
            from_name: Some("Stripe Billing"),
            to_addrs,
            subject: "Your Stripe Invoice #2026-0412",
            snippet: "Amount due: $49.00",
            text_body: "Thank you for using Stripe. Your monthly invoice is ready.",
            has_attachments: true,
            category: MailCategory::Updates,
            has_unsubscribe: true,
        }
    }

    #[test]
    fn evaluate_rule_enforces_domain_boundary_and_account_scope() {
        let to = vec!["alice@example.com".to_owned()];
        let mut rule = valid_rule();
        rule.conditions = vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: "stripe.com".to_owned(),
        }];

        // Subdomain matches
        assert!(evaluate_rule(&rule, &sample_input(&to)));

        // Exact domain matches (case-insensitive)
        let exact = RuleEvalInput {
            from_addr: "Support@STRIPE.COM",
            ..sample_input(&to)
        };
        assert!(evaluate_rule(&rule, &exact));

        // Lookalike suffix domain MUST NOT match!
        let evil = RuleEvalInput {
            from_addr: "billing@evilstripe.com",
            ..sample_input(&to)
        };
        assert!(!evaluate_rule(&rule, &evil));

        // Prefix spoofing domain MUST NOT match!
        let spoof = RuleEvalInput {
            from_addr: "billing@stripe.com.evil.org",
            ..sample_input(&to)
        };
        assert!(!evaluate_rule(&rule, &spoof));

        // Leading @ or . in rule value is normalized cleanly
        let mut leading_at = rule.clone();
        leading_at.conditions[0].value = "@stripe.com".to_owned();
        assert!(evaluate_rule(&leading_at, &sample_input(&to)));
        assert!(!evaluate_rule(&leading_at, &evil));

        // Account scope mismatch returns false
        let mut scoped = rule.clone();
        scoped.account_id = Some(AccountId::new("personal"));
        assert!(!evaluate_rule(&scoped, &sample_input(&to)));
        scoped.account_id = Some(AccountId::new("work"));
        assert!(evaluate_rule(&scoped, &sample_input(&to)));
    }

    #[test]
    fn evaluate_rule_handles_all_any_modes_fields_and_operators() {
        let to = vec![
            "finance@acme.io".to_owned(),
            "alice@example.com".to_owned(),
        ];
        let input = sample_input(&to);

        // MatchMode::All with multiple conditions across fields
        let mut all_rule = valid_rule();
        all_rule.match_mode = RuleMatchMode::All;
        all_rule.conditions = vec![
            RuleCondition {
                field: RuleConditionField::From,
                op: RuleConditionOp::Contains,
                value: "stripe billing".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::To,
                op: RuleConditionOp::EndsWith,
                value: "@acme.io".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Subject,
                op: RuleConditionOp::Contains,
                value: "invoice".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Subject,
                op: RuleConditionOp::NotContains,
                value: "canceled".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Body,
                op: RuleConditionOp::Contains,
                value: "monthly invoice".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::HasAttachment,
                op: RuleConditionOp::Is,
                value: "true".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::Category,
                op: RuleConditionOp::Is,
                value: "updates".to_owned(),
            },
            RuleCondition {
                field: RuleConditionField::HasUnsubscribe,
                op: RuleConditionOp::Equals,
                value: "true".to_owned(),
            },
        ];
        assert!(evaluate_rule(&all_rule, &input));

        // Breaking one condition fails All, succeeds Any
        all_rule.conditions.push(RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::Contains,
            value: "urgent".to_owned(),
        });
        assert!(!evaluate_rule(&all_rule, &input));

        all_rule.match_mode = RuleMatchMode::Any;
        assert!(evaluate_rule(&all_rule, &input));

        // Body falls back to snippet when text_body is empty
        let snippet_only = RuleEvalInput {
            text_body: "",
            ..sample_input(&to)
        };
        let mut body_rule = valid_rule();
        body_rule.conditions = vec![RuleCondition {
            field: RuleConditionField::Body,
            op: RuleConditionOp::Contains,
            value: "$49.00".to_owned(),
        }];
        assert!(evaluate_rule(&body_rule, &snippet_only));

        // NotContains returns false when matched
        let mut not_contains = valid_rule();
        not_contains.conditions = vec![RuleCondition {
            field: RuleConditionField::Subject,
            op: RuleConditionOp::NotContains,
            value: "Invoice".to_owned(),
        }];
        assert!(!evaluate_rule(&not_contains, &input));

        // FromDomain EndsWith respects domain boundary too
        let mut tld_rule = valid_rule();
        tld_rule.conditions = vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::EndsWith,
            value: ".com".to_owned(),
        }];
        assert!(evaluate_rule(&tld_rule, &input));
        let fake_tld = RuleEvalInput {
            from_addr: "a@site.fakecom",
            ..sample_input(&to)
        };
        assert!(!evaluate_rule(&tld_rule, &fake_tld));
    }

    #[test]
    fn normalize_rule_canonicalizes_loose_ai_inputs_and_passes_validation() {
        let mut rule = MailRule {
            id: "r-ai-loose".to_owned(),
            name: "  Normalize loose AI draft  ".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: RuleMatchMode::All,
            conditions: vec![
                RuleCondition {
                    field: RuleConditionField::HasAttachment,
                    op: RuleConditionOp::Equals,
                    value: " TRUE ".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::HasUnsubscribe,
                    op: RuleConditionOp::Equals,
                    value: "False".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::Category,
                    op: RuleConditionOp::Equals,
                    value: " promo ".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::Category,
                    op: RuleConditionOp::Is,
                    value: "Newsletter".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::FromDomain,
                    op: RuleConditionOp::Is,
                    value: " @Mail.Stripe.COM. ".to_owned(),
                },
                RuleCondition {
                    field: RuleConditionField::Subject,
                    op: RuleConditionOp::Is,
                    value: "  Invoice  ".to_owned(),
                },
            ],
            actions: vec![
                RuleAction {
                    kind: RuleActionKind::MarkRead,
                    value: Some("yes".to_owned()),
                },
                RuleAction {
                    kind: RuleActionKind::Star,
                    value: Some("true".to_owned()),
                },
                RuleAction {
                    kind: RuleActionKind::Archive,
                    value: Some("Archive".to_owned()),
                },
                RuleAction {
                    kind: RuleActionKind::SetCategory,
                    value: Some(" promo ".to_owned()),
                },
                RuleAction {
                    kind: RuleActionKind::MarkNeedsReply,
                    value: Some(" FALSE ".to_owned()),
                },
                RuleAction {
                    kind: RuleActionKind::MoveToFolder,
                    value: Some("  Finance/Invoices  ".to_owned()),
                },
            ],
            stop_processing: false,
            priority: 10,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 1_700_000_000,
            updated_at_ts: 1_700_000_000,
        };

        normalize_rule(&mut rule);

        assert_eq!(rule.name, "Normalize loose AI draft");
        assert_eq!(rule.conditions[0].op, RuleConditionOp::Is);
        assert_eq!(rule.conditions[0].value, "true");
        assert_eq!(rule.conditions[1].op, RuleConditionOp::Is);
        assert_eq!(rule.conditions[1].value, "false");
        assert_eq!(rule.conditions[2].op, RuleConditionOp::Is);
        assert_eq!(rule.conditions[2].value, "promotions");
        assert_eq!(rule.conditions[3].op, RuleConditionOp::Is);
        assert_eq!(rule.conditions[3].value, "newsletters");
        assert_eq!(rule.conditions[4].op, RuleConditionOp::Equals);
        assert_eq!(rule.conditions[4].value, "mail.stripe.com");
        assert_eq!(rule.conditions[5].op, RuleConditionOp::Equals);
        assert_eq!(rule.conditions[5].value, "Invoice");

        assert_eq!(rule.actions[0].value, None);
        assert_eq!(rule.actions[1].value, None);
        assert_eq!(rule.actions[2].value, None);
        assert_eq!(rule.actions[3].value.as_deref(), Some("promotions"));
        assert_eq!(rule.actions[4].value.as_deref(), Some("false"));
        assert_eq!(rule.actions[5].value.as_deref(), Some("Finance/Invoices"));

        assert!(validate_rule(&rule).is_ok());
    }
}
