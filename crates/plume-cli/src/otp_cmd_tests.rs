use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::otp_cmd::{
    ClipboardWriter, OtpCommandArgs, OtpEntry, filter_and_sort_otps, format_age, format_otp_table,
    matches_service, parse_otp_event, parse_otp_list, run_otp_with_deps,
};
use clap::Parser;
use plume_core::EmailAddress;
use plume_protocol::{RpcRequest, RpcResponse};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

struct MockClipboard {
    copied: Vec<String>,
    fail_with: Option<String>,
}

impl MockClipboard {
    fn ok() -> Self {
        Self {
            copied: Vec::new(),
            fail_with: None,
        }
    }
    fn failing(msg: &str) -> Self {
        Self {
            copied: Vec::new(),
            fail_with: Some(msg.to_owned()),
        }
    }
}

impl ClipboardWriter for MockClipboard {
    fn copy_text(&mut self, text: &str) -> Result<(), String> {
        if let Some(err) = &self.fail_with {
            return Err(err.clone());
        }
        self.copied.push(text.to_owned());
        Ok(())
    }
}

#[cfg(unix)]
fn short_otp_socket_dir() -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("po-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    (dir.clone(), dir.join("s.sock"))
}

fn otp_cli_args(sock: PathBuf, json_mode: bool, opts: OtpCommandArgs) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: Some(sock),
        url: None,
        token_file: None,
        command: CliCommand::Otp(opts),
    }
}

#[cfg(unix)]
async fn read_rpc_req(
    r: tokio::net::unix::OwnedReadHalf,
) -> (RpcRequest, BufReader<tokio::net::unix::OwnedReadHalf>) {
    let mut reader = BufReader::new(r);
    let mut line = String::new();
    reader.read_line(&mut line).await.unwrap();
    let req: RpcRequest = serde_json::from_str(line.trim()).unwrap();
    (req, reader)
}

#[cfg(unix)]
async fn write_json_line(w: &mut tokio::net::unix::OwnedWriteHalf, val: &impl serde::Serialize) {
    w.write_all(format!("{}\n", serde_json::to_string(val).unwrap()).as_bytes())
        .await
        .unwrap();
    w.flush().await.unwrap();
}

#[test]
fn otp_cli_args_parse_defaults_and_all_flags() {
    let bare = CliArgs::try_parse_from(["plume", "otp"]).expect("parse bare plume otp");
    match bare.command {
        CliCommand::Otp(opts) => assert_eq!(opts, OtpCommandArgs::default()),
        other => panic!("expected Otp, got {other:?}"),
    }

    let raw = CliArgs::try_parse_from(["plume", "otp", "--latest", "--raw"]).unwrap();
    match raw.command {
        CliCommand::Otp(opts) => assert!(opts.latest && opts.raw),
        other => panic!("expected Otp, got {other:?}"),
    }

    let copy_cmd = CliArgs::try_parse_from([
        "plume",
        "otp",
        "--service",
        "github",
        "--max-age",
        "600",
        "--copy",
    ])
    .unwrap();
    match copy_cmd.command {
        CliCommand::Otp(opts) => {
            assert_eq!(opts.service.as_deref(), Some("github"));
            assert_eq!(opts.max_age, Some(600));
            assert!(opts.copy);
        }
        other => panic!("expected Otp, got {other:?}"),
    }

    let wait_cmd = CliArgs::try_parse_from([
        "plume",
        "--json",
        "otp",
        "--wait",
        "--timeout",
        "30",
        "--fresh-only",
        "--limit",
        "25",
    ])
    .unwrap();
    assert!(wait_cmd.json);
    match wait_cmd.command {
        CliCommand::Otp(opts) => {
            assert!(opts.wait && opts.fresh_only);
            assert_eq!(opts.timeout, 30);
            assert_eq!(opts.limit, 25);
        }
        other => panic!("expected Otp, got {other:?}"),
    }
}

