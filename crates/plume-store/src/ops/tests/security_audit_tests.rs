use super::{personal_account, sample_account};
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::Connection;

#[allow(clippy::too_many_arguments)]
fn make_audit_msg(
    id: &str,
    account_id: &str,
    folder_path: &str,
    uid: u32,
    subject: &str,
    from_addr: &str,
    date_ts: i64,
    is_draft: bool,
    auth_results: Option<&str>,
    reply_to: Option<&str>,
    html_body: Option<&str>,
) -> UpsertMessageInput {
    UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new(account_id),
        folder_path: FolderPath::new(folder_path),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@example.com>")),
        thread_id: format!("t-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Sender".to_owned()),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "alice@example.com")],
        cc: vec![],
        date_ts,
        snippet: "snippet".to_owned(),
        text_body: "body".to_owned(),
        html_body: html_body.map(ToOwned::to_owned),
        attachments: vec![],
        is_read: false,
        is_starred: false,
        is_draft,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: auth_results.map(ToOwned::to_owned),
        reply_to: reply_to.map(ToOwned::to_owned),
        raw_size: 256,
    }
}

#[test]
fn audit_clean_inbox_returns_grade_a_and_tracker_totals() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:1",
            "work",
            "INBOX",
            1,
            "Weekly sync",
            "colleague@partner.com",
            1_773_600_000,
            false,
            Some("mx.google.com; spf=pass; dkim=pass; dmarc=pass"),
            Some("team@partner.com"),
            None,
        ),
    )
    .unwrap();

    record_message_tracker_stats(
        &mut conn,
        "work:INBOX:1",
        "work",
        4,
        &["pixel.tracker.example".to_owned()],
        1_773_600_010,
    )
    .unwrap();

    let report = audit_inbox_security(&conn, None, None, None, 1_773_600_100).unwrap();
    assert_eq!(report.grade, SecurityAuditGrade::A);
    assert_eq!(report.score, 100);
    assert_eq!(report.generated_at_ts, 1_773_600_100);
    assert_eq!(report.summary.scanned_messages, 1);
    assert_eq!(report.summary.high_risk_count, 0);
    assert_eq!(report.summary.caution_count, 0);
    assert_eq!(report.summary.auth_failure_count, 0);
    assert_eq!(report.summary.punycode_count, 0);
    assert_eq!(report.summary.blocked_domain_hits, 0);
    assert_eq!(report.summary.suspicious_domain_hits, 0);
    assert_eq!(report.summary.trackers_blocked, 4);
    assert!(report.findings.is_empty());
}

#[test]
fn audit_detects_auth_failures_punycode_reply_to_and_high_risk_fallback() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    // 1. DMARC + SPF + DKIM fail + Punycode sender
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:10",
            "work",
            "INBOX",
            10,
            "Urgent account notice",
            "security@xn--pypal-4ve.com",
            1_773_600_200,
            false,
            Some("mx.example.com; spf=fail; dkim=fail; dmarc=fail"),
            Some("collect@gmail.com"),
            None,
        ),
    )
    .unwrap();

    // 2. Stored high risk from mismatched HTML link, even with clean auth headers
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:11",
            "work",
            "INBOX",
            11,
            "Invoice link",
            "billing@vendor.example",
            1_773_600_300,
            false,
            Some("mx.example.com; spf=pass; dkim=pass; dmarc=pass"),
            None,
            Some(r#"<a href="https://evil.example/pay">https://vendor.example/pay</a>"#),
        ),
    )
    .unwrap();

    // 3. Draft and Trash messages must be excluded from scan
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:Drafts:12",
            "work",
            "Drafts",
            12,
            "Draft spoof",
            "x@xn--bad-9fa.com",
            1_773_600_400,
            true,
            Some("mx.example.com; dmarc=fail"),
            None,
            None,
        ),
    )
    .unwrap();
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:Trash:13",
            "work",
            "Trash",
            13,
            "Deleted spoof",
            "x@xn--bad-9fa.com",
            1_773_600_500,
            false,
            Some("mx.example.com; dmarc=fail"),
            None,
            None,
        ),
    )
    .unwrap();

    let report = audit_inbox_security(&conn, None, None, None, 1_773_600_999).unwrap();
    assert_eq!(report.summary.scanned_messages, 2);
    assert_eq!(report.summary.high_risk_count, 2);
    assert_eq!(report.summary.caution_count, 0);
    assert_eq!(report.summary.auth_failure_count, 1);
    assert_eq!(report.summary.punycode_count, 1);

    let categories: Vec<&str> = report
        .findings
        .iter()
        .map(|f| f.category.as_str())
        .collect();
    assert!(categories.contains(&"dmarc_fail"));
    assert!(categories.contains(&"spf_fail"));
    assert!(categories.contains(&"dkim_fail"));
    assert!(categories.contains(&"punycode_homograph"));
    assert!(categories.contains(&"reply_to_mismatch"));
    assert!(categories.contains(&"high_risk_message"));

    // High findings must sort before Medium findings; within High, newer date_ts first.
    assert_eq!(report.findings[0].severity, SecurityAuditSeverity::High);
    assert_eq!(
        report.findings[0].message_id.as_deref(),
        Some("work:INBOX:11")
    );
    assert_eq!(report.findings[0].category, "high_risk_message");
    assert!(report.score < 75);
}

