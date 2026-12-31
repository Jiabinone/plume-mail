use super::*;
use plume_core::{
    AccountColor, AccountId, AccountInfo, AccountProtocol, AccountSyncHealth, AccountSyncState,
    EmailAddress, OfflineQueueSnapshot, SmartFolderCounts, StorageBreakdown, SyncHealthReport,
    SyncHealthState,
};
use plume_protocol::{DaemonStatus, RpcRequest, RpcResponse};
use serde_json::json;
use std::sync::{Arc, Mutex};
use tokio::io::{AsyncReadExt, AsyncWriteExt};

fn temp_doctor_dir(label: &str) -> PathBuf {
    let id = uuid::Uuid::new_v4().simple().to_string();
    let dir = std::env::temp_dir().join(format!("plume-doc-{label}-{id}"));
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

#[cfg(unix)]
#[test]
fn data_dir_permission_check_distinguishes_0700_0755_and_missing() {
    use std::os::unix::fs::PermissionsExt;

    let base = temp_doctor_dir("datadir");
    assert_eq!(
        check_data_dir(&base.join("missing")).status,
        CheckStatus::Fail
    );

    let target = base.join("home");
    std::fs::create_dir_all(&target).unwrap();
    std::fs::set_permissions(&target, std::fs::Permissions::from_mode(0o700)).unwrap();
    assert_eq!(check_data_dir(&target).status, CheckStatus::Pass);

    std::fs::set_permissions(&target, std::fs::Permissions::from_mode(0o755)).unwrap();
    let warn_res = check_data_dir(&target);
    assert_eq!(warn_res.status, CheckStatus::Warn);
    assert!(
        warn_res
            .hint
            .as_deref()
            .unwrap_or_default()
            .contains("chmod 700")
    );

    let _ = std::fs::remove_dir_all(&base);
}

#[cfg(unix)]
#[test]
fn vault_permission_check_uses_metadata_only_and_flags_0644() {
    use std::os::unix::fs::PermissionsExt;

    let dir = temp_doctor_dir("vault");
    assert_eq!(check_vault_permissions(&dir).status, CheckStatus::Pass);

    let key_path = dir.join("master.key");
    let sentinel = "TOP_SECRET_MASTER_KEY_DO_NOT_READ";
    std::fs::write(&key_path, sentinel).unwrap();
    std::fs::set_permissions(&key_path, std::fs::Permissions::from_mode(0o600)).unwrap();
    let pass_res = check_vault_permissions(&dir);
    assert_eq!(pass_res.status, CheckStatus::Pass);
    assert!(!serde_json::to_string(&pass_res).unwrap().contains(sentinel));

    let vault_enc = dir.join("vault.enc");
    std::fs::write(&vault_enc, "SECRET_CIPHERTEXT_SENTINEL").unwrap();
    std::fs::set_permissions(&vault_enc, std::fs::Permissions::from_mode(0o644)).unwrap();
    let fail_res = check_vault_permissions(&dir);
    assert_eq!(fail_res.status, CheckStatus::Fail);
    assert!(
        fail_res
            .hint
            .as_deref()
            .unwrap_or_default()
            .contains("chmod 600")
    );
    let serialized_fail = serde_json::to_string(&fail_res).unwrap();
    assert!(!serialized_fail.contains(sentinel));
    assert!(!serialized_fail.contains("SECRET_CIPHERTEXT_SENTINEL"));

    let _ = std::fs::remove_dir_all(&dir);
}

async fn read_http_request(stream: &mut tokio::net::TcpStream) -> (String, Vec<u8>) {
    let mut buf = Vec::new();
    let mut tmp = [0u8; 4096];
    let header_end = loop {
        let n = stream.read(&mut tmp).await.unwrap();
        assert!(n > 0, "unexpected EOF reading HTTP headers");
        buf.extend_from_slice(&tmp[..n]);
        if let Some(pos) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
            break pos;
        }
    };
    let head = String::from_utf8_lossy(&buf[..header_end]).to_string();
    let content_len = head
        .lines()
        .find_map(|line| {
            let (k, v) = line.split_once(':')?;
            k.trim()
                .eq_ignore_ascii_case("content-length")
                .then(|| v.trim().parse::<usize>().ok())
                .flatten()
        })
        .unwrap_or(0);
    let body_start = header_end + 4;
    while buf.len() < body_start + content_len {
        let n = stream.read(&mut tmp).await.unwrap();
        assert!(n > 0, "unexpected EOF reading HTTP body");
        buf.extend_from_slice(&tmp[..n]);
    }
    let body = buf[body_start..body_start + content_len].to_vec();
    (head, body)
}