#[test]
fn otp_filtering_by_service_max_age_and_newest_sort() {
    let payload = json!([
        {
            "message_id": "m-old", "account_id": "acct-1", "code": "111222", "service": "GitHub",
            "from": { "name": "GitHub", "address": "noreply@github.com" },
            "subject": "Your GitHub verification code", "date_ts": 1000
        },
        {
            "message_id": "m-new", "account_id": "acct-1", "code": "482910", "service": null,
            "sender": "security@github.com", "subject": "Device verification", "received_at_ts": 1950
        },
        {
            "message_id": "m-boundary", "account_id": "acct-1", "code": "555666", "service": null,
            "from": { "name": null, "address": "no-reply@example.com" },
            "subject": "GitHub Enterprise sign-in code", "date_ts": 1850
        },
        {
            "message_id": "m-too-old", "account_id": "acct-1", "code": "777888", "service": "GitHub",
            "from": { "name": "GitHub", "address": "noreply@github.com" },
            "subject": "Old code", "date_ts": 1849
        },
        {
            "message_id": "m-other", "account_id": "acct-1", "code": "333444", "service": "AWS",
            "from": { "name": "AWS", "address": "signin@aws.amazon.com" },
            "subject": "AWS login", "date_ts": 1990
        }
    ]);

    let entries = parse_otp_list(&payload).expect("parse otp.list payload");
    assert_eq!(entries.len(), 5);

    let entry = OtpEntry {
        message_id: "m1".to_owned(),
        account_id: "a1".to_owned(),
        code: "482910".to_owned(),
        service: Some("GitHub".to_owned()),
        from: EmailAddress::new(None, "noreply@example.com"),
        subject: "Verify".to_owned(),
        date_ts: 1900,
    };
    assert!(matches_service(&entry, Some("GITHUB")));
    assert!(!matches_service(&entry, Some("stripe")));

    let filtered = filter_and_sort_otps(entries, Some("github"), Some(150), 2000);
    let ids: Vec<&str> = filtered.iter().map(|e| e.message_id.as_str()).collect();
    assert_eq!(ids, vec!["m-new", "m-boundary"]);
}

#[test]
fn otp_event_parsing_and_human_table_formatting_are_deterministic() {
    let daemon_ev = json!({
        "type": "verification_code_detected",
        "record": {
            "message_id": "msg-42", "account_id": "work", "code": "839201", "service": "Apple",
            "from": { "name": "Apple", "address": "appleid@id.apple.com" },
            "subject": "Your Apple ID Code", "date_ts": 1880
        }
    });
    let parsed_daemon = parse_otp_event(&daemon_ev).expect("parse verification_code_detected");
    assert_eq!(parsed_daemon.code, "839201");

    let alias_ev = json!({
        "event": "otp_detected", "code": "654321", "sender_addr": "auth@stripe.com",
        "subject": "Stripe login verification", "received_at_ts": 1995
    });
    let parsed_alias = parse_otp_event(&alias_ev).expect("parse otp_detected");
    assert_eq!(parsed_alias.code, "654321");
    assert!(matches_service(&parsed_alias, Some("stripe")));
    assert!(parse_otp_event(&json!({ "type": "heartbeat", "ts": 2000 })).is_none());

    assert_eq!(format_age(2000, 1880), "2m ago");
    assert_eq!(format_age(2000, 1965), "35s ago");
    assert_eq!(format_age(2000, 0), "unknown");
    assert_eq!(
        format_otp_table(&[], 2000, false),
        "No matching verification codes found."
    );

    let table = format_otp_table(&[parsed_daemon], 2000, true);
    for needle in [
        "SERVICE",
        "CODE",
        "Apple",
        "839201",
        "2m ago",
        "appleid@id.apple.com",
        "msg-42",
        "Copied code 839201",
    ] {
        assert!(table.contains(needle), "missing {needle} in:\n{table}");
    }
}

