use crate::{EnqueueOfflineMutationInput, StoreResult};
use plume_core::{
    AccountConfig, AccountId, FolderPath, MessageId, MessageUid, OFFLINE_MUTATION_MAX_ATTEMPTS,
    OfflineMutationItem, OfflineMutationKind, OfflineMutationPayload, OfflineMutationStatus,
    OfflineQueueSnapshot, coalesce_flag_values, coalesce_label_diff, next_retry_delay_secs,
};
use rusqlite::{Connection, OptionalExtension, Row, params};

fn row_to_offline_mutation(row: &Row<'_>) -> rusqlite::Result<OfflineMutationItem> {
    let id: String = row.get(0)?;
    let account_id: String = row.get(1)?;
    let message_id: String = row.get(2)?;
    let folder_path: String = row.get(3)?;
    let uid: i64 = row.get(4)?;
    let subject: String = row.get(5)?;
    let kind_raw: String = row.get(6)?;
    let payload_json: String = row.get(7)?;
    let status_raw: String = row.get(8)?;
    let attempts: i64 = row.get(9)?;
    let max_attempts: i64 = row.get(10)?;
    let next_retry_ts: Option<i64> = row.get(11)?;
    let last_error: Option<String> = row.get(12)?;
    let created_at_ts: i64 = row.get(13)?;
    let updated_at_ts: i64 = row.get(14)?;
    let config_json: Option<String> = row.get(15)?;

    let account_display_name = config_json
        .as_deref()
        .and_then(|j| serde_json::from_str::<AccountConfig>(j).ok())
        .map(|cfg| cfg.display_name);

    let payload: OfflineMutationPayload = serde_json::from_str(&payload_json).map_err(|e| {
        rusqlite::Error::FromSqlConversionFailure(7, rusqlite::types::Type::Text, Box::new(e))
    })?;
    let kind = OfflineMutationKind::from_db_str(&kind_raw).unwrap_or_else(|| payload.kind());
    let status =
        OfflineMutationStatus::from_db_str(&status_raw).unwrap_or(OfflineMutationStatus::Pending);

    Ok(OfflineMutationItem {
        id,
        account_id: AccountId::new(account_id),
        account_display_name,
        message_id: MessageId::new(message_id),
        folder_path: FolderPath::new(folder_path),
        uid: MessageUid(uid.max(0) as u32),
        subject,
        kind,
        payload,
        status,
        attempts: attempts.max(0) as u32,
        max_attempts: max_attempts.max(1) as u32,
        next_retry_ts,
        last_error,
        created_at_ts,
        updated_at_ts,
    })
}

const SELECT_OFFLINE_MUTATION_COLS: &str = "
    pm.id, pm.account_id, pm.message_id, pm.folder_path, pm.uid, pm.subject,
    pm.kind, pm.payload_json, pm.status, pm.attempts, pm.max_attempts,
    pm.next_retry_ts, pm.last_error, pm.created_at_ts, pm.updated_at_ts,
    a.config_json
    FROM pending_mutations pm
    LEFT JOIN accounts a ON a.id = pm.account_id
";

pub fn get_offline_mutation(
    conn: &mut Connection,
    id: &str,
) -> StoreResult<Option<OfflineMutationItem>> {
    let sql = format!("SELECT {SELECT_OFFLINE_MUTATION_COLS} WHERE pm.id = ?1");
    let item = conn
        .query_row(&sql, [id], row_to_offline_mutation)
        .optional()?;
    Ok(item)
}

