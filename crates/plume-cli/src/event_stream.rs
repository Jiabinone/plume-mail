#![forbid(unsafe_code)]

use crate::commands::{CliArgs, ExitCode};
#[cfg(unix)]
use crate::rpc_client::{BoundedLine, default_socket_path, read_bounded_line};
use crate::rpc_client::{HTTP_RPC_CONNECT_TIMEOUT, MAX_UNIX_RPC_RESPONSE_BYTES};
use futures_util::StreamExt;
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::VecDeque;
use std::pin::Pin;
#[cfg(unix)]
use tokio::io::{AsyncWriteExt, BufReader};

type ByteStream = Pin<Box<dyn futures_util::Stream<Item = Result<Vec<u8>, reqwest::Error>> + Send>>;

fn stream_err(code: ExitCode, msg: impl Into<String>) -> (i32, String) {
    (code as i32, msg.into())
}

/// Incremental Server-Sent Events (`text/event-stream`) frame decoder bounded by `max_frame_bytes`.
pub struct SseDecoder {
    max_frame_bytes: usize,
    line_buf: Vec<u8>,
    data_lines: Vec<String>,
    data_bytes: usize,
    first_line: bool,
}

impl SseDecoder {
    pub fn new(max_frame_bytes: usize) -> Self {
        Self {
            max_frame_bytes,
            line_buf: Vec::new(),
            data_lines: Vec::new(),
            data_bytes: 0,
            first_line: true,
        }
    }

    pub fn push_chunk(&mut self, chunk: &[u8]) -> Result<Vec<String>, (i32, String)> {
        let mut events = Vec::new();
        for &b in chunk {
            if b == b'\n' {
                if self.line_buf.last() == Some(&b'\r') {
                    self.line_buf.pop();
                }
                let raw = std::mem::take(&mut self.line_buf);
                let mut line = String::from_utf8(raw).map_err(|_| {
                    stream_err(ExitCode::RemoteError, "invalid utf-8 in sse stream")
                })?;
                if self.first_line {
                    self.first_line = false;
                    if let Some(stripped) = line.strip_prefix('\u{feff}') {
                        line = stripped.to_owned();
                    }
                }
                self.handle_line(&line, &mut events)?;
            } else {
                if self.line_buf.len() + 1 > self.max_frame_bytes {
                    self.line_buf.clear();
                    return Err(stream_err(
                        ExitCode::RemoteError,
                        format!(
                            "sse event frame exceeds maximum size of {} bytes",
                            self.max_frame_bytes
                        ),
                    ));
                }
                self.line_buf.push(b);
            }
        }
        Ok(events)
    }

    fn handle_line(&mut self, line: &str, events: &mut Vec<String>) -> Result<(), (i32, String)> {
        if line.is_empty() {
            if !self.data_lines.is_empty() {
                events.push(std::mem::take(&mut self.data_lines).join("\n"));
                self.data_bytes = 0;
            }
            return Ok(());
        }
        if line.starts_with(':') {
            return Ok(());
        }
        let (field, value) = match line.split_once(':') {
            Some((f, v)) => (f, v.strip_prefix(' ').unwrap_or(v)),
            None => (line, ""),
        };
        if field == "data" {
            self.data_bytes = self.data_bytes.saturating_add(value.len() + 1);
            if self.data_bytes > self.max_frame_bytes {
                self.data_lines.clear();
                self.data_bytes = 0;
                return Err(stream_err(
                    ExitCode::RemoteError,
                    format!(
                        "sse event frame exceeds maximum size of {} bytes",
                        self.max_frame_bytes
                    ),
                ));
            }
            self.data_lines.push(value.to_owned());
        }
        Ok(())
    }
}

/// Checks whether a Unix socket frame is the RPC acknowledgment for `events.subscribe`.
pub(crate) fn check_subscribe_ack(sub_id: &str, val: &Value) -> Option<Result<(), (i32, String)>> {
    if val.get("id").and_then(Value::as_str) != Some(sub_id) {
        return None;
    }
    if let Some(err_obj) = val.get("error") {
        let msg = err_obj
            .get("message")
            .and_then(Value::as_str)
            .unwrap_or("events.subscribe failed");
        return Some(Err(stream_err(ExitCode::RemoteError, msg)));
    }
    (val.get("result")
        .and_then(|r| r.get("subscribed"))
        .and_then(Value::as_bool)
        == Some(true))
    .then_some(Ok(()))
}

