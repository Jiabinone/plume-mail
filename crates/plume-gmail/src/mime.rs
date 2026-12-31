use lettre::message::{Attachment, Mailbox, MultiPart, SinglePart, header::ContentType};
use plume_core::{CoreError, Result, SendRequest};

use crate::GmailBackend;

impl GmailBackend {
    pub(crate) fn build_raw_mime(&self, req: &SendRequest) -> Result<Vec<u8>> {
        let from_mailbox = format_mailbox(
            self.account.email.name.as_deref(),
            &self.account.email.address,
        )?;
        let mut builder = lettre::Message::builder()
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
        // Gmail API `messages.send` relies on the `Bcc:` header in `raw` to deliver to
        // BCC recipients (and strips it server-side before delivering to To/Cc).
        if !req.bcc.is_empty() {
            builder = builder.keep_bcc();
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
                .map_err(|e| CoreError::Protocol(format!("build gmail mime message: {e}")))?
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
                .map_err(|e| CoreError::Protocol(format!("build gmail mime w/ attachments: {e}")))?
        };

        Ok(message.formatted())
    }
}

fn parse_attachment_content_type(raw: &str) -> Result<ContentType> {
    match ContentType::parse(raw) {
        Ok(ct) => Ok(ct),
        Err(_) => ContentType::parse("application/octet-stream")
            .map_err(|e| CoreError::Protocol(format!("parse fallback content type: {e}"))),
    }
}

fn format_mailbox(name: Option<&str>, address: &str) -> Result<Mailbox> {
    let addr = address
        .parse()
        .map_err(|e| CoreError::InvalidArgument(format!("invalid email '{address}': {e}")))?;
    Ok(Mailbox::new(name.map(ToOwned::to_owned), addr))
}

/// Extracts and validates an RFC 822 `Message-ID` token for safe use in a Gmail
/// `rfc822msgid:"..."` search query.
///
/// If both `<` and `>` exist, extracts the substring inside the first `<...>`.
/// Rejects empty values or any whitespace, control character, `"`, `\`, `<`, `>`,
/// `(`, `)`, `{`, or `}` to prevent Gmail search operator injection.
pub(crate) fn sanitize_rfc822_message_id(raw_mid: &str) -> Option<&str> {
    let candidate = if let Some(start) = raw_mid.find('<')
        && let Some(rel_end) = raw_mid[start + 1..].find('>')
    {
        &raw_mid[start + 1..start + 1 + rel_end]
    } else {
        raw_mid.trim()
    };
    if candidate.is_empty()
        || candidate.chars().any(|c| {
            c.is_whitespace()
                || c.is_control()
                || matches!(c, '"' | '\\' | '<' | '>' | '(' | ')' | '{' | '}')
        })
    {
        return None;
    }
    Some(candidate)
}
