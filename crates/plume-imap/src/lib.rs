pub mod mutf7;
mod parser;
mod sync;

#[cfg(test)]
mod tests;

pub use parser::{
    build_imap_keyword_store_commands, extract_remote_labels_from_flags, parse_rfc822,
};

use async_imap::types::NameAttribute;
use futures_util::TryStreamExt;
use plume_core::{
    AccountConfig, CoreError, FolderInfo, FolderPath, MessageUid, Result, SecretValue, SyncDelta,
    connect_tcp,
};
use rustls::ClientConfig;
use rustls_pki_types::ServerName;
use std::sync::Arc;
use tokio::net::TcpStream;
use tokio_rustls::{TlsConnector, client::TlsStream};

use parser::{
    batch_uids_by_size, clean_folder_display_name, format_uid_sequence_chunks, map_special_use,
    should_skip_incremental_fetch,
};

struct XOAuth2Authenticator {
    response: Option<String>,
}

impl async_imap::Authenticator for XOAuth2Authenticator {
    type Response = String;

    fn process(&mut self, _challenge: &[u8]) -> Self::Response {
        self.response.take().unwrap_or_default()
    }
}

pub(crate) const FETCH_BATCH_MAX_MESSAGES: usize = 10;
pub(crate) const FETCH_BATCH_MAX_BYTES: u64 = 4 * 1024 * 1024;
const IMAP_TLS_HANDSHAKE_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(15);
const IMAP_NETEASE_ID_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
const IMAP_IDLE_DONE_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
const IMAP_LOGOUT_TIMEOUT: std::time::Duration = std::time::Duration::from_secs(3);

async fn logout_with_timeout<T>(session: async_imap::Session<T>)
where
    T: tokio::io::AsyncRead + tokio::io::AsyncWrite + Unpin + Send + std::fmt::Debug,
{
    logout_with_timeout_duration(session, IMAP_LOGOUT_TIMEOUT).await;
}

async fn logout_with_timeout_duration<T>(
    mut session: async_imap::Session<T>,
    timeout: std::time::Duration,
) where
    T: tokio::io::AsyncRead + tokio::io::AsyncWrite + Unpin + Send + std::fmt::Debug,
{
    let _ = tokio::time::timeout(timeout, session.logout()).await;
}

async fn tls_handshake_with_timeout(
    connector: &TlsConnector,
    server_name: ServerName<'static>,
    tcp: TcpStream,
    timeout: std::time::Duration,
) -> Result<TlsStream<TcpStream>> {
    tokio::time::timeout(timeout, connector.connect(server_name, tcp))
        .await
        .map_err(|_| {
            CoreError::Network(format!(
                "imap tls handshake timed out after {}s",
                timeout.as_secs_f64()
            ))
        })?
        .map_err(|e| CoreError::Network(format!("imap tls handshake: {e}")))
}

async fn send_netease_id_with_timeout<T>(
    session: &mut async_imap::Session<T>,
    timeout: std::time::Duration,
) -> Result<()>
where
    T: tokio::io::AsyncRead + tokio::io::AsyncWrite + Unpin + Send + std::fmt::Debug,
{
    match tokio::time::timeout(
        timeout,
        session.run_command_and_check_ok(concat!(
            r#"ID ("name" "Plume Mail" "version" ""#,
            env!("CARGO_PKG_VERSION"),
            r#"" "vendor" "Plume")"#
        )),
    )
    .await
    {
        Ok(Ok(_)) => Ok(()),
        // Protocol-level NO/BAD rejection leaves the session synchronized; ignore it.
        Ok(Err(async_imap::error::Error::No(_) | async_imap::error::Error::Bad(_))) => Ok(()),
        Ok(Err(e)) => Err(CoreError::Network(format!("imap netease id failed: {e}"))),
        Err(_) => Err(CoreError::Network(format!(
            "imap netease id timed out after {}s",
            timeout.as_secs_f64()
        ))),
    }
}

