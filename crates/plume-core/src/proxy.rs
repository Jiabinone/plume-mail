use crate::error::{CoreError, Result};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use url::Url;

pub const DEFAULT_TCP_CONNECT_TIMEOUT: Duration = Duration::from_secs(15);

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ProxyKind {
    HttpConnect,
    Socks5LocalDns,
    Socks5RemoteDns,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProxyConfig {
    pub kind: ProxyKind,
    pub host: String,
    pub port: u16,
    pub username: Option<String>,
    pub password: Option<String>,
}

impl ProxyConfig {
    pub fn parse(raw: &str) -> Result<Self> {
        let url = Url::parse(raw.trim())
            .map_err(|e| CoreError::Proxy(format!("invalid proxy url '{raw}': {e}")))?;
        let kind = match url.scheme() {
            "http" => ProxyKind::HttpConnect,
            "socks5" => ProxyKind::Socks5LocalDns,
            "socks5h" => ProxyKind::Socks5RemoteDns,
            other => {
                return Err(CoreError::Proxy(format!(
                    "unsupported proxy scheme '{other}'"
                )));
            }
        };
        let host = url
            .host_str()
            .ok_or_else(|| CoreError::Proxy("proxy URL missing host".to_owned()))?
            .to_owned();
        let port = url.port().unwrap_or(match kind {
            ProxyKind::HttpConnect => 8080,
            ProxyKind::Socks5LocalDns | ProxyKind::Socks5RemoteDns => 1080,
        });
        let username = if url.username().is_empty() {
            None
        } else {
            Some(url.username().to_owned())
        };
        let password = url.password().map(ToOwned::to_owned);
        Ok(Self {
            kind,
            host,
            port,
            username,
            password,
        })
    }
}

/// Connects a TCP stream directly or through an HTTP CONNECT / SOCKS5 / SOCKS5H proxy
/// using the default 15-second connect and handshake timeout.
pub async fn connect_tcp(
    target_host: &str,
    target_port: u16,
    proxy: Option<&str>,
) -> Result<TcpStream> {
    connect_tcp_with_timeout(target_host, target_port, proxy, DEFAULT_TCP_CONNECT_TIMEOUT).await
}

/// Connects a TCP stream directly or through an HTTP CONNECT / SOCKS5 / SOCKS5H proxy,
/// failing with `CoreError::Network` or `CoreError::Proxy` if `timeout` elapses.
pub async fn connect_tcp_with_timeout(
    target_host: &str,
    target_port: u16,
    proxy: Option<&str>,
    timeout: Duration,
) -> Result<TcpStream> {
    let Some(proxy_str) = proxy.filter(|p| !p.trim().is_empty()) else {
        return tokio::time::timeout(timeout, TcpStream::connect((target_host, target_port)))
            .await
            .map_err(|_| {
                CoreError::Network(format!(
                    "tcp connect {target_host}:{target_port} timed out after {}s",
                    timeout.as_secs_f64()
                ))
            })?
            .map_err(|e| {
                CoreError::Network(format!("tcp connect {target_host}:{target_port}: {e}"))
            });
    };

    let cfg = ProxyConfig::parse(proxy_str)?;
    let proxy_host = cfg.host.clone();
    let proxy_port = cfg.port;
    tokio::time::timeout(timeout, async move {
        let mut stream = TcpStream::connect((cfg.host.as_str(), cfg.port))
            .await
            .map_err(|e| {
                CoreError::Proxy(format!("connect proxy {}:{}: {e}", cfg.host, cfg.port))
            })?;

        match cfg.kind {
            ProxyKind::HttpConnect => {
                handshake_http_connect(&mut stream, target_host, target_port, &cfg).await?;
            }
            ProxyKind::Socks5LocalDns => {
                handshake_socks5(&mut stream, target_host, target_port, &cfg, false).await?;
            }
            ProxyKind::Socks5RemoteDns => {
                handshake_socks5(&mut stream, target_host, target_port, &cfg, true).await?;
            }
        }
        Ok(stream)
    })
    .await
    .map_err(|_| {
        CoreError::Proxy(format!(
            "proxy {proxy_host}:{proxy_port} connect/handshake timed out after {}s",
            timeout.as_secs_f64()
        ))
    })?
}

async fn handshake_http_connect(
    stream: &mut TcpStream,
    target_host: &str,
    target_port: u16,
    cfg: &ProxyConfig,
) -> Result<()> {
    let mut req = format!(
        "CONNECT {target_host}:{target_port} HTTP/1.1\r\nHost: {target_host}:{target_port}\r\nProxy-Connection: Keep-Alive\r\n"
    );
    if let Some(user) = &cfg.username {
        let pass = cfg.password.as_deref().unwrap_or("");
        let token = B64.encode(format!("{user}:{pass}"));
        req.push_str(&format!("Proxy-Authorization: Basic {token}\r\n"));
    }
    req.push_str("\r\n");

    stream
        .write_all(req.as_bytes())
        .await
        .map_err(|e| CoreError::Proxy(format!("write HTTP CONNECT: {e}")))?;

    let mut buf = Vec::with_capacity(256);
    let mut byte = [0u8; 1];
    while buf.len() < 8192 {
        let n = stream
            .read(&mut byte)
            .await
            .map_err(|e| CoreError::Proxy(format!("read HTTP CONNECT response: {e}")))?;
        if n == 0 {
            return Err(CoreError::Proxy(
                "proxy closed during HTTP CONNECT".to_owned(),
            ));
        }
        buf.push(byte[0]);
        if buf.ends_with(b"\r\n\r\n") {
            break;
        }
    }
    let header = String::from_utf8_lossy(&buf);
    let first_line = header.lines().next().unwrap_or("");
    if !first_line.contains(" 200") {
        return Err(CoreError::Proxy(format!(
            "HTTP CONNECT rejected: {first_line}"
        )));
    }
    Ok(())
}

async fn handshake_socks5(
    stream: &mut TcpStream,
    target_host: &str,
    target_port: u16,
    cfg: &ProxyConfig,
    remote_dns: bool,
) -> Result<()> {
    let has_auth = cfg.username.is_some();
    if has_auth {
        stream.write_all(&[0x05, 0x02, 0x00, 0x02]).await?;
    } else {
        stream.write_all(&[0x05, 0x01, 0x00]).await?;
    }

    let mut greeting = [0u8; 2];
    stream.read_exact(&mut greeting).await?;
    if greeting[0] != 0x05 {
        return Err(CoreError::Proxy("invalid SOCKS5 version".to_owned()));
    }
    match greeting[1] {
        0x00 => {}
        0x02 => {
            let user = cfg.username.as_deref().unwrap_or("").as_bytes();
            let pass = cfg.password.as_deref().unwrap_or("").as_bytes();
            let mut auth = Vec::with_capacity(3 + user.len() + pass.len());
            auth.push(0x01);
            auth.push(
                u8::try_from(user.len())
                    .map_err(|_| CoreError::Proxy("username too long".into()))?,
            );
            auth.extend_from_slice(user);
            auth.push(
                u8::try_from(pass.len())
                    .map_err(|_| CoreError::Proxy("password too long".into()))?,
            );
            auth.extend_from_slice(pass);
            stream.write_all(&auth).await?;
            let mut auth_resp = [0u8; 2];
            stream.read_exact(&mut auth_resp).await?;
            if auth_resp[1] != 0x00 {
                return Err(CoreError::Proxy("SOCKS5 authentication failed".to_owned()));
            }
        }
        other => {
            return Err(CoreError::Proxy(format!(
                "SOCKS5 unsupported auth method: {other:#x}"
            )));
        }
    }

    let mut req = vec![0x05, 0x01, 0x00];
    if !remote_dns {
        if let Ok(ip) = target_host.parse::<std::net::IpAddr>() {
            match ip {
                std::net::IpAddr::V4(v4) => {
                    req.push(0x01);
                    req.extend_from_slice(&v4.octets());
                }
                std::net::IpAddr::V6(v6) => {
                    req.push(0x04);
                    req.extend_from_slice(&v6.octets());
                }
            }
        } else {
            let addr = tokio::net::lookup_host((target_host, target_port))
                .await
                .map_err(|e| CoreError::Proxy(format!("local DNS lookup failed: {e}")))?
                .next()
                .ok_or_else(|| CoreError::Proxy("no DNS records found".to_owned()))?;
            match addr.ip() {
                std::net::IpAddr::V4(v4) => {
                    req.push(0x01);
                    req.extend_from_slice(&v4.octets());
                }
                std::net::IpAddr::V6(v6) => {
                    req.push(0x04);
                    req.extend_from_slice(&v6.octets());
                }
            }
        }
    } else {
        let host_bytes = target_host.as_bytes();
        let len = u8::try_from(host_bytes.len())
            .map_err(|_| CoreError::Proxy("target hostname too long".to_owned()))?;
        req.push(0x03);
        req.push(len);
        req.extend_from_slice(host_bytes);
    }
    req.extend_from_slice(&target_port.to_be_bytes());
    stream.write_all(&req).await?;

    let mut resp_head = [0u8; 4];
    stream.read_exact(&mut resp_head).await?;
    if resp_head[0] != 0x05 || resp_head[1] != 0x00 {
        return Err(CoreError::Proxy(format!(
            "SOCKS5 connect failed with code {:#x}",
            resp_head[1]
        )));
    }
    let addr_len = match resp_head[3] {
        0x01 => 4usize,
        0x04 => 16usize,
        0x03 => {
            let mut len = [0u8; 1];
            stream.read_exact(&mut len).await?;
            usize::from(len[0])
        }
        other => {
            return Err(CoreError::Proxy(format!(
                "SOCKS5 unknown address type {other:#x}"
            )));
        }
    };
    let mut skip = vec![0u8; addr_len + 2];
    stream.read_exact(&mut skip).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::net::TcpListener;

    #[test]
    fn parse_proxy_schemes() {
        let p = ProxyConfig::parse("socks5h://user:pass@127.0.0.1:7890").unwrap();
        assert_eq!(p.kind, ProxyKind::Socks5RemoteDns);
        assert_eq!(p.host, "127.0.0.1");
        assert_eq!(p.port, 7890);
        assert_eq!(p.username.as_deref(), Some("user"));
        assert_eq!(p.password.as_deref(), Some("pass"));
    }

    #[tokio::test]
    async fn http_connect_handshake_succeeds() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();

        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 512];
            let n = sock.read(&mut buf).await.unwrap();
            let req = String::from_utf8_lossy(&buf[..n]);
            assert!(req.starts_with("CONNECT imap.gmail.com:993 HTTP/1.1"));
            sock.write_all(b"HTTP/1.1 200 Connection Established\r\n\r\n")
                .await
                .unwrap();
            sock.write_all(b"OK").await.unwrap();
        });

        let proxy_url = format!("http://{addr}");
        let mut s = connect_tcp("imap.gmail.com", 993, Some(&proxy_url))
            .await
            .unwrap();
        let mut out = [0u8; 2];
        s.read_exact(&mut out).await.unwrap();
        assert_eq!(&out, b"OK");
        server.await.unwrap();
    }

    #[tokio::test]
    async fn socks5h_handshake_succeeds() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();

        let server = tokio::spawn(async move {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut g = [0u8; 3];
            sock.read_exact(&mut g).await.unwrap();
            assert_eq!(g, [0x05, 0x01, 0x00]);
            sock.write_all(&[0x05, 0x00]).await.unwrap();

            let mut head = [0u8; 5];
            sock.read_exact(&mut head).await.unwrap();
            assert_eq!(head[0], 0x05);
            assert_eq!(head[1], 0x01);
            assert_eq!(head[3], 0x03); // domain name (remote DNS)
            let dlen = usize::from(head[4]);
            let mut rest = vec![0u8; dlen + 2];
            sock.read_exact(&mut rest).await.unwrap();
            assert_eq!(&rest[..dlen], b"imap.gmail.com");
            sock.write_all(&[0x05, 0x00, 0x00, 0x01, 127, 0, 0, 1, 0, 0])
                .await
                .unwrap();
            sock.write_all(b"HI").await.unwrap();
        });

        let proxy_url = format!("socks5h://{addr}");
        let mut s = connect_tcp("imap.gmail.com", 993, Some(&proxy_url))
            .await
            .unwrap();
        let mut out = [0u8; 2];
        s.read_exact(&mut out).await.unwrap();
        assert_eq!(&out, b"HI");
        server.await.unwrap();
    }

    #[tokio::test]
    async fn http_connect_times_out_against_stalled_listener() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();

        let _server = tokio::spawn(async move {
            let (_sock, _) = listener.accept().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        });

        let proxy_url = format!("http://{addr}");
        let err = connect_tcp_with_timeout(
            "imap.gmail.com",
            993,
            Some(&proxy_url),
            std::time::Duration::from_millis(50),
        )
        .await
        .expect_err("stalled HTTP CONNECT proxy must time out");
        assert!(
            matches!(err, CoreError::Proxy(ref msg) if msg.contains("timed out")),
            "expected CoreError::Proxy timeout, got {err:?}"
        );
    }

    #[tokio::test]
    async fn socks5_times_out_against_stalled_listener() {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();

        let _server = tokio::spawn(async move {
            let (_sock, _) = listener.accept().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        });

        let proxy_url = format!("socks5h://{addr}");
        let err = connect_tcp_with_timeout(
            "imap.gmail.com",
            993,
            Some(&proxy_url),
            std::time::Duration::from_millis(50),
        )
        .await
        .expect_err("stalled SOCKS5 proxy must time out");
        assert!(
            matches!(err, CoreError::Proxy(ref msg) if msg.contains("timed out")),
            "expected CoreError::Proxy timeout, got {err:?}"
        );
    }
}
