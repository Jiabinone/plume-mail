#![forbid(unsafe_code)]

use crate::{StoreError, StoreResult};
use plume_core::{
    AccountId, EmailAddress, RecurrenceCadence, RecurringRunEntry, RecurringRunStatus,
    RecurringSchedule, compute_next_run_ts, validate_recurring_schedule,
};
use rusqlite::{Connection, OptionalExtension, Row, TransactionBehavior, params};

const DEFAULT_RUN_LOG_LIMIT: usize = 50;
const MAX_RUN_LOG_LIMIT: usize = 200;

fn map_schedule_row(r: &Row<'_>) -> rusqlite::Result<RecurringSchedule> {
    let to_json: String = r.get(3)?;
    let cc_json: String = r.get(4)?;
    let bcc_json: String = r.get(5)?;
    let cadence_str: String = r.get(8)?;
    let cadence = RecurrenceCadence::parse_strict(&cadence_str).ok_or_else(|| {
        rusqlite::Error::FromSqlConversionFailure(
            8,
            rusqlite::types::Type::Text,
            format!("invalid recurrence cadence: {cadence_str}").into(),
        )
    })?;

    let to: Vec<EmailAddress> = serde_json::from_str(&to_json).unwrap_or_default();
    let cc: Vec<EmailAddress> = serde_json::from_str(&cc_json).unwrap_or_default();
    let bcc: Vec<EmailAddress> = serde_json::from_str(&bcc_json).unwrap_or_default();

    Ok(RecurringSchedule {
        id: r.get(0)?,
        account_id: AccountId::new(r.get::<_, String>(1)?),
        title: r.get(2)?,
        to,
        cc,
        bcc,
        subject: r.get(6)?,
        text_body: r.get(7)?,
        cadence,
        hour: r.get::<_, u32>(9)? as u8,
        minute: r.get::<_, u32>(10)? as u8,
        tz_offset_minutes: r.get(11)?,
        weekday: r.get::<_, Option<u32>>(12)?.map(|v| v as u8),
        day_of_month: r.get::<_, Option<u32>>(13)?.map(|v| v as u8),
        enabled: r.get::<_, i32>(14)? != 0,
        next_run_ts: r.get(15)?,
        end_at_ts: r.get(16)?,
        max_runs: r.get::<_, Option<i64>>(17)?.map(|v| v.max(0) as u32),
        run_count: r.get::<_, i64>(18)?.max(0) as u32,
        last_run_ts: r.get(19)?,
        last_outbox_id: r.get(20)?,
        created_at_ts: r.get(21)?,
        updated_at_ts: r.get(22)?,
    })
}

fn map_run_row(r: &Row<'_>) -> rusqlite::Result<RecurringRunEntry> {
    let status_str: String = r.get(4)?;
    let status = RecurringRunStatus::parse_strict(&status_str).ok_or_else(|| {
        rusqlite::Error::FromSqlConversionFailure(
            4,
            rusqlite::types::Type::Text,
            format!("invalid recurring run status: {status_str}").into(),
        )
    })?;
    Ok(RecurringRunEntry {
        id: r.get(0)?,
        schedule_id: r.get(1)?,
        scheduled_for_ts: r.get(2)?,
        outbox_id: r.get(3)?,
        status,
        created_at_ts: r.get(5)?,
    })
}

const SCHEDULE_COLUMNS: &str = "id, account_id, title, to_json, cc_json, bcc_json, subject, text_body, cadence, hour, minute, tz_offset_minutes, weekday, day_of_month, enabled, next_run_ts, end_at_ts, max_runs, run_count, last_run_ts, last_outbox_id, created_at_ts, updated_at_ts";

pub fn list_recurring_schedules(
    conn: &Connection,
    account_id: Option<&str>,
) -> StoreResult<Vec<RecurringSchedule>> {
    let mut out = Vec::new();
    match account_id.map(str::trim).filter(|s| !s.is_empty()) {
        Some(acct) => {
            let sql = format!(
                "SELECT {SCHEDULE_COLUMNS} FROM recurring_schedules
                 WHERE account_id = ?1
                 ORDER BY enabled DESC, COALESCE(next_run_ts, 9223372036854775807) ASC, updated_at_ts DESC"
            );
            let mut stmt = conn.prepare(&sql)?;
            let rows = stmt.query_map(params![acct], map_schedule_row)?;
            for row in rows {
                out.push(row?);
            }
        }
        None => {
            let sql = format!(
                "SELECT {SCHEDULE_COLUMNS} FROM recurring_schedules
                 ORDER BY enabled DESC, COALESCE(next_run_ts, 9223372036854775807) ASC, updated_at_ts DESC"
            );
            let mut stmt = conn.prepare(&sql)?;
            let rows = stmt.query_map([], map_schedule_row)?;
            for row in rows {
                out.push(row?);
            }
        }
    }
    Ok(out)
}

