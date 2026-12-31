use super::*;
use crate::commands::{build_rpc_request, rpc_req};
use crate::rpc_client::{
    HTTP_RPC_CONNECT_TIMEOUT, HTTP_RPC_REQUEST_TIMEOUT, MAX_UNIX_RPC_RESPONSE_BYTES,
    UNIX_RPC_TIMEOUT, build_http_rpc_client, run_unix_watch_with_limit, send_unix_rpc_with_limits,
};
use plume_protocol::{RpcRequest, RpcResponse};
use serde::Serialize;
use serde_json::json;
use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

struct FailingSerialize;
impl Serialize for FailingSerialize {
    fn serialize<S>(&self, _serializer: S) -> Result<S::Ok, S::Error>
    where
        S: serde::Serializer,
    {
        Err(serde::ser::Error::custom(
            "intentional cli serialization failure",
        ))
    }
}

#[test]
fn rpc_req_and_format_pretty_json_propagate_serialization_errors() {
    let err = rpc_req("messages.list", FailingSerialize)
        .expect_err("failing Serialize must return Err instead of panicking");
    assert!(err.contains("intentional cli serialization failure"));

    let json_err = format_pretty_json(&FailingSerialize)
        .expect_err("failing Serialize must return Err instead of panicking");
    assert!(json_err.contains("intentional cli serialization failure"));

    let ok = rpc_req("ping", json!({ "n": 1 })).unwrap();
    assert_eq!(ok.method, "ping");
    assert_eq!(ok.params["n"], 1);
}

#[test]
fn build_rpc_request_builds_valid_requests_without_panicking() {
    let list = build_rpc_request(&CliCommand::List {
        account: None,
        folder: None,
        smart: Some("unified_inbox".to_owned()),
        unread: true,
        limit: 10,
    })
    .unwrap();
    assert_eq!(list.method, "messages.list");

    let bad_smart = build_rpc_request(&CliCommand::List {
        account: None,
        folder: None,
        smart: Some("does-not-exist".to_owned()),
        unread: false,
        limit: 10,
    });
    assert!(bad_smart.is_err());

    let snooze_err = build_rpc_request(&CliCommand::Snooze {
        message_id: "m1".to_owned(),
        until_ts: None,
        in_spec: None,
        until: None,
        cancel: false,
    });
    assert!(snooze_err.is_err());
}

#[test]
fn http_rpc_client_builds_with_explicit_timeouts() {
    assert_eq!(HTTP_RPC_CONNECT_TIMEOUT, std::time::Duration::from_secs(10));
    assert_eq!(HTTP_RPC_REQUEST_TIMEOUT, std::time::Duration::from_secs(60));
    assert!(build_http_rpc_client().is_ok());
}

#[cfg(unix)]
fn short_test_socket_dir() -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("pc-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock = dir.join("s.sock");
    (dir, sock)
}