pub fn enqueue_offline_mutation(
    conn: &mut Connection,
    input: &EnqueueOfflineMutationInput,
    now_ts: i64,
) -> StoreResult<Option<OfflineMutationItem>> {
    let tx = conn.transaction()?;
    let kind = input.payload.kind();
    let max_attempts = input
        .max_attempts
        .unwrap_or(OFFLINE_MUTATION_MAX_ATTEMPTS)
        .max(1);
    let desired_status = input.status.unwrap_or(OfflineMutationStatus::Pending);
    let initial_attempts = input.attempts.unwrap_or(0);
    let default_next_retry = match desired_status {
        OfflineMutationStatus::Failed => None,
        OfflineMutationStatus::Pending | OfflineMutationStatus::Retrying => Some(
            input
                .next_retry_ts
                .unwrap_or_else(|| now_ts + next_retry_delay_secs(initial_attempts)),
        ),
    };

    // Delete supersedes earlier non-retrying flag, label, or move mutations on the same message.
    // If an earlier non-retrying MoveMessage was pending, inherit its original remote source folder
    // so the server receives the delete against the folder where the message still actually lives.
    // Never overwrite or delete an in-flight 'retrying' row; let it finish sequentially.
    let mut effective_folder = input.folder_path.as_str().to_owned();
    if kind == OfflineMutationKind::DeleteMessage {
        if let Some(orig_move_folder) = tx
            .query_row(
                "SELECT folder_path
                 FROM pending_mutations
                 WHERE account_id = ?1 AND message_id = ?2 AND kind = 'move_message'
                   AND status != 'retrying'
                 ORDER BY created_at_ts ASC
                 LIMIT 1",
                params![input.account_id.as_str(), input.message_id.as_str()],
                |r| r.get::<_, String>(0),
            )
            .optional()?
        {
            effective_folder = orig_move_folder;
        }
        tx.execute(
            "DELETE FROM pending_mutations
             WHERE account_id = ?1 AND message_id = ?2 AND kind != 'delete_message'
               AND status != 'retrying'",
            params![input.account_id.as_str(), input.message_id.as_str()],
        )?;
    } else if matches!(
        kind,
        OfflineMutationKind::SetFlags | OfflineMutationKind::SetLabels
    ) {
        // If a non-retrying MoveMessage is still pending for this message, the server still
        // holds the message in the move's original remote folder under its pre-move UID.
        // Inherit that original folder so SetFlags/SetLabels replay before MoveMessage.
        if let Some(orig_move_folder) = tx
            .query_row(
                "SELECT folder_path
                 FROM pending_mutations
                 WHERE account_id = ?1 AND message_id = ?2 AND kind = 'move_message'
                   AND status != 'retrying'
                 ORDER BY created_at_ts ASC
                 LIMIT 1",
                params![input.account_id.as_str(), input.message_id.as_str()],
                |r| r.get::<_, String>(0),
            )
            .optional()?
        {
            effective_folder = orig_move_folder;
        }
    }

    // Check for an existing non-retrying row with the same (account_id, message_id, kind) to
    // coalesce. In-flight 'retrying' rows are never overwritten or deleted; a new 'pending' row
    // is inserted instead and held behind the in-flight row until it completes.
    let existing: Option<(String, String, String)> = tx
        .query_row(
            "SELECT id, folder_path, payload_json
             FROM pending_mutations
             WHERE account_id = ?1 AND message_id = ?2 AND kind = ?3
               AND status != 'retrying'
             ORDER BY created_at_ts ASC
             LIMIT 1",
            params![
                input.account_id.as_str(),
                input.message_id.as_str(),
                kind.as_str(),
            ],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)),
        )
        .optional()?;

    let final_id = if let Some((existing_id, existing_folder, existing_payload_json)) = existing {
        let existing_payload: Option<OfflineMutationPayload> =
            serde_json::from_str(&existing_payload_json).ok();
        let (merged_folder, merged_payload) = match (&existing_payload, &input.payload) {
            (
                Some(OfflineMutationPayload::SetFlags {
                    read: er,
                    starred: es,
                }),
                OfflineMutationPayload::SetFlags {
                    read: ir,
                    starred: is_,
                },
            ) => {
                let (read, starred) = coalesce_flag_values(*er, *es, *ir, *is_);
                (
                    effective_folder.clone(),
                    OfflineMutationPayload::SetFlags { read, starred },
                )
            }
            (
                Some(OfflineMutationPayload::SetLabels {
                    message_id_header: emid,
                    added: ea,
                    removed: er,
                }),
                OfflineMutationPayload::SetLabels {
                    message_id_header: imid,
                    added: ia,
                    removed: ir,
                },
            ) => {
                let (added, removed) = coalesce_label_diff(ea, er, ia, ir);
                if added.is_empty() && removed.is_empty() {
                    tx.execute(
                        "DELETE FROM pending_mutations WHERE id = ?1",
                        [&existing_id],
                    )?;
                    tx.commit()?;
                    return Ok(None);
                }
                (
                    effective_folder.clone(),
                    OfflineMutationPayload::SetLabels {
                        message_id_header: imid.clone().or_else(|| emid.clone()),
                        added,
                        removed,
                    },
                )
            }
            (
                Some(OfflineMutationPayload::MoveMessage { .. }),
                OfflineMutationPayload::MoveMessage { to_folder },
            ) => {
                // Moving back to the original remote folder cancels out the pending move.
                if existing_folder == to_folder.as_str() {
                    tx.execute(
                        "DELETE FROM pending_mutations WHERE id = ?1",
                        [&existing_id],
                    )?;
                    tx.commit()?;
                    return Ok(None);
                }
                // Keep the original remote source folder so replay moves from where the server
                // still believes the message lives to the newest destination.
                (
                    existing_folder,
                    OfflineMutationPayload::MoveMessage {
                        to_folder: to_folder.clone(),
                    },
                )
            }
            (
                Some(OfflineMutationPayload::DeleteMessage),
                OfflineMutationPayload::DeleteMessage,
            ) => (existing_folder, OfflineMutationPayload::DeleteMessage),
            _ => (effective_folder.clone(), input.payload.clone()),
        };

        let merged_json = serde_json::to_string(&merged_payload)?;
        tx.execute(
            "UPDATE pending_mutations
             SET folder_path = ?2,
                 uid = ?3,
                 subject = CASE WHEN ?4 != '' THEN ?4 ELSE subject END,
                 payload_json = ?5,
                 status = ?6,
                 attempts = ?7,
                 max_attempts = ?8,
                 next_retry_ts = ?9,
                 last_error = ?10,
                 updated_at_ts = MAX(updated_at_ts + 1, ?11)
             WHERE id = ?1",
            params![
                existing_id,
                merged_folder,
                i64::from(input.uid.0),
                input.subject,
                merged_json,
                desired_status.as_str(),
                i64::from(initial_attempts),
                i64::from(max_attempts),
                default_next_retry,
                input.last_error.as_deref(),
                now_ts,
            ],
        )?;
        existing_id
    } else {
        let is_noop = match &input.payload {
            OfflineMutationPayload::SetLabels { added, removed, .. } => {
                added.is_empty() && removed.is_empty()
            }
            OfflineMutationPayload::SetFlags { read, starred } => {
                read.is_none() && starred.is_none()
            }
            _ => false,
        };
        if is_noop {
            tx.commit()?;
            return Ok(None);
        }

        let new_id = input
            .id
            .clone()
            .unwrap_or_else(|| uuid::Uuid::new_v4().to_string());
        let payload_json = serde_json::to_string(&input.payload)?;
        tx.execute(
            "INSERT INTO pending_mutations (
                id, account_id, message_id, folder_path, uid, subject,
                kind, payload_json, status, attempts, max_attempts,
                next_retry_ts, last_error, created_at_ts, updated_at_ts
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?14)",
            params![
                new_id,
                input.account_id.as_str(),
                input.message_id.as_str(),
                effective_folder,
                i64::from(input.uid.0),
                input.subject,
                kind.as_str(),
                payload_json,
                desired_status.as_str(),
                i64::from(initial_attempts),
                i64::from(max_attempts),
                default_next_retry,
                input.last_error.as_deref(),
                now_ts,
            ],
        )?;
        new_id
    };

    tx.commit()?;
    get_offline_mutation(conn, &final_id)
}

