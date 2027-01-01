use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::{Connection, params};

#[tokio::test]
async fn custom_labels_schema_v7_crud_hydration_search_and_cascade() {
    // 1. Schema v7 idempotency on raw connection
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    let max_version: i64 = conn
        .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
        .unwrap();
    assert!(max_version >= 7);

    let acct = AccountId::new("work");
    upsert_account(&mut conn, &sample_account()).unwrap();

    let mk_msg = |uid: u32, thread_id: &str, subject: &str, is_read: bool| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: acct.clone(),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<lbl-{uid}@example.com>")),
        thread_id: thread_id.to_owned(),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Alice".to_owned()),
        from_addr: "alice@example.com".to_owned(),
        to: vec![EmailAddress::new(None, "me@example.com")],
        cc: vec![],
        date_ts: 1_767_000_000 + (uid as i64) * 60,
        snippet: format!("Snippet for {subject}"),
        text_body: format!("Body text for {subject}"),
        html_body: None,
        attachments: vec![],
        is_read,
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
    };

    let m1 = MessageId::new("work:INBOX:1");
    let m2 = MessageId::new("work:INBOX:2");
    let m3 = MessageId::new("work:INBOX:3");
    upsert_message(&mut conn, &mk_msg(1, "thread-a", "Q4 Launch Plan", false)).unwrap();
    upsert_message(
        &mut conn,
        &mk_msg(2, "thread-a", "Re: Q4 Launch Plan", true),
    )
    .unwrap();
    upsert_message(
        &mut conn,
        &mk_msg(3, "thread-b", "Quarterly Invoice", false),
    )
    .unwrap();

    // 2. CRUD: create with auto-UUID, ordering, update preserving created_at_ts
    let l_launch = upsert_label(
        &mut conn,
        &MailLabel {
            id: String::new(),
            name: "  Q4 Launch  ".to_owned(),
            color: "TEAL".to_owned(),
            position: 2,
            message_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        1_767_001_000,
    )
    .unwrap();
    assert!(!l_launch.id.is_empty());
    assert_eq!(l_launch.name, "Q4 Launch");
    assert_eq!(l_launch.color, "teal");
    assert_eq!(l_launch.created_at_ts, 1_767_001_000);

    let l_finance = upsert_label(
        &mut conn,
        &MailLabel {
            id: "lbl-finance".to_owned(),
            name: "Finance".to_owned(),
            color: "invalid-color".to_owned(),
            position: 1,
            message_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        1_767_001_100,
    )
    .unwrap();
    assert_eq!(l_finance.id, "lbl-finance");
    assert_eq!(l_finance.color, "indigo");

    // Duplicate name (case-insensitive) owned by another label fails
    let dup_err = upsert_label(
        &mut conn,
        &MailLabel {
            id: String::new(),
            name: "finance".to_owned(),
            color: "amber".to_owned(),
            position: 3,
            message_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        1_767_001_200,
    );
    assert!(matches!(dup_err, Err(StoreError::InvalidState(_))));

    // Updating existing label preserves created_at_ts and allows re-casing its own name
    let l_finance_updated = upsert_label(
        &mut conn,
        &MailLabel {
            id: "lbl-finance".to_owned(),
            name: "FINANCE".to_owned(),
            color: "amber".to_owned(),
            position: 1,
            message_count: 0,
            created_at_ts: 0,
            updated_at_ts: 0,
        },
        1_767_002_000,
    )
    .unwrap();
    assert_eq!(l_finance_updated.created_at_ts, 1_767_001_100);
    assert_eq!(l_finance_updated.updated_at_ts, 1_767_002_000);
    assert_eq!(l_finance_updated.color, "amber");

    // Ordering: position ASC (Finance pos 1 before Q4 Launch pos 2)
    let listed = list_labels(&mut conn).unwrap();
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].id, "lbl-finance");
    assert_eq!(listed[1].id, l_launch.id);

    // 3. set_message_labels: atomic replace, ignores nonexistent label ID, errors on unknown msg
    let missing_msg = set_message_labels(
        &mut conn,
        &MessageId::new("work:INBOX:999"),
        std::slice::from_ref(&l_launch.id),
        1_767_003_000,
    );
    assert!(matches!(missing_msg, Err(StoreError::NotFound(_))));

    let m1_labels = set_message_labels(
        &mut conn,
        &m1,
        &[
            l_launch.id.clone(),
            "lbl-finance".to_owned(),
            "nonexistent-label".to_owned(),
        ],
        1_767_003_000,
    )
    .unwrap();
    assert_eq!(m1_labels.len(), 2);
    assert_eq!(m1_labels[0].id, "lbl-finance");
    assert_eq!(m1_labels[1].id, l_launch.id);

    // 4. batch_set_message_labels: add and remove
    let added_count = batch_set_message_labels(
        &mut conn,
        &[m2.clone(), m3.clone()],
        std::slice::from_ref(&l_launch.id),
        &[],
        1_767_003_100,
    )
    .unwrap();
    assert_eq!(added_count, 2);

    // Re-adding same label is idempotent -> 0 affected
    let readd_count = batch_set_message_labels(
        &mut conn,
        std::slice::from_ref(&m2),
        std::slice::from_ref(&l_launch.id),
        &[],
        1_767_003_200,
    )
    .unwrap();
    assert_eq!(readd_count, 0);

    // Swap on m3: remove Q4 Launch, add Finance
    let swapped = batch_set_message_labels(
        &mut conn,
        std::slice::from_ref(&m3),
        &["lbl-finance".to_owned()],
        std::slice::from_ref(&l_launch.id),
        1_767_003_300,
    )
    .unwrap();
    assert_eq!(swapped, 1);

    // Verify counts in list_labels (Finance: m1, m3 -> 2; Q4 Launch: m1, m2 -> 2)
    let listed_counts = list_labels(&mut conn).unwrap();
    assert_eq!(listed_counts[0].message_count, 2);
    assert_eq!(listed_counts[1].message_count, 2);

    // 5. Hydration on list_messages, get_message_summary, get_message_detail, get_thread, search_messages
    let by_label = list_messages(
        &mut conn,
        &ListMessagesQuery {
            smart_folder: None,
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: Some("lbl-finance".to_owned()),
            limit: 20,
            offset: 0,
        },
    )
    .unwrap();
    let by_label_ids: Vec<&str> = by_label.iter().map(|m| m.id.as_str()).collect();
    assert_eq!(by_label_ids, vec!["work:INBOX:3", "work:INBOX:1"]);
    assert_eq!(by_label[1].labels.len(), 2);

    let sum_m1 = get_message_summary(&mut conn, &m1).unwrap();
    assert_eq!(sum_m1.labels.len(), 2);

    let det_m1 = get_message_detail(&mut conn, &m1, false, true).unwrap();
    assert_eq!(det_m1.summary.labels.len(), 2);

    let thread_a = get_thread(&mut conn, &m1).unwrap();
    assert_eq!(thread_a.len(), 2);
    assert_eq!(thread_a[0].labels.len(), 2);
    assert_eq!(thread_a[1].labels.len(), 1);
    assert_eq!(thread_a[1].labels[0].id, l_launch.id);

    // 6. search_messages with `label:` (multi-word, combined with `is:unread`, and by label ID)
    let search_multi =
        search_messages(&mut conn, r#"label:"q4 launch" is:unread"#, None, 20).unwrap();
    assert_eq!(search_multi.len(), 1);
    assert_eq!(search_multi[0].id, m1);
    assert_eq!(search_multi[0].labels.len(), 2);

    let search_by_id = search_messages(&mut conn, "label:lbl-finance", None, 20).unwrap();
    assert_eq!(search_by_id.len(), 2);

    let search_both =
        search_messages(&mut conn, r#"label:finance label:"Q4 Launch""#, None, 20).unwrap();
    assert_eq!(search_both.len(), 1);
    assert_eq!(search_both[0].id, m1);

    // 6b. Moving a labeled message to Trash excludes it from list_labels count & list_messages(label_id)
    conn.execute(
        "UPDATE messages SET folder_path = 'Trash' WHERE id = ?1",
        params![m3.as_str()],
    )
    .unwrap();
    let counts_after_trash = list_labels(&mut conn).unwrap();
    assert_eq!(counts_after_trash[0].message_count, 1); // Finance: m1 only (m3 is in Trash)
    let by_label_after_trash = list_messages(
        &mut conn,
        &ListMessagesQuery {
            smart_folder: None,
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: Some("lbl-finance".to_owned()),
            limit: 20,
            offset: 0,
        },
    )
    .unwrap();
    let by_label_after_trash_ids: Vec<&str> =
        by_label_after_trash.iter().map(|m| m.id.as_str()).collect();
    assert_eq!(by_label_after_trash_ids, vec!["work:INBOX:1"]);

    // 7. ON DELETE CASCADE on delete_message and delete_label
    delete_message(&mut conn, &m3).unwrap();
    let orphan_after_msg: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM message_labels WHERE message_id = ?1",
            params![m3.as_str()],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(orphan_after_msg, 0);
    let counts_after_msg = list_labels(&mut conn).unwrap();
    assert_eq!(counts_after_msg[0].message_count, 1); // Finance now only on m1

    assert!(delete_label(&mut conn, &l_launch.id).unwrap());
    assert!(!delete_label(&mut conn, &l_launch.id).unwrap());
    let orphan_after_lbl: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM message_labels WHERE label_id = ?1",
            params![&l_launch.id],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(orphan_after_lbl, 0);
    let m1_after_del = get_message_summary(&mut conn, &m1).unwrap();
    assert_eq!(m1_after_del.labels.len(), 1);
    assert_eq!(m1_after_del.labels[0].id, "lbl-finance");
}

#[tokio::test]
async fn unicode_label_folding_and_ensure_label_by_name() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    let acct = AccountId::new("work");
    let msg_id = MessageId::new("work:INBOX:10");
    upsert_message(
        &mut conn,
        &UpsertMessageInput {
            id: msg_id.clone(),
            account_id: acct.clone(),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(10),
            message_id_header: Some("<uni-10@example.com>".to_owned()),
            thread_id: "thread-uni".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Réunion Équipe".to_owned(),
            from_name: Some("Claire".to_owned()),
            from_addr: "claire@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "me@example.com")],
            cc: vec![],
            date_ts: 1_767_100_000,
            snippet: "Agenda".to_owned(),
            text_body: "Agenda details".to_owned(),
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
        },
    )
    .unwrap();

    // Create "Équipe" with explicit color "teal"
    let equipe = upsert_label(
        &mut conn,
        &MailLabel {
            id: "lbl-equipe".to_owned(),
            name: "Équipe".to_owned(),
            color: "teal".to_owned(),
            position: 3,
            message_count: 0,
            created_at_ts: 1_767_100_000,
            updated_at_ts: 1_767_100_000,
        },
        1_767_100_000,
    )
    .unwrap();

    // Unicode duplicate rejection: "équipe" must be rejected!
    let dup_err = upsert_label(
        &mut conn,
        &MailLabel {
            id: String::new(),
            name: "équipe".to_owned(),
            color: "red".to_owned(),
            position: 0,
            message_count: 0,
            created_at_ts: 1_767_100_010,
            updated_at_ts: 1_767_100_010,
        },
        1_767_100_010,
    );
    assert!(
        dup_err.is_err(),
        "lowercase Unicode duplicate must be rejected"
    );

    // Attach "Équipe" to message and search with lowercase "label:équipe"
    set_message_labels(
        &mut conn,
        &msg_id,
        std::slice::from_ref(&equipe.id),
        1_767_100_020,
    )
    .unwrap();
    let found = search_messages(&mut conn, "label:équipe", None, 20).unwrap();
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].id, msg_id);

    // ensure_label_by_name reuses existing Unicode label preserving color & position
    let reused = ensure_label_by_name(&mut conn, "équipe", 1_767_100_030).unwrap();
    assert_eq!(reused.id, equipe.id);
    assert_eq!(reused.name, "Équipe");
    assert_eq!(reused.color, "teal");
    assert_eq!(reused.position, 3);

    // ensure_label_by_name creates a new label with deterministic preset color
    let created_a = ensure_label_by_name(&mut conn, "重要项目", 1_767_100_040).unwrap();
    assert_eq!(created_a.name, "重要项目");
    assert!(plume_core::LABEL_PRESET_COLORS.contains(&created_a.color.as_str()));
    let created_again = ensure_label_by_name(&mut conn, "重要项目", 1_767_100_050).unwrap();
    assert_eq!(created_again.id, created_a.id);
    assert_eq!(created_again.color, created_a.color);
}

