#![forbid(unsafe_code)]

use crate::StoreResult;
use plume_core::{
    AccountId, DuplicateCleanupResult, DuplicateCopyInfo, DuplicateMessageGroup,
    DuplicateScanReport, FolderPath, MessageId, folder_keep_priority, normalize_dedup_key,
};
use rusqlite::{Connection, OptionalExtension, params};
use std::collections::{HashMap, HashSet};

#[derive(Debug, Clone)]
struct CandidateRow {
    id: String,
    account_id: String,
    folder_path: String,
    uid: u32,
    message_id_header: Option<String>,
    subject: String,
    from_addr: String,
    date_ts: i64,
    raw_size: u64,
    is_starred: bool,
    is_read: bool,
}

impl CandidateRow {
    fn dedup_key(&self) -> String {
        normalize_dedup_key(
            &self.account_id,
            self.message_id_header.as_deref(),
            &self.subject,
            &self.from_addr,
            self.date_ts,
        )
    }

    fn to_copy_info(&self, is_canonical_keep: bool) -> DuplicateCopyInfo {
        DuplicateCopyInfo {
            message_id: MessageId::new(&self.id),
            account_id: AccountId::new(&self.account_id),
            folder_path: FolderPath::new(&self.folder_path),
            subject: self.subject.clone(),
            from_addr: self.from_addr.clone(),
            date_ts: self.date_ts,
            raw_size: self.raw_size,
            is_starred: self.is_starred,
            is_read: self.is_read,
            is_canonical_keep,
        }
    }
}

