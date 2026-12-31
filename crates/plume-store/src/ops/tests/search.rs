use super::{personal_account, sample_account};
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::params;

#[tokio::test]
async fn structured_search_pure_operators_and_date_boundaries() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    // 2026-03-10T00:00:00Z = 1_773_100_800
    // 2026-03-10T23:59:59Z = 1_773_187_199
    let msg_start_boundary = MessageId::new("work:INBOX:901");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_start_boundary.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(901),
            message_id_header: Some("<s-901@github.com>".to_owned()),
            thread_id: "t-901".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "PR review requested".to_owned(),
            from_name: Some("GitHub".to_owned()),
            from_addr: "notifications@github.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Alice".to_owned()),
                "alice@example.com",
            )],
            cc: vec![],
            date_ts: 1_773_100_800, // exactly 2026-03-10 00:00:00 UTC
            snippet: "Please review PR #42".to_owned(),
            text_body: "Please review PR #42".to_owned(),
            html_body: None,
            attachments: vec![AttachmentMeta {
                part_id: "1".to_owned(),
                filename: "patch.diff".to_owned(),
                content_type: "text/plain".to_owned(),
                size_bytes: 512,
                content_id: None,
                is_inline: false,
            }],
            is_read: false,
            is_starred: true,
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
        })
        .await
        .unwrap();

    let msg_before_boundary = MessageId::new("work:INBOX:902");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_before_boundary.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(902),
            message_id_header: Some("<s-902@shop.io>".to_owned()),
            thread_id: "t-902".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Weekend Flash Sale 50% off".to_owned(),
            from_name: Some("Cloud Weekly".to_owned()),
            from_addr: "deals@shop.io".to_owned(),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            cc: vec![],
            date_ts: 1_773_100_799, // 2026-03-09 23:59:59 UTC (1s before Mar 10)
            snippet: "Limited time discount".to_owned(),
            text_body: "Limited time discount".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: Some("https://shop.io/unsub".to_owned()),
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 256,
        })
        .await
        .unwrap();

    // Force category on msg_before_boundary to Promotions explicitly
    store
        .set_message_category(
            msg_before_boundary.clone(),
            MailCategory::Promotions,
            "manual".to_owned(),
            false,
            1_773_100_900,
        )
        .await
        .unwrap();

    let msg_after_boundary = MessageId::new("work:INBOX:903");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_after_boundary.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(903),
            message_id_header: Some("<s-903@github.com>".to_owned()),
            thread_id: "t-903".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Late night deploy".to_owned(),
            from_name: Some("GitHub".to_owned()),
            from_addr: "notifications@github.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_773_187_200, // 2026-03-11 00:00:00 UTC (1s after Mar 10 23:59:59)
            snippet: "Deploy succeeded".to_owned(),
            text_body: "Deploy succeeded".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: true,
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
            raw_size: 200,
        })
        .await
        .unwrap();

    // Pure structured: has:attachment + is:unread + is:starred + from:github
    let hits = store
        .search_messages(
            "from:github has:attachment is:unread is:starred".to_owned(),
            None,
            20,
        )
        .await
        .unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].id, msg_start_boundary);

    // Inclusive UTC single-day window: after:2026-03-10 before:2026-03-10
    let day_hits = store
        .search_messages("after:2026-03-10 before:2026-03-10".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(day_hits.len(), 1);
    assert_eq!(day_hits[0].id, msg_start_boundary);

    // Quoted from + to + category + is:read
    let promo_hits = store
        .search_messages(
            r#"from:"Cloud Weekly" to:bob@example.com category:promotions is:read"#.to_owned(),
            None,
            20,
        )
        .await
        .unwrap();
    assert_eq!(promo_hits.len(), 1);
    assert_eq!(promo_hits[0].id, msg_before_boundary);
}