async fn write_http_json(stream: &mut tokio::net::TcpStream, status_line: &str, body: &str) {
    let resp = format!(
        "HTTP/1.1 {status_line}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    stream.write_all(resp.as_bytes()).await.unwrap();
    stream.flush().await.unwrap();
}

fn mock_rpc_result(method: &str) -> serde_json::Value {
    match method {
        "ping" => json!({ "pong": true, "ts": 1_767_000_000 }),
        "status" => serde_json::to_value(DaemonStatus {
            version: "0.2.0".to_owned(),
            pid: 9001,
            uptime_secs: 45,
            demo_mode: false,
            socket_path: None,
            http_listen: Some("127.0.0.1:7700".to_owned()),
            account_count: 1,
            total_unread: 2,
            smart_counts: SmartFolderCounts {
                unified_inbox: 2,
                needs_reply: 1,
                follow_up: 0,
                snoozed: 0,
                verification_codes: 0,
                starred: 0,
                scheduled: 0,
                drafts: 0,
                temp_mail: 0,
                subscriptions: 0,
                attachments: 0,
                inbox_primary: 2,
                inbox_vip: 0,
                inbox_updates: 0,
                inbox_promotions: 0,
                inbox_newsletters: 0,
            },
        })
        .unwrap(),
        "accounts.list" => serde_json::to_value(vec![AccountInfo {
            id: AccountId::new("remote-work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(None, "work@plume.local"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            signature: None,
            state: AccountSyncState::Idle,
            unread_count: 2,
            last_sync_ts: Some(1_767_000_000),
            last_error: None,
        }])
        .unwrap(),
        "sync.health" => serde_json::to_value(SyncHealthReport {
            generated_at_ts: 1_767_000_000,
            accounts: vec![AccountSyncHealth {
                account_id: AccountId::new("remote-work"),
                display_name: "Work".to_owned(),
                email: "work@plume.local".to_owned(),
                protocol: AccountProtocol::ImapSmtp,
                state: SyncHealthState::Healthy,
                idle_active: true,
                last_sync_ts: Some(1_767_000_000),
                consecutive_errors: 0,
                backoff_secs: None,
                next_retry_ts: None,
                last_error: None,
            }],
        })
        .unwrap(),
        "offline_queue.list" => serde_json::to_value(OfflineQueueSnapshot::default()).unwrap(),
        "storage.stats" => serde_json::to_value(StorageBreakdown {
            db_bytes: 4 * 1024 * 1024,
            wal_bytes: 64 * 1024,
            total_disk_bytes: 5 * 1024 * 1024,
            message_count: 100,
            cached_body_count: 100,
            cached_body_bytes: 512 * 1024,
            cached_attachment_count: 0,
            cached_attachment_bytes: 0,
            ai_cache_count: 1,
            ai_cache_bytes: 4 * 1024,
            metadata_and_index_bytes: 256 * 1024,
            accounts: vec![],
        })
        .unwrap(),
        other => panic!("unexpected rpc method {other}"),
    }
}

fn spawn_mock_http_rpc_server(
    listener: tokio::net::TcpListener,
    expected_token: &'static str,
    seen_methods: Arc<Mutex<Vec<String>>>,
    reject_unauthorized: bool,
) -> tokio::task::JoinHandle<()> {
    tokio::spawn(async move {
        loop {
            let Ok((mut stream, _)) = listener.accept().await else {
                break;
            };
            let methods = Arc::clone(&seen_methods);
            tokio::spawn(async move {
                let (head, body) = read_http_request(&mut stream).await;
                assert!(
                    head.starts_with("POST /rpc HTTP/1.1"),
                    "unexpected request line: {head}"
                );
                let has_auth = head.lines().any(|line| {
                    line.eq_ignore_ascii_case(&format!("authorization: Bearer {expected_token}"))
                });
                if reject_unauthorized || !has_auth {
                    write_http_json(
                        &mut stream,
                        "401 Unauthorized",
                        r#"{"error":"unauthorized"}"#,
                    )
                    .await;
                    return;
                }
                let req: RpcRequest = serde_json::from_slice(&body).unwrap();
                methods.lock().unwrap().push(req.method.clone());
                let resp = RpcResponse::ok(req.id, mock_rpc_result(&req.method));
                let payload = serde_json::to_string(&resp).unwrap();
                write_http_json(&mut stream, "200 OK", &payload).await;
            });
        }
    })
}

#[tokio::test]
async fn remote_http_diagnose_all_green_validates_bearer_token_and_all_rpc_checks() {
    let dir = temp_doctor_dir("remote-ok");
    let token_path = dir.join("bearer.token");
    let secret = "remote-doctor-secret-token-9876";
    std::fs::write(&token_path, format!("  {secret}\n")).unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&token_path, std::fs::Permissions::from_mode(0o600)).unwrap();
    }

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let seen_methods = Arc::new(Mutex::new(Vec::new()));
    let server = spawn_mock_http_rpc_server(listener, secret, Arc::clone(&seen_methods), false);

    let args = CliArgs {
        json: true,
        socket: None,
        url: Some(format!("http://{addr}")),
        token_file: Some(token_path),
        command: CliCommand::Doctor {
            strict: true,
            data_dir: None,
        },
    };

    let report = diagnose(&args, None).await;
    assert_eq!(report.mode, DoctorMode::Remote);
    assert_eq!(report.overall_status, CheckStatus::Pass);
    assert_eq!(report.summary.pass, 8);
    assert_eq!(report.summary.warn, 0);
    assert_eq!(report.summary.fail, 0);
    assert_eq!(report.exit_code(true), 0);

    let methods = seen_methods.lock().unwrap().clone();
    for required in [
        "ping",
        "status",
        "accounts.list",
        "sync.health",
        "offline_queue.list",
        "storage.stats",
    ] {
        assert!(
            methods.iter().any(|m| m == required),
            "missing RPC call {required}"
        );
    }

    let serialized = serde_json::to_string(&report).unwrap();
    assert!(
        !serialized.contains(secret),
        "token secret leaked in doctor output"
    );

    server.abort();
    let _ = std::fs::remove_dir_all(&dir);
}

