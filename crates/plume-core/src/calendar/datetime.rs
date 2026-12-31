use std::time::{SystemTime, UNIX_EPOCH};

use super::SECONDS_PER_DAY;
use super::parser::sanitize_ics_tzid;

// ---------------------------------------------------------------------------
// Date/time & timezone parsing (pure stdlib)
// ---------------------------------------------------------------------------

pub(super) struct ParsedDateTime {
    pub(super) epoch_secs: i64,
    pub(super) is_all_day: bool,
}

pub(super) fn is_date_only_literal(raw: &str) -> bool {
    raw.len() == 8 && raw.bytes().all(|b| b.is_ascii_digit())
}

pub(super) fn parse_ics_datetime(
    raw: &str,
    tzid: Option<&str>,
    force_date_only: bool,
) -> Option<ParsedDateTime> {
    let s = raw.trim();
    if s.len() < 8 {
        return None;
    }

    let year: i32 = s.get(0..4)?.parse().ok()?;
    let month: u32 = s.get(4..6)?.parse().ok()?;
    let day: u32 = s.get(6..8)?.parse().ok()?;

    if !(1..=12).contains(&month) || !(1..=31).contains(&day) {
        return None;
    }
    if day > days_in_month(year, month) {
        return None;
    }

    if force_date_only || s.len() == 8 {
        let days = days_from_civil(year, month, day);
        return Some(ParsedDateTime {
            epoch_secs: days * SECONDS_PER_DAY,
            is_all_day: true,
        });
    }

    let rest = s.get(8..)?;
    if !rest.starts_with('T') && !rest.starts_with('t') {
        return None;
    }

    let time_part = &rest[1..];
    let is_utc = time_part.ends_with('Z') || time_part.ends_with('z');
    let digits = if is_utc {
        &time_part[..time_part.len() - 1]
    } else {
        time_part
    };

    if digits.len() != 6 || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }

    let hour: u32 = digits[0..2].parse().ok()?;
    let minute: u32 = digits[2..4].parse().ok()?;
    let second: u32 = digits[4..6].parse().ok()?;

    if hour > 23 || minute > 59 || second > 60 {
        return None;
    }

    let days = days_from_civil(year, month, day);
    let naive_secs = days * SECONDS_PER_DAY
        + i64::from(hour) * 3600
        + i64::from(minute) * 60
        + i64::from(second.min(59));

    let offset_secs = if is_utc {
        0
    } else {
        // Floating local timestamp (no Z and no TZID) returns None; do not silently treat as UTC.
        let tz = tzid?;
        known_tz_offset_secs(tz, year, month, day)?
    };

    Some(ParsedDateTime {
        epoch_secs: naive_secs - offset_secs,
        is_all_day: false,
    })
}

pub(super) fn canonicalize_tzid(raw: &str) -> String {
    let norm = raw.trim().trim_matches('"').trim();
    match norm.to_ascii_lowercase().as_str() {
        "pacific standard time" => "America/Los_Angeles".to_owned(),
        "mountain standard time" => "America/Denver".to_owned(),
        "central standard time" => "America/Chicago".to_owned(),
        "eastern standard time" => "America/New_York".to_owned(),
        "china standard time" => "Asia/Shanghai".to_owned(),
        "tokyo standard time" => "Asia/Tokyo".to_owned(),
        "gmt standard time" => "Europe/London".to_owned(),
        "w. europe standard time" => "Europe/Berlin".to_owned(),
        "romance standard time" => "Europe/Paris".to_owned(),
        "singapore standard time" => "Asia/Singapore".to_owned(),
        "india standard time" => "Asia/Kolkata".to_owned(),
        "korea standard time" => "Asia/Seoul".to_owned(),
        "aus eastern standard time" => "Australia/Sydney".to_owned(),
        "utc" => "UTC".to_owned(),
        _ => norm.to_owned(),
    }
}