/// Shared daemon event stream transport over Unix socket (`events.subscribe`) or HTTP SSE (`/events`).
pub(crate) enum EventStream {
    #[cfg(unix)]
    Unix {
        reader: BufReader<tokio::net::unix::OwnedReadHalf>,
        _writer: tokio::net::unix::OwnedWriteHalf,
        sub_id: String,
    },
    Sse {
        stream: ByteStream,
        decoder: SseDecoder,
        pending: VecDeque<String>,
    },
}

impl EventStream {
    pub(crate) async fn connect(args: &CliArgs) -> Result<Self, (i32, String)> {
        if let Some(base_url) = &args.url {
            return Self::connect_sse(base_url, args.token_file.as_deref()).await;
        }
        #[cfg(unix)]
        {
            let sock_path = args.socket.clone().unwrap_or_else(default_socket_path);
            let stream = tokio::net::UnixStream::connect(&sock_path)
                .await
                .map_err(|_| {
                    stream_err(
                        ExitCode::DaemonUnreachable,
                        format!("cannot connect to {}", sock_path.display()),
                    )
                })?;
            let (r, mut w) = stream.into_split();
            let sub = RpcRequest::new("events.subscribe", json!({}));
            let sub_id = sub.id.clone();
            let payload = serde_json::to_string(&sub).map_err(|e| {
                stream_err(ExitCode::RemoteError, format!("serialize subscribe: {e}"))
            })?;
            w.write_all(format!("{payload}\n").as_bytes())
                .await
                .map_err(|e| {
                    stream_err(ExitCode::DaemonUnreachable, format!("write subscribe: {e}"))
                })?;
            w.flush().await.map_err(|e| {
                stream_err(ExitCode::DaemonUnreachable, format!("flush subscribe: {e}"))
            })?;
            Ok(Self::Unix {
                reader: BufReader::new(r),
                _writer: w,
                sub_id,
            })
        }
        #[cfg(not(unix))]
        {
            Err(stream_err(
                ExitCode::Usage,
                "use --url on non-unix platforms",
            ))
        }
    }

    async fn connect_sse(
        base_url: &str,
        token_file: Option<&std::path::Path>,
    ) -> Result<Self, (i32, String)> {
        let client = reqwest::Client::builder()
            .connect_timeout(HTTP_RPC_CONNECT_TIMEOUT)
            .build()
            .map_err(|e| {
                stream_err(
                    ExitCode::DaemonUnreachable,
                    format!("build http client: {e}"),
                )
            })?;
        let sse_url = format!("{}/events", base_url.trim_end_matches('/'));
        let mut req = client
            .get(&sse_url)
            .header(reqwest::header::ACCEPT, "text/event-stream");
        if let Some(tf) = token_file {
            let tok = std::fs::read_to_string(tf)
                .map_err(|e| stream_err(ExitCode::Auth, format!("read token file: {e}")))?;
            req = req.bearer_auth(tok.trim());
        }
        let resp = req.send().await.map_err(|e| {
            stream_err(
                ExitCode::DaemonUnreachable,
                format!("http sse request failed: {e}"),
            )
        })?;
        let status = resp.status();
        if status == reqwest::StatusCode::UNAUTHORIZED || status == reqwest::StatusCode::FORBIDDEN {
            return Err(stream_err(
                ExitCode::Auth,
                "unauthorized (invalid bearer token)",
            ));
        }
        if !status.is_success() {
            return Err(stream_err(
                ExitCode::RemoteError,
                format!("sse endpoint returned HTTP {status}"),
            ));
        }
        Ok(Self::Sse {
            stream: Box::pin(resp.bytes_stream().map(|res| res.map(|b| b.to_vec()))),
            decoder: SseDecoder::new(MAX_UNIX_RPC_RESPONSE_BYTES),
            pending: VecDeque::new(),
        })
    }

    pub(crate) fn sub_id(&self) -> Option<&str> {
        match self {
            #[cfg(unix)]
            Self::Unix { sub_id, .. } => Some(sub_id.as_str()),
            Self::Sse { .. } => None,
        }
    }

