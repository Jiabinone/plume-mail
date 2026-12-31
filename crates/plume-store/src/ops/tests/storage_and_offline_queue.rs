use super::sample_account;
use crate::ops::*;
use crate::*;
use plume_core::*;
use rusqlite::{Connection, params};

#[test]
fn storage_breakdown_prune_ai_cache_and_vacuum_preserve_attachment_metadata() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::path::PathBuf::from(format!("/tmp/plume-storage-test-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let db_path = dir.join("test.db");
    let cache_dir = dir.join("attachment-cache");
    std::fs::create_dir_all(cache_dir.join("work")).unwrap();

    let mut conn = Connection::open(&db_path).unwrap();
    crate::schema::initialize_schema(&conn).unwrap();

    let acct = AccountConfig {
        id: AccountId::new("work"),
        display_name: "Work".to_owned(),
        email: EmailAddress::new(Some("Alex".to_owned()), "alex@example.com"),
        color: plume_core::AccountColor::Indigo,
        protocol: plume_core::AccountProtocol::ImapSmtp,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    upsert_account(&mut conn, &acct).unwrap();

    let msg_id = MessageId::new("work:INBOX:10");
    upsert_message(
        &mut conn,
        &UpsertMessageInput {
            id: msg_id.clone(),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(10),
            message_id_header: Some("<msg10@example.com>".to_owned()),
            thread_id: "t10".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Quarterly Report".to_owned(),
            from_name: Some("Finance".to_owned()),
            from_addr: "finance@example.com".to_owned(),
            to: vec![EmailAddress::new(None, "alex@example.com")],
            cc: vec![],
            date_ts: 1_767_000_000,
            snippet: "Attached Q4 PDF".to_owned(),
            text_body: "A".repeat(4096),
            html_body: Some("<p>Report</p>".to_owned()),
            attachments: vec![AttachmentMeta {
                part_id: "2".to_owned(),
                filename: "Q4-Report.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                size_bytes: 12_000,
                is_inline: false,
                content_id: None,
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
            raw_size: 20_000,
        },
    )
    .unwrap();

    // Populate AI cache with substantial payload so VACUUM reclaims pages after clear
    let big_ai_payload = "x".repeat(64 * 1024);
    for i in 0..4 {
        set_ai_cache(
            &mut conn,
            &format!("summary:{i}"),
            "ai.summarize",
            &big_ai_payload,
        )
        .unwrap();
    }

    // Create two cached attachment files: one 45 days old, one recent
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let old_file = cache_dir.join("work").join("old-report.bin");
    let fresh_file = cache_dir.join("work").join("fresh-report.bin");
    std::fs::write(&old_file, vec![1u8; 8192]).unwrap();
    std::fs::write(&fresh_file, vec![2u8; 4096]).unwrap();
    let old_mtime = std::time::UNIX_EPOCH
        + std::time::Duration::from_secs((now_ts - 45 * 86_400).max(0) as u64);
    std::fs::OpenOptions::new()
        .write(true)
        .open(&old_file)
        .unwrap()
        .set_modified(old_mtime)
        .unwrap();

    // 1. Storage breakdown reflects DB, bodies, attachments, AI cache, and per-account stats
    let stats = compute_storage_breakdown(&mut conn, Some(&db_path), Some(&cache_dir)).unwrap();
    assert!(stats.db_bytes > 0);
    assert_eq!(stats.message_count, 1);
    assert_eq!(stats.cached_body_count, 1);
    assert!(stats.cached_body_bytes >= 4096);
    assert_eq!(stats.cached_attachment_count, 2);
    assert_eq!(stats.cached_attachment_bytes, 8192 + 4096);
    assert_eq!(stats.ai_cache_count, 4);
    assert!(stats.ai_cache_bytes >= 4 * 64 * 1024);
    assert_eq!(stats.accounts.len(), 1);
    assert_eq!(stats.accounts[0].attachment_count, 2);
    assert_eq!(stats.accounts[0].attachment_bytes, 8192 + 4096);

    // 2. Prune older than 30 days removes only the 45-day-old file and keeps message_attachments metadata
    let (pruned, reclaimed_att) = prune_attachment_cache(&cache_dir, 30, now_ts).unwrap();
    assert_eq!(pruned, 1);
    assert_eq!(reclaimed_att, 8192);
    assert!(!old_file.exists());
    assert!(fresh_file.exists());
    let listed_attachments = list_attachments(&mut conn, &ListAttachmentsQuery::default()).unwrap();
    assert_eq!(listed_attachments.len(), 1);
    assert_eq!(listed_attachments[0].filename, "Q4-Report.pdf");

    // 3. Prune with older_than_days = 0 clears remaining cached attachment files
    let (pruned_all, reclaimed_all) = prune_attachment_cache(&cache_dir, 0, now_ts).unwrap();
    assert_eq!(pruned_all, 1);
    assert_eq!(reclaimed_all, 4096);
    assert!(!fresh_file.exists());

    // 4. Clear AI cache removes rows and reports reclaimed bytes
    let (cleared_ai, reclaimed_ai) = clear_ai_cache(&mut conn).unwrap();
    assert_eq!(cleared_ai, 4);
    assert!(reclaimed_ai >= 4 * 64 * 1024);

    // 5. VACUUM reclaims fragmented SQLite pages
    let vac = vacuum_database(&mut conn, Some(&db_path)).unwrap();
    assert!(vac.before_bytes > vac.after_bytes);
    assert_eq!(vac.reclaimed_bytes, vac.before_bytes - vac.after_bytes);

    drop(conn);
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn offline_mutation_queue_crud_coalescing_backoff_and_discard() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();

    let acct = AccountConfig {
        id: AccountId::new("icloud"),
        display_name: "iCloud Mail".to_owned(),
        email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@icloud.com"),
        protocol: AccountProtocol::ImapSmtp,
        color: AccountColor::Blue,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    upsert_account(&mut conn, &acct).unwrap();

    let t0 = 1_767_000_000i64;
    let msg_id = MessageId::new("icloud:INBOX:42");

    // 1. Enqueue mark-read flag mutation
    let m1 = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_id.clone(),
            FolderPath::new("INBOX"),
            MessageUid(42),
            "Flight itinerary".to_owned(),
            OfflineMutationPayload::SetFlags {
                read: Some(true),
                starred: None,
            },
            Some("network unreachable".to_owned()),
        ),
        t0,
    )
    .unwrap()
    .unwrap();
    assert_eq!(m1.status, OfflineMutationStatus::Pending);
    assert_eq!(m1.account_display_name.as_deref(), Some("iCloud Mail"));
    assert_eq!(m1.next_retry_ts, Some(t0 + 15));

    // 2. Coalesce incoming star + mark-unread onto the same message
    let m1_coalesced = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_id.clone(),
            FolderPath::new("INBOX"),
            MessageUid(42),
            "Flight itinerary".to_owned(),
            OfflineMutationPayload::SetFlags {
                read: Some(false),
                starred: Some(true),
            },
            Some("still offline".to_owned()),
        ),
        t0 + 5,
    )
    .unwrap()
    .unwrap();
    assert_eq!(m1_coalesced.id, m1.id);
    assert_eq!(
        m1_coalesced.payload,
        OfflineMutationPayload::SetFlags {
            read: Some(false),
            starred: Some(true),
        }
    );
    assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

    // 3. Delete supersedes earlier SetFlags on the same message
    let del = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_id.clone(),
            FolderPath::new("INBOX"),
            MessageUid(42),
            "Flight itinerary".to_owned(),
            OfflineMutationPayload::DeleteMessage,
            Some("connection reset".to_owned()),
        ),
        t0 + 10,
    )
    .unwrap()
    .unwrap();
    assert_eq!(del.kind, OfflineMutationKind::DeleteMessage);
    let snap = list_offline_mutations(&mut conn).unwrap();
    assert_eq!(snap.total_count, 1);
    assert_eq!(snap.items[0].id, del.id);

    // 4. Due selection respects next_retry_ts
    assert!(
        list_due_offline_mutations(&mut conn, t0 + 20, 10)
            .unwrap()
            .is_empty()
    );
    let due = list_due_offline_mutations(&mut conn, t0 + 25, 10).unwrap();
    assert_eq!(due.len(), 1);
    assert_eq!(due[0].id, del.id);

    // 5. Mark retrying -> reschedule until max_attempts -> transitions to Failed
    let mut ts = t0 + 25;
    for attempt in 1..OFFLINE_MUTATION_MAX_ATTEMPTS {
        let claimed = mark_offline_mutation_retrying(&mut conn, &del.id, ts)
            .unwrap()
            .unwrap();
        assert_eq!(claimed.status, OfflineMutationStatus::Retrying);
        let resched = reschedule_offline_mutation(
            &mut conn,
            &del.id,
            "timeout",
            ts,
            Some(claimed.updated_at_ts),
        )
        .unwrap()
        .unwrap();
        assert_eq!(resched.status, OfflineMutationStatus::Pending);
        assert_eq!(resched.attempts, attempt);
        let expected_delay = next_retry_delay_secs(attempt - 1);
        assert_eq!(resched.next_retry_ts, Some(ts + expected_delay));
        ts += expected_delay;
    }
    let final_claim = mark_offline_mutation_retrying(&mut conn, &del.id, ts)
        .unwrap()
        .unwrap();
    let failed = reschedule_offline_mutation(
        &mut conn,
        &del.id,
        "expunged",
        ts,
        Some(final_claim.updated_at_ts),
    )
    .unwrap()
    .unwrap();
    assert_eq!(failed.status, OfflineMutationStatus::Failed);
    assert_eq!(failed.attempts, OFFLINE_MUTATION_MAX_ATTEMPTS);
    assert_eq!(failed.next_retry_ts, None);

    let snap_failed = list_offline_mutations(&mut conn).unwrap();
    assert_eq!(snap_failed.failed_count, 1);
    assert_eq!(snap_failed.pending_count, 0);

    // 6. Manual force_retry resets exhausted attempts and schedules immediately
    let forced = force_retry_offline_mutations(&mut conn, Some(&del.id), ts + 10).unwrap();
    assert_eq!(forced.len(), 1);
    assert_eq!(forced[0].status, OfflineMutationStatus::Pending);
    assert_eq!(forced[0].attempts, 0);
    assert_eq!(forced[0].next_retry_ts, Some(ts + 10));

    // 7. Discard removes row cleanly
    assert!(discard_offline_mutation(&mut conn, &del.id).unwrap());
    assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 0);
}

