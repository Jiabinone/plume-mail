use crate::{DaemonState, attachments, rpc};
use axum::{
    Json, Router,
    body::Bytes,
    extract::{Query, State},
    http::{HeaderMap, StatusCode},
    response::{
        IntoResponse, Response,
        sse::{Event, KeepAlive, Sse},
    },
    routing::{get, post},
};
use futures_util::stream::Stream;
use mail_parser::MessageParser;
use plume_protocol::{DaemonEvent, ERR_INVALID_REQUEST, RpcRequest, RpcResponse};
use serde::Deserialize;
use std::convert::Infallible;
use std::path::PathBuf;
use std::sync::Arc;
use subtle::ConstantTimeEq;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio_stream::{StreamExt, wrappers::BroadcastStream};
use tower_http::cors::{Any, CorsLayer};
use tower_http::limit::RequestBodyLimitLayer;

#[cfg(unix)]
pub async fn serve_unix_socket(
    state: Arc<DaemonState>,
    socket_path: PathBuf,
) -> std::io::Result<()> {
    serve_unix_socket_with_limit(state, socket_path, MAX_UNIX_RPC_LINE_BYTES).await
}

#[cfg(unix)]
async fn serve_unix_socket_with_limit(
    state: Arc<DaemonState>,
    socket_path: PathBuf,
    max_line_bytes: usize,
) -> std::io::Result<()> {
    use std::os::unix::fs::PermissionsExt;
    use tokio::net::UnixListener;

    if let Some(parent) = socket_path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    if socket_path.exists() {
        // Only remove stale socket if nothing is actively listening on it.
        match tokio::net::UnixStream::connect(&socket_path).await {
            Ok(_) => {
                return Err(std::io::Error::new(
                    std::io::ErrorKind::AddrInUse,
                    format!(
                        "another plume daemon is already listening on {}",
                        socket_path.display()
                    ),
                ));
            }
            Err(_) => {
                let _ = std::fs::remove_file(&socket_path);
            }
        }
    }

    let listener = UnixListener::bind(&socket_path)?;
    std::fs::set_permissions(&socket_path, std::fs::Permissions::from_mode(0o600))?;
    tracing::info!(
        "plume daemon listening on unix socket {}",
        socket_path.display()
    );

    let mut shutdown_rx = state.shutdown_tx.subscribe();
    loop {
        tokio::select! {
            _ = shutdown_rx.changed() => {
                if *shutdown_rx.borrow() {
                    break;
                }
            }
            accepted = listener.accept() => {
                match accepted {
                    Ok((stream, _)) => {
                        let st = Arc::clone(&state);
                        tokio::spawn(async move {
                            handle_unix_client_with_limit(st, stream, max_line_bytes).await;
                        });
                    }
                    Err(e) => tracing::warn!("unix accept error: {e}"),
                }
            }
        }
    }
    let _ = std::fs::remove_file(&socket_path);
    Ok(())
}

#[cfg(unix)]
const MAX_UNIX_RPC_LINE_BYTES: usize = 16 * 1024 * 1024;

#[cfg(unix)]
enum BoundedLine {
    Line(String),
    TooLong,
    InvalidUtf8,
    Eof,
}

#[cfg(unix)]
async fn read_bounded_line<R: tokio::io::AsyncBufRead + Unpin>(
    reader: &mut R,
    max_bytes: usize,
) -> std::io::Result<BoundedLine> {
    let mut buf = Vec::new();
    loop {
        let available = reader.fill_buf().await?;
        if available.is_empty() {
            if buf.is_empty() {
                return Ok(BoundedLine::Eof);
            }
            if buf.last() == Some(&b'\r') {
                buf.pop();
            }
            return Ok(match String::from_utf8(buf) {
                Ok(s) => BoundedLine::Line(s),
                Err(_) => BoundedLine::InvalidUtf8,
            });
        }

        if let Some(newline_pos) = available.iter().position(|&b| b == b'\n') {
            if buf.len() + newline_pos > max_bytes {
                reader.consume(newline_pos + 1);
                return Ok(BoundedLine::TooLong);
            }
            buf.extend_from_slice(&available[..newline_pos]);
            reader.consume(newline_pos + 1);
            if buf.last() == Some(&b'\r') {
                buf.pop();
            }
            return Ok(match String::from_utf8(buf) {
                Ok(s) => BoundedLine::Line(s),
                Err(_) => BoundedLine::InvalidUtf8,
            });
        }

        let len = available.len();
        if buf.len() + len > max_bytes {
            reader.consume(len);
            return Ok(BoundedLine::TooLong);
        }
        buf.extend_from_slice(available);
        reader.consume(len);
    }
}