pub fn get_recurring_schedule(
    conn: &Connection,
    schedule_id: &str,
) -> StoreResult<Option<RecurringSchedule>> {
    let sql = format!("SELECT {SCHEDULE_COLUMNS} FROM recurring_schedules WHERE id = ?1");
    conn.query_row(&sql, params![schedule_id], map_schedule_row)
        .optional()
        .map_err(StoreError::from)
}

pub fn upsert_recurring_schedule(
    conn: &mut Connection,
    schedule: &RecurringSchedule,
    now_ts: i64,
) -> StoreResult<RecurringSchedule> {
    validate_recurring_schedule(schedule).map_err(|e| StoreError::InvalidState(e.to_string()))?;

    let mut normalized = schedule.clone();
    normalized.title = normalized.title.trim().to_owned();
    normalized.subject = normalized.subject.trim().to_owned();
    normalized.to = normalized
        .to
        .into_iter()
        .map(|mut a| {
            a.address = a.address.trim().to_owned();
            a.name = a
                .name
                .map(|n| n.trim().to_owned())
                .filter(|n| !n.is_empty());
            a
        })
        .collect();
    normalized.cc = normalized
        .cc
        .into_iter()
        .map(|mut a| {
            a.address = a.address.trim().to_owned();
            a.name = a
                .name
                .map(|n| n.trim().to_owned())
                .filter(|n| !n.is_empty());
            a
        })
        .collect();
    normalized.bcc = normalized
        .bcc
        .into_iter()
        .map(|mut a| {
            a.address = a.address.trim().to_owned();
            a.name = a
                .name
                .map(|n| n.trim().to_owned())
                .filter(|n| !n.is_empty());
            a
        })
        .collect();

    if normalized.id.trim().is_empty() {
        normalized.id = uuid::Uuid::new_v4().to_string();
    } else {
        normalized.id = normalized.id.trim().to_owned();
    }

    let existing = get_recurring_schedule(conn, &normalized.id)?;
    if let Some(prev) = existing {
        normalized.created_at_ts = prev.created_at_ts;
        normalized.run_count = prev.run_count;
        normalized.last_run_ts = prev.last_run_ts;
        normalized.last_outbox_id = prev.last_outbox_id;
    } else {
        normalized.created_at_ts = if normalized.created_at_ts > 0 {
            normalized.created_at_ts
        } else {
            now_ts
        };
    }
    normalized.updated_at_ts = now_ts;

    if normalized.enabled {
        normalized.next_run_ts = compute_next_run_ts(&normalized, now_ts);
        if normalized.next_run_ts.is_none() {
            normalized.enabled = false;
        }
    } else {
        normalized.next_run_ts = None;
    }

    let to_json = serde_json::to_string(&normalized.to)?;
    let cc_json = serde_json::to_string(&normalized.cc)?;
    let bcc_json = serde_json::to_string(&normalized.bcc)?;

    conn.execute(
        "INSERT INTO recurring_schedules (
            id, account_id, title, to_json, cc_json, bcc_json, subject, text_body,
            cadence, hour, minute, tz_offset_minutes, weekday, day_of_month,
            enabled, next_run_ts, end_at_ts, max_runs, run_count, last_run_ts,
            last_outbox_id, created_at_ts, updated_at_ts
        ) VALUES (
            ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8,
            ?9, ?10, ?11, ?12, ?13, ?14,
            ?15, ?16, ?17, ?18, ?19, ?20,
            ?21, ?22, ?23
        )
        ON CONFLICT(id) DO UPDATE SET
            account_id = excluded.account_id,
            title = excluded.title,
            to_json = excluded.to_json,
            cc_json = excluded.cc_json,
            bcc_json = excluded.bcc_json,
            subject = excluded.subject,
            text_body = excluded.text_body,
            cadence = excluded.cadence,
            hour = excluded.hour,
            minute = excluded.minute,
            tz_offset_minutes = excluded.tz_offset_minutes,
            weekday = excluded.weekday,
            day_of_month = excluded.day_of_month,
            enabled = excluded.enabled,
            next_run_ts = excluded.next_run_ts,
            end_at_ts = excluded.end_at_ts,
            max_runs = excluded.max_runs,
            run_count = excluded.run_count,
            last_run_ts = excluded.last_run_ts,
            last_outbox_id = excluded.last_outbox_id,
            updated_at_ts = excluded.updated_at_ts",
        params![
            &normalized.id,
            normalized.account_id.as_str(),
            &normalized.title,
            to_json,
            cc_json,
            bcc_json,
            &normalized.subject,
            &normalized.text_body,
            normalized.cadence.as_str(),
            i64::from(normalized.hour),
            i64::from(normalized.minute),
            normalized.tz_offset_minutes,
            normalized.weekday.map(i64::from),
            normalized.day_of_month.map(i64::from),
            if normalized.enabled { 1i32 } else { 0i32 },
            normalized.next_run_ts,
            normalized.end_at_ts,
            normalized.max_runs.map(i64::from),
            i64::from(normalized.run_count),
            normalized.last_run_ts,
            &normalized.last_outbox_id,
            normalized.created_at_ts,
            normalized.updated_at_ts,
        ],
    )?;

    get_recurring_schedule(conn, &normalized.id)?
        .ok_or_else(|| StoreError::NotFound(format!("recurring schedule '{}'", normalized.id)))
}

