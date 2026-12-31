pub mod mutf7;

use async_imap::types::NameAttribute;
use async_trait::async_trait;
use futures_util::TryStreamExt;
use mail_parser::MessageParser;
use plume_core::{
    AccountConfig, AttachmentMeta, CoreError, DraftRequest, EmailAddress, FetchedMessage,
    FolderInfo, FolderPath, MailBackend, MessageFlagsUpdate, MessageUid, Result, SecretValue,
    SpecialUse, SyncDelta, connect_tcp,
};
use rustls::ClientConfig;
use rustls_pki_types::ServerName;
use std::sync::Arc;
use tokio::net::TcpStream;
use tokio_rustls::{TlsConnector, client::TlsStream};

struct XOAuth2Authenticator {
    response: Option<String>,
}

impl async_imap::Authenticator for XOAuth2Authenticator {
    type Response = String;

    fn process(&mut self, _challenge: &[u8]) -> Self::Response {
        self.response.take().unwrap_or_default()
    }
}

const FETCH_BATCH_MAX_MESSAGES: usize = 10;
const FETCH_BATCH_MAX_BYTES: u64 = 4 * 1024 * 1024;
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
    account: AccountConfig,
    secret: SecretValue,
    session: tokio::sync::Mutex<Option<async_imap::Session<TlsStream<TcpStream>>>>,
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

    async fn take_or_connect_session(
        &self,
    ) -> Result<(async_imap::Session<TlsStream<TcpStream>>, bool)> {
        let cached = { self.session.lock().await.take() };
        if let Some(session) = cached {
            Ok((session, true))
        } else {
            Ok((self.connect_session().await?, false))
        }
    }

    async fn put_session(&self, session: async_imap::Session<TlsStream<TcpStream>>) {
        let mut guard = self.session.lock().await;
        if guard.is_none() {
            *guard = Some(session);
        } else {
            drop(guard);
            logout_with_timeout(session).await;
        }
    }

    async fn connect_session(&self) -> Result<async_imap::Session<TlsStream<TcpStream>>> {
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
    async fn list_folders_on_session(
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

    async fn sync_message_labels_on_session(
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

#[async_trait]
impl MailBackend for ImapBackend {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>> {
        let (mut session, reused) = self.take_or_connect_session().await?;
        match self.list_folders_on_session(&mut session).await {
            Ok(out) => {
                self.put_session(session).await;
                Ok(out)
            }
            Err(_) if reused => {
                drop(session);
                let mut fresh = self.connect_session().await?;
                let out = self.list_folders_on_session(&mut fresh).await?;
                self.put_session(fresh).await;
                Ok(out)
            }
            Err(err) => Err(err),
        }
    }

    async fn sync_folder(
        &self,
        folder: &FolderPath,
        since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta> {
        let (mut session, reused) = self.take_or_connect_session().await?;
        match self
            .sync_folder_on_session(&mut session, folder, since_uid, limit)
            .await
        {
            Ok(delta) => {
                self.put_session(session).await;
                Ok(delta)
            }
            Err(_) if reused => {
                drop(session);
                let mut fresh = self.connect_session().await?;
                let delta = self
                    .sync_folder_on_session(&mut fresh, folder, since_uid, limit)
                    .await?;
                self.put_session(fresh).await;
                Ok(delta)
            }
            Err(err) => Err(err),
        }
    }

    async fn close(&self) {
        let session = { self.session.lock().await.take() };
        if let Some(s) = session {
            logout_with_timeout(s).await;
        }
    }

    async fn fetch_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<FetchedMessage> {
        let mut session = self.connect_session().await?;
        session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine: {e}")))?;
        let stream = session
            .uid_fetch(uid.0.to_string(), "(UID FLAGS RFC822.SIZE BODY.PEEK[])")
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_fetch: {e}")))?;
        let fetches: Vec<_> = stream
            .try_collect()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap collect: {e}")))?;
        logout_with_timeout(session).await;
        let f = fetches
            .into_iter()
            .next()
            .ok_or_else(|| CoreError::NotFound(format!("uid {uid}")))?;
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
            uid.0,
            f.body().unwrap_or_default(),
            is_read,
            is_starred,
            is_draft,
            u64::from(f.size.unwrap_or(0)),
        );
        parsed.remote_labels = extract_remote_labels_from_flags(&flags);
        Ok(parsed)
    }

    async fn fetch_attachment(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        let (mut session, _reused) = self.take_or_connect_session().await?;
        session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine: {e}")))?;
        let stream = session
            .uid_fetch(uid.0.to_string(), "(UID BODY.PEEK[])")
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_fetch: {e}")))?;
        let fetches: Vec<_> = stream
            .try_collect()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap collect: {e}")))?;
        self.put_session(session).await;
        let raw = fetches
            .first()
            .and_then(|f| f.body())
            .ok_or_else(|| CoreError::NotFound(format!("message uid {uid}")))?;
        extract_attachment_from_raw(raw, part_id)
    }

    async fn fetch_attachment_by_message_id(
        &self,
        preferred_folder: &FolderPath,
        fallback_folders: &[FolderPath],
        message_id_header: &str,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        let Some(clean_mid) = sanitize_imap_message_id(message_id_header) else {
            return Err(CoreError::NotFound("invalid Message-ID header".to_owned()));
        };

        let mut folders_to_scan: Vec<&FolderPath> = Vec::with_capacity(1 + fallback_folders.len());
        folders_to_scan.push(preferred_folder);
        for f in fallback_folders {
            if !folders_to_scan
                .iter()
                .any(|existing| existing.as_str() == f.as_str())
            {
                folders_to_scan.push(f);
            }
        }
        folders_to_scan.truncate(8);

        let (mut session, _reused) = self.take_or_connect_session().await?;
        let query_bracketed = format!("HEADER Message-ID \"<{clean_mid}>\"");
        let query_plain = format!("HEADER Message-ID \"{clean_mid}\"");

        for folder in folders_to_scan {
            if session.examine(folder.as_str()).await.is_err() {
                continue;
            }
            let mut uids = session
                .uid_search(&query_bracketed)
                .await
                .unwrap_or_default();
            if uids.is_empty() {
                uids = session.uid_search(&query_plain).await.unwrap_or_default();
            }
            if let Some(&found_uid) = uids.iter().max() {
                let stream = session
                    .uid_fetch(found_uid.to_string(), "(UID BODY.PEEK[])")
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_fetch fallback: {e}")))?;
                let fetches: Vec<_> = stream
                    .try_collect()
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap collect fallback: {e}")))?;
                if let Some(raw) = fetches.first().and_then(|f| f.body()) {
                    self.put_session(session).await;
                    return extract_attachment_from_raw(raw, part_id);
                }
            }
        }

        self.put_session(session).await;
        Err(CoreError::NotFound(format!(
            "message '{clean_mid}' no longer exists on server"
        )))
    }

    async fn search_remote(
        &self,
        folder: &FolderPath,
        query: &str,
        limit: usize,
    ) -> Result<Vec<MessageUid>> {
        let mut session = self.connect_session().await?;
        session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine: {e}")))?;
        let is_gmail = self
            .account
            .imap
            .as_ref()
            .is_some_and(|i| i.host.contains("gmail.com"));
        let escaped = query.replace('"', "\\\"");
        let criteria = if is_gmail {
            format!(r#"X-GM-RAW "{escaped}""#)
        } else {
            format!(r#"TEXT "{escaped}""#)
        };
        let uids = session
            .uid_search(criteria)
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_search: {e}")))?;
        logout_with_timeout(session).await;
        let mut list: Vec<u32> = uids.into_iter().collect();
        list.sort_unstable_by(|a, b| b.cmp(a));
        list.truncate(limit);
        Ok(list.into_iter().map(MessageUid).collect())
    }

    async fn set_flags(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        flags: MessageFlagsUpdate,
    ) -> Result<()> {
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        if let Some(read) = flags.read {
            let cmd = if read {
                "+FLAGS (\\Seen)"
            } else {
                "-FLAGS (\\Seen)"
            };
            let stream = session
                .uid_store(uid.0.to_string(), cmd)
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_store: {e}")))?;
            let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        }
        if let Some(starred) = flags.starred {
            let cmd = if starred {
                "+FLAGS (\\Flagged)"
            } else {
                "-FLAGS (\\Flagged)"
            };
            let stream = session
                .uid_store(uid.0.to_string(), cmd)
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_store: {e}")))?;
            let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        }
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn move_message(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uid: MessageUid,
    ) -> Result<()> {
        self.move_messages_batch(from_folder, to_folder, &[uid])
            .await
    }

    async fn move_messages_batch(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uids: &[MessageUid],
    ) -> Result<()> {
        let chunks = format_uid_sequence_chunks(uids, 200);
        if chunks.is_empty() {
            return Ok(());
        }
        let mut session = self.connect_session().await?;
        session
            .select(from_folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;

        let mut needs_expunge = false;
        for uid_set in &chunks {
            if let Err(mv_err) = session.uid_mv(uid_set, to_folder.as_str()).await {
                // Fallback for IMAP servers without RFC 6851 MOVE extension: COPY + \Deleted + EXPUNGE
                session
                    .uid_copy(uid_set, to_folder.as_str())
                    .await
                    .map_err(|copy_err| {
                        CoreError::Protocol(format!(
                            "imap uid_mv ({mv_err}) and uid_copy ({copy_err})"
                        ))
                    })?;
                let stream = session
                    .uid_store(uid_set, "+FLAGS (\\Deleted)")
                    .await
                    .map_err(|e| {
                        CoreError::Protocol(format!("imap store deleted after copy: {e}"))
                    })?;
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
                needs_expunge = true;
            }
        }
        if needs_expunge {
            let expunge_stream = session
                .expunge()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap expunge after copy: {e}")))?;
            let _: Vec<_> = expunge_stream.try_collect().await.unwrap_or_default();
        }
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn delete_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<()> {
        self.delete_messages_batch(folder, &[uid]).await
    }

    async fn delete_messages_batch(&self, folder: &FolderPath, uids: &[MessageUid]) -> Result<()> {
        let chunks = format_uid_sequence_chunks(uids, 200);
        if chunks.is_empty() {
            return Ok(());
        }
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        for uid_set in &chunks {
            let stream = session
                .uid_store(uid_set, "+FLAGS (\\Deleted)")
                .await
                .map_err(|e| CoreError::Protocol(format!("imap store deleted: {e}")))?;
            let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        }
        let expunge_stream = session
            .expunge()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap expunge: {e}")))?;
        let _: Vec<_> = expunge_stream.try_collect().await.unwrap_or_default();
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn set_flags_batch(
        &self,
        folder: &FolderPath,
        uids: &[MessageUid],
        flags: MessageFlagsUpdate,
    ) -> Result<()> {
        let chunks = format_uid_sequence_chunks(uids, 200);
        if chunks.is_empty() || (flags.read.is_none() && flags.starred.is_none()) {
            return Ok(());
        }
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        for uid_set in &chunks {
            if let Some(read) = flags.read {
                let op = if read {
                    "+FLAGS (\\Seen)"
                } else {
                    "-FLAGS (\\Seen)"
                };
                let stream = session
                    .uid_store(uid_set, op)
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_store seen: {e}")))?;
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
            }
            if let Some(starred) = flags.starred {
                let op = if starred {
                    "+FLAGS (\\Flagged)"
                } else {
                    "-FLAGS (\\Flagged)"
                };
                let stream = session
                    .uid_store(uid_set, op)
                    .await
                    .map_err(|e| CoreError::Protocol(format!("imap uid_store flagged: {e}")))?;
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
            }
        }
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn save_draft(&self, draft: &DraftRequest) -> Result<MessageUid> {
        use std::sync::atomic::{AtomicU64, Ordering};
        static DRAFT_SEQ: AtomicU64 = AtomicU64::new(1);

        let mut session = self.connect_session().await?;
        let drafts_folder = find_special_mailbox(&mut session, SpecialUse::Drafts, "Drafts").await;
        let to_header = draft
            .to
            .iter()
            .map(|a| a.address.as_str())
            .collect::<Vec<_>>()
            .join(", ");
        let nanos = time::OffsetDateTime::now_utc().unix_timestamp_nanos();
        let seq = DRAFT_SEQ.fetch_add(1, Ordering::Relaxed);
        let draft_msg_id = format!("<plume-draft-{nanos}-{seq}@plume.local>");
        let rfc822 = format!(
            "From: {}\r\nTo: {}\r\nSubject: {}\r\nMessage-ID: {}\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n{}",
            self.account.email.address, to_header, draft.subject, draft_msg_id, draft.text_body
        );
        session
            .append(
                &drafts_folder,
                Some("(\\Draft \\Seen)"),
                None,
                rfc822.as_bytes(),
            )
            .await
            .map_err(|e| CoreError::Protocol(format!("imap append draft: {e}")))?;

        // Resolve the real server-assigned IMAP UID so subsequent updates and deletes target the exact message.
        let mailbox_opt = session.select(&drafts_folder).await.ok();
        let mut resolved_uid: Option<u32> = None;
        if let Ok(found) = session
            .uid_search(format!("HEADER Message-ID \"{draft_msg_id}\""))
            .await
        {
            resolved_uid = found.into_iter().max();
        }
        if resolved_uid.is_none()
            && let Ok(all_uids) = session.uid_search("ALL").await
        {
            resolved_uid = all_uids.into_iter().max();
        }
        if resolved_uid.is_none()
            && let Some(ref mb) = mailbox_opt
            && let Some(uid_next) = mb.uid_next
            && uid_next > 1
        {
            resolved_uid = Some(uid_next - 1);
        }

        let final_uid =
            resolved_uid.unwrap_or_else(|| time::OffsetDateTime::now_utc().unix_timestamp() as u32);

        if let Some(old_uid) = draft.replace_uid
            && old_uid.0 != final_uid
        {
            if let Ok(stream) = session
                .uid_store(old_uid.0.to_string(), "+FLAGS (\\Deleted)")
                .await
            {
                let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
            }
            if let Ok(exp) = session.expunge().await {
                let _: Vec<_> = exp.try_collect().await.unwrap_or_default();
            }
        }
        logout_with_timeout(session).await;
        Ok(MessageUid(final_uid))
    }

    async fn append_sent(&self, raw_rfc822: &[u8]) -> Result<()> {
        let mut session = self.connect_session().await?;
        let sent_folder = find_special_mailbox(&mut session, SpecialUse::Sent, "Sent").await;
        let _ = session
            .append(&sent_folder, Some("(\\Seen)"), None, raw_rfc822)
            .await;
        logout_with_timeout(session).await;
        Ok(())
    }

    async fn sync_message_labels(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        _message_id_header: Option<&str>,
        add_labels: &[String],
        remove_labels: &[String],
    ) -> Result<()> {
        if uid.0 == 0 {
            return Ok(());
        }
        let commands = build_imap_keyword_store_commands(add_labels, remove_labels);
        if commands.is_empty() {
            return Ok(());
        }
        let (mut session, reused) = self.take_or_connect_session().await?;
        match self
            .sync_message_labels_on_session(&mut session, folder, uid, &commands)
            .await
        {
            Ok(()) => {
                self.put_session(session).await;
                Ok(())
            }
            Err(_) if reused => {
                drop(session);
                let mut fresh = self.connect_session().await?;
                self.sync_message_labels_on_session(&mut fresh, folder, uid, &commands)
                    .await?;
                self.put_session(fresh).await;
                Ok(())
            }
            Err(err) => Err(err),
        }
    }
}

/// Extracts Plume custom label names from IMAP flags, decoding `$plume_*` keywords
/// while ignoring system flags and non-Plume custom keywords, deduplicated in order.
pub fn extract_remote_labels_from_flags<'a>(flags: &[async_imap::types::Flag<'a>]) -> Vec<String> {
    let mut out = Vec::new();
    let mut seen = std::collections::HashSet::new();
    for flag in flags {
        if let async_imap::types::Flag::Custom(cow) = flag
            && let Some(label) = plume_core::decode_imap_keyword(cow.as_ref())
            && seen.insert(label.clone())
        {
            out.push(label);
        }
    }
    out
}

/// Builds RFC 3501 `UID STORE` flag command strings (`+FLAGS.SILENT (...)` / `-FLAGS.SILENT (...)`)
/// for Plume custom labels, strictly validating every encoded keyword atom.
pub fn build_imap_keyword_store_commands(
    add_labels: &[String],
    remove_labels: &[String],
) -> Vec<String> {
    let encode_unique_atoms = |labels: &[String]| -> Vec<String> {
        let mut atoms = Vec::new();
        let mut seen = std::collections::HashSet::new();
        for label in labels {
            if let Ok(atom) = plume_core::encode_imap_keyword(label)
                && plume_core::is_valid_imap_atom(&atom)
                && seen.insert(atom.clone())
            {
                atoms.push(atom);
            }
        }
        atoms
    };

    let mut commands = Vec::new();
    let add_atoms = encode_unique_atoms(add_labels);
    if !add_atoms.is_empty() {
        commands.push(format!("+FLAGS.SILENT ({})", add_atoms.join(" ")));
    }
    let remove_atoms = encode_unique_atoms(remove_labels);
    if !remove_atoms.is_empty() {
        commands.push(format!("-FLAGS.SILENT ({})", remove_atoms.join(" ")));
    }
    commands
}

async fn find_special_mailbox(
    session: &mut async_imap::Session<TlsStream<TcpStream>>,
    target: SpecialUse,
    fallback: &str,
) -> String {
    if let Ok(names_stream) = session.list(None, Some("*")).await
        && let Ok(names) = names_stream.try_collect::<Vec<_>>().await
    {
        for name in names {
            if name
                .attributes()
                .iter()
                .any(|a| matches!(a, NameAttribute::NoSelect))
            {
                continue;
            }
            let raw = name.name();
            let decoded = mutf7::decode_mutf7(raw);
            if map_special_use(name.attributes(), &decoded) == target {
                return raw.to_owned();
            }
        }
    }
    fallback.to_owned()
}

pub fn parse_rfc822(
    uid: u32,
    raw: &[u8],
    is_read: bool,
    is_starred: bool,
    is_draft: bool,
    raw_size: u64,
) -> FetchedMessage {
    let parser = MessageParser::default();
    let Some(msg) = parser.parse(raw) else {
        return FetchedMessage {
            uid: MessageUid(uid),
            message_id_header: None,
            in_reply_to: None,
            references: vec![],
            subject: "(Unparseable message)".to_owned(),
            from: EmailAddress::new(None, "unknown@localhost"),
            to: vec![],
            cc: vec![],
            date_ts: time::OffsetDateTime::now_utc().unix_timestamp(),
            snippet: String::new(),
            text_body: String::new(),
            html_body: None,
            is_read,
            is_starred,
            is_draft,
            is_automated: false,
            list_unsubscribe: None,
            list_unsubscribe_post: None,
            authentication_results: None,
            reply_to: None,
            attachments: vec![],
            raw_size,
            remote_labels: vec![],
        };
    };

    let from = msg
        .from()
        .and_then(|a| a.first())
        .map(|a| {
            EmailAddress::new(
                a.name().map(ToOwned::to_owned),
                a.address().unwrap_or("unknown@localhost"),
            )
        })
        .unwrap_or_else(|| EmailAddress::new(None, "unknown@localhost"));

    let to = msg
        .to()
        .map(|list| {
            list.mailboxes()
                .filter_map(|a| {
                    a.address()
                        .map(|addr| EmailAddress::new(a.name().map(ToOwned::to_owned), addr))
                })
                .collect()
        })
        .unwrap_or_default();

    let cc = msg
        .cc()
        .map(|list| {
            list.mailboxes()
                .filter_map(|a| {
                    a.address()
                        .map(|addr| EmailAddress::new(a.name().map(ToOwned::to_owned), addr))
                })
                .collect()
        })
        .unwrap_or_default();

    let text_body = msg.body_text(0).map(|s| s.into_owned()).unwrap_or_default();
    let html_body = msg.body_html(0).map(|s| s.into_owned());
    let snippet: String = text_body
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(180)
        .collect();

    let attachments: Vec<AttachmentMeta> = msg
        .attachments()
        .enumerate()
        .filter_map(|(i, att)| {
            let content_type = att
                .content_type()
                .map(|ct| format!("{}/{}", ct.ctype(), ct.subtype().unwrap_or("octet-stream")))
                .unwrap_or_else(|| "application/octet-stream".to_owned());
            let explicit_name = att
                .attachment_name()
                .map(str::trim)
                .filter(|s| !s.is_empty());
            if plume_core::is_non_user_attachment(&content_type, explicit_name.is_some()) {
                return None;
            }
            let disposition = att.content_disposition().map(|cd| cd.ctype());
            let content_id = att.content_id().map(ToOwned::to_owned);
            let is_inline = plume_core::is_inline_attachment(
                disposition,
                content_id.as_deref(),
                &content_type,
                html_body.as_deref(),
            );
            Some(AttachmentMeta {
                part_id: i.to_string(),
                filename: explicit_name.unwrap_or("attachment.bin").to_owned(),
                content_type,
                size_bytes: att.decoded_len() as u64,
                content_id,
                is_inline,
            })
        })
        .collect();

    let in_reply_to = msg
        .in_reply_to()
        .and_then(|l| l.first())
        .map(ToOwned::to_owned);
    let references: Vec<String> = msg
        .references()
        .map(|l| l.iter().map(ToOwned::to_owned).collect())
        .unwrap_or_default();

    let list_unsubscribe = extract_raw_header(&msg, raw, "List-Unsubscribe");
    let list_unsubscribe_post = extract_raw_header(&msg, raw, "List-Unsubscribe-Post");
    let authentication_results =
        extract_raw_header_joined(&msg, raw, "Authentication-Results", "\n");
    let reply_to = msg
        .reply_to()
        .and_then(|l| l.first())
        .and_then(|a| a.address())
        .map(ToOwned::to_owned)
        .or_else(|| extract_raw_header(&msg, raw, "Reply-To"));

    let is_automated = list_unsubscribe.is_some()
        || msg.headers().iter().any(|h| {
            let header_name = h.name();
            let name = header_name.as_str();
            if name.eq_ignore_ascii_case("List-Unsubscribe")
                || name.eq_ignore_ascii_case("List-Id")
                || name.eq_ignore_ascii_case("X-Auto-Response-Suppress")
            {
                return true;
            }
            if name.eq_ignore_ascii_case("Auto-Submitted") {
                let val = h
                    .value()
                    .as_text()
                    .unwrap_or("")
                    .trim()
                    .to_ascii_lowercase();
                return !val.is_empty() && val != "no";
            }
            if name.eq_ignore_ascii_case("Precedence") {
                let val = h
                    .value()
                    .as_text()
                    .unwrap_or("")
                    .trim()
                    .to_ascii_lowercase();
                return matches!(val.as_str(), "bulk" | "list" | "junk" | "auto_reply");
            }
            false
        });

    FetchedMessage {
        uid: MessageUid(uid),
        message_id_header: msg.message_id().map(ToOwned::to_owned),
        in_reply_to,
        references,
        subject: msg.subject().unwrap_or("(No Subject)").to_owned(),
        from,
        to,
        cc,
        date_ts: msg
            .date()
            .map(|d| d.to_timestamp())
            .unwrap_or_else(|| time::OffsetDateTime::now_utc().unix_timestamp()),
        snippet,
        text_body,
        html_body,
        is_read,
        is_starred,
        is_draft,
        is_automated,
        list_unsubscribe,
        list_unsubscribe_post,
        authentication_results,
        reply_to,
        attachments,
        raw_size,
        remote_labels: vec![],
    }
}

fn extract_raw_header(
    msg: &mail_parser::Message<'_>,
    raw: &[u8],
    target_name: &str,
) -> Option<String> {
    extract_raw_header_joined(msg, raw, target_name, ", ")
}

fn extract_raw_header_joined(
    msg: &mail_parser::Message<'_>,
    raw: &[u8],
    target_name: &str,
    separator: &str,
) -> Option<String> {
    let mut parts: Vec<String> = Vec::new();
    for h in msg.headers() {
        if !h.name().as_str().eq_ignore_ascii_case(target_name) {
            continue;
        }
        let raw_slice = raw
            .get(h.offset_start() as usize..h.offset_end() as usize)
            .map(|b| String::from_utf8_lossy(b).into_owned());
        if let Some(s) = raw_slice {
            let trimmed = s.trim();
            if !trimmed.is_empty() {
                parts.push(trimmed.to_owned());
                continue;
            }
        }
        match h.value() {
            mail_parser::HeaderValue::Text(t) => {
                let trimmed = t.trim();
                if !trimmed.is_empty() {
                    parts.push(trimmed.to_owned());
                }
            }
            mail_parser::HeaderValue::TextList(list) => {
                for item in list.iter() {
                    let trimmed = item.trim();
                    if !trimmed.is_empty() {
                        parts.push(trimmed.to_owned());
                    }
                }
            }
            other => {
                if let Some(t) = other.as_text() {
                    let trimmed = t.trim();
                    if !trimmed.is_empty() {
                        parts.push(trimmed.to_owned());
                    }
                }
            }
        }
    }
    if parts.is_empty() {
        None
    } else {
        Some(parts.join(separator))
    }
}

fn clean_folder_display_name(decoded: &str) -> String {
    let trimmed = decoded.trim();
    for prefix in ["[Gmail]/", "[gmail]/", "[Google Mail]/", "[google mail]/"] {
        if let Some(rest) = trimmed.strip_prefix(prefix) {
            let clean = rest.trim();
            if !clean.is_empty() {
                return clean.to_owned();
            }
        }
    }
    trimmed.to_owned()
}

fn map_special_use(attrs: &[NameAttribute<'_>], display_name: &str) -> SpecialUse {
    for attr in attrs {
        let lower = format!("{attr:?}").to_ascii_lowercase();
        if lower.contains("sent") {
            return SpecialUse::Sent;
        } else if lower.contains("draft") {
            return SpecialUse::Drafts;
        } else if lower.contains("trash") {
            return SpecialUse::Trash;
        } else if lower.contains("archive") {
            return SpecialUse::Archive;
        } else if lower.contains("junk") {
            return SpecialUse::Junk;
        } else if lower.contains("all") {
            return SpecialUse::All;
        } else if lower.contains("flagged") {
            return SpecialUse::Flagged;
        }
    }
    let lower = display_name.to_ascii_lowercase();
    if lower == "inbox" || display_name == "收件箱" {
        SpecialUse::Inbox
    } else if lower.contains("sent") || display_name.contains("已发送") {
        SpecialUse::Sent
    } else if lower.contains("draft") || display_name.contains("草稿") {
        SpecialUse::Drafts
    } else if lower.contains("trash")
        || lower.contains("deleted")
        || display_name.contains("已删除")
    {
        SpecialUse::Trash
    } else if lower.contains("archive") || display_name.contains("归档") {
        SpecialUse::Archive
    } else if lower.contains("junk") || lower.contains("spam") || display_name.contains("垃圾") {
        SpecialUse::Junk
    } else {
        SpecialUse::Custom
    }
}

/// Returns true when `EXAMINE` already proves there are zero messages newer than `since_uid`.
fn should_skip_incremental_fetch(exists: u32, uid_next: Option<u32>, since_uid: u32) -> bool {
    if exists == 0 {
        return true;
    }
    if let Some(next) = uid_next
        && next > 0
        && next <= since_uid.saturating_add(1)
    {
        return true;
    }
    false
}

/// Groups `(uid, size_bytes)` items into batches capped by message count and total byte size.
/// Any single message larger than `max_bytes_per_batch` is placed in its own 1-message batch.
fn batch_uids_by_size(
    items: &[(u32, u64)],
    max_msgs_per_batch: usize,
    max_bytes_per_batch: u64,
) -> Vec<Vec<MessageUid>> {
    let max_msgs = max_msgs_per_batch.max(1);
    let mut batches: Vec<Vec<MessageUid>> = Vec::new();
    let mut current: Vec<MessageUid> = Vec::new();
    let mut current_bytes: u64 = 0;

    for &(uid, size) in items {
        let exceeds_msgs = current.len() >= max_msgs;
        let exceeds_bytes =
            !current.is_empty() && current_bytes.saturating_add(size) > max_bytes_per_batch;
        if exceeds_msgs || exceeds_bytes {
            batches.push(std::mem::take(&mut current));
            current_bytes = 0;
        }
        current.push(MessageUid(uid));
        current_bytes = current_bytes.saturating_add(size);
        if size >= max_bytes_per_batch {
            batches.push(std::mem::take(&mut current));
            current_bytes = 0;
        }
    }
    if !current.is_empty() {
        batches.push(current);
    }
    batches
}

/// Compresses a slice of IMAP UIDs into RFC 3501 sequence-set chunks (e.g. `"101:105,108,110:115"`),
/// keeping at most `max_ranges_per_chunk` comma-separated tokens per command so lines stay compact.
fn format_uid_sequence_chunks(uids: &[MessageUid], max_ranges_per_chunk: usize) -> Vec<String> {
    if uids.is_empty() {
        return Vec::new();
    }
    let mut sorted: Vec<u32> = uids.iter().map(|u| u.0).filter(|&u| u > 0).collect();
    if sorted.is_empty() {
        return Vec::new();
    }
    sorted.sort_unstable();
    sorted.dedup();

    let mut ranges: Vec<String> = Vec::new();
    let mut start = sorted[0];
    let mut end = sorted[0];
    for &uid in &sorted[1..] {
        if uid == end.saturating_add(1) {
            end = uid;
        } else {
            if start == end {
                ranges.push(start.to_string());
            } else {
                ranges.push(format!("{start}:{end}"));
            }
            start = uid;
            end = uid;
        }
    }
    if start == end {
        ranges.push(start.to_string());
    } else {
        ranges.push(format!("{start}:{end}"));
    }

    let step = max_ranges_per_chunk.max(1);
    ranges.chunks(step).map(|c| c.join(",")).collect()
}

fn extract_attachment_from_raw(raw: &[u8], part_id: &str) -> Result<(AttachmentMeta, Vec<u8>)> {
    let idx: usize = part_id
        .parse()
        .map_err(|_| CoreError::InvalidArgument(format!("invalid part_id '{part_id}'")))?;
    let msg = MessageParser::default()
        .parse(raw)
        .ok_or_else(|| CoreError::Protocol("failed to parse MIME message".to_owned()))?;
    let att = msg
        .attachments()
        .nth(idx)
        .ok_or_else(|| CoreError::NotFound(format!("attachment part {part_id}")))?;
    let filename = att.attachment_name().unwrap_or("attachment.bin").to_owned();
    let content_type = att
        .content_type()
        .map(|ct| format!("{}/{}", ct.ctype(), ct.subtype().unwrap_or("octet-stream")))
        .unwrap_or_else(|| "application/octet-stream".to_owned());
    let html_body = msg.body_html(0).map(|s| s.into_owned());
    let disposition = att.content_disposition().map(|cd| cd.ctype());
    let content_id = att.content_id().map(ToOwned::to_owned);
    let is_inline = plume_core::is_inline_attachment(
        disposition,
        content_id.as_deref(),
        &content_type,
        html_body.as_deref(),
    );
    let data = att.decoded().into_owned();
    Ok((
        AttachmentMeta {
            part_id: part_id.to_owned(),
            filename,
            content_type,
            size_bytes: data.len() as u64,
            content_id,
            is_inline,
        },
        data,
    ))
}

/// Sanitizes an RFC 5322 `Message-ID` header for safe interpolation inside an IMAP
/// `HEADER Message-ID "..."` quoted string (prevents CRLF/quote/parenthesis injection).
fn sanitize_imap_message_id(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return None;
    }
    let core = if let (Some(lt), Some(gt)) = (trimmed.find('<'), trimmed.find('>'))
        && lt < gt
    {
        trimmed[lt + 1..gt].trim()
    } else {
        trimmed.trim_matches(['<', '>']).trim()
    };
    if core.is_empty() || core.len() > 255 {
        return None;
    }
    if core.chars().any(|c| {
        c.is_control()
            || c.is_whitespace()
            || matches!(c, '"' | '\\' | '<' | '>' | '(' | ')' | '{' | '}')
    }) {
        return None;
    }
    Some(core.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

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
}