pub fn list_offline_mutations(conn: &mut Connection) -> StoreResult<OfflineQueueSnapshot> {
    let sql = format!(
        "SELECT {SELECT_OFFLINE_MUTATION_COLS}
         ORDER BY
            CASE pm.status
                WHEN 'failed' THEN 0
                WHEN 'retrying' THEN 1
                ELSE 2
            END ASC,
            pm.created_at_ts ASC"
    );
    let mut stmt = conn.prepare(&sql)?;
    let items = stmt
        .query_map([], row_to_offline_mutation)?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(OfflineQueueSnapshot::from_items(items))
}

pub fn list_due_offline_mutations(
    conn: &mut Connection,
    now_ts: i64,
    limit: usize,
) -> StoreResult<Vec<OfflineMutationItem>> {
    let sql = format!(
        "SELECT {SELECT_OFFLINE_MUTATION_COLS}
         WHERE pm.status = 'pending'
           AND (pm.next_retry_ts IS NULL OR pm.next_retry_ts <= ?1)
           AND NOT EXISTS (
               SELECT 1 FROM pending_mutations r
               WHERE r.account_id = pm.account_id
                 AND r.message_id = pm.message_id
                 AND r.status = 'retrying'
           )
         ORDER BY
            CASE pm.kind
                WHEN 'set_flags' THEN 0
                WHEN 'set_labels' THEN 1
                WHEN 'move_message' THEN 2
                WHEN 'delete_message' THEN 3
                ELSE 4
            END ASC,
            pm.created_at_ts ASC
         LIMIT ?2"
    );
    let mut stmt = conn.prepare(&sql)?;
    let items = stmt
        .query_map(
            params![now_ts, limit.max(1) as i64],
            row_to_offline_mutation,
        )?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    Ok(items)
}

