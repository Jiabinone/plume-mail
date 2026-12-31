use super::*;
use crate::parser::{
    batch_uids_by_size, clean_folder_display_name, extract_attachment_from_raw,
    sanitize_imap_message_id, should_skip_incremental_fetch,
};

#[test]
fn cleans_gmail_folder_display_prefix() {
    assert_eq!(clean_folder_display_name("[Gmail]/重要"), "重要");
    assert_eq!(
        clean_folder_display_name("[Google Mail]/Important"),
        "Important"
    );
    assert_eq!(clean_folder_display_name("主动收藏"), "主动收藏");
}

#[test]
fn incremental_fetch_skips_when_uidnext_shows_no_new_mail() {
    assert!(should_skip_incremental_fetch(0, Some(5000), 2638));
    assert!(should_skip_incremental_fetch(1, Some(2639), 2638));
    assert!(should_skip_incremental_fetch(1, Some(2638), 2638));
    assert!(!should_skip_incremental_fetch(1, Some(2640), 2638));
    assert!(!should_skip_incremental_fetch(1, None, 2638));
    assert!(!should_skip_incremental_fetch(1, Some(0), 2638));
}

#[test]
fn size_aware_batching_isolates_large_messages() {
    let items = vec![
        (1, 50_000),
        (2, 60_000),
        (3, 9_850_000), // 9.85 MB isolated alone
        (4, 40_000),
        (5, 30_000),
    ];
    let batches = batch_uids_by_size(&items, 10, 4 * 1024 * 1024);
    assert_eq!(
        batches,
        vec![
            vec![MessageUid(1), MessageUid(2)],
            vec![MessageUid(3)],
            vec![MessageUid(4), MessageUid(5)],
        ]
    );
}

#[test]
fn parses_list_unsubscribe_headers_from_raw_mime() {
    let raw = concat!(
        "From: Weekly Craft <digest@craft.example.com>\r\n",
        "To: User <user@example.com>\r\n",
        "Subject: Issue 42\r\n",
        "List-Unsubscribe: <mailto:unsub@craft.example.com>, <https://craft.example.com/unsub?t=abc>\r\n",
        "List-Unsubscribe-Post: List-Unsubscribe=One-Click\r\n",
        "\r\n",
        "Hello readers!\r\n"
    );
    let parsed = parse_rfc822(7, raw.as_bytes(), false, false, false, raw.len() as u64);
    assert!(parsed.is_automated);
    assert!(parsed.list_unsubscribe.is_some());
    assert_eq!(
        parsed.list_unsubscribe_post.as_deref(),
        Some("List-Unsubscribe=One-Click")
    );
    let info = plume_core::parse_list_unsubscribe_headers(
        parsed.list_unsubscribe.as_deref(),
        parsed.list_unsubscribe_post.as_deref(),
    );
    assert_eq!(
        info.https_url.as_deref(),
        Some("https://craft.example.com/unsub?t=abc")
    );
    assert_eq!(
        info.mailto.as_deref(),
        Some("mailto:unsub@craft.example.com")
    );
    assert!(info.one_click);
}

#[test]
fn parses_authentication_results_and_reply_to_from_raw_mime() {
    let raw = concat!(
        "Authentication-Results: mx.google.com; spf=pass (google.com: domain of alert@example.com); dkim=pass; dmarc=pass\r\n",
        "Authentication-Results: relay.upstream.example; spf=fail; dkim=fail; dmarc=fail\r\n",
        "From: Security Team <alert@example.com>\r\n",
        "Reply-To: Support Desk <support@reply.example.com>\r\n",
        "To: User <user@example.com>\r\n",
        "Subject: Security Check\r\n",
        "\r\n",
        "Body text\r\n"
    );
    let parsed = parse_rfc822(42, raw.as_bytes(), false, false, false, raw.len() as u64);
    let auth_raw = parsed
        .authentication_results
        .as_deref()
        .expect("Authentication-Results header must be extracted");
    assert!(
        auth_raw.contains("mx.google.com") && auth_raw.contains('\n'),
        "multiple Authentication-Results headers should be joined with newline: {auth_raw}"
    );
    let auth = plume_core::parse_authentication_results(Some(auth_raw));
    assert_eq!(auth.spf, plume_core::AuthCheckStatus::Pass);
    assert_eq!(auth.dkim, plume_core::AuthCheckStatus::Pass);
    assert_eq!(auth.dmarc, plume_core::AuthCheckStatus::Pass);
    assert_eq!(
        parsed.reply_to.as_deref(),
        Some("support@reply.example.com")
    );
}

