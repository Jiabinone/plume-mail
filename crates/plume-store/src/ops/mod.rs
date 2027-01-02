mod accounts;
mod ai_cache_batch;
mod ai_telemetry;
mod attachments;
mod backfills;
mod duplicates;
mod insights;
mod labels_and_threads;
mod messages_query;
mod messages_write;
mod offline_queue;
mod ooo;
mod outbox;
mod privacy;
mod productivity;
mod rag;
mod recurring;
mod retention;
mod rule_audit;
mod rules_apply;
mod rules_crud;
mod screener;
mod search;
mod search_health;
mod security_audit;
mod senders;
mod storage;
mod storage_hogs;
mod subscriptions;
mod temp_mail_and_settings;
mod translation_glossary;
mod translation_memory;
mod triage;

pub use accounts::*;
pub use ai_cache_batch::*;
pub use ai_telemetry::*;
pub use attachments::*;
pub use backfills::*;
pub use duplicates::*;
pub use insights::*;
pub use labels_and_threads::*;
pub use messages_query::*;
pub use messages_write::*;
pub use offline_queue::*;
pub use ooo::*;
pub use outbox::*;
pub use privacy::*;
pub use productivity::*;
pub use rag::*;
pub use recurring::*;
pub use retention::*;
pub use rule_audit::*;
pub use rules_apply::*;
pub use rules_crud::*;
pub use screener::*;
pub use search::*;
pub use search_health::*;
pub use security_audit::*;
pub use senders::*;
pub use storage::*;
pub use storage_hogs::*;
pub use subscriptions::*;
pub use temp_mail_and_settings::*;
pub use translation_glossary::*;
pub use translation_memory::*;
pub use triage::*;

use plume_core::{
    AccountId, AccountSyncState, EmailAddress, FolderPath, MailCategory, MessageId, MessageSummary,
    MessageUid, SenderPreference,
};
use rusqlite::Row;

pub(super) fn now_unix() -> i64 {
    time::OffsetDateTime::now_utc().unix_timestamp()
}

pub(super) fn escape_like(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    for ch in raw.chars() {
        match ch {
            '\\' | '%' | '_' => {
                out.push('\\');
                out.push(ch);
            }
            _ => out.push(ch),
        }
    }
    out
}

pub(super) fn normalize_sender_addr(sender_addr: &str) -> String {
    sender_addr.trim().to_ascii_lowercase()
}

pub(super) fn map_sender_preference(r: &Row<'_>) -> rusqlite::Result<SenderPreference> {
    let auto_translate: Option<i64> = r.get(1)?;
    let force_light_paper: Option<i64> = r.get(4)?;
    let default_category_str: Option<String> = r.get(5)?;
    let default_category = default_category_str
        .as_deref()
        .and_then(MailCategory::parse_loose);
    let is_vip: Option<i64> = r.get(6)?;
    Ok(SenderPreference {
        sender_addr: r.get(0)?,
        auto_translate: auto_translate.map(|v| v != 0),
        display_mode: r.get(2)?,
        engine: r.get(3)?,
        force_light_paper: force_light_paper.map(|v| v != 0),
        default_category,
        is_vip: is_vip.map(|v| v != 0),
        unsubscribed_at_ts: r.get(7)?,
        updated_at_ts: r.get(8)?,
    })
}

pub(super) fn map_message_summary(r: &Row<'_>) -> rusqlite::Result<MessageSummary> {
    let to_json: String = r.get(9)?;
    let to: Vec<EmailAddress> = serde_json::from_str(&to_json).unwrap_or_default();
    let category_str: Option<String> = r.get(21)?;
    let category = category_str
        .as_deref()
        .and_then(MailCategory::parse_loose)
        .unwrap_or(MailCategory::Primary);
    let category_source: String = r
        .get::<_, Option<String>>(22)?
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| "rule".to_owned());
    let unsubscribe_url: Option<String> = r.get(23)?;
    let unsubscribe_mailto: Option<String> = r.get(24)?;
    let unsubscribe_one_click = unsubscribe_url.is_some() && r.get::<_, i32>(25).unwrap_or(0) != 0;
    let is_vip = r.get::<_, i32>(26).unwrap_or(0) != 0;
    let is_pinned = r.get::<_, i32>(27).unwrap_or(0) != 0;
    Ok(MessageSummary {
        id: MessageId::new(r.get::<_, String>(0)?),
        account_id: AccountId::new(r.get::<_, String>(1)?),
        folder_path: FolderPath::new(r.get::<_, String>(2)?),
        uid: MessageUid(r.get::<_, u32>(3)?),
        message_id_header: r.get(4)?,
        thread_id: r.get(5)?,
        subject: r.get(6)?,
        from: EmailAddress {
            name: r.get(7)?,
            address: r.get(8)?,
        },
        to,
        date_ts: r.get(10)?,
        snippet: r.get(11)?,
        is_read: r.get::<_, i32>(12)? != 0,
        is_starred: r.get::<_, i32>(13)? != 0,
        is_draft: r.get::<_, i32>(14)? != 0,
        has_attachments: r.get::<_, i32>(15)? != 0,
        needs_reply: r.get::<_, i32>(16)? != 0,
        snooze_until_ts: r.get(17)?,
        follow_up_at_ts: r.get(18)?,
        otp_code: r.get(19)?,
        otp_service: r.get(20)?,
        category,
        category_source,
        unsubscribe_url,
        unsubscribe_mailto,
        unsubscribe_one_click,
        is_vip,
        is_pinned,
        is_muted: false,
        labels: Vec::new(),
    })
}

pub(super) fn body_cache_key(message_id_header: Option<&str>, fallback_id: &MessageId) -> String {
    message_id_header
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned)
        .unwrap_or_else(|| fallback_id.0.clone())
}

pub(super) fn parse_sync_state(s: &str) -> AccountSyncState {
    serde_json::from_value(serde_json::Value::String(s.to_owned()))
        .unwrap_or(AccountSyncState::Idle)
}

#[cfg(test)]
mod tests;
