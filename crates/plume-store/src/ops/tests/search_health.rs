#![forbid(unsafe_code)]

use super::{personal_account, sample_account};
use crate::ops::{
    compute_search_index_health, maintain_search_index, upsert_account, upsert_message,
};
use crate::{Store, UpsertMessageInput};
use plume_core::{
    AccountId, EmailAddress, FolderPath, MessageId, MessageUid, SearchIndexAction,
    SearchIndexStatus,
};
use rusqlite::{Connection, params};

fn sample_msg(
    id: &str,
    account_id: &str,
    uid: u32,
    subject: &str,
    snippet: &str,
    text_body: &str,
) -> UpsertMessageInput {
    UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new(account_id),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@example.com>")),
        thread_id: format!("thread-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Tester".to_owned()),
        from_addr: "tester@example.com".to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts: 1_773_500_000 + i64::from(uid),
        snippet: snippet.to_owned(),
        text_body: text_body.to_owned(),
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
        raw_size: 256,
    }
}

#[test]
fn healthy_index_reports_zero_drift_full_coverage_and_shadow_tables() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();
    upsert_account(&mut conn, &personal_account()).unwrap();

    upsert_message(
        &mut conn,
        &sample_msg(
            "work:INBOX:1",
            "work",
            1,
            "Quarterly planning",
            "Q2 roadmap",
            "Detailed quarterly planning notes",
        ),
    )
    .unwrap();
    upsert_message(
        &mut conn,
        &sample_msg(
            "work:INBOX:2",
            "work",
            2,
            "发票报销通知",
            "请核对本月电子发票",
            "本月报销清单包含差旅与云服务电子发票",
        ),
    )
    .unwrap();
    upsert_message(
        &mut conn,
        &sample_msg(
            "personal:INBOX:1",
            "personal",
            1,
            "Flight ticket",
            "Boarding pass",
            "Your confirmation code is ready",
        ),
    )
    .unwrap();

    let report = compute_search_index_health(&mut conn, true, 1_773_600_000).unwrap();
    assert_eq!(report.status, SearchIndexStatus::Healthy);
    assert_eq!(report.tokenizer, "trigram");
    assert_eq!(report.message_count, 3);
    assert_eq!(report.body_cached_count, 3);
    assert_eq!(report.fts_row_count, 3);
    assert_eq!(report.missing_fts_count, 0);
    assert_eq!(report.orphan_fts_count, 0);
    assert_eq!(report.drift_count, 0);
    assert_eq!(report.coverage_pct, 100.0);
    assert_eq!(report.integrity_ok, Some(true));
    assert!(report.integrity_detail.is_none());
    assert_eq!(report.checked_at_ts, 1_773_600_000);

    // Accounts sorted descending by message_count
    assert_eq!(report.accounts.len(), 2);
    assert_eq!(report.accounts[0].account_id.as_str(), "work");
    assert_eq!(report.accounts[0].message_count, 2);
    assert_eq!(report.accounts[0].indexed_count, 2);
    assert_eq!(report.accounts[0].missing_count, 0);
    assert_eq!(report.accounts[0].coverage_pct, 100.0);
    assert_eq!(report.accounts[1].account_id.as_str(), "personal");
    assert_eq!(report.accounts[1].message_count, 1);

    // Shadow tables should include standard FTS5 internal tables
    let names: Vec<&str> = report
        .shadow_tables
        .iter()
        .map(|s| s.table_name.as_str())
        .collect();
    assert!(names.contains(&"messages_fts_data"));
    assert!(names.contains(&"messages_fts_idx"));
    assert!(names.contains(&"messages_fts_content"));
    assert!(names.contains(&"messages_fts_docsize"));
    assert!(names.contains(&"messages_fts_config"));
    for st in &report.shadow_tables {
        assert_eq!(st.size_available, report.dbstat_available);
        if !report.dbstat_available {
            assert_eq!(st.estimated_bytes, 0);
        }
    }
}

