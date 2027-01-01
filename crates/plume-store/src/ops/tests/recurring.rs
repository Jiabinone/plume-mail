use super::sample_account;
use crate::{ops, schema};
use plume_core::{
    AccountId, EmailAddress, RecurrenceCadence, RecurringRunStatus, RecurringSchedule,
    build_occurrence_idempotency_key, days_from_civil,
};
use rusqlite::Connection;

fn setup_conn() -> Connection {
    let mut conn = Connection::open_in_memory().unwrap();
    schema::initialize_schema(&conn).unwrap();
    ops::upsert_account(&mut conn, &sample_account()).unwrap();
    conn
}

fn utc_ts(y: i32, m: u32, d: u32, hh: u32, mm: u32) -> i64 {
    days_from_civil(y, m, d) * 86_400 + i64::from(hh) * 3_600 + i64::from(mm) * 60
}

fn make_schedule(id: &str, cadence: RecurrenceCadence) -> RecurringSchedule {
    RecurringSchedule {
        id: id.to_owned(),
        account_id: AccountId::new("work"),
        title: "Weekly Standup".to_owned(),
        to: vec![EmailAddress::new(
            Some("Team".to_owned()),
            "team@example.com",
        )],
        cc: vec![EmailAddress::new(None, "lead@example.com")],
        bcc: vec![],
        subject: "Monday Agenda".to_owned(),
        text_body: "Please share your blockers.".to_owned(),
        cadence,
        hour: 9,
        minute: 0,
        tz_offset_minutes: 0,
        weekday: Some(1),
        day_of_month: Some(15),
        enabled: true,
        next_run_ts: None,
        end_at_ts: None,
        max_runs: None,
        run_count: 0,
        last_run_ts: None,
        last_outbox_id: None,
        created_at_ts: 0,
        updated_at_ts: 0,
    }
}

#[test]
fn recurring_crud_pause_resume_and_schema_v13() {
    let mut conn = setup_conn();
    let version: i64 = conn
        .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
        .unwrap();
    assert!(version >= 13);

    let now = utc_ts(2026, 6, 1, 8, 0); // Monday
    let saved = ops::upsert_recurring_schedule(
        &mut conn,
        &make_schedule("", RecurrenceCadence::Weekly),
        now,
    )
    .unwrap();
    assert!(!saved.id.is_empty());
    assert!(saved.enabled);
    assert_eq!(saved.next_run_ts, Some(utc_ts(2026, 6, 1, 9, 0)));

    let listed = ops::list_recurring_schedules(&conn, None).unwrap();
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].id, saved.id);

    // Pause clears next_run_ts
    let paused = ops::set_recurring_paused(&mut conn, &saved.id, true, now + 60).unwrap();
    assert!(!paused.enabled);
    assert_eq!(paused.next_run_ts, None);

    // Resume recomputes next_run_ts
    let resumed = ops::set_recurring_paused(&mut conn, &saved.id, false, now + 120).unwrap();
    assert!(resumed.enabled);
    assert_eq!(resumed.next_run_ts, Some(utc_ts(2026, 6, 1, 9, 0)));

    // Edit preserves created_at_ts and updates subject
    let mut edited = resumed.clone();
    edited.subject = "Updated Agenda".to_owned();
    let updated = ops::upsert_recurring_schedule(&mut conn, &edited, now + 300).unwrap();
    assert_eq!(updated.created_at_ts, saved.created_at_ts);
    assert_eq!(updated.subject, "Updated Agenda");

    assert!(ops::delete_recurring_schedule(&mut conn, &saved.id).unwrap());
    assert!(!ops::delete_recurring_schedule(&mut conn, &saved.id).unwrap());
    assert!(
        ops::list_recurring_schedules(&conn, None)
            .unwrap()
            .is_empty()
    );
}