#[cfg(unix)]
#[tokio::test]
async fn otp_list_raw_latest_json_and_clipboard_end_to_end() {
    let (tmp_dir, sock_path) = short_otp_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        while let Ok((stream, _)) = listener.accept().await {
            tokio::spawn(async move {
                let (r, mut w) = stream.into_split();
                let (req, _reader) = read_rpc_req(r).await;
                assert_eq!(req.method, "otp.list");
                let payload = json!([
                    {
                        "message_id": "m-old", "account_id": "acct-1", "code": "100200", "service": "GitHub",
                        "from": { "name": "GitHub", "address": "noreply@github.com" },
                        "subject": "Older code", "date_ts": 1000
                    },
                    {
                        "message_id": "m-latest", "account_id": "acct-1", "code": "482910", "service": "GitHub",
                        "from": { "name": "GitHub", "address": "noreply@github.com" },
                        "subject": "Latest code", "date_ts": 1900
                    }
                ]);
                write_json_line(&mut w, &RpcResponse::ok(req.id, payload)).await;
            });
        }
    });

    // 1. --latest --raw --copy writes bare code and invokes clipboard
    let (mut clip, mut out, mut err) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let raw_opts = OtpCommandArgs {
        service: Some("github".to_owned()),
        max_age: Some(300),
        latest: true,
        raw: true,
        copy: true,
        ..Default::default()
    };
    let code = run_otp_with_deps(
        &otp_cli_args(sock_path.clone(), false, raw_opts.clone()),
        &raw_opts,
        2000,
        None,
        &mut clip,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert_eq!(String::from_utf8(out).unwrap(), "482910\n");
    assert!(err.is_empty());
    assert_eq!(clip.copied, vec!["482910"]);

    // 2. --json list envelope & human empty list
    let (mut clip2, mut out2, mut err2) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let list_opts = OtpCommandArgs {
        limit: 1,
        copy: true,
        ..Default::default()
    };
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path.clone(), true, list_opts.clone()),
            &list_opts,
            2000,
            None,
            &mut clip2,
            &mut out2,
            &mut err2
        )
        .await,
        ExitCode::Ok as i32
    );
    let list_json: Value = serde_json::from_slice(&out2).unwrap();
    assert_eq!(list_json["count"], 1);
    assert_eq!(list_json["copied"], true);
    assert_eq!(list_json["otps"][0]["code"], "482910");

    let (mut clip_empty, mut out_empty, mut err_empty) =
        (MockClipboard::ok(), Vec::new(), Vec::new());
    let empty_opts = OtpCommandArgs {
        service: Some("unknown".to_owned()),
        ..Default::default()
    };
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path.clone(), false, empty_opts.clone()),
            &empty_opts,
            2000,
            None,
            &mut clip_empty,
            &mut out_empty,
            &mut err_empty
        )
        .await,
        ExitCode::Ok as i32
    );
    assert!(
        String::from_utf8(out_empty)
            .unwrap()
            .contains("No matching verification codes found.")
    );

    // 3. --raw with unmatched service returns ExitCode::NotFound (json & stderr)
    let (mut clip3, mut out3, mut err3) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let miss_opts = OtpCommandArgs {
        service: Some("nonexistent".to_owned()),
        raw: true,
        ..Default::default()
    };
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path.clone(), true, miss_opts.clone()),
            &miss_opts,
            2000,
            None,
            &mut clip3,
            &mut out3,
            &mut err3
        )
        .await,
        ExitCode::NotFound as i32
    );
    assert_eq!(
        serde_json::from_slice::<Value>(&out3).unwrap()["exit_code"],
        ExitCode::NotFound as i32
    );

    let (mut clip3b, mut out3b, mut err3b) = (MockClipboard::ok(), Vec::new(), Vec::new());
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path.clone(), false, miss_opts.clone()),
            &miss_opts,
            2000,
            None,
            &mut clip3b,
            &mut out3b,
            &mut err3b
        )
        .await,
        ExitCode::NotFound as i32
    );
    assert!(out3b.is_empty());
    assert!(
        String::from_utf8(err3b)
            .unwrap()
            .contains("no matching verification code")
    );

    // 4. --wait resolves immediately if stored record already matches
    let (mut clip_wait, mut out_wait, mut err_wait) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let immediate_wait = OtpCommandArgs {
        service: Some("github".to_owned()),
        wait: true,
        raw: true,
        ..Default::default()
    };
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path.clone(), false, immediate_wait.clone()),
            &immediate_wait,
            2000,
            None,
            &mut clip_wait,
            &mut out_wait,
            &mut err_wait
        )
        .await,
        ExitCode::Ok as i32
    );
    assert_eq!(String::from_utf8(out_wait).unwrap(), "482910\n");

    // 5. Clipboard failure propagates cleanly as RemoteError
    let (mut bad_clip, mut out4, mut err4) = (
        MockClipboard::failing("pbcopy unavailable"),
        Vec::new(),
        Vec::new(),
    );
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path, false, raw_opts.clone()),
            &raw_opts,
            2000,
            None,
            &mut bad_clip,
            &mut out4,
            &mut err4
        )
        .await,
        ExitCode::RemoteError as i32
    );
    assert!(
        String::from_utf8(err4)
            .unwrap()
            .contains("pbcopy unavailable")
    );

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn otp_wait_fresh_only_streams_event_and_times_out_with_124() {
    let (tmp_dir, sock_path) = short_otp_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        // Conn 1: fresh-only wait skips heartbeat + AWS OTP, resolves on GitHub OTP
        let (stream1, _) = listener.accept().await.unwrap();
        let (r1, mut w1) = stream1.into_split();
        let (req1, _reader1) = read_rpc_req(r1).await;
        assert_eq!(req1.method, "events.subscribe");
        write_json_line(
            &mut w1,
            &RpcResponse::ok(req1.id, json!({ "subscribed": true })),
        )
        .await;
        write_json_line(&mut w1, &json!({ "type": "heartbeat", "ts": 2001 })).await;
        write_json_line(&mut w1, &json!({
            "type": "verification_code_detected",
            "record": { "message_id": "m-aws", "account_id": "a1", "code": "111111", "service": "AWS", "from": { "address": "signin@aws.amazon.com" }, "subject": "AWS", "date_ts": 2002 }
        })).await;
        write_json_line(&mut w1, &json!({
            "type": "verification_code_detected",
            "record": { "message_id": "m-gh", "account_id": "a1", "code": "902100", "service": "GitHub", "from": { "address": "noreply@github.com" }, "subject": "GitHub code", "date_ts": 2003 }
        })).await;

        // Conn 2 + 3: otp.list empty -> events.subscribe stalls -> timeout 124
        let (stream2, _) = listener.accept().await.unwrap();
        let (r2, mut w2) = stream2.into_split();
        let (req2, _reader2) = read_rpc_req(r2).await;
        assert_eq!(req2.method, "otp.list");
        write_json_line(&mut w2, &RpcResponse::ok(req2.id, json!([]))).await;

        let (stream3, _) = listener.accept().await.unwrap();
        let (r3, mut w3) = stream3.into_split();
        let (req3, _reader3) = read_rpc_req(r3).await;
        assert_eq!(req3.method, "events.subscribe");
        write_json_line(
            &mut w3,
            &RpcResponse::ok(req3.id, json!({ "subscribed": true })),
        )
        .await;
        tokio::time::sleep(Duration::from_secs(2)).await;
    });

    // 1. --fresh-only --service github --copy --json
    let (mut clip, mut out, mut err) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let fresh_opts = OtpCommandArgs {
        service: Some("github".to_owned()),
        fresh_only: true,
        copy: true,
        ..Default::default()
    };
    assert_eq!(
        run_otp_with_deps(
            &otp_cli_args(sock_path.clone(), true, fresh_opts.clone()),
            &fresh_opts,
            2005,
            Some(Duration::from_secs(2)),
            &mut clip,
            &mut out,
            &mut err
        )
        .await,
        ExitCode::Ok as i32
    );
    let parsed: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(parsed["otp"]["code"], "902100");
    assert_eq!(parsed["copied"], true);
    assert_eq!(clip.copied, vec!["902100"]);

    // 2. --wait timeout returns 124
    let (mut clip2, mut out2, mut err2) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let wait_opts = OtpCommandArgs {
        service: Some("github".to_owned()),
        wait: true,
        ..Default::default()
    };
    let code2 = run_otp_with_deps(
        &otp_cli_args(sock_path, true, wait_opts.clone()),
        &wait_opts,
        2005,
        Some(Duration::from_millis(50)),
        &mut clip2,
        &mut out2,
        &mut err2,
    )
    .await;
    assert_eq!(code2, ExitCode::Timeout as i32);
    assert_eq!(code2, 124);
    assert_eq!(
        serde_json::from_slice::<Value>(&out2).unwrap()["exit_code"],
        124
    );

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

