use super::super::subscriptions::{
    RFC8058_CONNECT_TIMEOUT, RFC8058_DNS_TIMEOUT, RFC8058_ERROR_BODY_MAX_BYTES,
    build_rfc8058_client_builder, execute_rfc8058_post, resolve_unsubscribe_addrs_with_timeout,
};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

#[tokio::test]
async fn rfc8058_post_caps_oversized_error_body_and_preserves_utf8_boundary() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    let server = tokio::spawn(async move {
        // 1. 4094 ASCII bytes + 3-byte '中' (straddling byte 4096) + trailing marker
        let mut body1 = "a".repeat(4094);
        body1.push('中');
        body1.push_str("OVERFLOW_MARKER");
        let resp1 = format!(
            "HTTP/1.1 500 Internal Server Error\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body1.len(),
            body1
        );

        // 2. 16 KiB ASCII error body + trailing marker
        let mut body2 = "x".repeat(16 * 1024);
        body2.push_str("TAIL_MARKER");
        let resp2 = format!(
            "HTTP/1.1 502 Bad Gateway\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body2.len(),
            body2
        );

        for resp in [resp1, resp2] {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut req_buf = [0u8; 2048];
            let _ = sock.read(&mut req_buf).await;
            let _ = sock.write_all(resp.as_bytes()).await;
        }
    });

    let client = reqwest::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .timeout(std::time::Duration::from_secs(5))
        .build()
        .unwrap();
    let url = format!("http://{addr}/unsub");

    let err1 = execute_rfc8058_post(&url, &client).await.unwrap_err();
    assert!(err1.contains("500"), "expected 500 in error: {err1}");
    assert!(
        !err1.contains("OVERFLOW_MARKER"),
        "error must cap body before OVERFLOW_MARKER"
    );
    assert!(
        !err1.contains('\u{FFFD}'),
        "UTF-8 truncation must not emit replacement char"
    );
    let snippet1 = err1.split_once(": ").map(|(_, s)| s).unwrap_or("");
    assert_eq!(snippet1.len(), 4094);

    let err2 = execute_rfc8058_post(&url, &client).await.unwrap_err();
    assert!(err2.contains("502"), "expected 502 in error: {err2}");
    assert!(
        !err2.contains("TAIL_MARKER"),
        "error must cap body before TAIL_MARKER"
    );
    let snippet2 = err2.split_once(": ").map(|(_, s)| s).unwrap_or("");
    assert_eq!(snippet2.len(), RFC8058_ERROR_BODY_MAX_BYTES);

    server.await.unwrap();
}

#[tokio::test]
async fn rfc8058_post_times_out_on_stalled_server() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let _server = tokio::spawn(async move {
        let (_sock, _) = listener.accept().await.unwrap();
        tokio::time::sleep(std::time::Duration::from_secs(2)).await;
    });

    let client = reqwest::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .connect_timeout(std::time::Duration::from_millis(100))
        .timeout(std::time::Duration::from_millis(120))
        .build()
        .unwrap();
    let url = format!("http://{addr}/unsub");

    let err = execute_rfc8058_post(&url, &client).await.unwrap_err();
    assert!(
        err.contains("one-click unsubscribe POST failed"),
        "expected POST timeout failure, got: {err}"
    );
}

#[tokio::test]
async fn rfc8058_dns_resolution_timeout_and_client_builder() {
    assert_eq!(RFC8058_DNS_TIMEOUT, std::time::Duration::from_secs(5));
    assert_eq!(RFC8058_CONNECT_TIMEOUT, std::time::Duration::from_secs(5));
    assert_eq!(RFC8058_ERROR_BODY_MAX_BYTES, 4096);

    let err = resolve_unsubscribe_addrs_with_timeout(
        "slow.example",
        std::time::Duration::from_millis(80),
        std::future::pending::<std::io::Result<std::vec::IntoIter<std::net::SocketAddr>>>(),
    )
    .await
    .unwrap_err();
    assert!(
        err.contains("DNS resolution timed out") && err.contains("slow.example"),
        "unexpected DNS timeout error: {err}"
    );

    let private_ip: std::net::SocketAddr = "127.0.0.1:443".parse().unwrap();
    let ssrf_err = resolve_unsubscribe_addrs_with_timeout(
        "rebind.example",
        std::time::Duration::from_secs(1),
        std::future::ready(Ok(vec![private_ip].into_iter())),
    )
    .await
    .unwrap_err();
    assert!(
        ssrf_err.contains("disallowed IP"),
        "unexpected SSRF error: {ssrf_err}"
    );

    let public_ip: std::net::SocketAddr = "93.184.216.34:443".parse().unwrap();
    let ok_addrs = resolve_unsubscribe_addrs_with_timeout(
        "example.com",
        std::time::Duration::from_secs(1),
        std::future::ready(Ok(vec![public_ip].into_iter())),
    )
    .await
    .unwrap();
    assert_eq!(ok_addrs, vec![public_ip]);
    assert!(build_rfc8058_client_builder().build().is_ok());
}
