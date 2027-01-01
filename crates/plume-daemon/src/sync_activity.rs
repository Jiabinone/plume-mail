#![forbid(unsafe_code)]

use crate::AccountSyncHealthTelemetry;
use plume_core::{
    AccountId, AccountInfo, AccountProtocol, SYNC_ACTIVITY_MAX_PER_ACCOUNT, SyncActivityEntry,
    SyncActivityKind, SyncActivityLevel, SyncActivityReport, SyncActivitySummary,
    clamp_sync_activity_limit, scrub_sync_error_message,
};
use std::collections::{HashMap, VecDeque};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Instant;

static NEXT_SYNC_ACTIVITY_SEQ: AtomicU64 = AtomicU64::new(1);

/// Monotonic sequence number for ordering sync activity entries that share a timestamp.
pub fn next_sync_activity_seq() -> u64 {
    NEXT_SYNC_ACTIVITY_SEQ.fetch_add(1, Ordering::Relaxed)
}

/// Compact ring-buffer event stored inside [`AccountSyncHealthTelemetry`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredSyncActivityEvent {
    pub seq: u64,
    pub ts: i64,
    pub kind: SyncActivityKind,
    pub level: SyncActivityLevel,
    pub duration_ms: Option<u64>,
    pub backoff_secs: Option<u64>,
    pub consecutive_errors: u32,
    pub message: Option<String>,
}

/// Pushes a scrubbed lifecycle event into an account's bounded ring buffer,
/// evicting the oldest entries once [`SYNC_ACTIVITY_MAX_PER_ACCOUNT`] is exceeded.
pub fn push_sync_event(
    buf: &mut VecDeque<StoredSyncActivityEvent>,
    ts: i64,
    kind: SyncActivityKind,
    duration_ms: Option<u64>,
    backoff_secs: Option<u64>,
    consecutive_errors: u32,
    message: Option<&str>,
) {
    let scrubbed = message
        .map(scrub_sync_error_message)
        .filter(|s| !s.is_empty());
    let event = StoredSyncActivityEvent {
        seq: next_sync_activity_seq(),
        ts,
        kind,
        level: kind.default_level(),
        duration_ms,
        backoff_secs,
        consecutive_errors,
        message: scrubbed,
    };
    while buf.len() >= SYNC_ACTIVITY_MAX_PER_ACCOUNT {
        buf.pop_front();
    }
    buf.push_back(event);
}

/// Computes elapsed milliseconds since `active_started_at` and consumes the timer.
pub fn take_duration_ms(active_started_at: &mut Option<Instant>) -> Option<u64> {
    active_started_at.take().map(|started| {
        let ms = started.elapsed().as_millis();
        u64::try_from(ms).unwrap_or(u64::MAX)
    })
}

/// Materializes all buffered events across accounts into a filtered, descending-sorted report.
pub fn build_sync_activity_report(
    accounts: &[AccountInfo],
    telemetry: &HashMap<AccountId, AccountSyncHealthTelemetry>,
    account_filter: Option<&AccountId>,
    level_filter: Option<SyncActivityLevel>,
    limit: Option<usize>,
    now_ts: i64,
) -> SyncActivityReport {
    let account_map: HashMap<&AccountId, &AccountInfo> =
        accounts.iter().map(|a| (&a.id, a)).collect();

    let mut entries = Vec::new();
    for (acct_id, tel) in telemetry {
        if let Some(filter_id) = account_filter
            && acct_id != filter_id
        {
            continue;
        }
        let (display_name, email, protocol) = match account_map.get(acct_id) {
            Some(acct) => (
                acct.display_name.clone(),
                acct.email.address.clone(),
                acct.protocol,
            ),
            None => (
                acct_id.as_str().to_owned(),
                acct_id.as_str().to_owned(),
                AccountProtocol::ImapSmtp,
            ),
        };
        for ev in &tel.recent_events {
            entries.push(SyncActivityEntry {
                seq: ev.seq,
                ts: ev.ts,
                account_id: acct_id.clone(),
                display_name: display_name.clone(),
                email: email.clone(),
                protocol,
                kind: ev.kind,
                level: ev.level,
                duration_ms: ev.duration_ms,
                backoff_secs: ev.backoff_secs,
                consecutive_errors: ev.consecutive_errors,
                message: ev.message.clone(),
            });
        }
    }

    finalize_sync_activity_report(entries, account_filter, level_filter, limit, now_ts)
}

/// Applies filters, descending sort (`ts DESC, seq DESC`), limit clamping, and KPI aggregation.
pub fn finalize_sync_activity_report(
    mut entries: Vec<SyncActivityEntry>,
    account_filter: Option<&AccountId>,
    level_filter: Option<SyncActivityLevel>,
    limit: Option<usize>,
    now_ts: i64,
) -> SyncActivityReport {
    entries.retain(|entry| {
        if let Some(acct_id) = account_filter
            && &entry.account_id != acct_id
        {
            return false;
        }
        if let Some(level) = level_filter
            && entry.level != level
        {
            return false;
        }
        true
    });

    entries.sort_by(|a, b| b.ts.cmp(&a.ts).then_with(|| b.seq.cmp(&a.seq)));

    let max_items = clamp_sync_activity_limit(limit);
    entries.truncate(max_items);

    let summary = SyncActivitySummary::from_entries(&entries);
    SyncActivityReport {
        generated_at_ts: now_ts,
        summary,
        entries,
    }
}

/// Clears buffered sync activity events for one account or all accounts.
/// In `--demo` mode, also flags cleared accounts so seeded demo events stay cleared.
pub fn clear_sync_activity_map(
    telemetry: &mut HashMap<AccountId, AccountSyncHealthTelemetry>,
    account_filter: Option<&AccountId>,
    known_demo_accounts: &[AccountId],
    demo_mode: bool,
) -> u64 {
    let mut cleared = 0u64;
    match account_filter {
        Some(acct_id) => {
            if demo_mode {
                let entry = telemetry.entry(acct_id.clone()).or_default();
                cleared = cleared.saturating_add(entry.recent_events.len() as u64);
                entry.recent_events.clear();
                entry.demo_activity_cleared = true;
            } else if let Some(entry) = telemetry.get_mut(acct_id) {
                cleared = cleared.saturating_add(entry.recent_events.len() as u64);
                entry.recent_events.clear();
            }
        }
        None => {
            for entry in telemetry.values_mut() {
                cleared = cleared.saturating_add(entry.recent_events.len() as u64);
                entry.recent_events.clear();
                if demo_mode {
                    entry.demo_activity_cleared = true;
                }
            }
            if demo_mode {
                for acct_id in known_demo_accounts {
                    let entry = telemetry.entry(acct_id.clone()).or_default();
                    entry.demo_activity_cleared = true;
                }
            }
        }
    }
    cleared
}
