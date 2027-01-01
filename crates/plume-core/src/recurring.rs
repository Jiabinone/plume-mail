#![forbid(unsafe_code)]

use crate::error::{CoreError, Result};
use crate::types::{AccountId, EmailAddress};
use serde::{Deserialize, Serialize};

pub const RECURRING_MAX_TITLE_CHARS: usize = 120;
pub const RECURRING_MAX_SUBJECT_CHARS: usize = 240;
pub const RECURRING_MAX_PREVIEW_COUNT: usize = 10;
pub const RECURRING_MIN_TZ_OFFSET_MINUTES: i32 = -720;
pub const RECURRING_MAX_TZ_OFFSET_MINUTES: i32 = 840;
pub const RECURRING_MAX_BODY_CHARS: usize = 200_000;

const SECS_PER_DAY: i64 = 86_400;
const SECS_PER_HOUR: i64 = 3_600;
const SECS_PER_MINUTE: i64 = 60;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RecurrenceCadence {
    Daily,
    Weekdays,
    Weekly,
    Biweekly,
    Monthly,
    LastDayOfMonth,
}

impl RecurrenceCadence {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Daily => "daily",
            Self::Weekdays => "weekdays",
            Self::Weekly => "weekly",
            Self::Biweekly => "biweekly",
            Self::Monthly => "monthly",
            Self::LastDayOfMonth => "last_day_of_month",
        }
    }

    pub fn parse_strict(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "daily" => Some(Self::Daily),
            "weekdays" => Some(Self::Weekdays),
            "weekly" => Some(Self::Weekly),
            "biweekly" => Some(Self::Biweekly),
            "monthly" => Some(Self::Monthly),
            "last_day_of_month" => Some(Self::LastDayOfMonth),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RecurringRunStatus {
    Enqueued,
    Manual,
    Skipped,
}

impl RecurringRunStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Enqueued => "enqueued",
            Self::Manual => "manual",
            Self::Skipped => "skipped",
        }
    }

    pub fn parse_strict(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "enqueued" => Some(Self::Enqueued),
            "manual" => Some(Self::Manual),
            "skipped" => Some(Self::Skipped),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecurringSchedule {
    #[serde(default)]
    pub id: String,
    pub account_id: AccountId,
    pub title: String,
    pub to: Vec<EmailAddress>,
    #[serde(default)]
    pub cc: Vec<EmailAddress>,
    #[serde(default)]
    pub bcc: Vec<EmailAddress>,
    pub subject: String,
    #[serde(default)]
    pub text_body: String,
    pub cadence: RecurrenceCadence,
    pub hour: u8,
    pub minute: u8,
    #[serde(default)]
    pub tz_offset_minutes: i32,
    #[serde(default)]
    pub weekday: Option<u8>,
    #[serde(default)]
    pub day_of_month: Option<u8>,
    #[serde(default = "default_enabled")]
    pub enabled: bool,
    #[serde(default)]
    pub next_run_ts: Option<i64>,
    #[serde(default)]
    pub end_at_ts: Option<i64>,
    #[serde(default)]
    pub max_runs: Option<u32>,
    #[serde(default)]
    pub run_count: u32,
    #[serde(default)]
    pub last_run_ts: Option<i64>,
    #[serde(default)]
    pub last_outbox_id: Option<String>,
    #[serde(default)]
    pub created_at_ts: i64,
    #[serde(default)]
    pub updated_at_ts: i64,
}

fn default_enabled() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecurringRunEntry {
    pub id: String,
    pub schedule_id: String,
    pub scheduled_for_ts: i64,
    #[serde(default)]
    pub outbox_id: Option<String>,
    pub status: RecurringRunStatus,
    pub created_at_ts: i64,
}

/// Howard Hinnant's proleptic Gregorian calendar conversion:
/// converts `(year, month 1..=12, day 1..=31)` into days since `1970-01-01`.
pub fn days_from_civil(y: i32, m: u32, d: u32) -> i64 {
    let y = i64::from(y) - if m <= 2 { 1 } else { 0 };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = (y - era * 400) as u64;
    let m = u64::from(m);
    let d = u64::from(d);
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe as i64 - 719_468
}

/// Howard Hinnant's inverse conversion:
/// converts days since `1970-01-01` into `(year, month 1..=12, day 1..=31)`.
pub fn civil_from_days(z: i64) -> (i32, u32, u32) {
    let z = z + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365;
    let y = yoe as i64 + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = y + if m <= 2 { 1 } else { 0 };
    (y as i32, m as u32, d as u32)
}

pub fn is_leap_year(year: i32) -> bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

pub fn days_in_month(year: i32, month: u32) -> u32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 => {
            if is_leap_year(year) {
                29
            } else {
                28
            }
        }
        _ => 30,
    }
}

/// Returns ISO weekday (`1 = Mon ..= 7 = Sun`) for days since `1970-01-01`.
pub fn iso_weekday_from_days(days_since_epoch: i64) -> u8 {
    // 1970-01-01 (day 0) was Thursday (4).
    ((days_since_epoch + 3).rem_euclid(7) + 1) as u8
}