fn known_tz_offset_secs(tzid: &str, year: i32, month: u32, day: u32) -> Option<i64> {
    let canonical = canonicalize_tzid(tzid);
    let lower = canonical.to_ascii_lowercase();

    match lower.as_str() {
        "utc" | "gmt" | "etc/utc" | "etc/gmt" | "z" => Some(0),
        "asia/shanghai" | "asia/chongqing" | "asia/hong_kong" | "asia/taipei"
        | "asia/singapore" | "cst" => Some(8 * 3600),
        "asia/tokyo" | "asia/seoul" | "jst" | "kst" => Some(9 * 3600),
        "asia/kolkata" | "asia/calcutta" | "ist" => Some(5 * 3600 + 1800),
        "asia/dubai" => Some(4 * 3600),
        "america/new_york" | "us/eastern" => Some(if is_us_dst(year, month, day) {
            -4 * 3600
        } else {
            -5 * 3600
        }),
        "america/chicago" | "us/central" => Some(if is_us_dst(year, month, day) {
            -5 * 3600
        } else {
            -6 * 3600
        }),
        "america/denver" | "us/mountain" => Some(if is_us_dst(year, month, day) {
            -6 * 3600
        } else {
            -7 * 3600
        }),
        "america/los_angeles" | "us/pacific" => Some(if is_us_dst(year, month, day) {
            -7 * 3600
        } else {
            -8 * 3600
        }),
        "europe/london" => Some(if is_eu_dst(year, month, day) { 3600 } else { 0 }),
        "europe/berlin"
        | "europe/paris"
        | "europe/amsterdam"
        | "europe/zurich"
        | "central europe standard time" => Some(if is_eu_dst(year, month, day) {
            2 * 3600
        } else {
            3600
        }),
        "australia/sydney" => au_sydney_offset_secs(year, month, day),
        _ => parse_fixed_utc_offset(&lower),
    }
}

fn au_sydney_offset_secs(year: i32, month: u32, day: u32) -> Option<i64> {
    match month {
        // AEST (UTC+10): May through September.
        5..=9 => Some(10 * 3600),
        // AEDT (UTC+11): November through March.
        11 | 12 | 1..=3 => Some(11 * 3600),
        // First Sunday in October: spring forward to AEDT. Return None on transition day.
        10 => {
            let oct_1_wd = weekday_sun0(year, 10, 1);
            let first_sun = 1 + ((7 - oct_1_wd) % 7);
            if day == first_sun {
                None
            } else if day > first_sun {
                Some(11 * 3600)
            } else {
                Some(10 * 3600)
            }
        }
        // First Sunday in April: fall back to AEST (ambiguous hour). Return None on transition day.
        4 => {
            let apr_1_wd = weekday_sun0(year, 4, 1);
            let first_sun = 1 + ((7 - apr_1_wd) % 7);
            if day == first_sun {
                None
            } else if day < first_sun {
                Some(11 * 3600)
            } else {
                Some(10 * 3600)
            }
        }
        _ => None,
    }
}

fn parse_fixed_utc_offset(lower: &str) -> Option<i64> {
    let rest = lower
        .strip_prefix("utc")
        .or_else(|| lower.strip_prefix("gmt"))?;
    let (sign, digits) = if let Some(d) = rest.strip_prefix('+') {
        (1i64, d)
    } else {
        let d = rest.strip_prefix('-')?;
        (-1i64, d)
    };

    let (hours_str, mins_str) = if let Some((h, m)) = digits.split_once(':') {
        (h, m)
    } else if digits.len() == 4 {
        (&digits[0..2], &digits[2..4])
    } else {
        (digits, "0")
    };

    let hours: i64 = hours_str.parse().ok()?;
    let mins: i64 = mins_str.parse().ok()?;
    if !(0..=14).contains(&hours) || !(0..=59).contains(&mins) {
        return None;
    }
    Some(sign * (hours * 3600 + mins * 60))
}

fn is_us_dst(year: i32, month: u32, day: u32) -> bool {
    if !(3..=11).contains(&month) {
        return false;
    }
    if (4..=10).contains(&month) {
        return true;
    }
    if month == 3 {
        // Second Sunday in March.
        let march_1_wd = weekday_sun0(year, 3, 1);
        let first_sun = 1 + ((7 - march_1_wd) % 7);
        let second_sun = first_sun + 7;
        day >= second_sun
    } else {
        // First Sunday in November.
        let nov_1_wd = weekday_sun0(year, 11, 1);
        let first_sun = 1 + ((7 - nov_1_wd) % 7);
        day < first_sun
    }
}