pub fn delete_recurring_schedule(conn: &mut Connection, schedule_id: &str) -> StoreResult<bool> {
    let removed = conn.execute(
        "DELETE FROM recurring_schedules WHERE id = ?1",
        params![schedule_id],
    )?;
    Ok(removed > 0)
}

pub fn set_recurring_paused(
    conn: &mut Connection,
    schedule_id: &str,
    paused: bool,
    now_ts: i64,
) -> StoreResult<RecurringSchedule> {
    let mut sched = get_recurring_schedule(conn, schedule_id)?
        .ok_or_else(|| StoreError::NotFound(format!("recurring schedule '{schedule_id}'")))?;

    if paused {
        sched.enabled = false;
        sched.next_run_ts = None;
    } else {
        let Some(next_ts) = compute_next_run_ts(&sched, now_ts) else {
            return Err(StoreError::InvalidState(
                "schedule cannot be resumed because it reached max_runs or passed end_at_ts"
                    .to_owned(),
            ));
        };
        sched.enabled = true;
        sched.next_run_ts = Some(next_ts);
    }
    sched.updated_at_ts = now_ts;

    conn.execute(
        "UPDATE recurring_schedules
         SET enabled = ?2, next_run_ts = ?3, updated_at_ts = ?4
         WHERE id = ?1",
        params![
            &sched.id,
            if sched.enabled { 1i32 } else { 0i32 },
            sched.next_run_ts,
            sched.updated_at_ts,
        ],
    )?;

    Ok(sched)
}

/// Atomically claims due recurring schedules in an `IMMEDIATE` transaction,
/// advancing `run_count`, `last_run_ts`, and `next_run_ts` (auto-disabling on `max_runs` / `end_at_ts`).
/// Returns `(claimed_schedule, scheduled_for_ts)` pairs.
pub fn claim_due_recurring_schedules(
    conn: &mut Connection,
    now_ts: i64,
    limit: usize,
) -> StoreResult<Vec<(RecurringSchedule, i64)>> {
    let effective_limit = limit.clamp(1, 100);
    let tx = conn.transaction_with_behavior(TransactionBehavior::Immediate)?;

    let sql = format!(
        "SELECT {SCHEDULE_COLUMNS} FROM recurring_schedules
         WHERE enabled = 1 AND next_run_ts IS NOT NULL AND next_run_ts <= ?1
         ORDER BY next_run_ts ASC
         LIMIT ?2"
    );
    let due: Vec<RecurringSchedule> = {
        let mut stmt = tx.prepare(&sql)?;
        stmt.query_map(params![now_ts, effective_limit as i64], map_schedule_row)?
            .collect::<rusqlite::Result<Vec<_>>>()?
    };

    let mut claimed = Vec::with_capacity(due.len());
    for mut sched in due {
        let Some(scheduled_for_ts) = sched.next_run_ts else {
            continue;
        };
        let new_run_count = sched.run_count.saturating_add(1);
        let hit_max = sched.max_runs.is_some_and(|max| new_run_count >= max);
        sched.run_count = new_run_count;
        sched.last_run_ts = Some(now_ts);
        sched.updated_at_ts = now_ts;
        let next_ts = if hit_max {
            None
        } else {
            compute_next_run_ts(&sched, scheduled_for_ts.max(now_ts))
        };
        let new_enabled = next_ts.is_some() && !hit_max;
        sched.next_run_ts = next_ts;
        sched.enabled = new_enabled;

        let changed = tx.execute(
            "UPDATE recurring_schedules
             SET run_count = ?2, last_run_ts = ?3, next_run_ts = ?4, enabled = ?5, updated_at_ts = ?3
             WHERE id = ?1 AND enabled = 1 AND next_run_ts = ?6",
            params![
                &sched.id,
                i64::from(sched.run_count),
                now_ts,
                sched.next_run_ts,
                if sched.enabled { 1i32 } else { 0i32 },
                scheduled_for_ts,
            ],
        )?;
        if changed == 1 {
            claimed.push((sched, scheduled_for_ts));
        }
    }

    tx.commit()?;
    Ok(claimed)
}

