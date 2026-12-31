use crate::{AccountId, MessageId};
use serde::{Deserialize, Serialize};
use std::fmt;

/// High-level category assigned to an email attachment for hub filtering.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AttachmentCategory {
    /// Virtual filter matching all non-inline attachments.
    All,
    /// PDFs, invoices, receipts, and billing statements.
    PdfInvoice,
    /// Raster and vector images.
    Images,
    /// Office documents, spreadsheets, slides, and plain-text files.
    Documents,
    /// Compressed archives and disk images.
    Archives,
    /// Any attachment that does not match a more specific category.
    #[default]
    Other,
}

impl AttachmentCategory {
    /// Returns the canonical snake_case identifier for this category.
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::All => "all",
            Self::PdfInvoice => "pdf_invoice",
            Self::Images => "images",
            Self::Documents => "documents",
            Self::Archives => "archives",
            Self::Other => "other",
        }
    }

    /// Parses a category name or common alias case-insensitively.
    pub fn parse_loose(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "all" => Some(Self::All),
            "pdf_invoice" | "pdf-invoice" | "pdf" | "invoice" | "invoices" | "receipt"
            | "receipts" => Some(Self::PdfInvoice),
            "images" | "image" | "img" | "photo" | "photos" => Some(Self::Images),
            "documents" | "document" | "doc" | "docs" => Some(Self::Documents),
            "archives" | "archive" | "zip" => Some(Self::Archives),
            "other" | "others" => Some(Self::Other),
            _ => None,
        }
    }
}

