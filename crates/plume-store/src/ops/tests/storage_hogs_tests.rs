#![forbid(unsafe_code)]

use super::{make_attachment_msg, personal_account, sample_account};
use crate::Store;
use crate::ops::storage_hogs::attachment_cache_filename;
use plume_core::{AccountId, AttachmentMeta, MessageId};
use std::path::PathBuf;

fn make_temp_dir(label: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!(
        "plume-storage-hogs-{label}-{}",
        uuid::Uuid::new_v4().simple()
    ));
    std::fs::create_dir_all(&dir).expect("create temp dir");
    dir
}

#[tokio::test]
async fn space_hogs_ranks_messages_and_senders_with_account_scoping() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();
    store.upsert_account(personal_account()).await.unwrap();

    // Work account: msg-heavy has large body + two attachments
    let mut m1 = make_attachment_msg(
        "msg-heavy",
        "work",
        "INBOX",
        101,
        "Q4 Design Deck",
        Some("Design Team"),
        "Design@Acme.IO",
        1_760_000_300,
        false,
        vec![
            AttachmentMeta {
                part_id: "1.1".to_owned(),
                filename: "deck.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 4_000_000,
                content_id: None,
                is_inline: false,
            },
            AttachmentMeta {
                part_id: "1.2".to_owned(),
                filename: "assets.zip".to_owned(),
                content_type: "application/zip".to_owned(),
                size_bytes: 1_500_000,
                content_id: None,
                is_inline: false,
            },
        ],
    );
    m1.text_body = "x".repeat(10_000);
    m1.html_body = Some("<p>".to_owned() + &"y".repeat(20_000) + "</p>");
    store.upsert_message(m1).await.unwrap();

    // Work account: second email from same sender (different case) to verify case-insensitive grouping
    let mut m2 = make_attachment_msg(
        "msg-medium",
        "work",
        "INBOX",
        102,
        "Design Notes",
        Some("Design Team"),
        "design@acme.io",
        1_760_000_200,
        false,
        vec![],
    );
    m2.text_body = "z".repeat(50_000);
    store.upsert_message(m2).await.unwrap();

    // Personal account: huge video attachment
    let mut m3 = make_attachment_msg(
        "msg-personal-huge",
        "personal",
        "INBOX",
        201,
        "Family Video",
        Some("Bob"),
        "bob@family.net",
        1_760_000_400,
        false,
        vec![AttachmentMeta {
            part_id: "2.1".to_owned(),
            filename: "clip.mp4".to_owned(),
            content_type: "video/mp4".to_owned(),
            size_bytes: 9_000_000,
            content_id: None,
            is_inline: false,
        }],
    );
    m3.text_body = "video attached".to_owned();
    store.upsert_message(m3).await.unwrap();

    // Zero-byte message should be excluded
    let mut m_zero = make_attachment_msg(
        "msg-zero",
        "work",
        "INBOX",
        103,
        "Empty",
        Some("Nobody"),
        "nobody@example.com",
        1_760_000_100,
        false,
        vec![],
    );
    m_zero.text_body = String::new();
    m_zero.html_body = None;
    store.upsert_message(m_zero).await.unwrap();

    // Global report
    let report = store.compute_storage_space_hogs(None, 10).await.unwrap();
    assert_eq!(report.top_messages.len(), 3);
    assert_eq!(report.top_messages[0].message_id, "msg-personal-huge");
    assert_eq!(report.top_messages[0].attachment_bytes, 9_000_000);
    assert_eq!(report.top_messages[0].attachment_count, 1);
    assert_eq!(report.top_messages[1].message_id, "msg-heavy");
    assert_eq!(report.top_messages[1].attachment_bytes, 5_500_000);
    assert_eq!(report.top_messages[1].attachment_count, 2);
    assert_eq!(report.top_messages[1].body_bytes, 10_000 + 20_007);
    assert_eq!(
        report.top_messages[1].total_bytes,
        report.top_messages[1].body_bytes + report.top_messages[1].attachment_bytes
    );
    assert_eq!(report.top_messages[2].message_id, "msg-medium");

    // Top senders: bob@family.net > design@acme.io (grouped case-insensitively with 2 msgs)
    assert_eq!(report.top_senders.len(), 2);
    assert_eq!(report.top_senders[0].sender_address, "bob@family.net");
    assert_eq!(report.top_senders[0].message_count, 1);
    assert_eq!(report.top_senders[1].sender_address, "design@acme.io");
    assert_eq!(report.top_senders[1].message_count, 2);
    assert_eq!(report.top_senders[1].attachment_count, 2);

    let expected_sum: u64 = report.top_messages.iter().map(|m| m.total_bytes).sum();
    assert_eq!(report.total_reclaimable_bytes, expected_sum);

    // Account-scoped report for `work` only
    let work_report = store
        .compute_storage_space_hogs(Some(AccountId::new("work")), 10)
        .await
        .unwrap();
    assert_eq!(work_report.top_messages.len(), 2);
    assert!(
        work_report
            .top_messages
            .iter()
            .all(|m| m.account_id == "work")
    );
    assert_eq!(work_report.top_senders.len(), 1);
    assert_eq!(work_report.top_senders[0].sender_address, "design@acme.io");
}