#[cfg(unix)]
async fn handle_unix_client_with_limit(
    state: Arc<DaemonState>,
    stream: tokio::net::UnixStream,
    max_line_bytes: usize,
) {
    let (reader, mut writer) = stream.into_split();
    let mut reader = BufReader::new(reader);

    loop {
        let line = match read_bounded_line(&mut reader, max_line_bytes).await {
            Ok(BoundedLine::Line(l)) => l,
            Ok(BoundedLine::TooLong) => {
                let err = RpcResponse::err(
                    "",
                    ERR_INVALID_REQUEST,
                    format!(
                        "request line exceeds maximum size of {} bytes",
                        max_line_bytes
                    ),
                );
                let _ = write_json_line(&mut writer, &err).await;
                let _ = writer.shutdown().await;
                return;
            }
            Ok(BoundedLine::InvalidUtf8) => {
                let err = RpcResponse::err("", ERR_INVALID_REQUEST, "invalid utf-8 in request");
                if write_json_line(&mut writer, &err).await.is_err() {
                    return;
                }
                continue;
            }
            Ok(BoundedLine::Eof) | Err(_) => return,
        };
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let req: RpcRequest = match serde_json::from_str(trimmed) {
            Ok(r) => r,
            Err(e) => {
                let err = RpcResponse::err("", ERR_INVALID_REQUEST, format!("invalid json: {e}"));
                if write_json_line(&mut writer, &err).await.is_err() {
                    return;
                }
                continue;
            }
        };

        if req.method == "events.subscribe" {
            let ack = RpcResponse::ok(req.id, serde_json::json!({ "subscribed": true }));
            if write_json_line(&mut writer, &ack).await.is_err() {
                return;
            }
            let mut rx = state.events_tx.subscribe();
            let mut shutdown_rx = state.shutdown_tx.subscribe();
            let mut heartbeat = tokio::time::interval(std::time::Duration::from_secs(25));
            heartbeat.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
            loop {
                tokio::select! {
                    _ = shutdown_rx.changed() => {
                        if *shutdown_rx.borrow() { break; }
                    }
                    _ = heartbeat.tick() => {
                        let hb = DaemonEvent::Heartbeat { ts: time::OffsetDateTime::now_utc().unix_timestamp() };
                        if write_json_line(&mut writer, &hb).await.is_err() {
                            return;
                        }
                    }
                    ev = rx.recv() => {
                        match ev {
                            Ok(event) => {
                                if write_json_line(&mut writer, &event).await.is_err() {
                                    return;
                                }
                            }
                            Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                            Err(_) => break,
                        }
                    }
                }
            }
            return;
        }

        let resp = rpc::dispatch_rpc(&state, req).await;
        if write_json_line(&mut writer, &resp).await.is_err() {
            return;
        }
    }
}

async fn write_json_line<W: AsyncWriteExt + Unpin, T: serde::Serialize>(
    writer: &mut W,
    val: &T,
) -> std::io::Result<()> {
    let mut s = serde_json::to_string(val).unwrap_or_else(|_| "{}".to_owned());
    s.push('\n');
    writer.write_all(s.as_bytes()).await?;
    writer.flush().await
}

pub fn build_http_router(state: Arc<DaemonState>) -> Router {
    Router::new()
        .route("/healthz", get(healthz))
        .route("/rpc", post(http_rpc))
        .route("/events", get(http_sse))
        .route("/api/attachments/upload", post(http_upload_attachment))
        .route("/api/tempmail/inbound", post(http_tempmail_inbound))
        .layer(axum::extract::DefaultBodyLimit::max(36 * 1024 * 1024))
        .layer(RequestBodyLimitLayer::new(36 * 1024 * 1024))
        .layer(
            CorsLayer::new()
                .allow_origin(Any)
                .allow_methods(Any)
                .allow_headers(Any),
        )
        .with_state(state)
}

