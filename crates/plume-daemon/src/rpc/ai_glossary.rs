#![forbid(unsafe_code)]

use super::{map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_protocol::{
    ERR_INVALID_PARAMS, RpcResponse, TranslationGlossaryDeleteParams,
    TranslationGlossaryDeleteResult, TranslationGlossaryListParams, TranslationGlossaryListResult,
    TranslationGlossaryMatchPreviewParams, TranslationGlossaryMatchPreviewResult,
    TranslationGlossaryParam, TranslationGlossaryRecord, TranslationGlossarySyncParams,
    TranslationGlossarySyncResult, TranslationGlossaryUpsertItem, TranslationGlossaryUpsertParams,
    TranslationGlossaryUpsertResult,
};
use plume_store::ops::{
    match_glossary_entries_against_text, normalize_glossary_domain, normalize_glossary_term,
};
use plume_store::{StoredTranslationGlossaryEntry, UpsertTranslationGlossaryInput};
use serde_json::Value;
use std::collections::HashSet;
use std::sync::Arc;

const DEFAULT_MATCH_PREVIEW_LIMIT: usize = 40;
const MAX_STORED_AUTO_INJECT_ITEMS: usize = 40;
const MAX_MERGED_GLOSSARY_ITEMS: usize = 60;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "ai.glossary_list" => handle_list(state, &id, params).await,
        "ai.glossary_upsert" => handle_upsert(state, &id, params).await,
        "ai.glossary_delete" => handle_delete(state, &id, params).await,
        "ai.glossary_sync_replace" => handle_sync_replace(state, &id, params).await,
        "ai.glossary_match_preview" => handle_match_preview(state, &id, params).await,
        _ => unreachable!("unexpected rpc method routed to ai_glossary: {method}"),
    }
}

async fn handle_list(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationGlossaryListParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    let all_stored = match state.store.list_translation_glossary(None, None, false).await {
        Ok(rows) => rows,
        Err(err) => return map_store_err(id, err),
    };

    if all_stored.is_empty() && state.config.demo_mode {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let seeded = demo_seeded_stored_entries(now_ts);
        let filtered = filter_entries_in_memory(
            seeded,
            p.query.as_deref(),
            p.domain.as_deref(),
            p.enabled_only,
        );
        let enabled_count = filtered.iter().filter(|e| e.is_enabled).count() as u64;
        return ok_serialized(
            id,
            TranslationGlossaryListResult {
                entries: filtered.into_iter().map(map_stored_record).collect(),
                enabled_count,
                is_demo_seeded: true,
            },
        );
    }

    let entries = if p.query.is_none() && p.domain.is_none() && !p.enabled_only {
        all_stored
    } else {
        match state
            .store
            .list_translation_glossary(p.query, p.domain, p.enabled_only)
            .await
        {
            Ok(rows) => rows,
            Err(err) => return map_store_err(id, err),
        }
    };

    let enabled_count = entries.iter().filter(|e| e.is_enabled).count() as u64;
    ok_serialized(
        id,
        TranslationGlossaryListResult {
            entries: entries.into_iter().map(map_stored_record).collect(),
            enabled_count,
            is_demo_seeded: false,
        },
    )
}

async fn handle_upsert(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationGlossaryUpsertParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let inputs: Vec<UpsertTranslationGlossaryInput> =
        p.entries.into_iter().map(map_upsert_input).collect();

    match state
        .store
        .upsert_translation_glossary_batch(inputs, now_ts)
        .await
    {
        Ok((upserted_count, entries)) => {
            let total_count = entries.len() as u64;
            ok_serialized(
                id,
                TranslationGlossaryUpsertResult {
                    upserted_count,
                    total_count,
                    entries: entries.into_iter().map(map_stored_record).collect(),
                },
            )
        }
        Err(err) => map_store_err(id, err),
    }
}

async fn handle_delete(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationGlossaryDeleteParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    match state.store.delete_translation_glossary(p.ids).await {
        Ok(deleted_count) => ok_serialized(id, TranslationGlossaryDeleteResult { deleted_count }),
        Err(err) => map_store_err(id, err),
    }
}

async fn handle_sync_replace(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationGlossarySyncParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let inputs: Vec<UpsertTranslationGlossaryInput> =
        p.entries.into_iter().map(map_upsert_input).collect();

    match state
        .store
        .replace_translation_glossary(inputs, now_ts)
        .await
    {
        Ok(entries) => {
            let synced_count = entries.len() as u64;
            let enabled_count = entries.iter().filter(|e| e.is_enabled).count() as u64;
            ok_serialized(
                id,
                TranslationGlossarySyncResult {
                    synced_count,
                    enabled_count,
                    entries: entries.into_iter().map(map_stored_record).collect(),
                },
            )
        }
        Err(err) => map_store_err(id, err),
    }
}