#[cfg(unix)]
#[tokio::test]
async fn unix_rpc_times_out_against_stalled_mock_socket() {
    assert_eq!(UNIX_RPC_TIMEOUT, std::time::Duration::from_secs(60));
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let _server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        drop(stream);
    });

    let req = RpcRequest::new("ping", json!({}));
    let (code, msg) = send_unix_rpc_with_limits(
        &sock_path,
        &req,
        std::time::Duration::from_millis(20),
        MAX_UNIX_RPC_RESPONSE_BYTES,
    )
    .await
    .expect_err("stalled unix socket must time out");

    assert_eq!(code, ExitCode::DaemonUnreachable as i32);
    assert!(
        msg.contains("timed out"),
        "unexpected timeout message: {msg}"
    );
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_rpc_rejects_oversized_response_frame_above_16_mib() {
    assert_eq!(MAX_UNIX_RPC_RESPONSE_BYTES, 16 * 1024 * 1024);
    const TEST_LIMIT: usize = 64 * 1024;
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        let _ = reader.read_line(&mut req_line).await;

        let mut oversized = vec![b'a'; TEST_LIMIT + 256];
        oversized.push(b'\n');
        let _ = w.write_all(&oversized).await;
        let _ = w.flush().await;
    });

    let req = RpcRequest::new("ping", json!({}));
    let (code, msg) = send_unix_rpc_with_limits(
        &sock_path,
        &req,
        std::time::Duration::from_secs(5),
        TEST_LIMIT,
    )
    .await
    .expect_err("oversized >16 MiB frame must be rejected");

    assert_eq!(code, ExitCode::RemoteError as i32);
    assert!(
        msg.contains("exceeds maximum size"),
        "unexpected oversized frame message: {msg}"
    );
    let _ = server.await;
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_rpc_succeeds_for_valid_response_within_limits() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        let parsed: RpcRequest = serde_json::from_str(req_line.trim()).unwrap();
        let resp = RpcResponse::ok(parsed.id, json!({ "pong": true }));
        let mut out = serde_json::to_string(&resp).unwrap();
        out.push('\n');
        w.write_all(out.as_bytes()).await.unwrap();
        w.flush().await.unwrap();
    });

    let req = RpcRequest::new("ping", json!({}));
    let resp = send_unix_rpc_with_limits(
        &sock_path,
        &req,
        std::time::Duration::from_secs(5),
        MAX_UNIX_RPC_RESPONSE_BYTES,
    )
    .await
    .unwrap();
    assert_eq!(resp.result.unwrap()["pong"], true);
    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_returns_ok_on_clean_eof_and_writes_events() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        w.write_all(b"{\"event\":\"sync\"}\n").await.unwrap();
        w.flush().await.unwrap();
    });

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_unix_watch_with_limit(&sock_path, 1024, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert_eq!(String::from_utf8(out).unwrap(), "{\"event\":\"sync\"}\n");
    assert!(err.is_empty(), "expected no stderr on clean EOF");
    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_reports_remote_error_on_oversized_frame() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        let _ = reader.read_line(&mut req_line).await;
        let mut oversized = vec![b'x'; 256];
        oversized.push(b'\n');
        let _ = w.write_all(&oversized).await;
        let _ = w.flush().await;
    });

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_unix_watch_with_limit(&sock_path, 64, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::RemoteError as i32);
    let stderr = String::from_utf8(err).unwrap();
    assert!(
        stderr.contains("exceeds maximum size"),
        "unexpected oversized frame stderr: {stderr}"
    );
    let _ = server.await;
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_reports_remote_error_on_invalid_utf8_frame() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        let _ = reader.read_line(&mut req_line).await;
        let _ = w.write_all(&[0xff, 0xfe, b'\n']).await;
        let _ = w.flush().await;
    });

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_unix_watch_with_limit(&sock_path, 1024, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::RemoteError as i32);
    let stderr = String::from_utf8(err).unwrap();
    assert!(
        stderr.contains("invalid UTF-8"),
        "unexpected invalid UTF-8 stderr: {stderr}"
    );
    let _ = server.await;
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[test]
fn doctor_cli_args_parse_flags_and_global_options() {
    use clap::Parser;

    let parsed = CliArgs::try_parse_from([
        "plume",
        "--json",
        "doctor",
        "--strict",
        "--data-dir",
        "/tmp/x",
    ])
    .expect("parse plume --json doctor --strict --data-dir /tmp/x");

    assert!(parsed.json);
    match parsed.command {
        CliCommand::Doctor { strict, data_dir } => {
            assert!(strict);
            assert_eq!(data_dir, Some(PathBuf::from("/tmp/x")));
        }
        other => panic!("expected Doctor command, got {other:?}"),
    }

    let plain = CliArgs::try_parse_from(["plume", "doctor"]).expect("parse plain plume doctor");
    assert!(!plain.json);
    match plain.command {
        CliCommand::Doctor { strict, data_dir } => {
            assert!(!strict);
            assert!(data_dir.is_none());
        }
        other => panic!("expected Doctor command, got {other:?}"),
    }
}