#[test]
fn offline_mutation_atomic_claim_stale_recovery_and_replay_coalesce_safety() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    let acct = sample_account();
    upsert_account(&mut conn, &acct).unwrap();

    let t0 = 1_767_100_000i64;
    let msg_id = MessageId::new("work:INBOX:101");

    let m = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_id.clone(),
            FolderPath::new("INBOX"),
            MessageUid(101),
            "Quarterly sync".to_owned(),
            OfflineMutationPayload::SetFlags {
                read: Some(true),
                starred: None,
            },
            Some("offline".to_owned()),
        ),
        t0,
    )
    .unwrap()
    .unwrap();

    // 1. Atomic claim succeeds once and rejects concurrent second claim.
    let claimed = mark_offline_mutation_retrying(&mut conn, &m.id, t0 + 20)
        .unwrap()
        .unwrap();
    assert_eq!(claimed.status, OfflineMutationStatus::Retrying);
    assert!(
        mark_offline_mutation_retrying(&mut conn, &m.id, t0 + 20)
            .unwrap()
            .is_none(),
        "second concurrent claim on retrying row must return None"
    );

    // 2. force_retry must NOT interrupt an in-flight retrying row.
    assert!(
        force_retry_offline_mutations(&mut conn, Some(&m.id), t0 + 25)
            .unwrap()
            .is_empty()
    );
    assert!(
        force_retry_offline_mutations(&mut conn, None, t0 + 25)
            .unwrap()
            .is_empty()
    );
    assert_eq!(
        get_offline_mutation(&mut conn, &m.id)
            .unwrap()
            .unwrap()
            .status,
        OfflineMutationStatus::Retrying
    );

    // 3. Enqueueing a new change while the row is retrying must leave the in-flight 'retrying'
    // row untouched and insert a separate 'pending' row that waits sequentially behind it.
    let followup = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_id.clone(),
            FolderPath::new("INBOX"),
            MessageUid(101),
            "Quarterly sync".to_owned(),
            OfflineMutationPayload::SetFlags {
                read: Some(true),
                starred: Some(true),
            },
            Some("offline".to_owned()),
        ),
        t0 + 20,
    )
    .unwrap()
    .unwrap();
    assert_ne!(followup.id, m.id);
    assert_eq!(followup.status, OfflineMutationStatus::Pending);

    // In-flight row still completes cleanly with its expected updated_at_ts, leaving the
    // follow-up pending row intact for sequential replay.
    assert!(complete_offline_mutation(&mut conn, &m.id, Some(claimed.updated_at_ts)).unwrap());
    let still_there = get_offline_mutation(&mut conn, &followup.id)
        .unwrap()
        .unwrap();
    assert_eq!(still_there.status, OfflineMutationStatus::Pending);
    assert_eq!(
        still_there.payload,
        OfflineMutationPayload::SetFlags {
            read: Some(true),
            starred: Some(true),
        }
    );

    // 4. Stale retrying recovery: lease-based and startup (None) recovery.
    let claimed2 = mark_offline_mutation_retrying(&mut conn, &followup.id, t0 + 100)
        .unwrap()
        .unwrap();
    assert_eq!(claimed2.status, OfflineMutationStatus::Retrying);

    // Not stale yet when cutoff < updated_at_ts
    assert_eq!(
        requeue_stale_retrying_mutations(&mut conn, Some(claimed2.updated_at_ts - 1), t0 + 150)
            .unwrap(),
        0
    );
    // Lease expired when cutoff >= updated_at_ts
    assert_eq!(
        requeue_stale_retrying_mutations(&mut conn, Some(claimed2.updated_at_ts), t0 + 500)
            .unwrap(),
        1
    );
    let recovered = get_offline_mutation(&mut conn, &followup.id)
        .unwrap()
        .unwrap();
    assert_eq!(recovered.status, OfflineMutationStatus::Pending);

    // Startup recovery (stale_before_ts = None) recovers any leftover retrying rows.
    let claimed3 = mark_offline_mutation_retrying(&mut conn, &followup.id, t0 + 600)
        .unwrap()
        .unwrap();
    assert_eq!(claimed3.status, OfflineMutationStatus::Retrying);
    assert_eq!(
        requeue_stale_retrying_mutations(&mut conn, None, t0 + 605).unwrap(),
        1
    );
    assert_eq!(
        get_offline_mutation(&mut conn, &followup.id)
            .unwrap()
            .unwrap()
            .status,
        OfflineMutationStatus::Pending
    );
}

