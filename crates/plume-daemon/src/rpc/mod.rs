mod accounts;
mod ai_actions;
mod ai_ask_stream;
mod ai_autopilot;
mod ai_batch;
mod ai_batch_stream;
mod ai_benchmark;
mod ai_briefing;
mod ai_briefing_rag;
mod ai_complete_stream;
mod ai_glossary;
mod ai_observability;
mod ai_parse_search;
mod ai_polish_translate;
mod ai_resilience;
mod ai_stream;
mod ai_translate_batch;
mod ai_translate_stream;
mod ai_translation_memory;
mod attachments;
mod calendar;
mod compose;
mod demo_incoming;
mod insights;
mod messages;
mod messages_mutations;
mod oauth;
mod offline_queue;
mod ooo;
mod ooo_dispatch;
mod organization;
mod recurring;
mod retention;
mod rule_audit;
mod rules;
mod screener;
mod search_query;
mod storage_security;
mod subscriptions;
mod sync_account;
mod sync_folder;

#[cfg(test)]
mod tests;

pub use accounts::{build_backend, resolve_account_secret};
pub(crate) use offline_queue::emit_offline_queue_updated;
#[cfg(test)]
pub(crate) use search_query::{resolve_matching_account_ids, summary_matches_structured_query};
#[cfg(test)]
pub(crate) use subscriptions::execute_rfc8058_post;
pub use sync_account::{sync_account_once, sync_inbox_silent, sync_secondary_folders_silent};
pub use sync_folder::sync_folder_once;
#[cfg(test)]
pub(crate) use sync_folder::sync_folder_with_backend;

use crate::DaemonState;
use plume_core::{FolderInfo, FolderPath, SpecialUse};
use plume_protocol::{
    DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS, ERR_METHOD_NOT_FOUND, ERR_NOT_FOUND, RpcRequest,
    RpcResponse,
};
use plume_store::StoreError;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) const DEMO_SYNC_STEP_DELAY_MS: u64 = if cfg!(test) { 1 } else { 160 };
pub(super) const DEMO_AI_STREAM_CHUNK_DELAY_MS: u64 = if cfg!(test) { 2 } else { 25 };
pub(super) const DEMO_AI_POLISH_CHUNK_DELAY_MS: u64 = if cfg!(test) { 2 } else { 20 };

pub(super) fn parse_params<T: DeserializeOwned>(params: Value) -> Result<T, String> {
    let val = if params.is_null() { json!({}) } else { params };
    serde_json::from_value(val).map_err(|e| format!("invalid params: {e}"))
}

pub(super) fn serialize_rpc_value<T: serde::Serialize>(value: T) -> Result<Value, String> {
    serde_json::to_value(value).map_err(|e| format!("serialize response: {e}"))
}

pub(super) fn ok_serialized<T: serde::Serialize>(id: impl Into<String>, value: T) -> RpcResponse {
    let id = id.into();
    match serialize_rpc_value(value) {
        Ok(val) => RpcResponse::ok(id, val),
        Err(msg) => RpcResponse::err(id, ERR_INTERNAL, msg),
    }
}

pub(super) fn map_store_err(id: &str, err: StoreError) -> RpcResponse {
    match err {
        StoreError::NotFound(m) => RpcResponse::err(id, ERR_NOT_FOUND, m),
        StoreError::InvalidState(m) => RpcResponse::err(id, ERR_INVALID_PARAMS, m),
        other => RpcResponse::err(id, ERR_INTERNAL, other.to_string()),
    }
}

pub(super) fn is_trash_folder(folders: &[FolderInfo], folder_path: &FolderPath) -> bool {
    if folders
        .iter()
        .any(|f| f.path == *folder_path && f.special_use == SpecialUse::Trash)
    {
        return true;
    }
    let lower = folder_path.as_str().to_ascii_lowercase();
    lower.contains("trash")
        || lower.contains("deleted")
        || lower.contains("bin")
        || folder_path.as_str().contains("已删除")
        || folder_path.as_str().contains("废纸篓")
}

pub(super) fn is_drafts_folder(folders: &[FolderInfo], folder_path: &FolderPath) -> bool {
    if folders
        .iter()
        .any(|f| f.path == *folder_path && f.special_use == SpecialUse::Drafts)
    {
        return true;
    }
    let lower = folder_path.as_str().to_ascii_lowercase();
    lower.contains("draft") || folder_path.as_str().contains("草稿")
}

