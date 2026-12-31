use plume_core::OutboxAttachmentRef;
use plume_protocol::AttachmentUploadResult;
use std::path::{Path, PathBuf};

/// Strict 25 MB decoded payload cap for single uploads and combined per-message attachments.
pub const MAX_ATTACHMENT_BYTES: usize = 25 * 1024 * 1024;

/// Maximum accepted base64 string length (generous upper bound above ceil(25 MiB / 3) * 4 + whitespace).
pub const MAX_ATTACHMENT_BASE64_BYTES: usize = 36 * 1024 * 1024;

#[derive(Debug)]
pub enum AttachmentStoreError {
    TooLarge(String),
    Io(String),
}

/// Sanitize a client-provided attachment filename:
/// - strips Unix/Windows directory components
/// - strips CR, LF, NUL, quotes (`"`), and all control characters
/// - prevents empty / `.` / `..` filenames
/// - defaults to `"attachment.bin"`
pub fn sanitize_attachment_filename(raw: &str) -> String {
    let base = raw
        .rsplit(['/', '\\'])
        .find(|seg| !seg.trim().is_empty())
        .unwrap_or("");
    let cleaned: String = base
        .chars()
        .filter(|c| !c.is_control() && *c != '/' && *c != '\\' && *c != '\0' && *c != '"')
        .collect();
    let trimmed = cleaned.trim();
    if trimmed.is_empty() || trimmed == "." || trimmed == ".." || trimmed.chars().all(|c| c == '.')
    {
        return "attachment.bin".to_owned();
    }
    trimmed.chars().take(255).collect()
}

/// Sanitize a MIME content type header value:
/// extracts only the `<type>/<subtype>` before `;`, trims & lowercases,
/// validates strict ASCII MIME token characters (`[A-Za-z0-9!#$&^_.+-]`),
/// and falls back to `"application/octet-stream"`.
pub fn sanitize_content_type(raw: Option<&str>) -> String {
    let Some(val) = raw else {
        return "application/octet-stream".to_owned();
    };
    let main = val
        .split(';')
        .next()
        .unwrap_or("")
        .trim()
        .to_ascii_lowercase();
    let is_token = |s: &str| {
        !s.is_empty()
            && s.len() <= 127
            && s.bytes().all(|b| {
                b.is_ascii_alphanumeric()
                    || matches!(
                        b,
                        b'!' | b'#' | b'$' | b'&' | b'^' | b'_' | b'.' | b'+' | b'-'
                    )
            })
    };
    if let Some((ty, sub)) = main.split_once('/')
        && !sub.contains('/')
        && is_token(ty)
        && is_token(sub)
    {
        format!("{ty}/{sub}")
    } else {
        "application/octet-stream".to_owned()
    }
}

/// Strictly validate an attachment `upload_id`:
/// only ASCII alphanumeric, `-`, or `_` (no `.`, `/`, `\`, whitespace, or empty strings).
pub fn validate_upload_id(upload_id: &str) -> Result<&str, String> {
    if upload_id.is_empty() || upload_id.len() > 128 {
        return Err("invalid upload_id length".to_owned());
    }
    if !upload_id
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
    {
        return Err(format!("invalid upload_id '{upload_id}'"));
    }
    Ok(upload_id)
}

/// Resolve an existing regular file strictly inside `uploads_dir` for `upload_id`.
/// Rejects path traversal, symlinks escaping `uploads_dir`, non-regular files, and missing files.
pub fn resolve_existing_upload_path(
    uploads_dir: &Path,
    upload_id: &str,
) -> Result<PathBuf, String> {
    let id = validate_upload_id(upload_id)?;
    let canon_dir = std::fs::canonicalize(uploads_dir)
        .map_err(|e| format!("uploads directory unavailable: {e}"))?;
    let candidate = canon_dir.join(id);
    let sym_meta = std::fs::symlink_metadata(&candidate)
        .map_err(|_| format!("uploaded attachment '{id}' not found"))?;
    if !sym_meta.file_type().is_file() {
        return Err(format!("uploaded attachment '{id}' is not a regular file"));
    }
    let canon_file = std::fs::canonicalize(&candidate)
        .map_err(|e| format!("cannot resolve attachment '{id}': {e}"))?;
    if canon_file.parent() != Some(canon_dir.as_path()) || !canon_file.starts_with(&canon_dir) {
        return Err(format!(
            "uploaded attachment '{id}' escapes uploads directory"
        ));
    }
    Ok(canon_file)
}

