use crate::{StoreError, StoreResult};
use plume_core::{AccountId, OutboxId, OutboxItem, OutboxStatus, SendRequest};
use rusqlite::{Connection, OptionalExtension, Row, params};

pub fn enqueue_outbox(
    conn: &mut Connection,
    req: &SendRequest,
    now_ts: i64,
    default_undo_secs: u64,
) -> StoreResult<OutboxItem> {
    // Idempotency: if idempotency_key already exists, return the existing item.
    if let Some(existing) = get_outbox_by_key(conn, &req.idempotency_key)? {
        return Ok(existing);
    }

    let id = OutboxId::new(uuid::Uuid::new_v4().to_string());
    let payload_json = serde_json::to_string(req)?;
    let (status, undo_until_ts, send_at_ts) = if let Some(send_at) = req.send_at_ts {
        if send_at > now_ts {
            (OutboxStatus::Scheduled, None, Some(send_at))
        } else {
            (OutboxStatus::Queued, None, None)
        }
    } else {
        let undo_secs = req.undo_window_secs.unwrap_or(default_undo_secs);
        if undo_secs > 0 {
            (
                OutboxStatus::UndoWindow,
                Some(now_ts + undo_secs as i64),
                None,
            )
        } else {
            (OutboxStatus::Queued, None, None)
        }
    };

    let status_str = outbox_status_str(status);
    conn.execute(
        "INSERT INTO outbox (id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, created_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 0, ?8, ?8)",
        params![
            id.as_str(),
            &req.idempotency_key,
            req.account_id.as_str(),
            payload_json,
            status_str,
            undo_until_ts,
            send_at_ts,
            now_ts
        ],
    )?;

    get_outbox_by_id(conn, &id)
}

pub fn cancel_outbox(
    conn: &mut Connection,
    outbox_id: &OutboxId,
    now_ts: i64,
) -> StoreResult<OutboxItem> {
    let item = get_outbox_by_id(conn, outbox_id)?;
    match item.status {
        OutboxStatus::UndoWindow | OutboxStatus::Scheduled | OutboxStatus::Queued => {
            conn.execute(
                "UPDATE outbox SET status = 'canceled', updated_at_ts = ?2 WHERE id = ?1",
                params![outbox_id.as_str(), now_ts],
            )?;
            get_outbox_by_id(conn, outbox_id)
        }
        other => Err(StoreError::InvalidState(format!(
            "cannot cancel outbox item in state '{other:?}'"
        ))),
    }
}

pub fn retry_outbox(
    conn: &mut Connection,
    outbox_id: &OutboxId,
    now_ts: i64,
) -> StoreResult<OutboxItem> {
    let item = get_outbox_by_id(conn, outbox_id)?;
    if item.status != OutboxStatus::Failed {
        return Err(StoreError::InvalidState(format!(
            "cannot retry outbox item in state '{:?}'",
            item.status
        )));
    }
    conn.execute(
        "UPDATE outbox
         SET status = 'queued', last_error = NULL, undo_until_ts = NULL, send_at_ts = NULL, updated_at_ts = ?2
         WHERE id = ?1",
        params![outbox_id.as_str(), now_ts],
    )?;
    get_outbox_by_id(conn, outbox_id)
}

pub fn discard_outbox(conn: &mut Connection, outbox_id: &OutboxId) -> StoreResult<OutboxItem> {
    let item = get_outbox_by_id(conn, outbox_id)?;
    match item.status {
        OutboxStatus::Failed | OutboxStatus::Canceled => {
            conn.execute(
                "DELETE FROM outbox WHERE id = ?1",
                params![outbox_id.as_str()],
            )?;
            Ok(item)
        }
        other => Err(StoreError::InvalidState(format!(
            "cannot discard outbox item in state '{other:?}'"
        ))),
    }
}

pub fn get_outbox_request(
    conn: &mut Connection,
    outbox_id: &OutboxId,
) -> StoreResult<(OutboxItem, SendRequest)> {
    let payload_json: String = conn
        .query_row(
            "SELECT payload_json FROM outbox WHERE id = ?1",
            params![outbox_id.as_str()],
            |r| r.get(0),
        )
        .optional()?
        .ok_or_else(|| StoreError::NotFound(format!("outbox '{outbox_id}'")))?;
    let req: SendRequest = serde_json::from_str(&payload_json)?;
    let item = get_outbox_by_id(conn, outbox_id)?;
    Ok((item, req))
}