#[tokio::test]
async fn structured_search_account_resolution_and_intersection() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();
    store.upsert_account(personal_account()).await.unwrap();

    let work_msg = MessageId::new("work:INBOX:910");
    store
        .upsert_message(UpsertMessageInput {
            id: work_msg.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(910),
            message_id_header: None,
            thread_id: "t-910".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Quarterly roadmap".to_owned(),
            from_name: Some("Boss".to_owned()),
            from_addr: "boss@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_773_200_000,
            snippet: "Q2 priorities".to_owned(),
            text_body: "Q2 priorities".to_owned(),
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
            raw_size: 120,
        })
        .await
        .unwrap();

    let personal_msg = MessageId::new("personal:INBOX:911");
    store
        .upsert_message(UpsertMessageInput {
            id: personal_msg.clone(),
            account_id: AccountId::new("personal"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(911),
            message_id_header: None,
            thread_id: "t-911".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Flight confirmation".to_owned(),
            from_name: Some("Airline".to_owned()),
            from_addr: "booking@airline.com".to_owned(),
            to: vec![EmailAddress::new(None, "me.personal@gmail.com")],
            cc: vec![],
            date_ts: 1_773_200_100,
            snippet: "Your boarding pass".to_owned(),
            text_body: "Your boarding pass".to_owned(),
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
            raw_size: 120,
        })
        .await
        .unwrap();

    // By exact ID
    let by_id = store
        .search_messages("account:personal".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(by_id.len(), 1);
    assert_eq!(by_id[0].id, personal_msg);

    // By case-insensitive display name
    let by_name = store
        .search_messages(r#"account:"personal gmail""#.to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(by_name.len(), 1);
    assert_eq!(by_name[0].id, personal_msg);

    // By case-insensitive email address
    let by_email = store
        .search_messages("account:ME.PERSONAL@GMAIL.COM".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(by_email.len(), 1);
    assert_eq!(by_email[0].id, personal_msg);

    // Unknown account returns empty Vec (never leaks)
    let unknown = store
        .search_messages("account:does-not-exist".to_owned(), None, 20)
        .await
        .unwrap();
    assert!(unknown.is_empty());

    // Intersection with explicit account_id: disjoint -> empty
    let disjoint = store
        .search_messages(
            r#"account:"Personal Gmail""#.to_owned(),
            Some(AccountId::new("work")),
            20,
        )
        .await
        .unwrap();
    assert!(disjoint.is_empty());

    // Intersection with explicit account_id: matching -> returns message
    let matched = store
        .search_messages(
            r#"account:"Personal Gmail""#.to_owned(),
            Some(AccountId::new("personal")),
            20,
        )
        .await
        .unwrap();
    assert_eq!(matched.len(), 1);
    assert_eq!(matched[0].id, personal_msg);
}

#[tokio::test]
async fn structured_search_combined_fts5_short_like_and_wildcard_escaping() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let msg_stripe = MessageId::new("work:INBOX:920");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_stripe.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(920),
            message_id_header: None,
            thread_id: "t-920".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Stripe 发票 receipt for SQLite WAL cluster".to_owned(),
            from_name: Some("Stripe Billing".to_owned()),
            from_addr: "billing@stripe.com".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_773_300_000,
            snippet: "Your monthly 发票 is attached".to_owned(),
            text_body: "Detailed invoice body mentioning SQLite WAL storage.".to_owned(),
            html_body: None,
            attachments: vec![AttachmentMeta {
                part_id: "1".to_owned(),
                filename: "invoice.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 1024,
                content_id: None,
                is_inline: false,
            }],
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
            raw_size: 1024,
        })
        .await
        .unwrap();

    let msg_literal_wildcards = MessageId::new("work:INBOX:921");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_literal_wildcards.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(921),
            message_id_header: None,
            thread_id: "t-921".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Special %_\\ token".to_owned(),
            from_name: Some("Promo_Team".to_owned()),
            from_addr: "promo_team@shop.io".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_773_300_100,
            snippet: "Contains %_ literally".to_owned(),
            text_body: "Contains %_ literally".to_owned(),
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
            raw_size: 200,
        })
        .await
        .unwrap();

    let msg_decoy = MessageId::new("work:INBOX:922");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_decoy.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(922),
            message_id_header: None,
            thread_id: "t-922".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Special XXZ token".to_owned(),
            from_name: Some("PromoXTeam".to_owned()),
            from_addr: "promoxteam@shop.io".to_owned(),
            to: vec![EmailAddress::new(None, "alice@example.com")],
            cc: vec![],
            date_ts: 1_773_300_200,
            snippet: "Contains XX literally".to_owned(),
            text_body: "Contains XX literally".to_owned(),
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
            raw_size: 200,
        })
        .await
        .unwrap();

    // Combined: structured + multi-term FTS5 (>= 3 chars) + short CJK LIKE (2 chars)
    let combined = store
        .search_messages(
            r#"from:stripe has:attachment "SQLite WAL" receipt 发票"#.to_owned(),
            None,
            20,
        )
        .await
        .unwrap();
    assert_eq!(combined.len(), 1);
    assert_eq!(combined[0].id, msg_stripe);

    // Short 2-char LIKE wildcard escaping: "%_" must match only literal "%_", not "XX"
    let escaped_short = store
        .search_messages("%_".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(escaped_short.len(), 1);
    assert_eq!(escaped_short[0].id, msg_literal_wildcards);

    // Operator LIKE wildcard escaping: "from:promo_team" must NOT match "promoxteam"
    let escaped_from = store
        .search_messages("from:promo_team".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(escaped_from.len(), 1);
    assert_eq!(escaped_from[0].id, msg_literal_wildcards);
}

#[tokio::test]
async fn structured_search_to_json_no_key_false_positives_and_matches_cc() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let msg_id = MessageId::new("work:INBOX:930");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(930),
            message_id_header: None,
            thread_id: "t-930".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Design review".to_owned(),
            from_name: Some("Alice".to_owned()),
            from_addr: "alice@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![EmailAddress::new(
                Some("Charlie CC".to_owned()),
                "charlie@example.com",
            )],
            date_ts: 1_773_400_000,
            snippet: "Please review".to_owned(),
            text_body: "Please review".to_owned(),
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
            raw_size: 120,
        })
        .await
        .unwrap();

    // JSON field names and null values must NOT false-match unrelated emails
    for bogus in ["to:name", "to:address", "to:null"] {
        let hits = store
            .search_messages(bogus.to_owned(), None, 20)
            .await
            .unwrap();
        assert!(
            hits.is_empty(),
            "expected no matches for `{bogus}`, got {}",
            hits.len()
        );
    }

    // Real to and cc values must match
    let by_to = store
        .search_messages("to:bob@example.com".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(by_to.len(), 1);
    assert_eq!(by_to[0].id, msg_id);

    let by_cc_name = store
        .search_messages(r#"to:"charlie cc""#.to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(by_cc_name.len(), 1);
    assert_eq!(by_cc_name[0].id, msg_id);

    let by_cc_addr = store
        .search_messages("to:CHARLIE@example.com".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(by_cc_addr.len(), 1);
    assert_eq!(by_cc_addr[0].id, msg_id);
}

#[tokio::test]
async fn structured_search_non_ascii_uppercase_account_id_and_short_body_cjk() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let msg_id = MessageId::new("work:INBOX:931");
    store
        .upsert_message(UpsertMessageInput {
            id: msg_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(931),
            message_id_header: None,
            thread_id: "t-931".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Quarterly report".to_owned(),
            from_name: Some("Émilie Laurent".to_owned()),
            from_addr: "emilie@paris.fr".to_owned(),
            to: vec![EmailAddress::new(
                Some("François".to_owned()),
                "francois@lyon.fr",
            )],
            cc: vec![],
            date_ts: 1_773_400_100,
            snippet: "Summary attached".to_owned(),
            text_body: "Detailed 税务 compliance checklist inside.".to_owned(),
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
            raw_size: 180,
        })
        .await
        .unwrap();

    // Non-ASCII uppercase must match SQLite ASCII lower() reliably
    let from_non_ascii = store
        .search_messages("from:Émilie".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(from_non_ascii.len(), 1);
    assert_eq!(from_non_ascii[0].id, msg_id);

    let to_non_ascii = store
        .search_messages("to:François".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(to_non_ascii.len(), 1);
    assert_eq!(to_non_ascii[0].id, msg_id);

    // Case-insensitive account ID
    let acct_upper = store
        .search_messages("account:WORK".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(acct_upper.len(), 1);
    assert_eq!(acct_upper[0].id, msg_id);

    // 2-char CJK term appearing ONLY in text_body (not subject or snippet)
    let body_cjk = store
        .search_messages("税务".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(body_cjk.len(), 1);
    assert_eq!(body_cjk[0].id, msg_id);
}

#[tokio::test]
async fn search_from_unicode_case_folding_matches_accented_sender_name() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let acct = AccountId::new("work");
    store
        .upsert_message(UpsertMessageInput {
            id: MessageId::new("work:INBOX:701"),
            account_id: acct.clone(),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(701),
            message_id_header: Some("<uni-701@example.com>".to_owned()),
            thread_id: "thread-uni-701".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Bonjour".to_owned(),
            from_name: Some("Équipe Produit".to_owned()),
            from_addr: "team@example.com".to_owned(),
            to: vec![EmailAddress::new(
                Some("Élodie".to_owned()),
                "elodie@example.com",
            )],
            cc: vec![],
            date_ts: 1_767_300_000,
            snippet: "Mise à jour".to_owned(),
            text_body: "Bonjour".to_owned(),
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
        })
        .await
        .unwrap();

    let found_from = store
        .search_messages("from:équipe".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(found_from.len(), 1);
    assert_eq!(found_from[0].id, MessageId::new("work:INBOX:701"));

    let found_to = store
        .search_messages("to:élodie".to_owned(), None, 20)
        .await
        .unwrap();
    assert_eq!(found_to.len(), 1);
    assert_eq!(found_to[0].id, MessageId::new("work:INBOX:701"));
}

#[test]
fn schema_cleanup_and_queries_exclude_gmail_emoji_reaction_metadata() {
    let mut conn = rusqlite::Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();
    let msg_id = MessageId::new("work:INBOX:1412");

    // Simulate a legacy DB that already indexed a Gmail emoji reaction as attachment.bin
    upsert_message(
        &mut conn,
        &UpsertMessageInput {
            id: msg_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(1412),
            message_id_header: Some("<react-1412@mail.gmail.com>".to_owned()),
            thread_id: "thread-react".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Re: 今天你还好吗".to_owned(),
            from_name: Some("xueping cen".to_owned()),
            from_addr: "cenxueping1998@gmail.com".to_owned(),
            to: vec![EmailAddress::new(None, "me@example.com")],
            cc: vec![],
            date_ts: 1_767_000_000,
            snippet: "👍".to_owned(),
            text_body: "👍".to_owned(),
            html_body: None,
            is_read: true,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            attachments: vec![AttachmentMeta {
                part_id: "0".to_owned(),
                filename: "attachment.bin".to_owned(),
                content_type: "text/vnd.google.email-reaction+json".to_owned(),
                size_bytes: 40,
                content_id: None,
                is_inline: false,
            }],
            is_automated: false,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 400,
        },
    )
    .unwrap();

    // New upsert already skips indexing it AND get_message_detail filters it out
    let listed = list_attachments(&mut conn, &ListAttachmentsQuery::default()).unwrap();
    assert!(listed.is_empty());
    let detail = get_message_detail(&mut conn, &msg_id, false, true).unwrap();
    assert!(detail.attachments.is_empty());

    // Simulate legacy dirty row already sitting in message_attachments before upgrade
    conn.execute(
        "INSERT INTO message_attachments (
            message_id, account_id, part_id, filename, content_type, size_bytes,
            category, is_inline, sender_name, sender_addr, subject, message_date_ts
         ) VALUES (?1, 'work', '0', 'attachment.bin', 'text/vnd.google.email-reaction+json', 40, 'documents', 0, 'xueping', 'cen@gmail.com', 'Re: hi', 1767000000)",
        params![msg_id.as_str()],
    )
    .unwrap();
    conn.execute(
        "UPDATE messages SET has_attachments = 1 WHERE id = ?1",
        params![msg_id.as_str()],
    )
    .unwrap();

    // Re-running initialize_schema purges the dirty row and clears has_attachments = 0
    crate::schema::initialize_schema(&conn).unwrap();
    let remaining: i64 = conn
        .query_row("SELECT COUNT(*) FROM message_attachments", [], |r| r.get(0))
        .unwrap();
    assert_eq!(remaining, 0);
    let summary = get_message_summary(&mut conn, &msg_id).unwrap();
    assert!(!summary.has_attachments);
}