impl fmt::Display for AttachmentCategory {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Denormalized attachment index entry returned by the Attachments & Receipts Hub.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct IndexedAttachmentItem {
    /// Originating message identifier.
    pub message_id: MessageId,
    /// Originating account identifier.
    pub account_id: AccountId,
    /// MIME part identifier within the originating message.
    pub part_id: String,
    /// Attachment filename as presented to the user.
    pub filename: String,
    /// MIME content type of the attachment.
    pub content_type: String,
    /// Attachment size in bytes.
    pub size_bytes: u64,
    /// Deterministic category assigned by [`classify_attachment`].
    pub category: AttachmentCategory,
    /// Whether the MIME part is an inline CID asset.
    pub is_inline: bool,
    /// Optional display name of the originating message sender.
    pub sender_name: Option<String>,
    /// Email address of the originating message sender.
    pub sender_addr: String,
    /// Subject line of the originating message.
    pub subject: String,
    /// Originating message timestamp (Unix seconds).
    pub message_date_ts: i64,
}

/// Returns `true` when a MIME part represents hidden protocol metadata (such as
/// Gmail's `text/vnd.google.email-reaction+json` emoji reaction payload or unnamed
/// delivery/disposition status reports) rather than a user-facing file attachment.
pub fn is_non_user_attachment(content_type: &str, has_explicit_filename: bool) -> bool {
    let mime = normalize_mime(content_type);
    if matches!(
        mime.as_str(),
        "text/vnd.google.email-reaction+json" | "application/vnd.google.email-reaction+json"
    ) {
        return true;
    }
    if !has_explicit_filename
        && matches!(
            mime.as_str(),
            "message/delivery-status"
                | "message/disposition-notification"
                | "message/feedback-report"
                | "text/rfc822-headers"
        )
    {
        return true;
    }
    false
}

/// Convenience predicate for an already-constructed [`AttachmentMeta`].
/// Treats synthetic fallback names (`attachment.bin` / empty) as lacking an explicit filename.
pub fn is_non_user_attachment_meta(filename: &str, content_type: &str) -> bool {
    let trimmed = filename.trim();
    let has_explicit = !trimmed.is_empty() && !trimmed.eq_ignore_ascii_case("attachment.bin");
    is_non_user_attachment(content_type, has_explicit)
}

/// Deterministically classifies an attachment using its filename, MIME content type,
/// and originating email subject.
pub fn classify_attachment(
    filename: &str,
    content_type: &str,
    subject: &str,
) -> AttachmentCategory {
    let mime = normalize_mime(content_type);
    let ext = file_extension(filename);

    if mime == "application/pdf" || ext == "pdf" {
        return AttachmentCategory::PdfInvoice;
    }

    if is_image(&mime, &ext) {
        if has_billing_hint(filename) {
            return AttachmentCategory::PdfInvoice;
        }
        return AttachmentCategory::Images;
    }

    if is_archive(&mime, &ext) {
        return AttachmentCategory::Archives;
    }

    if is_document(&mime, &ext) {
        if has_billing_hint(filename) || has_billing_hint(subject) {
            return AttachmentCategory::PdfInvoice;
        }
        return AttachmentCategory::Documents;
    }

    AttachmentCategory::Other
}

fn normalize_mime(content_type: &str) -> String {
    content_type
        .split(';')
        .next()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase()
}

fn file_extension(filename: &str) -> String {
    let trimmed = filename.trim();
    match trimmed.rsplit_once('.') {
        Some((stem, ext)) if !stem.is_empty() && !ext.is_empty() => ext.to_ascii_lowercase(),
        _ => String::new(),
    }
}

fn has_billing_hint(text: &str) -> bool {
    const ASCII_HINTS: &[&str] = &[
        "invoice",
        "receipt",
        "bill",
        "billing",
        "statement",
        "tax",
        "reimbursement",
    ];
    const CJK_HINTS: &[&str] = &["发票", "账单", "收据", "报销", "行程单"];

    let lower = text.to_lowercase();
    ASCII_HINTS
        .iter()
        .any(|hint| contains_ascii_word(&lower, hint))
        || CJK_HINTS.iter().any(|hint| lower.contains(hint))
}

fn contains_ascii_word(haystack: &str, needle: &str) -> bool {
    let bytes = haystack.as_bytes();
    let needle_len = needle.len();
    let mut search_from = 0;

    while let Some(rel) = haystack[search_from..].find(needle) {
        let start = search_from + rel;
        let end = start + needle_len;
        let before_ok = start == 0 || !bytes[start - 1].is_ascii_alphanumeric();
        let after_ok = end == bytes.len() || !bytes[end].is_ascii_alphanumeric();
        if before_ok && after_ok {
            return true;
        }
        search_from = start + 1;
        while search_from < bytes.len() && !haystack.is_char_boundary(search_from) {
            search_from += 1;
        }
    }
    false
}

fn is_image(mime: &str, ext: &str) -> bool {
    mime.starts_with("image/")
        || matches!(
            ext,
            "png"
                | "jpg"
                | "jpeg"
                | "gif"
                | "webp"
                | "heic"
                | "heif"
                | "svg"
                | "bmp"
                | "tif"
                | "tiff"
        )
}

fn is_archive(mime: &str, ext: &str) -> bool {
    matches!(
        ext,
        "zip" | "tar" | "gz" | "tgz" | "bz2" | "xz" | "7z" | "rar" | "dmg"
    ) || matches!(
        mime,
        "application/zip"
            | "application/x-zip-compressed"
            | "application/x-tar"
            | "application/gzip"
            | "application/x-gzip"
            | "application/x-bzip2"
            | "application/x-xz"
            | "application/x-7z-compressed"
            | "application/vnd.rar"
            | "application/x-rar-compressed"
            | "application/x-apple-diskimage"
    )
}

fn is_document(mime: &str, ext: &str) -> bool {
    mime.starts_with("text/")
        || mime.starts_with("application/vnd.openxmlformats-officedocument.")
        || mime.starts_with("application/vnd.oasis.opendocument.")
        || matches!(
            mime,
            "application/msword"
                | "application/vnd.ms-excel"
                | "application/vnd.ms-powerpoint"
                | "application/rtf"
                | "application/json"
                | "application/xml"
        )
        || matches!(
            ext,
            "doc"
                | "docx"
                | "xls"
                | "xlsx"
                | "ppt"
                | "pptx"
                | "txt"
                | "md"
                | "csv"
                | "rtf"
                | "pages"
                | "numbers"
                | "key"
                | "odt"
                | "ods"
                | "odp"
                | "json"
                | "xml"
        )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn category_serde_default_and_parse_loose() {
        assert_eq!(AttachmentCategory::default(), AttachmentCategory::Other);
        for (cat, expected) in [
            (AttachmentCategory::All, "\"all\""),
            (AttachmentCategory::PdfInvoice, "\"pdf_invoice\""),
            (AttachmentCategory::Images, "\"images\""),
            (AttachmentCategory::Documents, "\"documents\""),
            (AttachmentCategory::Archives, "\"archives\""),
            (AttachmentCategory::Other, "\"other\""),
        ] {
            assert_eq!(serde_json::to_string(&cat).unwrap(), expected);
            assert_eq!(
                serde_json::from_str::<AttachmentCategory>(expected).unwrap(),
                cat
            );
            assert_eq!(AttachmentCategory::parse_loose(cat.as_str()), Some(cat));
        }

        assert_eq!(
            AttachmentCategory::parse_loose("PDF"),
            Some(AttachmentCategory::PdfInvoice)
        );
        assert_eq!(
            AttachmentCategory::parse_loose("receipts"),
            Some(AttachmentCategory::PdfInvoice)
        );
        assert_eq!(
            AttachmentCategory::parse_loose("image"),
            Some(AttachmentCategory::Images)
        );
        assert_eq!(
            AttachmentCategory::parse_loose("docs"),
            Some(AttachmentCategory::Documents)
        );
        assert_eq!(
            AttachmentCategory::parse_loose("archive"),
            Some(AttachmentCategory::Archives)
        );
        assert_eq!(AttachmentCategory::parse_loose("unknown_xyz"), None);
    }

    #[test]
    fn classifies_pdfs_and_billing_documents_as_pdf_invoice() {
        assert_eq!(
            classify_attachment("handbook.pdf", "application/pdf", "Welcome"),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment("report.PDF", "application/octet-stream", "Q1"),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment("scan", "application/pdf; name=\"scan\"", "File"),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment(
                "2026-04-invoice.xlsx",
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "Monthly summary"
            ),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment("details.csv", "text/csv", "电子发票与报销单"),
            AttachmentCategory::PdfInvoice
        );
    }

    #[test]
    fn classifies_images_and_receipt_images() {
        assert_eq!(
            classify_attachment("hero.png", "image/png", "Design review"),
            AttachmentCategory::Images
        );
        assert_eq!(
            classify_attachment("photo.HEIC", "application/octet-stream", "Trip"),
            AttachmentCategory::Images
        );
        assert_eq!(
            classify_attachment("logo.svg", "image/svg+xml", "Brand"),
            AttachmentCategory::Images
        );
        // Image whose subject mentions invoice stays Images unless filename itself indicates receipt/invoice
        assert_eq!(
            classify_attachment("banner.jpg", "image/jpeg", "Your invoice is ready"),
            AttachmentCategory::Images
        );
        // Image whose filename explicitly denotes a receipt/invoice classifies as PdfInvoice
        assert_eq!(
            classify_attachment("uber_receipt_apr.png", "image/png", "Ride"),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment("打车发票.jpg", "image/jpeg", "报销"),
            AttachmentCategory::PdfInvoice
        );
    }

    #[test]
    fn classifies_documents_archives_and_other() {
        assert_eq!(
            classify_attachment(
                "spec.docx",
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                "Spec"
            ),
            AttachmentCategory::Documents
        );
        assert_eq!(
            classify_attachment("notes.md", "text/markdown; charset=utf-8", "Notes"),
            AttachmentCategory::Documents
        );
        assert_eq!(
            classify_attachment("release.tar.gz", "application/gzip", "v1.2"),
            AttachmentCategory::Archives
        );
        assert_eq!(
            classify_attachment("PlumeMail.dmg", "application/octet-stream", "Build"),
            AttachmentCategory::Archives
        );
        assert_eq!(
            classify_attachment("bundle.zip", "application/zip", "Assets"),
            AttachmentCategory::Archives
        );
        assert_eq!(
            classify_attachment("firmware.bin", "application/octet-stream", "Update"),
            AttachmentCategory::Other
        );
    }

    #[test]
    fn ascii_billing_hints_respect_word_boundaries_and_cjk_substrings() {
        // Substring collisions inside longer ASCII words must NOT misclassify
        assert_eq!(
            classify_attachment("billboard.png", "image/png", "Marketing campaign"),
            AttachmentCategory::Images
        );
        assert_eq!(
            classify_attachment("notes.md", "text/markdown", "10 billion rows benchmark"),
            AttachmentCategory::Documents
        );
        assert_eq!(
            classify_attachment("syntax_guide.md", "text/markdown", "Rust syntax notes"),
            AttachmentCategory::Documents
        );

        // Standalone ASCII billing words (bounded by start/end/punctuation/non-ASCII) match
        assert_eq!(
            classify_attachment("tax-2026.csv", "text/csv", "Annual filing"),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment(
                "Q4_billing_summary.xlsx",
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "Summary"
            ),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment(
                "reimbursement_form.docx",
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                "Travel"
            ),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment("billboard_bill.png", "image/png", "Campaign"),
            AttachmentCategory::PdfInvoice
        );

        // CJK keywords continue matching via substring
        assert_eq!(
            classify_attachment("打车行程单.png", "image/png", "出差"),
            AttachmentCategory::PdfInvoice
        );
        assert_eq!(
            classify_attachment(
                "summary.xlsx",
                "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "本月账单汇总"
            ),
            AttachmentCategory::PdfInvoice
        );
    }

    #[test]
    fn filters_gmail_emoji_reactions_and_unnamed_protocol_parts() {
        assert!(is_non_user_attachment(
            "text/vnd.google.email-reaction+json; charset=utf-8",
            false
        ));
        assert!(is_non_user_attachment(
            "text/vnd.google.email-reaction+json",
            true
        ));
        assert!(is_non_user_attachment_meta(
            "attachment.bin",
            "text/vnd.google.email-reaction+json"
        ));
        assert!(is_non_user_attachment_meta(
            "attachment.bin",
            "message/delivery-status"
        ));
        // Real named files and normal attachments remain visible
        assert!(!is_non_user_attachment_meta(
            "report.txt",
            "message/delivery-status"
        ));
        assert!(!is_non_user_attachment_meta(
            "invoice.pdf",
            "application/pdf"
        ));
        assert!(!is_non_user_attachment_meta("invite.ics", "text/calendar"));
    }
}
