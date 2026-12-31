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