/// Scans local SQLite `messages` for duplicate copies sharing the same normalized
/// `message_id_header` (or fallback `(account_id, subject, from_addr, date_ts)` key).
///
/// Ranks each group's canonical keep copy deterministically:
/// `INBOX` > `Sent` > `Archive` > custom > `Drafts` > `Trash`,
/// then `is_starred DESC`, `is_read DESC`, `uid ASC`, `id ASC`.
pub fn scan_duplicate_messages(
    conn: &Connection,
    account_id: Option<&AccountId>,
    limit: usize,
) -> StoreResult<DuplicateScanReport> {
    let clamped_limit = limit.clamp(1, 200);

    let rows: Vec<CandidateRow> = if let Some(acct) = account_id {
        let mut stmt = conn.prepare(
            "SELECT id, account_id, folder_path, uid, message_id_header, subject, from_addr, \
                    date_ts, raw_size, is_starred, is_read \
             FROM messages \
             WHERE account_id = ?1",
        )?;
        let mapped = stmt.query_map(params![acct.as_str()], map_candidate_row)?;
        mapped.collect::<rusqlite::Result<Vec<_>>>()?
    } else {
        let mut stmt = conn.prepare(
            "SELECT id, account_id, folder_path, uid, message_id_header, subject, from_addr, \
                    date_ts, raw_size, is_starred, is_read \
             FROM messages",
        )?;
        let mapped = stmt.query_map([], map_candidate_row)?;
        mapped.collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut grouped: HashMap<String, Vec<CandidateRow>> = HashMap::new();
    for row in rows {
        let key = row.dedup_key();
        grouped.entry(key).or_default().push(row);
    }

    let mut groups: Vec<DuplicateMessageGroup> = Vec::new();
    for (dedup_key, mut members) in grouped {
        if members.len() <= 1 {
            continue;
        }
        members.sort_by(|a, b| {
            folder_keep_priority(&a.folder_path)
                .cmp(&folder_keep_priority(&b.folder_path))
                .then_with(|| b.is_starred.cmp(&a.is_starred))
                .then_with(|| b.is_read.cmp(&a.is_read))
                .then_with(|| a.uid.cmp(&b.uid))
                .then_with(|| a.id.cmp(&b.id))
        });

        let keep_row = members.remove(0);
        let keep_copy = keep_row.to_copy_info(true);
        let redundant_copies: Vec<DuplicateCopyInfo> =
            members.iter().map(|r| r.to_copy_info(false)).collect();
        let reclaimable_bytes = redundant_copies
            .iter()
            .fold(0u64, |acc, c| acc.saturating_add(c.raw_size));

        groups.push(DuplicateMessageGroup {
            dedup_key,
            subject: keep_row.subject,
            from_addr: keep_row.from_addr,
            date_ts: keep_row.date_ts,
            keep_copy,
            redundant_copies,
            reclaimable_bytes,
        });
    }

    groups.sort_by(|a, b| {
        b.reclaimable_bytes
            .cmp(&a.reclaimable_bytes)
            .then_with(|| b.date_ts.cmp(&a.date_ts))
            .then_with(|| a.dedup_key.cmp(&b.dedup_key))
    });

    let total_groups = groups.len();
    let total_redundant_copies = groups.iter().map(|g| g.redundant_copies.len()).sum();
    let total_reclaimable_bytes = groups
        .iter()
        .fold(0u64, |acc, g| acc.saturating_add(g.reclaimable_bytes));

    groups.truncate(clamped_limit);

    Ok(DuplicateScanReport {
        total_groups,
        total_redundant_copies,
        total_reclaimable_bytes,
        groups,
    })
}

/// Safely deletes requested redundant duplicate message rows inside a single SQLite transaction.
///
/// **Safety Invariant**: Before deleting any requested `message_id`, resolves its duplicate group
/// in SQLite and refuses to delete if deleting it would leave 0 copies in that group (incrementing
/// `skipped_last_copy_count`).
pub fn cleanup_duplicate_messages(
    conn: &mut Connection,
    message_ids: &[MessageId],
) -> StoreResult<DuplicateCleanupResult> {
    if message_ids.is_empty() {
        return Ok(DuplicateCleanupResult::default());
    }

    // Preserve request order while deduplicating repeated IDs.
    let mut seen = HashSet::with_capacity(message_ids.len());
    let mut unique_ids: Vec<&str> = Vec::with_capacity(message_ids.len());
    for id in message_ids {
        let s = id.as_str();
        if seen.insert(s) {
            unique_ids.push(s);
        }
    }

    let tx = conn.transaction()?;

    // Build live group counts across all messages inside the transaction so every deletion
    // check uses the exact same `normalize_dedup_key` logic as `scan_duplicate_messages`.
    let mut group_counts: HashMap<String, usize> = HashMap::new();
    {
        let mut stmt = tx.prepare(
            "SELECT account_id, message_id_header, subject, from_addr, date_ts FROM messages",
        )?;
        let rows = stmt.query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, Option<String>>(1)?,
                r.get::<_, String>(2)?,
                r.get::<_, String>(3)?,
                r.get::<_, i64>(4)?,
            ))
        })?;
        for row in rows {
            let (account_id, mid_hdr, subject, from_addr, date_ts) = row?;
            let key = normalize_dedup_key(
                &account_id,
                mid_hdr.as_deref(),
                &subject,
                &from_addr,
                date_ts,
            );
            *group_counts.entry(key).or_insert(0) += 1;
        }
    }

    let mut removed_count: usize = 0;
    let mut skipped_last_copy_count: usize = 0;
    let mut reclaimed_bytes: u64 = 0;

    for msg_id in unique_ids {
        let meta: Option<(String, Option<String>, String, String, i64, u64)> = tx
            .query_row(
                "SELECT account_id, message_id_header, subject, from_addr, date_ts, raw_size \
                 FROM messages WHERE id = ?1",
                params![msg_id],
                |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        r.get::<_, Option<String>>(1)?,
                        r.get::<_, String>(2)?,
                        r.get::<_, String>(3)?,
                        r.get::<_, i64>(4)?,
                        r.get::<_, i64>(5)?.max(0) as u64,
                    ))
                },
            )
            .optional()?;

        let Some((account_id, mid_hdr, subject, from_addr, date_ts, raw_size)) = meta else {
            continue;
        };

        let key = normalize_dedup_key(
            &account_id,
            mid_hdr.as_deref(),
            &subject,
            &from_addr,
            date_ts,
        );

        let remaining = group_counts.get(&key).copied().unwrap_or(0);
        if remaining <= 1 {
            skipped_last_copy_count += 1;
            continue;
        }

        tx.execute(
            "DELETE FROM messages_fts WHERE message_id = ?1",
            params![msg_id],
        )?;
        tx.execute(
            "DELETE FROM message_labels WHERE message_id = ?1",
            params![msg_id],
        )?;
        tx.execute(
            "DELETE FROM message_attachments WHERE message_id = ?1",
            params![msg_id],
        )?;
        tx.execute("DELETE FROM messages WHERE id = ?1", params![msg_id])?;

        if let Some(count) = group_counts.get_mut(&key) {
            *count = count.saturating_sub(1);
        }
        removed_count += 1;
        reclaimed_bytes = reclaimed_bytes.saturating_add(raw_size);
    }

    tx.commit()?;

    Ok(DuplicateCleanupResult {
        removed_count,
        skipped_last_copy_count,
        reclaimed_bytes,
    })
}