#[test]
fn doctor_report_summary_and_strict_exit_code_matrix() {
    use crate::doctor::{CheckStatus, DoctorCheck, DoctorMode, DoctorReport};

    let pass_check = |id: &str| DoctorCheck {
        id: id.to_owned(),
        category: "test".to_owned(),
        status: CheckStatus::Pass,
        summary: "ok".to_owned(),
        detail: None,
        hint: None,
    };
    let warn_check = |id: &str| DoctorCheck {
        id: id.to_owned(),
        category: "test".to_owned(),
        status: CheckStatus::Warn,
        summary: "warn".to_owned(),
        detail: None,
        hint: Some("fix".to_owned()),
    };
    let fail_check = |id: &str| DoctorCheck {
        id: id.to_owned(),
        category: "test".to_owned(),
        status: CheckStatus::Fail,
        summary: "fail".to_owned(),
        detail: None,
        hint: Some("fix".to_owned()),
    };

    let all_pass = DoctorReport::from_checks(DoctorMode::Local, 100, vec![pass_check("a")]);
    assert_eq!(all_pass.overall_status, CheckStatus::Pass);
    assert_eq!(all_pass.summary.pass, 1);
    assert_eq!(all_pass.summary.warn, 0);
    assert_eq!(all_pass.summary.fail, 0);
    assert_eq!(all_pass.exit_code(false), 0);
    assert_eq!(all_pass.exit_code(true), 0);

    let with_warn = DoctorReport::from_checks(
        DoctorMode::Local,
        100,
        vec![pass_check("a"), warn_check("b")],
    );
    assert_eq!(with_warn.overall_status, CheckStatus::Warn);
    assert_eq!(with_warn.summary.pass, 1);
    assert_eq!(with_warn.summary.warn, 1);
    assert_eq!(with_warn.exit_code(false), 0);
    assert_eq!(with_warn.exit_code(true), 2);

    let with_fail_and_warn = DoctorReport::from_checks(
        DoctorMode::Remote,
        100,
        vec![pass_check("a"), warn_check("b"), fail_check("c")],
    );
    assert_eq!(with_fail_and_warn.overall_status, CheckStatus::Fail);
    assert_eq!(with_fail_and_warn.summary.fail, 1);
    assert_eq!(with_fail_and_warn.exit_code(false), 1);
    assert_eq!(with_fail_and_warn.exit_code(true), 1);
}