async fn idle_done_with_timeout<T>(
    idle: async_imap::extensions::idle::Handle<T>,
    timeout: std::time::Duration,
) -> Result<async_imap::Session<T>>
where
    T: tokio::io::AsyncRead + tokio::io::AsyncWrite + Unpin + Send + std::fmt::Debug,
{
    tokio::time::timeout(timeout, idle.done())
        .await
        .map_err(|_| {
            CoreError::Network(format!(
                "imap idle done timed out after {}s",
                timeout.as_secs_f64()
            ))
        })?
        .map_err(|e| CoreError::Protocol(format!("imap idle done: {e}")))
}

fn shared_tls_connector() -> Result<TlsConnector> {
    static CONNECTOR: std::sync::OnceLock<TlsConnector> = std::sync::OnceLock::new();
    if let Some(c) = CONNECTOR.get() {
        return Ok(c.clone());
    }
    let mut root_store = rustls::RootCertStore::empty();
    root_store.extend(webpki_roots::TLS_SERVER_ROOTS.iter().cloned());
    #[allow(deprecated)]
    let tls_cfg =
        ClientConfig::builder_with_provider(Arc::new(rustls::crypto::ring::default_provider()))
            .with_safe_default_protocol_versions()
            .map_err(|e| CoreError::Network(format!("tls versions: {e}")))?
            .with_root_certificates(root_store)
            .with_no_client_auth();
    let connector = TlsConnector::from(Arc::new(tls_cfg));
    Ok(CONNECTOR.get_or_init(|| connector).clone())
}

pub struct ImapBackend {
    pub(crate) account: AccountConfig,
    pub(crate) secret: SecretValue,
    pub(crate) session: tokio::sync::Mutex<Option<async_imap::Session<TlsStream<TcpStream>>>>,
}

/// Outcome of an IMAP IDLE wait cycle.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IdleEvent {
    NewData,
    Timeout,
    Cancelled,
}

impl ImapBackend {
    pub fn new(account: AccountConfig, secret: SecretValue) -> Self {
        Self {
            account,
            secret,
            session: tokio::sync::Mutex::new(None),
        }
    }

    pub(crate) async fn take_or_connect_session(
        &self,
    ) -> Result<(async_imap::Session<TlsStream<TcpStream>>, bool)> {
        let cached = { self.session.lock().await.take() };
        if let Some(session) = cached {
            Ok((session, true))
        } else {
            Ok((self.connect_session().await?, false))
        }
    }

    pub(crate) async fn put_session(&self, session: async_imap::Session<TlsStream<TcpStream>>) {
        let mut guard = self.session.lock().await;
        if guard.is_none() {
            *guard = Some(session);
        } else {
            drop(guard);
            logout_with_timeout(session).await;
        }
    }

