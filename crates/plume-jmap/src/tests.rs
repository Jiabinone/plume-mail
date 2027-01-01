use super::*;
use plume_core::{AccountColor, AccountId, AccountProtocol, OutboxAttachmentRef};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

async fn read_http_request(sock: &mut tokio::net::TcpStream) -> (String, String, Vec<u8>) {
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
            let first_line = headers_str.lines().next().unwrap_or("").to_owned();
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
                let body = req_buf[body_start..body_start + content_len].to_vec();
                return (first_line, headers_str, body);
            }
        }
    }
    (String::new(), String::new(), Vec::new())
}

#[tokio::test]
async fn send_message_uploads_blobs_and_includes_cc_bcc_threading_and_attachments() {
    let tmp_path = std::env::temp_dir().join(format!("plume-jmap-att-{}.pdf", std::process::id()));
    let att_bytes = b"%PDF-1.7\njmap-blob-payload";
    std::fs::write(&tmp_path, att_bytes).unwrap();

    let uploaded_blob = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<u8>::new()));
    let uploaded_ct = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let api_payload = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));

    let ub = uploaded_blob.clone();
    let uct = uploaded_ct.clone();
    let ap = api_payload.clone();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        for _ in 0..3 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, headers, body) = read_http_request(&mut sock).await;
            let resp_body = if first_line.starts_with("GET /jmap/session") {
                serde_json::json!({
                    "apiUrl": format!("http://{addr}/jmap/api"),
                    "uploadUrl": format!("http://{addr}/jmap/upload/{{accountId}}"),
                    "primaryAccounts": {
                        "urn:ietf:params:jmap:mail": "acct-42"
                    }
                })
                .to_string()
            } else if first_line.starts_with("POST /jmap/upload/acct-42") {
                *ub.lock().await = body.clone();
                let ct = headers
                    .lines()
                    .find_map(|l| {
                        let (k, v) = l.split_once(':')?;
                        k.eq_ignore_ascii_case("content-type")
                            .then(|| v.trim().to_owned())
                    })
                    .unwrap_or_default();
                *uct.lock().await = ct;
                serde_json::json!({
                    "accountId": "acct-42",
                    "blobId": "blob-999",
                    "type": "application/pdf",
                    "size": body.len()
                })
                .to_string()
            } else if first_line.starts_with("POST /jmap/api") {
                *ap.lock().await = String::from_utf8_lossy(&body).into_owned();
                serde_json::json!({
                    "methodResponses": [
                        ["Email/set", { "created": { "draft1": { "id": "em-1" } } }, "e0"]
                    ]
                })
                .to_string()
            } else {
                panic!("unexpected request: {first_line}");
            };
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let acct = AccountConfig {
        id: AccountId::new("fastmail"),
        display_name: "Fastmail".to_owned(),
        email: EmailAddress::new(Some("Jiabin".to_owned()), "me@fastmail.com"),
        color: AccountColor::Purple,
        protocol: AccountProtocol::Jmap,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: Some(format!("http://{addr}/jmap/session")),
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend = JmapBackend::new(acct, SecretValue::new("jmap-tok")).unwrap();
    let req = SendRequest {
        account_id: AccountId::new("fastmail"),
        idempotency_key: "k-jmap-1".to_owned(),
        to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
        cc: vec![EmailAddress::new(
            Some("Carol".to_owned()),
            "carol@example.com",
        )],
        bcc: vec![EmailAddress::new(
            Some("Audit".to_owned()),
            "audit@example.com",
        )],
        subject: "JMAP Specs".to_owned(),
        text_body: "Attached specs.".to_owned(),
        html_body: None,
        in_reply_to: Some("<parent-1@example.com>".to_owned()),
        references: vec![
            "<root-0@example.com>".to_owned(),
            "<parent-1@example.com>".to_owned(),
        ],
        attachments: vec![OutboxAttachmentRef {
            upload_id: "u-jmap-1".to_owned(),
            filename: "specs.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            path: tmp_path.display().to_string(),
        }],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: Some("auto-replied".to_owned()),
    };

    backend.send_message(&req).await.unwrap();
    server.await.unwrap();

    assert_eq!(*uploaded_blob.lock().await, att_bytes);
    assert_eq!(*uploaded_ct.lock().await, "application/pdf");

    let api_json: serde_json::Value = serde_json::from_str(&api_payload.lock().await).unwrap();
    let draft = &api_json["methodCalls"][0][1]["create"]["draft1"];
    assert_eq!(draft["header:Auto-Submitted"], "auto-replied");
    assert_eq!(draft["header:X-Auto-Response-Suppress"], "All");
    assert_eq!(draft["header:Precedence"], "auto_reply");
    assert_eq!(draft["to"][0]["email"], "bob@example.com");
    assert_eq!(draft["cc"][0]["email"], "carol@example.com");
    assert_eq!(draft["bcc"][0]["email"], "audit@example.com");
    assert_eq!(
        draft["inReplyTo"],
        serde_json::json!(["<parent-1@example.com>"])
    );
    assert_eq!(
        draft["references"],
        serde_json::json!(["<root-0@example.com>", "<parent-1@example.com>"])
    );
    let atts = draft["attachments"].as_array().expect("jmap attachments");
    assert_eq!(atts.len(), 1);
    assert_eq!(atts[0]["blobId"], "blob-999");
    assert_eq!(atts[0]["name"], "specs.pdf");
    assert_eq!(atts[0]["type"], "application/pdf");

    let _ = std::fs::remove_file(&tmp_path);
}