fn local_time_to_utc_ts(local_days: i64, hour: u8, minute: u8, tz_offset_minutes: i32) -> i64 {
    let tz_secs = i64::from(tz_offset_minutes) * SECS_PER_MINUTE;
    local_days * SECS_PER_DAY
        + i64::from(hour) * SECS_PER_HOUR
        + i64::from(minute) * SECS_PER_MINUTE
        - tz_secs
}

fn next_year_month(year: i32, month: u32) -> (i32, u32) {
    if month >= 12 {
        (year + 1, 1)
    } else {
        (year, month + 1)
    }
}

fn validate_recipient_list(list: &[EmailAddress], field_name: &str) -> Result<()> {
    for addr in list {
        let trimmed = addr.address.trim();
        if trimmed.is_empty() || !trimmed.contains('@') || trimmed.contains(char::is_whitespace) {
            return Err(CoreError::InvalidArgument(format!(
                "invalid email address in {field_name}: '{trimmed}'"
            )));
        }
    }
    Ok(())
}

/// Validates a recurring schedule before persisting or computing occurrences.
pub fn validate_recurring_schedule(schedule: &RecurringSchedule) -> Result<()> {
    if schedule.account_id.as_str().trim().is_empty() {
        return Err(CoreError::InvalidArgument(
            "account_id must not be empty".to_owned(),
        ));
    }

    let title_trimmed = schedule.title.trim();
    if title_trimmed.is_empty() {
        return Err(CoreError::InvalidArgument(
            "title must not be empty".to_owned(),
        ));
    }
    if title_trimmed.chars().count() > RECURRING_MAX_TITLE_CHARS {
        return Err(CoreError::InvalidArgument(format!(
            "title must be at most {RECURRING_MAX_TITLE_CHARS} characters"
        )));
    }

    if schedule.to.is_empty() {
        return Err(CoreError::InvalidArgument(
            "at least one recipient in 'to' is required".to_owned(),
        ));
    }
    validate_recipient_list(&schedule.to, "to")?;
    validate_recipient_list(&schedule.cc, "cc")?;
    validate_recipient_list(&schedule.bcc, "bcc")?;

    let subject_trimmed = schedule.subject.trim();
    if subject_trimmed.is_empty() {
        return Err(CoreError::InvalidArgument(
            "subject must not be empty".to_owned(),
        ));
    }
    if subject_trimmed.chars().count() > RECURRING_MAX_SUBJECT_CHARS {
        return Err(CoreError::InvalidArgument(format!(
            "subject must be at most {RECURRING_MAX_SUBJECT_CHARS} characters"
        )));
    }
    if schedule.text_body.chars().count() > RECURRING_MAX_BODY_CHARS {
        return Err(CoreError::InvalidArgument(format!(
            "text_body must be at most {RECURRING_MAX_BODY_CHARS} characters"
        )));
    }

    if schedule.hour > 23 {
        return Err(CoreError::InvalidArgument(
            "hour must be within 0..=23".to_owned(),
        ));
    }
    if schedule.minute > 59 {
        return Err(CoreError::InvalidArgument(
            "minute must be within 0..=59".to_owned(),
        ));
    }
    if !(RECURRING_MIN_TZ_OFFSET_MINUTES..=RECURRING_MAX_TZ_OFFSET_MINUTES)
        .contains(&schedule.tz_offset_minutes)
    {
        return Err(CoreError::InvalidArgument(format!(
            "tz_offset_minutes must be within {RECURRING_MIN_TZ_OFFSET_MINUTES}..={RECURRING_MAX_TZ_OFFSET_MINUTES}"
        )));
    }

    if let Some(wd) = schedule.weekday
        && !(1..=7).contains(&wd)
    {
        return Err(CoreError::InvalidArgument(
            "weekday must be within 1 (Mon) ..= 7 (Sun)".to_owned(),
        ));
    }
    if let Some(dom) = schedule.day_of_month
        && !(1..=31).contains(&dom)
    {
        return Err(CoreError::InvalidArgument(
            "day_of_month must be within 1..=31".to_owned(),
        ));
    }
    if let Some(max_runs) = schedule.max_runs
        && max_runs == 0
    {
        return Err(CoreError::InvalidArgument(
            "max_runs must be at least 1 when specified".to_owned(),
        ));
    }

    Ok(())
}

