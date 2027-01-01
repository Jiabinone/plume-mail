use super::tests::{read_http_request, test_gmail_account};
use super::*;
use plume_core::{
    AccountColor, AccountId, AccountProtocol, EmailAddress, FolderPath, MailBackend, MessageUid,
};
use tokio::io::AsyncWriteExt;
use tokio::net::TcpListener;

#[tokio::test]
async fn sync_folder_hydrates_user_labels_and_skips_system_labels() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        for _ in 0..3 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, _) = read_http_request(&mut sock).await;
            let body = if first_line.starts_with("GET /labels") {
                serde_json::json!({
                    "labels": [
                        { "id": "INBOX", "name": "INBOX", "type": "system" },
                        { "id": "UNREAD", "name": "UNREAD", "type": "system" },
                        { "id": "CATEGORY_PERSONAL", "name": "Personal", "type": "system" },
                        { "id": "Label_vip", "name": "VIP", "type": "user" },
                        { "id": "Label_cn", "name": "重要项目", "type": "user" }
                    ]
                })
                .to_string()
            } else if first_line.starts_with("GET /messages?") {
                r#"{"messages":[{"id":"m-lbl-1"}]}"#.to_owned()
            } else if first_line.starts_with("GET /messages/m-lbl-1") {
                serde_json::json!({
                    "id": "m-lbl-1",
                    "snippet": "Quarterly update",
                    "labelIds": ["INBOX", "UNREAD", "CATEGORY_PERSONAL", "Label_vip", "Label_cn", "Label_vip"],
                    "internalDate": "1700000000000",
                    "payload": {
                        "headers": [
                            { "name": "From", "value": "boss@example.com" },
                            { "name": "Subject", "value": "Q4 Review" }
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

    let backend = GmailBackend::with_base_url(
        test_gmail_account(),
        SecretValue::new("tok"),
        format!("http://{addr}"),
    )
    .unwrap();
    let delta = backend
        .sync_folder(&FolderPath::new("INBOX"), None, 10)
        .await
        .unwrap();
    server.await.unwrap();

    assert_eq!(delta.messages.len(), 1);
    assert_eq!(
        delta.messages[0].remote_labels,
        vec!["VIP".to_owned(), "重要项目".to_owned()]
    );
}

#[tokio::test]
async fn sync_message_labels_resolves_creates_and_modifies_cached_uid() {
    let captured_create = std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
    let captured_modify = std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
    let create_srv = captured_create.clone();
    let modify_srv = captured_modify.clone();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        // 3 requests for sync_folder + 3 requests for sync_message_labels (GET /labels, POST /labels, POST /modify)
        for _ in 0..6 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, req_body) = read_http_request(&mut sock).await;
            let body = if first_line.starts_with("GET /labels") {
                serde_json::json!({
                    "labels": [
                        { "id": "INBOX", "name": "INBOX", "type": "system" },
                        { "id": "Label_vip", "name": "VIP", "type": "user" },
                        { "id": "Label_old", "name": "Old Tag", "type": "user" }
                    ]
                })
                .to_string()
            } else if first_line.starts_with("GET /messages?") {
                r#"{"messages":[{"id":"m-cached-1"}]}"#.to_owned()
            } else if first_line.starts_with("GET /messages/m-cached-1") {
                serde_json::json!({
                    "id": "m-cached-1",
                    "snippet": "Hello",
                    "labelIds": ["INBOX", "Label_old"],
                    "internalDate": "1700000000000",
                    "payload": {
                        "headers": [
                            { "name": "From", "value": "alice@example.com" },
                            { "name": "Subject", "value": "Hi" }
                        ],
                        "body": { "data": URL_SAFE_NO_PAD.encode("Hi") }
                    }
                })
                .to_string()
            } else if first_line.starts_with("POST /labels") {
                *create_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                serde_json::json!({
                    "id": "Label_new",
                    "name": "重要项目",
                    "type": "user"
                })
                .to_string()
            } else if first_line.starts_with("POST /messages/m-cached-1/modify") {
                *modify_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                r#"{"id":"m-cached-1"}"#.to_owned()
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

    let backend = GmailBackend::with_base_url(
        test_gmail_account(),
        SecretValue::new("tok"),
        format!("http://{addr}"),
    )
    .unwrap();
    let delta = backend
        .sync_folder(&FolderPath::new("INBOX"), None, 10)
        .await
        .unwrap();
    let uid = delta.messages[0].uid;

    backend
        .sync_message_labels(
            &FolderPath::new("INBOX"),
            uid,
            None,
            &["vip".to_owned(), "重要项目".to_owned()],
            &["old tag".to_owned()],
        )
        .await
        .unwrap();
    server.await.unwrap();

    let created_req = captured_create
        .lock()
        .await
        .clone()
        .expect("POST /labels should be called for missing label");
    assert_eq!(created_req["name"], "重要项目");
    assert_eq!(created_req["labelListVisibility"], "labelShow");
    assert_eq!(created_req["messageListVisibility"], "show");

    let modify_req = captured_modify
        .lock()
        .await
        .clone()
        .expect("POST /messages/{id}/modify should be called");
    assert_eq!(
        modify_req["addLabelIds"],
        serde_json::json!(["Label_vip", "Label_new"])
    );
    assert_eq!(
        modify_req["removeLabelIds"],
        serde_json::json!(["Label_old"])
    );
}

#[tokio::test]
async fn sync_message_labels_falls_back_to_rfc822msgid_lookup() {
    let captured_query = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let captured_modify = std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
    let query_srv = captured_query.clone();
    let modify_srv = captured_modify.clone();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        // 3 requests: GET /messages?q=rfc822msgid..., GET /labels, POST /messages/m-fb-42/modify
        for _ in 0..3 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, req_body) = read_http_request(&mut sock).await;
            let body = if first_line.starts_with("GET /messages?") {
                *query_srv.lock().await = first_line.clone();
                r#"{"messages":[{"id":"m-fb-42"}]}"#.to_owned()
            } else if first_line.starts_with("GET /labels") {
                serde_json::json!({
                    "labels": [
                        { "id": "Label_vip", "name": "VIP", "type": "user" }
                    ]
                })
                .to_string()
            } else if first_line.starts_with("POST /messages/m-fb-42/modify") {
                *modify_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                r#"{"id":"m-fb-42"}"#.to_owned()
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

    let backend = GmailBackend::with_base_url(
        test_gmail_account(),
        SecretValue::new("tok"),
        format!("http://{addr}"),
    )
    .unwrap();

    backend
        .sync_message_labels(
            &FolderPath::new("INBOX"),
            MessageUid(99999),
            Some("<msg-abc-123@example.com>"),
            &["VIP".to_owned()],
            &[],
        )
        .await
        .unwrap();
    server.await.unwrap();

    let query_line = captured_query.lock().await.clone();
    assert!(
        query_line.contains("rfc822msgid") && query_line.contains("msg-abc-123"),
        "fallback query should search by rfc822msgid: {query_line}"
    );
    assert!(
        !query_line.contains("%3C") && !query_line.contains('<'),
        "angle brackets should be stripped from rfc822msgid: {query_line}"
    );

    let modify_req = captured_modify
        .lock()
        .await
        .clone()
        .expect("POST /messages/m-fb-42/modify should be called");
    assert_eq!(modify_req["addLabelIds"], serde_json::json!(["Label_vip"]));
    assert_eq!(modify_req["removeLabelIds"], serde_json::json!([]));
}

#[tokio::test]
async fn sync_message_labels_rejects_hostile_rfc822msgid_without_issuing_http_requests() {
    let request_count = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
    let count_srv = request_count.clone();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        if let Ok(Ok((mut sock, _))) =
            tokio::time::timeout(std::time::Duration::from_millis(20), listener.accept()).await
        {
            count_srv.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
            let _ = read_http_request(&mut sock).await;
            let resp = "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            let _ = sock.write_all(resp.as_bytes()).await;
        }
    });

    let backend = GmailBackend::with_base_url(
        test_gmail_account(),
        SecretValue::new("tok"),
        format!("http://{addr}"),
    )
    .unwrap();

    for hostile in [
        "<x@y OR is:starred>",
        "<x@y\" OR is:starred>",
        "<x@y\r\n>",
        "<>",
        "   ",
        "<a@b(c)>",
        "<a@b\\c>",
    ] {
        backend
            .sync_message_labels(
                &FolderPath::new("INBOX"),
                MessageUid(88888),
                Some(hostile),
                &["VIP".to_owned()],
                &[],
            )
            .await
            .unwrap();
    }
    server.await.unwrap();

    assert_eq!(
        request_count.load(std::sync::atomic::Ordering::SeqCst),
        0,
        "hostile Message-ID must be rejected before issuing any Gmail HTTP request"
    );
}

#[tokio::test]
async fn sync_message_labels_skips_system_labels_and_recovers_on_409_conflict() {
    let created_names = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_modify = std::sync::Arc::new(tokio::sync::Mutex::new(None::<serde_json::Value>));
    let created_srv = created_names.clone();
    let modify_srv = captured_modify.clone();

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let server = tokio::spawn(async move {
        let mut get_labels_calls = 0usize;
        // 3 requests for sync_folder + 4 requests for sync_message_labels:
        // GET /labels (initial), POST /labels (Finance -> 409), GET /labels (refetch), POST /modify
        for _ in 0..7 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let (first_line, req_body) = read_http_request(&mut sock).await;
            let (status, body) = if first_line.starts_with("GET /labels") {
                get_labels_calls += 1;
                if get_labels_calls <= 2 {
                    (
                        "200 OK",
                        serde_json::json!({
                            "labels": [
                                { "id": "INBOX", "name": "INBOX", "type": "system" },
                                { "id": "IMPORTANT", "name": "IMPORTANT", "type": "system" }
                            ]
                        })
                        .to_string(),
                    )
                } else {
                    (
                        "200 OK",
                        serde_json::json!({
                            "labels": [
                                { "id": "INBOX", "name": "INBOX", "type": "system" },
                                { "id": "IMPORTANT", "name": "IMPORTANT", "type": "system" },
                                { "id": "Label_fin", "name": "Finance", "type": "user" }
                            ]
                        })
                        .to_string(),
                    )
                }
            } else if first_line.starts_with("GET /messages?") {
                ("200 OK", r#"{"messages":[{"id":"m-sys-1"}]}"#.to_owned())
            } else if first_line.starts_with("GET /messages/m-sys-1") {
                (
                    "200 OK",
                    serde_json::json!({
                        "id": "m-sys-1",
                        "snippet": "Hello",
                        "labelIds": ["INBOX"],
                        "internalDate": "1700000000000",
                        "payload": {
                            "headers": [
                                { "name": "From", "value": "alice@example.com" },
                                { "name": "Subject", "value": "Hi" }
                            ],
                            "body": { "data": URL_SAFE_NO_PAD.encode("Hi") }
                        }
                    })
                    .to_string(),
                )
            } else if first_line.starts_with("POST /labels") {
                let v: serde_json::Value = serde_json::from_str(&req_body).unwrap();
                created_srv
                    .lock()
                    .await
                    .push(v["name"].as_str().unwrap_or_default().to_owned());
                (
                    "409 Conflict",
                    r#"{"error":{"code":409,"message":"Label name exists or conflicts"}}"#
                        .to_owned(),
                )
            } else if first_line.starts_with("POST /messages/m-sys-1/modify") {
                *modify_srv.lock().await = Some(serde_json::from_str(&req_body).unwrap());
                ("200 OK", r#"{"id":"m-sys-1"}"#.to_owned())
            } else {
                panic!("unexpected gmail request: {first_line}");
            };
            let resp = format!(
                "HTTP/1.1 {status}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let backend = GmailBackend::with_base_url(
        test_gmail_account(),
        SecretValue::new("tok"),
        format!("http://{addr}"),
    )
    .unwrap();
    let delta = backend
        .sync_folder(&FolderPath::new("INBOX"), None, 10)
        .await
        .unwrap();
    let uid = delta.messages[0].uid;

    backend
        .sync_message_labels(
            &FolderPath::new("INBOX"),
            uid,
            None,
            &["Important".to_owned(), "Finance".to_owned()],
            &["Starred".to_owned()],
        )
        .await
        .unwrap();
    server.await.unwrap();

    let posted = created_names.lock().await.clone();
    assert_eq!(
        posted,
        vec!["Finance".to_owned()],
        "must skip system label 'Important' and only POST /labels for 'Finance'"
    );

    let modify_req = captured_modify
        .lock()
        .await
        .clone()
        .expect("POST /messages/m-sys-1/modify should be called after 409 recovery");
    assert_eq!(modify_req["addLabelIds"], serde_json::json!(["Label_fin"]));
    assert_eq!(modify_req["removeLabelIds"], serde_json::json!([]));
}

#[test]
fn build_raw_mime_falls_back_to_octet_stream_on_invalid_attachment_mime() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let tmp_path = std::env::temp_dir().join(format!("plume-gmail-bad-mime-{short}.bin"));
    std::fs::write(&tmp_path, b"raw-bytes").unwrap();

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
    let backend = GmailBackend::new(acct, SecretValue::new("tok")).unwrap();
    let req = SendRequest {
        account_id: AccountId::new("gmail"),
        idempotency_key: "k-bad-mime".to_owned(),
        to: vec![EmailAddress::new(None, "bob@example.com")],
        cc: vec![],
        bcc: vec![],
        subject: "Fallback MIME".to_owned(),
        text_body: "Body".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![plume_core::OutboxAttachmentRef {
            upload_id: "u1".to_owned(),
            filename: "blob.bin".to_owned(),
            content_type: "invalid///mime;type".to_owned(),
            path: tmp_path.display().to_string(),
        }],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: None,
    };

    let raw = backend.build_raw_mime(&req).unwrap();
    let raw_str = String::from_utf8(raw).unwrap();
    assert!(raw_str.contains("Content-Type: application/octet-stream"));
    assert!(raw_str.contains("filename=\"blob.bin\""));
    let _ = std::fs::remove_file(&tmp_path);
}
