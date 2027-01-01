#![forbid(unsafe_code)]

use crate::AccountSyncHealthTelemetry;
use crate::sync_activity::finalize_sync_activity_report;
use plume_core::{
    AccountId, AccountInfo, AccountProtocol, SyncActivityEntry, SyncActivityKind,
    SyncActivityLevel, SyncActivityReport, scrub_sync_error_message,
};
use std::collections::HashMap;

fn demo_protocol_for_account(acct: &AccountInfo) -> AccountProtocol {
    if acct.protocol != AccountProtocol::ImapSmtp {
        return acct.protocol;
    }
    match acct.id.as_str() {
        "gmail" => AccountProtocol::GmailApi,
        "work" => AccountProtocol::MicrosoftGraph,
        _ => acct.protocol,
    }
}

fn static_demo_entries_for_account(acct: &AccountInfo, now_ts: i64) -> Vec<SyncActivityEntry> {
    let protocol = demo_protocol_for_account(acct);
    let make = |seq: u64,
                offset_secs: i64,
                kind: SyncActivityKind,
                duration_ms: Option<u64>,
                backoff_secs: Option<u64>,
                consecutive_errors: u32,
                raw_msg: Option<&str>| SyncActivityEntry {
        seq,
        ts: now_ts - offset_secs,
        account_id: acct.id.clone(),
        display_name: acct.display_name.clone(),
        email: acct.email.address.clone(),
        protocol,
        kind,
        level: kind.default_level(),
        duration_ms,
        backoff_secs,
        consecutive_errors,
        message: raw_msg.map(scrub_sync_error_message),
    };

    match acct.id.as_str() {
        "gmail" => vec![
            make(
                10,
                620,
                SyncActivityKind::Started,
                None,
                None,
                0,
                Some("Sync cycle started (Gmail API delta)"),
            ),
            make(
                11,
                619,
                SyncActivityKind::Succeeded,
                Some(184),
                None,
                0,
                Some("Fetched 3 new messages, 1 flag update"),
            ),
            make(
                12,
                95,
                SyncActivityKind::IdleEntered,
                None,
                None,
                0,
                Some("Push watch & IDLE channel active"),
            ),
        ],
        "work" => vec![
            make(
                20,
                1_480,
                SyncActivityKind::Started,
                None,
                None,
                0,
                Some("Sync cycle started (Graph delta query)"),
            ),
            make(
                21,
                1_478,
                SyncActivityKind::Backoff,
                Some(812),
                Some(15),
                1,
                Some("HTTP 429 throttling with Authorization: Bearer demo_secret_token_9f2a"),
            ),
            make(
                22,
                261,
                SyncActivityKind::Started,
                None,
                None,
                0,
                Some("Retry cycle started (INBOX + Sent)"),
            ),
            make(
                23,
                260,
                SyncActivityKind::Succeeded,
                Some(312),
                None,
                0,
                Some("Sync recovered; delta token updated"),
            ),
        ],
        "icloud" => vec![
            make(
                30,
                1_165,
                SyncActivityKind::Started,
                None,
                None,
                0,
                Some("Sync cycle started (IMAP SSL 993)"),
            ),
            make(
                31,
                1_162,
                SyncActivityKind::Error,
                Some(1_940),
                None,
                1,
                Some("IMAP login failed for imaps://jiabin:s3cr3tPass@p99-imap.mail.me.com:993"),
            ),
            make(
                32,
                1_140,
                SyncActivityKind::Backoff,
                Some(640),
                Some(30),
                2,
                Some("IMAP connection reset by peer (p99-imap.mail.me.com:993)"),
            ),
        ],
        _ => vec![
            make(
                40,
                420,
                SyncActivityKind::Started,
                None,
                None,
                0,
                Some("Sync cycle started"),
            ),
            make(
                41,
                419,
                SyncActivityKind::Succeeded,
                Some(245),
                None,
                0,
                Some("Mailbox synchronized"),
            ),
        ],
    }
}

/// Counts static demo entries that would currently be displayed (not yet cleared).
pub fn count_visible_demo_activity_entries(
    accounts: &[AccountInfo],
    telemetry: &HashMap<AccountId, AccountSyncHealthTelemetry>,
    account_filter: Option<&AccountId>,
) -> u64 {
    let mut count = 0u64;
    for acct in accounts {
        if let Some(filter_id) = account_filter
            && &acct.id != filter_id
        {
            continue;
        }
        if telemetry
            .get(&acct.id)
            .is_some_and(|t| t.demo_activity_cleared)
        {
            continue;
        }
        let n = static_demo_entries_for_account(acct, 0).len() as u64;
        count = count.saturating_add(n);
    }
    count
}

/// Builds the `--demo` sync activity report by merging deterministic multi-protocol
/// fixture entries with any live telemetry events recorded during the session.
pub fn build_demo_sync_activity_report(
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
    for acct in accounts {
        let cleared = telemetry
            .get(&acct.id)
            .is_some_and(|t| t.demo_activity_cleared);
        if !cleared {
            entries.extend(static_demo_entries_for_account(acct, now_ts));
        }
    }

    for (acct_id, tel) in telemetry {
        let (display_name, email, protocol) = match account_map.get(acct_id) {
            Some(acct) => (
                acct.display_name.clone(),
                acct.email.address.clone(),
                demo_protocol_for_account(acct),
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
