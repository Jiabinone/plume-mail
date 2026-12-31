use time::{Duration, OffsetDateTime, Time, format_description::well_known::Rfc3339};

/// Parses relative durations, RFC 3339 timestamps, and natural presets into a future Unix timestamp.
pub fn parse_time_spec(raw: &str, now_ts: i64) -> Result<i64, String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err("time specification must not be empty".to_owned());
    }
    if trimmed.starts_with('-') {
        return Err(format!(
            "time specification must not be negative: '{trimmed}'"
        ));
    }
    let now_dt = OffsetDateTime::from_unix_timestamp(now_ts)
        .map_err(|e| format!("invalid reference timestamp {now_ts}: {e}"))?;

    if let Some(ts) = parse_natural_preset(trimmed, now_dt)? {
        return ensure_future_ts(ts, now_ts, trimmed);
    }
    if let Some(secs) = parse_relative_duration(trimmed)? {
        let target = now_ts
            .checked_add(secs)
            .ok_or_else(|| format!("relative duration '{trimmed}' overflows timestamp range"))?;
        return ensure_future_ts(target, now_ts, trimmed);
    }
    if let Ok(dt) = OffsetDateTime::parse(trimmed, &Rfc3339) {
        return ensure_future_ts(dt.unix_timestamp(), now_ts, trimmed);
    }
    Err(format!(
        "unsupported time specification '{trimmed}' (expected 30m/2h/1h30m/3d/1w, RFC 3339, or tonight/tomorrow/tomorrow 9am/next week)"
    ))
}

/// Resolves mutually exclusive timestamp/relative/natural-time options for snooze and followup.
pub fn resolve_target_timestamp(
    ts: Option<i64>,
    rel: Option<&str>,
    until: Option<&str>,
    now_ts: i64,
) -> Result<i64, String> {
    let present =
        usize::from(ts.is_some()) + usize::from(rel.is_some()) + usize::from(until.is_some());
    if present > 1 {
        return Err(
            "conflicting time options: specify only one timestamp, --in duration, or --until/--at target"
                .to_owned(),
        );
    }
    if let Some(raw_ts) = ts {
        return Ok(raw_ts);
    }
    match rel.or(until) {
        Some(spec) => parse_time_spec(spec, now_ts),
        None => Err("provide a target time (--until-ts/--at-ts, --in, or --until/--at)".to_owned()),
    }
}

fn ensure_future_ts(target_ts: i64, now_ts: i64, raw: &str) -> Result<i64, String> {
    if target_ts <= now_ts {
        return Err(format!("target time '{raw}' must be in the future"));
    }
    Ok(target_ts)
}

fn utc_at_hms(date: time::Date, h: u8, m: u8) -> Result<i64, String> {
    Time::from_hms(h, m, 0)
        .map(|t| date.with_time(t).assume_utc().unix_timestamp())
        .map_err(|e| e.to_string())
}

fn parse_natural_preset(raw: &str, now_dt: OffsetDateTime) -> Result<Option<i64>, String> {
    let norm = raw
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_ascii_lowercase();
    let now_ts = now_dt.unix_timestamp();
    let next_day = || {
        now_dt
            .date()
            .next_day()
            .ok_or_else(|| "date overflow computing tomorrow".to_owned())
    };

    match norm.as_str() {
        "tonight" | "今晚" => {
            for h in [20u8, 22] {
                let ts = utc_at_hms(now_dt.date(), h, 0)?;
                if ts > now_ts {
                    return Ok(Some(ts));
                }
            }
            Ok(Some(utc_at_hms(next_day()?, 20, 0)?))
        }
        "tomorrow" | "明天" => Ok(Some(utc_at_hms(next_day()?, 9, 0)?)),
        "next week" | "下周" | "next monday" | "下周一" => {
            let days = 7 - i64::from(now_dt.weekday().number_days_from_monday());
            let next_mon = now_dt
                .date()
                .checked_add(Duration::days(days))
                .ok_or_else(|| "date overflow computing next week".to_owned())?;
            Ok(Some(utc_at_hms(next_mon, 9, 0)?))
        }
        _ => match norm.strip_prefix("tomorrow ") {
            Some(rest) => {
                let (h, m) = parse_simple_time_of_day(rest.trim())?;
                Ok(Some(utc_at_hms(next_day()?, h, m)?))
            }
            None => Ok(None),
        },
    }
}

fn parse_simple_time_of_day(raw: &str) -> Result<(u8, u8), String> {
    let s = raw.trim();
    let (body, is_pm, is_am) = if let Some(b) = s.strip_suffix("am") {
        (b.trim(), false, true)
    } else if let Some(b) = s.strip_suffix("pm") {
        (b.trim(), true, false)
    } else {
        (s, false, false)
    };
    let (h_str, m_str) = body
        .split_once(':')
        .map_or((body, None), |(h, m)| (h.trim(), Some(m.trim())));
    let mut hour: u8 = h_str
        .parse()
        .map_err(|_| format!("invalid time of day '{raw}'"))?;
    let minute: u8 = m_str.map_or(Ok(0), |m| {
        m.parse().map_err(|_| format!("invalid minute in '{raw}'"))
    })?;
    if is_am || is_pm {
        if !(1..=12).contains(&hour) {
            return Err(format!("12-hour clock requires hour 1..=12 in '{raw}'"));
        }
        hour = match (is_pm, hour) {
            (false, 12) => 0,
            (false, h) => h,
            (true, 12) => 12,
            (true, h) => h + 12,
        };
    }
    Time::from_hms(hour, minute, 0).map_err(|e| format!("invalid time '{raw}': {e}"))?;
    Ok((hour, minute))
}

fn parse_relative_duration(raw: &str) -> Result<Option<i64>, String> {
    let compact: String = raw.chars().filter(|c| !c.is_ascii_whitespace()).collect();
    let bytes = compact.as_bytes();
    if bytes.is_empty() || !bytes[0].is_ascii_digit() {
        return Ok(None);
    }
    let (mut idx, mut total_secs) = (0usize, 0i64);
    while idx < bytes.len() {
        let start = idx;
        while idx < bytes.len() && bytes[idx].is_ascii_digit() {
            idx += 1;
        }
        if idx == start || idx >= bytes.len() {
            return Ok(None);
        }
        let qty: i64 = compact[start..idx]
            .parse()
            .map_err(|_| format!("relative duration '{raw}' overflows"))?;
        let unit_secs: i64 = match bytes[idx].to_ascii_lowercase() as char {
            'w' => 7 * 86_400,
            'd' => 86_400,
            'h' => 3_600,
            'm' => 60,
            's' => 1,
            _ => return Ok(None),
        };
        idx += 1;
        let delta = qty
            .checked_mul(unit_secs)
            .ok_or_else(|| format!("relative duration '{raw}' overflows"))?;
        total_secs = total_secs
            .checked_add(delta)
            .ok_or_else(|| format!("relative duration '{raw}' overflows"))?;
    }
    if total_secs <= 0 {
        return Err(format!(
            "relative duration '{raw}' must be greater than zero"
        ));
    }
    Ok(Some(total_secs))
}
