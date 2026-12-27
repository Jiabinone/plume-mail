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
    response: String,
}

impl async_imap::Authenticator for XOAuth2Authenticator {
    type Response = String;

    fn process(&mut self, _challenge: &[u8]) -> Self::Response {
        self.response.clone()
    }
}

pub struct ImapBackend {
    account: AccountConfig,
    secret: SecretValue,
}

impl ImapBackend {
    pub fn new(account: AccountConfig, secret: SecretValue) -> Self {
        Self { account, secret }
    }

    async fn connect_session(&self) -> Result<async_imap::Session<TlsStream<TcpStream>>> {
        let imap = self
            .account
            .imap
            .as_ref()
            .ok_or_else(|| CoreError::Config("missing imap config".to_owned()))?;
        let tcp = connect_tcp(&imap.host, imap.port, self.account.proxy.as_deref()).await?;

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
        let server_name = ServerName::try_from(imap.host.clone())
            .map_err(|e| CoreError::Config(format!("invalid imap host '{}': {e}", imap.host)))?;
        let tls_stream = connector
            .connect(server_name, tcp)
            .await
            .map_err(|e| CoreError::Network(format!("imap tls handshake: {e}")))?;

        let client = async_imap::Client::new(tls_stream);
        let user = imap
            .username
            .as_deref()
            .unwrap_or(&self.account.email.address);

        let session = if imap.use_xoauth2 {
            let auth = XOAuth2Authenticator {
                response: plume_oauth::format_xoauth2_sasl(user, self.secret.expose()),
            };
            client
                .authenticate("XOAUTH2", auth)
                .await
                .map_err(|(e, _)| CoreError::Auth(format!("imap xoauth2 failed: {e}")))?
        } else {
            client
                .login(user, self.secret.expose())
                .await
                .map_err(|(e, _)| CoreError::Auth(format!("imap login failed: {e}")))?
        };
        Ok(session)
    }

    /// Runs a single IMAP IDLE cycle on INBOX, returning when new mail arrives or the timeout elapses.
    pub async fn idle_once(&self, folder: &FolderPath, max_wait_secs: u64) -> Result<bool> {
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        let mut idle = session.idle();
        idle.init()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap idle init: {e}")))?;
        let (wait_fut, _interrupt) =
            idle.wait_with_timeout(std::time::Duration::from_secs(max_wait_secs));
        let outcome = wait_fut
            .await
            .map_err(|e| CoreError::Protocol(format!("imap idle wait: {e}")))?;
        let mut session = idle
            .done()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap idle done: {e}")))?;
        let _ = session.logout().await;
        Ok(matches!(
            outcome,
            async_imap::extensions::idle::IdleResponse::NewData(_)
        ))
    }
}