fn is_eu_dst(year: i32, month: u32, day: u32) -> bool {
    if !(3..=10).contains(&month) {
        return false;
    }
    if (4..=9).contains(&month) {
        return true;
    }
    if month == 3 {
        // Last Sunday in March.
        let march_31_wd = weekday_sun0(year, 3, 31);
        let last_sun = 31 - march_31_wd;
        day >= last_sun
    } else {
        // Last Sunday in October.
        let oct_31_wd = weekday_sun0(year, 10, 31);
        let last_sun = 31 - oct_31_wd;
        day < last_sun
    }
}

/// Day of week where 0 = Sunday, 1 = Monday, ..., 6 = Saturday.
fn weekday_sun0(year: i32, month: u32, day: u32) -> u32 {
    let days = days_from_civil(year, month, day);
    // 1970-01-01 was Thursday (4).
    (days + 4).rem_euclid(7) as u32
}

fn is_leap_year(year: i32) -> bool {
    (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
}

fn days_in_month(year: i32, month: u32) -> u32 {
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
        _ => 0,
    }
}

/// Howard Hinnant's civil-from-days inverse: days since 1970-01-01.
pub(super) fn days_from_civil(year: i32, month: u32, day: u32) -> i64 {
    let y = i64::from(year) - if month <= 2 { 1 } else { 0 };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = (y - era * 400) as u64;
    let m = u64::from(month);
    let d = u64::from(day);
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + (doe as i64) - 719_468
}

/// Converts Unix epoch seconds to `(year, month, day, hour, minute, second)` in UTC.
fn civil_from_epoch(epoch_secs: i64) -> (i32, u32, u32, u32, u32, u32) {
    let days = epoch_secs.div_euclid(SECONDS_PER_DAY);
    let rem = epoch_secs.rem_euclid(SECONDS_PER_DAY) as u32;
    let hour = rem / 3600;
    let minute = (rem % 3600) / 60;
    let second = rem % 60;

    let z = days + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = (yoe as i64) + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let m = (if mp < 10 { mp + 3 } else { mp - 9 }) as u32;
    let year = (y + if m <= 2 { 1 } else { 0 }) as i32;

    (year, m, d, hour, minute, second)
}

pub(super) fn current_utc_dtstamp() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    let (y, m, d, hh, mm, ss) = civil_from_epoch(secs);
    format!("{y:04}{m:02}{d:02}T{hh:02}{mm:02}{ss:02}Z")
}

pub(super) fn format_ics_datetime_prop(
    prop_name: &str,
    value: &str,
    is_all_day: bool,
    timezone: Option<&str>,
) -> String {
    if is_all_day && is_date_only_literal(value) {
        return format!("{prop_name};VALUE=DATE:{value}");
    }
    if !value.ends_with('Z')
        && !value.ends_with('z')
        && let Some(tz) = timezone
            .map(sanitize_ics_tzid)
            .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("UTC"))
    {
        return format!("{prop_name};TZID=\"{tz}\":{value}");
    }
    format!("{prop_name}:{value}")
}

/// Parses a simple RFC 5545 positive duration such as `PT1H30M`, `PT45M`, `P1D`, `P1W`.
pub(super) fn parse_ics_duration(raw: &str) -> Option<i64> {
    let s = raw.trim();
    let s = s.strip_prefix('+').unwrap_or(s);
    if s.starts_with('-') {
        return None;
    }
    let body = s.strip_prefix('P').or_else(|| s.strip_prefix('p'))?;
    if body.is_empty() {
        return None;
    }

    let mut total: i64 = 0;
    let mut num_buf = String::new();
    let mut in_time = false;

    for ch in body.chars() {
        if ch == 'T' || ch == 't' {
            in_time = true;
            continue;
        }
        if ch.is_ascii_digit() {
            num_buf.push(ch);
            continue;
        }
        let value: i64 = num_buf.parse().ok()?;
        num_buf.clear();
        let unit = match (in_time, ch.to_ascii_uppercase()) {
            (false, 'W') => 7 * SECONDS_PER_DAY,
            (false, 'D') => SECONDS_PER_DAY,
            (true, 'H') => 3600,
            (true, 'M') => 60,
            (true, 'S') => 1,
            _ => return None,
        };
        total = total.checked_add(value.checked_mul(unit)?)?;
    }

    (total > 0).then_some(total)
}
