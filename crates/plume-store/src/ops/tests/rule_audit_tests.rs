#![forbid(unsafe_code)]

use super::{personal_account, sample_account};
use crate::ops::{
    apply_enabled_rules_to_message, apply_mail_rule_to_existing, clear_rule_execution_logs,
    format_rule_actions_summary, insert_rule_execution_log, list_rule_execution_logs,
    list_rule_hit_stats, upsert_account, upsert_folders, upsert_mail_rule, upsert_message,
};
use crate::{UpsertMessageInput, schema};
use plume_core::{
    AccountId, EmailAddress, FolderInfo, FolderPath, MailRule, MessageId, MessageUid, RuleAction,
    RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp, RuleExecutionLogEntry,
    RuleMatchMode, RuleTriggerSource, SpecialUse,
};
use rusqlite::Connection;

fn setup_conn() -> Connection {
    let mut conn = Connection::open_in_memory().expect("in-memory sqlite");
    schema::initialize_schema(&conn).expect("schema init");
    upsert_account(&mut conn, &sample_account()).expect("work account");
    upsert_account(&mut conn, &personal_account()).expect("personal account");
    for aid in ["work", "personal"] {
        upsert_folders(
            &mut conn,
            &AccountId::new(aid),
            &[
                FolderInfo {
                    account_id: AccountId::new(aid),
                    path: FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: AccountId::new(aid),
                    path: FolderPath::new("Archive"),
                    display_name: "Archive".to_owned(),
                    special_use: SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .expect("folders");
    }
    conn
}

fn make_msg(id: &str, account: &str, uid: u32, from: &str, subject: &str) -> UpsertMessageInput {
    UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new(account),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@example.com>")),
        thread_id: format!("thread-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Sender".to_owned()),
        from_addr: from.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1_760_000_000 + i64::from(uid),
        snippet: "preview".to_owned(),
        text_body: "body".to_owned(),
        html_body: None,
        attachments: vec![],
        is_read: false,
        is_starred: false,
        is_draft: false,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 512,
    }
}

#[test]
fn schema_v14_creates_rule_execution_logs_table_and_indexes() {
    let conn = setup_conn();
    let max_version: i64 = conn
        .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
        .expect("max version");
    assert!(
        max_version >= 14,
        "expected schema >= 14, got {max_version}"
    );

    let table_exists: bool = conn
        .query_row(
            "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type='table' AND name='rule_execution_logs')",
            [],
            |r| r.get(0),
        )
        .expect("table check");
    assert!(table_exists);

    let idx_ts_exists: bool = conn
        .query_row(
            "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type='index' AND name='idx_rule_exec_logs_ts')",
            [],
            |r| r.get(0),
        )
        .expect("ts index check");
    let idx_rule_exists: bool = conn
        .query_row(
            "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type='index' AND name='idx_rule_exec_logs_rule')",
            [],
            |r| r.get(0),
        )
        .expect("rule index check");
    assert!(idx_ts_exists && idx_rule_exists);

    // Re-running initialize_schema must remain idempotent.
    schema::initialize_schema(&conn).expect("idempotent re-init");
}

#[test]
fn manual_and_auto_rule_execution_record_distinct_trigger_sources() {
    let mut conn = setup_conn();
    let rule = MailRule {
        id: "rule-stripe".to_owned(),
        name: "Stripe Invoices".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: RuleMatchMode::All,
        conditions: vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: "stripe.com".to_owned(),
        }],
        actions: vec![
            RuleAction {
                kind: RuleActionKind::MarkRead,
                value: None,
            },
            RuleAction {
                kind: RuleActionKind::MoveToFolder,
                value: Some("Archive".to_owned()),
            },
            RuleAction {
                kind: RuleActionKind::SetCategory,
                value: Some("updates".to_owned()),
            },
        ],
        stop_processing: false,
        priority: 0,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 1_760_000_000,
        updated_at_ts: 1_760_000_000,
    };
    upsert_mail_rule(&mut conn, &rule, 1_760_000_000).expect("upsert rule");

    assert_eq!(
        format_rule_actions_summary(&rule.actions),
        "mark_read, move:Archive, category:updates"
    );

    upsert_message(
        &mut conn,
        &make_msg(
            "work:INBOX:1",
            "work",
            1,
            "billing@stripe.com",
            "Invoice #1001",
        ),
    )
    .expect("msg 1");
    let run_res =
        apply_mail_rule_to_existing(&mut conn, "rule-stripe", 1_760_001_000).expect("manual run");
    assert_eq!(run_res.matched_count, 1);

    upsert_message(
        &mut conn,
        &make_msg(
            "personal:INBOX:2",
            "personal",
            2,
            "receipts@stripe.com",
            "Receipt #1002",
        ),
    )
    .expect("msg 2");
    let auto_res = apply_enabled_rules_to_message(
        &mut conn,
        &MessageId::new("personal:INBOX:2"),
        1_760_002_000,
    )
    .expect("auto run");
    assert_eq!(auto_res.matched_rule_ids, vec!["rule-stripe".to_owned()]);

    let logs = list_rule_execution_logs(&conn, None, None, Some(20)).expect("list logs");
    assert_eq!(logs.len(), 2);
    assert_eq!(logs[0].trigger_source, RuleTriggerSource::AutoSync);
    assert_eq!(logs[0].message_id, "personal:INBOX:2");
    assert_eq!(logs[0].message_subject, "Receipt #1002");
    assert_eq!(logs[0].from_addr, "receipts@stripe.com");
    assert_eq!(
        logs[0].actions_summary,
        "mark_read, move:Archive, category:updates"
    );
    assert_eq!(logs[1].trigger_source, RuleTriggerSource::ManualRun);
    assert_eq!(logs[1].message_id, "work:INBOX:1");

    let work_only = list_rule_execution_logs(&conn, Some("rule-stripe"), Some("work"), Some(20))
        .expect("filtered list");
    assert_eq!(work_only.len(), 1);
    assert_eq!(work_only[0].account_id, "work");

    let stats = list_rule_hit_stats(&conn).expect("stats");
    assert_eq!(stats.len(), 1);
    assert_eq!(stats[0].rule_id, "rule-stripe");
    assert_eq!(stats[0].rule_name, "Stripe Invoices");
    assert_eq!(stats[0].hit_count_logged, 2);
    assert_eq!(stats[0].last_hit_ts, 1_760_002_000);
}