async fn handle_match_preview(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: TranslationGlossaryMatchPreviewParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let max_items = p
        .max_items
        .unwrap_or(DEFAULT_MATCH_PREVIEW_LIMIT)
        .clamp(1, 100);

    let all_stored = match state.store.list_translation_glossary(None, None, false).await {
        Ok(rows) => rows,
        Err(err) => return map_store_err(id, err),
    };

    let (enabled_entries, is_demo_seeded) = if all_stored.is_empty() && state.config.demo_mode {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let seeded: Vec<StoredTranslationGlossaryEntry> = demo_seeded_stored_entries(now_ts)
            .into_iter()
            .filter(|e| e.is_enabled)
            .collect();
        (seeded, true)
    } else {
        let enabled: Vec<StoredTranslationGlossaryEntry> =
            all_stored.into_iter().filter(|e| e.is_enabled).collect();
        (enabled, false)
    };

    let total_enabled_in_store = enabled_entries.len() as u64;
    let matched = match_glossary_entries_against_text(&enabled_entries, &p.text, max_items);
    let effective_injection_count = if p.text.trim().is_empty() {
        0
    } else if !matched.is_empty() {
        matched.len() as u64
    } else {
        enabled_entries
            .len()
            .min(max_items.min(MAX_STORED_AUTO_INJECT_ITEMS)) as u64
    };

    ok_serialized(
        id,
        TranslationGlossaryMatchPreviewResult {
            matched_entries: matched.into_iter().map(map_stored_record).collect(),
            total_enabled_in_store,
            effective_injection_count,
            is_demo_seeded,
        },
    )
}

/// Automatically loads matching enabled SQLite glossary entries (falling back to top active
/// stored entries up to 40 when none match literally) and merges them with caller-supplied
/// `request_items`. Caller-supplied entries take precedence on normalized source term collisions.
pub(super) async fn merge_stored_glossary_for_text(
    state: &Arc<DaemonState>,
    text: &str,
    request_items: Vec<TranslationGlossaryParam>,
) -> Vec<plume_ai::TranslationGlossaryItem> {
    let mut merged: Vec<plume_ai::TranslationGlossaryItem> = Vec::new();
    let mut seen_norms: HashSet<String> = HashSet::new();

    for item in request_items {
        let trimmed_source = item.source.trim();
        if trimmed_source.is_empty() {
            continue;
        }
        let norm = normalize_glossary_term(trimmed_source);
        if norm.is_empty() || !seen_norms.insert(norm) {
            continue;
        }
        let trimmed_target = item
            .target
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(ToOwned::to_owned);
        let preserve_original = item.preserve_original || trimmed_target.is_none();
        let trimmed_note = item
            .note
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(ToOwned::to_owned);

        merged.push(plume_ai::TranslationGlossaryItem {
            source: trimmed_source.to_owned(),
            target: if preserve_original {
                None
            } else {
                trimmed_target
            },
            preserve_original,
            note: trimmed_note,
        });
        if merged.len() >= MAX_MERGED_GLOSSARY_ITEMS {
            return merged;
        }
    }

    let all_stored = state
        .store
        .list_translation_glossary(None, None, false)
        .await
        .unwrap_or_default();

    let enabled_pool: Vec<StoredTranslationGlossaryEntry> =
        if all_stored.is_empty() && state.config.demo_mode {
            let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
            demo_seeded_stored_entries(now_ts)
                .into_iter()
                .filter(|e| e.is_enabled)
                .collect()
        } else {
            all_stored.into_iter().filter(|e| e.is_enabled).collect()
        };

    if enabled_pool.is_empty() {
        return merged;
    }

    let matched =
        match_glossary_entries_against_text(&enabled_pool, text, MAX_STORED_AUTO_INJECT_ITEMS);
    let stored_candidates: Vec<StoredTranslationGlossaryEntry> = if !matched.is_empty() {
        matched
    } else {
        enabled_pool
            .into_iter()
            .take(MAX_STORED_AUTO_INJECT_ITEMS)
            .collect()
    };

    for stored in stored_candidates {
        if merged.len() >= MAX_MERGED_GLOSSARY_ITEMS {
            break;
        }
        let norm = normalize_glossary_term(&stored.source_term);
        if norm.is_empty() || !seen_norms.insert(norm) {
            continue;
        }
        let target_opt = if stored.preserve_original || stored.target_term.trim().is_empty() {
            None
        } else {
            Some(stored.target_term)
        };
        let preserve_original = stored.preserve_original || target_opt.is_none();
        let note_opt = if stored.note.trim().is_empty() {
            None
        } else {
            Some(stored.note)
        };

        merged.push(plume_ai::TranslationGlossaryItem {
            source: stored.source_term,
            target: target_opt,
            preserve_original,
            note: note_opt,
        });
    }

    merged
}