#[test]
fn detects_missing_and_orphan_drift_and_transactional_rebuild_restores_trigram_search() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();
    upsert_account(&mut conn, &personal_account()).unwrap();

    upsert_message(
        &mut conn,
        &sample_msg(
            "work:INBOX:10",
            "work",
            10,
            "SQLite Architecture",
            "WAL tuning guide",
            "Deep dive into SQLite WAL checkpointing",
        ),
    )
    .unwrap();
    upsert_message(
        &mut conn,
        &sample_msg(
            "work:INBOX:11",
            "work",
            11,
            "季度财务审计报告",
            "核心数据摘要",
            "本季度电子发票归档与税务合规核验已完成",
        ),
    )
    .unwrap();
    upsert_message(
        &mut conn,
        &sample_msg(
            "personal:INBOX:12",
            "personal",
            12,
            "Weekend hike",
            "Trail map",
            "Meeting at the north ridge trailhead",
        ),
    )
    .unwrap();

    // Simulate drift: delete one real indexed row and insert one orphan row
    conn.execute(
        "DELETE FROM messages_fts WHERE message_id = ?1",
        params!["work:INBOX:11"],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO messages_fts (message_id, account_id, subject, from_name, from_addr, snippet, text_body)
         VALUES ('ghost:INBOX:999', 'work', 'Ghost message', 'Ghost', 'ghost@example.com', 'orphan', 'orphan body')",
        [],
    )
    .unwrap();

    let drift_report = compute_search_index_health(&mut conn, false, 1_773_600_010).unwrap();
    assert_eq!(drift_report.status, SearchIndexStatus::Drift);
    assert_eq!(drift_report.message_count, 3);
    assert_eq!(drift_report.fts_row_count, 3);
    assert_eq!(drift_report.missing_fts_count, 1);
    assert_eq!(drift_report.orphan_fts_count, 1);
    assert_eq!(drift_report.drift_count, 2);
    assert_eq!(drift_report.coverage_pct, 66.7);
    assert!(drift_report.integrity_ok.is_none());

    let work_cov = drift_report
        .accounts
        .iter()
        .find(|a| a.account_id.as_str() == "work")
        .unwrap();
    assert_eq!(work_cov.message_count, 2);
    assert_eq!(work_cov.indexed_count, 1);
    assert_eq!(work_cov.missing_count, 1);
    assert_eq!(work_cov.coverage_pct, 50.0);

    // Search for the missing Chinese trigram term should NOT hit before rebuild
    let before_hits = crate::ops::search_messages(&mut conn, "税务合规核验", None, 20).unwrap();
    assert!(before_hits.is_empty());

    // Transactional rebuild clears orphans and restores missing rows with body text
    let rebuild_res =
        maintain_search_index(&mut conn, SearchIndexAction::Rebuild, 1_773_600_020).unwrap();
    assert!(rebuild_res.succeeded);
    assert_eq!(rebuild_res.before.status, SearchIndexStatus::Drift);
    assert_eq!(rebuild_res.before.drift_count, 2);
    assert_eq!(rebuild_res.after.status, SearchIndexStatus::Healthy);
    assert_eq!(rebuild_res.after.drift_count, 0);
    assert_eq!(rebuild_res.after.missing_fts_count, 0);
    assert_eq!(rebuild_res.after.orphan_fts_count, 0);
    assert_eq!(rebuild_res.after.fts_row_count, 3);
    assert_eq!(rebuild_res.after.coverage_pct, 100.0);
    assert_eq!(rebuild_res.after.integrity_ok, Some(true));

    // Both Chinese and English trigram queries must hit accurately after rebuild
    let zh_hits = crate::ops::search_messages(&mut conn, "税务合规核验", None, 20).unwrap();
    assert_eq!(zh_hits.len(), 1);
    assert_eq!(zh_hits[0].id.as_str(), "work:INBOX:11");

    let en_hits = crate::ops::search_messages(&mut conn, "checkpointing", None, 20).unwrap();
    assert_eq!(en_hits.len(), 1);
    assert_eq!(en_hits[0].id.as_str(), "work:INBOX:10");

    // Ghost row must be gone from FTS5
    let ghost_hits = crate::ops::search_messages(&mut conn, "orphan body", None, 20).unwrap();
    assert!(ghost_hits.is_empty());
}

#[tokio::test]
async fn store_handle_supports_integrity_check_optimize_and_empty_db() {
    let store = Store::open_in_memory().unwrap();

    // Empty database is healthy with 100% coverage
    let empty_report = store
        .get_search_index_health(false, 1_773_600_100)
        .await
        .unwrap();
    assert_eq!(empty_report.status, SearchIndexStatus::Healthy);
    assert_eq!(empty_report.message_count, 0);
    assert_eq!(empty_report.coverage_pct, 100.0);
    assert_eq!(empty_report.drift_count, 0);

    store.upsert_account(sample_account()).await.unwrap();
    store
        .upsert_message(sample_msg(
            "work:INBOX:20",
            "work",
            20,
            "Optimize check",
            "segment merge",
            "FTS5 optimize validation payload",
        ))
        .await
        .unwrap();

    let integrity_res = store
        .maintain_search_index(SearchIndexAction::IntegrityCheck, 1_773_600_110)
        .await
        .unwrap();
    assert!(integrity_res.succeeded);
    assert_eq!(integrity_res.action, SearchIndexAction::IntegrityCheck);
    assert_eq!(integrity_res.after.integrity_ok, Some(true));
    assert_eq!(integrity_res.after.status, SearchIndexStatus::Healthy);

    let optimize_res = store
        .maintain_search_index(SearchIndexAction::Optimize, 1_773_600_120)
        .await
        .unwrap();
    assert!(optimize_res.succeeded);
    assert_eq!(optimize_res.action, SearchIndexAction::Optimize);
    assert_eq!(optimize_res.after.drift_count, 0);
    assert_eq!(optimize_res.after.status, SearchIndexStatus::Healthy);

    let hits = store
        .search_messages("optimize validation".to_owned(), None, 10)
        .await
        .unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].id.as_str(), "work:INBOX:20");
}

#[test]
fn rebuild_handles_message_without_cached_body_gracefully() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    upsert_message(
        &mut conn,
        &sample_msg(
            "work:INBOX:30",
            "work",
            30,
            "Metadata Only Subject",
            "Short snippet only",
            "",
        ),
    )
    .unwrap();

    conn.execute("DELETE FROM messages_fts", []).unwrap();
    let res = maintain_search_index(&mut conn, SearchIndexAction::Rebuild, 1_773_600_200).unwrap();
    assert!(res.succeeded);
    assert_eq!(res.before.missing_fts_count, 1);
    assert_eq!(res.after.missing_fts_count, 0);
    assert_eq!(res.after.body_cached_count, 0);
    assert_eq!(res.after.fts_row_count, 1);

    let hits = crate::ops::search_messages(&mut conn, "Metadata Only", None, 10).unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].id.as_str(), "work:INBOX:30");
}