pub async fn serve_http(state: Arc<DaemonState>, listen_addr: String) -> std::io::Result<()> {
    let listener = tokio::net::TcpListener::bind(&listen_addr).await?;
    tracing::info!("plume daemon listening on http://{listen_addr}");
    let router = build_http_router(Arc::clone(&state));
    let mut shutdown_rx = state.shutdown_tx.subscribe();
    axum::serve(listener, router)
        .with_graceful_shutdown(async move {
            let _ = shutdown_rx.changed().await;
        })
        .await
}

async fn healthz() -> impl IntoResponse {
    Json(serde_json::json!({ "ok": true, "service": "plume-daemon" }))
}

#[derive(Deserialize)]
struct TokenQuery {
    token: Option<String>,
}

fn check_bearer_auth(state: &DaemonState, headers: &HeaderMap, query_token: Option<&str>) -> bool {
    let Some(expected) = &state.api_token else {
        return true;
    };
    let provided = headers
        .get(axum::http::header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|s| s.strip_prefix("Bearer "))
        .or(query_token);
    let Some(provided) = provided else {
        return false;
    };
    let a = provided.as_bytes();
    let b = expected.expose().as_bytes();
    a.len() == b.len() && bool::from(a.ct_eq(b))
}

async fn http_rpc(
    State(state): State<Arc<DaemonState>>,
    headers: HeaderMap,
    Json(req): Json<RpcRequest>,
) -> Response {
    if !check_bearer_auth(&state, &headers, None) {
        return (
            StatusCode::UNAUTHORIZED,
            Json(serde_json::json!({ "error": "unauthorized" })),
        )
            .into_response();
    }
    let resp = rpc::dispatch_rpc(&state, req).await;
    Json(resp).into_response()
}

async fn http_sse(
    State(state): State<Arc<DaemonState>>,
    headers: HeaderMap,
    Query(q): Query<TokenQuery>,
) -> Result<Sse<impl Stream<Item = Result<Event, Infallible>>>, StatusCode> {
    if !check_bearer_auth(&state, &headers, q.token.as_deref()) {
        return Err(StatusCode::UNAUTHORIZED);
    }
    let rx = state.events_tx.subscribe();
    let stream = BroadcastStream::new(rx).filter_map(|item| match item {
        Ok(ev) => {
            let json = serde_json::to_string(&ev).unwrap_or_else(|_| "{}".to_owned());
            Some(Ok(Event::default().data(json)))
        }
        Err(_) => None,
    });
    Ok(Sse::new(stream).keep_alive(KeepAlive::new().interval(std::time::Duration::from_secs(25))))
}

#[derive(Deserialize)]
struct UploadQuery {
    filename: Option<String>,
    content_type: Option<String>,
}

async fn http_upload_attachment(
    State(state): State<Arc<DaemonState>>,
    headers: HeaderMap,
    Query(q): Query<UploadQuery>,
    body: Bytes,
) -> Response {
    if !check_bearer_auth(&state, &headers, None) {
        return StatusCode::UNAUTHORIZED.into_response();
    }
    let raw_filename = q.filename.as_deref().unwrap_or("attachment.bin");
    match attachments::store_uploaded_attachment(
        &state.uploads_dir,
        raw_filename,
        q.content_type.as_deref(),
        &body,
    ) {
        Ok(res) => Json(res).into_response(),
        Err(attachments::AttachmentStoreError::TooLarge(msg)) => {
            (StatusCode::PAYLOAD_TOO_LARGE, msg).into_response()
        }
        Err(attachments::AttachmentStoreError::Io(msg)) => {
            (StatusCode::INTERNAL_SERVER_ERROR, msg).into_response()
        }
    }
}

#[derive(Deserialize)]
struct TempInboundPayload {
    to: String,
    from: Option<String>,
    subject: Option<String>,
    text: Option<String>,
    html: Option<String>,
    raw_rfc822: Option<String>,
}

