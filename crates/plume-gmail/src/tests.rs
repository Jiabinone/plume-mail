use super::*;
use plume_core::{
    AccountColor, AccountId, AccountProtocol, EmailAddress, FolderPath, MailBackend, SpecialUse,
};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

#[tokio::test]
async fn lists_gmail_labels_from_mock_server() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 2048];
        let _ = sock.read(&mut buf).await.unwrap();
        let body =
            r#"{"labels":[{"id":"INBOX","name":"INBOX","messagesUnread":3,"messagesTotal":25}]}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let acct = AccountConfig {
        id: AccountId::new("gmail"),
        display_name: "Gmail".to_owned(),
        email: EmailAddress::new(None, "me@gmail.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::GmailApi,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend =
        GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
            .unwrap();
    let folders = backend.list_folders().await.unwrap();
    assert_eq!(folders.len(), 1);
    assert_eq!(folders[0].special_use, SpecialUse::Inbox);
    assert_eq!(folders[0].unread_count, 3);
    server.await.unwrap();
}

#[tokio::test]
async fn send_message_transmits_rfc5322_mime_with_cc_bcc_threading_and_attachments() {
    use mail_parser::MessageParser;

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let tmp_path = std::env::temp_dir().join(format!("plume-gmail-att-{short}.pdf"));
    let att_bytes = b"%PDF-1.4\n\x00\xffhello-gmail-att";
    std::fs::write(&tmp_path, att_bytes).unwrap();

    let captured_body = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let captured_srv = captured_body.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut req_buf = Vec::new();
        let mut chunk = [0u8; 4096];
        loop {
            let n = sock.read(&mut chunk).await.unwrap();
            if n == 0 {
                break;
            }
            req_buf.extend_from_slice(&chunk[..n]);
            if let Some(pos) = req_buf.windows(4).position(|w| w == b"\r\n\r\n") {
                let headers_str = String::from_utf8_lossy(&req_buf[..pos]);
                let content_len = headers_str
                    .lines()
                    .find_map(|l| {
                        let (k, v) = l.split_once(':')?;
                        k.eq_ignore_ascii_case("content-length")
                            .then(|| v.trim().parse::<usize>().ok())
                            .flatten()
                    })
                    .unwrap_or(0);
                let body_start = pos + 4;
                if req_buf.len() >= body_start + content_len {
                    let body =
                        String::from_utf8_lossy(&req_buf[body_start..body_start + content_len])
                            .into_owned();
                    *captured_srv.lock().await = body;
                    break;
                }
            }
        }
        let resp_body = r#"{"id":"gmail-msg-1","threadId":"t1"}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            resp_body.len(),
            resp_body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let acct = AccountConfig {
        id: AccountId::new("gmail"),
        display_name: "Gmail".to_owned(),
        email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::GmailApi,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend =
        GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
            .unwrap();

    let req = SendRequest {
        account_id: AccountId::new("gmail"),
        idempotency_key: "k-gmail-1".to_owned(),
        to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
        cc: vec![EmailAddress::new(
            Some("Carol".to_owned()),
            "carol@example.com",
        )],
        bcc: vec![EmailAddress::new(
            Some("Audit".to_owned()),
            "audit@example.com",
        )],
        subject: "季度评审：Plume 附件测试".to_owned(),
        text_body: "Plain body text".to_owned(),
        html_body: Some("<p>HTML body text</p>".to_owned()),
        in_reply_to: Some("<parent-1@example.com>".to_owned()),
        references: vec![
            "<root-0@example.com>".to_owned(),
            "<parent-1@example.com>".to_owned(),
        ],
        attachments: vec![plume_core::OutboxAttachmentRef {
            upload_id: "u1".to_owned(),
            filename: "deck.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            path: tmp_path.display().to_string(),
        }],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };

    let raw_returned = backend.send_message(&req).await.unwrap();
    server.await.unwrap();

    let json_body: serde_json::Value = serde_json::from_str(&captured_body.lock().await).unwrap();
    let raw_b64 = json_body["raw"].as_str().unwrap();
    let raw_bytes = URL_SAFE_NO_PAD.decode(raw_b64).unwrap();
    assert_eq!(raw_bytes, raw_returned);

    let parsed = MessageParser::default()
        .parse(&raw_bytes)
        .expect("valid RFC 5322 MIME message");
    assert_eq!(parsed.subject(), Some("季度评审：Plume 附件测试"));
    assert_eq!(
        parsed.from().unwrap().first().unwrap().address(),
        Some("me@gmail.com")
    );
    assert_eq!(
        parsed.to().unwrap().first().unwrap().address(),
        Some("bob@example.com")
    );
    assert_eq!(
        parsed.cc().unwrap().first().unwrap().address(),
        Some("carol@example.com")
    );
    assert_eq!(
        parsed.bcc().unwrap().first().unwrap().address(),
        Some("audit@example.com")
    );
    assert_eq!(
        parsed.in_reply_to().and_then(|l| l.first()),
        Some("parent-1@example.com")
    );
    let refs: Vec<&str> = parsed
        .references()
        .map(|l| l.iter().collect())
        .unwrap_or_default();
    assert_eq!(refs, vec!["root-0@example.com", "parent-1@example.com"]);
    assert!(parsed.body_text(0).unwrap().contains("Plain body text"));
    assert!(
        parsed
            .body_html(0)
            .unwrap()
            .contains("<p>HTML body text</p>")
    );

    let atts: Vec<_> = parsed.attachments().collect();
    assert_eq!(atts.len(), 1);
    assert_eq!(atts[0].attachment_name(), Some("deck.pdf"));
    assert_eq!(atts[0].decoded().as_ref(), att_bytes);

    let _ = std::fs::remove_file(&tmp_path);
}

#[tokio::test]
async fn send_message_supports_bcc_only_recipients() {
    use mail_parser::MessageParser;

    let captured_body = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let captured_srv = captured_body.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut req_buf = Vec::new();
        let mut chunk = [0u8; 4096];
        loop {
            let n = sock.read(&mut chunk).await.unwrap();
            if n == 0 {
                break;
            }
            req_buf.extend_from_slice(&chunk[..n]);
            if let Some(pos) = req_buf.windows(4).position(|w| w == b"\r\n\r\n") {
                let headers_str = String::from_utf8_lossy(&req_buf[..pos]);
                let content_len = headers_str
                    .lines()
                    .find_map(|l| {
                        let (k, v) = l.split_once(':')?;
                        k.eq_ignore_ascii_case("content-length")
                            .then(|| v.trim().parse::<usize>().ok())
                            .flatten()
                    })
                    .unwrap_or(0);
                let body_start = pos + 4;
                if req_buf.len() >= body_start + content_len {
                    let body =
                        String::from_utf8_lossy(&req_buf[body_start..body_start + content_len])
                            .into_owned();
                    *captured_srv.lock().await = body;
                    break;
                }
            }
        }
        let resp_body = r#"{"id":"gmail-bcc-only","threadId":"t-bcc"}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            resp_body.len(),
            resp_body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let acct = AccountConfig {
        id: AccountId::new("gmail"),
        display_name: "Gmail".to_owned(),
        email: EmailAddress::new(Some("Jiabin".to_owned()), "me@gmail.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::GmailApi,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend =
        GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
            .unwrap();

    let req = SendRequest {
        account_id: AccountId::new("gmail"),
        idempotency_key: "k-gmail-bcc-only".to_owned(),
        to: vec![],
        cc: vec![],
        bcc: vec![EmailAddress::new(
            Some("Alice".to_owned()),
            "alice@example.com",
        )],
        subject: "BCC-only announcement".to_owned(),
        text_body: "Confidential update.".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };

    let raw_returned = backend.send_message(&req).await.unwrap();
    server.await.unwrap();

    let json_body: serde_json::Value = serde_json::from_str(&captured_body.lock().await).unwrap();
    let raw_b64 = json_body["raw"].as_str().unwrap();
    let raw_bytes = URL_SAFE_NO_PAD.decode(raw_b64).unwrap();
    assert_eq!(raw_bytes, raw_returned);

    let raw_str = String::from_utf8_lossy(&raw_bytes);
    assert!(
        raw_str.contains("Bcc:") && raw_str.contains("alice@example.com"),
        "raw MIME must preserve Bcc header for Gmail API: {raw_str}"
    );

    let parsed = MessageParser::default()
        .parse(&raw_bytes)
        .expect("valid RFC 5322 MIME message");
    assert!(parsed.to().is_none());
    assert_eq!(
        parsed.bcc().unwrap().first().unwrap().address(),
        Some("alice@example.com")
    );
}

#[tokio::test]
async fn sync_folder_extracts_authentication_results_and_reply_to() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        for _ in 0..3 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 4096];
            let n = sock.read(&mut buf).await.unwrap();
            let req = String::from_utf8_lossy(&buf[..n]);
            let first_line = req.lines().next().unwrap_or("");
            let body = if first_line.starts_with("GET /labels") {
                r#"{"labels":[]}"#.to_owned()
            } else if first_line.starts_with("GET /messages?") {
                r#"{"messages":[{"id":"m-sec-1"}]}"#.to_owned()
            } else if first_line.starts_with("GET /messages/m-sec-1") {
                serde_json::json!({
                    "id": "m-sec-1",
                    "snippet": "Verify now",
                    "labelIds": ["INBOX", "UNREAD"],
                    "internalDate": "1700000000000",
                    "payload": {
                        "headers": [
                            { "name": "Authentication-Results", "value": "mx.google.com; spf=fail; dkim=pass; dmarc=fail" },
                            { "name": "Authentication-Results", "value": "relay.other.example; spf=pass; dkim=pass; dmarc=pass" },
                            { "name": "From", "value": "alert@example.com" },
                            { "name": "Reply-To", "value": "Verify Support <verify@reply.example>" },
                            { "name": "Subject", "value": "Security Alert" }
                        ],
                        "body": { "data": URL_SAFE_NO_PAD.encode("Body text") }
                    }
                })
                .to_string()
            } else {
                panic!("unexpected gmail request: {first_line}");
            };
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let acct = AccountConfig {
        id: AccountId::new("gmail"),
        display_name: "Gmail".to_owned(),
        email: EmailAddress::new(None, "me@gmail.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::GmailApi,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend =
        GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
            .unwrap();
    let delta = backend
        .sync_folder(&FolderPath::new("INBOX"), None, 10)
        .await
        .unwrap();
    server.await.unwrap();

    assert_eq!(delta.messages.len(), 1);
    let msg = &delta.messages[0];
    let auth_raw = msg
        .authentication_results
        .as_deref()
        .expect("Authentication-Results must be extracted");
    let auth = plume_core::parse_authentication_results(Some(auth_raw));
    assert_eq!(auth.spf, plume_core::AuthCheckStatus::Fail);
    assert_eq!(auth.dkim, plume_core::AuthCheckStatus::Pass);
    assert_eq!(auth.dmarc, plume_core::AuthCheckStatus::Fail);
    assert_eq!(msg.reply_to.as_deref(), Some("verify@reply.example"));
}

#[tokio::test]
async fn sync_folder_parses_from_display_name_and_quoted_angle_smuggling() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        for _ in 0..3 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 4096];
            let n = sock.read(&mut buf).await.unwrap();
            let req = String::from_utf8_lossy(&buf[..n]);
            let first_line = req.lines().next().unwrap_or("");
            let body = if first_line.starts_with("GET /labels") {
                r#"{"labels":[]}"#.to_owned()
            } else if first_line.starts_with("GET /messages?") {
                r#"{"messages":[{"id":"m-spoof-1"}]}"#.to_owned()
            } else if first_line.starts_with("GET /messages/m-spoof-1") {
                serde_json::json!({
                    "id": "m-spoof-1",
                    "snippet": "Wire transfer needed",
                    "labelIds": ["INBOX", "UNREAD"],
                    "internalDate": "1700000000000",
                    "payload": {
                        "headers": [
                            { "name": "From", "value": "\"<ceo@acme.com>\" <attacker@gmail.com>" },
                            { "name": "Reply-To", "value": "\"<finance@acme.com>\" <collect@evil.example>" },
                            { "name": "Subject", "value": "Urgent transfer" }
                        ],
                        "body": { "data": URL_SAFE_NO_PAD.encode("Body text") }
                    }
                })
                .to_string()
            } else {
                panic!("unexpected gmail request: {first_line}");
            };
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let acct = AccountConfig {
        id: AccountId::new("gmail"),
        display_name: "Gmail".to_owned(),
        email: EmailAddress::new(None, "me@gmail.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::GmailApi,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend =
        GmailBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
            .unwrap();
    let delta = backend
        .sync_folder(&FolderPath::new("INBOX"), None, 10)
        .await
        .unwrap();
    server.await.unwrap();

    assert_eq!(delta.messages.len(), 1);
    let msg = &delta.messages[0];
    assert_eq!(msg.from.name.as_deref(), Some("<ceo@acme.com>"));
    assert_eq!(msg.from.address, "attacker@gmail.com");
    assert_eq!(msg.reply_to.as_deref(), Some("collect@evil.example"));

    let report = plume_core::analyze_message_security(&plume_core::SecurityAnalysisInput {
        from_name: msg.from.name.as_deref(),
        from_addr: &msg.from.address,
        reply_to: msg.reply_to.as_deref(),
        ..Default::default()
    });
    assert_eq!(report.risk_level, plume_core::SecurityRiskLevel::High);
    assert!(
        report
            .signals
            .iter()
            .any(|s| s.kind == plume_core::SecuritySignalKind::DisplayNameSpoof)
    );
}

pub(super) async fn read_http_request(sock: &mut tokio::net::TcpStream) -> (String, String) {
    let mut req_buf = Vec::new();
    let mut chunk = [0u8; 4096];
    loop {
        let n = sock.read(&mut chunk).await.unwrap();
        if n == 0 {
            break;
        }
        req_buf.extend_from_slice(&chunk[..n]);
        if let Some(pos) = req_buf.windows(4).position(|w| w == b"\r\n\r\n") {
            let headers_str = String::from_utf8_lossy(&req_buf[..pos]).into_owned();
            let content_len = headers_str
                .lines()
                .find_map(|l| {
                    let (k, v) = l.split_once(':')?;
                    k.eq_ignore_ascii_case("content-length")
                        .then(|| v.trim().parse::<usize>().ok())
                        .flatten()
                })
                .unwrap_or(0);
            let body_start = pos + 4;
            if req_buf.len() >= body_start + content_len {
                let first_line = headers_str.lines().next().unwrap_or("").to_owned();
                let body = String::from_utf8_lossy(&req_buf[body_start..body_start + content_len])
                    .into_owned();
                return (first_line, body);
            }
        }
    }
    (String::new(), String::new())
}

pub(super) fn test_gmail_account() -> AccountConfig {
    AccountConfig {
        id: AccountId::new("gmail"),
        display_name: "Gmail".to_owned(),
        email: EmailAddress::new(None, "me@gmail.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::GmailApi,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    }
}