#[test]
fn extract_remote_labels_from_flags_decodes_plume_keywords_and_ignores_others() {
    use async_imap::types::Flag;
    use std::borrow::Cow;

    let cn_kw = plume_core::encode_imap_keyword("重要项目").unwrap();
    let mixed_kw = plume_core::encode_imap_keyword("Q4 Launch").unwrap();
    let flags = vec![
        Flag::Seen,
        Flag::Flagged,
        Flag::Draft,
        Flag::Custom(Cow::Borrowed("$Forwarded")),
        Flag::Custom(Cow::Borrowed("NonJunk")),
        Flag::Custom(Cow::Borrowed("$plume_finance")),
        Flag::Custom(Cow::Owned(cn_kw)),
        Flag::Custom(Cow::Owned(mixed_kw)),
        Flag::Custom(Cow::Borrowed("$plume_finance")),
        Flag::Custom(Cow::Borrowed("$plume_u_zzzz")),
        Flag::Custom(Cow::Borrowed("$plume_bad atom)")),
    ];

    let labels = extract_remote_labels_from_flags(&flags);
    assert_eq!(
        labels,
        vec![
            "finance".to_owned(),
            "重要项目".to_owned(),
            "Q4 Launch".to_owned(),
        ]
    );
}

#[test]
fn build_imap_keyword_store_commands_enforces_atom_safety_dedup_and_empty_noop() {
    assert!(build_imap_keyword_store_commands(&[], &[]).is_empty());

    // Hostile / invalid label names are strictly skipped.
    let invalid = vec![
        "".to_owned(),
        "   ".to_owned(),
        "bad\r\nLOGOUT".to_owned(),
        "null\0byte".to_owned(),
    ];
    assert!(build_imap_keyword_store_commands(&invalid, &invalid).is_empty());

    let add = vec![
        "finance".to_owned(),
        "重要项目".to_owned(),
        "finance".to_owned(),
        "bad\nline".to_owned(),
    ];
    let remove = vec!["Q4 Launch".to_owned(), "Q4 Launch".to_owned()];

    let cmds = build_imap_keyword_store_commands(&add, &remove);
    assert_eq!(cmds.len(), 2);

    let cn_kw = plume_core::encode_imap_keyword("重要项目").unwrap();
    let q4_kw = plume_core::encode_imap_keyword("Q4 Launch").unwrap();
    assert_eq!(cmds[0], format!("+FLAGS.SILENT ($plume_finance {cn_kw})"));
    assert_eq!(cmds[1], format!("-FLAGS.SILENT ({q4_kw})"));

    // Verify every emitted token inside parentheses is a strict RFC 3501 atom.
    for cmd in &cmds {
        let start = cmd.find('(').unwrap() + 1;
        let end = cmd.rfind(')').unwrap();
        for token in cmd[start..end].split(' ') {
            assert!(
                plume_core::is_valid_imap_atom(token),
                "emitted token must be valid RFC 3501 atom: {token}"
            );
        }
    }
}

#[test]
fn parse_rfc822_filters_gmail_emoji_reaction_while_preserving_real_attachment_part_id() {
    let raw = concat!(
        "From: Alice <alice@gmail.com>\r\n",
        "To: Bob <bob@gmail.com>\r\n",
        "Subject: Re: Hi\r\n",
        "Message-ID: <msg-react-1@mail.gmail.com>\r\n",
        "MIME-Version: 1.0\r\n",
        "Content-Type: multipart/mixed; boundary=\"b1\"\r\n",
        "\r\n",
        "--b1\r\n",
        "Content-Type: text/plain; charset=\"utf-8\"\r\n",
        "\r\n",
        "Reacted with thumbs up\r\n",
        "--b1\r\n",
        "Content-Type: text/vnd.google.email-reaction+json; charset=\"utf-8\"\r\n",
        "\r\n",
        "{\"version\":1,\"emoji\":\"\u{1F44D}\"}\r\n",
        "--b1\r\n",
        "Content-Type: application/pdf; name=\"invoice.pdf\"\r\n",
        "Content-Disposition: attachment; filename=\"invoice.pdf\"\r\n",
        "\r\n",
        "%PDF-1.4\r\n",
        "--b1--\r\n"
    );
    let parsed = parse_rfc822(1412, raw.as_bytes(), false, false, false, raw.len() as u64);
    assert_eq!(parsed.attachments.len(), 1);
    assert_eq!(parsed.attachments[0].filename, "invoice.pdf");
    // Preserves original mail-parser part index ("1", not "0") so fetch_attachment finds invoice.pdf!
    let (meta, bytes) =
        extract_attachment_from_raw(raw.as_bytes(), &parsed.attachments[0].part_id).unwrap();
    assert_eq!(meta.filename, "invoice.pdf");
    assert!(bytes.starts_with(b"%PDF-1.4"));
}