pub(crate) fn resolve_special_folder(folders: &[FolderInfo], target: SpecialUse) -> FolderPath {
    match target {
        SpecialUse::Archive => {
            if let Some(f) = folders
                .iter()
                .find(|f| f.special_use == SpecialUse::Archive)
            {
                return f.path.clone();
            }
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::All) {
                return f.path.clone();
            }
            if let Some(f) = folders.iter().find(|f| {
                let l = f.path.as_str().to_ascii_lowercase();
                l.contains("archive") || l.contains("all mail")
            }) {
                return f.path.clone();
            }
            FolderPath::new("Archive")
        }
        SpecialUse::Trash => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Trash) {
                return f.path.clone();
            }
            if let Some(f) = folders.iter().find(|f| {
                let l = f.path.as_str().to_ascii_lowercase();
                l.contains("trash") || l.contains("deleted") || l.contains("bin")
            }) {
                return f.path.clone();
            }
            FolderPath::new("Trash")
        }
        SpecialUse::Drafts => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Drafts) {
                return f.path.clone();
            }
            FolderPath::new("Drafts")
        }
        SpecialUse::Sent => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Sent) {
                return f.path.clone();
            }
            FolderPath::new("Sent")
        }
        SpecialUse::Inbox => {
            if let Some(f) = folders.iter().find(|f| f.special_use == SpecialUse::Inbox) {
                return f.path.clone();
            }
            FolderPath::new("INBOX")
        }
        _ => FolderPath::new("INBOX"),
    }
}

pub(super) fn resolve_move_target(folders: &[FolderInfo], requested: &FolderPath) -> FolderPath {
    let trimmed = requested.as_str().trim();
    if folders.iter().any(|f| f.path.as_str() == trimmed) {
        return FolderPath::new(trimmed);
    }
    if let Some(f) = folders
        .iter()
        .find(|f| f.path.as_str().eq_ignore_ascii_case(trimmed))
    {
        return f.path.clone();
    }
    let lower = trimmed.to_ascii_lowercase();
    if lower == "archive" {
        return resolve_special_folder(folders, SpecialUse::Archive);
    }
    if lower == "trash" {
        return resolve_special_folder(folders, SpecialUse::Trash);
    }
    if lower == "inbox" {
        return resolve_special_folder(folders, SpecialUse::Inbox);
    }
    FolderPath::new(trimmed)
}

pub async fn emit_counts(state: &Arc<DaemonState>) {
    if let Ok((total_unread, smart_counts)) = state.store.smart_folder_counts().await {
        let _ = state.events_tx.send(DaemonEvent::CountsUpdated {
            total_unread,
            smart_counts,
        });
    }
}

/// Validates that an identifier is a single path-safe directory segment
/// (rejecting empty strings, `.`, `..`, `/`, `\`, and control characters).
pub(crate) fn sanitize_cache_path_segment(raw: &str) -> Option<&str> {
    if raw.is_empty()
        || raw == "."
        || raw == ".."
        || raw.contains('/')
        || raw.contains('\\')
        || raw.chars().any(char::is_control)
    {
        return None;
    }
    let mut comps = std::path::Path::new(raw).components();
    match (comps.next(), comps.next()) {
        (Some(std::path::Component::Normal(_)), None) => Some(raw),
        _ => None,
    }
}

