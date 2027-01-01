use super::{emit_counts, map_store_err, parse_params};
use crate::DaemonState;
use plume_core::{CachePruneRequest, CachePruneResult};
use plume_protocol::{
    ERR_INTERNAL, ERR_INVALID_PARAMS, RpcResponse, SearchIndexHealthParams,
    SearchMaintainIndexParams, SecurityAuditInboxParams, SecurityDeletePolicyParams,
    SecurityListPoliciesParams, SecurityPrivacyStatsParams, SecurityUpsertPolicyParams,
    StorageCleanupDuplicatesParams, StorageEvictCacheParams, StorageScanDuplicatesParams,
    StorageSpaceHogsParams, TempAliasCreateParams, TempAliasIdParams,
};
use serde_json::{Value, json};
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "tempmail.create" => {
            let p: TempAliasCreateParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let settings = state.store.get_settings().await.unwrap_or_default();
            let domain = p
                .domain
                .filter(|d| !d.trim().is_empty())
                .unwrap_or(settings.temp_mail_domain);
            let prefix = p
                .prefix
                .filter(|s| !s.trim().is_empty())
                .unwrap_or_else(|| {
                    let short = &uuid::Uuid::new_v4().simple().to_string()[..6];
                    format!("plume-{short}")
                });
            let address = format!("{prefix}@{domain}");
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .create_temp_alias(address, domain, p.note, now + p.ttl_secs as i64, now)
                .await
            {
                Ok(alias) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, serde_json::to_value(alias).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "tempmail.list" => match state.store.list_temp_aliases().await {
            Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
            Err(e) => map_store_err(&id, e),
        },
        "tempmail.delete" => {
            let p: TempAliasIdParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_temp_alias(p.alias_id).await {
                Ok(()) => {
                    emit_counts(state).await;
                    RpcResponse::ok(id, json!({ "deleted": true }))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "tempmail.messages" => {
            let p: TempAliasIdParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.list_temp_messages(p.alias_id).await {
                Ok(list) => RpcResponse::ok(id, serde_json::to_value(list).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.stats" => {
            let db_path = state.db_path();
            let cache_dir = state.attachment_cache_dir();
            match state
                .store
                .compute_storage_breakdown(Some(db_path), Some(cache_dir))
                .await
            {
                Ok(stats) => {
                    RpcResponse::ok(id, serde_json::to_value(stats).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.prune_cache" => {
            let p: CachePruneRequest = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Err(msg) = p.validate() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            let (pruned_attachments, reclaimed_attachment_bytes) = if p.should_prune_attachments() {
                let cache_dir = state.attachment_cache_dir();
                let older_than_days = p.effective_older_than_days();
                match tokio::task::spawn_blocking(move || {
                    plume_store::ops::prune_attachment_cache(&cache_dir, older_than_days, now)
                })
                .await
                {
                    Ok(Ok(res)) => res,
                    Ok(Err(e)) => return map_store_err(&id, e),
                    Err(e) => {
                        return RpcResponse::err(
                            id,
                            ERR_INTERNAL,
                            format!("attachment cache prune task failed: {e}"),
                        );
                    }
                }
            } else {
                (0, 0)
            };

            let (cleared_ai_entries, reclaimed_ai_bytes) = if p.should_clear_ai_cache() {
                match state.store.clear_ai_cache().await {
                    Ok(res) => res,
                    Err(e) => return map_store_err(&id, e),
                }
            } else {
                (0, 0)
            };

            let result = CachePruneResult {
                pruned_attachments,
                reclaimed_attachment_bytes,
                cleared_ai_entries,
                reclaimed_ai_bytes,
                total_reclaimed_bytes: reclaimed_attachment_bytes
                    .saturating_add(reclaimed_ai_bytes),
            };
            RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
        }
        "storage.vacuum" => {
            let db_path = state.db_path();
            match state.store.vacuum_database(Some(db_path)).await {
                Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.space_hogs" => {
            let p: StorageSpaceHogsParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let limit = p.effective_limit();
            match state
                .store
                .compute_storage_space_hogs(p.account_id, limit)
                .await
            {
                Ok(report) => {
                    RpcResponse::ok(id, serde_json::to_value(report).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.evict_message_cache" => {
            let p: StorageEvictCacheParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if let Err(msg) = p.validate() {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
            }
            let cache_dir = state.attachment_cache_dir();
            match state
                .store
                .evict_message_cache(Some(cache_dir), p.message_ids)
                .await
            {
                Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.scan_duplicates" => {
            let p: StorageScanDuplicatesParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let limit = p.limit.unwrap_or(50).clamp(1, 200);
            match state
                .store
                .scan_duplicate_messages(p.account_id, limit)
                .await
            {
                Ok(report) => {
                    RpcResponse::ok(id, serde_json::to_value(report).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "storage.cleanup_duplicates" => {
            let p: StorageCleanupDuplicatesParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.cleanup_duplicate_messages(p.message_ids).await {
                Ok(res) => {
                    if res.removed_count > 0 {
                        emit_counts(state).await;
                    }
                    RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.list_policies" => {
            let p: SecurityListPoliciesParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.list_domain_policies(p.level).await {
                Ok(policies) => {
                    RpcResponse::ok(id, serde_json::to_value(policies).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.upsert_policy" => {
            let p: SecurityUpsertPolicyParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .upsert_domain_policy(p.domain, p.level, p.note, now)
                .await
            {
                Ok(policy) => {
                    RpcResponse::ok(id, serde_json::to_value(policy).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.delete_policy" => {
            let p: SecurityDeletePolicyParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match state.store.delete_domain_policy(p.domain).await {
                Ok(deleted) => RpcResponse::ok(id, json!({ "deleted": deleted })),
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.privacy_stats" => {
            let p: SecurityPrivacyStatsParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let limit = p.top_limit.unwrap_or(8);
            match state.store.get_privacy_shield_stats(limit).await {
                Ok(stats) => {
                    RpcResponse::ok(id, serde_json::to_value(stats).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "security.audit_inbox" => {
            let p: SecurityAuditInboxParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .audit_inbox_security(p.account_id, p.limit, p.max_findings, now)
                .await
            {
                Ok(report) => {
                    RpcResponse::ok(id, serde_json::to_value(report).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "search.index_health" => {
            let p: SearchIndexHealthParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state
                .store
                .get_search_index_health(p.should_run_integrity_check(), now)
                .await
            {
                Ok(report) => {
                    RpcResponse::ok(id, serde_json::to_value(report).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "search.maintain_index" => {
            let p: SearchMaintainIndexParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            match state.store.maintain_search_index(p.action, now).await {
                Ok(result) => {
                    RpcResponse::ok(id, serde_json::to_value(result).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}
