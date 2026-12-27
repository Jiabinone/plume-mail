use crate::{DaemonState, rpc};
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
                            handle_unix_client(st, stream).await;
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
async fn handle_unix_client(state: Arc<DaemonState>, stream: tokio::net::UnixStream) {
    let (reader, mut writer) = stream.into_split();
    let mut lines = BufReader::new(reader).lines();

    while let Ok(Some(line)) = lines.next_line().await {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let req: RpcRequest = match serde_json::from_str(trimmed) {
            Ok(r) => r,
            Err(e) => {
                let err = RpcResponse::err("", ERR_INVALID_REQUEST, format!("invalid json: {e}"));
                let _ = write_json_line(&mut writer, &err).await;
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
        .layer(RequestBodyLimitLayer::new(26 * 1024 * 1024))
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
    if body.len() > 25 * 1024 * 1024 {
        return (
            StatusCode::PAYLOAD_TOO_LARGE,
            "attachment exceeds 25 MB limit",
        )
            .into_response();
    }
    let upload_id = uuid::Uuid::new_v4().to_string();
    let filename = q.filename.unwrap_or_else(|| "attachment.bin".to_owned());
    let content_type = q
        .content_type
        .unwrap_or_else(|| "application/octet-stream".to_owned());
    let path = state.uploads_dir.join(&upload_id);
    if let Err(e) = std::fs::write(&path, &body) {
        return (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()).into_response();
    }
    Json(serde_json::json!({
        "upload_id": upload_id,
        "filename": filename,
        "content_type": content_type,
        "size_bytes": body.len(),
        "path": path.display().to_string()
    }))
    .into_response()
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

    let otp = plume_core::extract_verification_code(&from_addr, &subject, &text_body);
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
