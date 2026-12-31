use crate::{StoreError, StoreResult};
use plume_core::{
    DomainTrustLevel, DomainTrustPolicy, PrivacyShieldStats, TrackerHostStat,
    domain_lookup_candidates, normalize_policy_domain,
};
use rusqlite::{Connection, OptionalExtension, Row, params};

fn row_to_domain_policy(row: &Row<'_>) -> rusqlite::Result<DomainTrustPolicy> {
    let level_raw: String = row.get(1)?;
    let level = DomainTrustLevel::parse_strict(&level_raw).unwrap_or(DomainTrustLevel::Suspicious);
    Ok(DomainTrustPolicy {
        domain: row.get(0)?,
        level,
        note: row.get(2)?,
        created_at_ts: row.get(3)?,
        updated_at_ts: row.get(4)?,
    })
}

pub fn list_domain_policies(
    conn: &Connection,
    level_filter: Option<DomainTrustLevel>,
) -> StoreResult<Vec<DomainTrustPolicy>> {
    if let Some(level) = level_filter {
        let mut stmt = conn.prepare(
            "SELECT domain, level, note, created_at_ts, updated_at_ts
             FROM domain_policies
             WHERE level = ?1
             ORDER BY updated_at_ts DESC, domain ASC",
        )?;
        let rows = stmt
            .query_map([level.as_str()], row_to_domain_policy)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(rows)
    } else {
        let mut stmt = conn.prepare(
            "SELECT domain, level, note, created_at_ts, updated_at_ts
             FROM domain_policies
             ORDER BY updated_at_ts DESC, domain ASC",
        )?;
        let rows = stmt
            .query_map([], row_to_domain_policy)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(rows)
    }
}

pub fn upsert_domain_policy(
    conn: &mut Connection,
    raw_domain: &str,
    level: DomainTrustLevel,
    note: Option<&str>,
    now_ts: i64,
) -> StoreResult<DomainTrustPolicy> {
    let domain = normalize_policy_domain(raw_domain).map_err(StoreError::InvalidState)?;
    let existing: Option<(i64, String)> = conn
        .query_row(
            "SELECT created_at_ts, note FROM domain_policies WHERE domain = ?1",
            [&domain],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )
        .optional()?;
    let (created_at_ts, resolved_note) = match (existing, note) {
        (Some((created, _)), Some(explicit)) => (created, explicit.trim().to_owned()),
        (Some((created, existing_note)), None) => (created, existing_note),
        (None, Some(explicit)) => (now_ts, explicit.trim().to_owned()),
        (None, None) => (now_ts, String::new()),
    };

    conn.execute(
        "INSERT INTO domain_policies (domain, level, note, created_at_ts, updated_at_ts)
         VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT(domain) DO UPDATE SET
             level = excluded.level,
             note = excluded.note,
             updated_at_ts = excluded.updated_at_ts",
        params![domain, level.as_str(), resolved_note, created_at_ts, now_ts],
    )?;

    Ok(DomainTrustPolicy {
        domain,
        level,
        note: resolved_note,
        created_at_ts,
        updated_at_ts: now_ts,
    })
}

pub fn delete_domain_policy(conn: &mut Connection, raw_domain: &str) -> StoreResult<bool> {
    let domain = normalize_policy_domain(raw_domain).map_err(StoreError::InvalidState)?;
    let changed = conn.execute("DELETE FROM domain_policies WHERE domain = ?1", [domain])?;
    Ok(changed > 0)
}

/// Resolves the most-specific active [`DomainTrustPolicy`] for a sender address or domain.
///
/// Exact domain matches take precedence over parent domain matches (e.g. `mail.partner.com`
/// overrides `partner.com`). Public suffixes are never matched.
pub fn resolve_domain_policy_for_sender(
    conn: &Connection,
    sender_or_domain: &str,
) -> StoreResult<Option<DomainTrustPolicy>> {
    let Ok(normalized) = normalize_policy_domain(sender_or_domain) else {
        return Ok(None);
    };
    let candidates = domain_lookup_candidates(&normalized);
    if candidates.is_empty() {
        return Ok(None);
    }
    let mut stmt = conn.prepare(
        "SELECT domain, level, note, created_at_ts, updated_at_ts
         FROM domain_policies
         WHERE domain = ?1",
    )?;
    for candidate in candidates {
        if let Some(policy) = stmt
            .query_row([&candidate], row_to_domain_policy)
            .optional()?
        {
            return Ok(Some(policy));
        }
    }
    Ok(None)
}