#[test]
fn audit_applies_domain_trust_policies_correctly() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    upsert_domain_policy(
        &mut conn,
        "trusted.org",
        DomainTrustLevel::Trusted,
        Some("Internal partner"),
        1_773_500_000,
    )
    .unwrap();
    upsert_domain_policy(
        &mut conn,
        "watch.example",
        DomainTrustLevel::Suspicious,
        Some("Watchlist"),
        1_773_500_000,
    )
    .unwrap();
    upsert_domain_policy(
        &mut conn,
        "blocked.example",
        DomainTrustLevel::Blocked,
        Some("Known phish"),
        1_773_500_000,
    )
    .unwrap();

    // Trusted domain with benign Reply-To mismatch => suppressed
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:20",
            "work",
            "INBOX",
            20,
            "Partner newsletter",
            "news@mail.trusted.org",
            1_773_601_000,
            false,
            Some("mx.example.com; spf=pass; dkim=pass; dmarc=pass"),
            Some("replies@zendesk.com"),
            None,
        ),
    )
    .unwrap();

    // Trusted domain with DMARC fail => NEVER suppressed
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:21",
            "work",
            "INBOX",
            21,
            "Spoofed trusted domain",
            "ceo@trusted.org",
            1_773_601_100,
            false,
            Some("mx.example.com; spf=fail; dmarc=fail"),
            None,
            None,
        ),
    )
    .unwrap();

    // Suspicious domain
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:22",
            "work",
            "INBOX",
            22,
            "Promo offer",
            "deals@watch.example",
            1_773_601_200,
            false,
            Some("mx.example.com; spf=pass; dkim=pass; dmarc=pass"),
            None,
            None,
        ),
    )
    .unwrap();

    // Blocked domain
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "work:INBOX:23",
            "work",
            "INBOX",
            23,
            "Blocked sender",
            "alert@sub.blocked.example",
            1_773_601_300,
            false,
            Some("mx.example.com; spf=pass; dkim=pass; dmarc=pass"),
            None,
            None,
        ),
    )
    .unwrap();

    let report = audit_inbox_security(&conn, None, None, None, 1_773_602_000).unwrap();
    assert_eq!(report.summary.scanned_messages, 4);
    assert_eq!(report.summary.blocked_domain_hits, 1);
    assert_eq!(report.summary.suspicious_domain_hits, 1);
    assert_eq!(report.summary.auth_failure_count, 1);

    // Benign reply-to mismatch on trusted.org (msg 20) must be suppressed
    assert!(
        !report
            .findings
            .iter()
            .any(|f| f.message_id.as_deref() == Some("work:INBOX:20")),
        "Trusted domain should suppress benign reply_to_mismatch"
    );
    // Hard auth failure on trusted.org (msg 21) MUST remain
    assert!(report.findings.iter().any(|f| {
        f.message_id.as_deref() == Some("work:INBOX:21") && f.category == "dmarc_fail"
    }));
    // Suspicious & Blocked findings present with normalized domain
    assert!(report.findings.iter().any(|f| {
        f.message_id.as_deref() == Some("work:INBOX:22")
            && f.category == "domain_suspicious"
            && f.severity == SecurityAuditSeverity::Medium
    }));
    assert!(report.findings.iter().any(|f| {
        f.message_id.as_deref() == Some("work:INBOX:23")
            && f.category == "domain_blocked"
            && f.severity == SecurityAuditSeverity::High
            && f.domain.as_deref() == Some("sub.blocked.example")
    }));
}

#[test]
fn audit_respects_account_filter_and_clamps_limit_and_max_findings() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();
    upsert_account(&mut conn, &personal_account()).unwrap();

    for idx in 1..=5u32 {
        upsert_message(
            &mut conn,
            &make_audit_msg(
                &format!("work:INBOX:{idx}"),
                "work",
                "INBOX",
                idx,
                &format!("Work fail {idx}"),
                "bad@evil.example",
                1_773_610_000 + i64::from(idx),
                false,
                Some("mx.example.com; dmarc=fail"),
                None,
                None,
            ),
        )
        .unwrap();
    }
    upsert_message(
        &mut conn,
        &make_audit_msg(
            "personal:INBOX:1",
            "personal",
            "INBOX",
            1,
            "Personal clean",
            "friend@example.org",
            1_773_610_100,
            false,
            Some("mx.example.com; spf=pass; dkim=pass; dmarc=pass"),
            None,
            None,
        ),
    )
    .unwrap();

    // Limit=0 clamps to 1; max_findings=0 clamps to 1
    assert_eq!(clamp_audit_limit(Some(0)), 1);
    assert_eq!(clamp_audit_limit(Some(9999)), 500);
    assert_eq!(clamp_audit_max_findings(Some(0)), 1);
    assert_eq!(clamp_audit_max_findings(Some(9999)), 100);

    let capped =
        audit_inbox_security(&conn, Some("work"), Some(3), Some(2), 1_773_620_000).unwrap();
    assert_eq!(capped.summary.scanned_messages, 3);
    assert_eq!(capped.findings.len(), 2);
    // Most recent messages scanned first (uid 5, 4, 3)
    assert_eq!(
        capped.findings[0].message_id.as_deref(),
        Some("work:INBOX:5")
    );
    assert_eq!(
        capped.findings[1].message_id.as_deref(),
        Some("work:INBOX:4")
    );

    let personal_only =
        audit_inbox_security(&conn, Some("personal"), None, None, 1_773_620_000).unwrap();
    assert_eq!(personal_only.summary.scanned_messages, 1);
    assert_eq!(personal_only.grade, SecurityAuditGrade::A);
    assert!(personal_only.findings.is_empty());
}