/// Persist raw attachment bytes under a freshly generated UUID inside `uploads_dir`.
pub fn store_uploaded_attachment(
    uploads_dir: &Path,
    raw_filename: &str,
    raw_content_type: Option<&str>,
    bytes: &[u8],
) -> Result<AttachmentUploadResult, AttachmentStoreError> {
    if bytes.len() > MAX_ATTACHMENT_BYTES {
        return Err(AttachmentStoreError::TooLarge(
            "attachment exceeds 25 MB limit".to_owned(),
        ));
    }
    std::fs::create_dir_all(uploads_dir)
        .map_err(|e| AttachmentStoreError::Io(format!("create uploads dir: {e}")))?;

    let upload_id = uuid::Uuid::new_v4().to_string();
    let filename = sanitize_attachment_filename(raw_filename);
    let content_type = sanitize_content_type(raw_content_type);
    let path = uploads_dir.join(&upload_id);
    std::fs::write(&path, bytes)
        .map_err(|e| AttachmentStoreError::Io(format!("write uploaded attachment: {e}")))?;

    Ok(AttachmentUploadResult {
        upload_id,
        filename,
        content_type,
        size_bytes: bytes.len() as u64,
        path: path.display().to_string(),
    })
}

/// Delete a validated uploaded attachment file inside `uploads_dir`.
/// Returns `Ok(true)` if removed, `Ok(false)` if already absent, `Err` if `upload_id` is invalid
/// or points to a non-regular file / symlink escape.
pub fn delete_uploaded_attachment(uploads_dir: &Path, upload_id: &str) -> Result<bool, String> {
    let id = validate_upload_id(upload_id)?;
    let Ok(canon_dir) = std::fs::canonicalize(uploads_dir) else {
        return Ok(false);
    };
    let candidate = canon_dir.join(id);
    let sym_meta = match std::fs::symlink_metadata(&candidate) {
        Ok(m) => m,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(false),
        Err(e) => return Err(format!("stat attachment '{id}': {e}")),
    };
    if !sym_meta.file_type().is_file() {
        return Err(format!("attachment '{id}' is not a regular file"));
    }
    let canon_file = std::fs::canonicalize(&candidate)
        .map_err(|e| format!("cannot resolve attachment '{id}': {e}"))?;
    if canon_file.parent() != Some(canon_dir.as_path()) || !canon_file.starts_with(&canon_dir) {
        return Err(format!("attachment '{id}' escapes uploads directory"));
    }
    match std::fs::remove_file(&canon_file) {
        Ok(()) => Ok(true),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(false),
        Err(e) => Err(format!("delete attachment '{id}': {e}")),
    }
}

/// Authoritatively validate and rewrite `OutboxAttachmentRef`s on `send.enqueue`.
/// Client-supplied `att.path` is completely ignored and replaced with the canonical
/// path strictly inside `uploads_dir`. Combined size must stay <= 25 MB.
pub fn validate_and_resolve_send_attachments(
    uploads_dir: &Path,
    attachments: &mut [OutboxAttachmentRef],
) -> Result<(), String> {
    let mut total_bytes: u64 = 0;
    for att in attachments.iter_mut() {
        let resolved = resolve_existing_upload_path(uploads_dir, &att.upload_id)?;
        let meta = std::fs::metadata(&resolved)
            .map_err(|e| format!("stat attachment '{}': {e}", att.upload_id))?;
        if !meta.is_file() {
            return Err(format!(
                "attachment '{}' is not a regular file",
                att.upload_id
            ));
        }
        total_bytes = total_bytes.saturating_add(meta.len());
        if total_bytes > MAX_ATTACHMENT_BYTES as u64 {
            return Err("total attachments exceed 25 MB limit".to_owned());
        }
        att.path = resolved.display().to_string();
        att.filename = sanitize_attachment_filename(&att.filename);
        att.content_type = sanitize_content_type(Some(&att.content_type));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sanitize_content_type_strips_parameters_and_rejects_non_ascii() {
        assert_eq!(
            sanitize_content_type(Some("application/pdf; name=\"spoof.exe\"")),
            "application/pdf"
        );
        assert_eq!(
            sanitize_content_type(Some("text/plain; 中文")),
            "text/plain"
        );
        assert_eq!(
            sanitize_content_type(Some("bad/类型")),
            "application/octet-stream"
        );
        assert_eq!(
            sanitize_content_type(Some("multipart/mixed; boundary=FAKE")),
            "multipart/mixed"
        );
        assert_eq!(
            sanitize_content_type(Some("IMAGE/SVG+XML")),
            "image/svg+xml"
        );
        assert_eq!(
            sanitize_content_type(Some("not-a-mime-type")),
            "application/octet-stream"
        );
        assert_eq!(
            sanitize_content_type(Some("text/plain/extra")),
            "application/octet-stream"
        );
        assert_eq!(sanitize_content_type(None), "application/octet-stream");
    }

    #[test]
    fn sanitize_attachment_filename_strips_quotes_and_traversal() {
        assert_eq!(
            sanitize_attachment_filename("report\"injected.pdf"),
            "reportinjected.pdf"
        );
        assert_eq!(sanitize_attachment_filename("\"\""), "attachment.bin");
        assert_eq!(
            sanitize_attachment_filename("../../evil/\"a\"b\r\n.txt"),
            "ab.txt"
        );
    }
}
