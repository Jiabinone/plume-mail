use super::super::dispatch_rpc;
use crate::{DaemonConfig, DaemonState, ServeMode, Vault, demo};
use plume_core::{
    AccountColor, AccountConfig, AccountId, AccountProtocol, AiAskInboxResult, AttachmentMeta,
    EmailAddress, FolderPath, MessageId, MessageUid,
};
use plume_protocol::{AiAskInboxParams, RpcRequest};
use plume_store::{Store, UpsertMessageInput};
use serde_json::json;
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Instant;
use tokio::sync::{Mutex, broadcast, watch};

async fn make_demo_daemon_state(seed_demo: bool) -> (Arc<DaemonState>, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-rag-filter-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    if seed_demo {
        demo::seed_demo_data(&store).await.unwrap();
    }

    let (events_tx, _) = broadcast::channel(32);
    let (shutdown_tx, _) = watch::channel(false);
    let (sync_config_tx, _) = watch::channel(0u64);
    let state = Arc::new(DaemonState {
        config: DaemonConfig {
            home_dir: dir.clone(),
            mode: ServeMode::Socket,
            socket_path: None,
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        },
        store,
        vault,
        uploads_dir,
        events_tx,
        shutdown_tx,
        sync_config_tx,
        active_account_syncs: Mutex::new(HashSet::new()),
        started_at: Instant::now(),
        api_token: None,
        webhook_secret: None,
        oauth_sessions: Mutex::new(HashMap::new()),
        active_ai_streams: Mutex::new(HashMap::new()),
        label_sync_locks: std::sync::Mutex::new(HashMap::new()),
        offline_queue_lock: Mutex::new(()),
        sync_health: std::sync::Mutex::new(HashMap::new()),
    });
    (state, dir)
}

#[allow(clippy::too_many_arguments)]
fn sample_msg(
    id: &str,
    uid: u32,
    subject: &str,
    from_name: Option<&str>,
    from_addr: &str,
    date_ts: i64,
    attachments: Vec<AttachmentMeta>,
) -> UpsertMessageInput {
    UpsertMessageInput {
        id: MessageId::new(id),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(uid),
        message_id_header: Some(format!("<{id}@acme.test>")),
        thread_id: format!("thread-{id}"),
        in_reply_to: None,
        references: vec![],
        subject: subject.to_owned(),
        from_name: from_name.map(ToOwned::to_owned),
        from_addr: from_addr.to_owned(),
        to: vec![EmailAddress::new(None, "me@acme.test")],
        cc: vec![],
        date_ts,
        snippet: subject.to_owned(),
        text_body: format!("{subject} detailed body"),
        html_body: None,
        attachments,
        is_read: false,
        is_starred: false,
        is_draft: false,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        is_automated: false,
        list_unsubscribe_url: None,
        list_unsubscribe_mailto: None,
        list_unsubscribe_post: false,
        authentication_results: None,
        reply_to: None,
        raw_size: 512,
    }
}

#[test]
fn ai_ask_inbox_params_backward_compatible_and_supports_filter_fields() {
    let min: AiAskInboxParams = serde_json::from_value(json!({
        "question": "What invoices arrived?"
    }))
    .unwrap();
    assert_eq!(min.question, "What invoices arrived?");
    assert!(min.account_id.is_none());
    assert!(min.locale.is_none());
    assert!(min.window_hours.is_none());
    assert!(min.sender.is_none());
    assert!(min.vip_only.is_none());
    assert!(min.has_attachment.is_none());

    let full: AiAskInboxParams = serde_json::from_value(json!({
        "question": "Show VIP invoices",
        "account_id": "work",
        "locale": "en",
        "window_hours": 72,
        "sender": "alice@acme.com",
        "vip_only": true,
        "has_attachment": true
    }))
    .unwrap();
    assert_eq!(full.window_hours, Some(72));
    assert_eq!(full.sender.as_deref(), Some("alice@acme.com"));
    assert_eq!(full.vip_only, Some(true));
    assert_eq!(full.has_attachment, Some(true));
}