#[async_trait]
impl MailBackend for ImapBackend {
    async fn list_folders(&self) -> Result<Vec<FolderInfo>> {
        let mut session = self.connect_session().await?;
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
            let raw_path = name.name().to_owned();
            let display_name = mutf7::decode_mutf7(&raw_path);
            let special_use = map_special_use(name.attributes(), &display_name);
            out.push(FolderInfo {
                account_id: self.account.id.clone(),
                path: FolderPath::new(raw_path),
                display_name,
                special_use,
                unread_count: 0,
                total_count: 0,
            });
        }
        let _ = session.logout().await;
        Ok(out)
    }

    async fn sync_folder(
        &self,
        folder: &FolderPath,
        since_uid: Option<u32>,
        limit: usize,
    ) -> Result<SyncDelta> {
        let mut session = self.connect_session().await?;
        let mailbox = session
            .examine(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap examine '{}': {e}", folder)))?;

        let range = match since_uid {
            Some(uid) if uid > 0 => format!("{}:*", uid + 1),
            _ => {
                let exists = mailbox.exists;
                if exists == 0 {
                    let _ = session.logout().await;
                    return Ok(SyncDelta {
                        uid_validity: mailbox.uid_validity,
                        highest_uid: since_uid,
                        messages: Vec::new(),
                    });
                }
                let start = exists.saturating_sub(limit as u32).max(1);
                format!("{start}:{exists}")
            }
        };

        let fetches: Vec<_> = if since_uid.unwrap_or(0) > 0 {
            let stream = session
                .uid_fetch(range, "(UID FLAGS RFC822.SIZE BODY.PEEK[])")
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_fetch: {e}")))?;
            stream
                .try_collect()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap uid_fetch collect: {e}")))?
        } else {
            let stream = session
                .fetch(range, "(UID FLAGS RFC822.SIZE BODY.PEEK[])")
                .await
                .map_err(|e| CoreError::Protocol(format!("imap fetch: {e}")))?;
            stream
                .try_collect()
                .await
                .map_err(|e| CoreError::Protocol(format!("imap fetch collect: {e}")))?
        };

        let mut messages = Vec::new();
        let mut highest_uid = since_uid.unwrap_or(0);
        for f in fetches {
            let Some(uid) = f.uid else { continue };
            if uid <= since_uid.unwrap_or(0) {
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
            let parsed = parse_rfc822(
                uid,
                raw,
                is_read,
                is_starred,
                is_draft,
                u64::from(f.size.unwrap_or(0)),
            );
            messages.push(parsed);
        }

        let _ = session.logout().await;
        Ok(SyncDelta {
            uid_validity: mailbox.uid_validity,
            highest_uid: Some(highest_uid),
            messages,
        })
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
        let _ = session.logout().await;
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
        Ok(parse_rfc822(
            uid.0,
            f.body().unwrap_or_default(),
            is_read,
            is_starred,
            is_draft,
            u64::from(f.size.unwrap_or(0)),
        ))
    }

    async fn fetch_attachment(
        &self,
        folder: &FolderPath,
        uid: MessageUid,
        part_id: &str,
    ) -> Result<(AttachmentMeta, Vec<u8>)> {
        let mut session = self.connect_session().await?;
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
        let _ = session.logout().await;
        let raw = fetches
            .first()
            .and_then(|f| f.body())
            .ok_or_else(|| CoreError::NotFound(format!("message uid {uid}")))?;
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
        let data = att.decoded().into_owned();
        Ok((
            AttachmentMeta {
                part_id: part_id.to_owned(),
                filename,
                content_type,
                size_bytes: data.len() as u64,
                content_id: att.content_id().map(ToOwned::to_owned),
                is_inline: false,
            },
            data,
        ))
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
        let _ = session.logout().await;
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
        let _ = session.logout().await;
        Ok(())
    }

    async fn move_message(
        &self,
        from_folder: &FolderPath,
        to_folder: &FolderPath,
        uid: MessageUid,
    ) -> Result<()> {
        let mut session = self.connect_session().await?;
        session
            .select(from_folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        session
            .uid_mv(uid.0.to_string(), to_folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap uid_mv: {e}")))?;
        let _ = session.logout().await;
        Ok(())
    }

    async fn delete_message(&self, folder: &FolderPath, uid: MessageUid) -> Result<()> {
        let mut session = self.connect_session().await?;
        session
            .select(folder.as_str())
            .await
            .map_err(|e| CoreError::Protocol(format!("imap select: {e}")))?;
        let stream = session
            .uid_store(uid.0.to_string(), "+FLAGS (\\Deleted)")
            .await
            .map_err(|e| CoreError::Protocol(format!("imap store deleted: {e}")))?;
        let _: Vec<_> = stream.try_collect().await.unwrap_or_default();
        let expunge_stream = session
            .expunge()
            .await
            .map_err(|e| CoreError::Protocol(format!("imap expunge: {e}")))?;
        let _: Vec<_> = expunge_stream.try_collect().await.unwrap_or_default();
        let _ = session.logout().await;
        Ok(())
    }

    async fn save_draft(&self, draft: &DraftRequest) -> Result<MessageUid> {
        let mut session = self.connect_session().await?;
        let drafts_folder = "Drafts";
        let to_header = draft
            .to
            .iter()
            .map(|a| a.address.as_str())
            .collect::<Vec<_>>()
            .join(", ");
        let rfc822 = format!(
            "From: {}\r\nTo: {}\r\nSubject: {}\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n{}",
            self.account.email.address, to_header, draft.subject, draft.text_body
        );
        session
            .append(
                drafts_folder,
                Some("(\\Draft \\Seen)"),
                None,
                rfc822.as_bytes(),
            )
            .await
            .map_err(|e| CoreError::Protocol(format!("imap append draft: {e}")))?;
        if let Some(old_uid) = draft.replace_uid {
            let _ = session.select(drafts_folder).await;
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
        let _ = session.logout().await;
        Ok(MessageUid(
            time::OffsetDateTime::now_utc().unix_timestamp() as u32
        ))
    }

    async fn append_sent(&self, raw_rfc822: &[u8]) -> Result<()> {
        let mut session = self.connect_session().await?;
        let _ = session
            .append("Sent", Some("(\\Seen)"), None, raw_rfc822)
            .await;
        let _ = session.logout().await;
        Ok(())
    }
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
            attachments: vec![],
            raw_size,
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
        .map(|(i, att)| AttachmentMeta {
            part_id: i.to_string(),
            filename: att.attachment_name().unwrap_or("attachment.bin").to_owned(),
            content_type: att
                .content_type()
                .map(|ct| format!("{}/{}", ct.ctype(), ct.subtype().unwrap_or("octet-stream")))
                .unwrap_or_else(|| "application/octet-stream".to_owned()),
            size_bytes: att.decoded_len() as u64,
            content_id: att.content_id().map(ToOwned::to_owned),
            is_inline: false,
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
        attachments,
        raw_size,
    }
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
