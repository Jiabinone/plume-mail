use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::watch::{WatchOptions, run_watch_with_io};
use clap::Parser;

#[test]
fn watch_cli_args_parse_backward_compatible_and_new_flags() {
    let bare = CliArgs::try_parse_from(["plume", "watch"]).expect("parse bare plume watch");
    match bare.command {
        CliCommand::Watch {
            event,
            account,
            from,
            contains,
            once,
            limit,
            timeout_secs,
            exec,
            exec_timeout_secs,
            quiet,
        } => {
            assert!(event.is_empty());
            assert!(account.is_none());
            assert!(from.is_none());
            assert!(contains.is_none());
            assert!(!once);
            assert!(limit.is_none());
            assert!(timeout_secs.is_none());
            assert!(exec.is_none());
            assert_eq!(exec_timeout_secs, 15);
            assert!(!quiet);
        }
        other => panic!("expected Watch, got {other:?}"),
    }

    let full = CliArgs::try_parse_from([
        "plume",
        "--json",
        "watch",
        "--event",
        "new_message,otp_detected",
        "--event",
        "outbox_updated",
        "--account",
        "work",
        "--from",
        "alice@example.com",
        "--contains",
        "verification",
        "--once",
        "--limit",
        "3",
        "--timeout-secs",
        "60",
        "--exec",
        "cat > /tmp/out.json",
        "--exec-timeout-secs",
        "5",
        "--quiet",
    ])
    .expect("parse full plume watch");

    assert!(full.json);
    match full.command {
        CliCommand::Watch {
            event,
            account,
            from,
            contains,
            once,
            limit,
            timeout_secs,
            exec,
            exec_timeout_secs,
            quiet,
        } => {
            assert_eq!(event, vec!["new_message,otp_detected", "outbox_updated"]);
            assert_eq!(account.as_deref(), Some("work"));
            assert_eq!(from.as_deref(), Some("alice@example.com"));
            assert_eq!(contains.as_deref(), Some("verification"));
            assert!(once);
            assert_eq!(limit, Some(3));
            assert_eq!(timeout_secs, Some(60));
            assert_eq!(exec.as_deref(), Some("cat > /tmp/out.json"));
            assert_eq!(exec_timeout_secs, 5);
            assert!(quiet);
        }
        other => panic!("expected Watch, got {other:?}"),
    }
}

#[tokio::test]
async fn watch_limit_zero_returns_usage_exit_code() {
    assert_eq!(ExitCode::Timeout as i32, 124);

    let opts = WatchOptions {
        limit: Some(0),
        ..Default::default()
    };
    let (code, msg) = opts
        .effective_limit()
        .expect_err("--limit 0 must return Usage error");
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(msg.contains("limit"));

    let args = CliArgs::try_parse_from(["plume", "watch", "--limit", "0"]).unwrap();
    let mut out = Vec::new();
    let mut err = Vec::new();
    let run_code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;
    assert_eq!(run_code, ExitCode::Usage as i32);
    assert!(String::from_utf8(err).unwrap().contains("limit"));
}