#[tokio::test]
async fn send_message_with_attachments_fails_cleanly_when_session_lacks_upload_url() {
    let tmp_path =
        std::env::temp_dir().join(format!("plume-jmap-nourl-{}.txt", std::process::id()));
    std::fs::write(&tmp_path, b"hello").unwrap();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let _ = read_http_request(&mut sock).await;
        let resp_body = serde_json::json!({
            "apiUrl": format!("http://{addr}/jmap/api"),
            "primaryAccounts": { "urn:ietf:params:jmap:mail": "acct-42" }
        })
        .to_string();
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            resp_body.len(),
            resp_body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let acct = AccountConfig {
        id: AccountId::new("fastmail"),
        display_name: "Fastmail".to_owned(),
        email: EmailAddress::new(None, "me@fastmail.com"),
        color: AccountColor::Purple,
        protocol: AccountProtocol::Jmap,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: Some(format!("http://{addr}/jmap/session")),
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend = JmapBackend::new(acct, SecretValue::new("jmap-tok")).unwrap();
    let req = SendRequest {
        account_id: AccountId::new("fastmail"),
        idempotency_key: "k-jmap-2".to_owned(),
        to: vec![EmailAddress::new(None, "bob@example.com")],
        cc: vec![],
        bcc: vec![],
        subject: "No Upload URL".to_owned(),
        text_body: "Body".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![OutboxAttachmentRef {
            upload_id: "u1".to_owned(),
            filename: "note.txt".to_owned(),
            content_type: "text/plain".to_owned(),
            path: tmp_path.display().to_string(),
        }],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };

    let err = backend.send_message(&req).await.unwrap_err();
    assert!(err.to_string().contains("uploadUrl"));
    server.await.unwrap();
    let _ = std::fs::remove_file(&tmp_path);
}

#[test]
fn resolve_upload_url_rejects_https_to_http_downgrade_and_encodes_account_id() {
    let downgrade = JmapBackend::resolve_upload_url(
        "https://api.fastmail.com/jmap/session",
        "http://evil.example/upload/{accountId}",
        "acct-42",
    );
    assert!(
        downgrade.is_err(),
        "must reject http:// uploadUrl when session_url is https://"
    );

    let encoded = JmapBackend::resolve_upload_url(
        "https://api.fastmail.com/jmap/session",
        "https://api.fastmail.com/jmap/upload/{accountId}/",
        "acct/42?x=1#frag",
    )
    .unwrap();
    assert_eq!(
        encoded,
        "https://api.fastmail.com/jmap/upload/acct%2F42%3Fx%3D1%23frag/"
    );
}

#[tokio::test]
async fn sync_folder_extracts_authentication_results_and_reply_to() {
    let api_payload = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let ap = api_payload.clone();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        for _ in 0..2 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, _headers, body) = read_http_request(&mut sock).await;
            let resp_body = if first_line.starts_with("GET /jmap/session") {
                serde_json::json!({
                    "apiUrl": format!("http://{addr}/jmap/api"),
                    "primaryAccounts": {
                        "urn:ietf:params:jmap:mail": "acct-42"
                    }
                })
                .to_string()
            } else if first_line.starts_with("POST /jmap/api") {
                *ap.lock().await = String::from_utf8_lossy(&body).into_owned();
                serde_json::json!({
                    "methodResponses": [
                        ["Email/query", { "ids": ["jm-1"] }, "q0"],
                        ["Email/get", {
                            "list": [{
                                "id": "jm-1",
                                "messageId": ["<jm-1@example.com>"],
                                "subject": "JMAP Security Test",
                                "from": [{ "name": "Sender", "email": "sender@example.com" }],
                                "replyTo": [{ "name": "Ops", "email": "ops@reply.example" }],
                                "header:Authentication-Results:all": [
                                    "mx.fastmail.com; spf=pass; dkim=pass; dmarc=pass",
                                    "relay.old.example; spf=fail; dkim=fail; dmarc=fail"
                                ],
                                "preview": "Hello",
                                "keywords": {},
                                "size": 512
                            }]
                        }, "g0"]
                    ]
                })
                .to_string()
            } else {
                panic!("unexpected jmap request: {first_line}");
            };
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let acct = AccountConfig {
        id: AccountId::new("fastmail"),
        display_name: "Fastmail".to_owned(),
        email: EmailAddress::new(None, "me@fastmail.com"),
        color: AccountColor::Purple,
        protocol: AccountProtocol::Jmap,
        enabled: true,
        proxy: None,
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: Some(format!("http://{addr}/jmap/session")),
        oauth: None,
        secret: None,
        signature: None,
    };
    let backend = JmapBackend::new(acct, SecretValue::new("jmap-tok")).unwrap();
    let delta = backend
        .sync_folder(&FolderPath::new("mb-inbox"), None, 10)
        .await
        .unwrap();
    server.await.unwrap();

    let req_json: serde_json::Value = serde_json::from_str(&api_payload.lock().await).unwrap();
    let props = req_json["methodCalls"][1][1]["properties"]
        .as_array()
        .expect("Email/get properties");
    assert!(props.iter().any(|p| p.as_str() == Some("replyTo")));
    assert!(
        props
            .iter()
            .any(|p| p.as_str() == Some("header:Authentication-Results:all"))
    );

    assert_eq!(delta.messages.len(), 1);
    let msg = &delta.messages[0];
    let auth_raw = msg
        .authentication_results
        .as_deref()
        .expect("Authentication-Results must be extracted");
    assert!(auth_raw.contains('\n'));
    let auth = plume_core::parse_authentication_results(Some(auth_raw));
    assert_eq!(auth.spf, plume_core::AuthCheckStatus::Pass);
    assert_eq!(auth.dkim, plume_core::AuthCheckStatus::Pass);
    assert_eq!(auth.dmarc, plume_core::AuthCheckStatus::Pass);
    assert_eq!(msg.reply_to.as_deref(), Some("ops@reply.example"));
}

