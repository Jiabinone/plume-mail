use plume_protocol::{RpcRequest, RpcResponse};
use serde_json::{Value, json};
use std::path::PathBuf;
#[cfg(unix)]
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

use crate::commands::{CliArgs, ExitCode};

fn default_socket_path() -> PathBuf {
    if let Ok(custom) = std::env::var("PLUME_HOME")
        && !custom.trim().is_empty()
    {
        return PathBuf::from(custom).join("plume.sock");
    }
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home).join(".plume").join("plume.sock");
    }
    PathBuf::from(".plume/plume.sock")
}

pub(crate) async fn call_rpc_ok(
    args: &CliArgs,
    method: &str,
    params: Value,
) -> Result<Value, (i32, String)> {
    let req = RpcRequest::new(method, params);
    let resp = send_rpc(args, &req).await?;
    if let Some(err) = resp.error {
        let code = match err.code {
            plume_protocol::ERR_AUTH => ExitCode::Auth as i32,
            plume_protocol::ERR_NOT_FOUND => ExitCode::NotFound as i32,
            _ => ExitCode::RemoteError as i32,
        };
        return Err((code, format!("rpc error ({}): {}", err.code, err.message)));
    }
    Ok(resp.result.unwrap_or(Value::Null))
}

pub(crate) const HTTP_RPC_CONNECT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
pub(crate) const HTTP_RPC_REQUEST_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(60);
#[cfg(unix)]
pub(crate) const UNIX_RPC_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(60);
#[cfg(unix)]
pub(crate) const MAX_UNIX_RPC_RESPONSE_BYTES: usize = 16 * 1024 * 1024;

pub(crate) fn build_http_rpc_client() -> Result<reqwest::Client, (i32, String)> {
    reqwest::Client::builder()
        .connect_timeout(HTTP_RPC_CONNECT_TIMEOUT)
        .timeout(HTTP_RPC_REQUEST_TIMEOUT)
        .build()
        .map_err(|e| {
            (
                ExitCode::DaemonUnreachable as i32,
                format!("build http client: {e}"),
            )
        })
}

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
pub(crate) async fn send_unix_rpc_with_limits(
    sock_path: &std::path::Path,
    req: &RpcRequest,
    timeout: std::time::Duration,
    max_response_bytes: usize,
) -> Result<RpcResponse, (i32, String)> {
    let mut line = serde_json::to_string(req).map_err(|e| {
        (
            ExitCode::Usage as i32,
            format!("serialize rpc request: {e}"),
        )
    })?;
    line.push('\n');

    let rpc_fut = async {
        let stream = tokio::net::UnixStream::connect(sock_path)
            .await
            .map_err(|e| {
                (
                    ExitCode::DaemonUnreachable as i32,
                    format!(
                        "cannot connect to daemon socket {}: {e}",
                        sock_path.display()
                    ),
                )
            })?;
        let (r, mut w) = stream.into_split();
        w.write_all(line.as_bytes())
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;
        w.flush()
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?;

        let mut reader = BufReader::new(r);
        let resp_line = match read_bounded_line(&mut reader, max_response_bytes)
            .await
            .map_err(|e| (ExitCode::DaemonUnreachable as i32, e.to_string()))?
        {
            BoundedLine::Line(l) => l,
            BoundedLine::TooLong => {
                return Err((
                    ExitCode::RemoteError as i32,
                    format!(
                        "daemon rpc response exceeds maximum size of {max_response_bytes} bytes"
                    ),
                ));
            }
            BoundedLine::InvalidUtf8 => {
                return Err((
                    ExitCode::RemoteError as i32,
                    "invalid utf-8 in daemon rpc response".to_owned(),
                ));
            }
            BoundedLine::Eof => {
                return Err((
                    ExitCode::RemoteError as i32,
                    "daemon closed unix socket before sending response".to_owned(),
                ));
            }
        };

        serde_json::from_str(&resp_line).map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid daemon json: {e}"),
            )
        })
    };

    tokio::time::timeout(timeout, rpc_fut).await.map_err(|_| {
        (
            ExitCode::DaemonUnreachable as i32,
            format!("daemon unix rpc timed out after {}s", timeout.as_secs_f64()),
        )
    })?
}

pub(crate) async fn send_rpc(
    args: &CliArgs,
    req: &RpcRequest,
) -> Result<RpcResponse, (i32, String)> {
    if let Some(base_url) = &args.url {
        let client = build_http_rpc_client()?;
        let mut http_req = client
            .post(format!("{}/rpc", base_url.trim_end_matches('/')))
            .json(req);
        if let Some(tf) = &args.token_file {
            let tok = std::fs::read_to_string(tf)
                .map_err(|e| (ExitCode::Auth as i32, format!("read token file: {e}")))?;
            http_req = http_req.bearer_auth(tok.trim());
        }
        let resp = http_req.send().await.map_err(|e| {
            (
                ExitCode::DaemonUnreachable as i32,
                format!("http request failed: {e}"),
            )
        })?;
        if resp.status() == reqwest::StatusCode::UNAUTHORIZED {
            return Err((
                ExitCode::Auth as i32,
                "unauthorized (invalid bearer token)".to_owned(),
            ));
        }
        return resp.json::<RpcResponse>().await.map_err(|e| {
            (
                ExitCode::RemoteError as i32,
                format!("invalid rpc response: {e}"),
            )
        });
    }

    #[cfg(unix)]
    {
        let sock_path = args.socket.clone().unwrap_or_else(default_socket_path);
        send_unix_rpc_with_limits(
            &sock_path,
            req,
            UNIX_RPC_TIMEOUT,
            MAX_UNIX_RPC_RESPONSE_BYTES,
        )
        .await
    }
    #[cfg(not(unix))]
    {
        Err((
            ExitCode::Usage as i32,
            "use --url on non-unix platforms".to_owned(),
        ))
    }
}

