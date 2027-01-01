use async_trait::async_trait;
use lettre::{
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor,
    message::{
        Attachment, Mailbox, MultiPart, SinglePart,
        header::{ContentType, Header, HeaderName, HeaderValue},
    },
    transport::smtp::{
        authentication::{Credentials, Mechanism},
        client::{Tls, TlsParameters},
    },
};
use plume_core::{
    AccountConfig, CoreError, MailSender, Result, SecretValue, SendRequest, sanitize_header_value,
};
use std::error::Error as StdError;
use std::time::Duration;

#[derive(Clone)]
struct AutoSubmittedHeader(String);
impl Header for AutoSubmittedHeader {
    fn name() -> HeaderName {
        HeaderName::new_from_ascii_str("Auto-Submitted")
    }
    fn parse(s: &str) -> std::result::Result<Self, Box<dyn StdError + Send + Sync>> {
        Ok(Self(s.to_owned()))
    }
    fn display(&self) -> HeaderValue {
        HeaderValue::new(Self::name(), self.0.clone())
    }
}

#[derive(Clone)]
struct AutoResponseSuppressHeader(String);
impl Header for AutoResponseSuppressHeader {
    fn name() -> HeaderName {
        HeaderName::new_from_ascii_str("X-Auto-Response-Suppress")
    }
    fn parse(s: &str) -> std::result::Result<Self, Box<dyn StdError + Send + Sync>> {
        Ok(Self(s.to_owned()))
    }
    fn display(&self) -> HeaderValue {
        HeaderValue::new(Self::name(), self.0.clone())
    }
}

#[derive(Clone)]
struct PrecedenceHeader(String);
impl Header for PrecedenceHeader {
    fn name() -> HeaderName {
        HeaderName::new_from_ascii_str("Precedence")
    }
    fn parse(s: &str) -> std::result::Result<Self, Box<dyn StdError + Send + Sync>> {
        Ok(Self(s.to_owned()))
    }
    fn display(&self) -> HeaderValue {
        HeaderValue::new(Self::name(), self.0.clone())
    }
}

pub const SMTP_SEND_TIMEOUT: Duration = Duration::from_secs(30);

pub struct SmtpSender {
    account: AccountConfig,
    secret: SecretValue,
}

impl SmtpSender {
    pub fn new(account: AccountConfig, secret: SecretValue) -> Self {
        Self { account, secret }
    }

    pub fn build_message(&self, req: &SendRequest) -> Result<Message> {
        let from_mailbox = format_mailbox(
            self.account.email.name.as_deref(),
            &self.account.email.address,
        )?;
        let mut builder = Message::builder()
            .from(from_mailbox)
            .subject(&req.subject)
            .message_id(Some(format!("<{}@plume.local>", uuid::Uuid::new_v4())));

        for to in &req.to {
            builder = builder.to(format_mailbox(to.name.as_deref(), &to.address)?);
        }
        for cc in &req.cc {
            builder = builder.cc(format_mailbox(cc.name.as_deref(), &cc.address)?);
        }
        for bcc in &req.bcc {
            builder = builder.bcc(format_mailbox(bcc.name.as_deref(), &bcc.address)?);
        }
        if let Some(reply_to) = &req.in_reply_to {
            builder = builder.in_reply_to(reply_to.clone());
        }
        if !req.references.is_empty() {
            builder = builder.references(req.references.join(" "));
        }
        if let Some(auto_val) = req
            .auto_submitted
            .as_deref()
            .and_then(sanitize_header_value)
        {
            builder = builder
                .header(AutoSubmittedHeader(auto_val))
                .header(AutoResponseSuppressHeader("All".to_owned()))
                .header(PrecedenceHeader("auto_reply".to_owned()));
        }

        let body_part = if let Some(html) = &req.html_body {
            MultiPart::alternative_plain_html(req.text_body.clone(), html.clone())
        } else {
            MultiPart::mixed().singlepart(SinglePart::plain(req.text_body.clone()))
        };

        let message = if req.attachments.is_empty() {
            builder
                .multipart(body_part)
                .map_err(|e| CoreError::Protocol(format!("build mime message: {e}")))?
        } else {
            let mut mixed = MultiPart::mixed().multipart(body_part);
            for att in &req.attachments {
                let bytes = std::fs::read(&att.path).map_err(|e| {
                    CoreError::Io(std::io::Error::new(
                        e.kind(),
                        format!("read attachment '{}': {e}", att.filename),
                    ))
                })?;
                let ct = parse_attachment_content_type(&att.content_type)?;
                mixed = mixed.singlepart(Attachment::new(att.filename.clone()).body(bytes, ct));
            }
            builder
                .multipart(mixed)
                .map_err(|e| CoreError::Protocol(format!("build mime w/ attachments: {e}")))?
        };

        Ok(message)
    }