pub fn mark_offline_mutation_retrying(
    conn: &mut Connection,
    id: &str,
    now_ts: i64,
) -> StoreResult<Option<OfflineMutationItem>> {
    let changed = conn.execute(
        "UPDATE pending_mutations
         SET status = 'retrying', updated_at_ts = MAX(updated_at_ts + 1, ?2)
         WHERE id = ?1
           AND status = 'pending'
           AND NOT EXISTS (
               SELECT 1 FROM pending_mutations r
               WHERE r.account_id = pending_mutations.account_id
                 AND r.message_id = pending_mutations.message_id
                 AND r.status = 'retrying'
                 AND r.id != pending_mutations.id
           )",
        params![id, now_ts],
    )?;
    if changed == 0 {
        return Ok(None);
    }
    get_offline_mutation(conn, id)
}

pub fn requeue_stale_retrying_mutations(
    conn: &mut Connection,
    stale_before_ts: Option<i64>,
    now_ts: i64,
) -> StoreResult<usize> {
    let changed = if let Some(cutoff) = stale_before_ts {
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 next_retry_ts = ?1,
                 updated_at_ts = MAX(updated_at_ts + 1, ?1)
             WHERE status = 'retrying' AND updated_at_ts <= ?2",
            params![now_ts, cutoff],
        )?
    } else {
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 next_retry_ts = ?1,
                 updated_at_ts = MAX(updated_at_ts + 1, ?1)
             WHERE status = 'retrying'",
            params![now_ts],
        )?
    };
    Ok(changed)
}

pub fn complete_offline_mutation(
    conn: &mut Connection,
    id: &str,
    expected_updated_at_ts: Option<i64>,
) -> StoreResult<bool> {
    if let Some(expected_ts) = expected_updated_at_ts {
        let changed = conn.execute(
            "DELETE FROM pending_mutations
             WHERE id = ?1 AND status = 'retrying' AND updated_at_ts = ?2",
            params![id, expected_ts],
        )?;
        if changed > 0 {
            return Ok(true);
        }
        // Row was either already removed or coalesced during replay. If it somehow remained
        // in 'retrying' with a different updated_at_ts, return it to 'pending' so the newer
        // mutation is replayed.
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 next_retry_ts = updated_at_ts
             WHERE id = ?1 AND status = 'retrying'",
            [id],
        )?;
        Ok(false)
    } else {
        let changed = conn.execute("DELETE FROM pending_mutations WHERE id = ?1", [id])?;
        Ok(changed > 0)
    }
}