/// Computes the next UTC Unix timestamp strictly greater than `after_ts` for `schedule`.
/// Returns `None` if `max_runs` is already reached or the computed timestamp exceeds `end_at_ts`.
pub fn compute_next_run_ts(schedule: &RecurringSchedule, after_ts: i64) -> Option<i64> {
    if let Some(max_runs) = schedule.max_runs
        && schedule.run_count >= max_runs
    {
        return None;
    }

    if schedule.hour > 23
        || schedule.minute > 59
        || !(RECURRING_MIN_TZ_OFFSET_MINUTES..=RECURRING_MAX_TZ_OFFSET_MINUTES)
            .contains(&schedule.tz_offset_minutes)
    {
        return None;
    }

    let tz_secs = i64::from(schedule.tz_offset_minutes) * SECS_PER_MINUTE;
    let local_after = after_ts.checked_add(tz_secs)?;
    let local_days = local_after.div_euclid(SECS_PER_DAY);

    let candidate = match schedule.cadence {
        RecurrenceCadence::Daily => {
            let today = local_time_to_utc_ts(
                local_days,
                schedule.hour,
                schedule.minute,
                schedule.tz_offset_minutes,
            );
            if today > after_ts {
                today
            } else {
                local_time_to_utc_ts(
                    local_days + 1,
                    schedule.hour,
                    schedule.minute,
                    schedule.tz_offset_minutes,
                )
            }
        }
        RecurrenceCadence::Weekdays => {
            let mut d = local_days;
            loop {
                let wd = iso_weekday_from_days(d);
                if (1..=5).contains(&wd) {
                    let ts = local_time_to_utc_ts(
                        d,
                        schedule.hour,
                        schedule.minute,
                        schedule.tz_offset_minutes,
                    );
                    if ts > after_ts {
                        break ts;
                    }
                }
                d += 1;
            }
        }
        RecurrenceCadence::Weekly => {
            let target_wd = schedule.weekday.unwrap_or(1).clamp(1, 7);
            let current_wd = iso_weekday_from_days(local_days);
            let mut delta = (i64::from(target_wd) - i64::from(current_wd)).rem_euclid(7);
            let ts = local_time_to_utc_ts(
                local_days + delta,
                schedule.hour,
                schedule.minute,
                schedule.tz_offset_minutes,
            );
            if ts > after_ts {
                ts
            } else {
                delta += 7;
                local_time_to_utc_ts(
                    local_days + delta,
                    schedule.hour,
                    schedule.minute,
                    schedule.tz_offset_minutes,
                )
            }
        }
        RecurrenceCadence::Biweekly => {
            let target_wd = schedule.weekday.unwrap_or(1).clamp(1, 7);
            let current_wd = iso_weekday_from_days(local_days);
            let mut delta = (i64::from(target_wd) - i64::from(current_wd)).rem_euclid(7);
            let ts = local_time_to_utc_ts(
                local_days + delta,
                schedule.hour,
                schedule.minute,
                schedule.tz_offset_minutes,
            );
            if ts > after_ts {
                ts
            } else {
                delta += 14;
                local_time_to_utc_ts(
                    local_days + delta,
                    schedule.hour,
                    schedule.minute,
                    schedule.tz_offset_minutes,
                )
            }
        }
        RecurrenceCadence::Monthly => {
            let target_dom = u32::from(schedule.day_of_month.unwrap_or(1).clamp(1, 31));
            let (mut year, mut month, _) = civil_from_days(local_days);
            loop {
                let dim = days_in_month(year, month);
                let day = target_dom.min(dim);
                let ts = local_time_to_utc_ts(
                    days_from_civil(year, month, day),
                    schedule.hour,
                    schedule.minute,
                    schedule.tz_offset_minutes,
                );
                if ts > after_ts {
                    break ts;
                }
                let (ny, nm) = next_year_month(year, month);
                year = ny;
                month = nm;
            }
        }
        RecurrenceCadence::LastDayOfMonth => {
            let (mut year, mut month, _) = civil_from_days(local_days);
            loop {
                let last_day = days_in_month(year, month);
                let ts = local_time_to_utc_ts(
                    days_from_civil(year, month, last_day),
                    schedule.hour,
                    schedule.minute,
                    schedule.tz_offset_minutes,
                );
                if ts > after_ts {
                    break ts;
                }
                let (ny, nm) = next_year_month(year, month);
                year = ny;
                month = nm;
            }
        }
    };

    if let Some(end_at_ts) = schedule.end_at_ts
        && candidate > end_at_ts
    {
        return None;
    }

    Some(candidate)
}

/// Previews up to `RECURRING_MAX_PREVIEW_COUNT` (10) upcoming occurrence timestamps after `from_ts`.
pub fn preview_next_runs(schedule: &RecurringSchedule, from_ts: i64, count: usize) -> Vec<i64> {
    let limit = count.min(RECURRING_MAX_PREVIEW_COUNT);
    if limit == 0 {
        return Vec::new();
    }

    let mut out = Vec::with_capacity(limit);
    let mut sim = schedule.clone();
    let mut cursor = from_ts;
    for _ in 0..limit {
        let Some(next_ts) = compute_next_run_ts(&sim, cursor) else {
            break;
        };
        out.push(next_ts);
        cursor = next_ts;
        sim.run_count = sim.run_count.saturating_add(1);
    }
    out
}

/// Builds the deterministic Outbox idempotency key for a scheduled occurrence.
pub fn build_occurrence_idempotency_key(schedule_id: &str, scheduled_for_ts: i64) -> String {
    format!("recurring:{schedule_id}:{scheduled_for_ts}")
}
