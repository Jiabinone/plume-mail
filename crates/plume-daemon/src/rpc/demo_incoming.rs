use super::emit_counts;
use crate::DaemonState;
use plume_core::{FolderPath, MessageId};
use plume_protocol::{DaemonEvent, ERR_INTERNAL, ERR_INVALID_PARAMS, ERR_NOT_FOUND, RpcResponse};
use plume_store::UpsertMessageInput;
use serde_json::{Value, json};
use std::sync::Arc;
use std::sync::atomic::Ordering;

pub(super) async fn handle_demo_simulate_incoming(
    state: &Arc<DaemonState>,
    id: String,
    params: Value,
) -> RpcResponse {
    if !state.config.demo_mode {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "demo.simulate_incoming is only available in --demo mode",
        );
    }

    #[derive(serde::Deserialize)]
    struct Params {
        account_id: Option<String>,
        from_name: Option<String>,
        from_address: String,
        subject: String,
        body: String,
        #[serde(default)]
        thread_id: Option<String>,
    }

    let p: Params = match serde_json::from_value(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e.to_string()),
    };

    let account_id = if let Some(aid) = p.account_id {
        plume_core::AccountId::new(aid)
    } else {
        let accts = state.store.list_account_infos().await.unwrap_or_default();
        match accts.first() {
            Some(a) => a.id.clone(),
            None => return RpcResponse::err(id, ERR_NOT_FOUND, "no demo account found"),
        }
    };

    static NEXT_DEMO_SIM_UID: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(1);

    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    let seq = NEXT_DEMO_SIM_UID.fetch_add(1, Ordering::Relaxed);
    let uid_num = (((now as u64) % 100_000) as u32) + 50_000 + seq;
    let folder = FolderPath::new("INBOX");
    let msg_id = MessageId::new(format!("{}:{}:{}", account_id, folder, uid_num));
    let existed_before = state
        .store
        .message_exists(msg_id.clone())
        .await
        .unwrap_or(false);
    let thread_id = p
        .thread_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| msg_id.0.clone());
    let thread_muted = state
        .store
        .is_thread_muted(thread_id.clone())
        .await
        .unwrap_or(false);
    let from = plume_core::EmailAddress {
        name: p.from_name.clone(),
        address: p.from_address.clone(),
    };
    let otp = plume_core::extract_verification_code_rich(&plume_core::OtpExtractionInput {
        from_addr: &from.address,
        from_name: from.name.as_deref(),
        subject: &p.subject,
        text_body: &p.body,
        html_body: None,
    })
    .extracted;
    let otp_code = otp.as_ref().map(|o| o.code.clone());
    let otp_service = otp.as_ref().and_then(|o| o.service.clone());
    let needs_reply = plume_core::should_mark_needs_reply(&plume_core::NeedsReplyInput {
        is_inbox: true,
        is_read: thread_muted,
        has_otp: otp.is_some(),
        is_automated_header: false,
        from_addr: &from.address,
        from_name: from.name.as_deref(),
        own_account_addr: Some("jiabin@gmail.com"),
        subject: &p.subject,
        text_body: &p.body,
        html_body: None,
        in_reply_to: None,
        to_count: 1,
    });
    let snippet: String = p
        .body
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(140)
        .collect();

    let triage = plume_core::classify_message(&plume_core::TriageInput {
        has_otp: otp_code.is_some(),
        is_automated_header: false,
        has_list_unsubscribe: false,
        from_addr: &from.address,
        from_name: from.name.as_deref(),
        own_account_addr: Some("jiabin@gmail.com"),
        subject: &p.subject,
        text_body: &p.body,
        html_body: None,
        in_reply_to: None,
        to_count: 1,
    });

    let mut summary = plume_core::MessageSummary {
        id: msg_id.clone(),
        account_id: account_id.clone(),
        folder_path: folder.clone(),
        uid: plume_core::MessageUid(uid_num),
        message_id_header: Some(format!("<demo-{now}-{seq}@plume.local>")),
        thread_id: thread_id.clone(),
        subject: p.subject.clone(),
        from: from.clone(),
        to: vec![plume_core::EmailAddress::new(None, "jiabin@gmail.com")],
        date_ts: now,
        snippet: snippet.clone(),
        is_read: thread_muted,
        is_starred: false,
        is_draft: false,
        has_attachments: false,
        needs_reply,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.clone(),
        otp_service: otp_service.clone(),
        category: triage.category,
        category_source: "rule".to_owned(),
        unsubscribe_url: None,
        unsubscribe_mailto: None,
        unsubscribe_one_click: false,
        is_vip: false,
        is_pinned: false,
        is_muted: thread_muted,
        labels: Vec::new(),
    };

    let input = UpsertMessageInput {
        id: msg_id.clone(),
        account_id: account_id.clone(),
        folder_path: folder,
        uid: plume_core::MessageUid(uid_num),
        message_id_header: summary.message_id_header.clone(),
        thread_id,
        in_reply_to: None,
        references: Vec::new(),
        subject: p.subject.clone(),
        from_name: p.from_name,
        from_addr: p.from_address,
        to: summary.to.clone(),
        cc: Vec::new(),
        date_ts: now,
        snippet,
        text_body: p.body,
        html_body: None,
        attachments: Vec::new(),
        is_read: thread_muted,
        is_starred: false,
        is_draft: false,
        needs_reply,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: otp_code.clone(),
        otp_service: otp_service.clone(),
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 1024,
    };

    if let Err(e) = state.store.upsert_message(input).await {
        return RpcResponse::err(id, ERR_INTERNAL, e.to_string());
    }

    let mut suppress_new_message = thread_muted;
    if !existed_before {
        match state
            .store
            .apply_enabled_rules_to_message(msg_id.clone(), now)
            .await
        {
            Ok(res) if !res.matched_rule_ids.is_empty() => {
                let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                    message_id: msg_id.clone(),
                    account_id: account_id.clone(),
                });
                if res.marked_read || res.archived_or_moved {
                    suppress_new_message = true;
                }
            }
            Ok(_) => {}
            Err(err) => {
                tracing::warn!(
                    account = %account_id,
                    message_id = %msg_id,
                    error = %err,
                    "failed to evaluate mail rules on simulated incoming message"
                );
            }
        }
        if let Ok(refreshed) = state.store.get_message_summary(msg_id.clone()).await {
            summary = refreshed;
        }
    }

    if let Some(code) = otp_code.clone() {
        let _ = state.events_tx.send(DaemonEvent::VerificationCodeDetected {
            record: plume_core::OtpRecord {
                message_id: msg_id.clone(),
                account_id: account_id.clone(),
                code,
                service: otp_service,
                from,
                subject: p.subject,
                date_ts: now,
            },
        });
    }

    if !suppress_new_message {
        let _ = state.events_tx.send(DaemonEvent::NewMessage {
            message: Box::new(summary.clone()),
        });
    }
    emit_counts(state).await;

    RpcResponse::ok(
        id,
        json!({
            "message_id": msg_id.0,
            "otp_code": otp_code,
        }),
    )
}