pub fn record_message_tracker_stats(
    conn: &mut Connection,
    message_id: &str,
    account_id: &str,
    blocked_count: usize,
    tracker_hosts: &[String],
    scanned_at_ts: i64,
) -> StoreResult<()> {
    let mut normalized_hosts: Vec<String> = tracker_hosts
        .iter()
        .map(|h| h.trim().trim_matches('.').to_ascii_lowercase())
        .filter(|h| !h.is_empty())
        .collect();
    normalized_hosts.sort();
    normalized_hosts.dedup();
    let hosts_json = serde_json::to_string(&normalized_hosts)?;
    conn.execute(
        "INSERT INTO message_tracker_stats (
            message_id, account_id, blocked_count, tracker_hosts_json, scanned_at_ts
         ) VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT(message_id) DO UPDATE SET
             account_id = excluded.account_id,
             blocked_count = excluded.blocked_count,
             tracker_hosts_json = excluded.tracker_hosts_json,
             scanned_at_ts = excluded.scanned_at_ts",
        params![
            message_id,
            account_id,
            blocked_count as i64,
            hosts_json,
            scanned_at_ts
        ],
    )?;
    Ok(())
}

pub fn get_privacy_shield_stats(
    conn: &Connection,
    top_limit: usize,
) -> StoreResult<PrivacyShieldStats> {
    let mut total_trackers_blocked: u64 = 0;
    let mut messages_scanned: u64 = 0;
    let mut messages_with_trackers: u64 = 0;
    let mut host_totals: std::collections::HashMap<String, (u64, u64)> =
        std::collections::HashMap::new();

    {
        let mut stmt =
            conn.prepare("SELECT blocked_count, tracker_hosts_json FROM message_tracker_stats")?;
        let mut rows = stmt.query([])?;
        while let Some(row) = rows.next()? {
            let blocked_raw: i64 = row.get(0)?;
            let blocked = blocked_raw.max(0) as u64;
            let hosts_json: String = row.get(1)?;
            let hosts: Vec<String> = serde_json::from_str(&hosts_json).unwrap_or_default();

            messages_scanned = messages_scanned.saturating_add(1);
            total_trackers_blocked = total_trackers_blocked.saturating_add(blocked);
            if blocked > 0 {
                messages_with_trackers = messages_with_trackers.saturating_add(1);
            }
            if !hosts.is_empty() && blocked > 0 {
                if hosts.len() == 1 {
                    let entry = host_totals.entry(hosts[0].clone()).or_insert((0, 0));
                    entry.0 = entry.0.saturating_add(blocked);
                    entry.1 = entry.1.saturating_add(1);
                } else {
                    let host_count = hosts.len() as u64;
                    let base = blocked / host_count;
                    let remainder = blocked % host_count;
                    for (idx, host) in hosts.into_iter().enumerate() {
                        let extra = if (idx as u64) < remainder { 1 } else { 0 };
                        let share = base + extra;
                        if share > 0 {
                            let entry = host_totals.entry(host).or_insert((0, 0));
                            entry.0 = entry.0.saturating_add(share);
                            entry.1 = entry.1.saturating_add(1);
                        }
                    }
                }
            }
        }
    }

    let mut top_tracker_hosts: Vec<TrackerHostStat> = host_totals
        .into_iter()
        .map(|(host, (blocked_count, message_count))| TrackerHostStat {
            host,
            blocked_count,
            message_count,
        })
        .collect();
    top_tracker_hosts.sort_by(|a, b| {
        b.blocked_count
            .cmp(&a.blocked_count)
            .then_with(|| a.host.cmp(&b.host))
    });
    let effective_limit = if top_limit == 0 { 8 } else { top_limit.min(50) };
    top_tracker_hosts.truncate(effective_limit);

    let mut trusted_policy_count = 0usize;
    let mut suspicious_policy_count = 0usize;
    let mut blocked_policy_count = 0usize;
    {
        let mut stmt =
            conn.prepare("SELECT level, COUNT(*) FROM domain_policies GROUP BY level")?;
        let mut rows = stmt.query([])?;
        while let Some(row) = rows.next()? {
            let level: String = row.get(0)?;
            let count: i64 = row.get(1)?;
            match DomainTrustLevel::parse_strict(&level) {
                Some(DomainTrustLevel::Trusted) => trusted_policy_count = count.max(0) as usize,
                Some(DomainTrustLevel::Suspicious) => {
                    suspicious_policy_count = count.max(0) as usize
                }
                Some(DomainTrustLevel::Blocked) => blocked_policy_count = count.max(0) as usize,
                None => {}
            }
        }
    }

    Ok(PrivacyShieldStats {
        total_trackers_blocked,
        messages_scanned,
        messages_with_trackers,
        top_tracker_hosts,
        trusted_policy_count,
        suspicious_policy_count,
        blocked_policy_count,
    })
}