pub async fn dispatch_rpc(state: &Arc<DaemonState>, req: RpcRequest) -> RpcResponse {
    let id = req.id.clone();
    match req.method.as_str() {
        "ping" => RpcResponse::ok(
            id,
            json!({ "pong": true, "ts": time::OffsetDateTime::now_utc().unix_timestamp() }),
        ),
        "demo.simulate_incoming" => {
            demo_incoming::handle_demo_simulate_incoming(state, id, req.params).await
        }
        "shutdown" => {
            let _ = state.shutdown_tx.send(true);
            RpcResponse::ok(id, json!({ "shutting_down": true }))
        }
        "status" | "get_settings" | "update_settings" | "accounts.presets" | "accounts.list"
        | "accounts.get" | "accounts.upsert" | "accounts.delete" | "accounts.test"
        | "accounts.sync_now" => {
            accounts::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "accounts.list_ooo"
        | "accounts.get_ooo"
        | "accounts.set_ooo"
        | "accounts.preview_ooo"
        | "accounts.list_ooo_log"
        | "accounts.clear_ooo_log" => {
            ooo::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "oauth.start" | "oauth.status" | "oauth.cancel" => {
            oauth::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "folders.list"
        | "folders.sync"
        | "messages.list"
        | "messages.read"
        | "messages.thread"
        | "messages.search"
        | "messages.set_flags"
        | "messages.set_category"
        | "messages.move" => messages::dispatch(state, id, req.method.as_str(), req.params).await,
        "messages.delete"
        | "messages.batch_delete"
        | "messages.batch_move"
        | "messages.batch_set_flags"
        | "messages.empty_trash" => {
            messages_mutations::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "attachments.upload"
        | "attachments.delete"
        | "attachments.list"
        | "attachments.download" => {
            attachments::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "drafts.save" | "send.enqueue" | "send.cancel" | "outbox.list" | "outbox.retry"
        | "outbox.discard" | "outbox.get_request" | "snooze.set" | "snooze.cancel"
        | "followup.set" | "followup.dismiss" | "otp.list" => {
            compose::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "privacy.trust_sender"
        | "privacy.untrust_sender"
        | "privacy.list_trusted"
        | "sender_prefs.get"
        | "sender_prefs.list"
        | "sender_prefs.upsert"
        | "senders.set_vip"
        | "senders.profile"
        | "saved_searches.list"
        | "saved_searches.upsert"
        | "saved_searches.delete"
        | "templates.list"
        | "templates.upsert"
        | "templates.delete"
        | "templates.record_use"
        | "labels.list"
        | "labels.upsert"
        | "labels.delete"
        | "labels.merge"
        | "labels.reorder"
        | "messages.set_labels"
        | "messages.batch_set_labels"
        | "threads.set_muted"
        | "threads.list_muted"
        | "sender_prefs.delete" => {
            organization::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "subscriptions.list" => subscriptions::handle_subscriptions_list(state, id).await,
        "subscriptions.unsubscribe" => {
            subscriptions::handle_subscriptions_unsubscribe(state, &id, req.params).await
        }
        "subscriptions.archive_sender" => {
            subscriptions::handle_subscriptions_archive_sender(state, &id, req.params).await
        }
        "screener.list_pending"
        | "screener.list_decisions"
        | "screener.decide"
        | "screener.reset" => screener::dispatch(state, id, req.method.as_str(), req.params).await,
        "rules.list" => rules::handle_rules_list(state, id).await,
        "rules.upsert" => rules::handle_rules_upsert(state, &id, req.params).await,
        "rules.delete" => rules::handle_rules_delete(state, &id, req.params).await,
        "rules.preview" => rules::handle_rules_preview(state, &id, req.params).await,
        "rules.run" => rules::handle_rules_run(state, &id, req.params).await,
        "rules.audit_log" => rule_audit::handle_rules_audit_log(state, &id, req.params).await,
        "rules.hit_stats" => rule_audit::handle_rules_hit_stats(state, id).await,
        "rules.clear_audit_log" => {
            rule_audit::handle_rules_clear_audit_log(state, &id, req.params).await
        }
        "recurring.list"
        | "recurring.upsert"
        | "recurring.delete"
        | "recurring.set_paused"
        | "recurring.list_runs"
        | "recurring.preview"
        | "recurring.run_now" => {
            recurring::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "retention.list" | "retention.upsert" | "retention.delete" | "retention.preview"
        | "retention.run" => retention::dispatch(state, id, req.method.as_str(), req.params).await,
        "inbox.insights" => insights::handle_inbox_insights(state, &id, req.params).await,
        "ai.detect_clis" | "ai.list_models" | "ai.test" => {
            ai_actions::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "ai.resilience_status" | "ai.test_fallback" | "ai.reset_circuit" => {
            ai_resilience::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "ai.autopilot_status"
        | "ai.autopilot_dry_run"
        | "ai.autopilot_run_now"
        | "ai.autopilot_reset_log" => {
            ai_autopilot::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "ai.telemetry_summary" => {
            ai_observability::handle_ai_telemetry_summary(state, &id, req.params).await
        }
        "ai.telemetry_clear" => ai_observability::handle_ai_telemetry_clear(state, id).await,
        "ai.summarize" | "ai.translate" | "ai.extract_todos" | "ai.draft_reply" => {
            ai_actions::handle_ai_rpc(state, &id, &req.method, req.params).await
        }
        "ai.classify_message" => {
            ai_actions::handle_ai_classify_message(state, &id, req.params).await
        }
        "ai.digest_subscriptions" => {
            ai_actions::handle_ai_digest_subscriptions(state, &id, req.params).await
        }
        "ai.parse_rule" => rules::handle_ai_parse_rule(state, &id, req.params).await,
        "ai.parse_search" => ai_parse_search::handle_ai_parse_search(state, &id, req.params).await,
        "ai.daily_briefing" => ai_briefing::handle_ai_daily_briefing(state, &id, req.params).await,
        "ai.ask_inbox" => ai_briefing::handle_ai_ask_inbox(state, &id, req.params).await,
        "ai.ask_inbox_stream" => {
            ai_ask_stream::handle_ai_ask_inbox_stream(state, &id, req.params).await
        }
        "ai.batch_analyze" => ai_batch::handle_ai_batch_analyze(state, &id, req.params).await,
        "ai.batch_analyze_stream" => {
            ai_batch_stream::handle_ai_batch_analyze_stream(state, &id, req.params).await
        }
        "ai.benchmark_probe" => {
            ai_benchmark::handle_ai_benchmark_probe(state, &id, req.params).await
        }
        "ai.summarize_stream" => {
            ai_stream::handle_ai_summarize_stream(state, &id, req.params).await
        }
        "ai.draft_reply_stream" => {
            ai_stream::handle_ai_draft_reply_stream(state, &id, req.params).await
        }
        "ai.polish_text_stream" => {
            ai_polish_translate::handle_ai_polish_text_stream(state, &id, req.params).await
        }
        "ai.cancel_stream" => {
            ai_polish_translate::handle_ai_cancel_stream(state, &id, req.params).await
        }
        "ai.translate_text" => {
            ai_polish_translate::handle_ai_translate_text(state, &id, req.params).await
        }
        "ai.complete_text" => {
            ai_polish_translate::handle_ai_complete_text(state, &id, req.params).await
        }
        "ai.complete_text_stream" => {
            ai_complete_stream::handle_ai_complete_text_stream(state, &id, req.params).await
        }
        "ai.translate_stream" => {
            ai_translate_stream::handle_ai_translate_stream(state, &id, req.params).await
        }
        "ai.translate_batch_stream" => {
            ai_translate_batch::handle_ai_translate_batch_stream(state, &id, req.params).await
        }
        "ai.translation_memory_summary"
        | "ai.translation_memory_list"
        | "ai.translation_memory_delete"
        | "ai.translation_memory_purge" => {
            ai_translation_memory::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "ai.glossary_list"
        | "ai.glossary_upsert"
        | "ai.glossary_delete"
        | "ai.glossary_sync_replace"
        | "ai.glossary_match_preview" => {
            ai_glossary::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "translation.cache_get" | "translation.cache_set" => {
            ai_polish_translate::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "sync.health" => sync_account::handle_sync_health(state, id).await,
        "sync.activity_log" => sync_account::handle_sync_activity_log(state, &id, req.params).await,
        "sync.clear_activity_log" => {
            sync_account::handle_sync_clear_activity_log(state, &id, req.params).await
        }
        "offline_queue.list" | "offline_queue.retry_now" | "offline_queue.discard" => {
            offline_queue::dispatch(state, id, req.method.as_str(), req.params).await
        }
        "tempmail.create"
        | "tempmail.list"
        | "tempmail.delete"
        | "tempmail.messages"
        | "storage.stats"
        | "storage.prune_cache"
        | "storage.vacuum"
        | "storage.space_hogs"
        | "storage.evict_message_cache"
        | "storage.scan_duplicates"
        | "storage.cleanup_duplicates"
        | "search.index_health"
        | "search.maintain_index"
        | "security.list_policies"
        | "security.upsert_policy"
        | "security.delete_policy"
        | "security.privacy_stats"
        | "security.audit_inbox" => {
            storage_security::dispatch(state, id, req.method.as_str(), req.params).await
        }
        other => RpcResponse::err(id, ERR_METHOD_NOT_FOUND, format!("unknown method: {other}")),
    }
}