#[tokio::test]
async fn evict_message_cache_preserves_metadata_and_removes_cached_files() {
    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    let mut msg = make_attachment_msg(
        "msg-evict-1",
        "work",
        "INBOX",
        301,
        "Large Contract",
        Some("Legal"),
        "legal@acme.io",
        1_760_000_500,
        false,
        vec![AttachmentMeta {
            part_id: "part-pdf".to_owned(),
            filename: "contract.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 2_048,
            content_id: None,
            is_inline: false,
        }],
    );
    msg.text_body = "A".repeat(4_096);
    msg.html_body = Some("<p>".to_owned() + &"B".repeat(2_048) + "</p>");
    store.upsert_message(msg).await.unwrap();

    let cache_dir = make_temp_dir("evict-files");
    let acct_cache = cache_dir.join("work");
    std::fs::create_dir_all(&acct_cache).unwrap();
    let hashed_file = acct_cache.join(attachment_cache_filename("msg-evict-1", "part-pdf"));
    std::fs::write(&hashed_file, vec![0x42u8; 2_048]).unwrap();
    assert!(hashed_file.exists());

    let result = store
        .evict_message_cache(Some(cache_dir.clone()), vec![MessageId::new("msg-evict-1")])
        .await
        .unwrap();

    assert_eq!(result.evicted_messages, 1);
    assert_eq!(result.reclaimed_body_bytes, 4_096 + 2_048 + 7);
    assert_eq!(result.reclaimed_attachment_bytes, 2_048);
    assert!(!hashed_file.exists());

    // Message metadata row and attachment index row MUST be preserved!
    let summary = store
        .get_message_summary(MessageId::new("msg-evict-1"))
        .await
        .unwrap();
    assert_eq!(summary.subject, "Large Contract");
    assert!(summary.has_attachments);

    let indexed_atts = store
        .list_attachments(crate::ListAttachmentsQuery {
            limit: 10,
            ..Default::default()
        })
        .await
        .unwrap();
    assert_eq!(indexed_atts.len(), 1);
    assert_eq!(indexed_atts[0].filename, "contract.pdf");

    // Re-running space hogs shows body_bytes is now 0
    let after = store.compute_storage_space_hogs(None, 10).await.unwrap();
    assert_eq!(after.top_messages.len(), 1);
    assert_eq!(after.top_messages[0].body_bytes, 0);

    // Second eviction is a safe idempotent no-op
    let second = store
        .evict_message_cache(Some(cache_dir.clone()), vec![MessageId::new("msg-evict-1")])
        .await
        .unwrap();
    assert_eq!(second.evicted_messages, 0);
    assert_eq!(second.reclaimed_body_bytes, 0);
    assert_eq!(second.reclaimed_attachment_bytes, 0);

    let _ = std::fs::remove_dir_all(&cache_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn evict_message_cache_blocks_symlinks_and_path_traversal() {
    use std::os::unix::fs::symlink;

    let store = Store::open_in_memory().unwrap();
    store.upsert_account(sample_account()).await.unwrap();

    // Message with path-traversal-like ID
    let mut traversal_msg = make_attachment_msg(
        "../outside-secret",
        "work",
        "INBOX",
        401,
        "Traversal Attempt",
        Some("Mallory"),
        "mallory@evil.test",
        1_760_000_600,
        false,
        vec![],
    );
    traversal_msg.text_body = "payload".to_owned();
    store.upsert_message(traversal_msg).await.unwrap();

    // Normal message whose cached attachment file is replaced with a symlink to an outside file
    let mut symlink_msg = make_attachment_msg(
        "msg-symlink",
        "work",
        "INBOX",
        402,
        "Symlink Test",
        Some("Mallory"),
        "mallory@evil.test",
        1_760_000_601,
        false,
        vec![AttachmentMeta {
            part_id: "p1".to_owned(),
            filename: "bait.bin".to_owned(),
            content_type: "application/octet-stream".to_owned(),
            size_bytes: 512,
            content_id: None,
            is_inline: false,
        }],
    );
    symlink_msg.text_body = "body".to_owned();
    store.upsert_message(symlink_msg).await.unwrap();

    let sandbox = make_temp_dir("symlink-safety");
    let outside_secret = sandbox.join("outside-secret");
    std::fs::write(&outside_secret, b"DO NOT DELETE").unwrap();

    let cache_dir = sandbox.join("cache");
    let acct_dir = cache_dir.join("work");
    std::fs::create_dir_all(&acct_dir).unwrap();

    let symlink_target = sandbox.join("victim.txt");
    std::fs::write(&symlink_target, b"PROTECTED VICTIM").unwrap();
    let symlink_path = acct_dir.join(attachment_cache_filename("msg-symlink", "p1"));
    symlink(&symlink_target, &symlink_path).unwrap();

    let res = store
        .evict_message_cache(
            Some(cache_dir.clone()),
            vec![
                MessageId::new("../outside-secret"),
                MessageId::new("msg-symlink"),
            ],
        )
        .await
        .unwrap();

    // Bodies were evicted, but neither outside-secret nor symlink victim was touched
    assert_eq!(res.reclaimed_attachment_bytes, 0);
    assert!(outside_secret.exists());
    assert!(symlink_target.exists());
    assert_eq!(std::fs::read(&symlink_target).unwrap(), b"PROTECTED VICTIM");
    assert!(std::fs::symlink_metadata(&symlink_path).is_ok());

    let _ = std::fs::remove_dir_all(&sandbox);
}