async fn http_tempmail_inbound(
    State(state): State<Arc<DaemonState>>,
    headers: HeaderMap,
    Json(payload): Json<TempInboundPayload>,
) -> Response {
    if let Some(expected) = &state.webhook_secret {
        let provided = headers
            .get("x-plume-webhook-secret")
            .and_then(|v| v.to_str().ok())
            .unwrap_or("");
        let a = provided.as_bytes();
        let b = expected.expose().as_bytes();
        if a.len() != b.len() || !bool::from(a.ct_eq(b)) {
            return StatusCode::UNAUTHORIZED.into_response();
        }
    }

    let (from_addr, subject, text_body, html_body) = if let Some(raw) = &payload.raw_rfc822 {
        if let Some(parsed) = MessageParser::default().parse(raw.as_bytes()) {
            let from = parsed
                .from()
                .and_then(|f| f.first())
                .and_then(|a| a.address())
                .unwrap_or("unknown@external")
                .to_owned();
            let subj = parsed.subject().unwrap_or("(No Subject)").to_owned();
            let txt = parsed
                .body_text(0)
                .map(|s| s.into_owned())
                .unwrap_or_default();
            let html = parsed.body_html(0).map(|s| s.into_owned());
            (from, subj, txt, html)
        } else {
            (
                payload
                    .from
                    .unwrap_or_else(|| "unknown@external".to_owned()),
                payload.subject.unwrap_or_else(|| "(No Subject)".to_owned()),
                raw.clone(),
                None,
            )
        }
    } else {
        (
            payload
                .from
                .unwrap_or_else(|| "unknown@external".to_owned()),
            payload.subject.unwrap_or_else(|| "(No Subject)".to_owned()),
            payload.text.unwrap_or_default(),
            payload.html,
        )
    };

    let otp = plume_core::extract_verification_code_rich(&plume_core::OtpExtractionInput {
        from_addr: &from_addr,
        from_name: None,
        subject: &subject,
        text_body: &text_body,
        html_body: html_body.as_deref(),
    })
    .extracted;
    let otp_code = otp.as_ref().map(|o| o.code.clone());
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    match state
        .store
        .insert_temp_message(
            payload.to, from_addr, subject, text_body, html_body, otp_code, now,
        )
        .await
    {
        Ok(msg) => {
            let _ = state.events_tx.send(DaemonEvent::TempMailReceived {
                alias_id: msg.alias_id.clone(),
                message: msg.clone(),
            });
            Json(msg).into_response()
        }
        Err(e) => (StatusCode::NOT_FOUND, e.to_string()).into_response(),
    }
}

#[cfg(all(test, unix))]
mod tests {
    use super::*;
    use crate::{DaemonConfig, ServeMode};
    use plume_core::Vault;
    use plume_store::Store;
    use std::collections::{HashMap, HashSet};
    use std::time::{Duration, Instant};
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
    use tokio::net::UnixStream;
    use tokio::sync::{Mutex, broadcast, watch};

    async fn spawn_test_unix_server() -> (
        Arc<DaemonState>,
        PathBuf,
        PathBuf,
        tokio::task::JoinHandle<()>,
    ) {
        spawn_test_unix_server_with_limit(MAX_UNIX_RPC_LINE_BYTES).await
    }