#[tokio::test]
async fn ai_ask_inbox_demo_mode_honors_filters_clamps_window_and_handles_empty_scope() {
    let (state, dir) = make_demo_daemon_state(false).await;
    let now = time::OffsetDateTime::now_utc().unix_timestamp();

    state
        .store
        .upsert_account(AccountConfig {
            id: AccountId::new("work"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(Some("Me".to_owned()), "me@acme.test"),
            color: AccountColor::Indigo,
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
        })
        .await
        .unwrap();

    state
        .store
        .set_sender_vip("vip@acme.test".to_owned(), true, now)
        .await
        .unwrap();

    let pdf = AttachmentMeta {
        part_id: "1.1".to_owned(),
        filename: "invoice.pdf".to_owned(),
        content_type: "application/pdf".to_owned(),
        size_bytes: 2048,
        is_inline: false,
        content_id: None,
    };

    // 1. Very recent (10 minutes ago) VIP with attachment
    state
        .store
        .upsert_message(sample_msg(
            "work:INBOX:1",
            1,
            "Fresh VIP Invoice",
            Some("VIP Alice"),
            "vip@acme.test",
            now - 600,
            vec![pdf.clone()],
        ))
        .await
        .unwrap();

    // 2. 2 hours old non-VIP with attachment
    state
        .store
        .upsert_message(sample_msg(
            "work:INBOX:2",
            2,
            "Two hour old Stripe Invoice",
            Some("Stripe"),
            "billing@stripe.com",
            now - 2 * 3600,
            vec![pdf.clone()],
        ))
        .await
        .unwrap();

    // 3. 200 days old (4800h < 8760h) VIP without attachment
    state
        .store
        .upsert_message(sample_msg(
            "work:INBOX:3",
            3,
            "Old VIP Checkin",
            Some("VIP Alice"),
            "vip@acme.test",
            now - 4800 * 3600,
            vec![],
        ))
        .await
        .unwrap();

    // 4. 400 days old (9600h > 8760h) VIP with attachment -> outside max clamp 8760h
    state
        .store
        .upsert_message(sample_msg(
            "work:INBOX:4",
            4,
            "Ancient VIP Invoice",
            Some("VIP Alice"),
            "vip@acme.test",
            now - 9600 * 3600,
            vec![pdf],
        ))
        .await
        .unwrap();

    // A. window_hours = 0 clamps to 1h -> excludes 2h-old Stripe invoice, keeps 10m-old VIP invoice
    let resp_min_clamp = dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            json!({
                "question": "invoice",
                "window_hours": 0,
                "locale": "en"
            }),
        ),
    )
    .await;
    assert!(resp_min_clamp.error.is_none(), "{:?}", resp_min_clamp.error);
    let res_min: AiAskInboxResult = serde_json::from_value(resp_min_clamp.result.unwrap()).unwrap();
    assert_eq!(res_min.retrieved_count, 1);
    assert_eq!(
        res_min.citations[0].message_id,
        MessageId::new("work:INBOX:1")
    );

    // B. window_hours = 99999 clamps to 8760h (1 year) -> includes 4800h message, excludes 9600h message
    let resp_max_clamp = dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            json!({
                "question": "Checkin",
                "window_hours": 99_999,
                "sender": "  vip@acme.test ",
                "locale": "en"
            }),
        ),
    )
    .await;
    let res_max: AiAskInboxResult = serde_json::from_value(resp_max_clamp.result.unwrap()).unwrap();
    let cited_ids: Vec<&str> = res_max
        .citations
        .iter()
        .map(|c| c.message_id.as_str())
        .collect();
    assert!(cited_ids.contains(&"work:INBOX:3"));
    assert!(!cited_ids.contains(&"work:INBOX:4"));

    // C. Combined vip_only + has_attachment + sender excludes non-VIP Stripe and attachment-less Checkin
    let resp_combined = dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            json!({
                "question": "What arrived?",
                "vip_only": true,
                "has_attachment": true,
                "window_hours": 8760,
                "locale": "en"
            }),
        ),
    )
    .await;
    let res_combined: AiAskInboxResult =
        serde_json::from_value(resp_combined.result.unwrap()).unwrap();
    assert_eq!(res_combined.retrieved_count, 1);
    assert_eq!(
        res_combined.citations[0].message_id,
        MessageId::new("work:INBOX:1")
    );

    // D. Empty-scope response when zero messages match (ZH and EN)
    let resp_empty_en = dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            json!({
                "question": "Any invoices?",
                "sender": "nonexistent@acme.test",
                "locale": "en"
            }),
        ),
    )
    .await;
    let empty_en: AiAskInboxResult = serde_json::from_value(resp_empty_en.result.unwrap()).unwrap();
    assert_eq!(empty_en.retrieved_count, 0);
    assert!(empty_en.citations.is_empty());
    assert!(!empty_en.answer.is_empty());

    let resp_empty_zh = dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.ask_inbox",
            json!({
                "question": "有哪些发票？",
                "sender": "billing@stripe.com",
                "vip_only": true,
                "locale": "zh-Hans"
            }),
        ),
    )
    .await;
    let empty_zh: AiAskInboxResult = serde_json::from_value(resp_empty_zh.result.unwrap()).unwrap();
    assert_eq!(empty_zh.retrieved_count, 0);
    assert!(empty_zh.citations.is_empty());
    assert!(empty_zh.answer.contains("未找到"));

    // E. Backward compatibility: omitting all optional fields still works
    let resp_compat = dispatch_rpc(
        &state,
        RpcRequest::new("ai.ask_inbox", json!({ "question": "Stripe Invoice" })),
    )
    .await;
    assert!(resp_compat.error.is_none());
    let compat: AiAskInboxResult = serde_json::from_value(resp_compat.result.unwrap()).unwrap();
    assert!(compat.retrieved_count >= 1);

    let _ = std::fs::remove_dir_all(&dir);
}
