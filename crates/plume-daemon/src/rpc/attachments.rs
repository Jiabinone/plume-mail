use super::accounts::{build_backend, resolve_account_secret};
use super::{map_store_err, parse_params, sanitize_cache_path_segment};
use crate::{DaemonState, attachments, demo};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use plume_core::{AttachmentCategory, FolderPath, SecretValue, SpecialUse};
use plume_protocol::{
    AttachmentDeleteParams, AttachmentDeleteResult, AttachmentDownloadParams,
    AttachmentDownloadResult, AttachmentUploadParams, AttachmentsListParams, ERR_INTERNAL,
    ERR_INVALID_PARAMS, RpcResponse,
};
use plume_store::ListAttachmentsQuery;
use serde_json::Value;
use std::sync::Arc;

pub(super) async fn dispatch(
    state: &Arc<DaemonState>,
    id: String,
    method: &str,
    params: Value,
) -> RpcResponse {
    match method {
        "attachments.upload" => {
            let p: AttachmentUploadParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if p.data_base64.len() > attachments::MAX_ATTACHMENT_BASE64_BYTES {
                return RpcResponse::err(id, ERR_INVALID_PARAMS, "attachment exceeds 25 MB limit");
            }
            let decoded = match B64.decode(p.data_base64.trim()) {
                Ok(b) => b,
                Err(e) => {
                    return RpcResponse::err(
                        id,
                        ERR_INVALID_PARAMS,
                        format!("invalid base64 attachment data: {e}"),
                    );
                }
            };
            match attachments::store_uploaded_attachment(
                &state.uploads_dir,
                &p.filename,
                p.content_type.as_deref(),
                &decoded,
            ) {
                Ok(res) => RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null)),
                Err(attachments::AttachmentStoreError::TooLarge(msg)) => {
                    RpcResponse::err(id, ERR_INVALID_PARAMS, msg)
                }
                Err(attachments::AttachmentStoreError::Io(msg)) => {
                    RpcResponse::err(id, ERR_INTERNAL, msg)
                }
            }
        }
        "attachments.delete" => {
            let p: AttachmentDeleteParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            match attachments::delete_uploaded_attachment(&state.uploads_dir, &p.upload_id) {
                Ok(deleted) => RpcResponse::ok(
                    id,
                    serde_json::to_value(AttachmentDeleteResult { deleted }).unwrap_or(Value::Null),
                ),
                Err(e) => RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            }
        }
        "attachments.list" => {
            let p: AttachmentsListParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            let category = match p.category.as_deref() {
                None => None,
                Some(raw) => match AttachmentCategory::parse_loose(raw) {
                    Some(AttachmentCategory::All) => None,
                    Some(cat) => Some(cat),
                    None => {
                        return RpcResponse::err(
                            id,
                            ERR_INVALID_PARAMS,
                            format!("invalid attachment category: {raw}"),
                        );
                    }
                },
            };
            let query = ListAttachmentsQuery {
                category,
                account_id: p.account_id,
                query: p.query,
                limit: p.limit.clamp(1, 200),
                offset: p.offset,
            };
            match state.store.list_attachments(query).await {
                Ok(items) => {
                    RpcResponse::ok(id, serde_json::to_value(items).unwrap_or(Value::Null))
                }
                Err(e) => map_store_err(&id, e),
            }
        }
        "attachments.download" => {
            let p: AttachmentDownloadParams = match parse_params(params) {
                Ok(v) => v,
                Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
            };
            if state.config.demo_mode {
                let (filename, content_type, data) = demo::demo_attachment_bytes(&p.part_id);
                let res = AttachmentDownloadResult {
                    filename,
                    content_type,
                    size_bytes: data.len() as u64,
                    data_base64: B64.encode(&data),
                };
                return RpcResponse::ok(id, serde_json::to_value(res).unwrap_or(Value::Null));
            }
            let detail = match state
                .store
                .get_message_detail(p.message_id, false, true)
                .await
            {
                Ok(d) => d,
                Err(e) => return map_store_err(&id, e),
            };
            let cfg = match state
                .store
                .get_account_config(detail.summary.account_id.clone())
                .await
            {
                Ok(c) => c,
                Err(e) => return map_store_err(&id, e),
            };
            let secret = resolve_account_secret(state, &cfg)
                .await
                .unwrap_or_else(|_| SecretValue::new(""));
            match build_backend(&cfg, secret) {
                Ok(backend) => {
                    let primary_res = backend
                        .fetch_attachment(
                            &detail.summary.folder_path,
                            detail.summary.uid,
                            &p.part_id,
                        )
                        .await;
                    let final_res = match primary_res {
                        Ok(ok) => Ok(ok),
                        Err(plume_core::CoreError::NotFound(_))
                            if detail
                                .summary
                                .message_id_header
                                .as_deref()
                                .is_some_and(|s| !s.trim().is_empty()) =>
                        {
                            let msg_id_hdr =
                                detail.summary.message_id_header.as_deref().unwrap_or("");
                            let folders = state
                                .store
                                .list_folders(Some(detail.summary.account_id.clone()))
                                .await
                                .unwrap_or_default();
                            let mut fallbacks: Vec<FolderPath> = Vec::new();
                            let priority = [
                                SpecialUse::Archive,
                                SpecialUse::All,
                                SpecialUse::Inbox,
                                SpecialUse::Sent,
                            ];
                            for target in priority {
                                for f in folders.iter().filter(|f| f.special_use == target) {
                                    if f.path != detail.summary.folder_path
                                        && !fallbacks.contains(&f.path)
                                    {
                                        fallbacks.push(f.path.clone());
                                    }
                                }
                            }
                            for f in &folders {
                                if f.path != detail.summary.folder_path
                                    && !matches!(
                                        f.special_use,
                                        SpecialUse::Trash | SpecialUse::Junk | SpecialUse::Drafts
                                    )
                                    && !fallbacks.contains(&f.path)
                                {
                                    fallbacks.push(f.path.clone());
                                }
                            }
                            backend
                                .fetch_attachment_by_message_id(
                                    &detail.summary.folder_path,
                                    &fallbacks,
                                    msg_id_hdr,
                                    &p.part_id,
                                )
                                .await
                        }
                        Err(other) => Err(other),
                    };
                    backend.close().await;
                    match final_res {
                        Ok((meta, bytes)) => {
                            let size_bytes = bytes.len() as u64;
                            let data_base64 = B64.encode(&bytes);
                            // Best-effort local attachment cache write off the async worker (never affects metadata)
                            if let Some(safe_account_segment) =
                                sanitize_cache_path_segment(detail.summary.account_id.as_str())
                            {
                                let cache_account_dir =
                                    state.attachment_cache_dir().join(safe_account_segment);
                                let mut h: u64 = 0xcbf29ce484222325;
                                for &b in detail.summary.id.as_str().as_bytes() {
                                    h ^= u64::from(b);
                                    h = h.wrapping_mul(0x100000001b3);
                                }
                                h ^= u64::from(b':');
                                h = h.wrapping_mul(0x100000001b3);
                                for &b in p.part_id.as_bytes() {
                                    h ^= u64::from(b);
                                    h = h.wrapping_mul(0x100000001b3);
                                }
                                let key = format!("{h:016x}.bin");
                                let _ = tokio::task::spawn_blocking(move || {
                                    if std::fs::create_dir_all(&cache_account_dir).is_ok() {
                                        let _ = std::fs::write(cache_account_dir.join(key), &bytes);
                                    }
                                })
                                .await;
                            } else {
                                tracing::warn!(
                                    account_id = %detail.summary.account_id.as_str(),
                                    "skipping attachment cache write due to unsafe account_id path segment"
                                );
                            }
                            RpcResponse::ok(
                                id,
                                serde_json::to_value(AttachmentDownloadResult {
                                    filename: meta.filename,
                                    content_type: meta.content_type,
                                    size_bytes,
                                    data_base64,
                                })
                                .unwrap_or(Value::Null),
                            )
                        }
                        Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
                    }
                }
                Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
            }
        }
        _ => unreachable!("unexpected rpc method routed to submodule: {method}"),
    }
}