    pub(crate) async fn next_frame(&mut self) -> Result<Option<String>, (i32, String)> {
        match self {
            #[cfg(unix)]
            Self::Unix { reader, .. } => {
                match read_bounded_line(reader, MAX_UNIX_RPC_RESPONSE_BYTES).await {
                    Ok(BoundedLine::Line(line)) => Ok(Some(line)),
                    Ok(BoundedLine::Eof) => Ok(None),
                    Ok(BoundedLine::TooLong) => Err(stream_err(
                        ExitCode::RemoteError,
                        format!(
                            "event frame exceeds maximum size of {MAX_UNIX_RPC_RESPONSE_BYTES} bytes"
                        ),
                    )),
                    Ok(BoundedLine::InvalidUtf8) => Err(stream_err(
                        ExitCode::RemoteError,
                        "event frame contains invalid UTF-8",
                    )),
                    Err(e) => Err(stream_err(
                        ExitCode::DaemonUnreachable,
                        format!("event stream read failed: {e}"),
                    )),
                }
            }
            Self::Sse {
                stream,
                decoder,
                pending,
            } => loop {
                if let Some(frame) = pending.pop_front() {
                    return Ok(Some(frame));
                }
                match stream.next().await {
                    Some(Ok(chunk)) => pending.extend(decoder.push_chunk(&chunk)?),
                    Some(Err(e)) => {
                        return Err(stream_err(
                            ExitCode::DaemonUnreachable,
                            format!("sse stream read failed: {e}"),
                        ));
                    }
                    None => return Ok(None),
                }
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sse_decoder_handles_chunk_splits_bom_crlf_lf_and_multiline_data() {
        let mut dec = SseDecoder::new(512);
        let bom_prefix = b"\xef\xbb\xbf: comment\r\n\r\ndata: {\"a\":";
        assert!(dec.push_chunk(bom_prefix).unwrap().is_empty());
        assert_eq!(dec.push_chunk(b"1}\r\n\n").unwrap(), vec!["{\"a\":1}"]);

        let multi = b"event: otp\nid: 9\ndata: line1\ndata:line2\n\n";
        assert_eq!(dec.push_chunk(multi).unwrap(), vec!["line1\nline2"]);
    }

    #[test]
    fn sse_decoder_rejects_oversized_line_and_oversized_multiline_payload() {
        let mut line_dec = SseDecoder::new(12);
        let err = line_dec
            .push_chunk(b"data: 0123456789abcdef\n\n")
            .expect_err("single oversized line must fail");
        assert_eq!(err.0, ExitCode::RemoteError as i32);

        let mut multi_dec = SseDecoder::new(12);
        assert!(multi_dec.push_chunk(b"data: 12345\n").unwrap().is_empty());
        let err2 = multi_dec
            .push_chunk(b"data: 6789012\n\n")
            .expect_err("accumulated multiline data must fail");
        assert_eq!(err2.0, ExitCode::RemoteError as i32);
    }

    #[test]
    fn sse_decoder_rejects_invalid_utf8() {
        let mut dec = SseDecoder::new(64);
        let err = dec
            .push_chunk(b"data: \xff\xfe\n\n")
            .expect_err("invalid utf8 must fail");
        assert_eq!(err.0, ExitCode::RemoteError as i32);
    }

    #[test]
    fn check_subscribe_ack_handles_match_error_and_non_matching_frames() {
        assert!(
            check_subscribe_ack(
                "sub-1",
                &json!({"id": "other", "result": {"subscribed": true}})
            )
            .is_none()
        );
        assert!(
            check_subscribe_ack(
                "sub-1",
                &json!({"id": "sub-1", "result": {"subscribed": false}})
            )
            .is_none()
        );

        let ok = check_subscribe_ack(
            "sub-1",
            &json!({"id": "sub-1", "result": {"subscribed": true}}),
        )
        .expect("matching ack should resolve");
        assert!(ok.is_ok());

        let err = check_subscribe_ack(
            "sub-1",
            &json!({"id": "sub-1", "error": {"code": -32000, "message": "denied"}}),
        )
        .expect("matching error should resolve")
        .expect_err("error ack must return Err");
        assert_eq!(err, (ExitCode::RemoteError as i32, "denied".to_owned()));
    }
}