    pub(crate) async fn connect_session(
        &self,
    ) -> Result<async_imap::Session<TlsStream<TcpStream>>> {
        let imap = self
            .account
            .imap
            .as_ref()
            .ok_or_else(|| CoreError::Config("missing imap config".to_owned()))?;
        let tcp = connect_tcp(&imap.host, imap.port, self.account.proxy.as_deref()).await?;

        let connector = shared_tls_connector()?;
        let server_name = ServerName::try_from(imap.host.clone())
            .map_err(|e| CoreError::Config(format!("invalid imap host '{}': {e}", imap.host)))?;
        let tls_stream =
            tls_handshake_with_timeout(&connector, server_name, tcp, IMAP_TLS_HANDSHAKE_TIMEOUT)
                .await?;

        let mut client = async_imap::Client::new(tls_stream);
        // RFC 3501 / async-imap requirement: consume the initial `* OK` server greeting BEFORE sending LOGIN.
        // Strict servers like QQ Mail (XMIMAP4Server) drop pipelined LOGIN commands sent before greeting read.
        let greeting =
            tokio::time::timeout(std::time::Duration::from_secs(15), client.read_response())
                .await
                .map_err(|_| CoreError::Network("imap greeting timed out".to_owned()))?
                .map_err(|e| CoreError::Network(format!("imap greeting read: {e}")))?;
        if greeting.is_none() {
            return Err(CoreError::Network(
                "imap server closed connection before greeting".to_owned(),
            ));
        }

        let user = imap
            .username
            .as_deref()
            .unwrap_or(&self.account.email.address)
            .trim();
        let secret_trimmed = self.secret.expose().trim();

        let mut session = if imap.use_xoauth2 {
            let auth = XOAuth2Authenticator {
                response: Some(plume_oauth::format_xoauth2_sasl(user, secret_trimmed)),
            };
            tokio::time::timeout(
                std::time::Duration::from_secs(20),
                client.authenticate("XOAUTH2", auth),
            )
            .await
            .map_err(|_| CoreError::Network("imap xoauth2 timed out".to_owned()))?
            .map_err(|(e, _)| CoreError::Auth(format!("imap xoauth2 failed: {e}")))?
        } else {
            tokio::time::timeout(
                std::time::Duration::from_secs(20),
                client.login(user, secret_trimmed),
            )
            .await
            .map_err(|_| CoreError::Network("imap login timed out".to_owned()))?
            .map_err(|(e, _)| CoreError::Auth(format!("imap login failed: {e}")))?
        };

        // NetEase (163/126/yeah.net) requires RFC 2971 IMAP ID right after login or SELECT fails with "Unsafe Login".
        let host_lower = imap.host.to_ascii_lowercase();
        if host_lower.contains("163.com")
            || host_lower.contains("126.com")
            || host_lower.contains("yeah.net")
        {
            send_netease_id_with_timeout(&mut session, IMAP_NETEASE_ID_TIMEOUT).await?;
        }
        Ok(session)
    }

    /// Runs a single IMAP IDLE cycle on INBOX, returning when new mail arrives or the timeout elapses.
    pub async fn idle_once(&self, folder: &FolderPath, max_wait_secs: u64) -> Result<bool> {
        let (_tx, rx) = tokio::sync::watch::channel(false);
        Ok(matches!(
            self.idle_once_cancellable(folder, max_wait_secs, rx)
                .await?,
            IdleEvent::NewData
        ))
    }