fn http_otp_cli_args(
    base_url: String,
    token_file: Option<PathBuf>,
    json_mode: bool,
    opts: OtpCommandArgs,
) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: None,
        url: Some(base_url),
        token_file,
        command: CliCommand::Otp(opts),
    }
}

async fn read_http_request(sock: &mut tokio::net::TcpStream) -> (String, Vec<u8>) {
    use tokio::io::AsyncReadExt;

    let mut buf = Vec::with_capacity(1024);
    let mut tmp = [0u8; 1024];
    let head_end = loop {
        if let Some(pos) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
            break pos + 4;
        }
        let n = sock.read(&mut tmp).await.unwrap();
        assert!(n > 0, "unexpected EOF while reading HTTP request");
        buf.extend_from_slice(&tmp[..n]);
    };
    let head = String::from_utf8_lossy(&buf[..head_end]).into_owned();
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
    let mut body = buf[head_end..].to_vec();
    while body.len() < content_len {
        let n = sock.read(&mut tmp).await.unwrap();
        assert!(n > 0, "unexpected EOF while reading HTTP body");
        body.extend_from_slice(&tmp[..n]);
    }
    (head, body)
}

fn assert_sse_request_headers(head: &str, expected_auth: &str) {
    assert!(
        head.starts_with("GET /events HTTP/1.1"),
        "expected GET /events HTTP/1.1, got:\n{head}"
    );
    let has_accept = head.lines().any(|line| {
        line.split_once(':').is_some_and(|(k, v)| {
            k.trim().eq_ignore_ascii_case("accept")
                && v.trim().eq_ignore_ascii_case("text/event-stream")
        })
    });
    assert!(has_accept, "missing Accept: text/event-stream in:\n{head}");
    let has_auth = head.lines().any(|line| {
        line.split_once(':').is_some_and(|(k, v)| {
            k.trim().eq_ignore_ascii_case("authorization") && v.trim() == expected_auth
        })
    });
    assert!(
        has_auth,
        "missing Authorization: {expected_auth} in:\n{head}"
    );
}

