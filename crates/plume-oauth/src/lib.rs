use base64::{Engine as _, engine::general_purpose::URL_SAFE_NO_PAD};
use plume_core::{CoreError, Result, secret::write_private_file};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::path::Path;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use url::Url;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OAuthProviderConfig {
    pub name: String,
    pub auth_url: String,
    pub token_url: String,
    #[serde(default)]
    pub device_auth_url: Option<String>,
    pub scopes: Vec<String>,
}

impl OAuthProviderConfig {
    pub fn google() -> Self {
        Self {
            name: "google".to_owned(),
            auth_url: "https://accounts.google.com/o/oauth2/v2/auth".to_owned(),
            token_url: "https://oauth2.googleapis.com/token".to_owned(),
            device_auth_url: None,
            scopes: vec!["https://mail.google.com/".to_owned(), "email".to_owned()],
        }
    }

    pub fn microsoft() -> Self {
        Self {
            name: "microsoft".to_owned(),
            auth_url: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize".to_owned(),
            token_url: "https://login.microsoftonline.com/common/oauth2/v2.0/token".to_owned(),
            device_auth_url: Some(
                "https://login.microsoftonline.com/common/oauth2/v2.0/devicecode".to_owned(),
            ),
            // Single-resource Microsoft Graph scopes (mixing outlook.office.com causes AADSTS28000).
            scopes: vec![
                "offline_access".to_owned(),
                "User.Read".to_owned(),
                "Mail.ReadWrite".to_owned(),
                "Mail.Send".to_owned(),
            ],
        }
    }

    pub fn microsoft_imap() -> Self {
        Self {
            name: "microsoft-imap".to_owned(),
            auth_url: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize".to_owned(),
            token_url: "https://login.microsoftonline.com/common/oauth2/v2.0/token".to_owned(),
            device_auth_url: Some(
                "https://login.microsoftonline.com/common/oauth2/v2.0/devicecode".to_owned(),
            ),
            // Single-resource Exchange/Outlook IMAP+SMTP scopes (never mix Graph scopes here).
            scopes: vec![
                "https://outlook.office.com/IMAP.AccessAsUser.All".to_owned(),
                "https://outlook.office.com/SMTP.Send".to_owned(),
                "offline_access".to_owned(),
            ],
        }
    }