pub fn record_recurring_run(
    conn: &mut Connection,
    schedule_id: &str,
    scheduled_for_ts: i64,
    outbox_id: Option<&str>,
    status: RecurringRunStatus,
    created_at_ts: i64,
) -> StoreResult<RecurringRunEntry> {
    let id = uuid::Uuid::new_v4().to_string();
    conn.execute(
        "INSERT INTO recurring_runs (id, schedule_id, scheduled_for_ts, outbox_id, status, created_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
        params![
            &id,
            schedule_id,
            scheduled_for_ts,
            outbox_id,
            status.as_str(),
            created_at_ts,
        ],
    )?;
    if let Some(oid) = outbox_id {
        conn.execute(
            "UPDATE recurring_schedules SET last_outbox_id = ?2, updated_at_ts = ?3 WHERE id = ?1",
            params![schedule_id, oid, created_at_ts],
        )?;
    }
    Ok(RecurringRunEntry {
        id,
        schedule_id: schedule_id.to_owned(),
        scheduled_for_ts,
        outbox_id: outbox_id.map(ToOwned::to_owned),
        status,
        created_at_ts,
    })
}

pub fn list_recurring_runs(
    conn: &Connection,
    schedule_id: &str,
    limit: usize,
) -> StoreResult<Vec<RecurringRunEntry>> {
    let effective_limit = if limit == 0 {
        DEFAULT_RUN_LOG_LIMIT
    } else {
        limit.min(MAX_RUN_LOG_LIMIT)
    };
    let mut stmt = conn.prepare(
        "SELECT id, schedule_id, scheduled_for_ts, outbox_id, status, created_at_ts
         FROM recurring_runs
         WHERE schedule_id = ?1
         ORDER BY created_at_ts DESC, rowid DESC
         LIMIT ?2",
    )?;
    let rows = stmt.query_map(params![schedule_id, effective_limit as i64], map_run_row)?;
    let mut out = Vec::new();
    for row in rows {
        out.push(row?);
    }
    Ok(out)
}

/// Helper used only for seeding demo schedules with pre-populated `next_run_ts` / `run_count` / `last_run_ts`.
pub fn seed_recurring_schedule_exact(
    conn: &mut Connection,
    schedule: &RecurringSchedule,
) -> StoreResult<()> {
    let to_json = serde_json::to_string(&schedule.to)?;
    let cc_json = serde_json::to_string(&schedule.cc)?;
    let bcc_json = serde_json::to_string(&schedule.bcc)?;
    conn.execute(
        "INSERT OR IGNORE INTO recurring_schedules (
            id, account_id, title, to_json, cc_json, bcc_json, subject, text_body,
            cadence, hour, minute, tz_offset_minutes, weekday, day_of_month,
            enabled, next_run_ts, end_at_ts, max_runs, run_count, last_run_ts,
            last_outbox_id, created_at_ts, updated_at_ts
        ) VALUES (
            ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8,
            ?9, ?10, ?11, ?12, ?13, ?14,
            ?15, ?16, ?17, ?18, ?19, ?20,
            ?21, ?22, ?23
        )",
        params![
            &schedule.id,
            schedule.account_id.as_str(),
            &schedule.title,
            to_json,
            cc_json,
            bcc_json,
            &schedule.subject,
            &schedule.text_body,
            schedule.cadence.as_str(),
            i64::from(schedule.hour),
            i64::from(schedule.minute),
            schedule.tz_offset_minutes,
            schedule.weekday.map(i64::from),
            schedule.day_of_month.map(i64::from),
            if schedule.enabled { 1i32 } else { 0i32 },
            schedule.next_run_ts,
            schedule.end_at_ts,
            schedule.max_runs.map(i64::from),
            i64::from(schedule.run_count),
            schedule.last_run_ts,
            &schedule.last_outbox_id,
            schedule.created_at_ts,
            schedule.updated_at_ts,
        ],
    )?;
    Ok(())
}