    /// Runs a cancellable IMAP IDLE cycle on `folder`.
    /// Returns `IdleEvent::NewData` when the server pushes new mailbox activity,
    /// `IdleEvent::Timeout` when `max_wait_secs` elapses, or `IdleEvent::Cancelled`
    /// when `cancel_rx` becomes `true`.
    pub async fn idle_once_cancellable(
        &self,
        folder: &FolderPath,
        max_wait_secs: u64,
        mut cancel_rx: tokio::sync::watch::Receiver<bool>,
    ) -> Result<IdleEvent> {
        if *cancel_rx.borrow() {
            return Ok(IdleEvent::Cancelled);
        }
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        let mut idle = session.idle();
        idle.init()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap idle init: {e}")))?;
        let event = {
            let (wait_fut, interrupt) =
                idle.wait_with_timeout(std::time::Duration::from_secs(max_wait_secs));
            tokio::pin!(wait_fut);

            tokio::select! {
                res = &mut wait_fut => {
                    drop(interrupt);
                    let outcome = res.map_err(|e| CoreError::Protocol(format!("imap idle wait: {e}")))?;
                    match outcome {
                        async_imap::extensions::idle::IdleResponse::NewData(_) => IdleEvent::NewData,
                        async_imap::extensions::idle::IdleResponse::Timeout => IdleEvent::Timeout,
                        async_imap::extensions::idle::IdleResponse::ManualInterrupt => IdleEvent::Cancelled,
                    }
                }
                changed = cancel_rx.changed() => {
                    drop(interrupt);
                    if changed.is_ok() && *cancel_rx.borrow() {
                        let _ = tokio::time::timeout(std::time::Duration::from_secs(3), &mut wait_fut).await;
                        IdleEvent::Cancelled
                    } else {
                        let outcome = wait_fut
                            .await
                            .map_err(|e| CoreError::Protocol(format!("imap idle wait: {e}")))?;
                        match outcome {
                            async_imap::extensions::idle::IdleResponse::NewData(_) => IdleEvent::NewData,
                            async_imap::extensions::idle::IdleResponse::Timeout => IdleEvent::Timeout,
                            async_imap::extensions::idle::IdleResponse::ManualInterrupt => IdleEvent::Cancelled,
                        }
                    }
                }
            }
        };

        if event == IdleEvent::Cancelled {
            let _ = idle_done_with_timeout(idle, std::time::Duration::from_secs(3)).await;
            return Ok(IdleEvent::Cancelled);
        }

        let session = idle_done_with_timeout(idle, IMAP_IDLE_DONE_TIMEOUT).await?;
        logout_with_timeout(session).await;
        Ok(event)
    }
    pub(crate) async fn list_folders_on_session(
        &self,
        session: &mut async_imap::Session<TlsStream<TcpStream>>,
    ) -> Result<Vec<FolderInfo>> {
        let names_stream = session
            .list(None, Some("*"))
            .await
            .map_err(|e| CoreError::Protocol(format!("imap list: {e}")))?;
        let names: Vec<_> = names_stream
            .try_collect()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap list collect: {e}")))?;
        let mut out = Vec::new();
        for name in names {
            if name
                .attributes()
                .iter()
                .any(|attr| matches!(attr, NameAttribute::NoSelect))
            {
                continue;
            }
            let raw_path = name.name().to_owned();
            let decoded = mutf7::decode_mutf7(&raw_path);
            let special_use = map_special_use(name.attributes(), &decoded);
            let display_name = clean_folder_display_name(&decoded);
            out.push(FolderInfo {
                account_id: self.account.id.clone(),
                path: FolderPath::new(raw_path),
                display_name,
                special_use,
                unread_count: 0,
                total_count: 0,
            });
        }
        let out_summary: Vec<String> = out
            .iter()
            .map(|f| format!("{}({:?})", f.path.as_str(), f.special_use))
            .collect();
        tracing::debug!(
            account_id = %self.account.id,
            count = out.len(),
            folders = %out_summary.join(", "),
            "imap LIST completed"
        );
        Ok(out)
    }