    pub fn by_name(name: &str) -> Result<Self> {
        match name.to_ascii_lowercase().as_str() {
            "google" | "gmail" => Ok(Self::google()),
            "microsoft" | "microsoft-graph" | "outlook" => Ok(Self::microsoft()),
            "microsoft-imap" | "outlook-imap" | "outlook-xoauth2" => Ok(Self::microsoft_imap()),
            other => Err(CoreError::Config(format!(
                "unknown oauth provider '{other}'"
            ))),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TokenSet {
    pub access_token: String,
    #[serde(default)]
    pub refresh_token: Option<String>,
    pub expires_at_ts: i64,
    #[serde(default)]
    pub token_type: String,
}

impl TokenSet {
    pub fn is_expiring(&self, now_ts: i64) -> bool {
        self.expires_at_ts <= now_ts + 120
    }

    pub fn load(path: &Path) -> Result<Self> {
        let raw = std::fs::read_to_string(path)?;
        Ok(serde_json::from_str(&raw)?)
    }

    pub fn save(&self, path: &Path) -> Result<()> {
        let json = serde_json::to_string_pretty(self)?;
        write_private_file(path, json.as_bytes())
    }
}

#[derive(Debug, Clone)]
pub struct PkceChallenge {
    pub verifier: String,
    pub challenge: String,
    pub state: String,
}

pub fn generate_pkce() -> PkceChallenge {
    let mut verifier_bytes = [0u8; 32];
    let mut state_bytes = [0u8; 16];
    rand::thread_rng().fill_bytes(&mut verifier_bytes);
    rand::thread_rng().fill_bytes(&mut state_bytes);
    let verifier = URL_SAFE_NO_PAD.encode(verifier_bytes);
    let digest = Sha256::digest(verifier.as_bytes());
    let challenge = URL_SAFE_NO_PAD.encode(digest);
    let state = URL_SAFE_NO_PAD.encode(state_bytes);
    PkceChallenge {
        verifier,
        challenge,
        state,
    }
}

pub fn build_authorize_url(
    provider: &OAuthProviderConfig,
    client_id: &str,
    redirect_uri: &str,
    pkce: &PkceChallenge,
) -> Result<String> {
    build_authorize_url_with_hint(provider, client_id, redirect_uri, pkce, None)
}

pub fn build_authorize_url_with_hint(
    provider: &OAuthProviderConfig,
    client_id: &str,
    redirect_uri: &str,
    pkce: &PkceChallenge,
    login_hint: Option<&str>,
) -> Result<String> {
    let mut url = Url::parse(&provider.auth_url)
        .map_err(|e| CoreError::Config(format!("invalid auth_url: {e}")))?;
    {
        let mut pairs = url.query_pairs_mut();
        pairs
            .append_pair("client_id", client_id)
            .append_pair("redirect_uri", redirect_uri)
            .append_pair("response_type", "code")
            .append_pair("scope", &provider.scopes.join(" "))
            .append_pair("code_challenge", &pkce.challenge)
            .append_pair("code_challenge_method", "S256")
            .append_pair("state", &pkce.state);
        if provider.name.starts_with("microsoft") {
            pairs.append_pair("prompt", "select_account");
        } else {
            pairs
                .append_pair("access_type", "offline")
                .append_pair("prompt", "consent");
        }
        if let Some(hint) = login_hint.map(str::trim).filter(|s| !s.is_empty()) {
            pairs.append_pair("login_hint", hint);
        }
    }
    Ok(url.into())
}

pub fn format_xoauth2_sasl(user: &str, access_token: &str) -> String {
    format!("user={user}\x01auth=Bearer {access_token}\x01\x01")
}

#[derive(Deserialize)]
struct OAuthTokenResponse {
    access_token: String,
    refresh_token: Option<String>,
    expires_in: Option<i64>,
    token_type: Option<String>,
}

pub async fn exchange_code(
    provider: &OAuthProviderConfig,
    client_id: &str,
    client_secret: Option<&str>,
    redirect_uri: &str,
    code: &str,
    pkce_verifier: &str,
    proxy: Option<&str>,
) -> Result<TokenSet> {
    let client = build_http_client(proxy)?;
    let mut form = vec![
        ("grant_type", "authorization_code"),
        ("client_id", client_id),
        ("redirect_uri", redirect_uri),
        ("code", code),
        ("code_verifier", pkce_verifier),
    ];
    if let Some(secret) = client_secret {
        form.push(("client_secret", secret));
    }

    let resp = client
        .post(&provider.token_url)
        .form(&form)
        .send()
        .await
        .map_err(|e| CoreError::Network(format!("oauth token exchange failed: {e}")))?;
    if !resp.status().is_success() {
        let text = resp.text().await.unwrap_or_default();
        return Err(CoreError::Auth(format!("oauth exchange rejected: {text}")));
    }
    let parsed: OAuthTokenResponse = resp
        .json()
        .await
        .map_err(|e| CoreError::Protocol(format!("invalid oauth token json: {e}")))?;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    Ok(TokenSet {
        access_token: parsed.access_token,
        refresh_token: parsed.refresh_token,
        expires_at_ts: now + parsed.expires_in.unwrap_or(3600),
        token_type: parsed.token_type.unwrap_or_else(|| "Bearer".to_owned()),
    })
}

pub async fn refresh_if_needed(
    provider: &OAuthProviderConfig,
    client_id: &str,
    client_secret: Option<&str>,
    token_file: &Path,
    proxy: Option<&str>,
) -> Result<TokenSet> {
    let mut token = TokenSet::load(token_file)?;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    if !token.is_expiring(now) {
        return Ok(token);
    }
    let refresh_token = token
        .refresh_token
        .clone()
        .ok_or_else(|| CoreError::Auth("oauth token expired and no refresh_token".to_owned()))?;
    let client = build_http_client(proxy)?;
    let scope_str = provider.scopes.join(" ");
    let mut form = vec![
        ("grant_type", "refresh_token"),
        ("client_id", client_id),
        ("refresh_token", refresh_token.as_str()),
    ];
    if provider.name.starts_with("microsoft") && !scope_str.is_empty() {
        form.push(("scope", scope_str.as_str()));
    }
    if let Some(secret) = client_secret {
        form.push(("client_secret", secret));
    }
    let resp = client
        .post(&provider.token_url)
        .form(&form)
        .send()
        .await
        .map_err(|e| CoreError::Network(format!("oauth refresh failed: {e}")))?;
    if !resp.status().is_success() {
        let text = resp.text().await.unwrap_or_default();
        return Err(CoreError::Auth(format!("oauth refresh rejected: {text}")));
    }
    let parsed: OAuthTokenResponse = resp
        .json()
        .await
        .map_err(|e| CoreError::Protocol(format!("invalid refresh token json: {e}")))?;
    token.access_token = parsed.access_token;
    if let Some(rt) = parsed.refresh_token {
        token.refresh_token = Some(rt);
    }
    token.expires_at_ts = now + parsed.expires_in.unwrap_or(3600);
    token.save(token_file)?;
    Ok(token)
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DeviceCodeChallenge {
    pub device_code: String,
    pub user_code: String,
    pub verification_uri: String,
    pub expires_in: u64,
    pub interval: u64,
    #[serde(default)]
    pub message: Option<String>,
}

#[derive(Deserialize)]
struct RawDeviceCodeResponse {
    device_code: String,
    user_code: String,
    #[serde(default)]
    verification_uri: Option<String>,
    #[serde(default)]
    verification_url: Option<String>,
    #[serde(default)]
    expires_in: Option<u64>,
    #[serde(default)]
    interval: Option<u64>,
    #[serde(default)]
    message: Option<String>,
}

#[derive(Deserialize)]
struct OAuthErrorResponse {
    #[serde(default)]
    error: Option<String>,
    #[serde(default)]
    error_description: Option<String>,
}

pub async fn start_device_code(
    provider: &OAuthProviderConfig,
    client_id: &str,
    proxy: Option<&str>,
) -> Result<DeviceCodeChallenge> {
    let device_url = provider.device_auth_url.as_deref().ok_or_else(|| {
        CoreError::Config(format!(
            "oauth provider '{}' does not support device code flow",
            provider.name
        ))
    })?;
    let client = build_http_client(proxy)?;
    let scope_str = provider.scopes.join(" ");
    let form = vec![("client_id", client_id), ("scope", scope_str.as_str())];
    let resp = client
        .post(device_url)
        .form(&form)
        .send()
        .await
        .map_err(|e| CoreError::Network(format!("oauth device code request failed: {e}")))?;
    if !resp.status().is_success() {
        let text = resp.text().await.unwrap_or_default();
        return Err(CoreError::Auth(format!(
            "oauth device code rejected: {text}"
        )));
    }
    let parsed: RawDeviceCodeResponse = resp
        .json()
        .await
        .map_err(|e| CoreError::Protocol(format!("invalid device code json: {e}")))?;
    let verification_uri = parsed
        .verification_uri
        .or(parsed.verification_url)
        .unwrap_or_else(|| "https://microsoft.com/devicelogin".to_owned());
    Ok(DeviceCodeChallenge {
        device_code: parsed.device_code,
        user_code: parsed.user_code,
        verification_uri,
        expires_in: parsed.expires_in.unwrap_or(900),
        interval: parsed.interval.unwrap_or(5).max(2),
        message: parsed.message,
    })
}

pub async fn poll_device_code_token(
    provider: &OAuthProviderConfig,
    client_id: &str,
    device_code: &str,
    interval_secs: u64,
    expires_in_secs: u64,
    proxy: Option<&str>,
) -> Result<TokenSet> {
    let client = build_http_client(proxy)?;
    let deadline = tokio::time::Instant::now()
        + std::time::Duration::from_secs(expires_in_secs.clamp(30, 900));
    let mut interval = interval_secs.clamp(2, 30);

    loop {
        let remaining = deadline.saturating_duration_since(tokio::time::Instant::now());
        if remaining.is_zero() {
            return Err(CoreError::Auth(
                "device code expired before authorization completed".to_owned(),
            ));
        }
        tokio::time::sleep(std::time::Duration::from_secs(interval).min(remaining)).await;

        let form = vec![
            ("grant_type", "urn:ietf:params:oauth:grant-type:device_code"),
            ("client_id", client_id),
            ("device_code", device_code),
        ];
        let resp = client
            .post(&provider.token_url)
            .form(&form)
            .send()
            .await
            .map_err(|e| CoreError::Network(format!("oauth device poll failed: {e}")))?;

        if resp.status().is_success() {
            let parsed: OAuthTokenResponse = resp
                .json()
                .await
                .map_err(|e| CoreError::Protocol(format!("invalid device token json: {e}")))?;
            let now = time::OffsetDateTime::now_utc().unix_timestamp();
            return Ok(TokenSet {
                access_token: parsed.access_token,
                refresh_token: parsed.refresh_token,
                expires_at_ts: now + parsed.expires_in.unwrap_or(3600),
                token_type: parsed.token_type.unwrap_or_else(|| "Bearer".to_owned()),
            });
        }

        let text = resp.text().await.unwrap_or_default();
        if let Ok(err_body) = serde_json::from_str::<OAuthErrorResponse>(&text) {
            match err_body.error.as_deref() {
                Some("authorization_pending") => continue,
                Some("slow_down") => {
                    interval = (interval + 5).min(30);
                    continue;
                }
                Some("expired_token") => {
                    return Err(CoreError::Auth(
                        "device code expired before authorization completed".to_owned(),
                    ));
                }
                Some("access_denied") | Some("authorization_declined") => {
                    return Err(CoreError::Auth(
                        "device authorization was denied or canceled".to_owned(),
                    ));
                }
                Some(code) => {
                    let desc = err_body.error_description.unwrap_or_default();
                    return Err(CoreError::Auth(if desc.is_empty() {
                        format!("device oauth rejected ({code})")
                    } else {
                        format!("device oauth rejected ({code}): {desc}")
                    }));
                }
                None => {}
            }
        }
        return Err(CoreError::Auth(format!("device oauth rejected: {text}")));
    }
}

/// Binds a loopback TCP listener on `127.0.0.1:<preferred_port>` (falling back to an ephemeral port).
pub async fn bind_loopback_listener(preferred_port: Option<u16>) -> Result<(TcpListener, u16)> {
    let preferred = preferred_port.unwrap_or(8765);
    let listener = if preferred != 0 {
        match TcpListener::bind(("127.0.0.1", preferred)).await {
            Ok(l) => l,
            Err(_) => TcpListener::bind(("127.0.0.1", 0)).await?,
        }
    } else {
        TcpListener::bind(("127.0.0.1", 0)).await?
    };
    let port = listener.local_addr()?.port();
    Ok((listener, port))
}

const OAUTH_HTTP_CONNECT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(15);
const OAUTH_HTTP_REQUEST_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(30);
const LOOPBACK_PER_CONN_READ_CAP: std::time::Duration = std::time::Duration::from_secs(5);

/// Accepts a single OAuth2 redirect callback on a pre-bound loopback listener with a timeout.
pub async fn accept_loopback_code(
    listener: TcpListener,
    expected_state: &str,
    timeout: std::time::Duration,
) -> Result<String> {
    let deadline = tokio::time::Instant::now() + timeout;
    loop {
        let remaining = deadline.saturating_duration_since(tokio::time::Instant::now());
        if remaining.is_zero() {
            return Err(CoreError::Auth(
                "oauth authorization timed out waiting for browser".to_owned(),
            ));
        }

        let (mut sock, _) = tokio::time::timeout(remaining, listener.accept())
            .await
            .map_err(|_| {
                CoreError::Auth("oauth authorization timed out waiting for browser".to_owned())
            })??;

        let read_remaining = deadline.saturating_duration_since(tokio::time::Instant::now());
        if read_remaining.is_zero() {
            return Err(CoreError::Auth(
                "oauth authorization timed out waiting for browser".to_owned(),
            ));
        }
        let read_timeout = read_remaining.min(LOOPBACK_PER_CONN_READ_CAP);

        let mut buf = vec![0u8; 4096];
        let n = match tokio::time::timeout(read_timeout, sock.read(&mut buf)).await {
            Ok(Ok(0)) => continue,
            Ok(Ok(n)) => n,
            Ok(Err(e))
                if matches!(
                    e.kind(),
                    std::io::ErrorKind::ConnectionReset | std::io::ErrorKind::ConnectionAborted
                ) =>
            {
                continue;
            }
            Ok(Err(e)) => return Err(e.into()),
            Err(_) => {
                if tokio::time::Instant::now() >= deadline {
                    return Err(CoreError::Auth(
                        "oauth authorization timed out waiting for browser".to_owned(),
                    ));
                }
                continue;
            }
        };

        let req = String::from_utf8_lossy(&buf[..n]);
        let path = req
            .lines()
            .next()
            .and_then(|line| line.split_whitespace().nth(1))
            .unwrap_or("/");
        let url = Url::parse(&format!("http://localhost{path}"))
            .map_err(|e| CoreError::Auth(format!("invalid callback url: {e}")))?;

        if url.path() == "/favicon.ico" {
            let not_found =
                "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            let _ = sock.write_all(not_found.as_bytes()).await;
            let _ = sock.shutdown().await;
            continue;
        }

        let mut code = None;
        let mut state = None;
        let mut err_code = None;
        let mut err_desc = None;
        for (k, v) in url.query_pairs() {
            match k.as_ref() {
                "code" => code = Some(v.into_owned()),
                "state" => state = Some(v.into_owned()),
                "error" => err_code = Some(v.into_owned()),
                "error_description" => err_desc = Some(v.into_owned()),
                _ => {}
            }
        }

        let ok_html =
            err_code.is_none() && code.is_some() && state.as_deref() == Some(expected_state);
        let response_body = if ok_html {
            "<!doctype html><html><head><meta charset='utf-8'><meta name='color-scheme' content='light dark'><style>body{font-family:-apple-system,BlinkMacSystemFont,sans-serif;padding:48px;text-align:center}h2{margin-bottom:8px}p{opacity:.7}</style></head><body><h2>Plume Mail authorization complete</h2><p>You may close this tab and return to Plume Mail.</p></body></html>"
        } else {
            "<!doctype html><html><head><meta charset='utf-8'><meta name='color-scheme' content='light dark'><style>body{font-family:-apple-system,BlinkMacSystemFont,sans-serif;padding:48px;text-align:center}h2{margin-bottom:8px}p{opacity:.7}</style></head><body><h2>Authorization did not complete</h2><p>You may close this tab and return to Plume Mail for details.</p></body></html>"
        };
        let http_resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            response_body.len(),
            response_body
        );
        let _ = sock.write_all(http_resp.as_bytes()).await;
        let _ = sock.shutdown().await;

        if let Some(ec) = err_code {
            let detail = err_desc.unwrap_or_default();
            return Err(CoreError::Auth(if detail.is_empty() {
                format!("oauth provider rejected authorization: {ec}")
            } else {
                format!("oauth provider error ({ec}): {detail}")
            }));
        }
        if state.as_deref() != Some(expected_state) {
            return Err(CoreError::Auth("oauth state mismatch".to_owned()));
        }
        return code
            .ok_or_else(|| CoreError::Auth("oauth callback missing code parameter".to_owned()));
    }
}

/// Captures a single OAuth2 redirect callback on a loopback listener (e.g. `127.0.0.1:8765`).
pub async fn capture_loopback_code(listen_addr: &str, expected_state: &str) -> Result<String> {
    let listener = TcpListener::bind(listen_addr).await?;
    accept_loopback_code(
        listener,
        expected_state,
        std::time::Duration::from_secs(180),
    )
    .await
}

pub fn build_http_client(proxy: Option<&str>) -> Result<reqwest::Client> {
    let mut builder = reqwest::Client::builder()
        .connect_timeout(OAUTH_HTTP_CONNECT_TIMEOUT)
        .timeout(OAUTH_HTTP_REQUEST_TIMEOUT)
        .user_agent("Plume/0.1");
    if let Some(p) = proxy.filter(|s| !s.trim().is_empty()) {
        let req_proxy = reqwest::Proxy::all(p)
            .map_err(|e| CoreError::Proxy(format!("invalid http proxy '{p}': {e}")))?;
        builder = builder.proxy(req_proxy);
    }
    builder
        .build()
        .map_err(|e| CoreError::Network(format!("build http client: {e}")))
}

#[cfg(test)]
mod tests {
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
            .write_all(b"GET /callback?code=auth-code-99&state=state-xyz HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n")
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
}