fn sample_jmap_account(proxy: Option<&str>, session_url: Option<&str>) -> AccountConfig {
    AccountConfig {
        id: AccountId::new("fastmail"),
        display_name: "Fastmail".to_owned(),
        email: EmailAddress::new(None, "me@fastmail.com"),
        color: AccountColor::Purple,
        protocol: AccountProtocol::Jmap,
        enabled: true,
        proxy: proxy.map(str::to_owned),
        sync_on_start: true,
        imap: None,
        smtp: None,
        jmap_session_url: session_url.map(str::to_owned),
        oauth: None,
        secret: None,
        signature: None,
    }
}

#[test]
fn jmap_client_initialization_accepts_valid_config_and_rejects_invalid_proxy() {
    let default_backend =
        JmapBackend::new(sample_jmap_account(None, None), SecretValue::new("tok")).unwrap();
    assert_eq!(
        default_backend.session_url,
        "https://api.fastmail.com/jmap/session"
    );
    assert!(
        JmapBackend::new(
            sample_jmap_account(Some("   "), None),
            SecretValue::new("tok")
        )
        .is_ok()
    );
    assert!(
        JmapBackend::new(
            sample_jmap_account(Some("http://127.0.0.1:8080"), None),
            SecretValue::new("tok"),
        )
        .is_ok()
    );

    let err = JmapBackend::new(
        sample_jmap_account(Some("://bad-proxy"), None),
        SecretValue::new("tok"),
    )
    .err()
    .expect("invalid proxy URL must return Proxy error");
    assert!(
        matches!(err, CoreError::Proxy(_)),
        "expected CoreError::Proxy, got: {err:?}"
    );
    assert_eq!(
        JMAP_HTTP_CONNECT_TIMEOUT,
        std::time::Duration::from_secs(15)
    );
    assert_eq!(
        JMAP_HTTP_REQUEST_TIMEOUT,
        std::time::Duration::from_secs(30)
    );
}

