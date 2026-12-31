use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::{Connection, params};

#[test]
fn security_schema_migration_is_idempotent_on_legacy_db() {
    let conn = Connection::open_in_memory().unwrap();
    conn.execute_batch(
        "CREATE TABLE accounts (
            id TEXT PRIMARY KEY,
            config_json TEXT NOT NULL,
            state TEXT NOT NULL DEFAULT 'idle',
            last_sync_ts INTEGER,
            last_error TEXT,
            created_at_ts INTEGER NOT NULL,
            updated_at_ts INTEGER NOT NULL
        );
        CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL,
            folder_path TEXT NOT NULL,
            uid INTEGER NOT NULL,
            message_id_header TEXT,
            thread_id TEXT NOT NULL,
            in_reply_to TEXT,
            references_json TEXT NOT NULL DEFAULT '[]',
            subject TEXT NOT NULL,
            from_name TEXT,
            from_addr TEXT NOT NULL,
            to_json TEXT NOT NULL DEFAULT '[]',
            cc_json TEXT NOT NULL DEFAULT '[]',
            date_ts INTEGER NOT NULL,
            snippet TEXT NOT NULL DEFAULT '',
            is_read INTEGER NOT NULL DEFAULT 0,
            is_starred INTEGER NOT NULL DEFAULT 0,
            is_draft INTEGER NOT NULL DEFAULT 0,
            has_attachments INTEGER NOT NULL DEFAULT 0,
            needs_reply INTEGER NOT NULL DEFAULT 0,
            snooze_until_ts INTEGER,
            follow_up_at_ts INTEGER,
            otp_code TEXT,
            otp_service TEXT,
            raw_size INTEGER NOT NULL DEFAULT 0,
            UNIQUE(account_id, folder_path, uid)
        );",
    )
    .unwrap();

    crate::schema::initialize_schema(&conn).unwrap();
    crate::schema::initialize_schema(&conn).unwrap();

    let mut stmt = conn.prepare("PRAGMA table_info(messages)").unwrap();
    let cols: Vec<String> = stmt
        .query_map([], |r| r.get::<_, String>(1))
        .unwrap()
        .map(|r| r.unwrap())
        .collect();
    for expected in [
        "auth_spf",
        "auth_dkim",
        "auth_dmarc",
        "reply_to_addr",
        "security_risk_level",
    ] {
        assert!(
            cols.iter().any(|c| c == expected),
            "missing migrated column {expected}"
        );
    }
}

