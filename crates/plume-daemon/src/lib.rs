pub mod attachments;
pub mod demo;
pub mod rpc;
pub mod scheduler;
pub mod server;
pub mod sync_worker;

use plume_core::{AccountId, MessageId, SecretValue, Vault};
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

    let db_path = if config.demo_mode {
        config.home_dir.join("plume-demo.db")
    } else {
        config.home_dir.join("plume.db")
    };
    let store = Store::open_without_backfill(&db_path)?;
    let vault = Vault::open_in_dir(&config.home_dir)?;

    if config.demo_mode {
        demo::seed_demo_data(&store).await?;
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
                        tracing::info!(updated, "backfilled historical mail categories in background");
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
            RpcRequest::new("accounts.get", serde_json::json!({ "account_id": "gmail-main" })),
        )
        .await;
        assert!(get_resp.error.is_none());
        let fetched = get_resp.result.unwrap();
        assert_eq!(fetched["proxy"], "socks5h://127.0.0.1:7890");
        assert_eq!(fetched["imap"]["host"], "imap.gmail.com");
        assert!(fetched["secret"].is_null(), "accounts.get must strip secret");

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
        let secret_src = stored.secret.expect("existing vault secret must be preserved");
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
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "archive" })),
        )
        .await;
        let archived_arr = archived_list.result.unwrap();
        assert_eq!(archived_arr.as_array().unwrap().len(), 1);
        assert_eq!(archived_arr[0]["id"], "gmail-test:INBOX:101");

        // 2. First delete soft-moves to "[Gmail]/Trash" and appears in SmartFolder::Trash
        let del1 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("messages.delete", serde_json::json!({ "message_id": "gmail-test:INBOX:102" })),
        )
        .await;
        assert!(del1.error.is_none());
        assert_eq!(del1.result.unwrap()["folder_path"], "[Gmail]/Trash");

        let trash_list = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "trash" })),
        )
        .await;
        let trash_arr = trash_list.result.unwrap();
        assert_eq!(trash_arr.as_array().unwrap().len(), 1);
        assert_eq!(trash_arr[0]["id"], "gmail-test:INBOX:102");

        // 3. Second delete inside Trash permanently deletes the message
        let del2 = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("messages.delete", serde_json::json!({ "message_id": "gmail-test:INBOX:102" })),
        )
        .await;
        assert!(del2.error.is_none());
        let trash_after = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "trash" })),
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
        assert!(upsert1.error.is_none(), "unexpected error: {:?}", upsert1.error);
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
                text_body: "Q4 budget is approved. Please hire two engineers and launch beta in May.".to_owned(),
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
                DaemonEvent::AiStreamError { stream_id, error, .. } if stream_id == "sum-1" => {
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
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "follow_up" })),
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
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "follow_up" })),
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
            RpcRequest::new("followup.dismiss", serde_json::json!({ "message_id": "work:Sent:10" })),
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
                    raw_size: 64,
                })
                .await
                .unwrap();
        }

        // 1. SmartFolder::Drafts and smart_folder_counts must EXCLUDE the ghost draft in Deleted Messages
        let drafts_before = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "drafts" })),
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
            RpcRequest::new("messages.delete", serde_json::json!({ "message_id": "qq-test:Drafts:6" })),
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
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "drafts" })),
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
        assert!(send_resp.error.is_none(), "send.enqueue failed: {:?}", send_resp.error);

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
            RpcRequest::new("messages.list", serde_json::json!({ "smart_folder": "follow_up", "limit": 50 })),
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
        });

        demo::seed_demo_data(&state.store).await.unwrap();

        // Status counts report non-zero promotions and newsletters in Unified Inbox
        let status = rpc::dispatch_rpc(&state, RpcRequest::new("status", serde_json::json!({})))
            .await
            .result
            .unwrap();
        let promo_count = status["smart_counts"]["inbox_promotions"].as_u64().unwrap();
        let news_count = status["smart_counts"]["inbox_newsletters"].as_u64().unwrap();
        assert!(promo_count >= 2, "expected >=2 demo promotions, got {promo_count}");
        assert!(news_count >= 1, "expected >=1 demo newsletters, got {news_count}");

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
        assert!(ok_resp.error.is_none(), "unexpected error: {:?}", ok_resp.error);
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
        assert!(saw_updated, "expected MessageUpdated event after AI classify");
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
        assert!(demo_zh.error.is_none(), "unexpected error: {:?}", demo_zh.error);
        let zh_val = demo_zh.result.unwrap();
        assert_eq!(zh_val["category"], "promotions");
        assert_eq!(zh_val["message"]["category_source"], "ai");
        let zh_reason = zh_val["reason"].as_str().unwrap();
        assert!(
            zh_reason.chars().any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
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
            !en_reason.chars().any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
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

        let html_snippet = "Limited-time flash sale! Shop now with promo code SAVE40. Unsubscribe anytime.";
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
        assert!(demo_resp.error.is_none(), "unexpected error: {:?}", demo_resp.error);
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
        assert!(ai_resp.error.is_none(), "unexpected error: {:?}", ai_resp.error);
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
        assert_eq!(pref4.default_category, Some(plume_core::MailCategory::Promotions));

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
        });

        // 1. Empty store returns clean empty digest
        let empty_resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("ai.digest_subscriptions", serde_json::json!({})),
        )
        .await;
        assert!(empty_resp.error.is_none(), "unexpected error: {:?}", empty_resp.error);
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
        let err = disabled_resp.error.expect("expected error when AI disabled");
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
        assert!(ai_resp.error.is_none(), "unexpected error: {:?}", ai_resp.error);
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
        });

        let demo_zh = rpc::dispatch_rpc(
            &demo_state,
            RpcRequest::new(
                "ai.digest_subscriptions",
                serde_json::json!({ "output_language": "zh-CN" }),
            ),
        )
        .await;
        assert!(demo_zh.error.is_none(), "unexpected error: {:?}", demo_zh.error);
        let zh_v = demo_zh.result.unwrap();
        let zh_headline = zh_v["headline"].as_str().unwrap();
        assert!(
            zh_headline.chars().any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
            "expected Chinese demo headline, got: {zh_headline}"
        );
        let zh_items = zh_v["items"].as_array().unwrap();
        assert!(!zh_items.is_empty(), "demo mode should have unread subscription items");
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
                && !en_headline.chars().any(|c| ('\u{4E00}'..='\u{9FFF}').contains(&c)),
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
        assert!(saw_counts_after_upsert, "sender_prefs.upsert must emit CountsUpdated");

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
        assert!(saw_counts_after_delete, "sender_prefs.delete must emit CountsUpdated");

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
        assert!(sock.exists(), "stale socket file should exist before daemon starts");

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
        });

        // Demo seed sets a realistic signature on at least one account
        let list_resp = rpc::dispatch_rpc(&state, RpcRequest::new("accounts.list", serde_json::json!({}))).await;
        assert!(list_resp.error.is_none());
        let accounts = list_resp.result.unwrap();
        assert!(
            accounts
                .as_array()
                .unwrap()
                .iter()
                .any(|a| a["signature"].as_str().is_some_and(|s| !s.trim().is_empty())),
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
            RpcRequest::new("accounts.get", serde_json::json!({ "account_id": "sig-test" })),
        )
        .await;
        assert!(get_resp.error.is_none());
        assert_eq!(get_resp.result.unwrap()["signature"], "Cheers,\nTester");

        let list2 = rpc::dispatch_rpc(&state, RpcRequest::new("accounts.list", serde_json::json!({}))).await;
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
        assert!(up_resp.error.is_none(), "expected ok, got {:?}", up_resp.error);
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
        assert_eq!(big_resp.error.unwrap().code, plume_protocol::ERR_INVALID_PARAMS);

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
        assert_eq!(bad_b64.error.unwrap().code, plume_protocol::ERR_INVALID_PARAMS);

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
        assert_eq!(trav_resp.error.unwrap().code, plume_protocol::ERR_INVALID_PARAMS);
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
            oversized.error.expect("combined > 25 MB must be rejected").code,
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
}