    async fn sync_folder_on_session(
        &self,
        session: &mut async_imap::Session<TlsStream<TcpStream>>,
        folder: &FolderPath,
        since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta> {
        let mailbox = session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine '{}': {e}", folder)))?;

        tracing::debug!(
            account_id = %self.account.id,
            folder = %folder,
            exists = mailbox.exists,
            uid_validity = ?mailbox.uid_validity,
            uid_next = ?mailbox.uid_next,
            since_uid = ?since_uid,
            "imap EXAMINE completed"
        );

        if mailbox.exists == 0 {
            return Ok(SyncDelta {
                uid_validity: mailbox.uid_validity,
                highest_uid: since_uid,
                messages: Vec::new(),
            });
        }

        let since = since_uid.unwrap_or(0);
        if since > 0 && should_skip_incremental_fetch(mailbox.exists, mailbox.uid_next, since) {
            return Ok(SyncDelta {
                uid_validity: mailbox.uid_validity,
                highest_uid: Some(since),
                messages: Vec::new(),
            });
        }

        // Phase 1: Lightweight metadata scan (UID + RFC822.SIZE only) to avoid RFC 3501
        // `uid+1:*` re-downloading the latest message body when no newer messages exist,
        // and to partition large messages into safe size-bounded FETCH batches.
        let mut candidates: Vec<(u32, u64)> = if since > 0 {
            let range = format!("{}:*", since.saturating_add(1));
            let stream = session
                .uid_fetch(range, "(UID RFC822.SIZE)")
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_fetch meta: {e}")))?;
            let meta: Vec<_> = stream
                .try_collect()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_fetch meta collect: {e}")))?;
            meta.into_iter()
                .filter_map(|f| {
                    let uid = f.uid?;
                    if uid <= since {
                        return None;
                    }
                    Some((uid, u64::from(f.size.unwrap_or(0))))
                })
                .collect()
        } else {
            let effective_limit = limit.max(1) as u32;
            let start = mailbox
                .exists
                .saturating_sub(effective_limit.saturating_sub(1))
                .max(1);
            let range = format!("{start}:{}", mailbox.exists);
            let stream = session
                .fetch(range, "(UID RFC822.SIZE)")
                .await
                .map_err(|e| CoreError::Protocol(format!("imap fetch meta: {e}")))?;
            let meta: Vec<_> = stream
                .try_collect()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap fetch meta collect: {e}")))?;
            meta.into_iter()
                .filter_map(|f| Some((f.uid?, u64::from(f.size.unwrap_or(0)))))
                .collect()
        };

        candidates.sort_unstable_by_key(|(uid, _)| *uid);
        candidates.dedup_by_key(|(uid, _)| *uid);

        if candidates.is_empty() {
            return Ok(SyncDelta {
                uid_validity: mailbox.uid_validity,
                highest_uid: if since > 0 { Some(since) } else { since_uid },
                messages: Vec::new(),
            });
        }

        let max_seen_uid = candidates.last().map(|(uid, _)| *uid).unwrap_or(since);
        if limit > 0 && candidates.len() > limit {
            let keep_from = candidates.len() - limit;
            candidates = candidates.split_off(keep_from);
        }

        // Phase 2: Fetch full bodies in size-bounded batches so one huge attachment
        // never bloats a single FETCH stream or triggers server/proxy connection resets.
        let batches =
            batch_uids_by_size(&candidates, FETCH_BATCH_MAX_MESSAGES, FETCH_BATCH_MAX_BYTES);
        let mut messages = Vec::with_capacity(candidates.len());
        let mut highest_uid = since.max(max_seen_uid);

        for batch in batches {
            for seq in format_uid_sequence_chunks(&batch, 50) {
                let stream = session
                    .uid_fetch(&seq, "(UID FLAGS RFC822.SIZE BODY.PEEK[])")
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_fetch: {e}")))?;
                let fetches: Vec<_> = stream
                    .try_collect()
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_fetch collect: {e}")))?;
                for f in fetches {
                    let Some(uid) = f.uid else { continue };
                    if uid <= since {
                        continue;
                    }
                    highest_uid = highest_uid.max(uid);
                    let raw = f.body().unwrap_or_default();
                    let flags: Vec<_> = f.flags().collect();
                    let is_read = flags
                        .iter()
                        .any(|fl| matches!(fl, async_imap::types::Flag::Seen));
                    let is_starred = flags
                        .iter()
                        .any(|fl| matches!(fl, async_imap::types::Flag::Flagged));
                    let is_draft = flags
                        .iter()
                        .any(|fl| matches!(fl, async_imap::types::Flag::Draft));
                    let mut parsed = parse_rfc822(
                        uid,
                        raw,
                        is_read,
                        is_starred,
                        is_draft,
                        u64::from(f.size.unwrap_or(0)),
                    );
                    parsed.remote_labels = extract_remote_labels_from_flags(&flags);
                    messages.push(parsed);
                }
            }
        }

        Ok(SyncDelta {
            uid_validity: mailbox.uid_validity,
            highest_uid: Some(highest_uid),
            messages,
        })
    }

    pub(crate) async fn sync_message_labels_on_session(
        &self,
        session: &mut async_imap::Session<TlsStream<TcpStream>>,
        folder: &FolderPath,
        uid: MessageUid,
        commands: &[String],
    ) -> Result<()> {
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        let uid_str = uid.0.to_string();
        for cmd in commands {
            let stream = session
                .uid_store(&uid_str, cmd)
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_store keyword: {e}")))?;
            let _: Vec<_> = stream
                .try_collect()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_store keyword: {e}")))?;
        }
        Ok(())
    }
}