#[test]
fn watch_matcher_filters_event_types_accounts_senders_and_text_across_shapes() {
    use crate::watch::{EventMeta, WatchMatcher};
    use serde_json::json;

    let new_msg = json!({
        "type": "new_message",
        "message": {
            "id": "msg-42",
            "account_id": "work",
            "subject": "Invoice #2026",
            "from": { "name": "Alice Billing", "address": "billing@acme.test" },
            "snippet": "Your receipt is attached"
        }
    });
    let new_msg_raw = new_msg.to_string();
    let new_msg_meta = EventMeta::from_value(&new_msg);
    assert_eq!(new_msg_meta.event_type.as_deref(), Some("new_message"));
    assert_eq!(new_msg_meta.account_id.as_deref(), Some("work"));
    assert_eq!(new_msg_meta.message_id.as_deref(), Some("msg-42"));
    assert!(new_msg_meta.otp_code.is_none());

    let otp_ev = json!({
        "type": "verification_code_detected",
        "record": {
            "message_id": "msg-99",
            "account_id": "personal",
            "code": "849201",
            "service": "GitHub",
            "from": { "name": "GitHub", "address": "noreply@github.com" },
            "subject": "Your login code"
        }
    });
    let otp_raw = otp_ev.to_string();
    let otp_meta = EventMeta::from_value(&otp_ev);
    assert_eq!(
        otp_meta.event_type.as_deref(),
        Some("verification_code_detected")
    );
    assert_eq!(otp_meta.account_id.as_deref(), Some("personal"));
    assert_eq!(otp_meta.message_id.as_deref(), Some("msg-99"));
    assert_eq!(otp_meta.otp_code.as_deref(), Some("849201"));

    // Top-level enum key & flat fields
    let enum_ev = json!({
        "OutboxUpdated": {
            "account_id": "work",
            "sender": "ops@acme.test",
            "subject": "Weekly digest"
        }
    });
    let enum_raw = enum_ev.to_string();
    let enum_meta = EventMeta::from_value(&enum_ev);
    assert_eq!(enum_meta.event_type.as_deref(), Some("OutboxUpdated"));
    assert_eq!(enum_meta.account_id.as_deref(), Some("work"));

    // Comma-separated + repeatable + case-insensitive + otp_detected alias
    let matcher = WatchMatcher::from_options(&WatchOptions {
        event: vec!["NEW_MESSAGE,otp_detected".to_owned()],
        account: Some("personal".to_owned()),
        from: Some("GITHUB".to_owned()),
        contains: Some("849201".to_owned()),
        ..Default::default()
    });
    assert!(!matcher.matches(&new_msg_meta, &new_msg, &new_msg_raw));
    assert!(matcher.matches(&otp_meta, &otp_ev, &otp_raw));
    assert!(!matcher.matches(&enum_meta, &enum_ev, &enum_raw));

    // Kind field + from_addr + contains match on subject
    let custom_ev = json!({
        "kind": "temp_mail_received",
        "from_addr": "verify@service.io",
        "subject": "Confirm Account",
        "otp_code": "112233"
    });
    let custom_raw = custom_ev.to_string();
    let custom_meta = EventMeta::from_value(&custom_ev);
    assert_eq!(
        custom_meta.event_type.as_deref(),
        Some("temp_mail_received")
    );
    assert_eq!(custom_meta.otp_code.as_deref(), Some("112233"));

    let custom_matcher = WatchMatcher::from_options(&WatchOptions {
        event: vec!["outboxupdated".to_owned(), "TEMP_MAIL_RECEIVED".to_owned()],
        from: Some("service.io".to_owned()),
        contains: Some("confirm".to_owned()),
        ..Default::default()
    });
    assert!(custom_matcher.matches(&custom_meta, &custom_ev, &custom_raw));
    assert!(!custom_matcher.matches(&enum_meta, &enum_ev, &enum_raw));
}

#[test]
fn sse_decoder_parses_single_multiline_comments_crlf_and_rejects_oversized() {
    use crate::watch::SseDecoder;

    let mut dec = SseDecoder::new(256);

    // Heartbeat comment + single-line event split across chunks + CRLF
    let f1 = dec
        .push_chunk(b": keep-alive\n\ndata: {\"type\":\"heart")
        .unwrap();
    assert!(f1.is_empty());

    let f2 = dec.push_chunk(b"beat\"}\r\n\r\n").unwrap();
    assert_eq!(f2, vec!["{\"type\":\"heartbeat\"}"]);

    // Multi-line data frame + ignored fields (event/id/retry) + trailing comment
    let f3 = dec
        .push_chunk(b"event: msg\nid: 7\ndata: {\ndata: \"type\":\"new_message\",\ndata: \"id\":\"m1\"\ndata: }\n\n: ping\n\n")
        .unwrap();
    assert_eq!(f3, vec!["{\n\"type\":\"new_message\",\n\"id\":\"m1\"\n}"]);

    // Oversized frame rejection
    let mut small = SseDecoder::new(16);
    let err = small
        .push_chunk(b"data: 0123456789abcdef012345\n\n")
        .expect_err("oversized SSE frame must fail");
    assert_eq!(err.0, ExitCode::RemoteError as i32);
}