#[test]
fn recurring_atomic_claim_and_max_runs_auto_disable() {
    let mut conn = setup_conn();
    let start = utc_ts(2026, 6, 1, 8, 0);
    let mut s = make_schedule("s-max", RecurrenceCadence::Daily);
    s.max_runs = Some(2);
    let saved = ops::upsert_recurring_schedule(&mut conn, &s, start).unwrap();
    assert_eq!(saved.next_run_ts, Some(utc_ts(2026, 6, 1, 9, 0)));

    // Not due yet
    let none_due = ops::claim_due_recurring_schedules(&mut conn, start + 100, 10).unwrap();
    assert!(none_due.is_empty());

    // First claim at 09:00
    let first_due_ts = utc_ts(2026, 6, 1, 9, 0);
    let claimed1 = ops::claim_due_recurring_schedules(&mut conn, first_due_ts, 10).unwrap();
    assert_eq!(claimed1.len(), 1);
    assert_eq!(claimed1[0].1, first_due_ts);
    assert_eq!(claimed1[0].0.run_count, 1);
    assert!(claimed1[0].0.enabled);
    assert_eq!(claimed1[0].0.next_run_ts, Some(utc_ts(2026, 6, 2, 9, 0)));

    // Immediate second claim at same timestamp returns empty (prevents duplicate fire)
    let dup = ops::claim_due_recurring_schedules(&mut conn, first_due_ts, 10).unwrap();
    assert!(dup.is_empty());

    // Idempotency key is deterministic
    let key1 = build_occurrence_idempotency_key(&claimed1[0].0.id, claimed1[0].1);
    assert_eq!(key1, format!("recurring:s-max:{first_due_ts}"));

    // Second claim reaches max_runs=2 and auto-disables
    let second_due_ts = utc_ts(2026, 6, 2, 9, 0);
    let claimed2 = ops::claim_due_recurring_schedules(&mut conn, second_due_ts, 10).unwrap();
    assert_eq!(claimed2.len(), 1);
    assert_eq!(claimed2[0].0.run_count, 2);
    assert!(!claimed2[0].0.enabled);
    assert_eq!(claimed2[0].0.next_run_ts, None);

    // Cannot resume once max_runs is exhausted
    assert!(ops::set_recurring_paused(&mut conn, "s-max", false, second_due_ts + 60).is_err());
}

#[test]
fn recurring_runs_log_and_cascade_delete() {
    let mut conn = setup_conn();
    let now = utc_ts(2026, 6, 1, 8, 0);
    let saved = ops::upsert_recurring_schedule(
        &mut conn,
        &make_schedule("s-log", RecurrenceCadence::Daily),
        now,
    )
    .unwrap();

    ops::record_recurring_run(
        &mut conn,
        &saved.id,
        now,
        Some("outbox-1"),
        RecurringRunStatus::Enqueued,
        now + 10,
    )
    .unwrap();
    ops::record_recurring_run(
        &mut conn,
        &saved.id,
        now + 20,
        Some("outbox-2"),
        RecurringRunStatus::Manual,
        now + 20,
    )
    .unwrap();

    let runs = ops::list_recurring_runs(&conn, &saved.id, 10).unwrap();
    assert_eq!(runs.len(), 2);
    assert_eq!(runs[0].status, RecurringRunStatus::Manual);
    assert_eq!(runs[0].outbox_id.as_deref(), Some("outbox-2"));
    assert_eq!(runs[1].status, RecurringRunStatus::Enqueued);

    let refreshed = ops::get_recurring_schedule(&conn, &saved.id)
        .unwrap()
        .unwrap();
    assert_eq!(refreshed.last_outbox_id.as_deref(), Some("outbox-2"));

    // Deleting account cascades to recurring_schedules and recurring_runs
    conn.execute("DELETE FROM accounts WHERE id = 'work'", [])
        .unwrap();
    assert!(
        ops::list_recurring_schedules(&conn, None)
            .unwrap()
            .is_empty()
    );
    let run_count: i64 = conn
        .query_row("SELECT COUNT(*) FROM recurring_runs", [], |r| r.get(0))
        .unwrap();
    assert_eq!(run_count, 0);
}