fn map_candidate_row(r: &rusqlite::Row<'_>) -> rusqlite::Result<CandidateRow> {
    Ok(CandidateRow {
        id: r.get(0)?,
        account_id: r.get(1)?,
        folder_path: r.get(2)?,
        uid: r.get::<_, i64>(3)?.max(0) as u32,
        message_id_header: r.get(4)?,
        subject: r.get(5)?,
        from_addr: r.get(6)?,
        date_ts: r.get(7)?,
        raw_size: r.get::<_, i64>(8)?.max(0) as u64,
        is_starred: r.get::<_, i32>(9)? != 0,
        is_read: r.get::<_, i32>(10)? != 0,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{UpsertMessageInput, ops, schema};
    use plume_core::{AccountColor, AccountConfig, AccountProtocol, EmailAddress, MessageUid};

    fn setup_conn() -> Connection {
        let mut conn = Connection::open_in_memory().expect("open in-memory sqlite");
        schema::initialize_schema(&conn).expect("init schema");
        let cfg = AccountConfig {
            id: AccountId::new("gmail"),
            display_name: "Personal Gmail".to_owned(),
            email: EmailAddress::new(Some("Jiabin".to_owned()), "jiabin@gmail.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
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
        ops::upsert_account(&mut conn, &cfg).expect("insert gmail account");
        conn
    }

    #[allow(clippy::too_many_arguments)]
    fn insert_msg(
        conn: &mut Connection,
        id: &str,
        folder: &str,
        uid: u32,
        mid_header: Option<&str>,
        subject: &str,
        from_addr: &str,
        date_ts: i64,
        raw_size: u64,
        is_starred: bool,
        is_read: bool,
    ) {
        let input = UpsertMessageInput {
            id: MessageId::new(id),
            account_id: AccountId::new("gmail"),
            folder_path: FolderPath::new(folder),
            uid: MessageUid(uid),
            message_id_header: mid_header.map(ToOwned::to_owned),
            thread_id: format!("thread-{uid}"),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from_name: None,
            from_addr: from_addr.to_owned(),
            to: vec![],
            cc: vec![],
            date_ts,
            snippet: "snippet".to_owned(),
            text_body: "body".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read,
            is_starred,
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
            raw_size,
        };
        ops::upsert_message(conn, &input).expect("upsert message");
    }

    #[test]
    fn clean_database_returns_zero_groups_and_zero_reclaimable_bytes() {
        let mut conn = setup_conn();
        insert_msg(
            &mut conn,
            "gmail:INBOX:1",
            "INBOX",
            1,
            Some("<unique-1@example.com>"),
            "Hello",
            "alice@example.com",
            1_700_000_000,
            2048,
            false,
            true,
        );
        let report = scan_duplicate_messages(&conn, None, 50).expect("scan");
        assert_eq!(report.total_groups, 0);
        assert_eq!(report.total_redundant_copies, 0);
        assert_eq!(report.total_reclaimable_bytes, 0);
        assert!(report.groups.is_empty());
    }

    #[test]
    fn groups_by_message_id_header_and_fallback_key() {
        let mut conn = setup_conn();

        // Group 1: same message_id_header with case/whitespace differences
        insert_msg(
            &mut conn,
            "gmail:Archive:10",
            "Archive",
            10,
            Some("  <DUP-1@Example.com>  "),
            "Monthly Invoice",
            "billing@acme.io",
            1_700_000_100,
            4000,
            false,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:INBOX:11",
            "INBOX",
            11,
            Some("<dup-1@example.com>"),
            "Monthly Invoice",
            "billing@acme.io",
            1_700_000_100,
            4000,
            false,
            false,
        );

        // Group 2: empty/null message_id_header falls back to (account_id, subject, from_addr, date_ts)
        insert_msg(
            &mut conn,
            "gmail:Trash:20",
            "Trash",
            20,
            None,
            "  Weekly Digest ",
            "News@Example.com",
            1_700_000_200,
            1500,
            false,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:Archive:21",
            "Archive",
            21,
            Some("   "),
            "weekly digest",
            "news@example.com",
            1_700_000_200,
            1500,
            false,
            false,
        );

        let report = scan_duplicate_messages(&conn, None, 50).expect("scan");
        assert_eq!(report.total_groups, 2);
        assert_eq!(report.total_redundant_copies, 2);
        assert_eq!(report.total_reclaimable_bytes, 5500);

        // Sorted by reclaimable_bytes DESC -> Group 1 (4000) first, Group 2 (1500) second
        assert_eq!(
            report.groups[0].keep_copy.message_id.as_str(),
            "gmail:INBOX:11"
        );
        assert!(report.groups[0].keep_copy.is_canonical_keep);
        assert_eq!(report.groups[0].redundant_copies.len(), 1);
        assert_eq!(
            report.groups[0].redundant_copies[0].message_id.as_str(),
            "gmail:Archive:10"
        );
        assert!(!report.groups[0].redundant_copies[0].is_canonical_keep);

        assert_eq!(
            report.groups[1].keep_copy.message_id.as_str(),
            "gmail:Archive:21"
        );
        assert_eq!(
            report.groups[1].redundant_copies[0].message_id.as_str(),
            "gmail:Trash:20"
        );
    }

    #[test]
    fn canonical_ranking_prefers_inbox_then_starred_then_read() {
        let mut conn = setup_conn();

        // Same folder (Archive): starred beats unstarred
        insert_msg(
            &mut conn,
            "gmail:Archive:30",
            "Archive",
            30,
            Some("<star-test@example.com>"),
            "Star Test",
            "bob@example.com",
            1_700_000_300,
            1000,
            false,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:Archive:31",
            "Archive",
            31,
            Some("<star-test@example.com>"),
            "Star Test",
            "bob@example.com",
            1_700_000_300,
            1000,
            true,
            false,
        );

        // INBOX beats starred Archive and Trash
        insert_msg(
            &mut conn,
            "gmail:Trash:40",
            "Trash",
            40,
            Some("<folder-test@example.com>"),
            "Folder Test",
            "carol@example.com",
            1_700_000_400,
            2000,
            true,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:Archive:41",
            "Archive",
            41,
            Some("<folder-test@example.com>"),
            "Folder Test",
            "carol@example.com",
            1_700_000_400,
            2000,
            true,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:INBOX:42",
            "INBOX",
            42,
            Some("<folder-test@example.com>"),
            "Folder Test",
            "carol@example.com",
            1_700_000_400,
            2000,
            false,
            false,
        );

        let report = scan_duplicate_messages(&conn, None, 50).expect("scan");
        assert_eq!(report.total_groups, 2);

        let folder_group = report
            .groups
            .iter()
            .find(|g| g.subject == "Folder Test")
            .expect("folder group");
        assert_eq!(folder_group.keep_copy.message_id.as_str(), "gmail:INBOX:42");
        assert_eq!(folder_group.redundant_copies.len(), 2);

        let star_group = report
            .groups
            .iter()
            .find(|g| g.subject == "Star Test")
            .expect("star group");
        assert_eq!(star_group.keep_copy.message_id.as_str(), "gmail:Archive:31");
    }

    #[test]
    fn cleanup_enforces_last_copy_safety_invariant() {
        let mut conn = setup_conn();

        // 3 copies in one duplicate group
        insert_msg(
            &mut conn,
            "gmail:INBOX:50",
            "INBOX",
            50,
            Some("<triple@example.com>"),
            "Triple Copy",
            "dave@example.com",
            1_700_000_500,
            3000,
            false,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:Archive:51",
            "Archive",
            51,
            Some("<triple@example.com>"),
            "Triple Copy",
            "dave@example.com",
            1_700_000_500,
            3000,
            false,
            true,
        );
        insert_msg(
            &mut conn,
            "gmail:Trash:52",
            "Trash",
            52,
            Some("<triple@example.com>"),
            "Triple Copy",
            "dave@example.com",
            1_700_000_500,
            3000,
            false,
            true,
        );

        // Pass ALL 3 message IDs: must remove 2 and skip the final remaining copy
        let result = cleanup_duplicate_messages(
            &mut conn,
            &[
                MessageId::new("gmail:Trash:52"),
                MessageId::new("gmail:Archive:51"),
                MessageId::new("gmail:INBOX:50"),
            ],
        )
        .expect("cleanup");

        assert_eq!(result.removed_count, 2);
        assert_eq!(result.skipped_last_copy_count, 1);
        assert_eq!(result.reclaimed_bytes, 6000);

        // Verify the final copy still exists in SQLite
        let remaining_count: i64 = conn
            .query_row("SELECT COUNT(*) FROM messages", [], |r| r.get(0))
            .expect("count messages");
        assert_eq!(remaining_count, 1);
        assert!(
            ops::get_message_summary(&mut conn, &MessageId::new("gmail:INBOX:50")).is_ok(),
            "last copy must remain intact"
        );

        // Subsequent scan must report 0 duplicate groups
        let after = scan_duplicate_messages(&conn, None, 50).expect("scan after cleanup");
        assert_eq!(after.total_groups, 0);
        assert_eq!(after.total_redundant_copies, 0);
    }
}
