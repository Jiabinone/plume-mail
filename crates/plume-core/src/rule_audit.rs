#![forbid(unsafe_code)]

use crate::rules::{RuleAction, RuleActionKind};
use serde::{Deserialize, Serialize};

/// Default number of rule execution log entries returned by list queries.
pub const RULE_EXECUTION_LOG_DEFAULT_LIMIT: usize = 50;

/// Maximum number of rule execution log entries allowed per list query.
pub const RULE_EXECUTION_LOG_MAX_LIMIT: usize = 200;

/// Maximum number of rule execution log entries retained in SQLite.
pub const RULE_EXECUTION_LOG_MAX_ROWS: usize = 1_000;

/// Origin that triggered a mail rule execution.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RuleTriggerSource {
    /// Automatically evaluated during background or incoming message sync.
    #[default]
    AutoSync,
    /// Explicitly triggered by the user via "Run Now".
    ManualRun,
    /// Forward-compatible fallback for unrecognized trigger strings.
    #[serde(other)]
    Unknown,
}

impl RuleTriggerSource {
    /// Returns the canonical snake_case string persisted in SQLite.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::AutoSync => "auto_sync",
            Self::ManualRun => "manual_run",
            Self::Unknown => "unknown",
        }
    }

    /// Parses a persisted string loosely into a [`RuleTriggerSource`].
    pub fn parse_loose(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "auto_sync" | "auto" | "sync" => Self::AutoSync,
            "manual_run" | "manual" => Self::ManualRun,
            _ => Self::Unknown,
        }
    }
}

/// Persisted audit record describing a single rule match against a message.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleExecutionLogEntry {
    /// Unique log entry identifier.
    pub id: String,
    /// Identifier of the rule that matched.
    pub rule_id: String,
    /// Snapshot of the rule name at execution time.
    pub rule_name: String,
    /// Local message identifier targeted by the rule.
    pub message_id: String,
    /// Account identifier owning the message.
    pub account_id: String,
    /// Snapshot of the message subject at execution time.
    #[serde(default)]
    pub message_subject: String,
    /// Snapshot of the sender email address at execution time.
    #[serde(default)]
    pub from_addr: String,
    /// Deterministic comma-separated summary of applied rule actions.
    #[serde(default)]
    pub actions_summary: String,
    /// Source that initiated this rule evaluation.
    #[serde(default)]
    pub trigger_source: RuleTriggerSource,
    /// Unix timestamp (seconds) when the rule executed.
    pub executed_at_ts: i64,
}

/// Aggregated hit statistics derived from `rule_execution_logs` per rule.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleHitStat {
    /// Rule identifier.
    pub rule_id: String,
    /// Most recent rule name observed in the audit log.
    pub rule_name: String,
    /// Number of logged executions currently retained for this rule.
    pub hit_count_logged: u64,
    /// Unix timestamp (seconds) of the latest logged hit.
    pub last_hit_ts: i64,
}

/// Clamps an optional list limit into `1..=RULE_EXECUTION_LOG_MAX_LIMIT`.
pub fn clamp_rule_audit_limit(limit: Option<usize>) -> usize {
    limit
        .unwrap_or(RULE_EXECUTION_LOG_DEFAULT_LIMIT)
        .clamp(1, RULE_EXECUTION_LOG_MAX_LIMIT)
}

/// Formats a rule's action list into a deterministic, human-readable token summary.
pub fn format_rule_actions_summary(actions: &[RuleAction]) -> String {
    let mut parts = Vec::with_capacity(actions.len());
    for action in actions {
        let token = match action.kind {
            RuleActionKind::MarkRead => "mark_read".to_owned(),
            RuleActionKind::Star => "star".to_owned(),
            RuleActionKind::Archive => "archive".to_owned(),
            RuleActionKind::MoveToFolder => match action
                .value
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                Some(folder) => format!("move:{folder}"),
                None => "move".to_owned(),
            },
            RuleActionKind::SetCategory => match action
                .value
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                Some(category) => format!("category:{category}"),
                None => "category".to_owned(),
            },
            RuleActionKind::MarkNeedsReply => match action
                .value
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                Some(flag) => format!("needs_reply:{}", flag.to_ascii_lowercase()),
                None => "needs_reply".to_owned(),
            },
        };
        parts.push(token);
    }
    parts.join(", ")
}