#[test]
fn offline_mutation_move_delete_and_cancel_out_state_machine() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    let acct = sample_account();
    upsert_account(&mut conn, &acct).unwrap();

    let t0 = 1_767_200_000i64;
    let msg_move_del = MessageId::new("work:INBOX:201");

    // 1. Move INBOX -> Trash, then Delete (local folder is now Trash):
    // Delete must inherit original remote folder_path ("INBOX").
    enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_move_del.clone(),
            FolderPath::new("INBOX"),
            MessageUid(201),
            "Receipt".to_owned(),
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Trash"),
            },
            Some("offline".to_owned()),
        ),
        t0,
    )
    .unwrap()
    .unwrap();

    let del = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_move_del.clone(),
            FolderPath::new("Trash"),
            MessageUid(201),
            "Receipt".to_owned(),
            OfflineMutationPayload::DeleteMessage,
            Some("offline".to_owned()),
        ),
        t0 + 5,
    )
    .unwrap()
    .unwrap();
    assert_eq!(del.kind, OfflineMutationKind::DeleteMessage);
    assert_eq!(del.folder_path.as_str(), "INBOX");
    assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

    // 2. Move INBOX -> Archive, then Move Archive -> INBOX: cancels out & deletes row.
    let msg_roundtrip = MessageId::new("work:INBOX:202");
    enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_roundtrip.clone(),
            FolderPath::new("INBOX"),
            MessageUid(202),
            "Newsletter".to_owned(),
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Archive"),
            },
            Some("offline".to_owned()),
        ),
        t0 + 10,
    )
    .unwrap()
    .unwrap();

    let cancelled_move = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_roundtrip.clone(),
            FolderPath::new("Archive"),
            MessageUid(202),
            "Newsletter".to_owned(),
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("INBOX"),
            },
            Some("offline".to_owned()),
        ),
        t0 + 15,
    )
    .unwrap();
    assert!(
        cancelled_move.is_none(),
        "move back to original folder must delete row"
    );
    assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

    // 3. SetLabels (+VIP) then (-VIP): cancels out & deletes row.
    let msg_labels = MessageId::new("work:INBOX:203");
    enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_labels.clone(),
            FolderPath::new("INBOX"),
            MessageUid(203),
            "Design review".to_owned(),
            OfflineMutationPayload::SetLabels {
                message_id_header: Some("<203@example.com>".to_owned()),
                added: vec!["VIP".to_owned()],
                removed: vec![],
            },
            Some("offline".to_owned()),
        ),
        t0 + 20,
    )
    .unwrap()
    .unwrap();

    let cancelled_labels = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_labels.clone(),
            FolderPath::new("INBOX"),
            MessageUid(203),
            "Design review".to_owned(),
            OfflineMutationPayload::SetLabels {
                message_id_header: Some("<203@example.com>".to_owned()),
                added: vec![],
                removed: vec!["VIP".to_owned()],
            },
            Some("offline".to_owned()),
        ),
        t0 + 25,
    )
    .unwrap();
    assert!(
        cancelled_labels.is_none(),
        "mutually cancelling SetLabels diff must delete row"
    );
    assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 1);

    // 4. Corrupted payload_json must fail deserialization rather than forging Archive move.
    conn.execute(
        "INSERT INTO pending_mutations (
            id, account_id, message_id, folder_path, uid, subject,
            kind, payload_json, status, attempts, max_attempts,
            next_retry_ts, last_error, created_at_ts, updated_at_ts
         ) VALUES ('corrupt-1', 'work', 'work:INBOX:204', 'INBOX', 204, 'Bad',
                   'move_message', '{not valid json', 'pending', 0, 5,
                   NULL, NULL, ?1, ?1)",
        params![t0 + 30],
    )
    .unwrap();
    assert!(
        get_offline_mutation(&mut conn, "corrupt-1").is_err(),
        "corrupted payload_json must return an error instead of forging Archive move"
    );
}