pub fn reschedule_offline_mutation(
    conn: &mut Connection,
    id: &str,
    error: &str,
    now_ts: i64,
    expected_updated_at_ts: Option<i64>,
) -> StoreResult<Option<OfflineMutationItem>> {
    let meta: Option<(i64, i64, String, i64)> = conn
        .query_row(
            "SELECT attempts, max_attempts, status, updated_at_ts
             FROM pending_mutations WHERE id = ?1",
            [id],
            |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)),
        )
        .optional()?;
    let Some((attempts_raw, max_raw, status_raw, current_updated_at)) = meta else {
        return Ok(None);
    };
    if let Some(expected_ts) = expected_updated_at_ts
        && (status_raw != "retrying" || current_updated_at != expected_ts)
    {
        // A newer mutation coalesced onto this row during replay; keep its pending state intact.
        return get_offline_mutation(conn, id);
    }

    let next_attempts = (attempts_raw.max(0) as u32).saturating_add(1);
    let max_attempts = max_raw.max(1) as u32;

    if next_attempts >= max_attempts {
        if let Some(expected_ts) = expected_updated_at_ts {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'failed',
                     attempts = ?2,
                     next_retry_ts = NULL,
                     last_error = ?3,
                     updated_at_ts = MAX(updated_at_ts + 1, ?4)
                 WHERE id = ?1 AND status = 'retrying' AND updated_at_ts = ?5",
                params![id, i64::from(next_attempts), error, now_ts, expected_ts],
            )?;
        } else {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'failed',
                     attempts = ?2,
                     next_retry_ts = NULL,
                     last_error = ?3,
                     updated_at_ts = MAX(updated_at_ts + 1, ?4)
                 WHERE id = ?1",
                params![id, i64::from(next_attempts), error, now_ts],
            )?;
        }
    } else {
        let delay = next_retry_delay_secs(next_attempts.saturating_sub(1));
        let next_retry = now_ts + delay;
        if let Some(expected_ts) = expected_updated_at_ts {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'pending',
                     attempts = ?2,
                     next_retry_ts = ?3,
                     last_error = ?4,
                     updated_at_ts = MAX(updated_at_ts + 1, ?5)
                 WHERE id = ?1 AND status = 'retrying' AND updated_at_ts = ?6",
                params![
                    id,
                    i64::from(next_attempts),
                    next_retry,
                    error,
                    now_ts,
                    expected_ts
                ],
            )?;
        } else {
            conn.execute(
                "UPDATE pending_mutations
                 SET status = 'pending',
                     attempts = ?2,
                     next_retry_ts = ?3,
                     last_error = ?4,
                     updated_at_ts = MAX(updated_at_ts + 1, ?5)
                 WHERE id = ?1",
                params![id, i64::from(next_attempts), next_retry, error, now_ts],
            )?;
        }
    }

    get_offline_mutation(conn, id)
}

pub fn force_retry_offline_mutations(
    conn: &mut Connection,
    mutation_id: Option<&str>,
    now_ts: i64,
) -> StoreResult<Vec<OfflineMutationItem>> {
    if let Some(id) = mutation_id {
        let changed = conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 attempts = CASE WHEN attempts >= max_attempts THEN 0 ELSE attempts END,
                 next_retry_ts = ?2,
                 updated_at_ts = MAX(updated_at_ts + 1, ?2)
             WHERE id = ?1 AND status IN ('pending', 'failed')",
            params![id, now_ts],
        )?;
        if changed == 0 {
            return Ok(Vec::new());
        }
        Ok(get_offline_mutation(conn, id)?.into_iter().collect())
    } else {
        conn.execute(
            "UPDATE pending_mutations
             SET status = 'pending',
                 attempts = CASE WHEN attempts >= max_attempts THEN 0 ELSE attempts END,
                 next_retry_ts = ?1,
                 updated_at_ts = MAX(updated_at_ts + 1, ?1)
             WHERE status IN ('pending', 'failed')",
            params![now_ts],
        )?;
        let sql = format!(
            "SELECT {SELECT_OFFLINE_MUTATION_COLS}
             WHERE pm.status = 'pending'
               AND NOT EXISTS (
                   SELECT 1 FROM pending_mutations r
                   WHERE r.account_id = pm.account_id
                     AND r.message_id = pm.message_id
                     AND r.status = 'retrying'
               )
             ORDER BY
                CASE pm.kind
                    WHEN 'set_flags' THEN 0
                    WHEN 'set_labels' THEN 1
                    WHEN 'move_message' THEN 2
                    WHEN 'delete_message' THEN 3
                    ELSE 4
                END ASC,
                pm.created_at_ts ASC"
        );
        let mut stmt = conn.prepare(&sql)?;
        let items = stmt
            .query_map([], row_to_offline_mutation)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(items)
    }
}

pub fn discard_offline_mutation(conn: &mut Connection, id: &str) -> StoreResult<bool> {
    let changed = conn.execute("DELETE FROM pending_mutations WHERE id = ?1", [id])?;
    Ok(changed > 0)
}
