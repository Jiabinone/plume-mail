#![forbid(unsafe_code)]

use super::{map_store_err, ok_serialized, parse_params};
use crate::DaemonState;
use plume_core::{AccountId, OutOfOfficeConfig, OutOfOfficeReplyLogEntry};
use plume_protocol::{ERR_INVALID_PARAMS, RpcResponse};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::sync::Arc;

const DEFAULT_PREVIEW_LIMIT: usize = 20;
const DEFAULT_LOG_LIMIT: usize = 50;

#[derive(Debug, Deserialize)]
struct AccountIdParams {
    account_id: String,
}

#[derive(Debug, Deserialize)]
#[serde(untagged)]
enum SetOutOfOfficeParams {
    Wrapped { config: OutOfOfficeConfig },
    Flat(OutOfOfficeConfig),
}

impl SetOutOfOfficeParams {
    fn into_config(self) -> OutOfOfficeConfig {
        match self {
            Self::Wrapped { config } | Self::Flat(config) => config,
        }
    }
}

#[derive(Debug, Deserialize)]
struct PreviewOutOfOfficeParams {
    account_id: String,
    #[serde(default)]
    config: Option<OutOfOfficeConfig>,
    #[serde(default)]
    limit: Option<usize>,
}

#[derive(Debug, Deserialize)]
struct ListOutOfOfficeLogParams {
    account_id: String,
    #[serde(default)]
    limit: Option<usize>,
}

#[derive(Debug, Deserialize)]
struct ClearOutOfOfficeLogParams {
    account_id: String,
    #[serde(default)]
    sender_addr: Option<String>,
}

#[derive(Debug, Serialize)]
struct ListOutOfOfficeResult {
    configs: Vec<OutOfOfficeConfig>,
}

#[derive(Debug, Serialize)]
struct ListOutOfOfficeLogResult {
    entries: Vec<OutOfOfficeReplyLogEntry>,
}

#[derive(Debug, Serialize)]
struct ClearOutOfOfficeLogResult {
    removed: usize,
}

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "accounts.list_ooo" => handle_list(state, id).await,
        "accounts.get_ooo" => handle_get(state, &id, params).await,
        "accounts.set_ooo" => handle_set(state, &id, params).await,
        "accounts.preview_ooo" => handle_preview(state, &id, params).await,
        "accounts.list_ooo_log" => handle_list_log(state, &id, params).await,
        "accounts.clear_ooo_log" => handle_clear_log(state, &id, params).await,
        _ => RpcResponse::err(id, ERR_INVALID_PARAMS, format!("unknown method: {method}")),
    }
}

async fn handle_list(state: &Arc<DaemonState>, id: String) -> RpcResponse {
    match state.store.list_ooo_configs().await {
        Ok(configs) => ok_serialized(id, ListOutOfOfficeResult { configs }),
        Err(e) => map_store_err(&id, e),
    }
}

async fn handle_get(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: AccountIdParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.account_id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "account_id must not be empty");
    }
    match state
        .store
        .get_ooo_config(AccountId::new(trimmed.to_owned()))
        .await
    {
        Ok(cfg) => ok_serialized(id, cfg),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_set(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: SetOutOfOfficeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let mut cfg = p.into_config();
    if let Err(msg) = cfg.validate_and_normalize() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
    }
    match state.store.set_ooo_config(cfg).await {
        Ok(saved) => ok_serialized(id, saved),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_preview(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: PreviewOutOfOfficeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.account_id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "account_id must not be empty");
    }

    let mut config_override = p.config;
    if let Some(ref mut cfg) = config_override {
        if cfg.account_id.trim().is_empty() {
            cfg.account_id = trimmed.to_owned();
        }
        if let Err(msg) = cfg.validate_and_normalize() {
            return RpcResponse::err(id, ERR_INVALID_PARAMS, msg);
        }
    }

    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let limit = p.limit.unwrap_or(DEFAULT_PREVIEW_LIMIT);

    match state
        .store
        .preview_ooo_for_account(
            AccountId::new(trimmed.to_owned()),
            config_override,
            now_ts,
            limit,
        )
        .await
    {
        Ok(report) => ok_serialized(id, report),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_list_log(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ListOutOfOfficeLogParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.account_id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "account_id must not be empty");
    }
    let limit = p.limit.unwrap_or(DEFAULT_LOG_LIMIT);
    match state
        .store
        .list_ooo_reply_log(AccountId::new(trimmed.to_owned()), limit)
        .await
    {
        Ok(entries) => ok_serialized(id, ListOutOfOfficeLogResult { entries }),
        Err(e) => map_store_err(id, e),
    }
}