#[tokio::test]
async fn otp_http_sse_wait_streams_fragmented_events_with_bearer_auth_and_copies() {
    let token_dir = std::env::temp_dir().join(format!(
        "plume-otp-sse-{}",
        &uuid::Uuid::new_v4().simple().to_string()[..8]
    ));
    std::fs::create_dir_all(&token_dir).unwrap();
    let token_path = token_dir.join("token.txt");
    std::fs::write(&token_path, "  secret-otp-tok \n").unwrap();

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    let server = tokio::spawn(async move {
        // 1. Direct SSE (--fresh-only) with fragmented frames + non-matching OTP first
        let (mut sock1, _) = listener.accept().await.unwrap();
        let (head1, _) = read_http_request(&mut sock1).await;
        assert_sse_request_headers(&head1, "Bearer secret-otp-tok");

        sock1
            .write_all(
                b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n\r\n",
            )
            .await
            .unwrap();
        sock1.write_all(b": keep-alive\n\n").await.unwrap();
        sock1.flush().await.unwrap();

        let non_matching_chunks: [&[u8]; 2] = [
            b"data: {\"event\":\"otp_detected\",\"service\":\"AWS\",",
            b"\"code\":\"111222\",\"sender_addr\":\"signin@aws.amazon.com\",\"subject\":\"AWS code\",\"date_ts\":2001}\n\n",
        ];
        for chunk in non_matching_chunks {
            sock1.write_all(chunk).await.unwrap();
            sock1.flush().await.unwrap();
            tokio::time::sleep(Duration::from_millis(10)).await;
        }

        let matching_chunks: [&[u8]; 3] = [
            b"data: {\"event\":\"otp_detected\",",
            b"\"service\":\"GitHub\",\"code\":\"739201\",",
            b"\"sender_addr\":\"noreply@github.com\",\"subject\":\"GitHub code\",\"date_ts\":2002}\n\n",
        ];
        for chunk in matching_chunks {
            sock1.write_all(chunk).await.unwrap();
            sock1.flush().await.unwrap();
            tokio::time::sleep(Duration::from_millis(10)).await;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;

        // 2. Non-fresh-only --wait: POST /rpc (otp.list -> []) then GET /events
        let (mut sock2, _) = listener.accept().await.unwrap();
        let (head2, body2) = read_http_request(&mut sock2).await;
        assert!(head2.starts_with("POST /rpc HTTP/1.1"), "head2:\n{head2}");
        let rpc_req: RpcRequest = serde_json::from_slice(&body2).unwrap();
        assert_eq!(rpc_req.method, "otp.list");
        let rpc_resp = serde_json::to_string(&RpcResponse::ok(rpc_req.id, json!([]))).unwrap();
        let http_rpc = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            rpc_resp.len(),
            rpc_resp
        );
        sock2.write_all(http_rpc.as_bytes()).await.unwrap();
        sock2.flush().await.unwrap();

        let (mut sock3, _) = listener.accept().await.unwrap();
        let (head3, _) = read_http_request(&mut sock3).await;
        assert_sse_request_headers(&head3, "Bearer secret-otp-tok");
        sock3
            .write_all(
                b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n\r\n",
            )
            .await
            .unwrap();
        sock3
            .write_all(b"data: {\"event\":\"otp_detected\",\"service\":\"GitHub\",\"code\":\"246810\",\"sender_addr\":\"noreply@github.com\",\"subject\":\"Fallback code\",\"date_ts\":2003}\n\n")
            .await
            .unwrap();
        sock3.flush().await.unwrap();
        tokio::time::sleep(Duration::from_millis(100)).await;
    });

    let base_url = format!("http://{addr}");
    let (mut clip, mut out, mut err) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let fresh_opts = OtpCommandArgs {
        service: Some("github".to_owned()),
        raw: true,
        copy: true,
        wait: true,
        fresh_only: true,
        ..Default::default()
    };
    let code = run_otp_with_deps(
        &http_otp_cli_args(
            base_url.clone(),
            Some(token_path.clone()),
            false,
            fresh_opts.clone(),
        ),
        &fresh_opts,
        2005,
        Some(Duration::from_secs(3)),
        &mut clip,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert_eq!(String::from_utf8(out).unwrap(), "739201\n");
    assert!(err.is_empty());
    assert_eq!(clip.copied, vec!["739201"]);

    let (mut clip2, mut out2, mut err2) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let wait_opts = OtpCommandArgs {
        service: Some("github".to_owned()),
        raw: true,
        wait: true,
        ..Default::default()
    };
    let code2 = run_otp_with_deps(
        &http_otp_cli_args(base_url, Some(token_path), false, wait_opts.clone()),
        &wait_opts,
        2005,
        Some(Duration::from_secs(3)),
        &mut clip2,
        &mut out2,
        &mut err2,
    )
    .await;
    assert_eq!(code2, ExitCode::Ok as i32);
    assert_eq!(String::from_utf8(out2).unwrap(), "246810\n");
    assert!(err2.is_empty());

    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&token_dir);
}