#[cfg(unix)]
#[tokio::test]
async fn remote_http_diagnose_flags_permissive_0644_token_file_and_missing_file() {
    use std::os::unix::fs::PermissionsExt;

    let dir = temp_doctor_dir("remote-perms");
    let token_path = dir.join("bearer.token");
    let secret = "permissive-token-do-not-leak";
    std::fs::write(&token_path, secret).unwrap();
    std::fs::set_permissions(&token_path, std::fs::Permissions::from_mode(0o644)).unwrap();

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let seen_methods = Arc::new(Mutex::new(Vec::new()));
    let server = spawn_mock_http_rpc_server(listener, secret, seen_methods, false);

    let args = CliArgs {
        json: false,
        socket: None,
        url: Some(format!("http://{addr}")),
        token_file: Some(token_path),
        command: CliCommand::Doctor {
            strict: false,
            data_dir: None,
        },
    };

    let report = diagnose(&args, None).await;
    assert_eq!(report.mode, DoctorMode::Remote);
    assert_eq!(report.overall_status, CheckStatus::Fail);
    let tok_chk = report
        .checks
        .iter()
        .find(|c| c.id == "security.vault_permissions")
        .expect("token permission check present");
    assert_eq!(tok_chk.status, CheckStatus::Fail);
    assert!(
        tok_chk
            .hint
            .as_deref()
            .unwrap_or_default()
            .contains("chmod 600")
    );
    assert!(!serde_json::to_string(&report).unwrap().contains(secret));

    let missing_chk = check_remote_token_permissions(Some(&dir.join("missing.token")));
    assert_eq!(missing_chk.status, CheckStatus::Fail);

    server.abort();
    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn remote_http_diagnose_handles_401_unauthorized_and_unreachable_port_gracefully() {
    let dir = temp_doctor_dir("remote-fail");
    let token_path = dir.join("bearer.token");
    std::fs::write(&token_path, "invalid-token").unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        std::fs::set_permissions(&token_path, std::fs::Permissions::from_mode(0o600)).unwrap();
    }

    // Case 1: Remote returns HTTP 401 Unauthorized
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = spawn_mock_http_rpc_server(listener, "expected-token", Arc::default(), true);

    let auth_args = CliArgs {
        json: true,
        socket: None,
        url: Some(format!("http://{addr}")),
        token_file: Some(token_path.clone()),
        command: CliCommand::Doctor {
            strict: false,
            data_dir: None,
        },
    };
    let auth_report = diagnose(&auth_args, None).await;
    assert_eq!(auth_report.mode, DoctorMode::Remote);
    assert_eq!(auth_report.overall_status, CheckStatus::Fail);
    assert_eq!(auth_report.exit_code(false), 1);
    let conn_401 = auth_report
        .checks
        .iter()
        .find(|c| c.id == "daemon.connectivity")
        .unwrap();
    assert_eq!(conn_401.status, CheckStatus::Fail);
    assert!(
        conn_401
            .detail
            .as_deref()
            .unwrap_or_default()
            .contains("unauthorized")
    );
    for skipped_id in [
        "accounts.configured",
        "sync.health",
        "offline_queue.backlog",
        "storage.sqlite_health",
    ] {
        let chk = auth_report
            .checks
            .iter()
            .find(|c| c.id == skipped_id)
            .unwrap();
        assert_eq!(chk.status, CheckStatus::Warn);
        assert!(chk.summary.contains("skipped"));
    }
    server.abort();

    // Case 2: Closed port / unreachable remote HTTP endpoint
    let closed_listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let closed_addr = closed_listener.local_addr().unwrap();
    drop(closed_listener);

    let unreachable_args = CliArgs {
        json: false,
        socket: None,
        url: Some(format!("http://{closed_addr}")),
        token_file: Some(token_path),
        command: CliCommand::Doctor {
            strict: false,
            data_dir: None,
        },
    };
    let unreachable_report = diagnose(&unreachable_args, None).await;
    assert_eq!(unreachable_report.overall_status, CheckStatus::Fail);
    let conn_down = unreachable_report
        .checks
        .iter()
        .find(|c| c.id == "daemon.connectivity")
        .unwrap();
    assert_eq!(conn_down.status, CheckStatus::Fail);

    let _ = std::fs::remove_dir_all(&dir);
}
