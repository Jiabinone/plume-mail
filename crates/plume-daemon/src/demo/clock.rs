use std::process::Command;

use time::{OffsetDateTime, Time, UtcOffset};

/// Resolves the host's current local UTC offset without unsafe code, falling back to UTC.
///
/// Uses `date +%z` instead of `time::UtcOffset::current_local_offset()` because the
/// workspace `time` dependency omits the `local-offset` feature and `time`'s local-offset
/// probe returns `IndeterminateOffset` in multi-threaded processes such as the Tokio daemon.
pub(super) fn local_offset_or_utc() -> UtcOffset {
    Command::new("date")
        .arg("+%z")
        .output()
        .ok()
        .filter(|out| out.status.success())
        .and_then(|out| String::from_utf8(out.stdout).ok())
        .and_then(|s| parse_numeric_offset(&s))
        .unwrap_or(UtcOffset::UTC)
}

fn parse_numeric_offset(raw: &str) -> Option<UtcOffset> {
    let trimmed = raw.trim();
    if trimmed.len() != 5 {
        return None;
    }
    let sign: i8 = match trimmed.as_bytes()[0] {
        b'+' => 1,
        b'-' => -1,
        _ => return None,
    };
    let hours: i8 = trimmed[1..3].parse().ok()?;
    let minutes: i8 = trimmed[3..5].parse().ok()?;
    if hours > 23 || minutes > 59 {
        return None;
    }
    UtcOffset::from_hms(sign * hours, sign * minutes, 0).ok()
}

/// Computes `now + desired_offset_secs`, clamped to `23:59:59` of `now`'s local calendar day
/// (and never earlier than `now` unless `now` itself is unrepresentable).
pub(super) fn same_day_future_ts(now: i64, offset: UtcOffset, desired_offset_secs: i64) -> i64 {
    let Some(end_of_today_ts) = end_of_local_day_ts(now, offset) else {
        return now.saturating_add(desired_offset_secs).max(now);
    };
    now.saturating_add(desired_offset_secs)
        .min(end_of_today_ts)
        .max(now.min(end_of_today_ts))
}

/// Computes `hour:00:00` on the next local calendar day (`local_date + 1 day`) in `offset`.
pub(super) fn next_day_at_hour_ts(now: i64, offset: UtcOffset, hour: u8) -> i64 {
    let Some(utc_dt) = OffsetDateTime::from_unix_timestamp(now).ok() else {
        return now.saturating_add(24 * 3600);
    };
    let local_date = utc_dt.to_offset(offset).date();
    let Some(next_date) = local_date.next_day() else {
        return now.saturating_add(24 * 3600);
    };
    let Some(target_time) = Time::from_hms(hour.min(23), 0, 0).ok() else {
        return now.saturating_add(24 * 3600);
    };
    next_date
        .with_time(target_time)
        .assume_offset(offset)
        .unix_timestamp()
}

fn end_of_local_day_ts(now: i64, offset: UtcOffset) -> Option<i64> {
    let utc_dt = OffsetDateTime::from_unix_timestamp(now).ok()?;
    let local_date = utc_dt.to_offset(offset).date();
    let eod = Time::from_hms(23, 59, 59).ok()?;
    Some(
        local_date
            .with_time(eod)
            .assume_offset(offset)
            .unix_timestamp(),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use time::macros::datetime;

    fn local_ts(dt: OffsetDateTime) -> i64 {
        dt.unix_timestamp()
    }

    fn local_date(ts: i64, offset: UtcOffset) -> time::Date {
        OffsetDateTime::from_unix_timestamp(ts)
            .unwrap()
            .to_offset(offset)
            .date()
    }

    #[test]
    fn same_day_future_ts_stays_on_same_local_day_across_utc_and_plus_08() {
        let plus_08 = UtcOffset::from_hms(8, 0, 0).unwrap();
        for offset in [UtcOffset::UTC, plus_08] {
            // 09:00 local: +3h stays 12:00 local
            let morning = local_ts(datetime!(2026-12-31 09:00:00).assume_offset(offset));
            let morning_res = same_day_future_ts(morning, offset, 3 * 3600);
            assert_eq!(morning_res, morning + 3 * 3600);
            assert_eq!(local_date(morning_res, offset), local_date(morning, offset));
            assert!(morning_res >= morning);

            // 21:30, 22:30, and 23:59:30 local: +3h / +2h clamp to 23:59:59 of the same local day
            for (h, m, s, delta) in [
                (21, 30, 0, 3 * 3600),
                (22, 30, 0, 2 * 3600),
                (23, 59, 30, 2 * 3600),
            ] {
                let now = local_ts(
                    datetime!(2026-12-31 00:00:00)
                        .replace_time(Time::from_hms(h, m, s).unwrap())
                        .assume_offset(offset),
                );
                let res = same_day_future_ts(now, offset, delta);
                assert_eq!(
                    local_date(res, offset),
                    local_date(now, offset),
                    "date drifted at {h:02}:{m:02}:{s:02} offset {offset}"
                );
                assert!(res >= now);
                let res_dt = OffsetDateTime::from_unix_timestamp(res)
                    .unwrap()
                    .to_offset(offset);
                assert_eq!(res_dt.time(), Time::from_hms(23, 59, 59).unwrap());
            }
        }
    }

    #[test]
    fn next_day_at_hour_ts_targets_tomorrow_10am_local_across_boundaries() {
        let plus_08 = UtcOffset::from_hms(8, 0, 0).unwrap();
        for offset in [UtcOffset::UTC, plus_08] {
            for (h, m) in [(0, 5), (12, 0), (23, 55)] {
                let now = local_ts(
                    datetime!(2026-12-31 00:00:00)
                        .replace_time(Time::from_hms(h, m, 0).unwrap())
                        .assume_offset(offset),
                );
                let tomorrow_10am = next_day_at_hour_ts(now, offset, 10);
                let dt = OffsetDateTime::from_unix_timestamp(tomorrow_10am)
                    .unwrap()
                    .to_offset(offset);
                assert_eq!(dt.date(), datetime!(2027-01-01 00:00:00).date());
                assert_eq!(dt.time(), Time::from_hms(10, 0, 0).unwrap());
            }
        }
    }

    #[test]
    fn parse_numeric_offset_handles_valid_and_invalid_strings() {
        assert_eq!(
            parse_numeric_offset("+0800\n"),
            Some(UtcOffset::from_hms(8, 0, 0).unwrap())
        );
        assert_eq!(
            parse_numeric_offset("-0700"),
            Some(UtcOffset::from_hms(-7, 0, 0).unwrap())
        );
        assert_eq!(
            parse_numeric_offset("-0530"),
            Some(UtcOffset::from_hms(-5, -30, 0).unwrap())
        );
        assert_eq!(
            parse_numeric_offset("-0030"),
            Some(UtcOffset::from_hms(0, -30, 0).unwrap())
        );
        assert_eq!(parse_numeric_offset("+0000"), Some(UtcOffset::UTC));
        assert_eq!(parse_numeric_offset(""), None);
        assert_eq!(parse_numeric_offset("UTC"), None);
        assert_eq!(parse_numeric_offset("+9900"), None);
        assert_eq!(parse_numeric_offset("+0899"), None);
    }

    #[test]
    fn local_offset_or_utc_returns_valid_offset() {
        let offset = local_offset_or_utc();
        assert!(offset.whole_seconds().abs() <= 24 * 3600);
    }
}