async fn handle_clear_log(state: &Arc<DaemonState>, id: &str, params: Value) -> RpcResponse {
    let p: ClearOutOfOfficeLogParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };
    let trimmed = p.account_id.trim();
    if trimmed.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "account_id must not be empty");
    }
    let sender = p
        .sender_addr
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(ToOwned::to_owned);
    match state
        .store
        .clear_ooo_reply_log(AccountId::new(trimmed.to_owned()), sender)
        .await
    {
        Ok(removed) => ok_serialized(id, ClearOutOfOfficeLogResult { removed }),
        Err(e) => map_store_err(id, e),
    }
}

#[cfg(test)]
mod tests {
    use crate::rpc::dispatch_rpc;
    use crate::{DaemonConfig, DaemonState, ServeMode, demo};
    use plume_core::{OutOfOfficeConfig, OutOfOfficePreviewReport, Vault};
    use plume_protocol::{ERR_INVALID_PARAMS, RpcRequest};
    use plume_store::Store;
    use serde_json::json;
    use std::collections::{HashMap, HashSet};
    use std::path::PathBuf;
    use std::sync::Arc;
    use std::time::Instant;
    use tokio::sync::{Mutex, broadcast, watch};

    async fn build_demo_state() -> (Arc<DaemonState>, PathBuf) {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ooo-test-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open_in_memory().unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(64);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);
        let state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: dir.clone(),
                mode: ServeMode::Socket,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: true,
            },
            store,
            vault,
            uploads_dir,
            events_tx,
            shutdown_tx,
            sync_config_tx,
            active_account_syncs: Mutex::new(HashSet::new()),
            started_at: Instant::now(),
            api_token: None,
            webhook_secret: None,
            oauth_sessions: Mutex::new(HashMap::new()),
            active_ai_streams: Mutex::new(HashMap::new()),
            label_sync_locks: std::sync::Mutex::new(HashMap::new()),
            offline_queue_lock: Mutex::new(()),
            sync_health: std::sync::Mutex::new(HashMap::new()),
        });
        (state, dir)
    }

    #[tokio::test]
    async fn ooo_rpc_set_get_list_and_preview_work_in_demo_mode() {
        let (state, dir) = build_demo_state().await;
        let accounts = state.store.list_account_infos().await.unwrap();
        let first_account_id = accounts[0].id.as_str().to_owned();

        // 1. Default config for unconfigured account
        let get_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.get_ooo",
                json!({ "account_id": first_account_id }),
            ),
        )
        .await;
        assert!(get_resp.error.is_none());
        let default_cfg: OutOfOfficeConfig =
            serde_json::from_value(get_resp.result.unwrap()).unwrap();
        assert!(!default_cfg.enabled);
        assert_eq!(default_cfg.reply_once_per_sender_days, 7);

        // 2. Save active config
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let set_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.set_ooo",
                json!({
                    "config": {
                        "account_id": first_account_id,
                        "enabled": true,
                        "start_ts": now - 3600,
                        "end_ts": now + 86_400 * 5,
                        "subject_prefix": "Out of Office:",
                        "body_template": "I am on annual leave and will reply upon return.",
                        "only_known_senders": false,
                        "reply_once_per_sender_days": 45,
                        "excluded_domains": ["NoReply.Example.com"],
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(set_resp.error.is_none());
        let saved: OutOfOfficeConfig = serde_json::from_value(set_resp.result.unwrap()).unwrap();
        assert!(saved.enabled);
        assert_eq!(saved.reply_once_per_sender_days, 30);
        assert_eq!(
            saved.excluded_domains,
            vec!["noreply.example.com".to_owned()]
        );

        // 3. List includes saved config
        let list_resp = dispatch_rpc(&state, RpcRequest::new("accounts.list_ooo", json!({}))).await;
        assert!(list_resp.error.is_none());
        let configs: Vec<OutOfOfficeConfig> =
            serde_json::from_value(list_resp.result.unwrap()["configs"].clone()).unwrap();
        assert_eq!(configs.len(), 1);
        assert_eq!(configs[0].account_id, first_account_id);

        // 4. Preview runs read-only against demo inbox messages
        let preview_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.preview_ooo",
                json!({
                    "account_id": first_account_id,
                    "limit": 20
                }),
            ),
        )
        .await;
        assert!(preview_resp.error.is_none());
        let report: OutOfOfficePreviewReport =
            serde_json::from_value(preview_resp.result.unwrap()).unwrap();
        assert_eq!(report.account_id, first_account_id);
        assert_eq!(
            report.eligible_count + report.skipped_count,
            report.items.len()
        );
        assert!(!report.items.is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ooo_rpc_rejects_invalid_schedule_range() {
        let (state, dir) = build_demo_state().await;
        let resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.set_ooo",
                json!({
                    "config": {
                        "account_id": "demo-work",
                        "enabled": true,
                        "start_ts": 2_000_000_000,
                        "end_ts": 1_900_000_000,
                        "subject_prefix": "OOO:",
                        "body_template": "Away",
                        "only_known_senders": false,
                        "reply_once_per_sender_days": 7,
                        "excluded_domains": [],
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        let err = resp.error.expect("expected invalid params error");
        assert_eq!(err.code, ERR_INVALID_PARAMS);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ooo_log_rpcs_list_seeded_demo_entries_and_clear_single_or_all() {
        let (state, dir) = build_demo_state().await;

        let list_resp = dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.list_ooo_log",
                json!({ "account_id": "gmail", "limit": 20 }),
            ),
        )
        .await;
        assert!(list_resp.error.is_none());
        let entries: Vec<plume_core::OutOfOfficeReplyLogEntry> =
            serde_json::from_value(list_resp.result.unwrap()["entries"].clone()).unwrap();
        assert_eq!(entries.len(), 1);
        assert_eq!(entries[0].sender_addr, "david@partner.dev");

        // Add another entry and test single-sender reset then clear-all
        state
            .store
            .record_ooo_reply(
                plume_core::AccountId::new("gmail"),
                "second@partner.dev".to_owned(),
                time::OffsetDateTime::now_utc().unix_timestamp(),
            )
            .await
            .unwrap();

        let clear_one = dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.clear_ooo_log",
                json!({ "account_id": "gmail", "sender_addr": "david@partner.dev" }),
            ),
        )
        .await;
        assert!(clear_one.error.is_none());
        assert_eq!(clear_one.result.unwrap()["removed"], 1);

        let clear_all = dispatch_rpc(
            &state,
            RpcRequest::new("accounts.clear_ooo_log", json!({ "account_id": "gmail" })),
        )
        .await;
        assert!(clear_all.error.is_none());
        assert_eq!(clear_all.result.unwrap()["removed"], 1);

        let empty_resp = dispatch_rpc(
            &state,
            RpcRequest::new("accounts.list_ooo_log", json!({ "account_id": "gmail" })),
        )
        .await;
        let remaining: Vec<plume_core::OutOfOfficeReplyLogEntry> =
            serde_json::from_value(empty_resp.result.unwrap()["entries"].clone()).unwrap();
        assert!(remaining.is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }
}
