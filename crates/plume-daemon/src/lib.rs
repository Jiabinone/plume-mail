pub mod attachments;
pub mod demo;
pub mod rpc;
pub mod scheduler;
pub mod server;
pub mod sync_worker;

use plume_core::{AccountId, MessageId, SecretValue, SyncHealthState, Vault};
use plume_protocol::{DaemonEvent, OAuthSessionStatus};
use plume_store::Store;
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::Instant;
use tokio::sync::{Mutex, broadcast, watch};

static NEXT_AI_STREAM_RUN_ID: AtomicU64 = AtomicU64::new(1);

pub fn next_ai_stream_run_id() -> u64 {
    NEXT_AI_STREAM_RUN_ID.fetch_add(1, Ordering::Relaxed)
}

pub struct OAuthSessionEntry {
    pub status: OAuthSessionStatus,
    pub abort_handle: Option<tokio::task::AbortHandle>,
}

pub struct ActiveAiStream {
    pub run_id: u64,
    pub message_id: MessageId,
    pub kind: String,
    pub canceled: Arc<AtomicBool>,
    pub abort_handle: tokio::task::AbortHandle,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServeMode {
    Socket,
    Http,
    Both,
}

#[derive(Debug, Clone)]
pub struct DaemonConfig {
    pub home_dir: PathBuf,
    pub mode: ServeMode,
    pub socket_path: Option<PathBuf>,
    pub http_listen: Option<String>,
    pub api_token: Option<SecretValue>,
    pub webhook_secret: Option<SecretValue>,
    pub demo_mode: bool,
}

#[derive(Debug, Clone)]
pub struct AccountSyncHealthTelemetry {
    pub state: SyncHealthState,
    pub idle_active: bool,
    pub last_sync_ts: Option<i64>,
    pub consecutive_errors: u32,
    pub backoff_secs: Option<u64>,
    pub next_retry_ts: Option<i64>,
    pub last_error: Option<String>,
}

impl Default for AccountSyncHealthTelemetry {
    fn default() -> Self {
        Self {
            state: SyncHealthState::Healthy,
            idle_active: false,
            last_sync_ts: None,
            consecutive_errors: 0,
            backoff_secs: None,
            next_retry_ts: None,
            last_error: None,
        }
    }
}

pub struct DaemonState {
    pub config: DaemonConfig,
    pub store: Store,
    pub vault: Vault,
    pub uploads_dir: PathBuf,
    pub events_tx: broadcast::Sender<DaemonEvent>,
    pub shutdown_tx: watch::Sender<bool>,
    pub sync_config_tx: watch::Sender<u64>,
    pub active_account_syncs: Mutex<HashSet<AccountId>>,
    pub started_at: Instant,
    pub api_token: Option<SecretValue>,
    pub webhook_secret: Option<SecretValue>,
    pub oauth_sessions: Mutex<HashMap<String, OAuthSessionEntry>>,
    pub active_ai_streams: Mutex<HashMap<String, ActiveAiStream>>,
    pub label_sync_locks: std::sync::Mutex<HashMap<AccountId, Arc<Mutex<()>>>>,
    pub offline_queue_lock: Mutex<()>,
    pub sync_health: std::sync::Mutex<HashMap<AccountId, AccountSyncHealthTelemetry>>,
}

impl DaemonState {
    pub fn db_path(&self) -> PathBuf {
        if self.config.demo_mode {
            self.config.home_dir.join("plume-demo.db")
        } else {
            self.config.home_dir.join("plume.db")
        }
    }

    pub fn attachment_cache_dir(&self) -> PathBuf {
        self.config.home_dir.join("attachment-cache")
    }

    pub fn record_sync_started(&self, account_id: &AccountId) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Syncing;
        entry.idle_active = false;
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
    }

    pub fn record_sync_idle(&self, account_id: &AccountId) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Idle;
        entry.idle_active = true;
        entry.consecutive_errors = 0;
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.last_error = None;
    }

    pub fn record_sync_success(&self, account_id: &AccountId, now_ts: i64) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Healthy;
        entry.idle_active = false;
        entry.last_sync_ts = Some(now_ts);
        entry.consecutive_errors = 0;
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.last_error = None;
    }

    pub fn record_sync_backoff(
        &self,
        account_id: &AccountId,
        error: String,
        backoff_secs: u64,
        now_ts: i64,
    ) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Backoff;
        entry.idle_active = false;
        entry.consecutive_errors = entry.consecutive_errors.saturating_add(1);
        entry.backoff_secs = Some(backoff_secs);
        entry.next_retry_ts = Some(now_ts.saturating_add(backoff_secs as i64));
        entry.last_error = Some(error);
    }

    pub fn record_sync_error(&self, account_id: &AccountId, error: String) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Error;
        entry.idle_active = false;
        entry.consecutive_errors = entry.consecutive_errors.saturating_add(1);
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.last_error = Some(error);
    }

    pub fn remove_sync_health(&self, account_id: &AccountId) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        map.remove(account_id);
    }

    pub fn sync_health_snapshot(&self) -> HashMap<AccountId, AccountSyncHealthTelemetry> {
        self.sync_health
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    pub fn account_label_sync_lock(&self, account_id: &AccountId) -> Arc<Mutex<()>> {
        let mut map = self
            .label_sync_locks
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        Arc::clone(
            map.entry(account_id.clone())
                .or_insert_with(|| Arc::new(Mutex::new(()))),
        )
    }
}

pub fn default_plume_home() -> PathBuf {
    if let Ok(custom) = std::env::var("PLUME_HOME")
        && !custom.trim().is_empty()
    {
        return PathBuf::from(custom);
    }
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home).join(".plume");
    }
    PathBuf::from(".plume")
}

