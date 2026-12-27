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
    pub scopes: Vec<String>,
}

impl OAuthProviderConfig {
    pub fn google() -> Self {
        Self {
            name: "google".to_owned(),
            auth_url: "https://accounts.google.com/o/oauth2/v2/auth".to_owned(),
            token_url: "https://oauth2.googleapis.com/token".to_owned(),
            scopes: vec!["https://mail.google.com/".to_owned(), "email".to_owned()],
        }
    }

    pub fn microsoft() -> Self {
        Self {
            name: "microsoft".to_owned(),
            auth_url: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize".to_owned(),
            token_url: "https://login.microsoftonline.com/common/oauth2/v2.0/token".to_owned(),
            scopes: vec![
                "offline_access".to_owned(),
                "https://graph.microsoft.com/Mail.ReadWrite".to_owned(),
                "https://graph.microsoft.com/Mail.Send".to_owned(),
                "https://outlook.office.com/IMAP.AccessAsUser.All".to_owned(),
                "https://outlook.office.com/SMTP.Send".to_owned(),
            ],
        }
    }

    pub fn by_name(name: &str) -> Result<Self> {
        match name.to_ascii_lowercase().as_str() {
            "google" | "gmail" => Ok(Self::google()),
            "microsoft" | "microsoft-graph" | "outlook" => Ok(Self::microsoft()),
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
    let mut url = Url::parse(&provider.auth_url)
        .map_err(|e| CoreError::Config(format!("invalid auth_url: {e}")))?;
    url.query_pairs_mut()
        .append_pair("client_id", client_id)
        .append_pair("redirect_uri", redirect_uri)
        .append_pair("response_type", "code")
        .append_pair("scope", &provider.scopes.join(" "))
        .append_pair("code_challenge", &pkce.challenge)
        .append_pair("code_challenge_method", "S256")
        .append_pair("state", &pkce.state)
        .append_pair("access_type", "offline")
        .append_pair("prompt", "consent");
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
    let mut form = vec![
        ("grant_type", "refresh_token"),
        ("client_id", client_id),
        ("refresh_token", refresh_token.as_str()),
    ];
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

/// Captures a single OAuth2 redirect callback on a loopback listener (e.g. `127.0.0.1:8765`).
pub async fn capture_loopback_code(listen_addr: &str, expected_state: &str) -> Result<String> {
    let listener = TcpListener::bind(listen_addr).await?;
    let (mut sock, _) = listener.accept().await?;
    let mut buf = vec![0u8; 4096];
    let n = sock.read(&mut buf).await?;
    let req = String::from_utf8_lossy(&buf[..n]);
    let path = req
        .lines()
        .next()
        .and_then(|line| line.split_whitespace().nth(1))
        .unwrap_or("/");
    let url = Url::parse(&format!("http://localhost{path}"))
        .map_err(|e| CoreError::Auth(format!("invalid callback url: {e}")))?;

    let mut code = None;
    let mut state = None;
    for (k, v) in url.query_pairs() {
        if k == "code" {
            code = Some(v.into_owned());
        } else if k == "state" {
            state = Some(v.into_owned());
        }
    }
    let response_body = "<html><body style='font-family:-apple-system,sans-serif;padding:40px'><h2>Plume authorization complete</h2><p>You may close this tab and return to Plume.</p></body></html>";
    let http_resp = format!(
        "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
        response_body.len(),
        response_body
    );
    let _ = sock.write_all(http_resp.as_bytes()).await;

    if state.as_deref() != Some(expected_state) {
        return Err(CoreError::Auth("oauth state mismatch".to_owned()));
    }
    code.ok_or_else(|| CoreError::Auth("oauth callback missing code parameter".to_owned()))
}

pub fn build_http_client(proxy: Option<&str>) -> Result<reqwest::Client> {
    let mut builder = reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(30))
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
    }
}