#[tokio::test]
async fn security_upsert_and_get_message_detail_build_full_report() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let phish_id = MessageId::new("work:INBOX:990");
    store
        .upsert_message(UpsertMessageInput {
            id: phish_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(990),
            message_id_header: Some("<phish-990@example>".to_owned()),
            thread_id: "t-990".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Urgent: Verify your PayPal account".to_owned(),
            from_name: Some("PayPal Security".to_owned()),
            from_addr: "alert@xn--pypal-4ve.com".to_owned(),
            to: vec![EmailAddress::new(None, "user@example.com")],
            cc: vec![],
            date_ts: 1_773_500_000,
            snippet: "Click to verify".to_owned(),
            text_body: "Verify now".to_owned(),
            html_body: Some(
                r#"<div>
                    <a href="https://evil-phish.example/login">https://www.paypal.com/verify</a>
                    <img src="https://track.evil-phish.example/pixel.gif" width="1" height="1" />
                </div>"#
                    .to_owned(),
            ),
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
            authentication_results: Some(
                "mx.google.com; spf=fail (bad ip); dkim=none; dmarc=fail (p=REJECT)".to_owned(),
            ),
            reply_to: Some("Support <scam.collect@gmail.com>".to_owned()),
            raw_size: 420,
        })
        .await
        .unwrap();

    let detail = store
        .get_message_detail(phish_id, false, true)
        .await
        .unwrap();
    assert_eq!(detail.security.auth.spf, plume_core::AuthCheckStatus::Fail);
    assert_eq!(detail.security.auth.dkim, plume_core::AuthCheckStatus::None);
    assert_eq!(
        detail.security.auth.dmarc,
        plume_core::AuthCheckStatus::Fail
    );
    assert_eq!(
        detail.security.reply_to.as_deref(),
        Some("scam.collect@gmail.com")
    );
    assert_eq!(
        detail.security.risk_level,
        plume_core::SecurityRiskLevel::High
    );
    assert_eq!(detail.security.mismatched_links.len(), 1);
    assert_eq!(detail.security.blocked_tracker_count, 1);
    assert_eq!(
        detail.security.tracker_hosts,
        vec!["track.evil-phish.example".to_owned()]
    );

    let clean_id = MessageId::new("work:INBOX:991");
    store
        .upsert_message(UpsertMessageInput {
            id: clean_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(991),
            message_id_header: Some("<clean-991@navicat.com.cn>".to_owned()),
            thread_id: "t-991".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Navicat renewal".to_owned(),
            from_name: Some("Navicat Offers".to_owned()),
            from_addr: "offers@marketing.navicat.com.cn".to_owned(),
            to: vec![EmailAddress::new(None, "user@example.com")],
            cc: vec![],
            date_ts: 1_773_500_100,
            snippet: "Renewal info".to_owned(),
            text_body: "Renewal info".to_owned(),
            html_body: Some(r#"<p><a href="https://navicat.com.cn/renew">https://www.navicat.com.cn/renew</a></p>"#.to_owned()),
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
            authentication_results: Some(
                "mx.google.com; spf=pass; dkim=pass; dmarc=pass".to_owned(),
            ),
            reply_to: Some("support@navicat.com.cn".to_owned()),
            raw_size: 200,
        })
        .await
        .unwrap();

    let clean_detail = store
        .get_message_detail(clean_id, false, true)
        .await
        .unwrap();
    assert_eq!(
        clean_detail.security.auth.spf,
        plume_core::AuthCheckStatus::Pass
    );
    assert_eq!(
        clean_detail.security.auth.dkim,
        plume_core::AuthCheckStatus::Pass
    );
    assert_eq!(
        clean_detail.security.auth.dmarc,
        plume_core::AuthCheckStatus::Pass
    );
    assert_eq!(
        clean_detail.security.risk_level,
        plume_core::SecurityRiskLevel::None
    );
    assert!(clean_detail.security.signals.is_empty());
    assert_eq!(clean_detail.security.blocked_tracker_count, 0);
}