fn short_watch_socket_dir() -> (std::path::PathBuf, std::path::PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("pw-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock = dir.join("s.sock");
    (dir, sock)
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_filters_skips_ack_and_invalid_json_and_exits_on_once_and_limit() {
    use serde_json::json;
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        let req: plume_protocol::RpcRequest = serde_json::from_str(req_line.trim()).unwrap();
        assert_eq!(req.method, "events.subscribe");

        let ack = plume_protocol::RpcResponse::ok(req.id, json!({ "subscribed": true }));
        w.write_all(format!("{}\n", serde_json::to_string(&ack).unwrap()).as_bytes())
            .await
            .unwrap();
        w.write_all(b"not-valid-json\n").await.unwrap();
        w.write_all(b"{\"type\":\"heartbeat\",\"ts\":1}\n")
            .await
            .unwrap();
        w.write_all(
            b"{\"type\":\"new_message\",\"message\":{\"id\":\"m1\",\"account_id\":\"work\",\"subject\":\"Hello\",\"from\":{\"address\":\"bob@x.io\"}}}\n",
        )
        .await
        .unwrap();
        w.write_all(
            b"{\"type\":\"verification_code_detected\",\"record\":{\"message_id\":\"m2\",\"account_id\":\"work\",\"code\":\"778899\",\"from\":{\"address\":\"auth@x.io\"},\"subject\":\"OTP\"}}\n",
        )
        .await
        .unwrap();
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(500)).await;
    });

    let args = CliArgs {
        json: true,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec!["otp_detected".to_owned()],
            account: Some("work".to_owned()),
            from: None,
            contains: None,
            once: true,
            limit: None,
            timeout_secs: Some(5),
            exec: None,
            exec_timeout_secs: 15,
            quiet: false,
        },
    };
    let opts = WatchOptions {
        event: vec!["otp_detected".to_owned()],
        account: Some("work".to_owned()),
        once: true,
        timeout_secs: Some(5),
        ..Default::default()
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;

    assert_eq!(code, ExitCode::Ok as i32);
    let stdout = String::from_utf8(out).unwrap();
    assert_eq!(stdout.lines().count(), 1);
    assert!(stdout.contains("778899"));
    assert!(!stdout.contains("heartbeat"));
    assert!(!stdout.contains("subscribed"));

    let stderr = String::from_utf8(err).unwrap();
    assert!(stderr.contains("skipping invalid json"));

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_timeout_returns_124_when_target_not_met() {
    use serde_json::json;
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        let req: plume_protocol::RpcRequest = serde_json::from_str(req_line.trim()).unwrap();
        let ack = plume_protocol::RpcResponse::ok(req.id, json!({ "subscribed": true }));
        w.write_all(format!("{}\n", serde_json::to_string(&ack).unwrap()).as_bytes())
            .await
            .unwrap();
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_secs(5)).await;
    });

    let args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec![],
            account: None,
            from: None,
            contains: None,
            once: true,
            limit: None,
            timeout_secs: Some(1),
            exec: None,
            exec_timeout_secs: 15,
            quiet: false,
        },
    };
    let opts = WatchOptions {
        once: true,
        timeout_secs: Some(1),
        ..Default::default()
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;

    assert_eq!(code, ExitCode::Timeout as i32);
    assert_eq!(code, 124);
    assert!(out.is_empty());

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_exec_receives_stdin_json_and_env_vars_and_respects_quiet() {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        w.write_all(
            b"{\"type\":\"verification_code_detected\",\"record\":{\"message_id\":\"m-otp-1\",\"account_id\":\"personal\",\"code\":\"654321\",\"from\":{\"address\":\"no-reply@bank.test\"},\"subject\":\"Security Code\"}}\n",
        )
        .await
        .unwrap();
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    });

    let stdin_out = tmp_dir.join("stdin.json");
    let env_out = tmp_dir.join("env.txt");
    let hook_cmd = format!(
        "cat > '{}' && printf '%s|%s|%s|%s|%s' \"$PLUME_EVENT_TYPE\" \"$PLUME_EVENT_ACCOUNT\" \"$PLUME_EVENT_MESSAGE_ID\" \"$PLUME_EVENT_OTP\" \"${{#PLUME_EVENT_JSON}}\" > '{}'",
        stdin_out.display(),
        env_out.display()
    );

    let args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec![],
            account: None,
            from: None,
            contains: None,
            once: true,
            limit: None,
            timeout_secs: Some(5),
            exec: Some(hook_cmd.clone()),
            exec_timeout_secs: 5,
            quiet: true,
        },
    };
    let opts = WatchOptions {
        once: true,
        timeout_secs: Some(5),
        exec: Some(hook_cmd),
        exec_timeout_secs: 5,
        quiet: true,
        ..Default::default()
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;

    assert_eq!(code, ExitCode::Ok as i32);
    assert!(out.is_empty(), "--quiet must suppress stdout");

    let captured_stdin = std::fs::read_to_string(&stdin_out).expect("hook must write stdin.json");
    let parsed: serde_json::Value = serde_json::from_str(captured_stdin.trim()).unwrap();
    assert_eq!(parsed["record"]["code"], "654321");

    let captured_env = std::fs::read_to_string(&env_out).expect("hook must write env.txt");
    let parts: Vec<&str> = captured_env.split('|').collect();
    assert_eq!(parts[0], "verification_code_detected");
    assert_eq!(parts[1], "personal");
    assert_eq!(parts[2], "m-otp-1");
    assert_eq!(parts[3], "654321");
    assert!(parts[4].parse::<usize>().unwrap() > 10);

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_exec_timeout_kills_stalled_hook_without_blocking_event_loop() {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        w.write_all(b"{\"type\":\"new_message\",\"message\":{\"id\":\"m1\",\"account_id\":\"a1\",\"subject\":\"one\",\"from\":{\"address\":\"a@b.c\"}}}\n")
            .await
            .unwrap();
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(50)).await;
        w.write_all(b"{\"type\":\"new_message\",\"message\":{\"id\":\"m2\",\"account_id\":\"a1\",\"subject\":\"two\",\"from\":{\"address\":\"a@b.c\"}}}\n")
            .await
            .unwrap();
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    });

    let args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec![],
            account: None,
            from: None,
            contains: None,
            once: false,
            limit: Some(2),
            timeout_secs: Some(5),
            exec: Some("sleep 30".to_owned()),
            exec_timeout_secs: 1,
            quiet: false,
        },
    };
    let opts = WatchOptions {
        limit: Some(2),
        timeout_secs: Some(5),
        exec: Some("sleep 30".to_owned()),
        exec_timeout_secs: 1,
        ..Default::default()
    };

    let started = std::time::Instant::now();
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;

    assert_eq!(code, ExitCode::Ok as i32);
    // Both hooks run concurrently with 1s timeout, so total must be well under 5s
    assert!(started.elapsed() < std::time::Duration::from_secs(4));
    let stdout = String::from_utf8(out).unwrap();
    assert_eq!(stdout.lines().count(), 2);
    let stderr = String::from_utf8(err).unwrap();
    assert!(
        stderr.contains("timed out"),
        "expected hook timeout stderr: {stderr}"
    );

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[tokio::test]
async fn http_sse_watch_consumes_events_with_bearer_token_and_handles_unauthorized() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};

    let (tmp_dir, _) = short_watch_socket_dir();
    let token_path = tmp_dir.join("token.txt");
    std::fs::write(&token_path, "  secret-watch-tok \n").unwrap();
    let bad_token_path = tmp_dir.join("bad_token.txt");
    std::fs::write(&bad_token_path, "wrong-tok").unwrap();
    let env_dump_path = tmp_dir.join("sse_env.txt");

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    let server = tokio::spawn(async move {
        for expected_auth in ["Bearer secret-watch-tok", "Bearer wrong-tok"] {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = vec![0u8; 4096];
            let n = sock.read(&mut buf).await.unwrap();
            let req_text = String::from_utf8_lossy(&buf[..n]);
            assert!(
                req_text.starts_with("GET /events HTTP/1.1"),
                "req: {req_text}"
            );
            let has_auth = req_text
                .lines()
                .any(|l| l.eq_ignore_ascii_case(&format!("authorization: {expected_auth}")));
            assert!(
                has_auth,
                "missing auth header `{expected_auth}` in:\n{req_text}"
            );

            if expected_auth == "Bearer wrong-tok" {
                sock.write_all(
                    b"HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
                )
                .await
                .unwrap();
                continue;
            }

            sock.write_all(
                b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n\r\n",
            )
            .await
            .unwrap();
            sock.write_all(b": keep-alive\n\n").await.unwrap();
            sock.write_all(b"data: {\"type\":\"heartbeat\",\"ts\":1}\n\n")
                .await
                .unwrap();
            sock.write_all(
                b"data: {\"type\":\"new_message\",\"message\":{\"id\":\"m-sse-1\",\"account_id\":\"work\",\"subject\":\"Alert: Disk\",\"from\":{\"name\":\"Ops\",\"address\":\"ops@acme.test\"}}}\n\n",
            )
            .await
            .unwrap();
            sock.flush().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_millis(300)).await;
        }
    });

    let hook_cmd = format!("env > '{}'", env_dump_path.display());
    let base_url = format!("http://{addr}");
    let args = CliArgs {
        json: true,
        socket: None,
        url: Some(base_url.clone()),
        token_file: Some(token_path),
        command: CliCommand::Watch {
            event: vec!["new_message".to_owned()],
            account: Some("work".to_owned()),
            from: Some("ops".to_owned()),
            contains: Some("disk".to_owned()),
            once: true,
            limit: None,
            timeout_secs: Some(5),
            exec: Some(hook_cmd.clone()),
            exec_timeout_secs: 5,
            quiet: false,
        },
    };
    let opts = WatchOptions {
        event: vec!["new_message".to_owned()],
        account: Some("work".to_owned()),
        from: Some("ops".to_owned()),
        contains: Some("disk".to_owned()),
        once: true,
        timeout_secs: Some(5),
        exec: Some(hook_cmd),
        exec_timeout_secs: 5,
        ..Default::default()
    };

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);
    let stdout = String::from_utf8(out).unwrap();
    assert_eq!(stdout.lines().count(), 1);
    assert!(stdout.contains("m-sse-1"));

    let env_dump = std::fs::read_to_string(&env_dump_path).unwrap();
    assert!(env_dump.contains("PLUME_EVENT_TYPE=new_message"));
    assert!(env_dump.contains("PLUME_EVENT_MESSAGE_ID=m-sse-1"));
    assert!(
        !env_dump.contains("secret-watch-tok"),
        "bearer token must never be exposed to hook env"
    );

    // 401 Unauthorized -> ExitCode::Auth
    let bad_args = CliArgs {
        json: false,
        socket: None,
        url: Some(base_url),
        token_file: Some(bad_token_path),
        command: CliCommand::Watch {
            event: vec![],
            account: None,
            from: None,
            contains: None,
            once: true,
            limit: None,
            timeout_secs: Some(5),
            exec: None,
            exec_timeout_secs: 15,
            quiet: false,
        },
    };
    let mut bad_out = Vec::new();
    let mut bad_err = Vec::new();
    let bad_code = run_watch_with_io(
        &bad_args,
        &WatchOptions {
            once: true,
            timeout_secs: Some(5),
            ..Default::default()
        },
        &mut bad_out,
        &mut bad_err,
    )
    .await;
    assert_eq!(bad_code, ExitCode::Auth as i32);

    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_limit_stops_after_exact_match_count() {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        for i in 1..=4 {
            let ev = format!(
                "{{\"type\":\"new_message\",\"message\":{{\"id\":\"m{i}\",\"account_id\":\"work\",\"subject\":\"Item {i}\",\"from\":{{\"name\":\"Sender {i}\",\"address\":\"s{i}@x.test\"}}}}}}\n"
            );
            w.write_all(ev.as_bytes()).await.unwrap();
        }
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    });

    let args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec!["new_message".to_owned()],
            account: Some("work".to_owned()),
            from: None,
            contains: None,
            once: false,
            limit: Some(2),
            timeout_secs: Some(5),
            exec: None,
            exec_timeout_secs: 15,
            quiet: false,
        },
    };
    let opts = WatchOptions {
        event: vec!["new_message".to_owned()],
        account: Some("work".to_owned()),
        limit: Some(2),
        timeout_secs: Some(5),
        ..Default::default()
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;

    assert_eq!(code, ExitCode::Ok as i32);
    let stdout = String::from_utf8(out).unwrap();
    let lines: Vec<&str> = stdout.lines().collect();
    assert_eq!(lines.len(), 2);
    assert!(lines[0].contains("\"m1\""));
    assert!(lines[1].contains("\"m2\""));

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_exec_enforces_max_concurrent_hooks_semaphore() {
    use crate::watch::DEFAULT_MAX_CONCURRENT_HOOKS;
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    assert_eq!(DEFAULT_MAX_CONCURRENT_HOOKS, 8);
    assert_eq!(WatchOptions::default().max_concurrent_hooks, 8);

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        for i in 1..=6 {
            let ev = format!(
                "{{\"type\":\"new_message\",\"message\":{{\"id\":\"m{i}\",\"account_id\":\"work\",\"subject\":\"Burst {i}\",\"from\":{{\"address\":\"s{i}@x.test\"}}}}}}\n"
            );
            w.write_all(ev.as_bytes()).await.unwrap();
        }
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_secs(3)).await;
    });

    let track_dir = tmp_dir.join("hooks");
    std::fs::create_dir_all(&track_dir).unwrap();
    let hook_cmd = format!(
        "m=$(mktemp '{d}/active.XXXXXX'); n=$(ls -1 '{d}'/active.* 2>/dev/null | wc -l | tr -d ' '); echo \"$n\" > '{d}/peak.'\"$(basename \"$m\")\"; sleep 0.15; rm -f \"$m\"; touch '{d}/done.'\"$(basename \"$m\")\"",
        d = track_dir.display()
    );

    let args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec![],
            account: None,
            from: None,
            contains: None,
            once: false,
            limit: Some(6),
            timeout_secs: Some(10),
            exec: Some(hook_cmd.clone()),
            exec_timeout_secs: 5,
            quiet: true,
        },
    };
    let opts = WatchOptions {
        limit: Some(6),
        timeout_secs: Some(10),
        exec: Some(hook_cmd),
        exec_timeout_secs: 5,
        quiet: true,
        max_concurrent_hooks: 2,
        ..Default::default()
    };

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;
    assert_eq!(
        code,
        ExitCode::Ok as i32,
        "stderr: {}",
        String::from_utf8_lossy(&err)
    );

    let mut done_count = 0usize;
    let mut max_seen = 0usize;
    for entry in std::fs::read_dir(&track_dir).unwrap() {
        let path = entry.unwrap().path();
        let name = path.file_name().unwrap().to_string_lossy();
        if name.starts_with("done.") {
            done_count += 1;
        } else if name.starts_with("peak.") {
            let count: usize = std::fs::read_to_string(&path)
                .unwrap()
                .trim()
                .parse()
                .unwrap();
            assert!(
                (1..=2).contains(&count),
                "observed invalid concurrency {count}"
            );
            max_seen = max_seen.max(count);
        }
    }
    assert_eq!(done_count, 6, "all 6 hooks must complete");
    assert_eq!(
        max_seen, 2,
        "hooks should utilize up to limit=2 concurrently"
    );

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn unix_watch_exec_zero_concurrency_clamps_to_one_without_deadlock() {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (tmp_dir, sock_path) = short_watch_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        w.write_all(
            b"{\"type\":\"new_message\",\"message\":{\"id\":\"m1\",\"account_id\":\"work\",\"subject\":\"Single\",\"from\":{\"address\":\"a@b.c\"}}}\n",
        )
        .await
        .unwrap();
        w.flush().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    });

    let marker = tmp_dir.join("ran.txt");
    let hook_cmd = format!("touch '{}'", marker.display());
    let args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Watch {
            event: vec![],
            account: None,
            from: None,
            contains: None,
            once: true,
            limit: None,
            timeout_secs: Some(5),
            exec: Some(hook_cmd.clone()),
            exec_timeout_secs: 5,
            quiet: true,
        },
    };
    let opts = WatchOptions {
        once: true,
        timeout_secs: Some(5),
        exec: Some(hook_cmd),
        exec_timeout_secs: 5,
        quiet: true,
        max_concurrent_hooks: 0,
        ..Default::default()
    };

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_watch_with_io(&args, &opts, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert!(marker.exists());

    server.abort();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}