fn map_stored_record(entry: StoredTranslationGlossaryEntry) -> TranslationGlossaryRecord {
    TranslationGlossaryRecord {
        id: entry.id,
        source_term: entry.source_term,
        target_term: entry.target_term,
        preserve_original: entry.preserve_original,
        note: entry.note,
        domain: entry.domain,
        is_enabled: entry.is_enabled,
        created_at_ts: entry.created_at_ts,
        updated_at_ts: entry.updated_at_ts,
    }
}

fn map_upsert_input(item: TranslationGlossaryUpsertItem) -> UpsertTranslationGlossaryInput {
    UpsertTranslationGlossaryInput {
        id: item.id,
        source_term: item.source_term,
        target_term: item.target_term,
        preserve_original: item.preserve_original,
        note: item.note,
        domain: item.domain,
        is_enabled: item.is_enabled,
    }
}

fn filter_entries_in_memory(
    entries: Vec<StoredTranslationGlossaryEntry>,
    query: Option<&str>,
    domain: Option<&str>,
    enabled_only: bool,
) -> Vec<StoredTranslationGlossaryEntry> {
    let domain_filter = domain
        .map(str::trim)
        .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("all"))
        .map(normalize_glossary_domain);
    let query_lower = query
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_lowercase);

    entries
        .into_iter()
        .filter(|e| {
            if enabled_only && !e.is_enabled {
                return false;
            }
            if let Some(ref d) = domain_filter
                && e.domain != *d
            {
                return false;
            }
            if let Some(ref q) = query_lower {
                let hay = format!("{} {} {}", e.source_term, e.target_term, e.note).to_lowercase();
                if !hay.contains(q) {
                    return false;
                }
            }
            true
        })
        .collect()
}

fn demo_seeded_stored_entries(now_ts: i64) -> Vec<StoredTranslationGlossaryEntry> {
    vec![
        StoredTranslationGlossaryEntry {
            id: "demo-glossary-plume-mail".to_owned(),
            source_term: "Plume Mail".to_owned(),
            source_norm: "plume mail".to_owned(),
            target_term: String::new(),
            preserve_original: true,
            note: "Product brand name / 产品品牌名保留原文".to_owned(),
            domain: "engineering".to_owned(),
            is_enabled: true,
            created_at_ts: now_ts - 86_400 * 7,
            updated_at_ts: now_ts - 3_600,
        },
        StoredTranslationGlossaryEntry {
            id: "demo-glossary-responses-api".to_owned(),
            source_term: "Responses API".to_owned(),
            source_norm: "responses api".to_owned(),
            target_term: String::new(),
            preserve_original: true,
            note: "OpenAI streaming protocol / OpenAI 流式协议接口".to_owned(),
            domain: "engineering".to_owned(),
            is_enabled: true,
            created_at_ts: now_ts - 86_400 * 6,
            updated_at_ts: now_ts - 7_200,
        },
        StoredTranslationGlossaryEntry {
            id: "demo-glossary-nda".to_owned(),
            source_term: "NDA".to_owned(),
            source_norm: "nda".to_owned(),
            target_term: "保密协议 (NDA)".to_owned(),
            preserve_original: false,
            note: "Legal confidentiality contract / 商务保密条款".to_owned(),
            domain: "legal".to_owned(),
            is_enabled: true,
            created_at_ts: now_ts - 86_400 * 5,
            updated_at_ts: now_ts - 14_400,
        },
        StoredTranslationGlossaryEntry {
            id: "demo-glossary-sla".to_owned(),
            source_term: "SLA".to_owned(),
            source_norm: "sla".to_owned(),
            target_term: "服务级别协议 (SLA)".to_owned(),
            preserve_original: false,
            note: "Customer uptime commitment / 服务等级承诺".to_owned(),
            domain: "business".to_owned(),
            is_enabled: true,
            created_at_ts: now_ts - 86_400 * 4,
            updated_at_ts: now_ts - 21_600,
        },
        StoredTranslationGlossaryEntry {
            id: "demo-glossary-invoice".to_owned(),
            source_term: "Invoice".to_owned(),
            source_norm: "invoice".to_owned(),
            target_term: "账单发票".to_owned(),
            preserve_original: false,
            note: "Billing & finance reconciliation / 财务结算单据".to_owned(),
            domain: "business".to_owned(),
            is_enabled: true,
            created_at_ts: now_ts - 86_400 * 3,
            updated_at_ts: now_ts - 28_800,
        },
    ]
}