#[test]
fn offline_mutation_retrying_is_not_overwritten_and_replays_sequentially() {
    let mut conn = Connection::open_in_memory().unwrap();
    crate::schema::initialize_schema(&conn).unwrap();
    let acct = sample_account();
    upsert_account(&mut conn, &acct).unwrap();

    let t0 = 1_767_300_000i64;

    // 0. No-op payloads without an existing row must return Ok(None) and insert nothing.
    assert!(
        enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                MessageId::new("work:INBOX:300"),
                FolderPath::new("INBOX"),
                MessageUid(300),
                "No-op labels".to_owned(),
                OfflineMutationPayload::SetLabels {
                    message_id_header: None,
                    added: vec![],
                    removed: vec![],
                },
                None,
            ),
            t0,
        )
        .unwrap()
        .is_none()
    );
    assert!(
        enqueue_offline_mutation(
            &mut conn,
            &EnqueueOfflineMutationInput::new(
                acct.id.clone(),
                MessageId::new("work:INBOX:300"),
                FolderPath::new("INBOX"),
                MessageUid(300),
                "No-op flags".to_owned(),
                OfflineMutationPayload::SetFlags {
                    read: None,
                    starred: None,
                },
                None,
            ),
            t0,
        )
        .unwrap()
        .is_none()
    );
    assert_eq!(list_offline_mutations(&mut conn).unwrap().total_count, 0);

    // 1. SetLabels (+VIP) is in-flight ('retrying'), user removes VIP (-VIP) concurrently.
    // Must NOT overwrite or delete the 'retrying' row; must insert a new 'pending' row and
    // keep it excluded from list_due_offline_mutations until the 'retrying' row finishes.
    let msg_labels = MessageId::new("work:INBOX:301");
    let lbl_initial = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_labels.clone(),
            FolderPath::new("INBOX"),
            MessageUid(301),
            "Label race".to_owned(),
            OfflineMutationPayload::SetLabels {
                message_id_header: Some("<301@example.com>".to_owned()),
                added: vec!["VIP".to_owned()],
                removed: vec![],
            },
            None,
        ),
        t0,
    )
    .unwrap()
    .unwrap();

    let lbl_claimed = mark_offline_mutation_retrying(&mut conn, &lbl_initial.id, t0 + 10)
        .unwrap()
        .unwrap();
    assert_eq!(lbl_claimed.status, OfflineMutationStatus::Retrying);

    let lbl_followup = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_labels.clone(),
            FolderPath::new("INBOX"),
            MessageUid(301),
            "Label race".to_owned(),
            OfflineMutationPayload::SetLabels {
                message_id_header: None,
                added: vec![],
                removed: vec!["VIP".to_owned()],
            },
            None,
        ),
        t0 + 12,
    )
    .unwrap()
    .expect("must insert a new pending SetLabels row behind in-flight 'retrying' row");

    assert_ne!(lbl_followup.id, lbl_initial.id);
    assert_eq!(lbl_followup.status, OfflineMutationStatus::Pending);
    let lbl_still_retrying = get_offline_mutation(&mut conn, &lbl_initial.id)
        .unwrap()
        .unwrap();
    assert_eq!(lbl_still_retrying.status, OfflineMutationStatus::Retrying);
    assert_eq!(
        lbl_still_retrying.payload,
        OfflineMutationPayload::SetLabels {
            message_id_header: Some("<301@example.com>".to_owned()),
            added: vec!["VIP".to_owned()],
            removed: vec![],
        }
    );

    // Follow-up row must NOT be due while initial row is retrying.
    let due_during = list_due_offline_mutations(&mut conn, t0 + 1000, 10).unwrap();
    assert!(
        due_during.iter().all(|i| i.message_id != msg_labels),
        "per-message pending row must wait while a retrying row exists"
    );
    // mark_offline_mutation_retrying must also refuse to claim it concurrently.
    assert!(
        mark_offline_mutation_retrying(&mut conn, &lbl_followup.id, t0 + 15)
            .unwrap()
            .is_none()
    );

    // Completing the in-flight row deletes it and unlocks the follow-up row for sequential replay.
    assert!(
        complete_offline_mutation(&mut conn, &lbl_initial.id, Some(lbl_claimed.updated_at_ts))
            .unwrap()
    );
    let due_after = list_due_offline_mutations(&mut conn, t0 + 1000, 10).unwrap();
    assert_eq!(due_after.len(), 1);
    assert_eq!(due_after[0].id, lbl_followup.id);

    // 2. MoveMessage (INBOX -> Archive) is in-flight ('retrying'), user moves back
    // (Archive -> INBOX). Must keep in-flight row intact and insert new pending row.
    let msg_move_back = MessageId::new("work:INBOX:302");
    let mv_initial = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_move_back.clone(),
            FolderPath::new("INBOX"),
            MessageUid(302),
            "Move back race".to_owned(),
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Archive"),
            },
            None,
        ),
        t0 + 20,
    )
    .unwrap()
    .unwrap();

    let mv_claimed = mark_offline_mutation_retrying(&mut conn, &mv_initial.id, t0 + 30)
        .unwrap()
        .unwrap();
    assert_eq!(mv_claimed.status, OfflineMutationStatus::Retrying);

    let mv_followup = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_move_back.clone(),
            FolderPath::new("Archive"),
            MessageUid(302),
            "Move back race".to_owned(),
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("INBOX"),
            },
            None,
        ),
        t0 + 32,
    )
    .unwrap()
    .expect("must insert a new pending MoveMessage row behind in-flight 'retrying' row");

    assert_ne!(mv_followup.id, mv_initial.id);
    assert_eq!(mv_followup.status, OfflineMutationStatus::Pending);
    assert_eq!(mv_followup.folder_path.as_str(), "Archive");

    // If the in-flight move fails, rescheduling preserves its original INBOX -> Archive payload.
    let mv_rescheduled = reschedule_offline_mutation(
        &mut conn,
        &mv_initial.id,
        "network timeout",
        t0 + 35,
        Some(mv_claimed.updated_at_ts),
    )
    .unwrap()
    .unwrap();
    assert_eq!(mv_rescheduled.folder_path.as_str(), "INBOX");
    assert_eq!(
        mv_rescheduled.payload,
        OfflineMutationPayload::MoveMessage {
            to_folder: FolderPath::new("Archive"),
        }
    );

    // 3. DeleteMessage arriving while MoveMessage is 'retrying' must NOT delete the retrying row.
    let msg_del = MessageId::new("work:INBOX:303");
    let mv_del_initial = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_del.clone(),
            FolderPath::new("INBOX"),
            MessageUid(303),
            "Delete while moving".to_owned(),
            OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Archive"),
            },
            None,
        ),
        t0 + 40,
    )
    .unwrap()
    .unwrap();
    let _mv_del_claimed = mark_offline_mutation_retrying(&mut conn, &mv_del_initial.id, t0 + 50)
        .unwrap()
        .unwrap();

    let del_followup = enqueue_offline_mutation(
        &mut conn,
        &EnqueueOfflineMutationInput::new(
            acct.id.clone(),
            msg_del.clone(),
            FolderPath::new("Archive"),
            MessageUid(303),
            "Delete while moving".to_owned(),
            OfflineMutationPayload::DeleteMessage,
            None,
        ),
        t0 + 52,
    )
    .unwrap()
    .unwrap();
    assert_ne!(del_followup.id, mv_del_initial.id);
    assert!(
        get_offline_mutation(&mut conn, &mv_del_initial.id)
            .unwrap()
            .is_some(),
        "in-flight retrying MoveMessage must not be deleted by incoming DeleteMessage"
    );
}
