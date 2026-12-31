#![forbid(unsafe_code)]

use super::{normalize_sender_addr, now_unix};
use crate::StoreResult;
use plume_core::{
    AccountId, CategoryBreakdownItem, DailyVolumePoint, HourlyBucket, INSIGHTS_TOP_SENDERS_LIMIT,
    InboxInsightsOverview, InboxInsightsReport, TopSenderInsight, clamp_insights_days,
};
use rusqlite::{Connection, params};
use std::collections::{BTreeMap, HashMap};
use time::{Duration, OffsetDateTime};

const INSIGHTS_EXCLUDED_FOLDERS_SQL: &str = "m.is_draft = 0
    AND NOT EXISTS (
        SELECT 1 FROM folders f
        WHERE f.account_id = m.account_id
          AND f.path = m.folder_path
          AND f.special_use IN ('trash', 'drafts')
    )
    AND lower(m.folder_path) NOT LIKE '%trash%'
    AND lower(m.folder_path) NOT LIKE '%deleted%'
    AND lower(m.folder_path) NOT LIKE '%bin%'
    AND lower(m.folder_path) NOT LIKE '%draft%'
    AND m.folder_path NOT LIKE '%已删除%'
    AND m.folder_path NOT LIKE '%废纸篓%'
    AND m.folder_path NOT LIKE '%草稿%'";

#[derive(Default)]
struct SenderAgg {
    latest_name: Option<(i64, String)>,
    total_count: u64,
    unread_count: u64,
}

fn round1(value: f64) -> f64 {
    (value * 10.0).round() / 10.0
}

fn format_utc_day_key(dt: OffsetDateTime) -> String {
    format!(
        "{:04}-{:02}-{:02}",
        dt.year(),
        u8::from(dt.month()),
        dt.day()
    )
}

fn normalize_category(raw: Option<String>) -> String {
    let trimmed = raw
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("primary");
    trimmed.to_ascii_lowercase()
}

/// Computes local inbox activity and triage insights over the given rolling window
/// using the current UTC timestamp.
pub fn get_inbox_insights(
    conn: &Connection,
    window_days: u32,
    account_id: Option<&AccountId>,
) -> StoreResult<InboxInsightsReport> {
    get_inbox_insights_at(conn, window_days, account_id, now_unix())
}

