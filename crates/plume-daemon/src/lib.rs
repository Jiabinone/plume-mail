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
    let store = Store::open(&db_path)?;
    let vault = Vault::open_in_dir(&config.home_dir)?;

    if config.demo_mode {
        demo::seed_demo_data(&store).await?;
    } else if let Ok(cleared) = store.reclassify_historical_needs_reply().await
        && cleared > 0
    {
        tracing::info!(
            cleared,
            "reclassified historical needs_reply flags and cleared non-human/replied entries"
        );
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
}