    async fn spawn_test_unix_server_with_limit(
        max_line_bytes: usize,
    ) -> (
        Arc<DaemonState>,
        PathBuf,
        PathBuf,
        tokio::task::JoinHandle<()>,
    ) {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-srv-test-{short}"));
        let uploads_dir = dir.join("uploads");
        std::fs::create_dir_all(&uploads_dir).unwrap();
        let sock_path = dir.join("daemon.sock");
        let store = Store::open_in_memory().unwrap();
        let vault = Vault::open_in_dir(&dir).unwrap();
        let (events_tx, _) = broadcast::channel(64);
        let (shutdown_tx, _) = watch::channel(false);
        let (sync_config_tx, _) = watch::channel(0u64);
        let state = Arc::new(DaemonState {
            config: DaemonConfig {
                home_dir: dir.clone(),
                mode: ServeMode::Socket,
                socket_path: Some(sock_path.clone()),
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

        let st = Arc::clone(&state);
        let sp = sock_path.clone();
        let handle = tokio::spawn(async move {
            serve_unix_socket_with_limit(st, sp, max_line_bytes)
                .await
                .unwrap();
        });

        for _ in 0..200 {
            if sock_path.exists() && UnixStream::connect(&sock_path).await.is_ok() {
                break;
            }
            tokio::time::sleep(Duration::from_millis(2)).await;
        }
        (state, dir, sock_path, handle)
    }

    #[tokio::test]
    async fn unix_socket_roundtrip_and_malformed_json_recovery() {
        let (state, dir, sock_path, handle) = spawn_test_unix_server().await;
        let stream = UnixStream::connect(&sock_path).await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);

        w.write_all(b"{not-valid-json\n").await.unwrap();
        w.flush().await.unwrap();
        let mut line = String::new();
        reader.read_line(&mut line).await.unwrap();
        let err_resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert_eq!(err_resp.error.unwrap().code, ERR_INVALID_REQUEST);

        let ping = serde_json::to_string(&RpcRequest::new("ping", serde_json::json!({}))).unwrap();
        w.write_all(format!("{ping}\n").as_bytes()).await.unwrap();
        w.flush().await.unwrap();
        line.clear();
        reader.read_line(&mut line).await.unwrap();
        let ok_resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert!(ok_resp.error.is_none());
        assert_eq!(ok_resp.result.unwrap()["pong"], true);

        let _ = state.shutdown_tx.send(true);
        let _ = handle.await;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn unix_socket_rejects_oversized_line_with_newline_and_closes() {
        assert_eq!(MAX_UNIX_RPC_LINE_BYTES, 16 * 1024 * 1024);
        const TEST_LIMIT: usize = 64 * 1024;
        let (state, dir, sock_path, handle) = spawn_test_unix_server_with_limit(TEST_LIMIT).await;
        let stream = UnixStream::connect(&sock_path).await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);

        let mut oversized = vec![b'x'; TEST_LIMIT + 128];
        oversized.push(b'\n');
        w.write_all(&oversized).await.unwrap();
        w.flush().await.unwrap();

        let mut line = String::new();
        let n = tokio::time::timeout(Duration::from_secs(3), reader.read_line(&mut line))
            .await
            .expect("server must respond promptly to oversized line")
            .unwrap();
        assert!(n > 0);
        let err_resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert_eq!(err_resp.error.unwrap().code, ERR_INVALID_REQUEST);

        line.clear();
        let eof = tokio::time::timeout(Duration::from_secs(3), reader.read_line(&mut line))
            .await
            .expect("server must close connection after oversized line");
        match eof {
            Ok(0) => {}
            Err(e) if e.kind() == std::io::ErrorKind::ConnectionReset => {}
            other => panic!("socket must be closed after oversized line error, got {other:?}"),
        }

        let _ = state.shutdown_tx.send(true);
        let _ = handle.await;
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn unix_socket_rejects_oversized_line_without_newline_and_closes() {
        assert_eq!(MAX_UNIX_RPC_LINE_BYTES, 16 * 1024 * 1024);
        const TEST_LIMIT: usize = 64 * 1024;
        let (state, dir, sock_path, handle) = spawn_test_unix_server_with_limit(TEST_LIMIT).await;
        let stream = UnixStream::connect(&sock_path).await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);

        let oversized = vec![b'y'; TEST_LIMIT + 8 * 1024];
        // Write concurrently while keeping write half open; bounded reader must reject without waiting for '\n'.
        let writer_task = tokio::spawn(async move {
            let _ = w.write_all(&oversized).await;
            let _ = w.flush().await;
            w
        });

        let mut line = String::new();
        let n = tokio::time::timeout(Duration::from_secs(3), reader.read_line(&mut line))
            .await
            .expect("server must reject oversized unterminated line without waiting for newline")
            .unwrap();
        assert!(n > 0);
        let err_resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert_eq!(err_resp.error.unwrap().code, ERR_INVALID_REQUEST);

        line.clear();
        let eof = tokio::time::timeout(Duration::from_secs(3), reader.read_line(&mut line))
            .await
            .expect("server must close connection after oversized unterminated line");
        match eof {
            Ok(0) => {}
            Err(e) if e.kind() == std::io::ErrorKind::ConnectionReset => {}
            other => {
                panic!("socket must be closed after oversized unterminated line, got {other:?}")
            }
        }

        writer_task.abort();

        let _ = state.shutdown_tx.send(true);
        let _ = handle.await;
        let _ = std::fs::remove_dir_all(&dir);
    }
}
