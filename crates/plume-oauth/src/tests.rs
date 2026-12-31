use super::*;

#[test]
fn pkce_and_xoauth2_formatting() {
    let pkce = generate_pkce();
    assert!(pkce.verifier.len() >= 43);
    assert!(pkce.challenge.len() >= 43);
    let url = build_authorize_url(
        &OAuthProviderConfig::google(),
        "client-123",
        "http://127.0.0.1:8765/callback",
        &pkce,
    )
    .unwrap();
    assert!(url.contains("code_challenge_method=S256"));
    assert!(url.contains("client_id=client-123"));

    let sasl = format_xoauth2_sasl("alice@gmail.com", "ya29.tok");
    assert_eq!(sasl, "user=alice@gmail.com\x01auth=Bearer ya29.tok\x01\x01");

    let ms = OAuthProviderConfig::microsoft();
    assert!(!ms.scopes.iter().any(|s| s.contains("outlook.office.com")));
    assert!(ms.scopes.iter().any(|s| s == "Mail.ReadWrite"));
    let ms_url = build_authorize_url_with_hint(
        &ms,
        "ms-client-id",
        "http://127.0.0.1:8765/callback",
        &pkce,
        Some("user@outlook.com"),
    )
    .unwrap();
    assert!(ms_url.contains("prompt=select_account"));
    assert!(ms_url.contains("login_hint=user%40outlook.com"));
}

#[tokio::test]
async fn loopback_listener_captures_code() {
    let (listener, port) = bind_loopback_listener(Some(0)).await.unwrap();
    let expected_state = "state-xyz";
    let server = tokio::spawn(async move {
        accept_loopback_code(listener, expected_state, std::time::Duration::from_secs(5)).await
    });

    let mut client = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    client
        .write_all(
            b"GET /callback?code=auth-code-99&state=state-xyz HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n",
        )
        .await
        .unwrap();
    let mut resp = vec![0u8; 512];
    let _ = client.read(&mut resp).await;

    let code = server.await.unwrap().unwrap();
    assert_eq!(code, "auth-code-99");
}

#[tokio::test]
async fn loopback_listener_rejects_state_mismatch_with_failure_html() {
    let (listener, port) = bind_loopback_listener(Some(0)).await.unwrap();
    let server = tokio::spawn(async move {
        accept_loopback_code(
            listener,
            "expected-state-123",
            std::time::Duration::from_secs(5),
        )
        .await
    });

    let mut client = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    client
        .write_all(
            b"GET /callback?code=auth-code-99&state=wrong-state-999 HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n",
        )
        .await
        .unwrap();
    let mut resp = Vec::new();
    let _ = client.read_to_end(&mut resp).await.unwrap();
    let resp_str = String::from_utf8_lossy(&resp);
    assert!(
        resp_str.contains("Authorization did not complete"),
        "expected failure HTML on state mismatch, got: {resp_str}"
    );
    assert!(
        !resp_str.contains("Plume Mail authorization complete"),
        "must not return success HTML on state mismatch, got: {resp_str}"
    );

    let err = server.await.unwrap().unwrap_err();
    assert!(
        matches!(err, CoreError::Auth(ref msg) if msg.contains("state mismatch")),
        "expected Auth state mismatch error, got: {err:?}"
    );
}

#[tokio::test]
async fn loopback_listener_ignores_eof_preconnect_and_favicon_then_captures_code() {
    let (listener, port) = bind_loopback_listener(Some(0)).await.unwrap();
    let expected_state = "state-favicon";
    let server = tokio::spawn(async move {
        accept_loopback_code(listener, expected_state, std::time::Duration::from_secs(5)).await
    });

    // 1. Speculative 0-byte EOF preconnect probe
    let preconnect = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    drop(preconnect);

    // 2. Browser /favicon.ico request must receive 404 Not Found without aborting flow
    let mut fav_client = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    fav_client
        .write_all(b"GET /favicon.ico HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
        .await
        .unwrap();
    let mut fav_resp = vec![0u8; 512];
    let fav_n = fav_client.read(&mut fav_resp).await.unwrap();
    let fav_resp_str = String::from_utf8_lossy(&fav_resp[..fav_n]);
    assert!(
        fav_resp_str.starts_with("HTTP/1.1 404 Not Found"),
        "expected 404 response for /favicon.ico, got: {fav_resp_str}"
    );

    // 3. Real OAuth callback succeeds
    let mut cb_client = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();
    cb_client
        .write_all(b"GET /callback?code=real-code-42&state=state-favicon HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
        .await
        .unwrap();
    let mut cb_resp = vec![0u8; 512];
    let _ = cb_client.read(&mut cb_resp).await;

    let code = server.await.unwrap().unwrap();
    assert_eq!(code, "real-code-42");
}

#[tokio::test]
async fn loopback_listener_times_out_silent_client_read() {
    let (listener, port) = bind_loopback_listener(Some(0)).await.unwrap();
    let server = tokio::spawn(async move {
        accept_loopback_code(
            listener,
            "state-timeout",
            std::time::Duration::from_millis(25),
        )
        .await
    });

    // Connect and hold socket open without writing any bytes
    let _silent = tokio::net::TcpStream::connect(("127.0.0.1", port))
        .await
        .unwrap();

    let err = tokio::time::timeout(std::time::Duration::from_secs(2), server)
        .await
        .expect("accept_loopback_code must not hang on silent client")
        .unwrap()
        .unwrap_err();
    assert!(
        matches!(err, CoreError::Auth(ref msg) if msg.contains("timed out")),
        "expected Auth timeout error, got: {err:?}"
    );
}

#[test]
fn build_http_client_handles_valid_and_invalid_proxy_urls() {
    assert!(build_http_client(None).is_ok());
    assert!(build_http_client(Some("   ")).is_ok());
    assert!(build_http_client(Some("http://127.0.0.1:8080")).is_ok());
    let err = build_http_client(Some("://bad-proxy")).unwrap_err();
    assert!(
        matches!(err, CoreError::Proxy(_)),
        "expected Proxy error, got: {err:?}"
    );
}

#[test]
fn microsoft_imap_provider_uses_single_resource_exchange_scopes_and_device_url() {
    let p = OAuthProviderConfig::by_name("microsoft-imap").expect("microsoft-imap");
    assert_eq!(p.name, "microsoft-imap");
    assert!(
        p.device_auth_url
            .as_deref()
            .unwrap_or_default()
            .contains("/common/oauth2/v2.0/devicecode")
    );
    assert!(
        p.scopes
            .iter()
            .any(|s| s == "https://outlook.office.com/IMAP.AccessAsUser.All")
    );
    assert!(
        p.scopes
            .iter()
            .any(|s| s == "https://outlook.office.com/SMTP.Send")
    );
    assert!(p.scopes.iter().any(|s| s == "offline_access"));
    assert!(
        !p.scopes
            .iter()
            .any(|s| s.contains("User.Read") || s.contains("graph.microsoft.com"))
    );

    let raw: RawDeviceCodeResponse = serde_json::from_str(
        r#"{"device_code":"dev-1","user_code":"ABCD1234","verification_uri":"https://microsoft.com/devicelogin","expires_in":900,"interval":5}"#,
    )
    .expect("parse device code");
    assert_eq!(raw.user_code, "ABCD1234");
    assert_eq!(
        raw.verification_uri.as_deref(),
        Some("https://microsoft.com/devicelogin")
    );
}