/// Computes local inbox activity and triage insights at a specific UTC timestamp.
pub fn get_inbox_insights_at(
    conn: &Connection,
    window_days: u32,
    account_id: Option<&AccountId>,
    now_ts: i64,
) -> StoreResult<InboxInsightsReport> {
    let clamped_days = clamp_insights_days(window_days);
    let cutoff_ts = now_ts.saturating_sub(i64::from(clamped_days) * 86_400);

    let mut total_received: u64 = 0;
    let mut unread_count: u64 = 0;
    let mut starred_count: u64 = 0;
    let mut needs_reply_count: u64 = 0;

    let mut daily_map: BTreeMap<String, (u64, u64)> = BTreeMap::new();
    let mut category_counts: HashMap<String, u64> = HashMap::new();
    let mut hourly_counts = [0u64; 24];
    let mut sender_aggs: HashMap<String, SenderAgg> = HashMap::new();

    let mut process_row = |date_ts: i64,
                           is_read: bool,
                           is_starred: bool,
                           needs_reply: bool,
                           category_raw: Option<String>,
                           from_addr_raw: String,
                           from_name_raw: Option<String>| {
        total_received += 1;
        if !is_read {
            unread_count += 1;
        }
        if is_starred {
            starred_count += 1;
        }
        if needs_reply {
            needs_reply_count += 1;
        }

        if let Ok(dt) = OffsetDateTime::from_unix_timestamp(date_ts) {
            let day_key = format_utc_day_key(dt);
            let entry = daily_map.entry(day_key).or_insert((0, 0));
            entry.0 += 1;
            if !is_read {
                entry.1 += 1;
            }
            let hour = usize::from(dt.hour());
            if hour < 24 {
                hourly_counts[hour] += 1;
            }
        }

        let category = normalize_category(category_raw);
        *category_counts.entry(category).or_insert(0) += 1;

        let addr = normalize_sender_addr(&from_addr_raw);
        if !addr.is_empty() {
            let agg = sender_aggs.entry(addr).or_default();
            agg.total_count += 1;
            if !is_read {
                agg.unread_count += 1;
            }
            if let Some(name) = from_name_raw
                .map(|s| s.trim().to_owned())
                .filter(|s| !s.is_empty())
            {
                let should_replace = match &agg.latest_name {
                    Some((prev_ts, _)) => date_ts >= *prev_ts,
                    None => true,
                };
                if should_replace {
                    agg.latest_name = Some((date_ts, name));
                }
            }
        }
    };

    if let Some(acc) = account_id {
        let sql = format!(
            "SELECT m.date_ts, m.is_read, m.is_starred, m.needs_reply,
                    m.mail_category, m.from_addr, m.from_name
             FROM messages m
             WHERE {INSIGHTS_EXCLUDED_FOLDERS_SQL}
               AND m.date_ts >= ?1
               AND m.account_id = ?2"
        );
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(params![cutoff_ts, acc.0.as_str()], |r| {
            Ok((
                r.get::<_, i64>(0)?,
                r.get::<_, i32>(1)? != 0,
                r.get::<_, i32>(2)? != 0,
                r.get::<_, i32>(3)? != 0,
                r.get::<_, Option<String>>(4)?,
                r.get::<_, String>(5)?,
                r.get::<_, Option<String>>(6)?,
            ))
        })?;
        for row in rows {
            let (date_ts, is_read, is_starred, needs_reply, cat, from_addr, from_name) = row?;
            process_row(
                date_ts,
                is_read,
                is_starred,
                needs_reply,
                cat,
                from_addr,
                from_name,
            );
        }
    } else {
        let sql = format!(
            "SELECT m.date_ts, m.is_read, m.is_starred, m.needs_reply,
                    m.mail_category, m.from_addr, m.from_name
             FROM messages m
             WHERE {INSIGHTS_EXCLUDED_FOLDERS_SQL}
               AND m.date_ts >= ?1"
        );
        let mut stmt = conn.prepare(&sql)?;
        let rows = stmt.query_map(params![cutoff_ts], |r| {
            Ok((
                r.get::<_, i64>(0)?,
                r.get::<_, i32>(1)? != 0,
                r.get::<_, i32>(2)? != 0,
                r.get::<_, i32>(3)? != 0,
                r.get::<_, Option<String>>(4)?,
                r.get::<_, String>(5)?,
                r.get::<_, Option<String>>(6)?,
            ))
        })?;
        for row in rows {
            let (date_ts, is_read, is_starred, needs_reply, cat, from_addr, from_name) = row?;
            process_row(
                date_ts,
                is_read,
                is_starred,
                needs_reply,
                cat,
                from_addr,
                from_name,
            );
        }
    }

    // Fill contiguous daily buckets across the window when data is present so charts have
    // accurate spacing across quiet days.
    if total_received > 0
        && let Ok(now_dt) = OffsetDateTime::from_unix_timestamp(now_ts)
    {
        for offset in 0..clamped_days {
            let day_dt = now_dt - Duration::days(i64::from(offset));
            daily_map
                .entry(format_utc_day_key(day_dt))
                .or_insert((0, 0));
        }
    }

    let daily_volume: Vec<DailyVolumePoint> = daily_map
        .into_iter()
        .map(|(day_key, (received, unread))| DailyVolumePoint {
            day_key,
            received,
            unread,
        })
        .collect();

    let mut categories: Vec<CategoryBreakdownItem> = category_counts
        .into_iter()
        .map(|(category, count)| {
            let share_pct = if total_received > 0 {
                round1((count as f64 / total_received as f64) * 100.0)
            } else {
                0.0
            };
            CategoryBreakdownItem {
                category,
                count,
                share_pct,
            }
        })
        .collect();
    categories.sort_by(|a, b| {
        b.count
            .cmp(&a.count)
            .then_with(|| a.category.cmp(&b.category))
    });

    let hourly_distribution: Vec<HourlyBucket> = (0u8..24u8)
        .map(|hour| HourlyBucket {
            hour,
            count: hourly_counts[usize::from(hour)],
        })
        .collect();

    let peak_hour_utc = if total_received > 0 {
        hourly_distribution
            .iter()
            .max_by(|a, b| a.count.cmp(&b.count).then_with(|| b.hour.cmp(&a.hour)))
            .map(|b| b.hour)
    } else {
        None
    };

    let mut top_senders: Vec<TopSenderInsight> = sender_aggs
        .into_iter()
        .map(|(sender_addr, agg)| {
            let read_count = agg.total_count.saturating_sub(agg.unread_count);
            let read_rate_pct = if agg.total_count > 0 {
                round1((read_count as f64 / agg.total_count as f64) * 100.0)
            } else {
                0.0
            };
            TopSenderInsight {
                sender_addr,
                sender_name: agg.latest_name.map(|(_, name)| name),
                total_count: agg.total_count,
                unread_count: agg.unread_count,
                read_rate_pct,
            }
        })
        .collect();
    top_senders.sort_by(|a, b| {
        b.total_count
            .cmp(&a.total_count)
            .then_with(|| b.unread_count.cmp(&a.unread_count))
            .then_with(|| a.sender_addr.cmp(&b.sender_addr))
    });
    top_senders.truncate(INSIGHTS_TOP_SENDERS_LIMIT);

    let read_rate_pct = if total_received > 0 {
        let read_count = total_received.saturating_sub(unread_count);
        round1((read_count as f64 / total_received as f64) * 100.0)
    } else {
        0.0
    };
    let avg_per_day = round1(total_received as f64 / f64::from(clamped_days));

    Ok(InboxInsightsReport {
        generated_at_ts: now_ts,
        account_id: account_id.cloned(),
        overview: InboxInsightsOverview {
            window_days: clamped_days,
            total_received,
            unread_count,
            starred_count,
            needs_reply_count,
            read_rate_pct,
            avg_per_day,
            peak_hour_utc,
        },
        daily_volume,
        categories,
        hourly_distribution,
        top_senders,
    })
}