pub async fn run_daemon(
    config: DaemonConfig,
) -> Result<(), Box<dyn std::error::Error + Send + Sync>> {
    std::fs::create_dir_all(&config.home_dir)?;
    let uploads_dir = config.home_dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir)?;
    let attachment_cache_dir = config.home_dir.join("attachment-cache");
    std::fs::create_dir_all(&attachment_cache_dir)?;

    let db_path = if config.demo_mode {
        config.home_dir.join("plume-demo.db")
    } else {
        config.home_dir.join("plume.db")
    };
    let store = Store::open_without_backfill(&db_path)?;
    let vault = Vault::open_in_dir(&config.home_dir)?;

    if config.demo_mode {
        demo::seed_demo_data(&store).await?;
        demo::seed_demo_attachment_cache(&attachment_cache_dir);
    } else {
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        match store.requeue_stale_retrying_mutations(None, now).await {
            Ok(recovered) if recovered > 0 => {
                tracing::info!(
                    recovered,
                    "recovered stale retrying offline mutations on daemon startup"
                );
            }
            Ok(_) => {}
            Err(err) => {
                tracing::warn!(
                    error = %err,
                    "failed to recover stale retrying offline mutations on daemon startup"
                );
            }
        }
    }

    let (events_tx, _) = broadcast::channel(512);
    let (shutdown_tx, _) = watch::channel(false);
    let (sync_config_tx, _) = watch::channel(0u64);

    let state = Arc::new(DaemonState {
        api_token: config.api_token.clone(),
        webhook_secret: config.webhook_secret.clone(),
        config: config.clone(),
        store,
        vault,
        uploads_dir,
        events_tx,
        shutdown_tx: shutdown_tx.clone(),
        sync_config_tx,
        active_account_syncs: Mutex::new(HashSet::new()),
        started_at: Instant::now(),
        oauth_sessions: Mutex::new(HashMap::new()),
        active_ai_streams: Mutex::new(HashMap::new()),
        label_sync_locks: std::sync::Mutex::new(HashMap::new()),
        offline_queue_lock: Mutex::new(()),
        sync_health: std::sync::Mutex::new(HashMap::new()),
    });

    scheduler::spawn_scheduler(Arc::clone(&state));
    sync_worker::spawn_background_sync(Arc::clone(&state));

    // Ctrl-C / SIGTERM graceful shutdown
    let sd = shutdown_tx.clone();
    tokio::spawn(async move {
        let _ = tokio::signal::ctrl_c().await;
        tracing::info!("received shutdown signal");
        let _ = sd.send(true);
    });

    let mut handles = Vec::new();
    #[cfg(unix)]
    if matches!(config.mode, ServeMode::Socket | ServeMode::Both)
        && let Some(sock) = config.socket_path.clone()
    {
        let st = Arc::clone(&state);
        handles.push(tokio::spawn(async move {
            if let Err(e) = server::serve_unix_socket(st, sock).await {
                tracing::error!("unix socket server error: {e}");
            }
        }));
    }

    if matches!(config.mode, ServeMode::Http | ServeMode::Both)
        && let Some(addr) = config.http_listen.clone()
    {
        let st = Arc::clone(&state);
        handles.push(tokio::spawn(async move {
            if let Err(e) = server::serve_http(st, addr).await {
                tracing::error!("http server error: {e}");
            }
        }));
    }

    // Run one-time category backfill & historical needs_reply cleanup asynchronously after
    // listeners are spawned so socket binding is never delayed on large databases.
    if !config.demo_mode {
        let st = Arc::clone(&state);
        tokio::spawn(async move {
            let mut changed = 0usize;
            match st.store.backfill_mail_categories_if_needed().await {
                Ok(updated) => {
                    if updated > 0 {
                        tracing::info!(
                            updated,
                            "backfilled historical mail categories in background"
                        );
                        changed += updated;
                    }
                }
                Err(e) => tracing::warn!("background mail category backfill failed: {e}"),
            }
            match st.store.reclassify_historical_needs_reply().await {
                Ok(cleared) => {
                    if cleared > 0 {
                        tracing::info!(
                            cleared,
                            "reclassified historical needs_reply flags and cleared non-human/replied entries"
                        );
                        changed += cleared;
                    }
                }
                Err(e) => tracing::warn!("background needs_reply cleanup failed: {e}"),
            }
            match st.store.backfill_message_attachments_if_needed().await {
                Ok(inserted) => {
                    if inserted > 0 {
                        tracing::info!(
                            inserted,
                            "backfilled historical message attachments index in background"
                        );
                        changed += inserted;
                    }
                }
                Err(e) => tracing::warn!("background message attachments backfill failed: {e}"),
            }
            if changed > 0 {
                rpc::emit_counts(&st).await;
            }
        });
    }

    for h in handles {
        let _ = h.await;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use plume_protocol::{RpcRequest, RpcResponse};
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    #[tokio::test]
    async fn end_to_end_demo_daemon_socket_and_rpc() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-dt-{short}"));
        let sock = dir.join("p.sock");
        let cfg = DaemonConfig {
            home_dir: dir.clone(),
            mode: ServeMode::Socket,
            socket_path: Some(sock.clone()),
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        };

        let handle = tokio::spawn(async move {
            let _ = run_daemon(cfg).await;
        });

        // Wait briefly for socket creation
        for _ in 0..40 {
            if sock.exists() {
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(25)).await;
        }
        assert!(sock.exists(), "socket should exist");

        let stream = tokio::net::UnixStream::connect(&sock).await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut lines = BufReader::new(r).lines();

        // 1. status
        let req = RpcRequest::new("status", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req).unwrap()).as_bytes())
            .await
            .unwrap();
        let line = lines.next_line().await.unwrap().unwrap();
        let resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert!(resp.error.is_none());
        let st = resp.result.unwrap();
        assert_eq!(st["demo_mode"], true);
        assert_eq!(st["account_count"], 3);

        // 2. otp.list
        let req2 = RpcRequest::new("otp.list", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req2).unwrap()).as_bytes())
            .await
            .unwrap();
        let line2 = lines.next_line().await.unwrap().unwrap();
        let resp2: RpcResponse = serde_json::from_str(&line2).unwrap();
        let otps = resp2.result.unwrap();
        assert!(otps.as_array().unwrap().len() >= 3);

        // 3. shutdown
        let req3 = RpcRequest::new("shutdown", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req3).unwrap()).as_bytes())
            .await
            .unwrap();
        let _ = lines.next_line().await;

        let _ = tokio::time::timeout(std::time::Duration::from_secs(3), handle).await;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn accounts_get_sanitizes_secret_and_upsert_preserves_vault_secret() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-edit-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();

        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        let acct_cfg = serde_json::json!({
            "id": "gmail-main",
            "display_name": "Personal Gmail",
            "email": { "name": "Personal Gmail", "address": "me@gmail.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "proxy": "socks5h://127.0.0.1:7890",
            "sync_on_start": true,
            "imap": { "host": "imap.gmail.com", "port": 993, "tls": true, "starttls": false, "username": "me@gmail.com", "use_xoauth2": false },
            "smtp": { "host": "smtp.gmail.com", "port": 465, "tls": true, "starttls": false, "username": "me@gmail.com", "use_xoauth2": false }
        });

        // 1. Create with secret
        let create_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.upsert",
                serde_json::json!({ "config": acct_cfg, "secret_plaintext": "super-secret-app-pw" }),
            ),
        )
        .await;
        assert!(create_resp.error.is_none());

        // 2. accounts.get returns full IMAP/SMTP + proxy, but never leaks secret
        let get_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.get",
                serde_json::json!({ "account_id": "gmail-main" }),
            ),
        )
        .await;
        assert!(get_resp.error.is_none());
        let fetched = get_resp.result.unwrap();
        assert_eq!(fetched["proxy"], "socks5h://127.0.0.1:7890");
        assert_eq!(fetched["imap"]["host"], "imap.gmail.com");
        assert!(
            fetched["secret"].is_null(),
            "accounts.get must strip secret"
        );

        // 3. Update only proxy & color without sending secret_plaintext
        let mut updated_cfg = fetched.clone();
        updated_cfg["proxy"] = serde_json::json!("http://127.0.0.1:8888");
        updated_cfg["color"] = serde_json::json!("teal");
        let update_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.upsert",
                serde_json::json!({ "config": updated_cfg, "secret_plaintext": serde_json::Value::Null }),
            ),
        )
        .await;
        assert!(update_resp.error.is_none());

        // 4. Stored config still retains its Vault secret AND has the new proxy
        let stored = state
            .store
            .get_account_config(plume_core::AccountId("gmail-main".to_string()))
            .await
            .unwrap();
        assert_eq!(stored.proxy.as_deref(), Some("http://127.0.0.1:8888"));
        let secret_src = stored
            .secret
            .expect("existing vault secret must be preserved");
        let resolved = state.vault.resolve(&secret_src).unwrap();
        assert_eq!(resolved.expose(), "super-secret-app-pw");

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn oauth_start_status_and_cancel_lifecycle() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-oauth-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();

        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        let start_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "oauth.start",
                serde_json::json!({
                    "provider": "microsoft",
                    "client_id": "00000000-0000-0000-0000-000000000001",
                    "account_id": "outlook-test",
                    "email": "me@outlook.com",
                    "redirect_port": 0
                }),
            ),
        )
        .await;
        assert!(start_resp.error.is_none());
        let started = start_resp.result.unwrap();
        let sid = started["session_id"].as_str().unwrap().to_string();
        let auth_url = started["authorize_url"].as_str().unwrap();
        assert!(auth_url.contains("login.microsoftonline.com"));
        assert!(auth_url.contains("login_hint=me%40outlook.com"));

        let st_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("oauth.status", serde_json::json!({ "session_id": sid })),
        )
        .await;
        assert_eq!(st_resp.result.unwrap()["status"], "pending");

        let cancel_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("oauth.cancel", serde_json::json!({ "session_id": sid })),
        )
        .await;
        assert!(cancel_resp.error.is_none());

        let st_after = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("oauth.status", serde_json::json!({ "session_id": sid })),
        )
        .await;
        assert_eq!(st_after.result.unwrap()["status"], "canceled");

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn archive_resolves_gmail_all_mail_and_delete_soft_moves_to_trash() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-archive-trash-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        let acct_id = plume_core::AccountId::new("gmail-test");
        let acct_cfg = serde_json::json!({
            "id": "gmail-test",
            "display_name": "Gmail",
            "email": { "name": "Gmail", "address": "u@gmail.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        state
            .store
            .upsert_folders(
                acct_id.clone(),
                vec![
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("INBOX"),
                        display_name: "INBOX".to_owned(),
                        special_use: plume_core::SpecialUse::Inbox,
                        unread_count: 2,
                        total_count: 2,
                    },
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("[Gmail]/All Mail"),
                        display_name: "[Gmail]/All Mail".to_owned(),
                        special_use: plume_core::SpecialUse::All,
                        unread_count: 0,
                        total_count: 0,
                    },
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("[Gmail]/Trash"),
                        display_name: "[Gmail]/Trash".to_owned(),
                        special_use: plume_core::SpecialUse::Trash,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        for (uid, subj) in [(101u32, "To Archive"), (102u32, "To Delete")] {
            state
                .store
                .upsert_message(plume_store::UpsertMessageInput {
                    id: plume_core::MessageId::new(format!("gmail-test:INBOX:{uid}")),
                    account_id: acct_id.clone(),
                    folder_path: plume_core::FolderPath::new("INBOX"),
                    uid: plume_core::MessageUid(uid),
                    message_id_header: None,
                    thread_id: format!("t-{uid}"),
                    in_reply_to: None,
                    references: Vec::new(),
                    subject: subj.to_owned(),
                    from_name: Some("Alice".to_owned()),
                    from_addr: "alice@example.com".to_owned(),
                    to: Vec::new(),
                    cc: Vec::new(),
                    date_ts: 1_735_276_800,
                    snippet: "hello".to_owned(),
                    text_body: "hello".to_owned(),
                    html_body: None,
                    attachments: Vec::new(),
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    needs_reply: true,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: false,
                    list_unsubscribe_url: None,
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: false,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 128,
                })
                .await
                .unwrap();
        }

        // 1. Archive resolves "Archive" -> "[Gmail]/All Mail" and appears in SmartFolder::Archive
        let arch_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.move",
                serde_json::json!({ "message_id": "gmail-test:INBOX:101", "to_folder": "Archive" }),
            ),
        )
        .await;
        assert!(arch_resp.error.is_none());
        assert_eq!(arch_resp.result.unwrap()["folder_path"], "[Gmail]/All Mail");

        let archived_list = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "archive" }),
            ),
        )
        .await;
        let archived_arr = archived_list.result.unwrap();
        assert_eq!(archived_arr.as_array().unwrap().len(), 1);
        assert_eq!(archived_arr[0]["id"], "gmail-test:INBOX:101");

        // 2. First delete soft-moves to "[Gmail]/Trash" and appears in SmartFolder::Trash
        let del1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.delete",
                serde_json::json!({ "message_id": "gmail-test:INBOX:102" }),
            ),
        )
        .await;
        assert!(del1.error.is_none());
        assert_eq!(del1.result.unwrap()["folder_path"], "[Gmail]/Trash");

        let trash_list = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "trash" }),
            ),
        )
        .await;
        let trash_arr = trash_list.result.unwrap();
        assert_eq!(trash_arr.as_array().unwrap().len(), 1);
        assert_eq!(trash_arr[0]["id"], "gmail-test:INBOX:102");

        // 3. Second delete inside Trash permanently deletes the message
        let del2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.delete",
                serde_json::json!({ "message_id": "gmail-test:INBOX:102" }),
            ),
        )
        .await;
        assert!(del2.error.is_none());
        let trash_after = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "trash" }),
            ),
        )
        .await;
        assert_eq!(trash_after.result.unwrap().as_array().unwrap().len(), 0);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn translation_cache_rpc_round_trips_and_handles_missing_keys() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-tr-cache-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        let key = "acc1:INBOX:42|ai|zh-Hans";
        let miss = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("translation.cache_get", serde_json::json!({ "key": key })),
        )
        .await;
        assert!(miss.error.is_none());
        assert!(miss.result.unwrap()["content_json"].is_null());

        let payload = r#"{"messageId":"acc1:INBOX:42","engine":"ai","targetLanguage":"zh-Hans","translatedSubject":"测试主题","paragraphs":[],"translatedHtml":"<p>你好</p>"}"#;
        let set_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "translation.cache_set",
                serde_json::json!({ "key": key, "content_json": payload }),
            ),
        )
        .await;
        assert!(set_resp.error.is_none());
        assert_eq!(set_resp.result.unwrap()["ok"], true);

        let hit = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("translation.cache_get", serde_json::json!({ "key": key })),
        )
        .await;
        assert!(hit.error.is_none());
        assert_eq!(hit.result.unwrap()["content_json"], payload);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_draft_reply_rpc_passes_distinct_instructions_without_stale_cache() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let captured = Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
        let captured_srv = captured.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            let responses = [
                r#"{"choices":[{"message":{"content":"Confirmed — see you Thursday!"}}]}"#,
                r#"{"choices":[{"message":{"content":"Could we reschedule to Friday afternoon?"}}]}"#,
            ];
            for body in responses {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 8192];
                let n = sock.read(&mut buf).await.unwrap();
                captured_srv
                    .lock()
                    .await
                    .push(String::from_utf8_lossy(&buf[..n]).into_owned());
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-draft-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // Configure AI settings pointing at mock server
        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        // Insert account & message
        let acct_id = plume_core::AccountId::new("ai-test");
        let acct_cfg = serde_json::json!({
            "id": "ai-test",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("ai-test:INBOX:1"),
                account_id: acct_id,
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: Some("<m1@example.com>".to_owned()),
                thread_id: "t-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Thursday Review".to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "Can we meet Thursday?".to_owned(),
                text_body: "Can we meet Thursday at 2pm?".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: true,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.draft_reply",
                serde_json::json!({
                    "message_id": "ai-test:INBOX:1",
                    "instruction": "Politely confirm receipt",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(r1.error.is_none());
        let v1 = r1.result.unwrap();
        assert_eq!(v1["subject"], "Re: Thursday Review");
        assert_eq!(v1["body"], "Confirmed — see you Thursday!");

        // Second call with a DIFFERENT instruction must NOT return a stale cached draft
        let r2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.draft_reply",
                serde_json::json!({
                    "message_id": "ai-test:INBOX:1",
                    "instruction": "Politely ask to reschedule to Friday",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(r2.error.is_none());
        let v2 = r2.result.unwrap();
        assert_eq!(v2["body"], "Could we reschedule to Friday afternoon?");

        let reqs = captured.lock().await;
        assert_eq!(reqs.len(), 2);
        assert!(reqs[0].contains("Politely confirm receipt"));
        assert!(reqs[1].contains("Politely ask to reschedule to Friday"));

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sender_prefs_rpc_normalizes_preserves_partial_updates_prunes_empty_and_deletes() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-sender-prefs-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Missing sender returns { preference: null }
        let miss = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.get",
                serde_json::json!({ "sender_addr": "  News@Example.COM  " }),
            ),
        )
        .await;
        assert!(miss.error.is_none(), "unexpected error: {:?}", miss.error);
        assert!(miss.result.unwrap()["preference"].is_null());

        // 2. Upsert with mixed case & whitespace normalizes sender_addr
        let upsert1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "  News@Example.COM ",
                        "auto_translate": true,
                        "display_mode": "bilingual",
                        "engine": "ai",
                        "force_light_paper": null,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(
            upsert1.error.is_none(),
            "unexpected error: {:?}",
            upsert1.error
        );
        let p1 = upsert1.result.unwrap()["preference"].clone();
        assert_eq!(p1["sender_addr"], "news@example.com");
        assert_eq!(p1["auto_translate"], true);
        assert_eq!(p1["display_mode"], "bilingual");
        assert_eq!(p1["engine"], "ai");
        assert!(p1["force_light_paper"].is_null());
        assert!(p1["updated_at_ts"].as_i64().unwrap() > 0);

        // 3. Get with different casing hits the normalized row
        let get1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.get",
                serde_json::json!({ "sender_addr": "NEWS@EXAMPLE.COM" }),
            ),
        )
        .await;
        assert!(get1.error.is_none());
        let fetched1 = get1.result.unwrap()["preference"].clone();
        assert_eq!(fetched1["sender_addr"], "news@example.com");
        assert_eq!(fetched1["display_mode"], "bilingual");

        // 4. Update adding force_light_paper while preserving translation settings
        let upsert2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "news@example.com",
                        "auto_translate": true,
                        "display_mode": "bilingual",
                        "engine": "ai",
                        "force_light_paper": true,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(upsert2.error.is_none());
        let p2 = upsert2.result.unwrap()["preference"].clone();
        assert_eq!(p2["auto_translate"], true);
        assert_eq!(p2["display_mode"], "bilingual");
        assert_eq!(p2["engine"], "ai");
        assert_eq!(p2["force_light_paper"], true);

        // Add a second sender for list + delete verification
        let upsert_other = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "alerts@github.com",
                        "auto_translate": false,
                        "display_mode": null,
                        "engine": null,
                        "force_light_paper": false,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(upsert_other.error.is_none());

        // 5. List returns both saved senders
        let list_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sender_prefs.list", serde_json::json!({})),
        )
        .await;
        assert!(list_resp.error.is_none());
        let list_arr = list_resp.result.unwrap();
        let items = list_arr.as_array().unwrap();
        assert_eq!(items.len(), 2);

        // 6. Auto-pruning: upserting with all 4 optional fields null deletes the row and returns preference: null
        let pruned = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "NEWS@EXAMPLE.COM",
                        "auto_translate": null,
                        "display_mode": null,
                        "engine": null,
                        "force_light_paper": null,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(pruned.error.is_none());
        assert!(pruned.result.unwrap()["preference"].is_null());

        let after_prune = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.get",
                serde_json::json!({ "sender_addr": "news@example.com" }),
            ),
        )
        .await;
        assert!(after_prune.result.unwrap()["preference"].is_null());

        // 7. Explicit delete removes remaining sender and returns { deleted: true }, second delete returns { deleted: false }
        let del1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.delete",
                serde_json::json!({ "sender_addr": "  ALERTS@GITHUB.COM " }),
            ),
        )
        .await;
        assert!(del1.error.is_none());
        assert_eq!(del1.result.unwrap()["deleted"], true);

        let del2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.delete",
                serde_json::json!({ "sender_addr": "alerts@github.com" }),
            ),
        )
        .await;
        assert!(del2.error.is_none());
        assert_eq!(del2.result.unwrap()["deleted"], false);

        let list_empty = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("sender_prefs.list", serde_json::json!({})),
        )
        .await;
        assert_eq!(list_empty.result.unwrap().as_array().unwrap().len(), 0);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_summarize_stream_emits_ordered_deltas_caches_result_and_hits_cache_immediately() {
        use std::sync::atomic::{AtomicUsize, Ordering};
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let request_count = Arc::new(AtomicUsize::new(0));
        let req_count_srv = request_count.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            loop {
                let Ok((mut sock, _)) = listener.accept().await else {
                    break;
                };
                req_count_srv.fetch_add(1, Ordering::SeqCst);
                let mut buf = [0u8; 8192];
                let _ = sock.read(&mut buf).await;
                let header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
                let _ = sock.write_all(header.as_bytes()).await;
                let chunks = [
                    "data: {\"choices\":[{\"delta\":{\"content\":\"Q4 budget approved.\"}}]}\n\n",
                    "data: {\"choices\":[{\"delta\":{\"content\":\"\\n- Hire two engineers\"}}]}\n\n",
                    "data: {\"choices\":[{\"delta\":{\"content\":\"\\n- Launch beta in May\"}}]}\n\n",
                    "data: [DONE]\n\n",
                ];
                for chunk in chunks {
                    let _ = sock.write_all(chunk.as_bytes()).await;
                    let _ = sock.flush().await;
                    tokio::time::sleep(std::time::Duration::from_millis(15)).await;
                }
            }
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-sum-stream-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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
                demo_mode: false,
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

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let acct_id = plume_core::AccountId::new("ai-stream");
        let acct_cfg = serde_json::json!({
            "id": "ai-stream",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("ai-stream:INBOX:1"),
                account_id: acct_id,
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: None,
                thread_id: "t-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Q4 Budget".to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "Q4 budget is approved.".to_owned(),
                text_body:
                    "Q4 budget is approved. Please hire two engineers and launch beta in May."
                        .to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        let mut rx = state.events_tx.subscribe();
        let resp1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.summarize_stream",
                serde_json::json!({
                    "message_id": "ai-stream:INBOX:1",
                    "output_language": "en",
                    "stream_id": "sum-1"
                }),
            ),
        )
        .await;
        assert!(resp1.error.is_none(), "unexpected error: {:?}", resp1.error);
        let r1 = resp1.result.unwrap();
        assert_eq!(r1["stream_id"], "sum-1");
        assert!(r1["cached"].is_null());

        let mut deltas = Vec::new();
        let mut completed_result = None;
        let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(5);
        while tokio::time::Instant::now() < deadline {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
                .await
                .unwrap()
                .unwrap();
            match ev {
                DaemonEvent::AiStreamDelta {
                    stream_id,
                    message_id,
                    kind,
                    delta,
                } if stream_id == "sum-1" => {
                    assert_eq!(message_id.0, "ai-stream:INBOX:1");
                    assert_eq!(kind, "summarize");
                    deltas.push(delta);
                }
                DaemonEvent::AiStreamCompleted {
                    stream_id,
                    message_id,
                    kind,
                    result,
                } if stream_id == "sum-1" => {
                    assert_eq!(message_id.0, "ai-stream:INBOX:1");
                    assert_eq!(kind, "summarize");
                    completed_result = Some(result);
                    break;
                }
                DaemonEvent::AiStreamError {
                    stream_id, error, ..
                } if stream_id == "sum-1" => {
                    panic!("unexpected stream error: {error}");
                }
                _ => {}
            }
        }

        assert_eq!(
            deltas,
            vec![
                "Q4 budget approved.".to_owned(),
                "\n- Hire two engineers".to_owned(),
                "\n- Launch beta in May".to_owned(),
            ]
        );
        let completed = completed_result.expect("expected AiStreamCompleted event");
        assert_eq!(completed["tldr"], "Q4 budget approved.");
        assert_eq!(
            completed["bullet_points"],
            serde_json::json!(["Hire two engineers", "Launch beta in May"])
        );
        assert_eq!(request_count.load(Ordering::SeqCst), 1);

        // Second call must hit SQLite ai_cache immediately without hitting upstream server again
        let resp2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.summarize_stream",
                serde_json::json!({
                    "message_id": "ai-stream:INBOX:1",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(resp2.error.is_none());
        let r2 = resp2.result.unwrap();
        assert_eq!(r2["cached"]["tldr"], "Q4 budget approved.");
        assert_eq!(
            r2["cached"]["bullet_points"],
            serde_json::json!(["Hire two engineers", "Launch beta in May"])
        );
        assert_eq!(request_count.load(Ordering::SeqCst), 1);

        // Non-streaming ai.summarize must share the exact same cache key
        let resp3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.summarize",
                serde_json::json!({
                    "message_id": "ai-stream:INBOX:1",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(resp3.error.is_none());
        assert_eq!(resp3.result.unwrap()["tldr"], "Q4 budget approved.");
        assert_eq!(request_count.load(Ordering::SeqCst), 1);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_draft_reply_stream_and_cancel_stream_abort_inflight_task() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            if let Ok((mut sock, _)) = listener.accept().await {
                let mut buf = [0u8; 8192];
                let _ = sock.read(&mut buf).await;
                let header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
                let _ = sock.write_all(header.as_bytes()).await;
                let first = "data: {\"choices\":[{\"delta\":{\"content\":\"Hi Alice, \"}}]}\n\n";
                let _ = sock.write_all(first.as_bytes()).await;
                let _ = sock.flush().await;
                // Stall indefinitely so cancel_stream must abort the in-flight request
                tokio::time::sleep(std::time::Duration::from_secs(30)).await;
            }
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-cancel-stream-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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
                demo_mode: false,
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

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let acct_id = plume_core::AccountId::new("ai-cancel");
        let acct_cfg = serde_json::json!({
            "id": "ai-cancel",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("ai-cancel:INBOX:1"),
                account_id: acct_id,
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: None,
                thread_id: "t-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Thursday Review".to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "Can we meet Thursday?".to_owned(),
                text_body: "Can we meet Thursday at 2pm?".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: true,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        let mut rx = state.events_tx.subscribe();
        let start = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.draft_reply_stream",
                serde_json::json!({
                    "message_id": "ai-cancel:INBOX:1",
                    "instruction": "Accept warmly",
                    "output_language": "en",
                    "stream_id": "draft-cancel-1"
                }),
            ),
        )
        .await;
        assert!(start.error.is_none(), "unexpected error: {:?}", start.error);
        let start_val = start.result.unwrap();
        assert_eq!(start_val["stream_id"], "draft-cancel-1");
        assert_eq!(start_val["subject"], "Re: Thursday Review");

        // Wait for first delta so we know the stream is actively running
        loop {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
                .await
                .unwrap()
                .unwrap();
            if let DaemonEvent::AiStreamDelta {
                stream_id,
                kind,
                delta,
                ..
            } = ev
                && stream_id == "draft-cancel-1"
            {
                assert_eq!(kind, "draft_reply");
                assert_eq!(delta, "Hi Alice, ");
                break;
            }
        }

        // Cancel in-flight stream
        let cancel_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.cancel_stream",
                serde_json::json!({ "stream_id": "draft-cancel-1" }),
            ),
        )
        .await;
        assert!(cancel_resp.error.is_none());
        assert_eq!(cancel_resp.result.unwrap()["canceled"], true);

        // Must promptly emit AiStreamError { canceled: true }
        loop {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
                .await
                .unwrap()
                .unwrap();
            if let DaemonEvent::AiStreamError {
                stream_id,
                message_id,
                kind,
                error,
                canceled,
            } = ev
                && stream_id == "draft-cancel-1"
            {
                assert_eq!(message_id.0, "ai-cancel:INBOX:1");
                assert_eq!(kind, "draft_reply");
                assert_eq!(error, "Canceled");
                assert!(canceled);
                break;
            }
        }

        // Second cancel returns canceled: false
        let cancel_again = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.cancel_stream",
                serde_json::json!({ "stream_id": "draft-cancel-1" }),
            ),
        )
        .await;
        assert!(cancel_again.error.is_none());
        assert_eq!(cancel_again.result.unwrap()["canceled"], false);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_mode_ai_streaming_emits_deltas_and_respects_custom_instruction() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-demo-stream-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let (events_tx, _) = broadcast::channel(128);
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

        let msgs = state
            .store
            .list_messages(plume_store::ListMessagesQuery {
                smart_folder: None,
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: 1,
                offset: 0,
            })
            .await
            .unwrap();
        let msg_id = msgs[0].id.0.clone();

        let mut rx = state.events_tx.subscribe();
        let draft_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.draft_reply_stream",
                serde_json::json!({
                    "message_id": msg_id,
                    "instruction": "Propose Friday at 10am",
                    "output_language": "en",
                    "stream_id": "demo-draft-1"
                }),
            ),
        )
        .await;
        assert!(draft_resp.error.is_none());
        let mut streamed = String::new();
        let mut delta_count = 0usize;
        let mut completed_body = None;
        while let Ok(Ok(ev)) =
            tokio::time::timeout(std::time::Duration::from_secs(5), rx.recv()).await
        {
            match ev {
                DaemonEvent::AiStreamDelta {
                    stream_id, delta, ..
                } if stream_id == "demo-draft-1" => {
                    delta_count += 1;
                    streamed.push_str(&delta);
                }
                DaemonEvent::AiStreamCompleted {
                    stream_id, result, ..
                } if stream_id == "demo-draft-1" => {
                    completed_body = result["body"].as_str().map(ToOwned::to_owned);
                    break;
                }
                _ => {}
            }
        }
        assert!(delta_count >= 2, "expected multiple streamed chunks");
        let body = completed_body.expect("expected demo draft completion");
        assert_eq!(streamed, body);
        assert!(body.contains("Propose Friday at 10am"));

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sender_prefs_upsert_distinguishes_absent_keys_from_explicit_null() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-spref-merge-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Seed translation fields
        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "Alice@Example.com",
                        "auto_translate": true,
                        "display_mode": "bilingual",
                        "engine": "ai"
                    }
                }),
            ),
        )
        .await;
        assert!(r1.error.is_none(), "unexpected error: {:?}", r1.error);

        // 2. Partial upsert sending ONLY force_light_paper: true must preserve auto_translate/display_mode/engine
        let r2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "Alice@Example.com",
                        "force_light_paper": true
                    }
                }),
            ),
        )
        .await;
        assert!(r2.error.is_none(), "unexpected error: {:?}", r2.error);
        let p2 = r2.result.unwrap()["preference"].clone();
        assert_eq!(p2["sender_addr"], "alice@example.com");
        assert_eq!(p2["auto_translate"], true);
        assert_eq!(p2["display_mode"], "bilingual");
        assert_eq!(p2["engine"], "ai");
        assert_eq!(p2["force_light_paper"], true);

        // 3. Explicit null clears ONLY force_light_paper while preserving the other three columns
        let r3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "ALICE@EXAMPLE.COM",
                        "force_light_paper": null
                    }
                }),
            ),
        )
        .await;
        assert!(r3.error.is_none(), "unexpected error: {:?}", r3.error);
        let p3 = r3.result.unwrap()["preference"].clone();
        assert_eq!(p3["auto_translate"], true);
        assert_eq!(p3["display_mode"], "bilingual");
        assert_eq!(p3["engine"], "ai");
        assert!(p3["force_light_paper"].is_null());

        // 4. Clearing the remaining three fields explicitly auto-prunes the row
        let r4 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "alice@example.com",
                        "auto_translate": null,
                        "display_mode": null,
                        "engine": null
                    }
                }),
            ),
        )
        .await;
        assert!(r4.error.is_none(), "unexpected error: {:?}", r4.error);
        assert!(r4.result.unwrap()["preference"].is_null());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_stream_duplicate_stream_id_cancels_prior_run_and_preserves_new_run() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-dup-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let (events_tx, _) = broadcast::channel(128);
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

        let msgs = state
            .store
            .list_messages(plume_store::ListMessagesQuery {
                smart_folder: None,
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: None,
                label_id: None,
                limit: 1,
                offset: 0,
            })
            .await
            .unwrap();
        let msg_id = msgs[0].id.0.clone();

        let mut rx = state.events_tx.subscribe();
        let first = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.draft_reply_stream",
                serde_json::json!({
                    "message_id": msg_id,
                    "instruction": "First stale instruction",
                    "output_language": "en",
                    "stream_id": "shared-sid"
                }),
            ),
        )
        .await;
        assert!(first.error.is_none());

        // Immediately replace with a second stream reusing the same stream_id
        let second = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.draft_reply_stream",
                serde_json::json!({
                    "message_id": msg_id,
                    "instruction": "Second winning instruction",
                    "output_language": "en",
                    "stream_id": "shared-sid"
                }),
            ),
        )
        .await;
        assert!(second.error.is_none());

        let mut completed_body = None;
        while let Ok(Ok(ev)) =
            tokio::time::timeout(std::time::Duration::from_secs(5), rx.recv()).await
        {
            if let DaemonEvent::AiStreamCompleted {
                stream_id, result, ..
            } = ev
                && stream_id == "shared-sid"
            {
                completed_body = result["body"].as_str().map(ToOwned::to_owned);
                break;
            }
        }
        let body = completed_body.expect("expected second stream to complete cleanly");
        assert!(body.contains("Second winning instruction"));
        assert!(!body.contains("First stale instruction"));

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn followup_rpc_and_incoming_reply_auto_clear_work() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-followup-test-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        let acct_id = plume_core::AccountId::new("work");
        let acct_cfg = serde_json::json!({
            "id": "work",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@company.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        let sent_id = plume_core::MessageId::new("work:Sent:10");
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: sent_id.clone(),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("Sent"),
                uid: plume_core::MessageUid(10),
                message_id_header: Some("<sent-10@company.com>".to_owned()),
                thread_id: "<thread-alpha@company.com>".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Q4 Proposal".to_owned(),
                from_name: Some("Me".to_owned()),
                from_addr: "me@company.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "Please review".to_owned(),
                text_body: "Please review Q4 proposal.".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        // 1. Set follow-up via RPC -> appears in SmartFolder::FollowUp
        let set_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "followup.set",
                serde_json::json!({ "message_id": "work:Sent:10", "remind_at_ts": 1_735_536_000 }),
            ),
        )
        .await;
        assert!(set_resp.error.is_none());
        assert_eq!(set_resp.result.unwrap()["follow_up_at_ts"], 1_735_536_000);

        let fu_list = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "follow_up" }),
            ),
        )
        .await;
        assert_eq!(fu_list.result.unwrap().as_array().unwrap().len(), 1);

        // 2. Self-sent message in the same thread must NOT clear our own follow-up
        let self_cleared = state
            .store
            .clear_follow_up_on_incoming_reply(
                acct_id.clone(),
                "<thread-alpha@company.com>".to_owned(),
                Some("<sent-10@company.com>".to_owned()),
                Vec::new(),
                "ME@company.com".to_owned(),
                Some("me@company.com".to_owned()),
                1_735_280_000,
            )
            .await
            .unwrap();
        assert!(self_cleared.is_empty());

        // 3. Incoming reply from recipient in the same thread auto-clears follow_up_at_ts
        let cleared = state
            .store
            .clear_follow_up_on_incoming_reply(
                acct_id.clone(),
                "<thread-alpha@company.com>".to_owned(),
                Some("<sent-10@company.com>".to_owned()),
                Vec::new(),
                "partner@client.com".to_owned(),
                Some("me@company.com".to_owned()),
                1_735_290_000,
            )
            .await
            .unwrap();
        assert_eq!(cleared, vec![sent_id.clone()]);

        let fu_after = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "follow_up" }),
            ),
        )
        .await;
        assert_eq!(fu_after.result.unwrap().as_array().unwrap().len(), 0);

        // 4. Re-set then dismiss via followup.dismiss RPC
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "followup.set",
                serde_json::json!({ "message_id": "work:Sent:10", "remind_at_ts": 1_735_600_000 }),
            ),
        )
        .await;
        let dismiss_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "followup.dismiss",
                serde_json::json!({ "message_id": "work:Sent:10" }),
            ),
        )
        .await;
        assert!(dismiss_resp.error.is_none());
        assert!(dismiss_resp.result.unwrap()["follow_up_at_ts"].is_null());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn deleting_draft_permanently_removes_it_and_drafts_smart_folder_excludes_trash() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-draft-del-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        let acct_id = plume_core::AccountId::new("qq-test");
        let acct_cfg = serde_json::json!({
            "id": "qq-test",
            "display_name": "QQ",
            "email": { "name": "Me", "address": "me@qq.com" },
            "color": "green",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        state
            .store
            .upsert_folders(
                acct_id.clone(),
                vec![
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("Drafts"),
                        display_name: "Drafts".to_owned(),
                        special_use: plume_core::SpecialUse::Drafts,
                        unread_count: 0,
                        total_count: 1,
                    },
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("Deleted Messages"),
                        display_name: "Deleted Messages".to_owned(),
                        special_use: plume_core::SpecialUse::Trash,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        // Insert a draft in Drafts and another ghost draft inside Deleted Messages
        for (id, folder, uid) in [
            ("qq-test:Drafts:6", "Drafts", 6u32),
            ("qq-test:Drafts:7", "Drafts", 7u32),
            ("qq-test:Deleted Messages:99", "Deleted Messages", 99u32),
        ] {
            state
                .store
                .upsert_message(plume_store::UpsertMessageInput {
                    id: plume_core::MessageId::new(id),
                    account_id: acct_id.clone(),
                    folder_path: plume_core::FolderPath::new(folder),
                    uid: plume_core::MessageUid(uid),
                    message_id_header: None,
                    thread_id: format!("t-{uid}"),
                    in_reply_to: None,
                    references: Vec::new(),
                    subject: format!("Draft {uid}"),
                    from_name: Some("Me".to_owned()),
                    from_addr: "me@qq.com".to_owned(),
                    to: Vec::new(),
                    cc: Vec::new(),
                    date_ts: 1_735_276_800,
                    snippet: "draft body".to_owned(),
                    text_body: "draft body".to_owned(),
                    html_body: None,
                    attachments: Vec::new(),
                    is_read: true,
                    is_starred: false,
                    is_draft: true,
                    needs_reply: false,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: false,
                    list_unsubscribe_url: None,
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: false,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 64,
                })
                .await
                .unwrap();
        }

        // 1. SmartFolder::Drafts and smart_folder_counts must EXCLUDE the ghost draft in Deleted Messages
        let drafts_before = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "drafts" }),
            ),
        )
        .await;
        let ids_before: Vec<String> = drafts_before
            .result
            .unwrap()
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v["id"].as_str().unwrap().to_owned())
            .collect();
        assert_eq!(ids_before.len(), 2);
        assert!(!ids_before.contains(&"qq-test:Deleted Messages:99".to_owned()));

        let (_, counts_before) = state.store.smart_folder_counts().await.unwrap();
        assert_eq!(counts_before.drafts, 2);

        // 2. Deleting a draft via messages.delete permanently removes it (not soft-moved to Trash)
        let del_single = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.delete",
                serde_json::json!({ "message_id": "qq-test:Drafts:6" }),
            ),
        )
        .await;
        assert!(del_single.error.is_none());
        assert!(
            state
                .store
                .get_message_summary(plume_core::MessageId::new("qq-test:Drafts:6"))
                .await
                .is_err()
        );

        // 3. Deleting a draft via messages.batch_delete also permanently removes it
        let del_batch = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.batch_delete",
                serde_json::json!({ "message_ids": ["qq-test:Drafts:7"] }),
            ),
        )
        .await;
        assert!(del_batch.error.is_none());
        assert!(
            state
                .store
                .get_message_summary(plume_core::MessageId::new("qq-test:Drafts:7"))
                .await
                .is_err()
        );

        let drafts_after = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "drafts" }),
            ),
        )
        .await;
        assert_eq!(drafts_after.result.unwrap().as_array().unwrap().len(), 0);

        let (_, counts_after) = state.store.smart_folder_counts().await.unwrap();
        assert_eq!(counts_after.drafts, 0);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_polish_text_stream_rpc_streams_cancels_and_validates_bounds() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();

        tokio::spawn(async move {
            // Connection 1: complete SSE polish stream with SUBJECT + --- + body
            {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 8192];
                let _ = sock.read(&mut buf).await.unwrap();
                let header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
                sock.write_all(header.as_bytes()).await.unwrap();
                let events = [
                    "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"SUBJECT: Confirmed Tuesday 10:00 AM\\n---\\n\"}\n\n",
                    "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Hi Alex, Tuesday at 10:00 AM works well.\"}\n\n",
                    "event: response.completed\ndata: {\"type\":\"response.completed\"}\n\n",
                ];
                for ev in events {
                    sock.write_all(ev.as_bytes()).await.unwrap();
                    sock.flush().await.unwrap();
                    tokio::time::sleep(std::time::Duration::from_millis(10)).await;
                }
            }
            // Connection 2: slow SSE stream to test mid-flight cancellation
            {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 8192];
                let _ = sock.read(&mut buf).await.unwrap();
                let header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
                sock.write_all(header.as_bytes()).await.unwrap();
                let first = "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"First chunk \"}\n\n";
                sock.write_all(first.as_bytes()).await.unwrap();
                sock.flush().await.unwrap();
                tokio::time::sleep(std::time::Duration::from_secs(5)).await;
            }
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-polish-rpc-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let mut settings = store.get_settings().await.unwrap();
        settings.ai.enabled = false;
        store.save_settings(settings.clone()).await.unwrap();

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
                demo_mode: false,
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

        // 1. Empty body + include_subject=false -> ERR_INVALID_PARAMS
        let empty_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.polish_text_stream",
                serde_json::json!({
                    "subject": "Ignored",
                    "body": "   ",
                    "style": "concise",
                    "include_subject": false
                }),
            ),
        )
        .await;
        assert!(empty_resp.error.is_some());

        // 2. Disabled AI in non-demo mode -> clear disabled error
        let disabled_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.polish_text_stream",
                serde_json::json!({
                    "subject": "Sync",
                    "body": "Let's meet Tuesday",
                    "style": "clarity",
                    "include_subject": false
                }),
            ),
        )
        .await;
        let disabled_err = disabled_resp.error.unwrap();
        assert!(disabled_err.message.contains("AI Assistant is disabled"));

        // 3. Enable AI pointing at local mock Responses SSE server -> complete stream
        settings.ai.enabled = true;
        settings.ai.api_protocol = plume_core::OpenAiProtocol::Responses;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-5.3-codex".to_owned();
        state.store.save_settings(settings).await.unwrap();

        let mut rx = state.events_tx.subscribe();
        let start = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.polish_text_stream",
                serde_json::json!({
                    "subject": "tue sync",
                    "body": "tue 10am ok",
                    "style": "professional",
                    "include_subject": true,
                    "stream_id": "polish-ok-1"
                }),
            ),
        )
        .await;
        assert!(start.error.is_none(), "unexpected error: {:?}", start.error);
        assert_eq!(start.result.unwrap()["stream_id"], "polish-ok-1");

        let mut delta_count = 0;
        let res = loop {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
                .await
                .unwrap()
                .unwrap();
            match ev {
                DaemonEvent::AiStreamDelta {
                    stream_id, kind, ..
                } if stream_id == "polish-ok-1" => {
                    assert_eq!(kind, "polish_text");
                    delta_count += 1;
                }
                DaemonEvent::AiStreamCompleted {
                    stream_id,
                    kind,
                    result,
                    ..
                } if stream_id == "polish-ok-1" => {
                    assert_eq!(kind, "polish_text");
                    break result;
                }
                _ => {}
            }
        };
        assert!(delta_count >= 2);
        assert_eq!(res["subject"], "Confirmed Tuesday 10:00 AM");
        assert_eq!(res["body"], "Hi Alex, Tuesday at 10:00 AM works well.");

        // 4. Mid-flight cancel via ai.cancel_stream aborts polish stream cleanly
        let start_cancel = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.polish_text_stream",
                serde_json::json!({
                    "subject": "",
                    "body": "Cancel me mid stream",
                    "style": "polite",
                    "include_subject": false,
                    "stream_id": "polish-cancel-1"
                }),
            ),
        )
        .await;
        assert!(start_cancel.error.is_none());

        loop {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
                .await
                .unwrap()
                .unwrap();
            if let DaemonEvent::AiStreamDelta {
                stream_id, delta, ..
            } = ev
                && stream_id == "polish-cancel-1"
            {
                assert_eq!(delta, "First chunk ");
                break;
            }
        }

        let cancel = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.cancel_stream",
                serde_json::json!({ "stream_id": "polish-cancel-1" }),
            ),
        )
        .await;
        assert_eq!(cancel.result.unwrap()["canceled"], true);

        loop {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(2), rx.recv())
                .await
                .unwrap()
                .unwrap();
            if let DaemonEvent::AiStreamError {
                stream_id,
                kind,
                canceled,
                ..
            } = ev
                && stream_id == "polish-cancel-1"
            {
                assert_eq!(kind, "polish_text");
                assert!(canceled);
                break;
            }
        }

        // 5. Demo mode without AI enabled streams and completes cleanly
        let demo_dir = dir.join("demo");
        let demo_uploads = demo_dir.join("uploads");
        std::fs::create_dir_all(&demo_uploads).unwrap();
        let demo_store = Store::open(&demo_dir.join("plume.db")).unwrap();
        let demo_vault = Vault::open_in_dir(&demo_dir).unwrap();
        let (demo_events_tx, _) = broadcast::channel(64);
        let (demo_shutdown_tx, _) = watch::channel(false);
        let (demo_sync_tx, _) = watch::channel(0u64);
        let demo_state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: demo_dir,
                mode: ServeMode::Socket,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: true,
            },
            store: demo_store,
            vault: demo_vault,
            uploads_dir: demo_uploads,
            events_tx: demo_events_tx,
            shutdown_tx: demo_shutdown_tx,
            sync_config_tx: demo_sync_tx,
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
        let mut demo_rx = demo_state.events_tx.subscribe();
        let demo_start = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "ai.polish_text_stream",
                serde_json::json!({
                    "subject": "关于下周产品发布会议的时间确认",
                    "body": "周二上午 10:00 开会",
                    "style": "concise",
                    "include_subject": true,
                    "stream_id": "polish-demo-1"
                }),
            ),
        )
        .await;
        assert!(demo_start.error.is_none());
        let demo_val = loop {
            let ev = tokio::time::timeout(std::time::Duration::from_secs(3), demo_rx.recv())
                .await
                .unwrap()
                .unwrap();
            if let DaemonEvent::AiStreamCompleted {
                stream_id,
                kind,
                result,
                ..
            } = ev
                && stream_id == "polish-demo-1"
            {
                assert_eq!(kind, "polish_text");
                break result;
            }
        };
        assert!(!demo_val["subject"].as_str().unwrap().is_empty());
        assert!(!demo_val["body"].as_str().unwrap().is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn snooze_and_followup_rpcs_emit_message_updated_events() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-rem-events-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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
                demo_mode: false,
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

        let acct_id = plume_core::AccountId::new("rem-evt");
        let acct_cfg = serde_json::json!({
            "id": "rem-evt",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        let msg_id = plume_core::MessageId::new("rem-evt:INBOX:1");
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: msg_id.clone(),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: None,
                thread_id: "t-rem-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Reminder sync test".to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "Body".to_owned(),
                text_body: "Body".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: true,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 64,
            })
            .await
            .unwrap();

        let mut rx = state.events_tx.subscribe();
        let cases: Vec<(&str, serde_json::Value)> = vec![
            (
                "snooze.set",
                serde_json::json!({ "message_id": "rem-evt:INBOX:1", "until_ts": 1_800_000_000 }),
            ),
            (
                "snooze.cancel",
                serde_json::json!({ "message_id": "rem-evt:INBOX:1" }),
            ),
            (
                "followup.set",
                serde_json::json!({ "message_id": "rem-evt:INBOX:1", "remind_at_ts": 1_800_000_000 }),
            ),
            (
                "followup.dismiss",
                serde_json::json!({ "message_id": "rem-evt:INBOX:1" }),
            ),
        ];

        for (method, params) in cases {
            let resp = rpc::dispatch_rpc(&state, RpcRequest::new(method, params)).await;
            assert!(resp.error.is_none(), "{method} failed: {:?}", resp.error);

            let mut saw_message_updated = false;
            while let Ok(Ok(ev)) =
                tokio::time::timeout(std::time::Duration::from_millis(120), rx.recv()).await
            {
                if let DaemonEvent::MessageUpdated {
                    message_id,
                    account_id,
                } = ev
                    && message_id == msg_id
                    && account_id == acct_id
                {
                    saw_message_updated = true;
                    break;
                }
            }
            assert!(
                saw_message_updated,
                "{method} must emit DaemonEvent::MessageUpdated for cross-client list sync"
            );
        }

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_mode_send_with_follow_up_records_sent_message_and_followup_count() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-demo-fu-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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
        demo::seed_demo_data(&state.store).await.unwrap();
        let mut settings = state.store.get_settings().await.unwrap();
        settings.default_undo_window_secs = 0;
        state.store.save_settings(settings).await.unwrap();

        let (_, counts_before) = state.store.smart_folder_counts().await.unwrap();

        let send_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "gmail",
                    "to": [{ "name": "Alex", "address": "alex@acme.example" }],
                    "cc": [],
                    "bcc": [],
                    "subject": "Demo Follow-up Check",
                    "text_body": "Checking in on Tuesday launch.",
                    "attachments": [],
                    "idempotency_key": format!("demo-fu-{short}"),
                    "follow_up_after_secs": 259200
                }),
            ),
        )
        .await;
        assert!(
            send_resp.error.is_none(),
            "send.enqueue failed: {:?}",
            send_resp.error
        );

        // Execute one outbox tick in demo mode
        scheduler::process_outbox_tick(&state).await;

        let (_, counts_after) = state.store.smart_folder_counts().await.unwrap();
        assert_eq!(
            counts_after.follow_up,
            counts_before.follow_up + 1,
            "Demo-mode send with follow_up_after_secs must increment follow_up count"
        );

        let follow_ups = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "follow_up", "limit": 50 }),
            ),
        )
        .await
        .result
        .unwrap();
        let matched = follow_ups
            .as_array()
            .unwrap()
            .iter()
            .find(|m| m["subject"].as_str() == Some("Demo Follow-up Check"));
        assert!(
            matched.is_some(),
            "Sent demo message with follow_up_after_secs must appear in follow_up smart folder"
        );
        assert!(matched.unwrap()["follow_up_at_ts"].as_i64().is_some());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_mode_triage_category_filtering_and_counts() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-triage-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();

        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
            api_token: None,
            webhook_secret: None,
            started_at: Instant::now(),
            oauth_sessions: Mutex::new(HashMap::new()),
            active_ai_streams: Mutex::new(HashMap::new()),
            label_sync_locks: std::sync::Mutex::new(HashMap::new()),
            offline_queue_lock: Mutex::new(()),
            sync_health: std::sync::Mutex::new(HashMap::new()),
        });

        demo::seed_demo_data(&state.store).await.unwrap();

        // Status counts report non-zero promotions and newsletters in Unified Inbox
        let status = rpc::dispatch_rpc(&state, RpcRequest::new("status", serde_json::json!({})))
            .await
            .result
            .unwrap();
        let promo_count = status["smart_counts"]["inbox_promotions"].as_u64().unwrap();
        let news_count = status["smart_counts"]["inbox_newsletters"]
            .as_u64()
            .unwrap();
        assert!(
            promo_count >= 2,
            "expected >=2 demo promotions, got {promo_count}"
        );
        assert!(
            news_count >= 1,
            "expected >=1 demo newsletters, got {news_count}"
        );

        // Focused filter returns only primary + updates (including OTPs and CI)
        let focused = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({
                    "smart_folder": "unified_inbox",
                    "category_filter": "focused",
                    "limit": 50
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let focused_arr = focused.as_array().unwrap();
        assert!(focused_arr.iter().any(|m| m["category"] == "primary"));
        assert!(focused_arr.iter().any(|m| m["category"] == "updates"));
        assert!(
            focused_arr
                .iter()
                .all(|m| m["category"] == "primary" || m["category"] == "updates")
        );

        // Noise filter returns only promotions + newsletters
        let noise = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({
                    "smart_folder": "unified_inbox",
                    "category_filter": "noise",
                    "limit": 50
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let noise_arr = noise.as_array().unwrap();
        assert!(noise_arr.iter().any(|m| m["category"] == "promotions"));
        assert!(noise_arr.iter().any(|m| m["category"] == "newsletters"));
        assert!(
            noise_arr
                .iter()
                .all(|m| m["category"] == "promotions" || m["category"] == "newsletters")
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn messages_set_category_rpc_updates_message_applies_to_sender_and_emits_events() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-triage-rpc-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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
                demo_mode: false,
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

        let acct_id = plume_core::AccountId::new("triage-acct");
        let acct_cfg = serde_json::json!({
            "id": "triage-acct",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        for (uid, from_addr, subj) in [
            (1u32, "Deals@Brand.IO", "Campaign 1"),
            (2u32, "deals@brand.io", "Campaign 2"),
            (3u32, "DEALS@BRAND.IO", "Keep Manual"),
        ] {
            state
                .store
                .upsert_message(plume_store::UpsertMessageInput {
                    id: plume_core::MessageId::new(format!("triage-acct:INBOX:{uid}")),
                    account_id: acct_id.clone(),
                    folder_path: plume_core::FolderPath::new("INBOX"),
                    uid: plume_core::MessageUid(uid),
                    message_id_header: Some(format!("<tr-{uid}@brand.io>")),
                    thread_id: format!("t-tr-{uid}"),
                    in_reply_to: None,
                    references: Vec::new(),
                    subject: subj.to_owned(),
                    from_name: Some("Brand".to_owned()),
                    from_addr: from_addr.to_owned(),
                    to: Vec::new(),
                    cc: Vec::new(),
                    date_ts: 1_735_276_800 + i64::from(uid),
                    snippet: "Hello".to_owned(),
                    text_body: "Hello".to_owned(),
                    html_body: None,
                    attachments: Vec::new(),
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    needs_reply: false,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: false,
                    list_unsubscribe_url: None,
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: false,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 128,
                })
                .await
                .unwrap();
        }

        let mut rx = state.events_tx.subscribe();

        // 1. Single-message override on msg 3 (apply_to_sender: false)
        let r3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.set_category",
                serde_json::json!({
                    "message_id": "triage-acct:INBOX:3",
                    "category": "updates",
                    "apply_to_sender": false
                }),
            ),
        )
        .await;
        assert!(r3.error.is_none(), "unexpected error: {:?}", r3.error);
        let s3 = r3.result.unwrap();
        assert_eq!(s3["category"], "updates");
        assert_eq!(s3["category_source"], "manual");

        let mut saw_msg_updated = false;
        let mut saw_counts = false;
        while let Ok(ev) = rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. }
                    if message_id.0 == "triage-acct:INBOX:3" =>
                {
                    saw_msg_updated = true;
                }
                DaemonEvent::CountsUpdated { .. } => saw_counts = true,
                _ => {}
            }
        }
        assert!(saw_msg_updated, "expected MessageUpdated event");
        assert!(saw_counts, "expected CountsUpdated event");

        // 2. apply_to_sender: true on msg 1 -> Promotions
        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.set_category",
                serde_json::json!({
                    "message_id": "triage-acct:INBOX:1",
                    "category": "promotions",
                    "apply_to_sender": true
                }),
            ),
        )
        .await;
        assert!(r1.error.is_none(), "unexpected error: {:?}", r1.error);
        let s1 = r1.result.unwrap();
        assert_eq!(s1["category"], "promotions");
        assert_eq!(s1["category_source"], "manual");

        let mut saw_msg1_updated = false;
        let mut last_promo_count = None;
        while let Ok(ev) = rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. }
                    if message_id.0 == "triage-acct:INBOX:1" =>
                {
                    saw_msg1_updated = true;
                }
                DaemonEvent::CountsUpdated { smart_counts, .. } => {
                    last_promo_count = Some(smart_counts.inbox_promotions);
                }
                _ => {}
            }
        }
        assert!(saw_msg1_updated, "expected MessageUpdated for msg 1");
        assert_eq!(last_promo_count, Some(2));

        // Sender preference persisted
        let pref = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.get",
                serde_json::json!({ "sender_addr": "deals@brand.io" }),
            ),
        )
        .await
        .result
        .unwrap();
        assert_eq!(pref["preference"]["default_category"], "promotions");

        // Msg 2 retroactively updated to promotions / sender_pref; msg 3 preserved as updates / manual
        let m2 = state
            .store
            .get_message_summary(plume_core::MessageId::new("triage-acct:INBOX:2"))
            .await
            .unwrap();
        assert_eq!(m2.category, plume_core::MailCategory::Promotions);
        assert_eq!(m2.category_source, "sender_pref");

        let m3 = state
            .store
            .get_message_summary(plume_core::MessageId::new("triage-acct:INBOX:3"))
            .await
            .unwrap();
        assert_eq!(m3.category, plume_core::MailCategory::Updates);
        assert_eq!(m3.category_source, "manual");

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sender_prefs_upsert_preserves_updates_and_clears_default_category() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-spref-cat-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Set default_category + auto_translate
        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "Newsletter@Substack.com",
                        "auto_translate": true,
                        "default_category": "newsletters"
                    }
                }),
            ),
        )
        .await;
        assert!(r1.error.is_none());
        let p1 = r1.result.unwrap()["preference"].clone();
        assert_eq!(p1["default_category"], "newsletters");
        assert_eq!(p1["auto_translate"], true);

        // 2. Partial upsert omitting default_category must preserve it
        let r2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "newsletter@substack.com",
                        "force_light_paper": true
                    }
                }),
            ),
        )
        .await;
        assert!(r2.error.is_none());
        let p2 = r2.result.unwrap()["preference"].clone();
        assert_eq!(p2["default_category"], "newsletters");
        assert_eq!(p2["auto_translate"], true);
        assert_eq!(p2["force_light_paper"], true);

        // 3. Explicit default_category: null clears only default_category
        let r3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "newsletter@substack.com",
                        "default_category": null
                    }
                }),
            ),
        )
        .await;
        assert!(r3.error.is_none());
        let p3 = r3.result.unwrap()["preference"].clone();
        assert!(p3["default_category"].is_null());
        assert_eq!(p3["auto_translate"], true);
        assert_eq!(p3["force_light_paper"], true);

        // 4. Clearing remaining fields auto-prunes the row
        let r4 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "newsletter@substack.com",
                        "auto_translate": null,
                        "force_light_paper": null
                    }
                }),
            ),
        )
        .await;
        assert!(r4.error.is_none());
        assert!(r4.result.unwrap()["preference"].is_null());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_classify_message_rpc_enabled_demo_and_disabled_paths() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let body = r#"{"choices":[{"message":{"content":"{\"category\":\"promotions\",\"reason\":\"Cold B2B sales pitch offering a discount.\"}"}}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-cls-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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
                demo_mode: false,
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

        let acct_id = plume_core::AccountId::new("ai-cls");
        let acct_cfg = serde_json::json!({
            "id": "ai-cls",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("ai-cls:INBOX:1"),
                account_id: acct_id,
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: None,
                thread_id: "t-cls-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Quick question about your growth stack".to_owned(),
                from_name: Some("Jake".to_owned()),
                from_addr: "jake@outbound-sales.io".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: "We can 3x your pipeline with 20% off.".to_owned(),
                text_body: "Hi, we can 3x your pipeline with 20% off our annual plan.".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        // 1. AI disabled + non-demo returns clear actionable error
        let disabled_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.classify_message",
                serde_json::json!({ "message_id": "ai-cls:INBOX:1" }),
            ),
        )
        .await;
        assert!(disabled_resp.error.is_some());
        let err_msg = disabled_resp.error.unwrap().message;
        assert!(
            err_msg.contains("disabled") || err_msg.contains("Settings"),
            "expected actionable disabled error, got: {err_msg}"
        );

        // 2. Enable AI pointing at mock HTTP server -> persists category_source = "ai" & emits events
        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let mut rx = state.events_tx.subscribe();
        let ok_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.classify_message",
                serde_json::json!({
                    "message_id": "ai-cls:INBOX:1",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(
            ok_resp.error.is_none(),
            "unexpected error: {:?}",
            ok_resp.error
        );
        let val = ok_resp.result.unwrap();
        assert_eq!(val["category"], "promotions");
        assert_eq!(val["reason"], "Cold B2B sales pitch offering a discount.");
        assert_eq!(val["message"]["category"], "promotions");
        assert_eq!(val["message"]["category_source"], "ai");

        let mut saw_updated = false;
        let mut saw_counts = false;
        while let Ok(ev) = rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. }
                    if message_id.0 == "ai-cls:INBOX:1" =>
                {
                    saw_updated = true;
                }
                DaemonEvent::CountsUpdated { .. } => saw_counts = true,
                _ => {}
            }
        }
        assert!(
            saw_updated,
            "expected MessageUpdated event after AI classify"
        );
        assert!(saw_counts, "expected CountsUpdated event after AI classify");

        // 3. Demo mode (AI disabled) provides realistic bilingual classification & reason
        let demo_dir = PathBuf::from(format!("/tmp/plume-ai-cls-demo-{short}"));
        let demo_uploads = demo_dir.join("uploads");
        std::fs::create_dir_all(&demo_uploads).unwrap();
        let demo_store = Store::open(&demo_dir.join("plume-demo.db")).unwrap();
        let demo_vault = Vault::open_in_dir(&demo_dir).unwrap();
        demo::seed_demo_data(&demo_store).await.unwrap();
        let (demo_events_tx, _) = broadcast::channel(64);
        let (demo_sd_tx, _) = watch::channel(false);
        let (demo_sc_tx, _) = watch::channel(0u64);
        let demo_state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: demo_dir.clone(),
                mode: ServeMode::Socket,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: true,
            },
            store: demo_store,
            vault: demo_vault,
            uploads_dir: demo_uploads,
            events_tx: demo_events_tx,
            shutdown_tx: demo_sd_tx,
            sync_config_tx: demo_sc_tx,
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

        let promo_msgs = demo_state
            .store
            .list_messages(plume_store::ListMessagesQuery {
                smart_folder: Some(plume_core::SmartFolder::UnifiedInbox),
                account_id: None,
                folder: None,
                unread_only: false,
                sender: None,
                category_filter: Some("promotions".to_owned()),
                label_id: None,
                limit: 5,
                offset: 0,
            })
            .await
            .unwrap();
        let promo_id = promo_msgs[0].id.0.clone();

        let demo_zh = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "ai.classify_message",
                serde_json::json!({
                    "message_id": promo_id,
                    "output_language": "zh-CN"
                }),
            ),
        )
        .await;
        assert!(
            demo_zh.error.is_none(),
            "unexpected error: {:?}",
            demo_zh.error
        );
        let zh_val = demo_zh.result.unwrap();
        assert_eq!(zh_val["category"], "promotions");
        assert_eq!(zh_val["message"]["category_source"], "ai");
        let zh_reason = zh_val["reason"].as_str().unwrap();
        assert!(
            zh_reason
                .chars()
                .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
            "expected Chinese demo reason, got: {zh_reason}"
        );

        let demo_en = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "ai.classify_message",
                serde_json::json!({
                    "message_id": promo_id,
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(demo_en.error.is_none());
        let en_val = demo_en.result.unwrap();
        assert_eq!(en_val["category"], "promotions");
        let en_reason = en_val["reason"].as_str().unwrap();
        assert!(!en_reason.is_empty());
        assert!(
            !en_reason
                .chars()
                .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
            "expected English demo reason, got: {en_reason}"
        );

        let _ = std::fs::remove_dir_all(&dir);
        let _ = std::fs::remove_dir_all(&demo_dir);
    }

    #[tokio::test]
    async fn ai_classify_message_falls_back_to_snippet_when_text_body_is_empty() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let captured_req = Arc::new(Mutex::new(String::new()));
        let captured_req_bg = Arc::clone(&captured_req);
        tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 16384];
            let n = sock.read(&mut buf).await.unwrap();
            *captured_req_bg.lock().await = String::from_utf8_lossy(&buf[..n]).to_string();
            let body = r#"{"choices":[{"message":{"content":"{\"category\":\"promotions\",\"reason\":\"HTML promo snippet.\"}"}}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-html-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        let acct_id = plume_core::AccountId::new("html-only");
        let acct_cfg = serde_json::json!({
            "id": "html-only",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        let html_snippet =
            "Limited-time flash sale! Shop now with promo code SAVE40. Unsubscribe anytime.";
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("html-only:INBOX:1"),
                account_id: acct_id,
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: None,
                thread_id: "t-html-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Hello from Brand".to_owned(),
                from_name: Some("Brand Team".to_owned()),
                from_addr: "hello@brand.example".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: 1_735_276_800,
                snippet: html_snippet.to_owned(),
                text_body: "   \n  ".to_owned(),
                html_body: Some("<p>Image-heavy HTML email</p>".to_owned()),
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        // 1. Demo path (AI disabled): must classify using snippet fallback -> promotions
        let demo_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.classify_message",
                serde_json::json!({
                    "message_id": "html-only:INBOX:1",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(
            demo_resp.error.is_none(),
            "unexpected error: {:?}",
            demo_resp.error
        );
        assert_eq!(demo_resp.result.unwrap()["category"], "promotions");

        // 2. Enabled AI path: must pass snippet fallback in the prompt body to AiClient
        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let ai_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.classify_message",
                serde_json::json!({
                    "message_id": "html-only:INBOX:1",
                    "output_language": "en"
                }),
            ),
        )
        .await;
        assert!(
            ai_resp.error.is_none(),
            "unexpected error: {:?}",
            ai_resp.error
        );
        let req_text = captured_req.lock().await.clone();
        assert!(
            req_text.contains("SAVE40"),
            "expected AI request body to include snippet fallback, got: {req_text}"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sender_prefs_upsert_preserves_and_clears_unsubscribed_at_ts() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-spref-unsub-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Mark sender unsubscribed
        let marked = state
            .store
            .mark_sender_unsubscribed("news@example.com".to_owned(), 1_735_300_000, false)
            .await
            .unwrap();
        assert_eq!(marked.unsubscribed_at_ts, Some(1_735_300_000));

        // 2. Partial upsert omitting unsubscribed_at_ts must preserve it
        let partial = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "news@example.com",
                        "force_light_paper": true,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(partial.error.is_none());
        let p_val = partial.result.unwrap()["preference"].clone();
        assert_eq!(p_val["force_light_paper"], true);
        assert_eq!(p_val["unsubscribed_at_ts"], 1_735_300_000);

        // 3. Explicit null clears unsubscribed_at_ts while preserving force_light_paper
        let cleared = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "news@example.com",
                        "unsubscribed_at_ts": null,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(cleared.error.is_none());
        let c_val = cleared.result.unwrap()["preference"].clone();
        assert_eq!(c_val["force_light_paper"], true);
        assert!(c_val["unsubscribed_at_ts"].is_null());

        // 4. Clearing remaining field auto-prunes row
        let pruned = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "news@example.com",
                        "force_light_paper": null,
                        "updated_at_ts": 0
                    }
                }),
            ),
        )
        .await;
        assert!(pruned.error.is_none());
        assert!(pruned.result.unwrap()["preference"].is_null());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn rfc8058_post_helper_sends_exact_payload_refuses_redirects_and_errors_on_non_2xx() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let captured = Arc::new(Mutex::new(Vec::<String>::new()));
        let captured_srv = Arc::clone(&captured);

        tokio::spawn(async move {
            let responses = [
                "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nOK",
                "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1/redirected\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
                "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 4\r\nConnection: close\r\n\r\nfail",
            ];
            for resp in responses {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 4096];
                let n = sock.read(&mut buf).await.unwrap();
                captured_srv
                    .lock()
                    .await
                    .push(String::from_utf8_lossy(&buf[..n]).into_owned());
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let client = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(std::time::Duration::from_secs(5))
            .build()
            .unwrap();
        let url = format!("http://{addr}/unsub?token=abc");

        // 1. 200 OK succeeds and sends exact RFC 8058 method, Content-Type, and body
        rpc::execute_rfc8058_post(&url, &client).await.unwrap();

        // 2. 302 redirect is refused (not followed) and treated as error
        let redirect_err = rpc::execute_rfc8058_post(&url, &client).await.unwrap_err();
        assert!(
            redirect_err.contains("302"),
            "expected 302 error, got: {redirect_err}"
        );

        // 3. 500 error returns clear non-2xx failure
        let server_err = rpc::execute_rfc8058_post(&url, &client).await.unwrap_err();
        assert!(
            server_err.contains("500"),
            "expected 500 error, got: {server_err}"
        );

        let reqs = captured.lock().await;
        assert_eq!(reqs.len(), 3, "redirect must not trigger a 4th request");
        let first_lower = reqs[0].to_ascii_lowercase();
        assert!(reqs[0].starts_with("POST /unsub?token=abc HTTP/1.1\r\n"));
        assert!(
            first_lower.contains("content-type: application/x-www-form-urlencoded"),
            "missing form content-type header: {}",
            reqs[0]
        );
        assert!(
            reqs[0].ends_with("\r\n\r\nList-Unsubscribe=One-Click"),
            "unexpected RFC 8058 body: {}",
            reqs[0]
        );
    }

    #[tokio::test]
    async fn subscriptions_unsubscribe_blocks_ssrf_loopback_and_private_urls_without_posting() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-unsub-ssrf-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        let acct_id = plume_core::AccountId::new("ssrf-acct");
        let acct_cfg = serde_json::json!({
            "id": "ssrf-acct",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        for (uid, sender, bad_url) in [
            (1u32, "loopback@evil.test", "https://127.0.0.1/unsub"),
            (2u32, "private@evil.test", "https://10.0.0.5/unsub"),
            (3u32, "http@evil.test", "http://news.example.com/unsub"),
        ] {
            state
                .store
                .upsert_message(plume_store::UpsertMessageInput {
                    id: plume_core::MessageId::new(format!("ssrf-acct:INBOX:{uid}")),
                    account_id: acct_id.clone(),
                    folder_path: plume_core::FolderPath::new("INBOX"),
                    uid: plume_core::MessageUid(uid),
                    message_id_header: None,
                    thread_id: format!("t-{uid}"),
                    in_reply_to: None,
                    references: Vec::new(),
                    subject: "Newsletter".to_owned(),
                    from_name: Some("Evil List".to_owned()),
                    from_addr: sender.to_owned(),
                    to: Vec::new(),
                    cc: Vec::new(),
                    date_ts: 1_735_300_000,
                    snippet: "Click to unsub".to_owned(),
                    text_body: "Click to unsub".to_owned(),
                    html_body: None,
                    attachments: Vec::new(),
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    needs_reply: false,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: true,
                    list_unsubscribe_url: Some(bad_url.to_owned()),
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: true,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 128,
                })
                .await
                .unwrap();

            let resp = rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "subscriptions.unsubscribe",
                    serde_json::json!({
                        "sender_addr": sender,
                        "message_id": format!("ssrf-acct:INBOX:{uid}"),
                        "archive_existing": false
                    }),
                ),
            )
            .await;
            assert!(
                resp.error.is_some(),
                "expected SSRF guard error for {bad_url}, got ok: {:?}",
                resp.result
            );
            let pref = state
                .store
                .get_sender_preference(sender.to_owned())
                .await
                .unwrap();
            assert!(
                pref.is_none(),
                "sender {sender} must not be marked unsubscribed when SSRF check fails"
            );
        }

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn subscriptions_rpcs_list_unsubscribe_fallbacks_demo_one_click_and_archive_sender() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-sub-rpcs-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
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

        let acct_id = plume_core::AccountId::new("sub-acct");
        let acct_cfg = serde_json::json!({
            "id": "sub-acct",
            "display_name": "Personal",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        state
            .store
            .upsert_folders(
                acct_id.clone(),
                vec![
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("INBOX"),
                        display_name: "INBOX".to_owned(),
                        special_use: plume_core::SpecialUse::Inbox,
                        unread_count: 5,
                        total_count: 5,
                    },
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("Archive"),
                        display_name: "Archive".to_owned(),
                        special_use: plume_core::SpecialUse::Archive,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();

        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let seed_rows = [
            (
                1u32,
                "oneclick@news.example",
                Some("https://news.example/unsub?id=1"),
                None,
                true,
            ),
            (
                2u32,
                "oneclick@news.example",
                Some("https://news.example/unsub?id=2"),
                None,
                true,
            ),
            (
                3u32,
                "weblink@digest.example",
                Some("https://digest.example/prefs"),
                None,
                false,
            ),
            (
                4u32,
                "mailtoonly@list.example",
                None,
                Some("mailto:leave@list.example?subject=unsubscribe"),
                false,
            ),
            (5u32, "noheader@promo.example", None, None, false),
        ];
        for (uid, sender, url, mailto, one_click) in seed_rows {
            state
                .store
                .upsert_message(plume_store::UpsertMessageInput {
                    id: plume_core::MessageId::new(format!("sub-acct:INBOX:{uid}")),
                    account_id: acct_id.clone(),
                    folder_path: plume_core::FolderPath::new("INBOX"),
                    uid: plume_core::MessageUid(uid),
                    message_id_header: None,
                    thread_id: format!("t-{uid}"),
                    in_reply_to: None,
                    references: Vec::new(),
                    subject: format!("Weekly Deal #{uid}"),
                    from_name: Some("Sender".to_owned()),
                    from_addr: sender.to_owned(),
                    to: Vec::new(),
                    cc: Vec::new(),
                    date_ts: now - (uid as i64) * 60,
                    snippet: "Limited time flash sale promo code SAVE20".to_owned(),
                    text_body: "Limited time flash sale promo code SAVE20".to_owned(),
                    html_body: None,
                    attachments: Vec::new(),
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    needs_reply: false,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: true,
                    list_unsubscribe_url: url.map(ToOwned::to_owned),
                    list_unsubscribe_mailto: mailto.map(ToOwned::to_owned),
                    list_unsubscribe_post: one_click,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 128,
                })
                .await
                .unwrap();
        }

        // 1. subscriptions.list returns all 4 senders
        let list_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("subscriptions.list", serde_json::json!({})),
        )
        .await;
        assert!(list_resp.error.is_none());
        let list = list_resp.result.unwrap();
        assert_eq!(list.as_array().unwrap().len(), 4);

        // 2. Demo one-click unsubscribe + archive_existing emits MessageUpdated & CountsUpdated
        let mut rx = state.events_tx.subscribe();
        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": "oneclick@news.example",
                    "message_id": "sub-acct:INBOX:1",
                    "archive_existing": true
                }),
            ),
        )
        .await;
        assert!(r1.error.is_none(), "unexpected error: {:?}", r1.error);
        let v1 = r1.result.unwrap();
        assert_eq!(v1["status"], "unsubscribed_one_click");
        assert_eq!(v1["archived_count"], 2);
        assert_eq!(v1["target_url"], "https://news.example/unsub?id=1");
        assert!(v1["unsubscribed_at_ts"].as_i64().unwrap() > 0);

        let mut saw_msg_updated = 0usize;
        let mut saw_counts = false;
        while let Ok(ev) = rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { .. } => saw_msg_updated += 1,
                DaemonEvent::CountsUpdated { .. } => saw_counts = true,
                _ => {}
            }
        }
        assert_eq!(
            saw_msg_updated, 1,
            "expected single representative MessageUpdated for bulk archive"
        );
        assert!(saw_counts, "expected CountsUpdated event");

        // 3. open_url fallback (no message_id -> resolves via list_subscriptions)
        let r2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": "weblink@digest.example",
                    "archive_existing": false
                }),
            ),
        )
        .await;
        assert!(r2.error.is_none());
        let v2 = r2.result.unwrap();
        assert_eq!(v2["status"], "open_url");
        assert_eq!(v2["target_url"], "https://digest.example/prefs");
        assert_eq!(v2["archived_count"], 0);

        // 4. open_mailto fallback
        let r3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": "mailtoonly@list.example",
                    "message_id": "sub-acct:INBOX:4"
                }),
            ),
        )
        .await;
        assert!(r3.error.is_none());
        let v3 = r3.result.unwrap();
        assert_eq!(v3["status"], "open_mailto");
        assert_eq!(
            v3["target_mailto"],
            "mailto:leave@list.example?subject=unsubscribe"
        );

        // 5. muted_locally fallback
        let r4 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": "noheader@promo.example"
                }),
            ),
        )
        .await;
        assert!(r4.error.is_none());
        let v4 = r4.result.unwrap();
        assert_eq!(v4["status"], "muted_locally");
        let pref4 = state
            .store
            .get_sender_preference("noheader@promo.example".to_owned())
            .await
            .unwrap()
            .unwrap();
        assert!(pref4.unsubscribed_at_ts.is_some());
        assert_eq!(
            pref4.default_category,
            Some(plume_core::MailCategory::Promotions)
        );

        // 6. subscriptions.archive_sender archives remaining messages from weblink@digest.example
        let arch = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.archive_sender",
                serde_json::json!({ "sender_addr": "weblink@digest.example" }),
            ),
        )
        .await;
        assert!(arch.error.is_none());
        let arch_v = arch.result.unwrap();
        assert_eq!(arch_v["sender_addr"], "weblink@digest.example");
        assert_eq!(arch_v["archived_count"], 1);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_digest_subscriptions_handles_empty_disabled_enabled_and_demo_modes() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let captured = Arc::new(Mutex::new(String::new()));
        let captured_srv = Arc::clone(&captured);
        tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 16384];
            let n = sock.read(&mut buf).await.unwrap();
            *captured_srv.lock().await = String::from_utf8_lossy(&buf[..n]).into_owned();
            let body = r#"{"choices":[{"message":{"content":"{\"headline\":\"Top 2 Unread Subscriptions\",\"items\":[{\"message_id\":\"dig-acct:INBOX:1\",\"sender_name\":\"TLDR Tech\",\"subject\":\"Rust 1.90\",\"takeaway\":\"Faster incremental builds and async polish.\"},{\"message_id\":\"dig-acct:INBOX:2\",\"sender_name\":\"Cloud Shop\",\"subject\":\"Spring Sale\",\"takeaway\":\"Up to 30% off compute instances this week.\"}]}"}}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-digest-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Empty store returns clean empty digest
        let empty_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.digest_subscriptions", serde_json::json!({})),
        )
        .await;
        assert!(
            empty_resp.error.is_none(),
            "unexpected error: {:?}",
            empty_resp.error
        );
        let empty_v = empty_resp.result.unwrap();
        assert_eq!(empty_v["items"].as_array().unwrap().len(), 0);
        assert!(empty_v["generated_at_ts"].as_i64().unwrap() > 0);

        // Seed account + 1 unread newsletter + 1 unread promotion
        let acct_id = plume_core::AccountId::new("dig-acct");
        let acct_cfg = serde_json::json!({
            "id": "dig-acct",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("dig-acct:INBOX:1"),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(1),
                message_id_header: None,
                thread_id: "t-dig-1".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Rust 1.90".to_owned(),
                from_name: Some("TLDR Tech".to_owned()),
                from_addr: "newsletter@tldr.tech".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: now - 60,
                snippet: "Weekly digest: Rust 1.90 brings faster builds.".to_owned(),
                text_body: "Weekly digest: Rust 1.90 brings faster builds.".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://tldr.tech/unsub".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: true,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();
        state
            .store
            .upsert_message(plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new("dig-acct:INBOX:2"),
                account_id: acct_id,
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(2),
                message_id_header: None,
                thread_id: "t-dig-2".to_owned(),
                in_reply_to: None,
                references: Vec::new(),
                subject: "Spring Sale".to_owned(),
                from_name: Some("Cloud Shop".to_owned()),
                from_addr: "deals@cloudshop.example".to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: now - 120,
                snippet: "Flash sale promo code SPRING30 for 30% off.".to_owned(),
                text_body: "Flash sale promo code SPRING30 for 30% off.".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: Some("https://cloudshop.example/unsub".to_owned()),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            })
            .await
            .unwrap();

        // 2. Disabled & non-demo returns ERR_INVALID_PARAMS
        let disabled_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.digest_subscriptions", serde_json::json!({})),
        )
        .await;
        let err = disabled_resp
            .error
            .expect("expected error when AI disabled");
        assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);

        // 3. Enabled AI calls mock endpoint and returns structured digest
        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let ai_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.digest_subscriptions",
                serde_json::json!({ "output_language": "en" }),
            ),
        )
        .await;
        assert!(
            ai_resp.error.is_none(),
            "unexpected error: {:?}",
            ai_resp.error
        );
        let ai_v = ai_resp.result.unwrap();
        assert_eq!(ai_v["headline"], "Top 2 Unread Subscriptions");
        let ai_items = ai_v["items"].as_array().unwrap();
        assert_eq!(ai_items.len(), 2);
        assert_eq!(ai_items[0]["message_id"], "dig-acct:INBOX:1");
        assert_eq!(ai_items[1]["message_id"], "dig-acct:INBOX:2");
        assert!(captured.lock().await.contains("dig-acct:INBOX:1"));

        // 4. Demo mode returns bilingual (ZH & EN) digest referencing real demo message IDs
        let demo_dir = PathBuf::from(format!("/tmp/plume-ai-digest-demo-{short}"));
        let demo_uploads = demo_dir.join("uploads");
        std::fs::create_dir_all(&demo_uploads).unwrap();
        let demo_store = Store::open(&demo_dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&demo_store).await.unwrap();
        let demo_vault = Vault::open_in_dir(&demo_dir).unwrap();
        let (d_events_tx, _) = broadcast::channel(32);
        let (d_shutdown_tx, _) = watch::channel(false);
        let (d_sync_tx, _) = watch::channel(0u64);
        let demo_state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: demo_dir.clone(),
                mode: ServeMode::Socket,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: true,
            },
            store: demo_store,
            vault: demo_vault,
            uploads_dir: demo_uploads,
            events_tx: d_events_tx,
            shutdown_tx: d_shutdown_tx,
            sync_config_tx: d_sync_tx,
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

        let demo_zh = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "ai.digest_subscriptions",
                serde_json::json!({ "output_language": "zh-CN" }),
            ),
        )
        .await;
        assert!(
            demo_zh.error.is_none(),
            "unexpected error: {:?}",
            demo_zh.error
        );
        let zh_v = demo_zh.result.unwrap();
        let zh_headline = zh_v["headline"].as_str().unwrap();
        assert!(
            zh_headline
                .chars()
                .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
            "expected Chinese demo headline, got: {zh_headline}"
        );
        let zh_items = zh_v["items"].as_array().unwrap();
        assert!(
            !zh_items.is_empty(),
            "demo mode should have unread subscription items"
        );
        // Verify first message_id really exists in demo store
        let first_id = plume_core::MessageId::new(zh_items[0]["message_id"].as_str().unwrap());
        assert!(demo_state.store.get_message_summary(first_id).await.is_ok());

        let demo_en = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "ai.digest_subscriptions",
                serde_json::json!({ "output_language": "en" }),
            ),
        )
        .await;
        assert!(demo_en.error.is_none());
        let en_v = demo_en.result.unwrap();
        let en_headline = en_v["headline"].as_str().unwrap();
        assert!(
            !en_headline.is_empty()
                && !en_headline
                    .chars()
                    .any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
            "expected English demo headline, got: {en_headline}"
        );

        let _ = std::fs::remove_dir_all(&dir);
        let _ = std::fs::remove_dir_all(&demo_dir);
    }

    #[tokio::test]
    async fn subscriptions_unsubscribe_and_sender_prefs_enforce_routing_sender_match_and_events() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-unsub-fixes-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, mut events_rx) = broadcast::channel(64);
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

        let acct_id = plume_core::AccountId::new("sub-acct");
        let acct_cfg = serde_json::json!({
            "id": "sub-acct",
            "display_name": "Work",
            "email": { "name": "Me", "address": "me@example.com" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;

        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        let mk = |uid: u32, from: &str, url: Option<&str>, one_click: bool| {
            plume_store::UpsertMessageInput {
                id: plume_core::MessageId::new(format!("sub-acct:INBOX:{uid}")),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(uid),
                message_id_header: Some(format!("<msg-{uid}@example.com>")),
                thread_id: format!("t-{uid}"),
                in_reply_to: None,
                references: Vec::new(),
                subject: format!("Issue #{uid}"),
                from_name: Some("Sender".to_owned()),
                from_addr: from.to_owned(),
                to: Vec::new(),
                cc: Vec::new(),
                date_ts: now - i64::from(uid) * 10,
                snippet: "Newsletter body".to_owned(),
                text_body: "Newsletter body".to_owned(),
                html_body: None,
                attachments: Vec::new(),
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: url.map(ToOwned::to_owned),
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: one_click,
                authentication_results: None,
                reply_to: None,
                raw_size: 128,
            }
        };

        // Sender A: has open_url (not one-click), 3 messages
        for uid in 1..=3 {
            state
                .store
                .upsert_message(mk(
                    uid,
                    "news@alpha.example",
                    Some("https://alpha.example/unsub"),
                    false,
                ))
                .await
                .unwrap();
        }
        // Sender B: has NO unsubscribe metadata -> muted_locally
        state
            .store
            .upsert_message(mk(10, "promo@beta.example", None, false))
            .await
            .unwrap();
        // Sender C: has one-click URL (used to test mismatched message_id)
        state
            .store
            .upsert_message(mk(
                20,
                "other@gamma.example",
                Some("https://gamma.example/one-click"),
                true,
            ))
            .await
            .unwrap();

        // Drain prior events
        while events_rx.try_recv().is_ok() {}

        // 1. Mismatched message_id (belongs to gamma.example) must NOT hijack alpha.example unsubscribe!
        // Also status == "open_url" must NOT set default_category = promotions,
        // and archive_existing with 3 messages must emit at most ONE MessageUpdated event.
        let resp_a = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": "news@alpha.example",
                    "message_id": "sub-acct:INBOX:20",
                    "archive_existing": true
                }),
            ),
        )
        .await;
        assert!(resp_a.error.is_none(), "err: {:?}", resp_a.error);
        let res_a = resp_a.result.unwrap();
        assert_eq!(res_a["status"], "open_url");
        assert_eq!(res_a["target_url"], "https://alpha.example/unsub");
        assert_eq!(res_a["archived_count"], 3);

        let pref_a = state
            .store
            .get_sender_preference("news@alpha.example".to_owned())
            .await
            .unwrap()
            .expect("pref_a must exist");
        assert!(pref_a.unsubscribed_at_ts.is_some());
        assert_eq!(
            pref_a.default_category, None,
            "open_url must NOT force default_category = promotions"
        );

        let mut msg_updated_count = 0usize;
        let mut counts_updated_count = 0usize;
        while let Ok(ev) = events_rx.try_recv() {
            match ev {
                plume_protocol::DaemonEvent::MessageUpdated { .. } => msg_updated_count += 1,
                plume_protocol::DaemonEvent::CountsUpdated { .. } => counts_updated_count += 1,
                _ => {}
            }
        }
        assert_eq!(
            msg_updated_count, 1,
            "bulk archive should emit at most ONE representative MessageUpdated"
        );
        assert!(counts_updated_count >= 1);

        // 2. Muted locally (no URL/mailto) SHOULD route future messages to promotions
        let resp_b = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "subscriptions.unsubscribe",
                serde_json::json!({
                    "sender_addr": "promo@beta.example",
                    "archive_existing": false
                }),
            ),
        )
        .await;
        assert!(resp_b.error.is_none());
        let res_b = resp_b.result.unwrap();
        assert_eq!(res_b["status"], "muted_locally");
        let pref_b = state
            .store
            .get_sender_preference("promo@beta.example".to_owned())
            .await
            .unwrap()
            .expect("pref_b must exist");
        assert_eq!(
            pref_b.default_category,
            Some(plume_core::MailCategory::Promotions)
        );

        // 3. sender_prefs.upsert and sender_prefs.delete must emit CountsUpdated
        while events_rx.try_recv().is_ok() {}
        let upsert_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.upsert",
                serde_json::json!({
                    "preference": {
                        "sender_addr": "promo@beta.example",
                        "default_category": "primary",
                        "updated_at_ts": now
                    }
                }),
            ),
        )
        .await;
        assert!(upsert_resp.error.is_none());
        let mut saw_counts_after_upsert = false;
        while let Ok(ev) = events_rx.try_recv() {
            if matches!(ev, plume_protocol::DaemonEvent::CountsUpdated { .. }) {
                saw_counts_after_upsert = true;
            }
        }
        assert!(
            saw_counts_after_upsert,
            "sender_prefs.upsert must emit CountsUpdated"
        );

        let del_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "sender_prefs.delete",
                serde_json::json!({ "sender_addr": "promo@beta.example" }),
            ),
        )
        .await;
        assert!(del_resp.error.is_none());
        let mut saw_counts_after_delete = false;
        while let Ok(ev) = events_rx.try_recv() {
            if matches!(ev, plume_protocol::DaemonEvent::CountsUpdated { .. }) {
                saw_counts_after_delete = true;
            }
        }
        assert!(
            saw_counts_after_delete,
            "sender_prefs.delete must emit CountsUpdated"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn run_daemon_recovers_from_stale_socket_and_backfills_in_background() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-stale-daemon-{short}"));
        std::fs::create_dir_all(&dir).unwrap();
        let sock = dir.join("p.sock");
        let db_path = dir.join("plume.db");

        // Create a real dead Unix socket file on disk (triggers ECONNREFUSED / errno 61 if left stale)
        {
            let _dead_listener = std::os::unix::net::UnixListener::bind(&sock).unwrap();
        }
        assert!(
            sock.exists(),
            "stale socket file should exist before daemon starts"
        );

        // Seed a DB without the one-time backfill marker
        {
            let store = Store::open_without_backfill(&db_path).unwrap();
            let acct: plume_core::AccountConfig = serde_json::from_value(serde_json::json!({
                "id": "acct1",
                "display_name": "Test",
                "email": { "name": "Me", "address": "me@example.com" },
                "color": "blue",
                "protocol": "imap_smtp",
                "enabled": false,
                "sync_on_start": false
            }))
            .unwrap();
            store.upsert_account(acct).await.unwrap();
            store
                .upsert_message(plume_store::UpsertMessageInput {
                    id: plume_core::MessageId::new("acct1:INBOX:1"),
                    account_id: plume_core::AccountId::new("acct1"),
                    folder_path: plume_core::FolderPath::new("INBOX"),
                    uid: plume_core::MessageUid(1),
                    message_id_header: Some("<p1@shop.example>".to_owned()),
                    thread_id: "t1".to_owned(),
                    in_reply_to: None,
                    references: vec![],
                    subject: "Flash Sale: 50% OFF today".to_owned(),
                    from_name: Some("Deals".to_owned()),
                    from_addr: "promo@shop.example".to_owned(),
                    to: vec![plume_core::EmailAddress::new(
                        Some("Me".to_owned()),
                        "me@example.com",
                    )],
                    cc: vec![],
                    date_ts: 1000,
                    snippet: "Limited coupon! Unsubscribe anytime.".to_owned(),
                    text_body: "Limited coupon! Unsubscribe anytime.".to_owned(),
                    html_body: None,
                    attachments: vec![],
                    is_read: false,
                    is_starred: false,
                    is_draft: false,
                    needs_reply: false,
                    snooze_until_ts: None,
                    follow_up_at_ts: None,
                    otp_code: None,
                    otp_service: None,
                    is_automated: true,
                    list_unsubscribe_url: Some("https://shop.example/unsub".to_owned()),
                    list_unsubscribe_mailto: None,
                    list_unsubscribe_post: false,
                    authentication_results: None,
                    reply_to: None,
                    raw_size: 256,
                })
                .await
                .unwrap();
        }

        let cfg = DaemonConfig {
            home_dir: dir.clone(),
            mode: ServeMode::Socket,
            socket_path: Some(sock.clone()),
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: false,
        };
        let handle = tokio::spawn(async move {
            let _ = run_daemon(cfg).await;
        });

        // Connect once daemon replaces the stale socket with a live listener
        let mut connected_stream = None;
        for _ in 0..80 {
            if let Ok(stream) = tokio::net::UnixStream::connect(&sock).await {
                connected_stream = Some(stream);
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(25)).await;
        }
        let stream = connected_stream
            .expect("daemon should recover from stale socket and accept connections");
        let (r, mut w) = stream.into_split();
        let mut lines = BufReader::new(r).lines();

        // Status RPC succeeds promptly
        let req = RpcRequest::new("status", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req).unwrap()).as_bytes())
            .await
            .unwrap();
        let line = lines.next_line().await.unwrap().unwrap();
        let resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert!(resp.error.is_none());
        let st = resp.result.unwrap();
        assert_eq!(st["account_count"], 1);

        // Background startup maintenance completes and marks the DB so subsequent backfill_if_needed is a no-op
        let list_req = RpcRequest::new(
            "messages.list",
            serde_json::json!({
                "smart_folder": "unified_inbox",
                "limit": 10
            }),
        );
        w.write_all(format!("{}\n", serde_json::to_string(&list_req).unwrap()).as_bytes())
            .await
            .unwrap();
        let list_line = lines.next_line().await.unwrap().unwrap();
        let list_resp: RpcResponse = serde_json::from_str(&list_line).unwrap();
        let items = list_resp.result.unwrap();
        assert!(
            items
                .as_array()
                .unwrap()
                .iter()
                .any(|m| m["id"] == "acct1:INBOX:1" && m["category"] == "promotions"),
            "promo message should be listed with promotions category"
        );

        let shutdown_req = RpcRequest::new("shutdown", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&shutdown_req).unwrap()).as_bytes())
            .await
            .unwrap();
        let _ = lines.next_line().await;

        let _ = tokio::time::timeout(std::time::Duration::from_secs(3), handle).await;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn accounts_signature_round_trips_over_rpc_and_demo_seed_populates_signature() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-sig-rpc-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        // Demo seed sets a realistic signature on at least one account
        let list_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.list", serde_json::json!({})),
        )
        .await;
        assert!(list_resp.error.is_none());
        let accounts = list_resp.result.unwrap();
        assert!(
            accounts.as_array().unwrap().iter().any(|a| a["signature"]
                .as_str()
                .is_some_and(|s| !s.trim().is_empty())),
            "demo accounts should include at least one non-empty signature"
        );

        // Upsert an account with signature and verify accounts.get + accounts.list round-trip
        let acct_cfg = serde_json::json!({
            "id": "sig-test",
            "display_name": "Sig Test",
            "email": { "name": "Tester", "address": "tester@example.com" },
            "color": "indigo",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false,
            "signature": "Cheers,\nTester"
        });
        let up_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.upsert", serde_json::json!({ "config": acct_cfg })),
        )
        .await;
        assert!(up_resp.error.is_none());

        let get_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.get",
                serde_json::json!({ "account_id": "sig-test" }),
            ),
        )
        .await;
        assert!(get_resp.error.is_none());
        assert_eq!(get_resp.result.unwrap()["signature"], "Cheers,\nTester");

        let list2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("accounts.list", serde_json::json!({})),
        )
        .await;
        let found = list2
            .result
            .unwrap()
            .as_array()
            .unwrap()
            .iter()
            .find(|a| a["id"] == "sig-test")
            .cloned()
            .expect("sig-test present in accounts.list");
        assert_eq!(found["signature"], "Cheers,\nTester");

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn attachments_upload_and_delete_rpc_sanitizes_and_enforces_limits() {
        use base64::{Engine as _, engine::general_purpose::STANDARD as B64};

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-att-rpc-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
            uploads_dir: uploads_dir.clone(),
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

        // 1. Valid upload with traversal/control chars in filename gets sanitized
        let payload = b"hello attachment bytes";
        let up_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "../../evil\\dir/report\r\n.pdf",
                    "content_type": "application/pdf",
                    "data_base64": B64.encode(payload),
                }),
            ),
        )
        .await;
        assert!(
            up_resp.error.is_none(),
            "expected ok, got {:?}",
            up_resp.error
        );
        let up = up_resp.result.unwrap();
        let upload_id = up["upload_id"].as_str().unwrap().to_owned();
        assert_eq!(up["filename"], "report.pdf");
        assert_eq!(up["content_type"], "application/pdf");
        assert_eq!(up["size_bytes"], payload.len() as u64);
        let stored_path = uploads_dir.join(&upload_id);
        assert!(stored_path.exists());
        assert_eq!(std::fs::read(&stored_path).unwrap(), payload);

        // 2. Oversized (>25 MB) upload is rejected
        let big = vec![b'a'; 25 * 1024 * 1024 + 1];
        let big_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "huge.bin",
                    "content_type": "application/octet-stream",
                    "data_base64": B64.encode(&big),
                }),
            ),
        )
        .await;
        assert!(big_resp.error.is_some());
        assert_eq!(
            big_resp.error.unwrap().code,
            plume_protocol::ERR_INVALID_PARAMS
        );

        // 3. Invalid base64 is rejected
        let bad_b64 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "bad.txt",
                    "content_type": "text/plain",
                    "data_base64": "%%%not-base64%%%",
                }),
            ),
        )
        .await;
        assert!(bad_b64.error.is_some());
        assert_eq!(
            bad_b64.error.unwrap().code,
            plume_protocol::ERR_INVALID_PARAMS
        );

        // 4. Path traversal in attachments.delete is rejected and never touches outside file
        let outside = dir.join("outside.txt");
        std::fs::write(&outside, b"keep me").unwrap();
        let trav_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.delete",
                serde_json::json!({ "upload_id": "../outside.txt" }),
            ),
        )
        .await;
        assert!(trav_resp.error.is_some());
        assert_eq!(
            trav_resp.error.unwrap().code,
            plume_protocol::ERR_INVALID_PARAMS
        );
        assert!(outside.exists());

        // 5. Valid attachments.delete removes the uploaded file
        let del_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.delete",
                serde_json::json!({ "upload_id": upload_id }),
            ),
        )
        .await;
        assert!(del_resp.error.is_none());
        assert_eq!(del_resp.result.unwrap()["deleted"], true);
        assert!(!stored_path.exists());

        // 6. Deleting again is idempotent (deleted: false)
        let del_again = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.delete",
                serde_json::json!({ "upload_id": upload_id }),
            ),
        )
        .await;
        assert!(del_again.error.is_none());
        assert_eq!(del_again.result.unwrap()["deleted"], false);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn send_enqueue_hardens_attachments_and_sent_copy_preserves_metadata() {
        use base64::{Engine as _, engine::general_purpose::STANDARD as B64};

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-send-att-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
            uploads_dir: uploads_dir.clone(),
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

        let outside_secret = dir.join("secret.txt");
        std::fs::write(&outside_secret, b"do not exfiltrate").unwrap();
        #[cfg(unix)]
        {
            let link_path = uploads_dir.join("symlink-escape");
            std::os::unix::fs::symlink(&outside_secret, &link_path).unwrap();
        }

        // 1. Rejects path traversal upload_id
        let trav = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "work",
                    "idempotency_key": "k-trav",
                    "to": [{ "address": "bob@example.com" }],
                    "subject": "Attack",
                    "text_body": "Hi",
                    "attachments": [{
                        "upload_id": "../secret.txt",
                        "filename": "secret.txt",
                        "content_type": "text/plain",
                        "path": outside_secret.display().to_string()
                    }]
                }),
            ),
        )
        .await;
        assert_eq!(
            trav.error.expect("traversal must be rejected").code,
            plume_protocol::ERR_INVALID_PARAMS
        );

        // 2. Rejects symlink escape inside uploads_dir
        #[cfg(unix)]
        {
            let sym = rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "send.enqueue",
                    serde_json::json!({
                        "account_id": "work",
                        "idempotency_key": "k-sym",
                        "to": [{ "address": "bob@example.com" }],
                        "subject": "Attack",
                        "text_body": "Hi",
                        "attachments": [{
                            "upload_id": "symlink-escape",
                            "filename": "secret.txt",
                            "content_type": "text/plain",
                            "path": outside_secret.display().to_string()
                        }]
                    }),
                ),
            )
            .await;
            assert_eq!(
                sym.error.expect("symlink escape must be rejected").code,
                plume_protocol::ERR_INVALID_PARAMS
            );
        }

        // 3. Rejects missing upload_id
        let missing = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "work",
                    "idempotency_key": "k-missing",
                    "to": [{ "address": "bob@example.com" }],
                    "subject": "Missing",
                    "text_body": "Hi",
                    "attachments": [{
                        "upload_id": "does-not-exist-1234",
                        "filename": "missing.pdf",
                        "content_type": "application/pdf",
                        "path": "/etc/passwd"
                    }]
                }),
            ),
        )
        .await;
        assert_eq!(
            missing.error.expect("missing upload must be rejected").code,
            plume_protocol::ERR_INVALID_PARAMS
        );

        // 4. Rejects combined attachments exceeding 25 MB
        let half_plus = vec![b'x'; 13 * 1024 * 1024];
        let b64_half = B64.encode(&half_plus);
        let u1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "part1.bin",
                    "content_type": "application/octet-stream",
                    "data_base64": b64_half
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let u2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "part2.bin",
                    "content_type": "application/octet-stream",
                    "data_base64": b64_half
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let oversized = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "work",
                    "idempotency_key": "k-oversized",
                    "to": [{ "address": "bob@example.com" }],
                    "subject": "Too Big",
                    "text_body": "Hi",
                    "attachments": [
                        { "upload_id": u1["upload_id"], "filename": "part1.bin", "content_type": "application/octet-stream", "path": "" },
                        { "upload_id": u2["upload_id"], "filename": "part2.bin", "content_type": "application/octet-stream", "path": "" }
                    ]
                }),
            ),
        )
        .await;
        assert_eq!(
            oversized
                .error
                .expect("combined > 25 MB must be rejected")
                .code,
            plume_protocol::ERR_INVALID_PARAMS
        );

        // 5. Valid upload with forged client path gets authoritatively rewritten and preserved in Sent copy
        let payload = vec![b'P'; 128];
        let valid_up = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "proposal.pdf",
                    "content_type": "application/pdf",
                    "data_base64": B64.encode(&payload)
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let valid_id = valid_up["upload_id"].as_str().unwrap().to_owned();
        let stored_file = uploads_dir.join(&valid_id);
        assert!(stored_file.exists());

        let enq = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "work",
                    "idempotency_key": "k-valid-att",
                    "to": [{ "address": "bob@example.com" }],
                    "bcc": [{ "address": "audit@example.com" }],
                    "subject": "Proposal Attached",
                    "text_body": "Please find attached.",
                    "undo_window_secs": 0,
                    "attachments": [{
                        "upload_id": valid_id,
                        "filename": "../../evil/proposal\r\n.pdf",
                        "content_type": "application/pdf",
                        "path": outside_secret.display().to_string()
                    }]
                }),
            ),
        )
        .await;
        assert!(enq.error.is_none(), "expected ok, got {:?}", enq.error);

        // Process outbox in demo mode -> records Sent copy with AttachmentMeta and cleans up temp upload
        scheduler::process_outbox_tick(&state).await;

        assert!(
            outside_secret.exists(),
            "forged path outside uploads_dir must never be read or deleted"
        );
        assert!(
            !stored_file.exists(),
            "uploaded temp file inside uploads_dir should be cleaned up after send"
        );

        let sent_list = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({ "smart_folder": "sent", "account_id": "work" }),
            ),
        )
        .await
        .result
        .unwrap();
        let sent_msg = sent_list
            .as_array()
            .unwrap()
            .iter()
            .find(|m| m["subject"] == "Proposal Attached")
            .cloned()
            .expect("sent copy must exist");
        assert_eq!(sent_msg["has_attachments"], true);

        let detail = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.read",
                serde_json::json!({ "message_id": sent_msg["id"] }),
            ),
        )
        .await
        .result
        .unwrap();
        let atts = detail["attachments"].as_array().unwrap();
        assert_eq!(atts.len(), 1);
        assert_eq!(atts[0]["filename"], "proposal.pdf");
        assert_eq!(atts[0]["content_type"], "application/pdf");
        assert_eq!(atts[0]["size_bytes"], 128);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn http_upload_attachment_sanitizes_filename_and_enforces_25mb_limit() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-http-att-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);
        let state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: dir.clone(),
                mode: ServeMode::Http,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: true,
            },
            store,
            vault,
            uploads_dir: uploads_dir.clone(),
            events_tx,
            shutdown_tx: shutdown_tx.clone(),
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

        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let router = server::build_http_router(Arc::clone(&state));
        let srv = tokio::spawn(async move {
            let mut rx = state.shutdown_tx.subscribe();
            let _ = axum::serve(listener, router)
                .with_graceful_shutdown(async move {
                    let _ = rx.changed().await;
                })
                .await;
        });

        let client = reqwest::Client::new();
        let ok_resp = client
            .post(format!(
                "http://{addr}/api/attachments/upload?filename=..%2F..%2Fsecret%2Fnotes%0D%0A.txt&content_type=text%2Fplain"
            ))
            .body(b"http attachment body".to_vec())
            .send()
            .await
            .unwrap();
        assert_eq!(ok_resp.status(), reqwest::StatusCode::OK);
        let body: serde_json::Value = ok_resp.json().await.unwrap();
        assert_eq!(body["filename"], "notes.txt");
        assert_eq!(body["content_type"], "text/plain");
        assert_eq!(body["size_bytes"], 20);
        let upload_id = body["upload_id"].as_str().unwrap();
        assert!(uploads_dir.join(upload_id).exists());

        let too_big = client
            .post(format!(
                "http://{addr}/api/attachments/upload?filename=huge.bin"
            ))
            .body(vec![b'z'; 25 * 1024 * 1024 + 1])
            .send()
            .await
            .unwrap();
        assert_eq!(too_big.status(), reqwest::StatusCode::PAYLOAD_TOO_LARGE);

        let _ = shutdown_tx.send(true);
        let _ = tokio::time::timeout(std::time::Duration::from_secs(3), srv).await;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn http_upload_attachment_accepts_3mb_payload() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-http-3mb-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);
        let state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: dir.clone(),
                mode: ServeMode::Http,
                socket_path: None,
                http_listen: None,
                api_token: None,
                webhook_secret: None,
                demo_mode: true,
            },
            store,
            vault,
            uploads_dir: uploads_dir.clone(),
            events_tx,
            shutdown_tx: shutdown_tx.clone(),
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

        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let router = server::build_http_router(Arc::clone(&state));
        let srv = tokio::spawn(async move {
            let mut rx = state.shutdown_tx.subscribe();
            let _ = axum::serve(listener, router)
                .with_graceful_shutdown(async move {
                    let _ = rx.changed().await;
                })
                .await;
        });

        let three_mib = 3 * 1024 * 1024;
        let client = reqwest::Client::new();
        let resp = client
            .post(format!(
                "http://{addr}/api/attachments/upload?filename=deck.pdf&content_type=application%2Fpdf"
            ))
            .body(vec![b'm'; three_mib])
            .send()
            .await
            .unwrap();
        assert_eq!(resp.status(), reqwest::StatusCode::OK);
        let body: serde_json::Value = resp.json().await.unwrap();
        assert_eq!(body["size_bytes"], three_mib as u64);
        assert_eq!(body["filename"], "deck.pdf");
        assert_eq!(body["content_type"], "application/pdf");

        let _ = shutdown_tx.send(true);
        let _ = tokio::time::timeout(std::time::Duration::from_secs(3), srv).await;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn maintenance_gc_preserves_scheduled_outbox_attachments_and_deletes_orphans() {
        use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
        use std::time::{Duration, SystemTime};

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-gc-sched-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
            uploads_dir: uploads_dir.clone(),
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

        let up_sched = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "future-report.pdf",
                    "content_type": "application/pdf",
                    "data_base64": B64.encode(b"scheduled payload")
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let sched_id = up_sched["upload_id"].as_str().unwrap().to_owned();

        let up_orphan = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.upload",
                serde_json::json!({
                    "filename": "abandoned.txt",
                    "content_type": "text/plain",
                    "data_base64": B64.encode(b"orphan payload")
                }),
            ),
        )
        .await
        .result
        .unwrap();
        let orphan_id = up_orphan["upload_id"].as_str().unwrap().to_owned();

        let send_at = time::OffsetDateTime::now_utc().unix_timestamp() + 48 * 3600;
        let enq = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "send.enqueue",
                serde_json::json!({
                    "account_id": "work",
                    "idempotency_key": "k-sched-48h",
                    "to": [{ "address": "bob@example.com" }],
                    "subject": "Scheduled 48h",
                    "text_body": "See attachment",
                    "send_at_ts": send_at,
                    "attachments": [{
                        "upload_id": sched_id,
                        "filename": "future-report.pdf",
                        "content_type": "application/pdf",
                        "path": ""
                    }]
                }),
            ),
        )
        .await;
        assert!(enq.error.is_none(), "expected ok, got {:?}", enq.error);

        let old_mtime = SystemTime::now() - Duration::from_secs(25 * 3600);
        let sched_path = uploads_dir.join(&sched_id);
        let orphan_path = uploads_dir.join(&orphan_id);
        std::fs::OpenOptions::new()
            .write(true)
            .open(&sched_path)
            .unwrap()
            .set_modified(old_mtime)
            .unwrap();
        std::fs::OpenOptions::new()
            .write(true)
            .open(&orphan_path)
            .unwrap()
            .set_modified(old_mtime)
            .unwrap();

        scheduler::process_maintenance_tick(&state).await;

        assert!(
            sched_path.exists(),
            "attachment referenced by scheduled outbox item must be preserved"
        );
        assert!(
            !orphan_path.exists(),
            "unreferenced orphan upload older than 24h must be deleted"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn rules_rpc_crud_readonly_preview_and_run_updates_hit_count_and_counts() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-rules-rpc-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        // Idempotent second seed call must not duplicate rules
        demo::seed_demo_data(&store).await.unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, mut events_rx) = broadcast::channel(64);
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

        // 1. rules.list exposes the 2 seeded demo rules
        let list_resp =
            rpc::dispatch_rpc(&state, RpcRequest::new("rules.list", serde_json::json!({}))).await;
        assert!(
            list_resp.error.is_none(),
            "rules.list failed: {:?}",
            list_resp.error
        );
        let seeded: Vec<plume_core::MailRule> =
            serde_json::from_value(list_resp.result.unwrap()).unwrap();
        assert_eq!(seeded.len(), 2);
        assert_eq!(seeded[0].name, "GitHub 安全提醒自动标星");
        assert!(seeded[0].enabled);
        assert_eq!(seeded[0].priority, 0);
        assert!(seeded[0].stop_processing);
        assert_eq!(seeded[1].name, "推广促销自动归档");
        assert!(!seeded[1].enabled);
        assert_eq!(seeded[1].priority, 10);

        // 2. rules.upsert rejects invalid rules (empty name / empty conditions)
        let bad_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "rules.upsert",
                serde_json::json!({
                    "rule": {
                        "id": "",
                        "name": "   ",
                        "enabled": true,
                        "match_mode": "all",
                        "conditions": [],
                        "actions": [{ "kind": "star", "value": null }]
                    }
                }),
            ),
        )
        .await;
        assert!(bad_resp.error.is_some());
        assert_eq!(
            bad_resp.error.unwrap().code,
            plume_protocol::ERR_INVALID_PARAMS
        );

        // 3. rules.upsert generates UUID when id is blank and sets timestamps
        let draft_rule = plume_core::MailRule {
            id: String::new(),
            name: "Star Design Weekly".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: plume_core::RuleMatchMode::All,
            conditions: vec![plume_core::RuleCondition {
                field: plume_core::RuleConditionField::FromDomain,
                op: plume_core::RuleConditionOp::Equals,
                value: "designweekly.io".to_owned(),
            }],
            actions: vec![
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::MarkRead,
                    value: None,
                },
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::Star,
                    value: None,
                },
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::SetCategory,
                    value: Some("primary".to_owned()),
                },
            ],
            stop_processing: false,
            priority: 5,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 0,
            updated_at_ts: 0,
        };
        let upsert_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.upsert", serde_json::json!({ "rule": draft_rule })),
        )
        .await;
        assert!(
            upsert_resp.error.is_none(),
            "rules.upsert failed: {:?}",
            upsert_resp.error
        );
        let saved: plume_core::MailRule =
            serde_json::from_value(upsert_resp.result.unwrap()).unwrap();
        assert!(!saved.id.is_empty());
        assert!(saved.created_at_ts > 0);
        assert!(saved.updated_at_ts > 0);

        // 4. rules.preview matches without mutating message state or hit_count
        let preview_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "rules.preview",
                serde_json::json!({ "rule": saved, "limit": 5 }),
            ),
        )
        .await;
        assert!(
            preview_resp.error.is_none(),
            "rules.preview failed: {:?}",
            preview_resp.error
        );
        let preview: plume_core::RulePreviewResult =
            serde_json::from_value(preview_resp.result.unwrap()).unwrap();
        assert_eq!(preview.matched_count, 1);
        assert_eq!(preview.samples.len(), 1);
        assert_eq!(preview.samples[0].id.as_str(), "gmail:INBOX:102");

        let before_detail = state
            .store
            .get_message_detail(MessageId::new("gmail:INBOX:102"), false, true)
            .await
            .unwrap();
        assert!(!before_detail.summary.is_read, "preview must be read-only");
        assert!(
            !before_detail.summary.is_starred,
            "preview must be read-only"
        );

        // Drain any prior events
        while events_rx.try_recv().is_ok() {}

        // 5. rules.run executes actions, increments hit_count, and emits MessageUpdated + CountsUpdated
        let run_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.run", serde_json::json!({ "rule_id": saved.id })),
        )
        .await;
        assert!(
            run_resp.error.is_none(),
            "rules.run failed: {:?}",
            run_resp.error
        );
        let run_res: plume_core::RuleRunResult =
            serde_json::from_value(run_resp.result.unwrap()).unwrap();
        assert_eq!(run_res.matched_count, 1);
        assert_eq!(
            run_res.affected_message_ids,
            vec![MessageId::new("gmail:INBOX:102")]
        );
        assert_eq!(run_res.affected_account_ids, vec![AccountId::new("gmail")]);

        let after_detail = state
            .store
            .get_message_detail(MessageId::new("gmail:INBOX:102"), false, true)
            .await
            .unwrap();
        assert!(after_detail.summary.is_read);
        assert!(after_detail.summary.is_starred);
        assert_eq!(
            after_detail.summary.category,
            plume_core::MailCategory::Primary
        );
        assert_eq!(after_detail.summary.category_source, "user_rule");

        let refreshed_rule = state.store.get_mail_rule(saved.id.clone()).await.unwrap();
        assert_eq!(refreshed_rule.hit_count, 1);
        assert!(refreshed_rule.last_hit_ts.is_some());

        let mut saw_msg_updated = false;
        let mut saw_counts_updated = false;
        while let Ok(ev) = events_rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. }
                    if message_id.as_str() == "gmail:INBOX:102" =>
                {
                    saw_msg_updated = true;
                }
                DaemonEvent::CountsUpdated { .. } => {
                    saw_counts_updated = true;
                }
                _ => {}
            }
        }
        assert!(saw_msg_updated, "rules.run must emit MessageUpdated");
        assert!(saw_counts_updated, "rules.run must emit CountsUpdated");

        // 6. rules.delete removes the rule and returns false on second delete
        let del1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.delete", serde_json::json!({ "rule_id": saved.id })),
        )
        .await;
        assert!(del1.error.is_none());
        assert_eq!(del1.result.unwrap()["deleted"], true);

        let del2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.delete", serde_json::json!({ "rule_id": saved.id })),
        )
        .await;
        assert!(del2.error.is_none());
        assert_eq!(del2.result.unwrap()["deleted"], false);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_parse_rule_demo_mode_parses_bilingual_prompts_and_never_autosaves() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-rule-demo-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        // 0. Empty prompt rejected
        let empty = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.parse_rule", serde_json::json!({ "prompt": "   " })),
        )
        .await;
        assert_eq!(
            empty.error.as_ref().map(|e| e.code),
            Some(plume_protocol::ERR_INVALID_PARAMS)
        );

        // 1. Chinese prompt with domain + promotions + mark_read + archive
        let zh_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_rule",
                serde_json::json!({
                    "prompt": "把来自 navicat.com.cn 的推广促销邮件标记已读并归档",
                    "target_language": "zh-CN"
                }),
            ),
        )
        .await;
        assert!(
            zh_resp.error.is_none(),
            "zh ai.parse_rule failed: {:?}",
            zh_resp.error
        );
        let zh_res: plume_protocol::AiParseRuleResult =
            serde_json::from_value(zh_resp.result.unwrap()).unwrap();
        assert!(plume_core::validate_rule(&zh_res.rule).is_ok());
        assert!(!zh_res.explanation.is_empty());
        assert!(
            zh_res
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::MarkRead)
        );
        assert!(
            zh_res
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::Archive)
        );
        assert_eq!(zh_res.preview.matched_count, 1);
        assert_eq!(zh_res.preview.samples[0].id.as_str(), "gmail:INBOX:104");

        // 2. English prompt with attachment + domain + star + set_category primary
        let en_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_rule",
                serde_json::json!({
                    "prompt": "Star emails with attachments from studio.example.com and set category primary",
                    "target_language": "en"
                }),
            ),
        )
        .await;
        assert!(
            en_resp.error.is_none(),
            "en ai.parse_rule failed: {:?}",
            en_resp.error
        );
        let en_res: plume_protocol::AiParseRuleResult =
            serde_json::from_value(en_resp.result.unwrap()).unwrap();
        assert!(plume_core::validate_rule(&en_res.rule).is_ok());
        assert!(!en_res.explanation.is_empty());
        assert!(en_res.rule.conditions.iter().any(|c| {
            c.field == plume_core::RuleConditionField::HasAttachment && c.value == "true"
        }));
        assert!(
            en_res
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::Star)
        );
        assert_eq!(en_res.preview.matched_count, 2);
        assert_eq!(en_res.preview.samples[0].id.as_str(), "work:INBOX:201");

        // 3. Never auto-saves drafts and never mutates matched messages
        let rules = state.store.list_mail_rules().await.unwrap();
        assert_eq!(rules.len(), 2, "ai.parse_rule must never auto-save rules");
        let promo_msg = state
            .store
            .get_message_detail(MessageId::new("gmail:INBOX:104"), false, true)
            .await
            .unwrap();
        assert_eq!(promo_msg.summary.folder_path.as_str(), "INBOX");
        assert!(!promo_msg.summary.is_read);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_parse_rule_real_mode_requires_ai_and_calls_provider_with_preview() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-rule-real-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();

        let acct = plume_core::AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: plume_core::EmailAddress::new(Some("Me".to_owned()), "me@work.example"),
            color: plume_core::AccountColor::Blue,
            protocol: plume_core::AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        store.upsert_account(acct).await.unwrap();
        store
            .upsert_folders(
                AccountId::new("work"),
                vec![
                    plume_core::FolderInfo {
                        account_id: AccountId::new("work"),
                        path: plume_core::FolderPath::new("INBOX"),
                        display_name: "Inbox".to_owned(),
                        special_use: plume_core::SpecialUse::Inbox,
                        unread_count: 1,
                        total_count: 1,
                    },
                    plume_core::FolderInfo {
                        account_id: AccountId::new("work"),
                        path: plume_core::FolderPath::new("Finance"),
                        display_name: "Finance".to_owned(),
                        special_use: plume_core::SpecialUse::Custom,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();
        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        store
            .upsert_message(plume_store::UpsertMessageInput {
                id: MessageId::new("work:INBOX:77"),
                account_id: AccountId::new("work"),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(77),
                message_id_header: Some("<inv-77@stripe.com>".to_owned()),
                thread_id: "thread-inv-77".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Your Stripe Invoice #42".to_owned(),
                from_name: Some("Stripe Billing".to_owned()),
                from_addr: "billing@mail.stripe.com".to_owned(),
                to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                cc: vec![],
                date_ts: now,
                snippet: "Invoice ready".to_owned(),
                text_body: "Your Stripe invoice is ready.".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 512,
            })
            .await
            .unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Real mode without AI enabled returns ERR_INVALID_PARAMS
        let disabled_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_rule",
                serde_json::json!({ "prompt": "Star Stripe invoices" }),
            ),
        )
        .await;
        assert_eq!(
            disabled_resp.error.as_ref().map(|e| e.code),
            Some(plume_protocol::ERR_INVALID_PARAMS)
        );

        // 2. Configure AI pointing to local mock server
        let captured = Arc::new(Mutex::new(String::new()));
        let captured_srv = captured.clone();
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            use tokio::io::{AsyncReadExt, AsyncWriteExt};
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            *captured_srv.lock().await = String::from_utf8_lossy(&buf[..n]).into_owned();
            let body = r#"{"choices":[{"message":{"content":"```json\n{\"name\":\"Stripe Invoices\",\"match_mode\":\"all\",\"conditions\":[{\"field\":\"from_domain\",\"op\":\"equals\",\"value\":\"stripe.com\"},{\"field\":\"subject\",\"op\":\"contains\",\"value\":\"Invoice\"}],\"actions\":[{\"kind\":\"star\",\"value\":null},{\"kind\":\"move_to_folder\",\"value\":\"Finance\"}],\"stop_processing\":false,\"explanation\":\"Stars Stripe invoices and moves them to Finance.\"}\n```"}}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_rule",
                serde_json::json!({
                    "prompt": "Star Stripe invoices and move to Finance",
                    "account_id": "work",
                    "target_language": "en"
                }),
            ),
        )
        .await;
        assert!(
            resp.error.is_none(),
            "real ai.parse_rule failed: {:?}",
            resp.error
        );
        let parsed: plume_protocol::AiParseRuleResult =
            serde_json::from_value(resp.result.unwrap()).unwrap();
        assert_eq!(parsed.rule.name, "Stripe Invoices");
        assert_eq!(parsed.rule.account_id, Some(AccountId::new("work")));
        assert_eq!(parsed.preview.matched_count, 1);
        assert_eq!(parsed.preview.samples[0].id.as_str(), "work:INBOX:77");
        assert!(captured.lock().await.contains("Finance"));

        // Never auto-saved
        assert!(state.store.list_mail_rules().await.unwrap().is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_simulate_incoming_applies_enabled_rules_and_suppresses_notification_when_archived_or_read()
     {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-sim-rules-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, mut events_rx) = broadcast::channel(64);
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

        while events_rx.try_recv().is_ok() {}

        // 1. Incoming GitHub security alert triggers seeded enabled rule (star + primary, NOT suppressed)
        let sim1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "demo.simulate_incoming",
                serde_json::json!({
                    "account_id": "gmail",
                    "from_name": "GitHub Security",
                    "from_address": "security@github.com",
                    "subject": "[GitHub] Security alert for plume-mail",
                    "body": "A new security advisory requires review."
                }),
            ),
        )
        .await;
        assert!(sim1.error.is_none(), "sim1 failed: {:?}", sim1.error);
        let msg1_id = MessageId::new(sim1.result.unwrap()["message_id"].as_str().unwrap());

        let msg1 = state
            .store
            .get_message_detail(msg1_id.clone(), false, true)
            .await
            .unwrap();
        assert!(
            msg1.summary.is_starred,
            "enabled GitHub rule must star incoming alert"
        );
        assert_eq!(msg1.summary.category, plume_core::MailCategory::Primary);
        assert_eq!(msg1.summary.category_source, "user_rule");

        let gh_rule = state
            .store
            .get_mail_rule("demo-rule-github-security".to_owned())
            .await
            .unwrap();
        assert_eq!(gh_rule.hit_count, 1);

        let mut saw_msg1_updated = false;
        let mut saw_msg1_new_starred = false;
        let mut saw_counts1 = false;
        while let Ok(ev) = events_rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. } if message_id == msg1_id => {
                    saw_msg1_updated = true;
                }
                DaemonEvent::NewMessage { message } if message.id == msg1_id => {
                    saw_msg1_new_starred = message.is_starred;
                }
                DaemonEvent::CountsUpdated { .. } => saw_counts1 = true,
                _ => {}
            }
        }
        assert!(
            saw_msg1_updated,
            "matched incoming rule must emit MessageUpdated"
        );
        assert!(
            saw_msg1_new_starred,
            "non-suppressed NewMessage must reflect rule changes (is_starred=true)"
        );
        assert!(
            saw_counts1,
            "demo.simulate_incoming must emit CountsUpdated"
        );

        // 2. Add an enabled auto-archive + mark_read rule and verify NewMessage is suppressed
        let archive_rule = plume_core::MailRule {
            id: "rule-ci-archive".to_owned(),
            name: "Archive CI bots".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: plume_core::RuleMatchMode::All,
            conditions: vec![plume_core::RuleCondition {
                field: plume_core::RuleConditionField::FromDomain,
                op: plume_core::RuleConditionOp::Equals,
                value: "ci.example.com".to_owned(),
            }],
            actions: vec![
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::MarkRead,
                    value: None,
                },
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::Archive,
                    value: None,
                },
            ],
            stop_processing: true,
            priority: 1,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 0,
            updated_at_ts: 0,
        };
        let up = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.upsert", serde_json::json!({ "rule": archive_rule })),
        )
        .await;
        assert!(up.error.is_none());

        while events_rx.try_recv().is_ok() {}

        let sim2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "demo.simulate_incoming",
                serde_json::json!({
                    "account_id": "gmail",
                    "from_name": "CI Runner",
                    "from_address": "bot@ci.example.com",
                    "subject": "Build #99 passed",
                    "body": "All checks succeeded."
                }),
            ),
        )
        .await;
        assert!(sim2.error.is_none(), "sim2 failed: {:?}", sim2.error);
        let msg2_id = MessageId::new(sim2.result.unwrap()["message_id"].as_str().unwrap());

        let msg2 = state
            .store
            .get_message_detail(msg2_id.clone(), false, true)
            .await
            .unwrap();
        assert!(msg2.summary.is_read, "rule must mark incoming message read");
        assert_eq!(
            msg2.summary.folder_path.as_str(),
            "Archive",
            "rule must archive incoming message"
        );

        let ci_rule = state
            .store
            .get_mail_rule("rule-ci-archive".to_owned())
            .await
            .unwrap();
        assert_eq!(ci_rule.hit_count, 1);

        let mut saw_msg2_updated = false;
        let mut saw_msg2_new = false;
        let mut saw_counts2 = false;
        while let Ok(ev) = events_rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. } if message_id == msg2_id => {
                    saw_msg2_updated = true;
                }
                DaemonEvent::NewMessage { message } if message.id == msg2_id => {
                    saw_msg2_new = true;
                }
                DaemonEvent::CountsUpdated { .. } => saw_counts2 = true,
                _ => {}
            }
        }
        assert!(
            saw_msg2_updated,
            "archived/read rule match must emit MessageUpdated"
        );
        assert!(
            !saw_msg2_new,
            "NewMessage notification MUST be suppressed when rule marks read or archives"
        );
        assert!(saw_counts2);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sync_folder_applies_rules_only_to_new_messages_propagates_remote_and_never_retriggers_existing()
     {
        type FlagCall = (String, u32, Option<bool>, Option<bool>);
        struct RecordingBackend {
            delta: plume_core::SyncDelta,
            flag_calls: Mutex<Vec<FlagCall>>,
            move_calls: Mutex<Vec<(String, String, u32)>>,
        }

        #[async_trait::async_trait]
        impl plume_core::MailBackend for RecordingBackend {
            async fn list_folders(&self) -> plume_core::Result<Vec<plume_core::FolderInfo>> {
                Ok(vec![])
            }
            async fn sync_folder(
                &self,
                _folder: &plume_core::FolderPath,
                _since_uid: Option<u32>,
                _limit: usize,
            ) -> plume_core::Result<plume_core::SyncDelta> {
                Ok(self.delta.clone())
            }
            async fn fetch_message(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
            ) -> plume_core::Result<plume_core::FetchedMessage> {
                Err(plume_core::CoreError::NotFound("unused".into()))
            }
            async fn fetch_attachment(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
                _part_id: &str,
            ) -> plume_core::Result<(plume_core::AttachmentMeta, Vec<u8>)> {
                Err(plume_core::CoreError::NotFound("unused".into()))
            }
            async fn search_remote(
                &self,
                _folder: &plume_core::FolderPath,
                _query: &str,
                _limit: usize,
            ) -> plume_core::Result<Vec<plume_core::MessageUid>> {
                Ok(vec![])
            }
            async fn set_flags(
                &self,
                folder: &plume_core::FolderPath,
                uid: plume_core::MessageUid,
                flags: plume_core::MessageFlagsUpdate,
            ) -> plume_core::Result<()> {
                self.flag_calls.lock().await.push((
                    folder.0.clone(),
                    uid.0,
                    flags.read,
                    flags.starred,
                ));
                Ok(())
            }
            async fn move_message(
                &self,
                from_folder: &plume_core::FolderPath,
                to_folder: &plume_core::FolderPath,
                uid: plume_core::MessageUid,
            ) -> plume_core::Result<()> {
                self.move_calls.lock().await.push((
                    from_folder.0.clone(),
                    to_folder.0.clone(),
                    uid.0,
                ));
                Ok(())
            }
            async fn delete_message(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
            ) -> plume_core::Result<()> {
                Ok(())
            }
            async fn save_draft(
                &self,
                _draft: &plume_core::DraftRequest,
            ) -> plume_core::Result<plume_core::MessageUid> {
                Ok(plume_core::MessageUid(1))
            }
        }

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-sync-rules-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let now = time::OffsetDateTime::now_utc().unix_timestamp();

        let acct_id = AccountId::new("work");
        store
            .upsert_account(plume_core::AccountConfig {
                id: acct_id.clone(),
                display_name: "Work".to_owned(),
                email: plume_core::EmailAddress::new(None, "me@work.example"),
                color: plume_core::AccountColor::Blue,
                protocol: plume_core::AccountProtocol::ImapSmtp,
                enabled: true,
                proxy: None,
                sync_on_start: true,
                imap: None,
                smtp: None,
                jmap_session_url: None,
                oauth: None,
                secret: None,
                signature: None,
            })
            .await
            .unwrap();
        store
            .upsert_folders(
                acct_id.clone(),
                vec![
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("INBOX"),
                        display_name: "Inbox".to_owned(),
                        special_use: plume_core::SpecialUse::Inbox,
                        unread_count: 0,
                        total_count: 0,
                    },
                    plume_core::FolderInfo {
                        account_id: acct_id.clone(),
                        path: plume_core::FolderPath::new("Archive"),
                        display_name: "Archive".to_owned(),
                        special_use: plume_core::SpecialUse::Archive,
                        unread_count: 0,
                        total_count: 0,
                    },
                ],
            )
            .await
            .unwrap();
        // Set cursor > 0 so this is NOT an initial sync
        store
            .update_folder_sync_cursor(
                acct_id.clone(),
                plume_core::FolderPath::new("INBOX"),
                Some(1),
                10,
            )
            .await
            .unwrap();

        // Pre-seed UID 11 so it ALREADY exists in SQLite before sync
        store
            .upsert_message(plume_store::UpsertMessageInput {
                id: MessageId::new("work:INBOX:11"),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(11),
                message_id_header: Some("<ci-11@ci.example.com>".to_owned()),
                thread_id: "thread-ci-11".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Old CI notice".to_owned(),
                from_name: Some("CI".to_owned()),
                from_addr: "alerts@ci.example.com".to_owned(),
                to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                cc: vec![],
                date_ts: now - 600,
                snippet: "old".to_owned(),
                text_body: "old".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: true,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 256,
            })
            .await
            .unwrap();

        // Add enabled rule matching ci.example.com -> mark_read + star + archive
        store
            .upsert_mail_rule(
                plume_core::MailRule {
                    id: "rule-sync-ci".to_owned(),
                    name: "Auto archive CI".to_owned(),
                    enabled: true,
                    account_id: Some(acct_id.clone()),
                    match_mode: plume_core::RuleMatchMode::All,
                    conditions: vec![plume_core::RuleCondition {
                        field: plume_core::RuleConditionField::FromDomain,
                        op: plume_core::RuleConditionOp::Equals,
                        value: "ci.example.com".to_owned(),
                    }],
                    actions: vec![
                        plume_core::RuleAction {
                            kind: plume_core::RuleActionKind::MarkRead,
                            value: None,
                        },
                        plume_core::RuleAction {
                            kind: plume_core::RuleActionKind::Star,
                            value: None,
                        },
                        plume_core::RuleAction {
                            kind: plume_core::RuleActionKind::Archive,
                            value: None,
                        },
                    ],
                    stop_processing: true,
                    priority: 0,
                    hit_count: 0,
                    last_hit_ts: None,
                    created_at_ts: now,
                    updated_at_ts: now,
                },
                now,
            )
            .await
            .unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, mut events_rx) = broadcast::channel(64);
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
                demo_mode: false,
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

        let make_msg = |uid: u32, subject: &str| plume_core::FetchedMessage {
            uid: plume_core::MessageUid(uid),
            message_id_header: Some(format!("<ci-{uid}@ci.example.com>")),
            in_reply_to: None,
            references: vec![],
            subject: subject.to_owned(),
            from: plume_core::EmailAddress::new(Some("CI".to_owned()), "alerts@ci.example.com"),
            to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
            cc: vec![],
            date_ts: now,
            snippet: subject.to_owned(),
            text_body: subject.to_owned(),
            html_body: None,
            is_read: false,
            is_starred: false,
            is_draft: false,
            is_automated: true,
            list_unsubscribe: None,
            list_unsubscribe_post: None,
            authentication_results: None,
            reply_to: None,
            attachments: vec![],
            raw_size: 256,
            remote_labels: Vec::new(),
        };

        let backend = RecordingBackend {
            delta: plume_core::SyncDelta {
                uid_validity: Some(1),
                highest_uid: Some(12),
                messages: vec![
                    make_msg(11, "Old CI notice"),
                    make_msg(12, "Brand new CI notice"),
                ],
            },
            flag_calls: Mutex::new(vec![]),
            move_calls: Mutex::new(vec![]),
        };

        let synced = rpc::sync_folder_with_backend(
            &state,
            &backend,
            &acct_id,
            &plume_core::FolderPath::new("INBOX"),
            plume_core::SpecialUse::Inbox,
            20,
        )
        .await
        .unwrap();
        assert_eq!(synced, 2);

        // UID 11 already existed -> MUST NOT be re-triggered!
        let existing = state
            .store
            .get_message_detail(MessageId::new("work:INBOX:11"), false, true)
            .await
            .unwrap();
        assert_eq!(existing.summary.folder_path.as_str(), "INBOX");
        assert!(!existing.summary.is_read);
        assert!(!existing.summary.is_starred);

        // UID 12 is genuinely new -> MUST be matched and archived + read + starred!
        let new_msg = state
            .store
            .get_message_detail(MessageId::new("work:INBOX:12"), false, true)
            .await
            .unwrap();
        assert_eq!(new_msg.summary.folder_path.as_str(), "Archive");
        assert!(new_msg.summary.is_read);
        assert!(new_msg.summary.is_starred);

        // Rule hit_count must be 1 (only UID 12)
        let rule = state
            .store
            .get_mail_rule("rule-sync-ci".to_owned())
            .await
            .unwrap();
        assert_eq!(rule.hit_count, 1);

        // Remote backend calls propagated ONLY for UID 12
        let flags = backend.flag_calls.lock().await;
        assert_eq!(flags.len(), 1);
        assert_eq!(flags[0], ("INBOX".to_owned(), 12, Some(true), Some(true)));
        let moves = backend.move_calls.lock().await;
        assert_eq!(moves.len(), 1);
        assert_eq!(moves[0], ("INBOX".to_owned(), "Archive".to_owned(), 12));

        // Events: MessageUpdated for UID 12, NO NewMessage for UID 12
        let mut saw_msg12_updated = false;
        let mut saw_msg12_new = false;
        while let Ok(ev) = events_rx.try_recv() {
            match ev {
                DaemonEvent::MessageUpdated { message_id, .. }
                    if message_id.as_str() == "work:INBOX:12" =>
                {
                    saw_msg12_updated = true;
                }
                DaemonEvent::NewMessage { message } if message.id.as_str() == "work:INBOX:12" => {
                    saw_msg12_new = true;
                }
                _ => {}
            }
        }
        assert!(saw_msg12_updated);
        assert!(
            !saw_msg12_new,
            "NewMessage must be suppressed for auto-read/archived synced message"
        );

        // UID 13 is a new draft in INBOX -> MUST be skipped by sync rule hook!
        let mut draft_msg = make_msg(13, "Draft CI note");
        draft_msg.is_draft = true;
        let draft_backend = RecordingBackend {
            delta: plume_core::SyncDelta {
                uid_validity: Some(1),
                highest_uid: Some(13),
                messages: vec![draft_msg],
            },
            flag_calls: Mutex::new(vec![]),
            move_calls: Mutex::new(vec![]),
        };
        let synced_draft = rpc::sync_folder_with_backend(
            &state,
            &draft_backend,
            &acct_id,
            &plume_core::FolderPath::new("INBOX"),
            plume_core::SpecialUse::Inbox,
            20,
        )
        .await
        .unwrap();
        assert_eq!(synced_draft, 1);
        let draft_after = state
            .store
            .get_message_detail(MessageId::new("work:INBOX:13"), false, true)
            .await
            .unwrap();
        assert_eq!(draft_after.summary.folder_path.as_str(), "INBOX");
        assert!(!draft_after.summary.is_read);
        assert!(!draft_after.summary.is_starred);
        assert!(draft_backend.flag_calls.lock().await.is_empty());
        assert!(draft_backend.move_calls.lock().await.is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_parse_mail_rule_avoids_read_substring_false_positives_and_sim_incoming_uses_unique_headers()
     {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-rules-nb-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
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

        // 1. Prompt containing "thread" and "already" must NOT falsely trigger MarkRead
        let resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_rule",
                serde_json::json!({
                    "prompt": "Star emails from github.com about this thread that are already tagged",
                    "target_language": "en"
                }),
            ),
        )
        .await;
        assert!(
            resp.error.is_none(),
            "ai.parse_rule failed: {:?}",
            resp.error
        );
        let parsed: plume_protocol::AiParseRuleResult =
            serde_json::from_value(resp.result.unwrap()).unwrap();
        assert!(
            !parsed
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::MarkRead),
            "bare 'read' inside 'thread'/'already' must not trigger MarkRead"
        );
        assert!(
            parsed
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::Star)
        );

        // Positive phrase "mark as read" STILL triggers MarkRead
        let resp_read = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_rule",
                serde_json::json!({
                    "prompt": "Mark as read and archive emails from github.com",
                    "target_language": "en"
                }),
            ),
        )
        .await;
        assert!(resp_read.error.is_none());
        let parsed_read: plume_protocol::AiParseRuleResult =
            serde_json::from_value(resp_read.result.unwrap()).unwrap();
        assert!(
            parsed_read
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::MarkRead)
        );
        assert!(
            parsed_read
                .rule
                .actions
                .iter()
                .any(|a| a.kind == plume_core::RuleActionKind::Archive)
        );

        // 1b. rules.preview and rules.upsert normalize loose AI inputs via normalize_rule
        let loose_rule = plume_core::MailRule {
            id: "rule-loose-rpc".to_owned(),
            name: "  Loose RPC Rule  ".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: plume_core::RuleMatchMode::All,
            conditions: vec![
                plume_core::RuleCondition {
                    field: plume_core::RuleConditionField::Category,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "promo".to_owned(),
                },
                plume_core::RuleCondition {
                    field: plume_core::RuleConditionField::HasUnsubscribe,
                    op: plume_core::RuleConditionOp::Equals,
                    value: "TRUE".to_owned(),
                },
            ],
            actions: vec![
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::Star,
                    value: Some("unused".to_owned()),
                },
                plume_core::RuleAction {
                    kind: plume_core::RuleActionKind::SetCategory,
                    value: Some("newsletter".to_owned()),
                },
            ],
            stop_processing: false,
            priority: 20,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 0,
            updated_at_ts: 0,
        };
        let pv_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.preview", serde_json::json!({ "rule": loose_rule })),
        )
        .await;
        assert!(
            pv_resp.error.is_none(),
            "rules.preview failed: {:?}",
            pv_resp.error
        );
        let up_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("rules.upsert", serde_json::json!({ "rule": loose_rule })),
        )
        .await;
        assert!(
            up_resp.error.is_none(),
            "rules.upsert failed: {:?}",
            up_resp.error
        );
        let saved_norm: plume_core::MailRule =
            serde_json::from_value(up_resp.result.unwrap()).unwrap();
        assert_eq!(saved_norm.name, "Loose RPC Rule");
        assert_eq!(saved_norm.conditions[0].op, plume_core::RuleConditionOp::Is);
        assert_eq!(saved_norm.conditions[0].value, "promotions");
        assert_eq!(saved_norm.conditions[1].op, plume_core::RuleConditionOp::Is);
        assert_eq!(saved_norm.conditions[1].value, "true");
        assert_eq!(saved_norm.actions[0].value, None);
        assert_eq!(saved_norm.actions[1].value.as_deref(), Some("newsletters"));

        // 2. Rapid demo.simulate_incoming calls produce distinct message_id_header values
        let sim_a = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "demo.simulate_incoming",
                serde_json::json!({
                    "account_id": "gmail",
                    "from_name": "Alice",
                    "from_address": "alice@example.org",
                    "subject": "Ping 1",
                    "body": "Body 1"
                }),
            ),
        )
        .await;
        let sim_b = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "demo.simulate_incoming",
                serde_json::json!({
                    "account_id": "gmail",
                    "from_name": "Alice",
                    "from_address": "alice@example.org",
                    "subject": "Ping 2",
                    "body": "Body 2"
                }),
            ),
        )
        .await;
        let id_a = MessageId::new(sim_a.result.unwrap()["message_id"].as_str().unwrap());
        let id_b = MessageId::new(sim_b.result.unwrap()["message_id"].as_str().unwrap());
        let detail_a = state.store.get_message_summary(id_a).await.unwrap();
        let detail_b = state.store.get_message_summary(id_b).await.unwrap();
        assert_ne!(
            detail_a.message_id_header, detail_b.message_id_header,
            "rapid demo.simulate_incoming messages must have unique Message-ID headers"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_parse_search_demo_mode_handles_zh_and_en_queries_and_messages_search_roundtrip() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-search-demo-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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

        // 1. Blank query returns ERR_INVALID_PARAMS
        let blank = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.parse_search", serde_json::json!({ "query": "   " })),
        )
        .await;
        assert_eq!(
            blank.error.as_ref().map(|e| e.code),
            Some(plume_protocol::ERR_INVALID_PARAMS)
        );

        // 2. ZH natural-language query with relative week date
        let zh_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_search",
                serde_json::json!({
                    "query": "上周 GitHub 发来的带附件未读邮件",
                    "locale": "zh-Hans",
                    "today_date": "2026-03-15"
                }),
            ),
        )
        .await;
        assert!(
            zh_resp.error.is_none(),
            "zh ai.parse_search failed: {:?}",
            zh_resp.error
        );
        let zh: plume_protocol::AiParseSearchResult =
            serde_json::from_value(zh_resp.result.unwrap()).unwrap();
        assert_eq!(zh.parsed.from, vec!["github"]);
        assert_eq!(zh.parsed.has_attachment, Some(true));
        assert_eq!(zh.parsed.is_read, Some(false));
        assert_eq!(zh.parsed.after_date.as_deref(), Some("2026-03-08"));
        assert_eq!(zh.parsed.after_ts, Some(1_772_928_000));
        assert_eq!(
            zh.structured_query,
            "from:github has:attachment is:unread after:2026-03-08"
        );
        assert!(!zh.explanation.is_empty());

        // 3. EN natural-language query
        let en_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_search",
                serde_json::json!({
                    "query": "unread starred emails with attachments from studio last week",
                    "locale": "en",
                    "today_date": "2026-03-15"
                }),
            ),
        )
        .await;
        assert!(
            en_resp.error.is_none(),
            "en ai.parse_search failed: {:?}",
            en_resp.error
        );
        let en: plume_protocol::AiParseSearchResult =
            serde_json::from_value(en_resp.result.unwrap()).unwrap();
        assert_eq!(en.parsed.from, vec!["studio"]);
        assert_eq!(en.parsed.is_read, Some(false));
        assert_eq!(en.parsed.is_starred, Some(true));
        assert_eq!(en.parsed.has_attachment, Some(true));
        assert_eq!(en.parsed.after_date.as_deref(), Some("2026-03-08"));
        assert!(en.parsed.account.is_none());
        assert!(!en.explanation.is_empty());

        // 4. Month-boundary yesterday + category query
        let yest_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_search",
                serde_json::json!({
                    "query": "昨天的促销邮件",
                    "locale": "zh-Hans",
                    "today_date": "2026-03-01"
                }),
            ),
        )
        .await;
        assert!(yest_resp.error.is_none());
        let yest: plume_protocol::AiParseSearchResult =
            serde_json::from_value(yest_resp.result.unwrap()).unwrap();
        assert_eq!(
            yest.parsed.category,
            Some(plume_core::MailCategory::Promotions)
        );
        assert_eq!(yest.parsed.after_date.as_deref(), Some("2026-02-28"));
        assert_eq!(yest.parsed.before_date.as_deref(), Some("2026-02-28"));

        // 5. Account-scoped query ("Personal Gmail 里星标邮件") + messages.search round-trip
        let acct_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_search",
                serde_json::json!({
                    "query": "Personal Gmail 里星标邮件",
                    "locale": "zh-Hans",
                    "today_date": "2026-03-15"
                }),
            ),
        )
        .await;
        assert!(acct_resp.error.is_none());
        let acct: plume_protocol::AiParseSearchResult =
            serde_json::from_value(acct_resp.result.unwrap()).unwrap();
        assert_eq!(acct.parsed.account.as_deref(), Some("Personal Gmail"));
        assert_eq!(acct.parsed.is_starred, Some(true));
        assert_eq!(
            acct.structured_query,
            r#"is:starred account:"Personal Gmail""#
        );

        let search_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.search",
                serde_json::json!({ "query": acct.structured_query, "limit": 20 }),
            ),
        )
        .await;
        assert!(search_resp.error.is_none());
        let hits: Vec<plume_core::MessageSummary> =
            serde_json::from_value(search_resp.result.unwrap()).unwrap();
        assert!(
            hits.iter()
                .all(|m| m.account_id.as_str() == "gmail" && m.is_starred)
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_parse_search_real_mode_errors_when_unconfigured_and_calls_ai_when_configured() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-search-real-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Unconfigured AI in non-demo mode returns clear ERR_INVALID_PARAMS
        let err_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_search",
                serde_json::json!({ "query": "unread emails from github" }),
            ),
        )
        .await;
        let err = err_resp
            .error
            .expect("expected error when AI is unconfigured");
        assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);
        assert!(err.message.contains("AI"));

        // 2. Configure AI pointing at mock server + add an account with a secret
        let captured = Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
        let captured_srv = captured.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            let body = r#"{"choices":[{"message":{"content":"{\"from\":[\"github\"],\"has_attachment\":true,\"is_read\":false,\"after_date\":\"2026-03-08\",\"explanation\":\"Matches unread GitHub emails with attachments.\"}"}}]}"#;
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            captured_srv
                .lock()
                .await
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let acct_cfg = serde_json::json!({
            "id": "work",
            "display_name": "Work Mail",
            "email": { "name": "Me", "address": "me@work.example" },
            "color": "blue",
            "protocol": "imap_smtp",
            "enabled": true,
            "sync_on_start": false
        });
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.upsert",
                serde_json::json!({ "config": acct_cfg, "secret_plaintext": "top-secret-pw" }),
            ),
        )
        .await;

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let ok_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.parse_search",
                serde_json::json!({
                    "query": "unread github emails with attachment last week",
                    "locale": "en",
                    "today_date": "2026-03-15"
                }),
            ),
        )
        .await;
        assert!(
            ok_resp.error.is_none(),
            "real ai.parse_search failed: {:?}",
            ok_resp.error
        );
        let parsed: plume_protocol::AiParseSearchResult =
            serde_json::from_value(ok_resp.result.unwrap()).unwrap();
        assert_eq!(
            parsed.structured_query,
            "from:github has:attachment is:unread after:2026-03-08"
        );
        let reqs = captured.lock().await;
        assert_eq!(reqs.len(), 1);
        assert!(reqs[0].contains("Work Mail"));
        assert!(
            !reqs[0].contains("top-secret-pw"),
            "never leak secrets to AI"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn remote_structured_post_filter_checks_all_structured_fields() {
        let summary = plume_core::MessageSummary {
            id: MessageId::new("gmail:INBOX:7"),
            account_id: AccountId::new("gmail"),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(7),
            message_id_header: None,
            thread_id: "t-7".to_owned(),
            subject: "Weekly Invoice".to_owned(),
            from: plume_core::EmailAddress::new(
                Some("GitHub Billing".to_owned()),
                "billing@github.com",
            ),
            to: vec![plume_core::EmailAddress::new(
                Some("Jiabin".to_owned()),
                "me@gmail.com",
            )],
            date_ts: 1_773_532_800, // 2026-03-15T00:00:00Z
            snippet: "Invoice attached".to_owned(),
            is_read: false,
            is_starred: true,
            is_draft: false,
            has_attachments: true,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            category: plume_core::MailCategory::Primary,
            category_source: "heuristic".to_owned(),
            unsubscribe_url: None,
            unsubscribe_mailto: None,
            unsubscribe_one_click: false,
            is_vip: false,
            is_pinned: false,
            is_muted: false,
            labels: Vec::new(),
        };

        let q_match = plume_core::parse_search_query(
            "from:github to:me@gmail.com has:attachment is:unread is:starred category:primary after:2026-03-01 before:2026-03-31 account:gmail",
        );
        let allowed = Some(vec![AccountId::new("gmail")]);
        assert!(rpc::summary_matches_structured_query(
            &summary,
            &q_match,
            allowed.as_deref()
        ));

        let wrong_acct = Some(vec![AccountId::new("work")]);
        assert!(!rpc::summary_matches_structured_query(
            &summary,
            &q_match,
            wrong_acct.as_deref()
        ));

        let empty_acct: Option<Vec<AccountId>> = Some(vec![]);
        assert!(!rpc::summary_matches_structured_query(
            &summary,
            &q_match,
            empty_acct.as_deref()
        ));

        let wrong_cat = plume_core::parse_search_query("category:promotions");
        assert!(!rpc::summary_matches_structured_query(
            &summary, &wrong_cat, None
        ));

        let wrong_date = plume_core::parse_search_query("after:2026-03-16");
        assert!(!rpc::summary_matches_structured_query(
            &summary,
            &wrong_date,
            None
        ));

        let q_muted = plume_core::parse_search_query("is:muted");
        assert!(!rpc::summary_matches_structured_query(
            &summary, &q_muted, None
        ));
        let mut muted_summary = summary;
        muted_summary.is_muted = true;
        assert!(rpc::summary_matches_structured_query(
            &muted_summary,
            &q_muted,
            None
        ));
    }

    #[test]
    fn resolve_matching_account_ids_handles_case_insensitive_id_and_unicode_display_name() {
        let configs = vec![plume_core::AccountConfig {
            id: AccountId::new("work"),
            display_name: "Équipe Paris".to_owned(),
            email: plume_core::EmailAddress::new(None, "me@work.example"),
            color: plume_core::AccountColor::Blue,
            protocol: plume_core::AccountProtocol::ImapSmtp,
            enabled: true,
            sync_on_start: false,
            proxy: None,
            imap: None,
            smtp: None,
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        }];

        assert_eq!(
            rpc::resolve_matching_account_ids(&configs, "WORK"),
            vec![AccountId::new("work")]
        );
        assert_eq!(
            rpc::resolve_matching_account_ids(&configs, "équipe paris"),
            vec![AccountId::new("work")]
        );
        assert_eq!(
            rpc::resolve_matching_account_ids(&configs, "ME@WORK.EXAMPLE"),
            vec![AccountId::new("work")]
        );
    }

    #[tokio::test]
    async fn ai_parse_search_demo_mode_preserves_keywords_zh_senders_recipients_and_guards_account()
    {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ai-search-demo2-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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

        let run = |query: &str, locale: &str| {
            let state = state.clone();
            let query = query.to_owned();
            let locale = locale.to_owned();
            async move {
                let resp = rpc::dispatch_rpc(
                    &state,
                    RpcRequest::new(
                        "ai.parse_search",
                        serde_json::json!({
                            "query": query,
                            "locale": locale,
                            "today_date": "2026-03-15"
                        }),
                    ),
                )
                .await;
                assert!(
                    resp.error.is_none(),
                    "error for `{query}`: {:?}",
                    resp.error
                );
                serde_json::from_value::<plume_protocol::AiParseSearchResult>(resp.result.unwrap())
                    .unwrap()
            }
        };

        // 1. ZH sender name ("来自王明的未读邮件")
        let zh_sender = run("来自王明的未读邮件", "zh-Hans").await;
        assert_eq!(zh_sender.parsed.from, vec!["王明"]);
        assert_eq!(zh_sender.parsed.is_read, Some(false));
        assert!(zh_sender.parsed.account.is_none());

        // 2. Meaningful non-stopword leftover keyword ("unread emails about SQLite")
        let en_kw = run("unread emails about SQLite", "en").await;
        assert_eq!(en_kw.parsed.is_read, Some(false));
        assert_eq!(en_kw.parsed.text_terms, vec!["SQLite"]);
        assert!(en_kw.parsed.account.is_none());

        // 3. "from icloud" must NOT false-trigger account:iCloud
        let from_icloud = run("from icloud", "en").await;
        assert_eq!(from_icloud.parsed.account, None);
        assert_eq!(from_icloud.parsed.from, vec!["icloud"]);

        // 4. "emails about work in March" must NOT false-trigger account:work
        let about_work = run("emails about work in March", "en").await;
        assert_eq!(about_work.parsed.account, None);
        assert!(
            about_work
                .parsed
                .text_terms
                .iter()
                .any(|t| t.eq_ignore_ascii_case("work"))
        );
        assert!(
            about_work
                .parsed
                .text_terms
                .iter()
                .any(|t| t.eq_ignore_ascii_case("March"))
        );

        // 5. "to <email>" routes to `to:` instead of `from:`
        let en_to = run("emails sent to alice@example.com about invoice", "en").await;
        assert_eq!(en_to.parsed.to, vec!["alice@example.com"]);
        assert!(en_to.parsed.from.is_empty());
        assert_eq!(en_to.parsed.text_terms, vec!["invoice"]);

        // 6. "发给 <email>" routes to `to:` instead of `from:`
        let zh_to = run("发给 bob@example.com 的合同邮件", "zh-Hans").await;
        assert_eq!(zh_to.parsed.to, vec!["bob@example.com"]);
        assert!(zh_to.parsed.from.is_empty());
        assert_eq!(zh_to.parsed.text_terms, vec!["合同"]);

        // 7. Explicit account phrasing still triggers account:
        let explicit_acct = run("starred emails in work account", "en").await;
        assert_eq!(explicit_acct.parsed.is_starred, Some(true));
        assert_eq!(
            explicit_acct.parsed.account.as_deref(),
            Some("Work AliMail")
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn messages_read_demo_returns_security_report_for_safe_and_phishing_messages() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-security-demo-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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

        // 1. Safe authenticated demo email (gmail:INBOX:101)
        let safe_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.read",
                serde_json::json!({
                    "message_id": "gmail:INBOX:101",
                    "allow_remote_images": false,
                    "mark_read": false
                }),
            ),
        )
        .await;
        assert!(
            safe_resp.error.is_none(),
            "safe read error: {:?}",
            safe_resp.error
        );
        let safe_val = safe_resp.result.unwrap();
        assert_eq!(safe_val["security"]["risk_level"], "none");
        assert_eq!(safe_val["security"]["auth"]["spf"], "pass");
        assert_eq!(safe_val["security"]["auth"]["dkim"], "pass");
        assert_eq!(safe_val["security"]["auth"]["dmarc"], "pass");

        // 2. High-risk phishing demo email (gmail:INBOX:109)
        let phish_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.read",
                serde_json::json!({
                    "message_id": "gmail:INBOX:109",
                    "allow_remote_images": false,
                    "mark_read": false
                }),
            ),
        )
        .await;
        assert!(
            phish_resp.error.is_none(),
            "phishing read error: {:?}",
            phish_resp.error
        );
        let phish_val = phish_resp.result.unwrap();
        let sec = &phish_val["security"];
        assert_eq!(sec["risk_level"], "high");
        assert_eq!(sec["auth"]["spf"], "fail");
        assert_eq!(sec["auth"]["dkim"], "fail");
        assert_eq!(sec["auth"]["dmarc"], "fail");
        assert!(
            sec["mismatched_links"]
                .as_array()
                .is_some_and(|arr| !arr.is_empty()),
            "expected >= 1 mismatched link, got: {sec}"
        );
        assert!(
            sec["blocked_tracker_count"].as_u64().unwrap_or(0) >= 2,
            "expected >= 2 blocked trackers, got: {sec}"
        );
        let signal_kinds: Vec<&str> = sec["signals"]
            .as_array()
            .expect("signals array")
            .iter()
            .filter_map(|s| s["kind"].as_str())
            .collect();
        for expected in [
            "dmarc_fail",
            "display_name_spoof",
            "punycode_or_homograph",
            "mismatched_links",
            "reply_to_mismatch",
        ] {
            assert!(
                signal_kinds.contains(&expected),
                "missing expected signal `{expected}` in {signal_kinds:?}"
            );
        }

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_attachments_list_status_and_download_magic_headers() {
        use base64::{Engine as _, engine::general_purpose::STANDARD as B64};

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-att-hub-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        // 1. status reports smart_counts.attachments == 7 (includes demo invite.ics)
        let status_resp =
            rpc::dispatch_rpc(&state, RpcRequest::new("status", serde_json::json!({}))).await;
        assert!(status_resp.error.is_none());
        let status_val = status_resp.result.unwrap();
        assert_eq!(status_val["smart_counts"]["attachments"], 7);

        // 2. attachments.list returns all 7 demo attachments across gmail & work
        let all_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("attachments.list", serde_json::json!({})),
        )
        .await;
        assert!(all_resp.error.is_none(), "error: {:?}", all_resp.error);
        let all_items: Vec<plume_protocol::IndexedAttachmentItem> =
            serde_json::from_value(all_resp.result.unwrap()).unwrap();
        assert_eq!(all_items.len(), 7);
        assert!(all_items.iter().any(|i| i.account_id.as_str() == "gmail"));
        assert!(all_items.iter().any(|i| i.account_id.as_str() == "work"));

        // 3. Category filters: all, pdf_invoice, images, documents, archives
        for (cat, expected_len) in [
            ("all", 7usize),
            ("pdf_invoice", 2),
            ("images", 1),
            ("documents", 3),
            ("archives", 1),
        ] {
            let resp = rpc::dispatch_rpc(
                &state,
                RpcRequest::new("attachments.list", serde_json::json!({ "category": cat })),
            )
            .await;
            assert!(resp.error.is_none(), "category={cat} err={:?}", resp.error);
            let items: Vec<plume_protocol::IndexedAttachmentItem> =
                serde_json::from_value(resp.result.unwrap()).unwrap();
            assert_eq!(
                items.len(),
                expected_len,
                "unexpected count for category={cat}: {items:?}"
            );
        }

        // 4. Account filter
        let gmail_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.list",
                serde_json::json!({ "account_id": "gmail" }),
            ),
        )
        .await;
        let gmail_items: Vec<plume_protocol::IndexedAttachmentItem> =
            serde_json::from_value(gmail_resp.result.unwrap()).unwrap();
        assert_eq!(gmail_items.len(), 2);
        assert!(gmail_items.iter().all(|i| i.account_id.as_str() == "gmail"));

        // 5. Query filter ("Stripe")
        let stripe_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("attachments.list", serde_json::json!({ "query": "Stripe" })),
        )
        .await;
        let stripe_items: Vec<plume_protocol::IndexedAttachmentItem> =
            serde_json::from_value(stripe_resp.result.unwrap()).unwrap();
        assert!(!stripe_items.is_empty());
        assert!(
            stripe_items
                .iter()
                .any(|i| i.filename == "Stripe-Receipt-2026-12.pdf")
        );
        assert!(
            stripe_items
                .iter()
                .all(|i| i.message_id.as_str() == "gmail:INBOX:110")
        );

        // 6. Invalid category returns ERR_INVALID_PARAMS
        let bad_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.list",
                serde_json::json!({ "category": "bogus_cat" }),
            ),
        )
        .await;
        let err = bad_resp.error.expect("invalid category must fail");
        assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);

        // 7. attachments.download returns genuine valid binary headers for PDF, PNG, ZIP
        let pdf_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.download",
                serde_json::json!({
                    "message_id": "gmail:INBOX:110",
                    "part_id": "stripe-receipt-pdf"
                }),
            ),
        )
        .await;
        assert!(pdf_resp.error.is_none());
        let pdf_dl: plume_protocol::AttachmentDownloadResult =
            serde_json::from_value(pdf_resp.result.unwrap()).unwrap();
        let pdf_bytes = B64.decode(&pdf_dl.data_base64).unwrap();
        assert!(pdf_bytes.starts_with(b"%PDF-"), "PDF magic header missing");
        assert!(pdf_bytes.ends_with(b"%%EOF\n"), "PDF EOF marker missing");

        let inv_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.download",
                serde_json::json!({
                    "message_id": "work:INBOX:203",
                    "part_id": "cloudops-invoice-pdf"
                }),
            ),
        )
        .await;
        let inv_dl: plume_protocol::AttachmentDownloadResult =
            serde_json::from_value(inv_resp.result.unwrap()).unwrap();
        let inv_bytes = B64.decode(&inv_dl.data_base64).unwrap();
        assert!(inv_bytes.starts_with(b"%PDF-"));

        let png_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.download",
                serde_json::json!({
                    "message_id": "work:INBOX:200",
                    "part_id": "icon-png"
                }),
            ),
        )
        .await;
        let png_dl: plume_protocol::AttachmentDownloadResult =
            serde_json::from_value(png_resp.result.unwrap()).unwrap();
        let png_bytes = B64.decode(&png_dl.data_base64).unwrap();
        assert!(
            png_bytes.starts_with(b"\x89PNG\r\n\x1a\n"),
            "PNG signature missing"
        );
        assert!(
            png_bytes.windows(4).any(|w| w == b"IEND"),
            "PNG IEND missing"
        );

        let zip_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "attachments.download",
                serde_json::json!({
                    "message_id": "gmail:INBOX:110",
                    "part_id": "release-zip"
                }),
            ),
        )
        .await;
        let zip_dl: plume_protocol::AttachmentDownloadResult =
            serde_json::from_value(zip_resp.result.unwrap()).unwrap();
        let zip_bytes = B64.decode(&zip_dl.data_base64).unwrap();
        assert!(
            zip_bytes.starts_with(b"PK\x03\x04"),
            "ZIP local header missing"
        );
        assert!(
            zip_bytes.windows(4).any(|w| w == b"PK\x05\x06"),
            "ZIP EOCD missing"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_daily_briefing_demo_mode_returns_grounded_zh_and_en_sections() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-briefing-demo-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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

        // 1. ZH demo briefing (default window_hours = 48)
        let zh_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.daily_briefing",
                serde_json::json!({ "locale": "zh-Hans" }),
            ),
        )
        .await;
        assert!(
            zh_resp.error.is_none(),
            "zh briefing failed: {:?}",
            zh_resp.error
        );
        let zh: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(zh_resp.result.unwrap()).unwrap();
        assert_eq!(zh.window_hours, 48);
        assert!(zh.analyzed_count > 0);
        assert!(!zh.headline.is_empty());
        assert!(
            zh.sections.iter().any(|s| s.kind
                == plume_protocol::BriefingSectionKind::UrgentReplies
                && s.items
                    .iter()
                    .any(|i| i.message_id.as_str() == "work:INBOX:201")),
            "expected 林知遥 urgent reply in ZH briefing: {:?}",
            zh.sections
        );
        assert!(
            zh.sections.iter().any(|s| s.kind
                == plume_protocol::BriefingSectionKind::BillsAndDeliveries
                && s.items
                    .iter()
                    .any(|i| i.message_id.as_str() == "gmail:INBOX:110")),
            "expected Stripe receipt in ZH bills section: {:?}",
            zh.sections
        );
        assert!(
            zh.sections
                .iter()
                .any(|s| s.kind == plume_protocol::BriefingSectionKind::FollowUps),
            "expected follow_ups section in ZH briefing: {:?}",
            zh.sections
        );
        // Every item message_id must resolve in SQLite via messages.read
        for sec in &zh.sections {
            for item in &sec.items {
                let read_resp = rpc::dispatch_rpc(
                    &state,
                    RpcRequest::new(
                        "messages.read",
                        serde_json::json!({ "message_id": item.message_id.as_str() }),
                    ),
                )
                .await;
                assert!(
                    read_resp.error.is_none(),
                    "briefing cited unreadable message {}: {:?}",
                    item.message_id,
                    read_resp.error
                );
            }
        }

        // 2. EN demo briefing with custom window_hours
        let en_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.daily_briefing",
                serde_json::json!({ "locale": "en", "window_hours": 72 }),
            ),
        )
        .await;
        assert!(
            en_resp.error.is_none(),
            "en briefing failed: {:?}",
            en_resp.error
        );
        let en: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(en_resp.result.unwrap()).unwrap();
        assert_eq!(en.window_hours, 72);
        assert!(en.analyzed_count > 0);
        assert!(!en.sections.is_empty());
        assert!(
            en.sections
                .iter()
                .any(|s| s.title.contains("Urgent") || s.title.contains("Bills"))
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_daily_briefing_real_mode_errors_when_unconfigured_and_caches_when_configured() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-briefing-real-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Unconfigured AI in real mode -> ERR_INVALID_PARAMS with AI_NOT_CONFIGURED prefix
        let err_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
        )
        .await;
        let err = err_resp.error.expect("expected AI_NOT_CONFIGURED error");
        assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);
        assert_eq!(
            err.message,
            "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI."
        );

        // 2. Configure AI pointing at mock server; verify cache hit + force_refresh bypass
        let call_count = Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let call_count_srv = call_count.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            let replies = [
                r#"{"choices":[{"message":{"content":"{\"headline\":\"First briefing\",\"sections\":[{\"kind\":\"urgent_replies\",\"title\":\"Urgent Replies\",\"items\":[{\"message_id\":\"work:INBOX:201\",\"summary\":\"Review HIG checklist\",\"urgency\":\"high\"},{\"message_id\":\"fake:INBOX:999\",\"summary\":\"Ghost\",\"urgency\":\"high\"}]}]}"}}]}"#,
                r#"{"choices":[{"message":{"content":"{\"headline\":\"Refreshed briefing\",\"sections\":[{\"kind\":\"urgent_replies\",\"title\":\"Urgent Replies\",\"items\":[{\"message_id\":\"work:INBOX:201\",\"summary\":\"Refreshed summary\",\"urgency\":\"high\"}]}]}"}}]}"#,
            ];
            for body in replies {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 32768];
                let _ = sock.read(&mut buf).await.unwrap();
                call_count_srv.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        // First call -> hits mock server
        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
        )
        .await;
        assert!(r1.error.is_none(), "r1 failed: {:?}", r1.error);
        let b1: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(r1.result.unwrap()).unwrap();
        assert_eq!(b1.headline, "First briefing");
        assert_eq!(b1.sections[0].items.len(), 1);
        assert_eq!(
            b1.sections[0].items[0].message_id.as_str(),
            "work:INBOX:201"
        );
        assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 1);

        // Second call without force_refresh -> served from ai_cache (server still at 1)
        let r2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
        )
        .await;
        assert!(r2.error.is_none());
        let b2: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(r2.result.unwrap()).unwrap();
        assert_eq!(b2.headline, "First briefing");
        assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 1);

        // Third call with force_refresh: true -> bypasses cache (server at 2)
        let r3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.daily_briefing",
                serde_json::json!({ "locale": "en", "force_refresh": true }),
            ),
        )
        .await;
        assert!(r3.error.is_none(), "r3 failed: {:?}", r3.error);
        let b3: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(r3.result.unwrap()).unwrap();
        assert_eq!(b3.headline, "Refreshed briefing");
        assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 2);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_ask_inbox_demo_mode_answers_zh_and_en_with_verified_citations() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ask-demo-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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

        // 1. Blank question returns ERR_INVALID_PARAMS
        let blank = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.ask_inbox", serde_json::json!({ "question": "   " })),
        )
        .await;
        assert_eq!(
            blank.error.as_ref().map(|e| e.code),
            Some(plume_protocol::ERR_INVALID_PARAMS)
        );

        // 2. ZH question about 林知遥's attachments
        let zh_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.ask_inbox",
                serde_json::json!({
                    "question": "林知遥发了什么附件？",
                    "locale": "zh-Hans"
                }),
            ),
        )
        .await;
        assert!(
            zh_resp.error.is_none(),
            "zh ask_inbox failed: {:?}",
            zh_resp.error
        );
        let zh: plume_protocol::AiAskInboxResult =
            serde_json::from_value(zh_resp.result.unwrap()).unwrap();
        assert!(zh.retrieved_count > 0);
        assert!(
            zh.answer.contains("林知遥") && zh.answer.contains("Plume-HIG-Checklist.txt"),
            "expected grounded ZH answer mentioning 林知遥 & Plume-HIG-Checklist.txt, got: {}",
            zh.answer
        );
        assert!(
            zh.citations
                .iter()
                .any(|c| c.message_id.as_str() == "work:INBOX:201"),
            "expected citation work:INBOX:201, got: {:?}",
            zh.citations
        );
        for cite in &zh.citations {
            let read_resp = rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "messages.read",
                    serde_json::json!({ "message_id": cite.message_id.as_str() }),
                ),
            )
            .await;
            assert!(
                read_resp.error.is_none(),
                "citation unreadable: {:?}",
                read_resp.error
            );
        }

        // 3. EN question about bills/invoices scoped to gmail account
        let en_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.ask_inbox",
                serde_json::json!({
                    "question": "What Stripe receipt or invoice arrived?",
                    "account_id": "gmail",
                    "locale": "en"
                }),
            ),
        )
        .await;
        assert!(
            en_resp.error.is_none(),
            "en ask_inbox failed: {:?}",
            en_resp.error
        );
        let en: plume_protocol::AiAskInboxResult =
            serde_json::from_value(en_resp.result.unwrap()).unwrap();
        assert!(en.retrieved_count > 0);
        assert!(
            en.answer.contains("Stripe") && en.answer.contains("Stripe-Receipt-2026-12.pdf"),
            "expected grounded EN answer mentioning Stripe & Stripe-Receipt-2026-12.pdf, got: {}",
            en.answer
        );
        assert!(
            en.citations
                .iter()
                .any(|c| c.message_id.as_str() == "gmail:INBOX:110")
        );
        assert!(
            en.citations
                .iter()
                .all(|c| c.message_id.as_str().starts_with("gmail:"))
        );

        // 4. Regression (Blocker 1): "林知遥发了什么附件？" MUST cite ONLY 林知遥's emails (201/200),
        // never Stripe (gmail:INBOX:110) or CloudOps Billing (work:INBOX:203).
        let lin_cited_ids: Vec<&str> = zh.citations.iter().map(|c| c.message_id.as_str()).collect();
        assert!(
            !lin_cited_ids.is_empty()
                && lin_cited_ids
                    .iter()
                    .all(|id| *id == "work:INBOX:201" || *id == "work:INBOX:200"),
            "expected ONLY 林知遥 emails (work:INBOX:201 / work:INBOX:200), got: {lin_cited_ids:?}"
        );
        assert!(
            !zh.answer.contains("Stripe") && !zh.answer.contains("CloudOps"),
            "entity query answer must not mention unrelated Stripe/CloudOps: {}",
            zh.answer
        );

        // 5. Regression (Blocker 2): "最近有哪些发票或账单？" MUST find BOTH Stripe receipt and CloudOps invoice
        let bills_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.ask_inbox",
                serde_json::json!({
                    "question": "最近有哪些发票或账单？",
                    "locale": "zh-Hans"
                }),
            ),
        )
        .await;
        assert!(
            bills_resp.error.is_none(),
            "zh bills ask_inbox failed: {:?}",
            bills_resp.error
        );
        let bills: plume_protocol::AiAskInboxResult =
            serde_json::from_value(bills_resp.result.unwrap()).unwrap();
        let bill_ids: Vec<&str> = bills
            .citations
            .iter()
            .map(|c| c.message_id.as_str())
            .collect();
        assert!(
            bill_ids.contains(&"gmail:INBOX:110") && bill_ids.contains(&"work:INBOX:203"),
            "expected BOTH Stripe (gmail:INBOX:110) and CloudOps (work:INBOX:203), got: {bill_ids:?}"
        );
        assert!(
            bills.answer.contains("Stripe-Receipt-2026-12.pdf")
                && bills.answer.contains("CloudOps-Q1-Invoice-2026.pdf"),
            "expected answer to reference both PDFs, got: {}",
            bills.answer
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_ask_inbox_real_mode_errors_when_unconfigured_and_calls_ai_when_configured() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-ask-real-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Unconfigured AI in real mode -> AI_NOT_CONFIGURED
        let err_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.ask_inbox",
                serde_json::json!({ "question": "What did Stripe send?" }),
            ),
        )
        .await;
        let err = err_resp.error.expect("expected AI_NOT_CONFIGURED error");
        assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);
        assert_eq!(
            err.message,
            "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI."
        );

        // 2. Configured AI calls mock HTTP server and strips hallucinated citations
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            let body = r#"{"choices":[{"message":{"content":"{\"answer\":\"Stripe sent your December 2026 receipt for $49.00.\",\"cited_message_ids\":[\"gmail:INBOX:110\",\"ghost:INBOX:999\"]}"}}]}"#;
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 32768];
            let _ = sock.read(&mut buf).await.unwrap();
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        });

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let ok_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "ai.ask_inbox",
                serde_json::json!({
                    "question": "What did Stripe send?",
                    "locale": "en"
                }),
            ),
        )
        .await;
        assert!(
            ok_resp.error.is_none(),
            "real ask_inbox failed: {:?}",
            ok_resp.error
        );
        let res: plume_protocol::AiAskInboxResult =
            serde_json::from_value(ok_resp.result.unwrap()).unwrap();
        assert!(res.answer.contains("$49.00"));
        assert_eq!(res.citations.len(), 1);
        assert_eq!(res.citations[0].message_id.as_str(), "gmail:INBOX:110");
        assert_eq!(res.citations[0].sender_name, "Stripe Billing");

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn ai_daily_briefing_cache_key_invalidates_on_star_or_category_change() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        use tokio::net::TcpListener;

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-briefing-cache-fp-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        let call_count = Arc::new(std::sync::atomic::AtomicUsize::new(0));
        let call_count_srv = call_count.clone();
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        tokio::spawn(async move {
            let replies = [
                r#"{"choices":[{"message":{"content":"{\"headline\":\"Before star change\",\"sections\":[]}"}}]}"#,
                r#"{"choices":[{"message":{"content":"{\"headline\":\"After star change\",\"sections\":[]}"}}]}"#,
                r#"{"choices":[{"message":{"content":"{\"headline\":\"After category change\",\"sections\":[]}"}}]}"#,
            ];
            for body in replies {
                let (mut sock, _) = listener.accept().await.unwrap();
                let mut buf = [0u8; 32768];
                let _ = sock.read(&mut buf).await.unwrap();
                call_count_srv.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                let resp = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                sock.write_all(resp.as_bytes()).await.unwrap();
            }
        });

        let mut settings = state.store.get_settings().await.unwrap();
        settings.ai.enabled = true;
        settings.ai.base_url = format!("http://{addr}/v1");
        settings.ai.model = "gpt-4o-mini".to_owned();
        settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
        state.store.save_settings(settings).await.unwrap();

        let r1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
        )
        .await;
        assert!(r1.error.is_none());
        assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 1);

        // Toggle starred on work:INBOX:201 -> MUST invalidate cache key!
        state
            .store
            .set_message_flags(
                plume_core::MessageId::new("work:INBOX:201"),
                plume_core::MessageFlagsUpdate {
                    starred: Some(false),
                    ..Default::default()
                },
            )
            .await
            .unwrap();

        let r2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
        )
        .await;
        assert!(r2.error.is_none());
        let b2: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(r2.result.unwrap()).unwrap();
        assert_eq!(b2.headline, "After star change");
        assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 2);

        // Change category on work:INBOX:201 -> MUST also invalidate cache key!
        state
            .store
            .set_message_category(
                plume_core::MessageId::new("work:INBOX:201"),
                plume_core::MailCategory::Updates,
                "manual".to_owned(),
                false,
                0,
            )
            .await
            .unwrap();

        let r3 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.daily_briefing", serde_json::json!({ "locale": "en" })),
        )
        .await;
        assert!(r3.error.is_none());
        let b3: plume_protocol::AiDailyBriefingResult =
            serde_json::from_value(r3.result.unwrap()).unwrap();
        assert_eq!(b3.headline, "After category change");
        assert_eq!(call_count.load(std::sync::atomic::Ordering::SeqCst), 3);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_mode_rpc_saved_searches_templates_and_sender_profile() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-new-features-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        // Idempotent re-seed must not duplicate rows
        demo::seed_demo_data(&store).await.unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        // 1. Saved searches: seeded 2 demo views, upsert new, delete
        let list_ss = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("saved_searches.list", serde_json::json!({})),
        )
        .await;
        assert!(list_ss.error.is_none());
        let views: Vec<plume_core::SavedSearch> =
            serde_json::from_value(list_ss.result.unwrap()).unwrap();
        assert_eq!(views.len(), 2);
        assert_eq!(views[0].name, "账单与发票");
        assert_eq!(views[0].query, "has:attachment category:updates");
        assert_eq!(views[1].name, "VIP 未读");
        assert_eq!(views[1].query, "is:vip is:unread");

        let upsert_ss = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "saved_searches.upsert",
                serde_json::json!({
                    "saved_search": {
                        "id": "",
                        "name": "GitHub Alerts",
                        "query": "from:github.com",
                        "icon": "",
                        "color": "",
                        "position": 5
                    }
                }),
            ),
        )
        .await;
        assert!(upsert_ss.error.is_none());
        let created_ss: plume_core::SavedSearch =
            serde_json::from_value(upsert_ss.result.unwrap()).unwrap();
        assert!(!created_ss.id.is_empty());
        assert_eq!(created_ss.icon, "bookmark.fill");
        assert_eq!(created_ss.color, "indigo");

        let del_ss = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "saved_searches.delete",
                serde_json::json!({ "id": created_ss.id }),
            ),
        )
        .await;
        assert!(del_ss.error.is_none());
        assert_eq!(del_ss.result.unwrap()["deleted"], true);

        // 2. Reply templates: seeded 3 demo templates, upsert, record_use, delete
        let list_tpl = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("templates.list", serde_json::json!({})),
        )
        .await;
        assert!(list_tpl.error.is_none());
        let templates: Vec<plume_core::ReplyTemplate> =
            serde_json::from_value(list_tpl.result.unwrap()).unwrap();
        assert_eq!(templates.len(), 3);
        assert!(templates.iter().any(|t| t.shortcut == "ack"));
        assert!(templates.iter().any(|t| t.shortcut == "meet"));
        assert!(templates.iter().any(|t| t.shortcut == "thx"));

        let upsert_tpl = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "templates.upsert",
                serde_json::json!({
                    "template": {
                        "id": "",
                        "title": "Follow-up Ping",
                        "shortcut": "/PING",
                        "body": "Hi {{sender_name}}, just checking in on {{subject}}."
                    }
                }),
            ),
        )
        .await;
        assert!(upsert_tpl.error.is_none());
        let created_tpl: plume_core::ReplyTemplate =
            serde_json::from_value(upsert_tpl.result.unwrap()).unwrap();
        assert_eq!(created_tpl.shortcut, "ping");
        assert_eq!(created_tpl.usage_count, 0);

        let used_tpl_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "templates.record_use",
                serde_json::json!({ "id": created_tpl.id }),
            ),
        )
        .await;
        assert!(used_tpl_resp.error.is_none());
        let used_tpl: plume_core::ReplyTemplate =
            serde_json::from_value(used_tpl_resp.result.unwrap()).unwrap();
        assert_eq!(used_tpl.usage_count, 1);

        let del_tpl = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "templates.delete",
                serde_json::json!({ "id": created_tpl.id }),
            ),
        )
        .await;
        assert!(del_tpl.error.is_none());
        assert_eq!(del_tpl.result.unwrap()["deleted"], true);

        // 3. Sender profile: 林知遥 (zhiyao.lin@studio.example.com) has 2 demo messages, VIP=true, 3 attachments
        let prof_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "senders.profile",
                serde_json::json!({
                    "sender_addr": "Zhiyao.Lin@Studio.Example.com",
                    "recent_limit": 5
                }),
            ),
        )
        .await;
        assert!(prof_resp.error.is_none());
        let profile: plume_core::SenderProfile =
            serde_json::from_value(prof_resp.result.unwrap()).unwrap();
        assert_eq!(profile.sender_addr, "zhiyao.lin@studio.example.com");
        assert_eq!(profile.sender_name.as_deref(), Some("林知遥"));
        assert!(profile.total_messages >= 2);
        assert!(profile.unread_messages >= 1);
        assert!(profile.attachment_count >= 3);
        assert!(profile.is_vip);
        assert!(!profile.is_trusted_remote);
        assert!(profile.first_seen_ts.is_some());
        assert!(profile.last_seen_ts.is_some());
        assert!(!profile.recent_messages.is_empty());

        // Trust sender and verify is_trusted_remote flips to true
        let _ = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "privacy.trust_sender",
                serde_json::json!({ "sender_address": "zhiyao.lin@studio.example.com" }),
            ),
        )
        .await;
        let prof_trusted: plume_core::SenderProfile = serde_json::from_value(
            rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "senders.profile",
                    serde_json::json!({ "sender_addr": "zhiyao.lin@studio.example.com" }),
                ),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();
        assert!(prof_trusted.is_trusted_remote);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn demo_mode_rpc_labels_and_calendar_invites() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-labels-cal-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        // Idempotent re-seed must not duplicate labels
        demo::seed_demo_data(&store).await.unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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

        // 1. labels.list returns 4 seeded demo labels
        let list_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("labels.list", serde_json::json!({})),
        )
        .await;
        assert!(list_resp.error.is_none());
        let labels: Vec<plume_core::MailLabel> =
            serde_json::from_value(list_resp.result.unwrap()).unwrap();
        assert_eq!(labels.len(), 4);
        assert!(
            labels
                .iter()
                .any(|l| l.id == "demo-label-project" && l.name == "重要项目")
        );
        assert!(
            labels
                .iter()
                .any(|l| l.id == "demo-label-followup" && l.name == "待办跟进")
        );
        assert!(
            labels
                .iter()
                .any(|l| l.id == "demo-label-finance" && l.name == "财务报销")
        );
        assert!(
            labels
                .iter()
                .any(|l| l.id == "demo-label-client" && l.name == "客户沟通")
        );

        // 2. labels.upsert creates a new label, then updates it
        let upsert_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "labels.upsert",
                serde_json::json!({
                    "label": {
                        "id": "custom-release",
                        "name": "发布清单",
                        "color": "purple",
                        "position": 4
                    }
                }),
            ),
        )
        .await;
        assert!(
            upsert_resp.error.is_none(),
            "upsert err: {:?}",
            upsert_resp.error
        );
        let created_lbl: plume_core::MailLabel =
            serde_json::from_value(upsert_resp.result.unwrap()).unwrap();
        assert_eq!(created_lbl.id, "custom-release");
        assert_eq!(created_lbl.name, "发布清单");
        assert_eq!(created_lbl.color, "purple");

        // 3. messages.set_labels attaches custom-release to gmail:INBOX:101
        let set_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.set_labels",
                serde_json::json!({
                    "message_id": "gmail:INBOX:101",
                    "label_ids": ["custom-release", "demo-label-project"]
                }),
            ),
        )
        .await;
        assert!(
            set_resp.error.is_none(),
            "set_labels err: {:?}",
            set_resp.error
        );
        let attached: Vec<plume_core::MailLabel> =
            serde_json::from_value(set_resp.result.unwrap()).unwrap();
        assert_eq!(attached.len(), 2);

        // 4. messages.batch_set_labels adds custom-release to work:INBOX:206 and removes demo-label-project from gmail:INBOX:101
        let batch_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.batch_set_labels",
                serde_json::json!({
                    "message_ids": ["gmail:INBOX:101", "work:INBOX:206"],
                    "add_label_ids": ["custom-release"],
                    "remove_label_ids": ["demo-label-project"]
                }),
            ),
        )
        .await;
        assert!(
            batch_resp.error.is_none(),
            "batch err: {:?}",
            batch_resp.error
        );
        assert_eq!(batch_resp.result.unwrap()["updated"], 2);

        // 5. messages.list with label_id filters to exact messages
        let list_by_lbl = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.list",
                serde_json::json!({
                    "label_id": "custom-release",
                    "limit": 20
                }),
            ),
        )
        .await;
        assert!(list_by_lbl.error.is_none());
        let lbl_msgs: Vec<plume_core::MessageSummary> =
            serde_json::from_value(list_by_lbl.result.unwrap()).unwrap();
        let lbl_msg_ids: HashSet<&str> = lbl_msgs.iter().map(|m| m.id.as_str()).collect();
        assert_eq!(lbl_msg_ids.len(), 2);
        assert!(lbl_msg_ids.contains("gmail:INBOX:101"));
        assert!(lbl_msg_ids.contains("work:INBOX:206"));

        // 6. messages.search with label: operator works by name and by id
        let search_by_name = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.search",
                serde_json::json!({
                    "query": "label:发布清单",
                    "limit": 20
                }),
            ),
        )
        .await;
        assert!(search_by_name.error.is_none());
        let search_msgs: Vec<plume_core::MessageSummary> =
            serde_json::from_value(search_by_name.result.unwrap()).unwrap();
        assert_eq!(search_msgs.len(), 2);

        // Also verify summary_matches_structured_query enforces label: filter
        let q_lbl_match = plume_core::parse_search_query("label:发布清单");
        assert!(rpc::summary_matches_structured_query(
            &search_msgs[0],
            &q_lbl_match,
            None
        ));
        let q_lbl_miss = plume_core::parse_search_query("label:财务报销");
        assert!(!rpc::summary_matches_structured_query(
            &search_msgs[0],
            &q_lbl_miss,
            None
        ));

        // 7. labels.delete removes custom-release
        let del_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "labels.delete",
                serde_json::json!({ "id": "custom-release" }),
            ),
        )
        .await;
        assert!(del_resp.error.is_none());
        assert_eq!(del_resp.result.unwrap()["deleted"], true);

        // 8. messages.read on seeded demo calendar invite (work:INBOX:207) populates calendar_invites
        let cal_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.read",
                serde_json::json!({ "message_id": "work:INBOX:207" }),
            ),
        )
        .await;
        assert!(
            cal_resp.error.is_none(),
            "cal read err: {:?}",
            cal_resp.error
        );
        let cal_detail: plume_core::MessageDetail =
            serde_json::from_value(cal_resp.result.unwrap()).unwrap();
        assert_eq!(cal_detail.calendar_invites.len(), 1);
        let inv = &cal_detail.calendar_invites[0];
        assert_eq!(inv.uid, "demo-q1-arch-review-2026@studio.example.com");
        assert_eq!(inv.summary, "Q1 产品架构评审会 / Q1 Architecture Review");
        assert_eq!(
            inv.conference_url.as_deref(),
            Some("https://zoom.us/j/98765432100")
        );
        assert_eq!(inv.organizer_name.as_deref(), Some("Lin Zhiyao"));
        assert_eq!(
            inv.organizer_email.as_deref(),
            Some("zhiyao.lin@studio.example.com")
        );
        assert_eq!(inv.attendees.len(), 3);
        assert_eq!(inv.rrule.as_deref(), Some("FREQ=WEEKLY;BYDAY=TH"));
        assert!(inv.start_ts.is_some());
        assert!(inv.end_ts.is_some());
        assert_eq!(cal_detail.summary.labels.len(), 2);

        // 9. messages.read on a normal non-calendar email returns empty calendar_invites
        let normal_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.read",
                serde_json::json!({ "message_id": "gmail:INBOX:101" }),
            ),
        )
        .await;
        assert!(normal_resp.error.is_none());
        let normal_detail: plume_core::MessageDetail =
            serde_json::from_value(normal_resp.result.unwrap()).unwrap();
        assert!(normal_detail.calendar_invites.is_empty());

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn thread_mute_rpc_search_and_demo_incoming_suppression() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-mute-rpc-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume-demo.db")).unwrap();
        demo::seed_demo_data(&store).await.unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, mut events_rx) = broadcast::channel(64);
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

        let target_msg = state
            .store
            .get_message_summary(MessageId::new("gmail:INBOX:101"))
            .await
            .unwrap();
        let thread_id = target_msg.thread_id.clone();

        // 1. Mute thread via RPC
        let mute_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "threads.set_muted",
                serde_json::json!({
                    "thread_id": thread_id,
                    "muted": true
                }),
            ),
        )
        .await;
        assert!(mute_resp.error.is_none(), "mute err: {:?}", mute_resp.error);
        let mute_val = mute_resp.result.unwrap();
        assert_eq!(mute_val["thread_id"], thread_id);
        assert_eq!(mute_val["muted"], true);

        // 2. threads.list_muted includes the muted thread
        let list_muted_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("threads.list_muted", serde_json::json!({})),
        )
        .await;
        assert!(list_muted_resp.error.is_none());
        let muted_ids: Vec<String> =
            serde_json::from_value(list_muted_resp.result.unwrap()).unwrap();
        assert!(muted_ids.contains(&thread_id));

        // 3. messages.list hydrates is_muted = true and marks thread messages read
        let list_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("messages.list", serde_json::json!({ "limit": 50 })),
        )
        .await;
        assert!(list_resp.error.is_none());
        let listed: Vec<plume_core::MessageSummary> =
            serde_json::from_value(list_resp.result.unwrap()).unwrap();
        let thread_msgs: Vec<&plume_core::MessageSummary> =
            listed.iter().filter(|m| m.thread_id == thread_id).collect();
        assert!(!thread_msgs.is_empty());
        assert!(thread_msgs.iter().all(|m| m.is_muted && m.is_read));

        // 4. messages.search("is:muted") matches only the muted thread
        let search_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "messages.search",
                serde_json::json!({ "query": "is:muted", "limit": 20 }),
            ),
        )
        .await;
        assert!(search_resp.error.is_none());
        let found: Vec<plume_core::MessageSummary> =
            serde_json::from_value(search_resp.result.unwrap()).unwrap();
        assert!(!found.is_empty());
        assert!(found.iter().all(|m| m.thread_id == thread_id && m.is_muted));

        // 5. demo.simulate_incoming onto the muted thread forces is_read = true and suppresses DaemonEvent::NewMessage
        while events_rx.try_recv().is_ok() {}
        let sim_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "demo.simulate_incoming",
                serde_json::json!({
                    "from_name": "Noisy Bot",
                    "from_address": "noisy@example.com",
                    "subject": "Re: Noisy muted thread",
                    "body": "Another reply on a muted thread",
                    "thread_id": thread_id
                }),
            ),
        )
        .await;
        assert!(sim_resp.error.is_none(), "sim err: {:?}", sim_resp.error);
        let new_msg_id = sim_resp.result.unwrap()["message_id"]
            .as_str()
            .unwrap()
            .to_owned();
        let incoming = state
            .store
            .get_message_summary(MessageId::new(new_msg_id))
            .await
            .unwrap();
        assert_eq!(incoming.thread_id, thread_id);
        assert!(
            incoming.is_read,
            "incoming message on muted thread must be marked read"
        );
        assert!(
            incoming.is_muted,
            "incoming message on muted thread must hydrate is_muted"
        );

        let mut emitted_new_message = false;
        while let Ok(ev) = events_rx.try_recv() {
            if matches!(ev, plume_protocol::DaemonEvent::NewMessage { .. }) {
                emitted_new_message = true;
            }
        }
        assert!(
            !emitted_new_message,
            "muted thread must suppress DaemonEvent::NewMessage"
        );

        // 6. Unmute thread clears muted state
        let unmute_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "threads.set_muted",
                serde_json::json!({
                    "thread_id": thread_id,
                    "muted": false
                }),
            ),
        )
        .await;
        assert!(unmute_resp.error.is_none());
        let list_muted_after: Vec<String> = serde_json::from_value(
            rpc::dispatch_rpc(
                &state,
                RpcRequest::new("threads.list_muted", serde_json::json!({})),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();
        assert!(list_muted_after.is_empty());

        let search_after: Vec<plume_core::MessageSummary> = serde_json::from_value(
            rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "messages.search",
                    serde_json::json!({ "query": "is:muted", "limit": 20 }),
                ),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();
        assert!(search_after.is_empty());

        let refreshed = state
            .store
            .get_message_summary(MessageId::new("gmail:INBOX:101"))
            .await
            .unwrap();
        assert!(!refreshed.is_muted);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sync_folder_inbound_remote_labels_merges_additively_and_suppresses_muted_thread() {
        struct StubSyncBackend {
            delta: plume_core::SyncDelta,
        }

        #[async_trait::async_trait]
        impl plume_core::MailBackend for StubSyncBackend {
            async fn list_folders(&self) -> plume_core::Result<Vec<plume_core::FolderInfo>> {
                Ok(vec![])
            }
            async fn sync_folder(
                &self,
                _folder: &plume_core::FolderPath,
                _since_uid: Option<u32>,
                _limit: usize,
            ) -> plume_core::Result<plume_core::SyncDelta> {
                Ok(self.delta.clone())
            }
            async fn fetch_message(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
            ) -> plume_core::Result<plume_core::FetchedMessage> {
                Err(plume_core::CoreError::NotFound("unused".into()))
            }
            async fn fetch_attachment(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
                _part_id: &str,
            ) -> plume_core::Result<(plume_core::AttachmentMeta, Vec<u8>)> {
                Err(plume_core::CoreError::NotFound("unused".into()))
            }
            async fn search_remote(
                &self,
                _folder: &plume_core::FolderPath,
                _query: &str,
                _limit: usize,
            ) -> plume_core::Result<Vec<plume_core::MessageUid>> {
                Ok(vec![])
            }
            async fn set_flags(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
                _flags: plume_core::MessageFlagsUpdate,
            ) -> plume_core::Result<()> {
                Ok(())
            }
            async fn move_message(
                &self,
                _from_folder: &plume_core::FolderPath,
                _to_folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
            ) -> plume_core::Result<()> {
                Ok(())
            }
            async fn delete_message(
                &self,
                _folder: &plume_core::FolderPath,
                _uid: plume_core::MessageUid,
            ) -> plume_core::Result<()> {
                Ok(())
            }
            async fn save_draft(
                &self,
                _draft: &plume_core::DraftRequest,
            ) -> plume_core::Result<plume_core::MessageUid> {
                Ok(plume_core::MessageUid(1))
            }
        }

        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-sync-labels-mute-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let store = Store::open(&dir.join("plume.db")).unwrap();
        let now = time::OffsetDateTime::now_utc().unix_timestamp();

        let acct_id = AccountId::new("work");
        store
            .upsert_account(plume_core::AccountConfig {
                id: acct_id.clone(),
                display_name: "Work".to_owned(),
                email: plume_core::EmailAddress::new(None, "me@work.example"),
                color: plume_core::AccountColor::Blue,
                protocol: plume_core::AccountProtocol::ImapSmtp,
                enabled: true,
                proxy: None,
                sync_on_start: true,
                imap: None,
                smtp: None,
                jmap_session_url: None,
                oauth: None,
                secret: None,
                signature: None,
            })
            .await
            .unwrap();
        store
            .upsert_folders(
                acct_id.clone(),
                vec![plume_core::FolderInfo {
                    account_id: acct_id.clone(),
                    path: plume_core::FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: plume_core::SpecialUse::Inbox,
                    unread_count: 0,
                    total_count: 0,
                }],
            )
            .await
            .unwrap();
        store
            .update_folder_sync_cursor(
                acct_id.clone(),
                plume_core::FolderPath::new("INBOX"),
                Some(1),
                20,
            )
            .await
            .unwrap();

        // Pre-seed a local label on UID 22 to verify inbound remote label merge is strictly additive
        let local_label = store
            .ensure_label_by_name("LocalOnly".to_owned(), now)
            .await
            .unwrap();
        store
            .upsert_message(plume_store::UpsertMessageInput {
                id: MessageId::new("work:INBOX:22"),
                account_id: acct_id.clone(),
                folder_path: plume_core::FolderPath::new("INBOX"),
                uid: plume_core::MessageUid(22),
                message_id_header: Some("<normal-22@example.com>".to_owned()),
                thread_id: "<normal-22@example.com>".to_owned(),
                in_reply_to: None,
                references: vec![],
                subject: "Existing local message".to_owned(),
                from_name: Some("Alice".to_owned()),
                from_addr: "alice@example.com".to_owned(),
                to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                cc: vec![],
                date_ts: now - 120,
                snippet: "existing".to_owned(),
                text_body: "existing".to_owned(),
                html_body: None,
                attachments: vec![],
                is_read: false,
                is_starred: false,
                is_draft: false,
                needs_reply: false,
                snooze_until_ts: None,
                follow_up_at_ts: None,
                otp_code: None,
                otp_service: None,
                is_automated: false,
                list_unsubscribe_url: None,
                list_unsubscribe_mailto: None,
                list_unsubscribe_post: false,
                authentication_results: None,
                reply_to: None,
                raw_size: 256,
            })
            .await
            .unwrap();
        store
            .set_message_labels(
                MessageId::new("work:INBOX:22"),
                vec![local_label.id.clone()],
                now,
            )
            .await
            .unwrap();

        // Mute thread "<muted-thread@example.com>" before sync
        store
            .set_thread_muted("<muted-thread@example.com>".to_owned(), true, now)
            .await
            .unwrap();

        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, mut events_rx) = broadcast::channel(64);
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
                demo_mode: false,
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

        let backend = StubSyncBackend {
            delta: plume_core::SyncDelta {
                uid_validity: Some(1),
                highest_uid: Some(22),
                messages: vec![
                    plume_core::FetchedMessage {
                        uid: plume_core::MessageUid(21),
                        message_id_header: Some("<muted-21@example.com>".to_owned()),
                        in_reply_to: Some("<muted-thread@example.com>".to_owned()),
                        references: vec!["<muted-thread@example.com>".to_owned()],
                        subject: "Reply on muted thread".to_owned(),
                        from: plume_core::EmailAddress::new(
                            Some("Bob".to_owned()),
                            "bob@example.com",
                        ),
                        to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                        cc: vec![],
                        date_ts: now,
                        snippet: "muted reply".to_owned(),
                        text_body: "muted reply".to_owned(),
                        html_body: None,
                        is_read: false,
                        is_starred: false,
                        is_draft: false,
                        is_automated: false,
                        list_unsubscribe: None,
                        list_unsubscribe_post: None,
                        authentication_results: None,
                        reply_to: None,
                        attachments: vec![],
                        raw_size: 256,
                        remote_labels: vec!["Q4 Launch".to_owned(), "重要项目".to_owned()],
                    },
                    plume_core::FetchedMessage {
                        uid: plume_core::MessageUid(22),
                        message_id_header: Some("<normal-22@example.com>".to_owned()),
                        in_reply_to: None,
                        references: vec![],
                        subject: "Existing local message".to_owned(),
                        from: plume_core::EmailAddress::new(
                            Some("Alice".to_owned()),
                            "alice@example.com",
                        ),
                        to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
                        cc: vec![],
                        date_ts: now - 120,
                        snippet: "existing".to_owned(),
                        text_body: "existing".to_owned(),
                        html_body: None,
                        is_read: false,
                        is_starred: false,
                        is_draft: false,
                        is_automated: false,
                        list_unsubscribe: None,
                        list_unsubscribe_post: None,
                        authentication_results: None,
                        reply_to: None,
                        attachments: vec![],
                        raw_size: 256,
                        remote_labels: vec!["RemoteTag".to_owned()],
                    },
                ],
            },
        };

        let synced = rpc::sync_folder_with_backend(
            &state,
            &backend,
            &acct_id,
            &plume_core::FolderPath::new("INBOX"),
            plume_core::SpecialUse::Inbox,
            50,
        )
        .await
        .unwrap();
        assert_eq!(synced, 2);

        // UID 21: muted thread -> forced read + is_muted + remote labels imported
        let m21 = state
            .store
            .get_message_summary(MessageId::new("work:INBOX:21"))
            .await
            .unwrap();
        assert!(m21.is_read, "muted thread reply must be stored as read");
        assert!(m21.is_muted, "muted thread reply must hydrate is_muted");
        let m21_label_names: HashSet<&str> = m21.labels.iter().map(|l| l.name.as_str()).collect();
        assert!(m21_label_names.contains("Q4 Launch"));
        assert!(m21_label_names.contains("重要项目"));

        // UID 22: existing LocalOnly label preserved AND RemoteTag merged additively
        let m22 = state
            .store
            .get_message_summary(MessageId::new("work:INBOX:22"))
            .await
            .unwrap();
        let m22_label_names: HashSet<&str> = m22.labels.iter().map(|l| l.name.as_str()).collect();
        assert!(
            m22_label_names.contains("LocalOnly"),
            "additive merge must preserve existing local labels"
        );
        assert!(
            m22_label_names.contains("RemoteTag"),
            "additive merge must attach inbound remote labels"
        );

        // No NewMessage notification emitted for muted UID 21
        let mut notified_ids = Vec::new();
        while let Ok(ev) = events_rx.try_recv() {
            if let plume_protocol::DaemonEvent::NewMessage { message } = ev {
                notified_ids.push(message.id.0);
            }
        }
        assert!(
            !notified_ids.iter().any(|id| id == "work:INBOX:21"),
            "muted thread must not emit DaemonEvent::NewMessage: {notified_ids:?}"
        );

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sync_health_and_storage_rpcs_work_end_to_end_in_demo_and_real_modes() {
        // 1. Demo mode RPC roundtrip
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-diag-demo-{short}"));
        let uploads_dir = dir.join("uploads");
        let cache_dir = dir.join("attachment-cache");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        std::fs::create_dir_all(&cache_dir).unwrap();

        let db_path = dir.join("plume-demo.db");
        let store = Store::open(&db_path).unwrap();
        demo::seed_demo_data(&store).await.unwrap();
        demo::seed_demo_attachment_cache(&cache_dir);
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(64);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);

        let demo_state = Arc::new(DaemonState {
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

        // sync.health returns demo accounts including IDLE and Backoff
        let health_resp = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new("sync.health", serde_json::json!({})),
        )
        .await;
        assert!(health_resp.error.is_none());
        let report: plume_core::SyncHealthReport =
            serde_json::from_value(health_resp.result.unwrap()).unwrap();
        assert_eq!(report.accounts.len(), 3);
        assert!(
            report
                .accounts
                .iter()
                .any(|a| a.state == SyncHealthState::Idle && a.idle_active)
        );
        assert!(
            report
                .accounts
                .iter()
                .any(|a| a.state == SyncHealthState::Backoff && a.last_error.is_some())
        );

        // Retrying the backing-off demo account recovers it to Healthy
        let retry_resp = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "accounts.sync_now",
                serde_json::json!({ "account_id": "icloud" }),
            ),
        )
        .await;
        assert!(retry_resp.error.is_none());
        let health_after_retry: plume_core::SyncHealthReport = serde_json::from_value(
            rpc::dispatch_rpc(
                &demo_state,
                RpcRequest::new("sync.health", serde_json::json!({})),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();
        let icloud = health_after_retry
            .accounts
            .iter()
            .find(|a| a.account_id.as_str() == "icloud")
            .unwrap();
        assert_eq!(icloud.state, SyncHealthState::Healthy);
        assert_eq!(icloud.consecutive_errors, 0);

        // storage.stats reports DB, bodies, attachments, and AI cache
        let stats_resp = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new("storage.stats", serde_json::json!({})),
        )
        .await;
        assert!(stats_resp.error.is_none());
        let stats: plume_core::StorageBreakdown =
            serde_json::from_value(stats_resp.result.unwrap()).unwrap();
        assert!(stats.db_bytes > 0);
        assert!(stats.cached_attachment_count >= 2);
        assert!(stats.cached_attachment_bytes > 0);
        assert!(stats.ai_cache_count >= 1);

        // storage.prune_cache prunes >30d attachments and preserves attachment metadata
        let prune_resp = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "storage.prune_cache",
                serde_json::json!({ "older_than_days": 30, "include_ai_cache": true }),
            ),
        )
        .await;
        assert!(prune_resp.error.is_none());
        let prune: plume_core::CachePruneResult =
            serde_json::from_value(prune_resp.result.unwrap()).unwrap();
        assert!(prune.pruned_attachments >= 1);
        assert!(prune.reclaimed_attachment_bytes > 0);
        assert!(prune.cleared_ai_entries >= 1);
        assert_eq!(
            prune.total_reclaimed_bytes,
            prune.reclaimed_attachment_bytes + prune.reclaimed_ai_bytes
        );

        // storage.vacuum compacts cleanly
        let vac_resp = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new("storage.vacuum", serde_json::json!({})),
        )
        .await;
        assert!(vac_resp.error.is_none());
        let vac: plume_core::VacuumResult =
            serde_json::from_value(vac_resp.result.unwrap()).unwrap();
        assert!(vac.before_bytes > 0);
        assert!(vac.after_bytes > 0);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn sync_health_recovery_clears_stale_db_error_and_prevents_map_leaks() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-health-reg-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();

        let store = Store::open(&dir.join("plume.db")).unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(32);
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
                demo_mode: false,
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

        // 1. Seed a real account with a stale SQLite last_error
        let acct_id = AccountId::new("work-main");
        let upsert_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.upsert",
                serde_json::json!({
                    "config": {
                        "id": "work-main",
                        "display_name": "Work",
                        "email": { "name": "Work", "address": "work@example.com" },
                        "color": "blue",
                        "protocol": "imap_smtp",
                        "enabled": true,
                        "sync_on_start": false,
                        "imap": { "host": "imap.example.com", "port": 993, "tls": true, "starttls": false, "username": "work@example.com", "use_xoauth2": false },
                        "smtp": { "host": "smtp.example.com", "port": 465, "tls": true, "starttls": false, "username": "work@example.com", "use_xoauth2": false }
                    }
                }),
            ),
        )
        .await;
        assert!(upsert_resp.error.is_none());

        state
            .store
            .set_account_state(
                acct_id.clone(),
                plume_core::AccountSyncState::Error,
                None,
                Some("stale sqlite timeout".to_owned()),
            )
            .await
            .unwrap();

        // 2. Live recovery to Healthy or Idle must NOT leak stale SQLite last_error
        state.record_sync_success(&acct_id, 1_767_100_000);
        let healthy_report: plume_core::SyncHealthReport = serde_json::from_value(
            rpc::dispatch_rpc(
                &state,
                RpcRequest::new("sync.health", serde_json::json!({})),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();
        let entry = healthy_report
            .accounts
            .iter()
            .find(|a| a.account_id == acct_id)
            .unwrap();
        assert_eq!(entry.state, SyncHealthState::Healthy);
        assert_eq!(entry.last_error, None);

        state.record_sync_idle(&acct_id);
        let idle_report: plume_core::SyncHealthReport = serde_json::from_value(
            rpc::dispatch_rpc(
                &state,
                RpcRequest::new("sync.health", serde_json::json!({})),
            )
            .await
            .result
            .unwrap(),
        )
        .unwrap();
        let entry = idle_report
            .accounts
            .iter()
            .find(|a| a.account_id == acct_id)
            .unwrap();
        assert_eq!(entry.state, SyncHealthState::Idle);
        assert_eq!(entry.last_error, None);

        // 3. Unknown account_id in accounts.sync_now returns error and does NOT leak into sync_health
        let unknown_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.sync_now",
                serde_json::json!({ "account_id": "nonexistent-acct" }),
            ),
        )
        .await;
        assert!(unknown_resp.error.is_some());
        assert!(
            !state
                .sync_health_snapshot()
                .contains_key(&AccountId::new("nonexistent-acct"))
        );

        // 4. accounts.delete removes telemetry entry from sync_health
        assert!(state.sync_health_snapshot().contains_key(&acct_id));
        let del_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "accounts.delete",
                serde_json::json!({ "account_id": "work-main" }),
            ),
        )
        .await;
        assert!(del_resp.error.is_none());
        assert!(!state.sync_health_snapshot().contains_key(&acct_id));

        // 5. storage.prune_cache rejects contradictory flags with ERR_INVALID_PARAMS
        let bad_prune_1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "storage.prune_cache",
                serde_json::json!({ "ai_cache_only": true, "include_ai_cache": false }),
            ),
        )
        .await;
        assert_eq!(
            bad_prune_1.error.as_ref().map(|e| e.code),
            Some(plume_protocol::ERR_INVALID_PARAMS)
        );

        let bad_prune_2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "storage.prune_cache",
                serde_json::json!({ "ai_cache_only": true, "older_than_days": 30 }),
            ),
        )
        .await;
        assert_eq!(
            bad_prune_2.error.as_ref().map(|e| e.code),
            Some(plume_protocol::ERR_INVALID_PARAMS)
        );

        // 6. Attachment cache account_id path segment sanitization
        assert_eq!(
            rpc::sanitize_cache_path_segment("work-main"),
            Some("work-main")
        );
        assert_eq!(
            rpc::sanitize_cache_path_segment("user@example.com"),
            Some("user@example.com")
        );
        assert_eq!(rpc::sanitize_cache_path_segment(""), None);
        assert_eq!(rpc::sanitize_cache_path_segment("."), None);
        assert_eq!(rpc::sanitize_cache_path_segment(".."), None);
        assert_eq!(rpc::sanitize_cache_path_segment("../escape"), None);
        assert_eq!(rpc::sanitize_cache_path_segment("a/b"), None);
        assert_eq!(rpc::sanitize_cache_path_segment("a\\b"), None);
        assert_eq!(rpc::sanitize_cache_path_segment("bad\0id"), None);
        assert_eq!(rpc::sanitize_cache_path_segment("bad\nid"), None);

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn disabled_account_always_reports_disabled_in_demo_and_real_modes() {
        for demo_mode in [true, false] {
            let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
            let dir = PathBuf::from(format!("/tmp/plume-health-disabled-{demo_mode}-{short}"));
            let uploads_dir = dir.join("uploads");
            std::fs::create_dir_all(&uploads_dir).unwrap();

            let store = Store::open(&dir.join("plume.db")).unwrap();
            let vault = Vault::open_in_dir(&dir).unwrap();
            let (events_tx, _) = broadcast::channel(32);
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
                    demo_mode,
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

            // Insert two disabled accounts: one with built-in demo id ("gmail") and one custom id
            for (id, email) in [
                ("gmail", "disabled-gmail@example.com"),
                ("archived-work", "archived@example.com"),
            ] {
                let upsert_resp = rpc::dispatch_rpc(
                    &state,
                    RpcRequest::new(
                        "accounts.upsert",
                        serde_json::json!({
                            "config": {
                                "id": id,
                                "display_name": id,
                                "email": { "name": id, "address": email },
                                "color": "blue",
                                "protocol": "imap_smtp",
                                "enabled": false,
                                "sync_on_start": false,
                                "imap": { "host": "imap.example.com", "port": 993, "tls": true, "starttls": false, "username": email, "use_xoauth2": false },
                                "smtp": { "host": "smtp.example.com", "port": 465, "tls": true, "starttls": false, "username": email, "use_xoauth2": false }
                            }
                        }),
                    ),
                )
                .await;
                assert!(upsert_resp.error.is_none());
            }

            // Seed historical telemetry (Healthy/Idle and Backoff) for the disabled accounts
            let gmail_id = AccountId::new("gmail");
            let archived_id = AccountId::new("archived-work");
            state.record_sync_success(&gmail_id, 1_767_200_000);
            state.record_sync_idle(&gmail_id);
            state.record_sync_backoff(
                &archived_id,
                "historical network failure".to_owned(),
                60,
                1_767_200_000,
            );

            let report: plume_core::SyncHealthReport = serde_json::from_value(
                rpc::dispatch_rpc(
                    &state,
                    RpcRequest::new("sync.health", serde_json::json!({})),
                )
                .await
                .result
                .unwrap(),
            )
            .unwrap();

            for acct_id in [&gmail_id, &archived_id] {
                let entry = report
                    .accounts
                    .iter()
                    .find(|a| &a.account_id == acct_id)
                    .expect("disabled account must appear in sync.health");
                assert_eq!(
                    entry.state,
                    SyncHealthState::Disabled,
                    "demo_mode={demo_mode} account={acct_id} must report Disabled"
                );
                assert!(!entry.idle_active);
                assert_eq!(entry.consecutive_errors, 0);
                assert_eq!(entry.backoff_secs, None);
                assert_eq!(entry.next_retry_ts, None);
            }

            let _ = std::fs::remove_dir_all(&dir);
        }
    }
}