#[cfg(unix)]
pub(crate) async fn run_unix_watch_with_limit<W, E>(
    sock_path: &std::path::Path,
    max_bytes: usize,
    out: &mut W,
    err: &mut E,
) -> i32
where
    W: std::io::Write,
    E: std::io::Write,
{
    let Ok(stream) = tokio::net::UnixStream::connect(sock_path).await else {
        let _ = writeln!(err, "error: cannot connect to {}", sock_path.display());
        return ExitCode::DaemonUnreachable as i32;
    };
    let (r, mut w) = stream.into_split();
    let sub = RpcRequest::new("events.subscribe", json!({}));
    let Ok(payload) = serde_json::to_string(&sub) else {
        let _ = writeln!(err, "error: failed to serialize subscribe request");
        return ExitCode::RemoteError as i32;
    };
    if let Err(e) = w.write_all(format!("{payload}\n").as_bytes()).await {
        let _ = writeln!(err, "error: failed writing subscribe request: {e}");
        return ExitCode::DaemonUnreachable as i32;
    }
    let mut reader = BufReader::new(r);
    loop {
        match read_bounded_line(&mut reader, max_bytes).await {
            Ok(BoundedLine::Line(line)) => {
                if let Err(e) = writeln!(out, "{line}") {
                    let _ = writeln!(err, "error: failed writing watch output: {e}");
                    return ExitCode::RemoteError as i32;
                }
            }
            Ok(BoundedLine::Eof) => return ExitCode::Ok as i32,
            Ok(BoundedLine::TooLong) => {
                let _ = writeln!(
                    err,
                    "error: watch event frame exceeds maximum size of {max_bytes} bytes"
                );
                return ExitCode::RemoteError as i32;
            }
            Ok(BoundedLine::InvalidUtf8) => {
                let _ = writeln!(err, "error: watch event frame contains invalid UTF-8");
                return ExitCode::RemoteError as i32;
            }
            Err(e) => {
                let _ = writeln!(err, "error: watch stream read failed: {e}");
                return ExitCode::DaemonUnreachable as i32;
            }
        }
    }
}

pub(crate) async fn run_watch(args: &CliArgs) -> i32 {
    #[cfg(unix)]
    if args.url.is_none() {
        let sock_path = args.socket.clone().unwrap_or_else(default_socket_path);
        let mut stdout = std::io::stdout();
        let mut stderr = std::io::stderr();
        return run_unix_watch_with_limit(
            &sock_path,
            MAX_UNIX_RPC_RESPONSE_BYTES,
            &mut stdout,
            &mut stderr,
        )
        .await;
    }
    eprintln!("remote SSE watch: use curl -N -H 'Authorization: Bearer <token>' <url>/events");
    ExitCode::Ok as i32
}

pub(crate) async fn run_oauth_authorize(
    provider_name: &str,
    client_id: &str,
    token_file: &std::path::Path,
    listen: &str,
) -> i32 {
    let provider = match plume_oauth::OAuthProviderConfig::by_name(provider_name) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("error: {e}");
            return ExitCode::Usage as i32;
        }
    };
    let pkce = plume_oauth::generate_pkce();
    let redirect_uri = format!("http://{listen}/callback");
    let auth_url =
        match plume_oauth::build_authorize_url(&provider, client_id, &redirect_uri, &pkce) {
            Ok(u) => u,
            Err(e) => {
                eprintln!("error: {e}");
                return ExitCode::Usage as i32;
            }
        };
    println!("Open this URL in your browser to authorize Plume:\n\n  {auth_url}\n");
    println!("Waiting for callback on {redirect_uri} ...");
    let code = match plume_oauth::capture_loopback_code(listen, &pkce.state).await {
        Ok(c) => c,
        Err(e) => {
            eprintln!("error capturing callback: {e}");
            return ExitCode::Auth as i32;
        }
    };
    match plume_oauth::exchange_code(
        &provider,
        client_id,
        None,
        &redirect_uri,
        &code,
        &pkce.verifier,
        None,
    )
    .await
    {
        Ok(tokens) => {
            if let Err(e) = tokens.save(token_file) {
                eprintln!("error saving token file: {e}");
                return ExitCode::RemoteError as i32;
            }
            println!("Saved OAuth2 token to {}", token_file.display());
            ExitCode::Ok as i32
        }
        Err(e) => {
            eprintln!("token exchange failed: {e}");
            ExitCode::Auth as i32
        }
    }
}