#[tokio::test]
async fn otp_http_sse_wait_maps_auth_server_eof_and_timeout_exit_codes() {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    let server = tokio::spawn(async move {
        // 1. 401 Unauthorized -> ExitCode::Auth
        let (mut s1, _) = listener.accept().await.unwrap();
        let (h1, _) = read_http_request(&mut s1).await;
        assert!(h1.starts_with("GET /events HTTP/1.1"));
        s1.write_all(
            b"HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        )
        .await
        .unwrap();
        s1.flush().await.unwrap();

        // 2. 403 Forbidden -> ExitCode::Auth
        let (mut s2, _) = listener.accept().await.unwrap();
        let _ = read_http_request(&mut s2).await;
        s2.write_all(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            .await
            .unwrap();
        s2.flush().await.unwrap();

        // 3. 500 Internal Server Error -> ExitCode::RemoteError
        let (mut s3, _) = listener.accept().await.unwrap();
        let _ = read_http_request(&mut s3).await;
        s3.write_all(
            b"HTTP/1.1 500 Internal Server Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        )
        .await
        .unwrap();
        s3.flush().await.unwrap();

        // 4. 200 OK followed by premature EOF without matching event -> ExitCode::RemoteError
        let (mut s4, _) = listener.accept().await.unwrap();
        let _ = read_http_request(&mut s4).await;
        s4.write_all(
            b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n\r\n",
        )
        .await
        .unwrap();
        s4.write_all(b": keep-alive\n\n").await.unwrap();
        s4.flush().await.unwrap();
        s4.shutdown().await.unwrap();
        drop(s4);

        // 5. 200 OK kept open without matching event -> ExitCode::Timeout via --timeout 1
        let (mut s5, _) = listener.accept().await.unwrap();
        let _ = read_http_request(&mut s5).await;
        s5.write_all(
            b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n\r\n",
        )
        .await
        .unwrap();
        s5.write_all(b": keep-alive\n\n").await.unwrap();
        s5.flush().await.unwrap();
        tokio::time::sleep(Duration::from_millis(1500)).await;
    });

    let base_url = format!("http://{addr}");
    let opts = OtpCommandArgs {
        service: Some("github".to_owned()),
        wait: true,
        fresh_only: true,
        timeout: 1,
        ..Default::default()
    };

    for expected_code in [
        ExitCode::Auth as i32,
        ExitCode::Auth as i32,
        ExitCode::RemoteError as i32,
        ExitCode::RemoteError as i32,
    ] {
        let (mut clip, mut out, mut err) = (MockClipboard::ok(), Vec::new(), Vec::new());
        let code = run_otp_with_deps(
            &http_otp_cli_args(base_url.clone(), None, false, opts.clone()),
            &opts,
            2005,
            Some(Duration::from_secs(2)),
            &mut clip,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(
            code,
            expected_code,
            "stderr: {}",
            String::from_utf8_lossy(&err)
        );
        assert!(out.is_empty());
    }

    // Exercise actual `--timeout 1` (wait_duration_override = None)
    let (mut clip_to, mut out_to, mut err_to) = (MockClipboard::ok(), Vec::new(), Vec::new());
    let timeout_code = run_otp_with_deps(
        &http_otp_cli_args(base_url, None, false, opts.clone()),
        &opts,
        2005,
        None,
        &mut clip_to,
        &mut out_to,
        &mut err_to,
    )
    .await;
    assert_eq!(timeout_code, ExitCode::Timeout as i32);
    assert!(
        String::from_utf8(err_to)
            .unwrap()
            .contains("timed out after 1s")
    );

    server.await.unwrap();
}

#[cfg(unix)]
#[test]
fn otp_run_clipboard_cmd_exercises_real_unix_subprocess_paths() {
    use crate::otp_cmd::run_clipboard_cmd;

    // 1. Success stdin pipe write to /bin/cat
    assert_eq!(run_clipboard_cmd("/bin/cat", &[], "482910"), Ok(()));

    // 2. Verify exact stdin payload reaches child process without touching host clipboard
    let tmp_dir = std::env::temp_dir().join(format!(
        "plume-clip-{}",
        &uuid::Uuid::new_v4().simple().to_string()[..8]
    ));
    std::fs::create_dir_all(&tmp_dir).unwrap();
    let captured_path = tmp_dir.join("captured.txt");
    let capture_script = format!("cat > '{}'", captured_path.display());
    assert_eq!(
        run_clipboard_cmd("/bin/sh", &["-c", &capture_script], "482910"),
        Ok(())
    );
    assert_eq!(std::fs::read_to_string(&captured_path).unwrap(), "482910");
    let _ = std::fs::remove_dir_all(&tmp_dir);

    // 3. Non-zero exit with stderr propagates stderr text
    let err_with_stderr = run_clipboard_cmd(
        "/bin/sh",
        &["-c", "cat >/dev/null; echo clipboard-denied >&2; exit 1"],
        "482910",
    )
    .unwrap_err();
    assert!(
        err_with_stderr.contains("clipboard-denied"),
        "unexpected error: {err_with_stderr}"
    );

    // 4. Non-zero exit without stderr reports exit status
    let err_no_stderr =
        run_clipboard_cmd("/bin/sh", &["-c", "cat >/dev/null; exit 2"], "482910").unwrap_err();
    assert!(
        err_no_stderr.contains("exited with status"),
        "unexpected error: {err_no_stderr}"
    );

    // 5. Missing executable reports launch failure
    let err_missing =
        run_clipboard_cmd("plume-nonexistent-clipboard-bin-99999", &[], "482910").unwrap_err();
    assert!(
        err_missing.contains("failed to launch"),
        "unexpected error: {err_missing}"
    );
}