#[test]
fn security_risk_level_is_monotonic_on_header_only_resync() {
    let mut conn = rusqlite::Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    let msg_id = MessageId::new("work:INBOX:995");
    let base_input = |html_body: Option<String>, auth: Option<String>| UpsertMessageInput {
        id: msg_id.clone(),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(995),
        message_id_header: Some("<mono-995@example>".to_owned()),
        thread_id: "t-995".to_owned(),
        in_reply_to: None,
        references: vec![],
        subject: "Check link".to_owned(),
        from_name: Some("Notice".to_owned()),
        from_addr: "notice@example.com".to_owned(),
        to: vec![EmailAddress::new(None, "user@example.com")],
        cc: vec![],
        date_ts: 1_773_500_200,
        snippet: "Check link".to_owned(),
        text_body: "Check link".to_owned(),
        html_body,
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
        authentication_results: auth,
        reply_to: None,
        raw_size: 250,
    };

    // Initial upsert with mismatched link in HTML body -> security_risk_level = 'high'
    upsert_message(
        &mut conn,
        &base_input(
            Some(
                r#"<a href="https://evil.example/auth">https://www.paypal.com/verify</a>"#
                    .to_owned(),
            ),
            Some("mx.example.com; spf=fail".to_owned()),
        ),
    )
    .unwrap();

    let level_before: String = conn
        .query_row(
            "SELECT security_risk_level FROM messages WHERE id = ?1",
            params![msg_id.as_str()],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(level_before, "high");

    // Header-only re-sync (html_body = None) with only spf=fail ('caution') MUST NOT downgrade 'high'
    upsert_message(
        &mut conn,
        &base_input(None, Some("mx.example.com; spf=fail".to_owned())),
    )
    .unwrap();

    let level_after: String = conn
        .query_row(
            "SELECT security_risk_level FROM messages WHERE id = ?1",
            params![msg_id.as_str()],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(
        level_after, "high",
        "header-only re-sync with caution risk must not downgrade existing high risk"
    );
}

#[test]
fn domain_policy_matches_utf8_idn_against_punycode_and_tracker_stats_no_inflation() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();

    // Punycode policy matches UTF-8 IDN sender and RFC 5322 display name with ':' and '/'
    let pol = upsert_domain_policy(
        &mut conn,
        "xn--bcher-kva.de",
        DomainTrustLevel::Blocked,
        Some("Blocked IDN domain"),
        1000,
    )
    .unwrap();
    assert_eq!(pol.domain, "xn--bcher-kva.de");

    let matched_utf8 = resolve_domain_policy_for_sender(&conn, "alerts@bücher.de")
        .unwrap()
        .expect("UTF-8 IDN sender must match Punycode Blocked policy");
    assert_eq!(matched_utf8.level, DomainTrustLevel::Blocked);

    let matched_display =
        resolve_domain_policy_for_sender(&conn, "\"Billing: EU / DE\" <alerts@bücher.de>")
            .unwrap()
            .expect("RFC 5322 display name with ':' and '/' must match policy");
    assert_eq!(matched_display.level, DomainTrustLevel::Blocked);

    // Tracker stats must not inflate per-host counts when blocked < hosts.len()
    record_message_tracker_stats(
        &mut conn,
        "msg-small-blocked",
        "gmail",
        2,
        &[
            "a.tracker.example".to_owned(),
            "b.tracker.example".to_owned(),
            "c.tracker.example".to_owned(),
            "d.tracker.example".to_owned(),
        ],
        2000,
    )
    .unwrap();

    let stats = get_privacy_shield_stats(&conn, 10).unwrap();
    assert_eq!(stats.total_trackers_blocked, 2);
    let sum_host_blocked: u64 = stats
        .top_tracker_hosts
        .iter()
        .map(|h| h.blocked_count)
        .sum();
    assert_eq!(
        sum_host_blocked, 2,
        "sum of per-host blocked_count must not exceed total_trackers_blocked"
    );
    assert_eq!(stats.top_tracker_hosts.len(), 2);
}

#[test]
fn schema_v10_domain_policies_crud_precedence_and_tracker_stats() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    // Idempotent second initialization
    crate::schema::initialize_schema(&conn).unwrap();

    let version: i64 = conn
        .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
        .unwrap();
    assert_eq!(version, 10);

    // Upsert parent & subdomain policies
    let parent = upsert_domain_policy(
        &mut conn,
        "Partner.COM",
        DomainTrustLevel::Trusted,
        Some("Verified partner"),
        1000,
    )
    .unwrap();
    assert_eq!(parent.domain, "partner.com");
    assert_eq!(parent.created_at_ts, 1000);

    let sub = upsert_domain_policy(
        &mut conn,
        "promo.partner.com",
        DomainTrustLevel::Blocked,
        Some("Marketing subdomain blocked"),
        1010,
    )
    .unwrap();
    assert_eq!(sub.level, DomainTrustLevel::Blocked);

    // Quick-toggle with note: None preserves existing note and created_at_ts
    let parent_toggled = upsert_domain_policy(
        &mut conn,
        "partner.com",
        DomainTrustLevel::Suspicious,
        None,
        1015,
    )
    .unwrap();
    assert_eq!(parent_toggled.created_at_ts, 1000);
    assert_eq!(parent_toggled.updated_at_ts, 1015);
    assert_eq!(parent_toggled.level, DomainTrustLevel::Suspicious);
    assert_eq!(parent_toggled.note, "Verified partner");

    // Update with explicit note preserves created_at_ts and replaces note
    let parent_updated = upsert_domain_policy(
        &mut conn,
        "partner.com",
        DomainTrustLevel::Trusted,
        Some("Updated note"),
        1020,
    )
    .unwrap();
    assert_eq!(parent_updated.created_at_ts, 1000);
    assert_eq!(parent_updated.updated_at_ts, 1020);
    assert_eq!(parent_updated.note, "Updated note");

    // Exact match wins over parent match
    let resolved_sub = resolve_domain_policy_for_sender(&conn, "deals@promo.partner.com")
        .unwrap()
        .unwrap();
    assert_eq!(resolved_sub.domain, "promo.partner.com");
    assert_eq!(resolved_sub.level, DomainTrustLevel::Blocked);

    let resolved_parent = resolve_domain_policy_for_sender(&conn, "billing@eu.partner.com")
        .unwrap()
        .unwrap();
    assert_eq!(resolved_parent.domain, "partner.com");
    assert_eq!(resolved_parent.level, DomainTrustLevel::Trusted);

    // Invalid domain and bare public suffixes rejected
    assert!(
        upsert_domain_policy(
            &mut conn,
            "*.evil.com",
            DomainTrustLevel::Blocked,
            Some(""),
            1030
        )
        .is_err()
    );
    assert!(
        upsert_domain_policy(&mut conn, "co.uk", DomainTrustLevel::Blocked, None, 1031).is_err()
    );

    // Filter listing
    let all = list_domain_policies(&conn, None).unwrap();
    assert_eq!(all.len(), 2);
    let blocked_only = list_domain_policies(&conn, Some(DomainTrustLevel::Blocked)).unwrap();
    assert_eq!(blocked_only.len(), 1);
    assert_eq!(blocked_only[0].domain, "promo.partner.com");

    // Record tracker telemetry and verify deterministic top_tracker_hosts ordering
    record_message_tracker_stats(
        &mut conn,
        "acc:INBOX:1",
        "acc",
        3,
        &["pixel.mailtrack.io".to_owned()],
        2000,
    )
    .unwrap();
    record_message_tracker_stats(
        &mut conn,
        "acc:INBOX:2",
        "acc",
        2,
        &["open.hubspot.net".to_owned(), "a.tracker.net".to_owned()],
        2010,
    )
    .unwrap();
    record_message_tracker_stats(&mut conn, "acc:INBOX:3", "acc", 0, &[], 2020).unwrap();

    let stats = get_privacy_shield_stats(&conn, 5).unwrap();
    assert_eq!(stats.total_trackers_blocked, 5);
    assert_eq!(stats.messages_scanned, 3);
    assert_eq!(stats.messages_with_trackers, 2);
    assert_eq!(stats.trusted_policy_count, 1);
    assert_eq!(stats.blocked_policy_count, 1);
    assert_eq!(stats.suspicious_policy_count, 0);
    assert_eq!(stats.top_tracker_hosts.len(), 3);
    assert_eq!(stats.top_tracker_hosts[0].host, "pixel.mailtrack.io");
    assert_eq!(stats.top_tracker_hosts[0].blocked_count, 3);
    // Tie-breaker: host ascending ("a.tracker.net" before "open.hubspot.net")
    assert_eq!(stats.top_tracker_hosts[1].host, "a.tracker.net");
    assert_eq!(stats.top_tracker_hosts[2].host, "open.hubspot.net");

    // Delete policy
    assert!(delete_domain_policy(&mut conn, "promo.partner.com").unwrap());
    assert!(!delete_domain_policy(&mut conn, "promo.partner.com").unwrap());
}

#[test]
fn upsert_message_propagates_domain_policy_sqlite_error() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    let make_input = |uid: u32, from_addr: &str| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<policy-err-{uid}@example.com>")),
        thread_id: format!("thread-policy-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: "Policy test".to_owned(),
        from_name: Some("Sender".to_owned()),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "me@example.com")],
        cc: vec![],
        date_ts: 1_735_276_800,
        snippet: "Hello".to_owned(),
        text_body: "Hello world".to_owned(),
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
        raw_size: 128,
    };

    // Invalid sender domain still returns Ok(None) from resolve_domain_policy_for_sender
    upsert_message(&mut conn, &make_input(1, "not-a-valid-domain")).unwrap();

    // Simulate a SQLite error inside resolve_domain_policy_for_sender by dropping domain_policies
    conn.execute("DROP TABLE domain_policies", []).unwrap();
    let err = upsert_message(&mut conn, &make_input(2, "alice@partner.com")).unwrap_err();
    assert!(
        matches!(err, crate::StoreError::Sqlite(_)),
        "expected SQLite error propagation, got: {err:?}"
    );
}
