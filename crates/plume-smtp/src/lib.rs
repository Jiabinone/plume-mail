use async_trait::async_trait;
use lettre::{
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor,
    message::{Attachment, Mailbox, MultiPart, SinglePart, header::ContentType},
    transport::smtp::{
        authentication::{Credentials, Mechanism},
        client::{Tls, TlsParameters},
    },
};
use plume_core::{AccountConfig, CoreError, MailSender, Result, SecretValue, SendRequest};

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
        let smtp = self
            .account
            .smtp
            .as_ref()
            .ok_or_else(|| CoreError::Config("missing smtp config".to_owned()))?;
        let message = self.build_message(req)?;
        let raw_bytes = message.formatted();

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
                .credentials(creds);

        if smtp.use_xoauth2 {
            transport_builder = transport_builder.authentication(vec![Mechanism::Xoauth2]);
        }

        let transport = transport_builder.build();
        transport
            .send(message)
            .await
            .map_err(|e| CoreError::Network(format!("smtp send failed: {e}")))?;

        Ok(raw_bytes)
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
            cc: vec![EmailAddress::new(Some("Carol".to_owned()), "carol@example.com")],
            bcc: vec![EmailAddress::new(Some("Audit".to_owned()), "audit@example.com")],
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
        };

        let msg = sender.build_message(&req).unwrap();
        let envelope_to: Vec<String> = msg.envelope().to().iter().map(ToString::to_string).collect();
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
        };

        let msg = sender.build_message(&req).unwrap();
        let raw = String::from_utf8(msg.formatted()).unwrap();
        assert!(raw.contains("Content-Type: application/octet-stream"));
        assert!(raw.contains("filename=\"blob.bin\""));
        let _ = std::fs::remove_file(&tmp_path);
    }
}