#[cfg(unix)]
#[tokio::test]
async fn doctor_diagnose_gracefully_skips_rpc_checks_when_daemon_unreachable() {
    use crate::doctor::{CheckStatus, DoctorMode, diagnose};
    use std::os::unix::fs::PermissionsExt;

    let (tmp_dir, missing_sock) = short_test_socket_dir();
    std::fs::set_permissions(&tmp_dir, std::fs::Permissions::from_mode(0o700)).unwrap();

    let args = CliArgs {
        json: true,
        socket: Some(missing_sock),
        url: None,
        token_file: None,
        command: CliCommand::Doctor {
            strict: false,
            data_dir: Some(tmp_dir.clone()),
        },
    };

    let report = diagnose(&args, Some(&tmp_dir)).await;
    assert_eq!(report.mode, DoctorMode::Local);
    assert_eq!(report.overall_status, CheckStatus::Fail);
    assert_eq!(report.checks.len(), 8);

    let find = |id: &str| report.checks.iter().find(|c| c.id == id).unwrap();
    assert_eq!(find("env.data_dir").status, CheckStatus::Pass);
    assert_eq!(find("security.vault_permissions").status, CheckStatus::Pass);
    assert_eq!(find("daemon.connectivity").status, CheckStatus::Fail);
    for skipped_id in [
        "accounts.configured",
        "sync.health",
        "offline_queue.backlog",
        "storage.sqlite_health",
    ] {
        let chk = find(skipped_id);
        assert_eq!(chk.status, CheckStatus::Warn);
        assert!(chk.summary.contains("skipped"));
    }
    assert_eq!(find("mcp.readiness").status, CheckStatus::Warn);
    assert_eq!(report.exit_code(false), 1);

    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn doctor_diagnose_completes_all_8_checks_against_mock_daemon() {
    use crate::doctor::{CheckStatus, DoctorMode, diagnose};
    use plume_core::{
        AccountColor, AccountId, AccountInfo, AccountProtocol, AccountSyncHealth, AccountSyncState,
        EmailAddress, OfflineQueueSnapshot, SmartFolderCounts, StorageBreakdown, SyncHealthReport,
        SyncHealthState,
    };
    use plume_protocol::DaemonStatus;
    use std::os::unix::fs::PermissionsExt;

    let (tmp_dir, _) = short_test_socket_dir();
    let sock_path = tmp_dir.join("plume.sock");
    std::fs::set_permissions(&tmp_dir, std::fs::Permissions::from_mode(0o700)).unwrap();
    let key_path = tmp_dir.join("master.key");
    std::fs::write(&key_path, "SENSITIVE_KEY_MATERIAL").unwrap();
    std::fs::set_permissions(&key_path, std::fs::Permissions::from_mode(0o600)).unwrap();

    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();
    std::fs::set_permissions(&sock_path, std::fs::Permissions::from_mode(0o600)).unwrap();

    let server = tokio::spawn(async move {
        // Expect 6 sequential or concurrent RPC calls: ping, status, accounts.list, sync.health, offline_queue.list, storage.stats
        for _ in 0..6 {
            let Ok((stream, _)) = listener.accept().await else {
                break;
            };
            tokio::spawn(async move {
                let (r, mut w) = stream.into_split();
                let mut reader = BufReader::new(r);
                let mut line = String::new();
                reader.read_line(&mut line).await.unwrap();
                let req: RpcRequest = serde_json::from_str(line.trim()).unwrap();
                let result = match req.method.as_str() {
                    "ping" => json!({ "pong": true, "ts": 1_767_000_000 }),
                    "status" => serde_json::to_value(DaemonStatus {
                        version: "0.1.1".to_owned(),
                        pid: 4242,
                        uptime_secs: 120,
                        demo_mode: true,
                        socket_path: None,
                        http_listen: None,
                        account_count: 1,
                        total_unread: 3,
                        smart_counts: SmartFolderCounts {
                            unified_inbox: 3,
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
                            inbox_primary: 3,
                            inbox_vip: 0,
                            inbox_updates: 0,
                            inbox_promotions: 0,
                            inbox_newsletters: 0,
                        },
                    })
                    .unwrap(),
                    "accounts.list" => serde_json::to_value(vec![AccountInfo {
                        id: AccountId::new("demo"),
                        display_name: "Demo".to_owned(),
                        email: EmailAddress::new(None, "demo@plume.local"),
                        color: AccountColor::Blue,
                        protocol: AccountProtocol::ImapSmtp,
                        enabled: true,
                        proxy: None,
                        signature: None,
                        state: AccountSyncState::Idle,
                        unread_count: 3,
                        last_sync_ts: Some(1_767_000_000),
                        last_error: None,
                    }])
                    .unwrap(),
                    "sync.health" => serde_json::to_value(SyncHealthReport {
                        generated_at_ts: 1_767_000_000,
                        accounts: vec![AccountSyncHealth {
                            account_id: AccountId::new("demo"),
                            display_name: "Demo".to_owned(),
                            email: "demo@plume.local".to_owned(),
                            protocol: AccountProtocol::ImapSmtp,
                            state: SyncHealthState::Idle,
                            idle_active: true,
                            last_sync_ts: Some(1_767_000_000),
                            consecutive_errors: 0,
                            backoff_secs: None,
                            next_retry_ts: None,
                            last_error: None,
                        }],
                    })
                    .unwrap(),
                    "offline_queue.list" => {
                        serde_json::to_value(OfflineQueueSnapshot::default()).unwrap()
                    }
                    "storage.stats" => serde_json::to_value(StorageBreakdown {
                        db_bytes: 2 * 1024 * 1024,
                        wal_bytes: 128 * 1024,
                        total_disk_bytes: 3 * 1024 * 1024,
                        message_count: 42,
                        cached_body_count: 42,
                        cached_body_bytes: 512 * 1024,
                        cached_attachment_count: 1,
                        cached_attachment_bytes: 256 * 1024,
                        ai_cache_count: 2,
                        ai_cache_bytes: 8 * 1024,
                        metadata_and_index_bytes: 256 * 1024,
                        accounts: vec![],
                    })
                    .unwrap(),
                    other => panic!("unexpected rpc method {other}"),
                };
                let resp = RpcResponse::ok(req.id, result);
                let mut out = serde_json::to_string(&resp).unwrap();
                out.push('\n');
                w.write_all(out.as_bytes()).await.unwrap();
                w.flush().await.unwrap();
            });
        }
    });

    let args = CliArgs {
        json: true,
        socket: None,
        url: None,
        token_file: None,
        command: CliCommand::Doctor {
            strict: true,
            data_dir: Some(tmp_dir.clone()),
        },
    };

    let report = diagnose(&args, Some(&tmp_dir)).await;
    assert_eq!(report.mode, DoctorMode::Local);
    assert_eq!(report.overall_status, CheckStatus::Pass);
    assert_eq!(report.summary.pass, 8);
    assert_eq!(report.summary.warn, 0);
    assert_eq!(report.summary.fail, 0);
    assert_eq!(report.exit_code(true), 0);

    let json_text = serde_json::to_string(&report).unwrap();
    assert!(!json_text.contains("SENSITIVE_KEY_MATERIAL"));

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[test]
fn doctor_accounts_and_sync_health_evaluators_handle_healthy_backoff_and_error() {
    use crate::doctor::{CheckStatus, evaluate_accounts, evaluate_sync_health};
    use plume_core::{
        AccountColor, AccountId, AccountInfo, AccountProtocol, AccountSyncHealth, AccountSyncState,
        EmailAddress, SyncHealthReport, SyncHealthState,
    };

    assert_eq!(evaluate_accounts(&[]).status, CheckStatus::Warn);
    let acct = |id: &str, email: &str, enabled: bool| AccountInfo {
        id: AccountId::new(id),
        display_name: id.to_owned(),
        email: EmailAddress::new(None, email),
        color: AccountColor::Blue,
        protocol: AccountProtocol::ImapSmtp,
        enabled,
        proxy: None,
        signature: None,
        state: AccountSyncState::Idle,
        unread_count: 0,
        last_sync_ts: None,
        last_error: None,
    };
    assert_eq!(
        evaluate_accounts(&[acct("a1", "a@example.com", false)]).status,
        CheckStatus::Warn
    );
    assert_eq!(
        evaluate_accounts(&[
            acct("a1", "a@example.com", true),
            acct("a2", "b@example.com", false)
        ])
        .status,
        CheckStatus::Pass
    );

    let sync_item =
        |id: &str, email: &str, state: SyncHealthState, err: Option<&str>| AccountSyncHealth {
            account_id: AccountId::new(id),
            display_name: id.to_owned(),
            email: email.to_owned(),
            protocol: AccountProtocol::ImapSmtp,
            state,
            idle_active: state == SyncHealthState::Idle,
            last_sync_ts: Some(1_767_000_000),
            consecutive_errors: u32::from(err.is_some()),
            backoff_secs: (state == SyncHealthState::Backoff).then_some(60),
            next_retry_ts: None,
            last_error: err.map(str::to_owned),
        };

    let healthy = evaluate_sync_health(&SyncHealthReport {
        generated_at_ts: 1_767_000_000,
        accounts: vec![sync_item(
            "a1",
            "a@example.com",
            SyncHealthState::Healthy,
            None,
        )],
    });
    assert_eq!(healthy.status, CheckStatus::Pass);

    let backoff = evaluate_sync_health(&SyncHealthReport {
        generated_at_ts: 1_767_000_000,
        accounts: vec![sync_item(
            "a2",
            "b@example.com",
            SyncHealthState::Backoff,
            Some("temporary timeout"),
        )],
    });
    assert_eq!(backoff.status, CheckStatus::Warn);
    assert!(
        backoff
            .detail
            .as_deref()
            .unwrap_or_default()
            .contains("temporary timeout")
    );

    let failed = evaluate_sync_health(&SyncHealthReport {
        generated_at_ts: 1_767_000_000,
        accounts: vec![
            sync_item(
                "a1",
                "a@example.com",
                SyncHealthState::Backoff,
                Some("backoff"),
            ),
            sync_item(
                "a2",
                "b@example.com",
                SyncHealthState::Error,
                Some("auth rejected"),
            ),
        ],
    });
    assert_eq!(failed.status, CheckStatus::Fail);
    assert!(
        failed
            .detail
            .as_deref()
            .unwrap_or_default()
            .contains("auth rejected")
    );
}

#[test]
fn doctor_offline_queue_and_storage_evaluators_detect_backlog_and_wal_bloat() {
    use crate::doctor::{CheckStatus, evaluate_offline_queue, evaluate_storage_health};
    use plume_core::{
        AccountId, FolderPath, MessageId, MessageUid, OfflineMutationItem, OfflineMutationKind,
        OfflineMutationPayload, OfflineMutationStatus, OfflineQueueSnapshot, StorageBreakdown,
    };

    assert_eq!(
        evaluate_offline_queue(&OfflineQueueSnapshot::default()).status,
        CheckStatus::Pass
    );
    let busy_q = evaluate_offline_queue(&OfflineQueueSnapshot::from_items(vec![
        OfflineMutationItem {
            id: "m1".to_owned(),
            account_id: AccountId::new("a1"),
            account_display_name: None,
            message_id: MessageId::new("msg1"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(1),
            subject: "Test".to_owned(),
            kind: OfflineMutationKind::SetFlags,
            payload: OfflineMutationPayload::SetFlags {
                read: Some(true),
                starred: None,
            },
            status: OfflineMutationStatus::Failed,
            attempts: 5,
            max_attempts: 5,
            next_retry_ts: None,
            last_error: Some("network down".to_owned()),
            created_at_ts: 100,
            updated_at_ts: 200,
        },
    ]));
    assert_eq!(busy_q.status, CheckStatus::Warn);
    assert!(busy_q.summary.contains("1 failed"));

    let base_storage = StorageBreakdown {
        db_bytes: 10 * 1024 * 1024,
        wal_bytes: 1024 * 1024,
        total_disk_bytes: 12 * 1024 * 1024,
        message_count: 100,
        cached_body_count: 100,
        cached_body_bytes: 2 * 1024 * 1024,
        cached_attachment_count: 3,
        cached_attachment_bytes: 512 * 1024,
        ai_cache_count: 4,
        ai_cache_bytes: 64 * 1024,
        metadata_and_index_bytes: 1024 * 1024,
        accounts: vec![],
    };
    assert_eq!(
        evaluate_storage_health(&base_storage).status,
        CheckStatus::Pass
    );
    let wal_over_db = StorageBreakdown {
        db_bytes: 2 * 1024 * 1024,
        wal_bytes: 3 * 1024 * 1024,
        ..base_storage.clone()
    };
    assert_eq!(
        evaluate_storage_health(&wal_over_db).status,
        CheckStatus::Warn
    );
    let wal_over_100mb = StorageBreakdown {
        db_bytes: 200 * 1024 * 1024,
        wal_bytes: 105 * 1024 * 1024,
        ..base_storage
    };
    let warn_storage = evaluate_storage_health(&wal_over_100mb);
    assert_eq!(warn_storage.status, CheckStatus::Warn);
    assert!(
        warn_storage
            .hint
            .as_deref()
            .unwrap_or_default()
            .contains("VACUUM")
    );
}
