use super::*;
use crate::types::{AccountId, EmailAddress};

fn utc_ts(y: i32, m: u32, d: u32, hh: u32, mm: u32) -> i64 {
    days_from_civil(y, m, d) * 86_400 + i64::from(hh) * 3_600 + i64::from(mm) * 60
}

fn sample_schedule(cadence: RecurrenceCadence) -> RecurringSchedule {
    RecurringSchedule {
        id: "sched-1".to_owned(),
        account_id: AccountId::new("work"),
        title: "Weekly Sync".to_owned(),
        to: vec![EmailAddress::new(
            Some("Team".to_owned()),
            "team@example.com",
        )],
        cc: vec![],
        bcc: vec![],
        subject: "Status Update".to_owned(),
        text_body: "Here is our status update.".to_owned(),
        cadence,
        hour: 9,
        minute: 30,
        tz_offset_minutes: 0,
        weekday: Some(1),
        day_of_month: Some(1),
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
fn civil_calendar_round_trip_and_leap_years() {
    for &(y, m, d, wd) in &[
        (1970, 1, 1, 4u8),  // Thu
        (2000, 2, 29, 2u8), // Tue (leap century)
        (2024, 2, 29, 4u8), // Thu (leap year)
        (2026, 3, 1, 7u8),  // Sun (non-leap)
        (2027, 1, 1, 5u8),  // Fri
        (2027, 12, 31, 5u8),
    ] {
        let days = days_from_civil(y, m, d);
        assert_eq!(civil_from_days(days), (y, m, d));
        assert_eq!(iso_weekday_from_days(days), wd);
    }
    assert!(is_leap_year(2024));
    assert!(is_leap_year(2000));
    assert!(!is_leap_year(1900));
    assert!(!is_leap_year(2026));
    assert_eq!(days_in_month(2024, 2), 29);
    assert_eq!(days_in_month(2025, 2), 28);
}

#[test]
fn daily_and_weekdays_cadences() {
    let daily = sample_schedule(RecurrenceCadence::Daily);
    // Before 09:30 -> same day
    assert_eq!(
        compute_next_run_ts(&daily, utc_ts(2026, 6, 1, 8, 0)),
        Some(utc_ts(2026, 6, 1, 9, 30))
    );
    // Exact 09:30 -> strictly greater -> next day
    assert_eq!(
        compute_next_run_ts(&daily, utc_ts(2026, 6, 1, 9, 30)),
        Some(utc_ts(2026, 6, 2, 9, 30))
    );

    // Weekdays: Friday 2026-06-05 10:00 -> Monday 2026-06-08 09:30
    let weekdays = sample_schedule(RecurrenceCadence::Weekdays);
    assert_eq!(
        compute_next_run_ts(&weekdays, utc_ts(2026, 6, 5, 10, 0)),
        Some(utc_ts(2026, 6, 8, 9, 30))
    );
    // Saturday -> Monday
    assert_eq!(
        compute_next_run_ts(&weekdays, utc_ts(2026, 6, 6, 8, 0)),
        Some(utc_ts(2026, 6, 8, 9, 30))
    );
}

#[test]
fn weekly_and_biweekly_cadences() {
    let mut weekly = sample_schedule(RecurrenceCadence::Weekly);
    weekly.weekday = Some(3); // Wednesday
    // 2026-06-01 is Monday
    let first = compute_next_run_ts(&weekly, utc_ts(2026, 6, 1, 8, 0)).unwrap();
    assert_eq!(first, utc_ts(2026, 6, 3, 9, 30));
    let second = compute_next_run_ts(&weekly, first).unwrap();
    assert_eq!(second, utc_ts(2026, 6, 10, 9, 30));

    let mut biweekly = sample_schedule(RecurrenceCadence::Biweekly);
    biweekly.weekday = Some(1); // Monday
    let b1 = compute_next_run_ts(&biweekly, utc_ts(2026, 6, 1, 8, 0)).unwrap();
    assert_eq!(b1, utc_ts(2026, 6, 1, 9, 30));
    let b2 = compute_next_run_ts(&biweekly, b1).unwrap();
    assert_eq!(b2, utc_ts(2026, 6, 15, 9, 30));
    let b3 = compute_next_run_ts(&biweekly, b2).unwrap();
    assert_eq!(b3, utc_ts(2026, 6, 29, 9, 30));
}

#[test]
fn monthly_clamps_31st_and_leap_feb_29() {
    let mut monthly = sample_schedule(RecurrenceCadence::Monthly);
    monthly.day_of_month = Some(31);

    // 2024 is a leap year: Jan 31 -> Feb 29 -> Mar 31 -> Apr 30 -> May 31
    let r = preview_next_runs(&monthly, utc_ts(2024, 1, 15, 0, 0), 5);
    assert_eq!(
        r,
        vec![
            utc_ts(2024, 1, 31, 9, 30),
            utc_ts(2024, 2, 29, 9, 30),
            utc_ts(2024, 3, 31, 9, 30),
            utc_ts(2024, 4, 30, 9, 30),
            utc_ts(2024, 5, 31, 9, 30),
        ]
    );

    // Non-leap 2025: Jan 31 -> Feb 28
    let non_leap = compute_next_run_ts(&monthly, utc_ts(2025, 1, 31, 9, 30));
    assert_eq!(non_leap, Some(utc_ts(2025, 2, 28, 9, 30)));
}

#[test]
fn last_day_of_month_across_year_boundary_and_leap_year() {
    let eom = sample_schedule(RecurrenceCadence::LastDayOfMonth);
    let runs = preview_next_runs(&eom, utc_ts(2023, 12, 31, 9, 30), 4);
    assert_eq!(
        runs,
        vec![
            utc_ts(2024, 1, 31, 9, 30),
            utc_ts(2024, 2, 29, 9, 30),
            utc_ts(2024, 3, 31, 9, 30),
            utc_ts(2024, 4, 30, 9, 30),
        ]
    );
}

#[test]
fn timezone_offset_shifts_utc_execution_time() {
    let mut s = sample_schedule(RecurrenceCadence::Daily);
    s.hour = 9;
    s.minute = 0;
    s.tz_offset_minutes = 480; // UTC+8 (Shanghai)

    // 2026-06-01 00:30 UTC == 2026-06-01 08:30 UTC+8 -> next run is 09:00 UTC+8 == 01:00 UTC
    assert_eq!(
        compute_next_run_ts(&s, utc_ts(2026, 6, 1, 0, 30)),
        Some(utc_ts(2026, 6, 1, 1, 0))
    );

    // Negative offset: UTC-5 -> 09:00 local == 14:00 UTC
    s.tz_offset_minutes = -300;
    assert_eq!(
        compute_next_run_ts(&s, utc_ts(2026, 6, 1, 12, 0)),
        Some(utc_ts(2026, 6, 1, 14, 0))
    );
    // 2026-06-01 01:00 UTC == 2026-05-31 20:00 UTC-5 -> next run is 2026-06-01 09:00 UTC-5 == 14:00 UTC
    assert_eq!(
        compute_next_run_ts(&s, utc_ts(2026, 6, 1, 1, 0)),
        Some(utc_ts(2026, 6, 1, 14, 0))
    );
}

#[test]
fn max_runs_end_at_and_preview_cap() {
    let mut s = sample_schedule(RecurrenceCadence::Daily);
    s.max_runs = Some(2);
    let p = preview_next_runs(&s, utc_ts(2026, 6, 1, 8, 0), 10);
    assert_eq!(p.len(), 2);

    s.run_count = 2;
    assert_eq!(compute_next_run_ts(&s, utc_ts(2026, 6, 1, 8, 0)), None);

    let mut bounded = sample_schedule(RecurrenceCadence::Daily);
    bounded.end_at_ts = Some(utc_ts(2026, 6, 3, 9, 30));
    let p2 = preview_next_runs(&bounded, utc_ts(2026, 6, 1, 8, 0), 10);
    assert_eq!(
        p2,
        vec![
            utc_ts(2026, 6, 1, 9, 30),
            utc_ts(2026, 6, 2, 9, 30),
            utc_ts(2026, 6, 3, 9, 30),
        ]
    );

    let unbounded = sample_schedule(RecurrenceCadence::Daily);
    assert_eq!(
        preview_next_runs(&unbounded, utc_ts(2026, 6, 1, 8, 0), 50).len(),
        10
    );
}

#[test]
fn validation_and_idempotency_key() {
    let valid = sample_schedule(RecurrenceCadence::Weekly);
    assert!(validate_recurring_schedule(&valid).is_ok());

    let mut bad = valid.clone();
    bad.to.clear();
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.title = "x".repeat(121);
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.hour = 24;
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.minute = 60;
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.tz_offset_minutes = 900;
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.weekday = Some(8);
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.day_of_month = Some(0);
    assert!(validate_recurring_schedule(&bad).is_err());

    let mut bad = valid.clone();
    bad.max_runs = Some(0);
    assert!(validate_recurring_schedule(&bad).is_err());

    assert_eq!(
        build_occurrence_idempotency_key("sched-1", 1_700_000_000),
        "recurring:sched-1:1700000000"
    );
}
