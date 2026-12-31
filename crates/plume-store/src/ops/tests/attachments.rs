use super::{make_attachment_msg, sample_account};
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::{Connection, params};

#[allow(clippy::too_many_arguments)]
#[tokio::test]
async fn attachments_index_filters_exclusions_pagination_and_resync_preservation() {
    let store = Store::open_in_memory().unwrap();
    let work = sample_account();
    let personal = AccountConfig {
        id: AccountId::new("personal"),
        display_name: "Personal".to_owned(),
        email: EmailAddress::new(Some("Alice P".to_owned()), "alice@personal.example"),
        ..work.clone()
    };
    store.upsert_account(work).await.unwrap();
    store.upsert_account(personal).await.unwrap();

    // Register folders including a localized trash folder with special_use = Trash
    store
        .upsert_folders(
            AccountId::new("work"),
            vec![
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                },
                FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("已删除"),
                    display_name: "Trash".to_owned(),
                    special_use: SpecialUse::Trash,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();

    // Work INBOX msg with PDF + inline logo + escaped-LIKE filename
    store
        .upsert_message(make_attachment_msg(
            "work:INBOX:1",
            "work",
            "INBOX",
            1,
            "Stripe March Invoice",
            Some("Stripe Billing"),
            "billing@stripe.com",
            1_740_000_300,
            false,
            vec![
                AttachmentMeta {
                    part_id: "1.2".to_owned(),
                    filename: "invoice_100%_march.pdf".to_owned(),
                    content_type: "application/pdf".to_owned(),
                    size_bytes: 42_000,
                    content_id: None,
                    is_inline: false,
                },
                AttachmentMeta {
                    part_id: "1.3".to_owned(),
                    filename: "cid_logo.png".to_owned(),
                    content_type: "image/png".to_owned(),
                    size_bytes: 1_200,
                    content_id: Some("logo@stripe".to_owned()),
                    is_inline: true,
                },
            ],
        ))
        .await
        .unwrap();

    // Personal INBOX msg with image + archive
    store
        .upsert_message(make_attachment_msg(
            "personal:INBOX:1",
            "personal",
            "INBOX",
            1,
            "Design Handoff",
            Some("Bob Designer"),
            "bob@studio.io",
            1_740_000_200,
            false,
            vec![
                AttachmentMeta {
                    part_id: "2.1".to_owned(),
                    filename: "mockup.png".to_owned(),
                    content_type: "image/png".to_owned(),
                    size_bytes: 90_000,
                    content_id: None,
                    is_inline: false,
                },
                AttachmentMeta {
                    part_id: "2.2".to_owned(),
                    filename: "assets.zip".to_owned(),
                    content_type: "application/zip".to_owned(),
                    size_bytes: 250_000,
                    content_id: None,
                    is_inline: false,
                },
            ],
        ))
        .await
        .unwrap();

    // Draft message with attachment -> MUST be excluded
    store
        .upsert_message(make_attachment_msg(
            "work:Drafts:1",
            "work",
            "Drafts",
            1,
            "Draft proposal",
            Some("Alice"),
            "alice@example.com",
            1_740_000_400,
            true,
            vec![AttachmentMeta {
                part_id: "3.1".to_owned(),
                filename: "draft.docx".to_owned(),
                content_type:
                    "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                        .to_owned(),
                size_bytes: 12_000,
                content_id: None,
                is_inline: false,
            }],
        ))
        .await
        .unwrap();

    // Trashed message (via folder special_use = 'trash') -> MUST be excluded
    store
        .upsert_message(make_attachment_msg(
            "work:已删除:1",
            "work",
            "已删除",
            1,
            "Old report",
            Some("Carol"),
            "carol@example.com",
            1_740_000_500,
            false,
            vec![AttachmentMeta {
                part_id: "4.1".to_owned(),
                filename: "old_report.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 10_000,
                content_id: None,
                is_inline: false,
            }],
        ))
        .await
        .unwrap();

    // Metadata-only re-sync (empty attachments vec) MUST NOT wipe existing indexed attachments
    store
        .upsert_message(make_attachment_msg(
            "work:INBOX:1",
            "work",
            "INBOX",
            1,
            "Stripe March Invoice",
            Some("Stripe Billing"),
            "billing@stripe.com",
            1_740_000_300,
            false,
            vec![],
        ))
        .await
        .unwrap();

    let (_, counts) = store.smart_folder_counts().await.unwrap();
    assert_eq!(counts.attachments, 3);

    // All visible non-inline attachments ordered by date DESC, filename ASC, part_id ASC
    let all = store
        .list_attachments(ListAttachmentsQuery {
            category: Some(AttachmentCategory::All),
            account_id: None,
            query: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    let names: Vec<&str> = all.iter().map(|a| a.filename.as_str()).collect();
    assert_eq!(
        names,
        vec!["invoice_100%_march.pdf", "assets.zip", "mockup.png"]
    );

    // Category filter
    let pdfs = store
        .list_attachments(ListAttachmentsQuery {
            category: Some(AttachmentCategory::PdfInvoice),
            account_id: None,
            query: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(pdfs.len(), 1);
    assert_eq!(pdfs[0].filename, "invoice_100%_march.pdf");
    assert_eq!(pdfs[0].category, AttachmentCategory::PdfInvoice);

    // Account filter
    let personal_only = store
        .list_attachments(ListAttachmentsQuery {
            category: None,
            account_id: Some(AccountId::new("personal")),
            query: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(personal_only.len(), 2);

    // Escaped LIKE query (`100%` must match literal `%`, not act as wildcard)
    let literal_pct = store
        .list_attachments(ListAttachmentsQuery {
            category: None,
            account_id: None,
            query: Some("100%".to_owned()),
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert_eq!(literal_pct.len(), 1);
    assert_eq!(literal_pct[0].filename, "invoice_100%_march.pdf");

    let no_wildcard_match = store
        .list_attachments(ListAttachmentsQuery {
            category: None,
            account_id: None,
            query: Some("mockup%png".to_owned()),
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();
    assert!(no_wildcard_match.is_empty());

    // Pagination
    let page2 = store
        .list_attachments(ListAttachmentsQuery {
            category: None,
            account_id: None,
            query: None,
            limit: 1,
            offset: 1,
        })
        .await
        .unwrap();
    assert_eq!(page2.len(), 1);
    assert_eq!(page2[0].filename, "assets.zip");

    // Deleting message cascades out of message_attachments
    store
        .delete_message(MessageId::new("work:INBOX:1"))
        .await
        .unwrap();
    let (_, counts_after_del) = store.smart_folder_counts().await.unwrap();
    assert_eq!(counts_after_del.attachments, 2);

    // Deleting account cleans up its attachments
    store
        .delete_account(AccountId::new("personal"))
        .await
        .unwrap();
    let (_, counts_after_acct) = store.smart_folder_counts().await.unwrap();
    assert_eq!(counts_after_acct.attachments, 0);
}

#[test]
fn backfill_message_attachments_is_idempotent_and_uses_body_cache_key() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    // Simulate a legacy v5 database row: messages.has_attachments = 1 + message_bodies.attachments_json,
    // with NO rows in message_attachments yet.
    let att_json = serde_json::to_string(&vec![
        AttachmentMeta {
            part_id: "1.2".to_owned(),
            filename: "receipt.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 8_192,
            content_id: None,
            is_inline: false,
        },
        AttachmentMeta {
            part_id: "1.3".to_owned(),
            filename: "sig.png".to_owned(),
            content_type: "image/png".to_owned(),
            size_bytes: 512,
            content_id: Some("cid-sig".to_owned()),
            is_inline: true,
        },
    ])
    .unwrap();

    conn.execute(
        "INSERT INTO messages (
            id, account_id, folder_path, uid, message_id_header, thread_id,
            subject, from_name, from_addr, date_ts, has_attachments
         ) VALUES (
            'work:INBOX:99', 'work', 'INBOX', 99, '<legacy-99@example.com>', 't-99',
            'Legacy Invoice', 'Vendor', 'billing@vendor.com', 1740000999, 1
         )",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO message_bodies (
            account_id, message_id_key, text_body, html_body, attachments_json, cached_at_ts
         ) VALUES (
            'work', '<legacy-99@example.com>', 'body', NULL, ?1, 1740000999
         )",
        params![att_json],
    )
    .unwrap();

    let inserted_first = backfill_message_attachments_if_needed(&mut conn).unwrap();
    assert_eq!(inserted_first, 2);

    // Second call is an idempotent no-op
    let inserted_second = backfill_message_attachments_if_needed(&mut conn).unwrap();
    assert_eq!(inserted_second, 0);

    let items = list_attachments(
        &mut conn,
        &ListAttachmentsQuery {
            category: None,
            account_id: None,
            query: None,
            limit: 20,
            offset: 0,
        },
    )
    .unwrap();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0].filename, "receipt.pdf");
    assert_eq!(items[0].category, AttachmentCategory::PdfInvoice);
    assert_eq!(items[0].message_id, MessageId::new("work:INBOX:99"));
}

#[test]
fn reconcile_inline_cid_attachments_hides_cached_inline_images_and_clears_has_attachments() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    upsert_account(&mut conn, &sample_account()).unwrap();

    let proton_atts = serde_json::to_string(&vec![
        AttachmentMeta {
            part_id: "0".to_owned(),
            filename: "logos-footer.png".to_owned(),
            content_type: "image/png".to_owned(),
            size_bytes: 5230,
            content_id: Some("90377afb6cfaf3afb659@mail.proton.me".to_owned()),
            is_inline: false,
        },
        AttachmentMeta {
            part_id: "1".to_owned(),
            filename: "facebook.png".to_owned(),
            content_type: "image/png".to_owned(),
            size_bytes: 1668,
            content_id: Some("91b06a6d262700d29a5c@mail.proton.me".to_owned()),
            is_inline: false,
        },
    ])
    .unwrap();
    let proton_html = r#"<html><img src="cid:90377afb6cfaf3afb659@mail.proton.me"><img src="cid:91b06a6d262700d29a5c@mail.proton.me"></html>"#;

    conn.execute(
        "INSERT INTO messages (
            id, account_id, folder_path, uid, message_id_header, thread_id,
            subject, from_name, from_addr, date_ts, has_attachments
         ) VALUES (
            'work:INBOX:5665', 'work', 'INBOX', 5665, '<proton-5665@mail.proton.me>', 't-5665',
            'You have 1 new message(s)', 'Proton', 'no-reply@mail.proton.me', 1740001000, 1
         )",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO message_bodies (
            account_id, message_id_key, text_body, html_body, attachments_json, cached_at_ts
         ) VALUES (
            'work', '<proton-5665@mail.proton.me>', 'body', ?1, ?2, 1740001000
         )",
        params![proton_html, proton_atts],
    )
    .unwrap();
    for (pid, fname) in [("0", "logos-footer.png"), ("1", "facebook.png")] {
        conn.execute(
            "INSERT INTO message_attachments (
                message_id, account_id, part_id, filename, content_type, size_bytes,
                category, is_inline, sender_name, sender_addr, subject, message_date_ts
             ) VALUES (
                'work:INBOX:5665', 'work', ?1, ?2, 'image/png', 2000,
                'images', 0, 'Proton', 'no-reply@mail.proton.me', 'You have 1 new message(s)', 1740001000
             )",
            params![pid, fname],
        )
        .unwrap();
    }

    let reconciled_first = reconcile_inline_cid_attachments(&mut conn).unwrap();
    assert_eq!(reconciled_first, 2);
    let reconciled_second = reconcile_inline_cid_attachments(&mut conn).unwrap();
    assert_eq!(reconciled_second, 0);

    let items = list_attachments(
        &mut conn,
        &ListAttachmentsQuery {
            category: None,
            account_id: None,
            query: None,
            limit: 20,
            offset: 0,
        },
    )
    .unwrap();
    assert!(
        items.is_empty(),
        "inline CID images must not appear in Attachments Hub"
    );

    let has_att: i32 = conn
        .query_row(
            "SELECT has_attachments FROM messages WHERE id = 'work:INBOX:5665'",
            [],
            |r| r.get(0),
        )
        .unwrap();
    assert_eq!(
        has_att, 0,
        "has_attachments must be cleared when only inline CID images existed"
    );
}

#[tokio::test]
async fn upsert_message_persists_attachment_only_body_and_preserves_attachments_json_on_conflict() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let mut msg = make_attachment_msg(
        "work:INBOX:501",
        "work",
        "INBOX",
        501,
        "Scan attached",
        Some("Scanner"),
        "scanner@office.example",
        1_740_100_000,
        false,
        vec![AttachmentMeta {
            part_id: "1.1".to_owned(),
            filename: "scan.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 16_384,
            content_id: None,
            is_inline: false,
        }],
    );
    msg.text_body = String::new();
    msg.html_body = None;

    store.upsert_message(msg.clone()).await.unwrap();

    // Attachment-only email must have its attachments persisted in message_bodies
    let detail = store
        .get_message_detail(MessageId::new("work:INBOX:501"), false, true)
        .await
        .unwrap();
    assert_eq!(detail.attachments.len(), 1);
    assert_eq!(detail.attachments[0].filename, "scan.pdf");

    // Subsequent body/header update with empty attachments vec must NOT wipe message_bodies.attachments_json
    let mut resync = msg;
    resync.text_body = "Added plain text".to_owned();
    resync.attachments = vec![];
    store.upsert_message(resync).await.unwrap();

    let detail_after = store
        .get_message_detail(MessageId::new("work:INBOX:501"), false, true)
        .await
        .unwrap();
    assert_eq!(detail_after.text_body, "Added plain text");
    assert_eq!(detail_after.attachments.len(), 1);
    assert_eq!(detail_after.attachments[0].filename, "scan.pdf");
}

#[tokio::test]
async fn attachments_dedup_multi_folder_exclude_trashed_siblings_and_localized_folders() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let pdf_att = |part_id: &str, name: &str| AttachmentMeta {
        part_id: part_id.to_owned(),
        filename: name.to_owned(),
        content_type: "application/pdf".to_owned(),
        size_bytes: 20_480,
        content_id: None,
        is_inline: false,
    };

    // (a) Multi-folder Gmail duplicate: same message_id_header in [Gmail]/All Mail, INBOX (canonical), and non-canonical synthetic ID
    let mut all_mail_copy = make_attachment_msg(
        "work:[Gmail]/All Mail:700",
        "work",
        "[Gmail]/All Mail",
        700,
        "Quarterly Invoice",
        Some("Acme"),
        "billing@acme.io",
        1_740_200_100,
        false,
        vec![pdf_att("1.2", "q1_invoice.pdf")],
    );
    all_mail_copy.message_id_header = Some("<dup-invoice@acme.io>".to_owned());

    let mut inbox_canonical = make_attachment_msg(
        "work:INBOX:701",
        "work",
        "INBOX",
        701,
        "Quarterly Invoice",
        Some("Acme"),
        "billing@acme.io",
        1_740_200_100,
        false,
        vec![pdf_att("1.2", "q1_invoice.pdf")],
    );
    inbox_canonical.message_id_header = Some("<dup-invoice@acme.io>".to_owned());

    let mut synthetic_copy = make_attachment_msg(
        "synthetic-dup-id",
        "work",
        "INBOX",
        702,
        "Quarterly Invoice",
        Some("Acme"),
        "billing@acme.io",
        1_740_200_200,
        false,
        vec![pdf_att("1.2", "q1_invoice.pdf")],
    );
    synthetic_copy.message_id_header = Some("<dup-invoice@acme.io>".to_owned());

    store.upsert_message(all_mail_copy).await.unwrap();
    store.upsert_message(inbox_canonical).await.unwrap();
    store.upsert_message(synthetic_copy).await.unwrap();

    // (b) Trashed sibling exclusion: message in [Gmail]/All Mail whose sibling is in [Gmail]/Trash
    let mut all_mail_trashed = make_attachment_msg(
        "work:[Gmail]/All Mail:800",
        "work",
        "[Gmail]/All Mail",
        800,
        "Deleted Receipt",
        Some("Shop"),
        "shop@example.com",
        1_740_200_300,
        false,
        vec![pdf_att("2.1", "trashed_sibling.pdf")],
    );
    all_mail_trashed.message_id_header = Some("  <trashed-sib@example.com>  ".to_owned());

    let mut trash_sibling = make_attachment_msg(
        "work:[Gmail]/Trash:801",
        "work",
        "[Gmail]/Trash",
        801,
        "Deleted Receipt",
        Some("Shop"),
        "shop@example.com",
        1_740_200_300,
        false,
        vec![pdf_att("2.1", "trashed_sibling.pdf")],
    );
    trash_sibling.message_id_header = Some("<trashed-sib@example.com>".to_owned());

    store.upsert_message(all_mail_trashed).await.unwrap();
    store.upsert_message(trash_sibling).await.unwrap();

    // (c) Localized Trash / Bin / Drafts folders WITHOUT `folders` table special_use entries -> MUST be excluded
    for (idx, (folder, fname)) in [
        ("废纸篓", "feizhilou.pdf"),
        ("[Gmail]/Bin", "gmail_bin.pdf"),
        ("Bin", "root_bin.pdf"),
        ("INBOX.Bin", "dot_bin.pdf"),
        ("草稿箱", "caogao.pdf"),
        ("已删除邮件", "yishanchu.pdf"),
        ("Deleted Items", "deleted_items.pdf"),
    ]
    .iter()
    .enumerate()
    {
        let uid = 900 + idx as u32;
        let id = format!("work:{folder}:{uid}");
        store
            .upsert_message(make_attachment_msg(
                &id,
                "work",
                folder,
                uid,
                "Hidden folder doc",
                Some("User"),
                "u@example.com",
                1_740_200_400 + idx as i64,
                false,
                vec![pdf_att("3.1", fname)],
            ))
            .await
            .unwrap();
    }

    // Control: custom folder containing "bin" substring (`Archive/Binary`) MUST NOT be excluded
    store
        .upsert_message(make_attachment_msg(
            "work:Archive/Binary:950",
            "work",
            "Archive/Binary",
            950,
            "Release artifact",
            Some("CI"),
            "ci@example.com",
            1_740_200_050,
            false,
            vec![pdf_att("4.1", "release_notes.pdf")],
        ))
        .await
        .unwrap();

    let (_, counts) = store.smart_folder_counts().await.unwrap();
    let listed = store
        .list_attachments(ListAttachmentsQuery {
            category: Some(AttachmentCategory::All),
            account_id: None,
            query: None,
            limit: 50,
            offset: 0,
        })
        .await
        .unwrap();

    assert_eq!(counts.attachments, 2);
    assert_eq!(listed.len(), 2);
    assert_eq!(listed[0].filename, "q1_invoice.pdf");
    assert_eq!(
        listed[0].message_id,
        MessageId::new("work:INBOX:701"),
        "dedup must prefer canonical server UID in INBOX over All Mail and synthetic IDs"
    );
    assert_eq!(listed[1].filename, "release_notes.pdf");
}