#[test]
fn clear_rule_execution_logs_respects_rule_and_age_filters() {
    let mut conn = setup_conn();
    let now = 1_760_500_000i64;
    let entries = vec![
        RuleExecutionLogEntry {
            id: "a-old".to_owned(),
            rule_id: "r1".to_owned(),
            rule_name: "Rule One".to_owned(),
            message_id: "m1".to_owned(),
            account_id: "work".to_owned(),
            message_subject: "Old R1".to_owned(),
            from_addr: "a@example.com".to_owned(),
            actions_summary: "mark_read".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: now - 10 * 86_400,
        },
        RuleExecutionLogEntry {
            id: "a-new".to_owned(),
            rule_id: "r1".to_owned(),
            rule_name: "Rule One Updated".to_owned(),
            message_id: "m2".to_owned(),
            account_id: "work".to_owned(),
            message_subject: "New R1".to_owned(),
            from_addr: "a@example.com".to_owned(),
            actions_summary: "star".to_owned(),
            trigger_source: RuleTriggerSource::ManualRun,
            executed_at_ts: now - 60,
        },
        RuleExecutionLogEntry {
            id: "b-old".to_owned(),
            rule_id: "r2".to_owned(),
            rule_name: "Rule Two".to_owned(),
            message_id: "m3".to_owned(),
            account_id: "personal".to_owned(),
            message_subject: "Old R2".to_owned(),
            from_addr: "b@example.com".to_owned(),
            actions_summary: "archive".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: now - 12 * 86_400,
        },
    ];
    for e in &entries {
        insert_rule_execution_log(&mut conn, e).expect("insert");
    }

    let stats = list_rule_hit_stats(&conn).expect("stats");
    assert_eq!(stats.len(), 2);
    assert_eq!(stats[0].rule_id, "r1");
    assert_eq!(stats[0].rule_name, "Rule One Updated");
    assert_eq!(stats[0].hit_count_logged, 2);

    let deleted_r1_old = clear_rule_execution_logs(&mut conn, Some("r1"), Some(7), now)
        .expect("clear r1 older than 7d");
    assert_eq!(deleted_r1_old, 1);

    let deleted_all_old =
        clear_rule_execution_logs(&mut conn, None, Some(7), now).expect("clear all older than 7d");
    assert_eq!(deleted_all_old, 1);

    let remaining = list_rule_execution_logs(&conn, None, None, Some(50)).expect("remaining");
    assert_eq!(remaining.len(), 1);
    assert_eq!(remaining[0].id, "a-new");

    let deleted_rest = clear_rule_execution_logs(&mut conn, None, None, now).expect("clear all");
    assert_eq!(deleted_rest, 1);
    assert!(
        list_rule_execution_logs(&conn, None, None, Some(50))
            .expect("empty")
            .is_empty()
    );
}

#[test]
fn pruning_caps_rule_execution_logs_at_1000_newest_entries() {
    let mut conn = setup_conn();
    let tx = conn.transaction().expect("tx");
    for i in 0..1_015i64 {
        let entry = RuleExecutionLogEntry {
            id: format!("log-{i:04}"),
            rule_id: "bulk-rule".to_owned(),
            rule_name: "Bulk".to_owned(),
            message_id: format!("m-{i}"),
            account_id: "work".to_owned(),
            message_subject: format!("Subject {i}"),
            from_addr: "bulk@example.com".to_owned(),
            actions_summary: "mark_read".to_owned(),
            trigger_source: RuleTriggerSource::AutoSync,
            executed_at_ts: 1_760_000_000 + i,
        };
        crate::ops::insert_rule_execution_entry_in_tx(&tx, &entry).expect("insert");
    }
    tx.commit().expect("commit");

    let total: i64 = conn
        .query_row("SELECT COUNT(*) FROM rule_execution_logs", [], |r| r.get(0))
        .expect("count");
    assert_eq!(total, 1_000);

    let newest = list_rule_execution_logs(&conn, None, None, Some(1)).expect("newest");
    assert_eq!(newest[0].id, "log-1014");

    let oldest_surviving_exists: bool = conn
        .query_row(
            "SELECT EXISTS(SELECT 1 FROM rule_execution_logs WHERE id = 'log-0015')",
            [],
            |r| r.get(0),
        )
        .expect("exists");
    let pruned_exists: bool = conn
        .query_row(
            "SELECT EXISTS(SELECT 1 FROM rule_execution_logs WHERE id = 'log-0014')",
            [],
            |r| r.get(0),
        )
        .expect("pruned exists");
    assert!(oldest_surviving_exists);
    assert!(!pruned_exists);
}