    pub fn build_transport_with_timeout(
        &self,
        timeout: Duration,
    ) -> Result<AsyncSmtpTransport<Tokio1Executor>> {
        let smtp = self
            .account
            .smtp
            .as_ref()
            .ok_or_else(|| CoreError::Config("missing smtp config".to_owned()))?;
        let user = smtp
            .username
            .as_deref()
            .unwrap_or(&self.account.email.address)
            .to_owned();
        let creds = Credentials::new(user, self.secret.expose().to_owned());

        let tls_params = TlsParameters::new_rustls(smtp.host.clone())
            .map_err(|e| CoreError::Network(format!("smtp tls params: {e}")))?;
        let tls = if smtp.tls {
            Tls::Wrapper(tls_params)
        } else if smtp.starttls {
            Tls::Required(tls_params)
        } else {
            Tls::None
        };

        let mut transport_builder =
            AsyncSmtpTransport::<Tokio1Executor>::builder_dangerous(&smtp.host)
                .port(smtp.port)
                .tls(tls)
                .credentials(creds)
                .timeout(Some(timeout));

        if smtp.use_xoauth2 {
            transport_builder = transport_builder.authentication(vec![Mechanism::Xoauth2]);
        }

        Ok(transport_builder.build())
    }

    pub async fn send_message_with_timeout(
        &self,
        req: &SendRequest,
        timeout: Duration,
    ) -> Result<Vec<u8>> {
        let transport = self.build_transport_with_timeout(timeout)?;
        let message = self.build_message(req)?;
        let raw_bytes = message.formatted();

        tokio::time::timeout(timeout, transport.send(message))
            .await
            .map_err(|_| {
                CoreError::Network(format!(
                    "smtp send timed out after {}s",
                    timeout.as_secs_f64()
                ))
            })?
            .map_err(|e| CoreError::Network(format!("smtp send failed: {e}")))?;

        Ok(raw_bytes)
    }
}

fn parse_attachment_content_type(raw: &str) -> Result<ContentType> {
    match ContentType::parse(raw) {
        Ok(ct) => Ok(ct),
        Err(_) => ContentType::parse("application/octet-stream")
            .map_err(|e| CoreError::Protocol(format!("parse fallback content type: {e}"))),
    }
}

#[async_trait]
impl MailSender for SmtpSender {
    async fn send_message(&self, req: &SendRequest) -> Result<Vec<u8>> {
        self.send_message_with_timeout(req, SMTP_SEND_TIMEOUT).await
    }
}

fn format_mailbox(name: Option<&str>, address: &str) -> Result<Mailbox> {
    let addr = address
        .parse()
        .map_err(|e| CoreError::InvalidArgument(format!("invalid email '{address}': {e}")))?;
    Ok(Mailbox::new(name.map(ToOwned::to_owned), addr))
}

#[cfg(test)]
mod tests {
    use super::*;
    use plume_core::{AccountColor, AccountId, AccountProtocol, EmailAddress};

