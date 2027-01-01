use super::*;
use plume_core::{AccountColor, AccountId, AccountProtocol};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

async fn read_http_body(sock: &mut tokio::net::TcpStream) -> String {
    let mut buf = Vec::new();
    let mut chunk = [0u8; 4096];
    let mut content_len: Option<usize> = None;
    let mut header_end: Option<usize> = None;

    loop {
        let n = sock.read(&mut chunk).await.unwrap();
        if n == 0 {
            break;
        }
        buf.extend_from_slice(&chunk[..n]);
        if header_end.is_none()
            && let Some(pos) = buf.windows(4).position(|w| w == b"\r\n\r\n")
        {
            let hdrs = String::from_utf8_lossy(&buf[..pos]);
            for line in hdrs.lines() {
                if let Some((k, v)) = line.split_once(':')
                    && k.trim().eq_ignore_ascii_case("content-length")
                {
                    content_len = v.trim().parse().ok();
                }
            }
            header_end = Some(pos + 4);
        }
        if let Some(start) = header_end {
            let need = content_len.unwrap_or(0);
            if buf.len() >= start + need {
                return String::from_utf8_lossy(&buf[start..start + need]).into_owned();
            }
        }
    }
    String::new()
}

#[tokio::test]
async fn send_message_retries_with_x_header_only_when_auto_submitted_rejected() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();

    let server = tokio::spawn(async move {
        for status_line in ["HTTP/1.1 400 Bad Request", "HTTP/1.1 202 Accepted"] {
            let (mut sock, _) = listener.accept().await.unwrap();
            let body = read_http_body(&mut sock).await;
            captured_srv.lock().await.push(body);
            let resp = format!("{status_line}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let acct = AccountConfig {
        id: AccountId::new("outlook"),
        display_name: "Outlook".to_owned(),
        email: EmailAddress::new(None, "me@outlook.com"),
        color: AccountColor::Blue,
        protocol: AccountProtocol::MicrosoftGraph,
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
        GraphBackend::with_base_url(acct, SecretValue::new("tok"), format!("http://{addr}"))
            .unwrap();
    let req = SendRequest {
        account_id: AccountId::new("outlook"),
        idempotency_key: "k-graph-ooo-fallback".to_owned(),
        to: vec![EmailAddress::new(None, "bob@example.com")],
        cc: vec![],
        bcc: vec![],
        subject: "Out of Office".to_owned(),
        text_body: "Back Monday".to_owned(),
        html_body: None,
        in_reply_to: None,
        references: vec![],
        attachments: vec![],
        undo_window_secs: None,
        send_at_ts: None,
        follow_up_after_secs: None,
        draft_uid: None,
        auto_submitted: Some("auto-replied".to_owned()),
    };

    backend.send_message(&req).await.unwrap();
    server.await.unwrap();

    let bodies = captured.lock().await;
    assert_eq!(bodies.len(), 2);

    let first: serde_json::Value = serde_json::from_str(&bodies[0]).unwrap();
    let first_headers = first["message"]["internetMessageHeaders"]
        .as_array()
        .unwrap();
    assert_eq!(first_headers.len(), 2);
    assert_eq!(first_headers[0]["name"], "Auto-Submitted");
    assert_eq!(first_headers[1]["name"], "X-Auto-Response-Suppress");

    let second: serde_json::Value = serde_json::from_str(&bodies[1]).unwrap();
    let second_headers = second["message"]["internetMessageHeaders"]
        .as_array()
        .unwrap();
    assert_eq!(second_headers.len(), 1);
    assert_eq!(second_headers[0]["name"], "X-Auto-Response-Suppress");
    assert_eq!(second_headers[0]["value"], "All");
}