#[tokio::test]
async fn schema_v8_muted_threads_crud_hydration_and_search() {
    let conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    let max_version: i64 = conn
        .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
        .unwrap();
    assert!(max_version >= 8);

    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let acct = AccountId::new("work");
    let mk_msg = |uid: u32, thread_id: &str, subject: &str, is_read: bool| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: acct.clone(),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<mute-{uid}@example.com>")),
        thread_id: thread_id.to_owned(),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Noisy Group".to_owned()),
        from_addr: "group@example.com".to_owned(),
        to: vec![EmailAddress::new(None, "me@example.com")],
        cc: vec![],
        date_ts: 1_767_200_000 + (uid as i64) * 60,
        snippet: format!("Snippet {subject}"),
        text_body: format!("Body {subject}"),
        html_body: None,
        attachments: vec![],
        is_read,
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

    let m1 = MessageId::new("work:INBOX:1");
    let m2 = MessageId::new("work:INBOX:2");
    let m3 = MessageId::new("work:INBOX:3");
    let mut m1_input = mk_msg(1, "thread-noisy", "All-hands CC", false);
    m1_input.needs_reply = true;
    store.upsert_message(m1_input).await.unwrap();
    let mut m2_input = mk_msg(2, "thread-noisy", "Re: All-hands CC", true);
    m2_input.needs_reply = true;
    store.upsert_message(m2_input).await.unwrap();
    store
        .upsert_message(mk_msg(3, "thread-quiet", "Direct Note", false))
        .await
        .unwrap();

    // Empty thread_id is rejected
    assert!(
        store
            .set_thread_muted("   ".to_owned(), true, 1_767_200_500)
            .await
            .is_err()
    );
    assert!(
        !store
            .is_thread_muted("thread-noisy".to_owned())
            .await
            .unwrap()
    );
    assert!(store.list_muted_threads().await.unwrap().is_empty());

    // Mute thread-noisy: marks existing unread messages read and hydrates is_muted = true
    let muted = store
        .set_thread_muted("thread-noisy".to_owned(), true, 1_767_200_500)
        .await
        .unwrap();
    assert!(muted);
    assert!(
        store
            .is_thread_muted("thread-noisy".to_owned())
            .await
            .unwrap()
    );
    assert_eq!(
        store.list_muted_threads().await.unwrap(),
        vec!["thread-noisy".to_owned()]
    );

    let s1 = store.get_message_summary(m1.clone()).await.unwrap();
    assert!(s1.is_muted);
    assert!(s1.is_read, "muting must mark existing unread messages read");
    assert!(
        !s1.needs_reply,
        "muting must clear needs_reply on existing messages"
    );

    let d2 = store
        .get_message_detail(m2.clone(), false, true)
        .await
        .unwrap();
    assert!(d2.summary.is_muted);
    assert!(d2.summary.is_read);
    assert!(
        !d2.summary.needs_reply,
        "muting must clear needs_reply even on already-read messages"
    );

    let thread = store.get_thread(m1.clone()).await.unwrap();
    assert_eq!(thread.len(), 2);
    assert!(
        thread
            .iter()
            .all(|m| m.is_muted && m.is_read && !m.needs_reply)
    );

    let listed = store
        .list_messages(ListMessagesQuery {
            smart_folder: None,
            account_id: None,
            folder: None,
            unread_only: false,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: 20,
            offset: 0,
        })
        .await
        .unwrap();
    let m3_listed = listed.iter().find(|m| m.id == m3).unwrap();
    assert!(!m3_listed.is_muted);
    assert!(!m3_listed.is_read);

    let profile = store
        .get_sender_profile("group@example.com".to_owned(), 10)
        .await
        .unwrap();
    assert!(
        profile
            .recent_messages
            .iter()
            .find(|m| m.id == m1)
            .unwrap()
            .is_muted
    );

    // Search `is:muted` returns only the muted thread's messages
    let found_muted = store
        .search_messages("is:muted".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(found_muted.len(), 2);
    assert!(
        found_muted
            .iter()
            .all(|m| m.thread_id == "thread-noisy" && m.is_muted)
    );

    // Unmute clears muted state
    let unmuted = store
        .set_thread_muted("thread-noisy".to_owned(), false, 1_767_200_600)
        .await
        .unwrap();
    assert!(!unmuted);
    assert!(
        !store
            .is_thread_muted("thread-noisy".to_owned())
            .await
            .unwrap()
    );
    assert!(store.list_muted_threads().await.unwrap().is_empty());

    let s1_after = store.get_message_summary(m1).await.unwrap();
    assert!(!s1_after.is_muted);

    let found_after_unmute = store
        .search_messages("is:muted".to_owned(), None, 20)
        .await
        .unwrap();
    assert!(found_after_unmute.is_empty());
}

#[tokio::test]
async fn merge_labels_atomic_dedup_keep_sources_and_validation() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    let acct = AccountId::new("work");
    let mk_msg = |uid: u32, subject: &str| UpsertMessageInput {
        id: MessageId::new(format!("work:INBOX:{uid}")),
        account_id: acct.clone(),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<merge-{uid}@example.com>")),
        thread_id: format!("t-merge-{uid}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: Some("Alice".to_owned()),
        from_addr: "alice@example.com".to_owned(),
        to: vec![EmailAddress::new(None, "me@example.com")],
        cc: vec![],
        date_ts: 1_767_300_000 + (uid as i64) * 60,
        snippet: format!("Snippet {subject}"),
        text_body: format!("Body {subject}"),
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

    let m1 = MessageId::new("work:INBOX:1");
    let m2 = MessageId::new("work:INBOX:2");
    let m3 = MessageId::new("work:INBOX:3");
    upsert_message(&mut conn, &mk_msg(1, "Shared")).unwrap();
    upsert_message(&mut conn, &mk_msg(2, "Only A")).unwrap();
    upsert_message(&mut conn, &mk_msg(3, "Only B")).unwrap();

    let mk_label = |id: &str, name: &str, color: &str, pos: i64| MailLabel {
        id: id.to_owned(),
        name: name.to_owned(),
        color: color.to_owned(),
        position: pos,
        message_count: 0,
        created_at_ts: 1_767_300_000,
        updated_at_ts: 1_767_300_000,
    };
    upsert_label(
        &mut conn,
        &mk_label("target", "Client A", "indigo", 0),
        1_767_300_010,
    )
    .unwrap();
    upsert_label(
        &mut conn,
        &mk_label("src-a", "Client-A", "teal", 1),
        1_767_300_020,
    )
    .unwrap();
    upsert_label(
        &mut conn,
        &mk_label("src-b", "client_a", "amber", 2),
        1_767_300_030,
    )
    .unwrap();

    // m1 has BOTH target and src-a (tests INSERT OR IGNORE avoiding PK conflict)
    set_message_labels(
        &mut conn,
        &m1,
        &["target".to_owned(), "src-a".to_owned()],
        1_767_300_040,
    )
    .unwrap();
    set_message_labels(&mut conn, &m2, &["src-a".to_owned()], 1_767_300_050).unwrap();
    set_message_labels(&mut conn, &m3, &["src-b".to_owned()], 1_767_300_060).unwrap();

    // Validation: empty target, empty sources, self-merge, missing target, missing source (no partial delete)
    assert!(matches!(
        merge_labels(&mut conn, &["src-a".to_owned()], "  ", true, 1_767_300_100),
        Err(StoreError::InvalidState(_))
    ));
    assert!(matches!(
        merge_labels(&mut conn, &[], "target", true, 1_767_300_100),
        Err(StoreError::InvalidState(_))
    ));
    assert!(matches!(
        merge_labels(
            &mut conn,
            &["src-a".to_owned(), "target".to_owned()],
            "target",
            true,
            1_767_300_100
        ),
        Err(StoreError::InvalidState(_))
    ));
    assert!(matches!(
        merge_labels(
            &mut conn,
            &["src-a".to_owned()],
            "missing",
            true,
            1_767_300_100
        ),
        Err(StoreError::NotFound(_))
    ));
    assert!(matches!(
        merge_labels(
            &mut conn,
            &["src-a".to_owned(), "missing".to_owned()],
            "target",
            true,
            1_767_300_100
        ),
        Err(StoreError::NotFound(_))
    ));
    // Transaction rolled back: src-a still exists and m2 still lacks target
    assert_eq!(list_labels(&mut conn).unwrap().len(), 3);
    assert_eq!(get_message_summary(&mut conn, &m2).unwrap().labels.len(), 1);
    assert_eq!(
        get_message_summary(&mut conn, &m2).unwrap().labels[0].id,
        "src-a"
    );

    // Non-destructive merge (delete_sources = false) copies src-b -> target without deleting src-b
    let (merged_keep, migrated_keep, target_after_keep, all_keep) = merge_labels(
        &mut conn,
        &["src-b".to_owned()],
        "target",
        false,
        1_767_300_200,
    )
    .unwrap();
    assert_eq!(merged_keep, 1);
    assert_eq!(migrated_keep, 1);
    assert_eq!(target_after_keep.id, "target");
    assert_eq!(target_after_keep.message_count, 2); // m1, m3
    assert_eq!(all_keep.len(), 3);
    assert_eq!(
        all_keep
            .iter()
            .find(|l| l.id == "src-b")
            .unwrap()
            .message_count,
        1
    );

    // Destructive multi-source merge with duplicate source id in request
    let (merged_del, migrated_del, target_final, all_final) = merge_labels(
        &mut conn,
        &["src-a".to_owned(), "src-a".to_owned(), "src-b".to_owned()],
        "target",
        true,
        1_767_300_300,
    )
    .unwrap();
    assert_eq!(merged_del, 2);
    // m1 already had target, m3 already got target from keep-merge, only m2 is newly linked
    assert_eq!(migrated_del, 1);
    assert_eq!(target_final.message_count, 3);
    assert_eq!(target_final.updated_at_ts, 1_767_300_300);
    assert_eq!(all_final.len(), 1);
    assert_eq!(all_final[0].id, "target");
    for msg in [&m1, &m2, &m3] {
        let lbls = get_message_summary(&mut conn, msg).unwrap().labels;
        assert_eq!(lbls.len(), 1);
        assert_eq!(lbls[0].id, "target");
    }
}

#[tokio::test]
async fn reorder_labels_rewrites_positions_and_appends_omitted() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();

    let mk = |id: &str, name: &str, pos: i64| MailLabel {
        id: id.to_owned(),
        name: name.to_owned(),
        color: "indigo".to_owned(),
        position: pos,
        message_count: 0,
        created_at_ts: 1_767_400_000,
        updated_at_ts: 1_767_400_000,
    };
    upsert_label(&mut conn, &mk("l1", "Alpha", 0), 1_767_400_010).unwrap();
    upsert_label(&mut conn, &mk("l2", "Beta", 1), 1_767_400_020).unwrap();
    upsert_label(&mut conn, &mk("l3", "Gamma", 2), 1_767_400_030).unwrap();
    upsert_label(&mut conn, &mk("l4", "Delta", 3), 1_767_400_040).unwrap();

    // Only specify l3, unknown, duplicate l3, l1 -> omitted l2, l4 must follow in prior order
    let reordered = reorder_labels(
        &mut conn,
        &[
            "l3".to_owned(),
            "does-not-exist".to_owned(),
            "l3".to_owned(),
            "l1".to_owned(),
        ],
        1_767_400_100,
    )
    .unwrap();
    let ids: Vec<&str> = reordered.iter().map(|l| l.id.as_str()).collect();
    let positions: Vec<i64> = reordered.iter().map(|l| l.position).collect();
    assert_eq!(ids, vec!["l3", "l1", "l2", "l4"]);
    assert_eq!(positions, vec![0, 1, 2, 3]);

    // Empty reorder preserves existing order and normalizes positions cleanly
    let unchanged = reorder_labels(&mut conn, &[], 1_767_400_200).unwrap();
    let unchanged_ids: Vec<&str> = unchanged.iter().map(|l| l.id.as_str()).collect();
    assert_eq!(unchanged_ids, vec!["l3", "l1", "l2", "l4"]);
}
