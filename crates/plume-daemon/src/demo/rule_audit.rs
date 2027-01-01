#![forbid(unsafe_code)]

use plume_core::{RuleExecutionLogEntry, RuleTriggerSource};
use plume_store::Store;

/// Seeds 6 realistic rule execution log entries for `--demo` when the audit table is empty.
pub(super) async fn seed_demo_rule_audit_logs_if_empty(
    store: &Store,
    now: i64,
) -> Result<(), plume_store::StoreError> {
    if !store
        .list_rule_execution_logs(None, None, Some(1))
        .await?
        .is_empty()
    {
        return Ok(());
    }

    let entries = vec![
        RuleExecutionLogEntry {
            id: "demo-audit-001".to_owned(),
            rule_id: "demo-rule-github-security".to_owned(),
            rule_name: "GitHub 安全提醒自动标星".to_owned(),
            message_id: "gmail:INBOX:101".to_owned(),
            account_id: "gmail".to_owned(),
            message_subject: "[GitHub] Security alert: new SSH key added".to_owned(),
            from_addr: "noreply@github.com".to_owned(),
            actions_summary: "star, category:primary".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: now - 420,
        },
        RuleExecutionLogEntry {
            id: "demo-audit-002".to_owned(),
            rule_id: "demo-rule-github-digest".to_owned(),
            rule_name: "GitHub 通知自动标已读".to_owned(),
            message_id: "work:INBOX:204".to_owned(),
            account_id: "work".to_owned(),
            message_subject: "[plume-mail] PR #412 merged into main".to_owned(),
            from_addr: "notifications@github.com".to_owned(),
            actions_summary: "mark_read, move:Archive".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: now - 1_950,
        },
        RuleExecutionLogEntry {
            id: "demo-audit-003".to_owned(),
            rule_id: "demo-rule-stripe-finance".to_owned(),
            rule_name: "Stripe 发票归入财务".to_owned(),
            message_id: "work:INBOX:208".to_owned(),
            account_id: "work".to_owned(),
            message_subject: "Your invoice #INV-2026-1208 from Stripe".to_owned(),
            from_addr: "billing@stripe.com".to_owned(),
            actions_summary: "star, category:updates".to_owned(),
            trigger_source: RuleTriggerSource::ManualRun,
            executed_at_ts: now - 5_400,
        },
        RuleExecutionLogEntry {
            id: "demo-audit-004".to_owned(),
            rule_id: "demo-rule-promo-archive".to_owned(),
            rule_name: "推广促销自动归档".to_owned(),
            message_id: "gmail:INBOX:104".to_owned(),
            account_id: "gmail".to_owned(),
            message_subject: "Interface Craft #148 · Weekly Design Dispatch".to_owned(),
            from_addr: "digest@designweekly.io".to_owned(),
            actions_summary: "mark_read, archive".to_owned(),
            trigger_source: RuleTriggerSource::ManualRun,
            executed_at_ts: now - 14_400,
        },
        RuleExecutionLogEntry {
            id: "demo-audit-005".to_owned(),
            rule_id: "demo-rule-vip-alert".to_owned(),
            rule_name: "VIP 告警置顶标星".to_owned(),
            message_id: "work:INBOX:201".to_owned(),
            account_id: "work".to_owned(),
            message_subject: "Design Review Sign-off before Release".to_owned(),
            from_addr: "zhiyao.lin@studio.example.com".to_owned(),
            actions_summary: "star, needs_reply:true".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: now - 36_000,
        },
        RuleExecutionLogEntry {
            id: "demo-audit-006".to_owned(),
            rule_id: "demo-rule-promo-archive".to_owned(),
            rule_name: "推广促销自动归档".to_owned(),
            message_id: "icloud:INBOX:302".to_owned(),
            account_id: "icloud".to_owned(),
            message_subject: "Weekend Cloud Storage Special Offer".to_owned(),
            from_addr: "offers@marketing.example.com".to_owned(),
            actions_summary: "mark_read, archive".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: now - 93_600,
        },
    ];

    for entry in entries {
        store.insert_rule_execution_log(entry).await?;
    }
    Ok(())
}