#[tokio::test]
async fn jmap_http_client_times_out_stalled_endpoint() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let _server = tokio::spawn(async move {
        let (_sock, _) = listener.accept().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_secs(2)).await;
    });

    let client = build_jmap_http_client(
        None,
        std::time::Duration::from_millis(25),
        std::time::Duration::from_millis(35),
    )
    .unwrap();
    let err = client
        .get(format!("http://{addr}/jmap/session"))
        .send()
        .await
        .unwrap_err();
    assert!(err.is_timeout(), "expected timeout error, got: {err}");
}

#[tokio::test]
async fn send_message_omits_rfc3834_headers_when_crlf_injected() {
    let api_payload = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let ap = api_payload.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        for _ in 0..2 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, _headers, body) = read_http_request(&mut sock).await;
            let resp_body = if first_line.starts_with("GET /jmap/session") {
                serde_json::json!({
                    "apiUrl": format!("http://{addr}/jmap/api"),
                    "primaryAccounts": { "urn:ietf:params:jmap:mail": "acct-42" }
                })
                .to_string()
            } else {
                *ap.lock().await = String::from_utf8_lossy(&body).into_owned();
                serde_json::json!({ "methodResponses": [["Email/set", {}, "e0"]] }).to_string()
            };
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let backend = JmapBackend::new(
        sample_jmap_account(None, Some(&format!("http://{addr}/jmap/session"))),
        SecretValue::new("tok"),
    )
    .unwrap();
    let req = SendRequest {
        account_id: AccountId::new("fastmail"),
        idempotency_key: "k-crlf".to_owned(),
        to: vec![EmailAddress::new(None, "bob@example.com")],
        cc: vec![],
        bcc: vec![],
        subject: "Test".to_owned(),
        text_body: "Body".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: Some("auto-replied\r\nBcc: evil@attacker.com".to_owned()),
    };
    backend.send_message(&req).await.unwrap();
    server.await.unwrap();
    let api_json: serde_json::Value = serde_json::from_str(&api_payload.lock().await).unwrap();
    let draft = &api_json["methodCalls"][0][1]["create"]["draft1"];
    assert!(draft.get("header:Auto-Submitted").is_none());
    assert!(draft.get("header:X-Auto-Response-Suppress").is_none());
}