pub fn promote_due_outbox(conn: &mut Connection, now_ts: i64) -> StoreResult<Vec<OutboxItem>> {
    let ids: Vec<OutboxId> = {
        let mut stmt = conn.prepare(
            "SELECT id FROM outbox
             WHERE (status = 'undo_window' AND undo_until_ts <= ?1)
                OR (status = 'scheduled' AND send_at_ts <= ?1)",
        )?;
        let rows = stmt
            .query_map(params![now_ts], |r| {
                Ok(OutboxId::new(r.get::<_, String>(0)?))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        drop(stmt);
        rows
    };
    let mut promoted = Vec::new();
    for id in ids {
        conn.execute(
            "UPDATE outbox SET status = 'queued', updated_at_ts = ?2 WHERE id = ?1",
            params![id.as_str(), now_ts],
        )?;
        promoted.push(get_outbox_by_id(conn, &id)?);
    }
    Ok(promoted)
}

pub fn claim_next_queued_outbox(
    conn: &mut Connection,
    now_ts: i64,
) -> StoreResult<Option<(OutboxItem, SendRequest)>> {
    let row: Option<(String, String)> = conn
        .query_row(
            "SELECT id, payload_json FROM outbox WHERE status = 'queued' ORDER BY created_at_ts ASC LIMIT 1",
            [],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    let Some((id_str, payload_json)) = row else {
        return Ok(None);
    };
    let id = OutboxId::new(id_str);
    conn.execute(
        "UPDATE outbox SET status = 'sending', attempts = attempts + 1, updated_at_ts = ?2 WHERE id = ?1",
        params![id.as_str(), now_ts],
    )?;
    let item = get_outbox_by_id(conn, &id)?;
    let req: SendRequest = serde_json::from_str(&payload_json)?;
    Ok(Some((item, req)))
}

pub fn update_outbox_status(
    conn: &mut Connection,
    outbox_id: &OutboxId,
    status: OutboxStatus,
    last_error: Option<&str>,
    now_ts: i64,
) -> StoreResult<OutboxItem> {
    conn.execute(
        "UPDATE outbox SET status = ?2, last_error = ?3, updated_at_ts = ?4 WHERE id = ?1",
        params![
            outbox_id.as_str(),
            outbox_status_str(status),
            last_error,
            now_ts
        ],
    )?;
    get_outbox_by_id(conn, outbox_id)
}

pub fn list_outbox(conn: &mut Connection, pending_only: bool) -> StoreResult<Vec<OutboxItem>> {
    let sql = if pending_only {
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox
         WHERE status IN ('undo_window', 'scheduled', 'queued', 'sending', 'sent')
         ORDER BY created_at_ts DESC"
    } else {
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox ORDER BY created_at_ts DESC LIMIT 100"
    };
    let mut stmt = conn.prepare(sql)?;
    let rows = stmt.query_map([], map_outbox_item)?;
    let mut out = Vec::new();
    for r in rows {
        out.push(r?);
    }
    Ok(out)
}

pub fn list_pending_outbox_upload_ids(
    conn: &mut Connection,
) -> StoreResult<std::collections::HashSet<String>> {
    let mut stmt = conn.prepare(
        "SELECT payload_json
         FROM outbox
         WHERE status IN ('undo_window', 'scheduled', 'queued', 'sending')",
    )?;
    let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
    let mut ids = std::collections::HashSet::new();
    for row in rows {
        let payload_json = row?;
        if let Ok(req) = serde_json::from_str::<SendRequest>(&payload_json) {
            for att in req.attachments {
                if !att.upload_id.is_empty() {
                    ids.insert(att.upload_id);
                }
            }
        }
    }
    Ok(ids)
}

fn get_outbox_by_id(conn: &mut Connection, id: &OutboxId) -> StoreResult<OutboxItem> {
    conn.query_row(
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox WHERE id = ?1",
        params![id.as_str()],
        map_outbox_item,
    )
    .optional()?
    .ok_or_else(|| StoreError::NotFound(format!("outbox '{id}'")))
}

fn get_outbox_by_key(conn: &mut Connection, key: &str) -> StoreResult<Option<OutboxItem>> {
    conn.query_row(
        "SELECT id, idempotency_key, account_id, payload_json, status, undo_until_ts, send_at_ts, attempts, last_error, created_at_ts, updated_at_ts
         FROM outbox WHERE idempotency_key = ?1",
        params![key],
        map_outbox_item,
    )
    .optional()
    .map_err(StoreError::from)
}

fn map_outbox_item(r: &Row<'_>) -> rusqlite::Result<OutboxItem> {
    let payload_json: String = r.get(3)?;
    let payload: SendRequest = serde_json::from_str(&payload_json).unwrap_or(SendRequest {
        account_id: AccountId::new(""),
        idempotency_key: String::new(),
        to: Vec::new(),
        cc: Vec::new(),
        bcc: Vec::new(),
        subject: String::new(),
        text_body: String::new(),
        html_body: None,
        in_reply_to: None,
        references: Vec::new(),
        attachments: Vec::new(),
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    });
    let status_str: String = r.get(4)?;
    let status = parse_outbox_status(&status_str);
    Ok(OutboxItem {
        id: OutboxId::new(r.get::<_, String>(0)?),
        idempotency_key: r.get(1)?,
        account_id: AccountId::new(r.get::<_, String>(2)?),
        subject: payload.subject,
        to: payload.to,
        status,
        undo_until_ts: r.get(5)?,
        send_at_ts: r.get(6)?,
        attempts: r.get(7)?,
        last_error: r.get(8)?,
        created_at_ts: r.get(9)?,
        updated_at_ts: r.get(10)?,
    })
}

fn outbox_status_str(status: OutboxStatus) -> &'static str {
    match status {
        OutboxStatus::UndoWindow => "undo_window",
        OutboxStatus::Scheduled => "scheduled",
        OutboxStatus::Queued => "queued",
        OutboxStatus::Sending => "sending",
        OutboxStatus::Sent => "sent",
        OutboxStatus::ArchivedInSent => "archived_in_sent",
        OutboxStatus::Canceled => "canceled",
        OutboxStatus::Failed => "failed",
    }
}

fn parse_outbox_status(s: &str) -> OutboxStatus {
    match s {
        "undo_window" => OutboxStatus::UndoWindow,
        "scheduled" => OutboxStatus::Scheduled,
        "queued" => OutboxStatus::Queued,
        "sending" => OutboxStatus::Sending,
        "sent" => OutboxStatus::Sent,
        "archived_in_sent" => OutboxStatus::ArchivedInSent,
        "canceled" => OutboxStatus::Canceled,
        "failed" => OutboxStatus::Failed,
        _ => OutboxStatus::Queued,
    }
}