#[test]
fn sanitize_imap_message_id_strips_brackets_and_rejects_injection() {
    assert_eq!(
        sanitize_imap_message_id(" <abc.123@mail.gmail.com> (comment) ").as_deref(),
        Some("abc.123@mail.gmail.com")
    );
    assert!(sanitize_imap_message_id("<x@y\" OR ALL>").is_none());
    assert!(sanitize_imap_message_id("<x@y\r\nLOGOUT>").is_none());
    assert!(sanitize_imap_message_id("   ").is_none());
}

async fn open_mock_imap_session() -> (
    async_imap::Session<tokio::io::DuplexStream>,
    tokio::io::DuplexStream,
) {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (client_io, server_io) = tokio::io::duplex(4096);
    let server_task = tokio::spawn(async move {
        let (read_half, mut write_half) = tokio::io::split(server_io);
        let mut reader = BufReader::new(read_half);
        write_half
            .write_all(b"* OK [CAPABILITY IMAP4rev1] Mock IMAP Ready\r\n")
            .await
            .unwrap();
        let mut login_line = String::new();
        reader.read_line(&mut login_line).await.unwrap();
        let tag = login_line.split_whitespace().next().unwrap();
        write_half
            .write_all(format!("{tag} OK LOGIN completed\r\n").as_bytes())
            .await
            .unwrap();
        reader.into_inner().unsplit(write_half)
    });

    let mut client = async_imap::Client::new(client_io);
    client.read_response().await.unwrap();
    let session = client.login("user@example.com", "secret").await.unwrap();
    let server_io = server_task.await.unwrap();
    (session, server_io)
}

#[tokio::test]
async fn logout_with_timeout_completes_when_server_stalls() {
    let (session, _server_io) = open_mock_imap_session().await;
    let started = std::time::Instant::now();
    logout_with_timeout_duration(session, std::time::Duration::from_millis(20)).await;
    assert!(
        started.elapsed() < std::time::Duration::from_secs(1),
        "stalled LOGOUT must abort after timeout"
    );
}

#[tokio::test]
async fn tls_handshake_with_timeout_returns_network_error_on_stalled_server() {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let _server = tokio::spawn(async move {
        let (_sock, _) = listener.accept().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_secs(5)).await;
    });

    let tcp = TcpStream::connect(addr).await.unwrap();
    let connector = shared_tls_connector().unwrap();
    let server_name = ServerName::try_from("imap.example.com".to_owned()).unwrap();
    let err = tls_handshake_with_timeout(
        &connector,
        server_name,
        tcp,
        std::time::Duration::from_millis(20),
    )
    .await
    .expect_err("stalled TLS handshake must time out");
    assert!(
        matches!(err, CoreError::Network(ref msg) if msg.contains("timed out")),
        "expected CoreError::Network timeout, got {err:?}"
    );
}

#[tokio::test]
async fn send_netease_id_with_timeout_does_not_hang_on_stalled_server() {
    let (mut session, _server_io) = open_mock_imap_session().await;
    let started = std::time::Instant::now();
    let err = send_netease_id_with_timeout(&mut session, std::time::Duration::from_millis(20))
        .await
        .expect_err("stalled NetEase ID command must return timeout error");
    assert!(
        started.elapsed() < std::time::Duration::from_secs(1),
        "stalled NetEase ID command must abort after timeout"
    );
    assert!(
        matches!(err, CoreError::Network(ref msg) if msg.contains("timed out")),
        "expected CoreError::Network timeout, got {err:?}"
    );
}