    #[test]
    fn builds_valid_rfc822_with_threading_headers() {
        let account = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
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
        let sender = SmtpSender::new(account, SecretValue::new("secret"));
        let req = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "k1".to_owned(),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Re: Architecture".to_owned(),
            text_body: "Looks great!".to_owned(),
            html_body: Some("<p>Looks great!</p>".to_owned()),
            in_reply_to: Some("<orig-1@example.com>".to_owned()),
            references: vec!["<orig-1@example.com>".to_owned()],
            attachments: vec![],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: None,
        };
        let msg = sender.build_message(&req).unwrap();
        let raw = String::from_utf8(msg.formatted()).unwrap();
        assert!(raw.contains("Subject: Re: Architecture"));
        assert!(raw.contains("In-Reply-To: <orig-1@example.com>"));
        assert!(raw.contains("Looks great!"));
    }

    #[test]
    fn builds_message_with_cc_bcc_and_mime_attachments() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let tmp_path = std::env::temp_dir().join(format!("plume-smtp-att-{short}.pdf"));
        let payload = b"%PDF-1.4\n\x00\xff\x80";
        std::fs::write(&tmp_path, payload).unwrap();

        let account = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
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
        let sender = SmtpSender::new(account, SecretValue::new("secret"));
        let req = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "k-cc-bcc-att".to_owned(),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            cc: vec![EmailAddress::new(
                Some("Carol".to_owned()),
                "carol@example.com",
            )],
            bcc: vec![EmailAddress::new(
                Some("Audit".to_owned()),
                "audit@example.com",
            )],
            subject: "Quarterly Report".to_owned(),
            text_body: "Please see attached report.".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![plume_core::OutboxAttachmentRef {
                upload_id: "att-1".to_owned(),
                filename: "summary.pdf".to_owned(),
                content_type: "application/pdf".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: None,
        };

        let msg = sender.build_message(&req).unwrap();
        let envelope_to: Vec<String> = msg
            .envelope()
            .to()
            .iter()
            .map(ToString::to_string)
            .collect();
        assert!(envelope_to.contains(&"bob@example.com".to_owned()));
        assert!(envelope_to.contains(&"carol@example.com".to_owned()));
        assert!(
            envelope_to.contains(&"audit@example.com".to_owned()),
            "SMTP envelope must include BCC recipient"
        );

        let raw = String::from_utf8(msg.formatted()).unwrap();
        assert!(raw.contains("Cc: Carol <carol@example.com>"));
        assert!(
            !raw.contains("audit@example.com"),
            "SMTP formatted message must not leak BCC address into transmitted headers"
        );
        assert!(raw.contains("Content-Type: application/pdf"));
        assert!(raw.contains("Content-Disposition: attachment; filename=\"summary.pdf\""));
        assert!(raw.contains("JVBERi0xLjQKAP+A"), "raw mime:\n{raw}");

        let _ = std::fs::remove_file(&tmp_path);
    }

    #[test]
    fn build_message_falls_back_to_octet_stream_on_invalid_attachment_mime() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let tmp_path = std::env::temp_dir().join(format!("plume-smtp-bad-mime-{short}.bin"));
        std::fs::write(&tmp_path, b"raw-bytes").unwrap();

        let account = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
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
        let sender = SmtpSender::new(account, SecretValue::new("secret"));
        let req = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "k-bad-mime".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Fallback MIME".to_owned(),
            text_body: "Body".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![plume_core::OutboxAttachmentRef {
                upload_id: "att-1".to_owned(),
                filename: "blob.bin".to_owned(),
                content_type: "invalid///mime;type".to_owned(),
                path: tmp_path.display().to_string(),
            }],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: None,
        };

        let msg = sender.build_message(&req).unwrap();
        let raw = String::from_utf8(msg.formatted()).unwrap();
        assert!(raw.contains("Content-Type: application/octet-stream"));
        assert!(raw.contains("filename=\"blob.bin\""));
        let _ = std::fs::remove_file(&tmp_path);
    }

    #[tokio::test]
    async fn smtp_timeout_constant_and_transport_builders_preserve_modes() {
        assert_eq!(SMTP_SEND_TIMEOUT, std::time::Duration::from_secs(30));

        for (tls, starttls, use_xoauth2) in [
            (true, false, false),
            (false, true, false),
            (false, true, true),
            (false, false, false),
        ] {
            let account = AccountConfig {
                id: AccountId::new("work"),
                display_name: "Work".to_owned(),
                email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
                color: AccountColor::Blue,
                protocol: AccountProtocol::ImapSmtp,
                enabled: true,
                proxy: None,
                sync_on_start: true,
                imap: None,
                smtp: Some(plume_core::SmtpConfig {
                    host: "smtp.example.com".to_owned(),
                    port: if tls { 465 } else { 587 },
                    tls,
                    starttls,
                    username: Some("alice@example.com".to_owned()),
                    use_xoauth2,
                }),
                jmap_session_url: None,
                oauth: None,
                secret: None,
                signature: None,
            };
            let sender = SmtpSender::new(account, SecretValue::new("secret"));
            assert!(
                sender
                    .build_transport_with_timeout(SMTP_SEND_TIMEOUT)
                    .is_ok()
            );
        }
    }

    #[tokio::test]
    async fn smtp_transport_times_out_against_stalled_server() {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let _server = tokio::spawn(async move {
            let (_sock, _) = listener.accept().await.unwrap();
            tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        });

        let account = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: None,
            smtp: Some(plume_core::SmtpConfig {
                host: "127.0.0.1".to_owned(),
                port: addr.port(),
                tls: false,
                starttls: false,
                username: None,
                use_xoauth2: false,
            }),
            jmap_session_url: None,
            oauth: None,
            secret: None,
            signature: None,
        };
        let sender = SmtpSender::new(account, SecretValue::new("secret"));
        let req = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "k-timeout".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Timeout test".to_owned(),
            text_body: "Hello".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![],
            undo_window_secs: None,
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: None,
        };
        let started = std::time::Instant::now();
        let err = sender
            .send_message_with_timeout(&req, std::time::Duration::from_millis(20))
            .await
            .expect_err("stalled SMTP server must time out");
        assert!(
            matches!(err, CoreError::Network(ref msg) if msg.contains("timed out")),
            "expected CoreError::Network timeout, got {err:?}"
        );
        assert!(
            started.elapsed() < std::time::Duration::from_secs(2),
            "SMTP send took too long to time out: {:?}, err={err}",
            started.elapsed()
        );
    }

    #[test]
    fn build_message_emits_rfc3834_headers_and_rejects_crlf() {
        let account = AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Alice".to_owned()), "alice@example.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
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
        let sender = SmtpSender::new(account, SecretValue::new("secret"));
        let mut req = SendRequest {
            account_id: AccountId::new("work"),
            idempotency_key: "k-ooo".to_owned(),
            to: vec![EmailAddress::new(None, "bob@example.com")],
            cc: vec![],
            bcc: vec![],
            subject: "Out of Office: Hi".to_owned(),
            text_body: "Back Monday.".to_owned(),
            html_body: None,
            in_reply_to: None,
            references: vec![],
            attachments: vec![],
            undo_window_secs: Some(0),
            send_at_ts: None,
            follow_up_after_secs: None,
            draft_uid: None,
            auto_submitted: Some("auto-replied".to_owned()),
        };
        let raw = String::from_utf8(sender.build_message(&req).unwrap().formatted()).unwrap();
        assert!(raw.contains("Auto-Submitted: auto-replied"), "raw:\n{raw}");
        assert!(raw.contains("X-Auto-Response-Suppress: All"), "raw:\n{raw}");
        assert!(raw.contains("Precedence: auto_reply"), "raw:\n{raw}");

        req.auto_submitted = Some("auto-replied\r\nBcc: evil@attacker.com".to_owned());
        let raw_bad = String::from_utf8(sender.build_message(&req).unwrap().formatted()).unwrap();
        assert!(!raw_bad.contains("Auto-Submitted:"), "raw:\n{raw_bad}");
        assert!(
            !raw_bad.contains("X-Auto-Response-Suppress:"),
            "raw:\n{raw_bad}"
        );
        assert!(!raw_bad.contains("evil@attacker.com"), "raw:\n{raw_bad}");
    }
}