#[tokio::test]
async fn send_netease_id_with_timeout_ignores_protocol_no_rejection() {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (mut session, server_io) = open_mock_imap_session().await;
    let server_task = tokio::spawn(async move {
        let (read_half, mut write_half) = tokio::io::split(server_io);
        let mut reader = BufReader::new(read_half);
        let mut id_line = String::new();
        reader.read_line(&mut id_line).await.unwrap();
        let tag = id_line.split_whitespace().next().unwrap();
        write_half
            .write_all(format!("{tag} NO ID command unsupported\r\n").as_bytes())
            .await
            .unwrap();
    });

    send_netease_id_with_timeout(&mut session, std::time::Duration::from_secs(2))
        .await
        .expect("protocol NO rejection on NetEase ID should remain non-fatal");
    server_task.await.unwrap();
}

#[tokio::test]
async fn idle_done_with_timeout_returns_network_error_on_stalled_server() {
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    let (session, server_io) = open_mock_imap_session().await;
    let server_task = tokio::spawn(async move {
        let (read_half, mut write_half) = tokio::io::split(server_io);
        let mut reader = BufReader::new(read_half);
        let mut idle_line = String::new();
        reader.read_line(&mut idle_line).await.unwrap();
        write_half.write_all(b"+ idling\r\n").await.unwrap();
        // Keep server open without responding to DONE so idle.done() stalls.
        tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        drop(write_half);
        drop(reader);
    });

    let mut idle = session.idle();
    idle.init().await.unwrap();
    let started = std::time::Instant::now();
    let err = idle_done_with_timeout(idle, std::time::Duration::from_millis(20))
        .await
        .expect_err("stalled IDLE DONE must return timeout error");
    assert!(
        started.elapsed() < std::time::Duration::from_secs(1),
        "stalled IDLE DONE must abort after timeout"
    );
    assert!(
        matches!(err, CoreError::Network(ref msg) if msg.contains("timed out")),
        "expected CoreError::Network timeout, got {err:?}"
    );
    server_task.abort();
}

#[test]
fn parse_raw_message_marks_inline_cid_images_and_keeps_real_attachments() {
    let raw = concat!(
        "From: Proton <no-reply@mail.proton.me>\r\n",
        "To: user@example.com\r\n",
        "Subject: You have 1 new message(s)\r\n",
        "MIME-Version: 1.0\r\n",
        "Content-Type: multipart/mixed; boundary=\"mix\"\r\n\r\n",
        "--mix\r\n",
        "Content-Type: multipart/related; boundary=\"rel\"\r\n\r\n",
        "--rel\r\n",
        "Content-Type: text/html; charset=utf-8\r\n\r\n",
        "<html><body><img src=\"cid:90377afb6cfaf3afb659@mail.proton.me\"><img src=\"cid:logo@proton.me\"></body></html>\r\n",
        "--rel\r\n",
        "Content-Type: image/png; name=\"facebook.png\"\r\n",
        "Content-Disposition: inline; filename=\"facebook.png\"\r\n",
        "Content-ID: <90377afb6cfaf3afb659@mail.proton.me>\r\n",
        "Content-Transfer-Encoding: base64\r\n\r\n",
        "iVBORw0KGgo=\r\n",
        "--rel\r\n",
        "Content-Type: image/png; name=\"logo-proton.png\"\r\n",
        "Content-Disposition: attachment; filename=\"logo-proton.png\"\r\n",
        "Content-ID: <logo@proton.me>\r\n",
        "Content-Transfer-Encoding: base64\r\n\r\n",
        "iVBORw0KGgo=\r\n",
        "--rel--\r\n",
        "--mix\r\n",
        "Content-Type: application/pdf; name=\"Invoice.pdf\"\r\n",
        "Content-Disposition: attachment; filename=\"Invoice.pdf\"\r\n",
        "Content-Transfer-Encoding: base64\r\n\r\n",
        "JVBERi0xLjQ=\r\n",
        "--mix--\r\n"
    );

    let fetched = parse_rfc822(42, raw.as_bytes(), false, false, false, raw.len() as u64);
    assert_eq!(fetched.attachments.len(), 3);
    let fb = fetched
        .attachments
        .iter()
        .find(|a| a.filename == "facebook.png")
        .unwrap();
    let logo = fetched
        .attachments
        .iter()
        .find(|a| a.filename == "logo-proton.png")
        .unwrap();
    let pdf = fetched
        .attachments
        .iter()
        .find(|a| a.filename == "Invoice.pdf")
        .unwrap();
    assert!(fb.is_inline, "inline CID image must be marked is_inline");
    assert!(
        logo.is_inline,
        "CID image referenced in HTML must be marked is_inline even with attachment disposition"
    );
    assert!(!pdf.is_inline, "real PDF attachment must remain non-inline");
}
