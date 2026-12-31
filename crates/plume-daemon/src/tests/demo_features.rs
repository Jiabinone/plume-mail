use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn messages_read_demo_returns_security_report_for_safe_and_phishing_messages() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-security-demo-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    demo::seed_demo_data(&store).await.unwrap();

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

    // 1. Safe authenticated demo email (gmail:INBOX:101)
    let safe_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.read",
            serde_json::json!({
                "message_id": "gmail:INBOX:101",
                "allow_remote_images": false,
                "mark_read": false
            }),
        ),
    )
    .await;
    assert!(
        safe_resp.error.is_none(),
        "safe read error: {:?}",
        safe_resp.error
    );
    let safe_val = safe_resp.result.unwrap();
    assert_eq!(safe_val["security"]["risk_level"], "none");
    assert_eq!(safe_val["security"]["auth"]["spf"], "pass");
    assert_eq!(safe_val["security"]["auth"]["dkim"], "pass");
    assert_eq!(safe_val["security"]["auth"]["dmarc"], "pass");

    // 2. High-risk phishing demo email (gmail:INBOX:109)
    let phish_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.read",
            serde_json::json!({
                "message_id": "gmail:INBOX:109",
                "allow_remote_images": false,
                "mark_read": false
            }),
        ),
    )
    .await;
    assert!(
        phish_resp.error.is_none(),
        "phishing read error: {:?}",
        phish_resp.error
    );
    let phish_val = phish_resp.result.unwrap();
    let sec = &phish_val["security"];
    assert_eq!(sec["risk_level"], "high");
    assert_eq!(sec["auth"]["spf"], "fail");
    assert_eq!(sec["auth"]["dkim"], "fail");
    assert_eq!(sec["auth"]["dmarc"], "fail");
    assert!(
        sec["mismatched_links"]
            .as_array()
            .is_some_and(|arr| !arr.is_empty()),
        "expected >= 1 mismatched link, got: {sec}"
    );
    assert!(
        sec["blocked_tracker_count"].as_u64().unwrap_or(0) >= 2,
        "expected >= 2 blocked trackers, got: {sec}"
    );
    let signal_kinds: Vec<&str> = sec["signals"]
        .as_array()
        .expect("signals array")
        .iter()
        .filter_map(|s| s["kind"].as_str())
        .collect();
    for expected in [
        "dmarc_fail",
        "display_name_spoof",
        "punycode_or_homograph",
        "mismatched_links",
        "reply_to_mismatch",
    ] {
        assert!(
            signal_kinds.contains(&expected),
            "missing expected signal `{expected}` in {signal_kinds:?}"
        );
    }

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_attachments_list_status_and_download_magic_headers() {
    use base64::{Engine as _, engine::general_purpose::STANDARD as B64};

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-att-hub-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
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

    // 1. status reports smart_counts.attachments == 7 (includes demo invite.ics)
    let status_resp =
        rpc::dispatch_rpc(&state, RpcRequest::new("status", serde_json::json!({}))).await;
    assert!(status_resp.error.is_none());
    let status_val = status_resp.result.unwrap();
    assert_eq!(status_val["smart_counts"]["attachments"], 7);

    // 2. attachments.list returns all 7 demo attachments across gmail & work
    let all_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("attachments.list", serde_json::json!({})),
    )
    .await;
    assert!(all_resp.error.is_none(), "error: {:?}", all_resp.error);
    let all_items: Vec<plume_protocol::IndexedAttachmentItem> =
        serde_json::from_value(all_resp.result.unwrap()).unwrap();
    assert_eq!(all_items.len(), 7);
    assert!(all_items.iter().any(|i| i.account_id.as_str() == "gmail"));
    assert!(all_items.iter().any(|i| i.account_id.as_str() == "work"));

    // 3. Category filters: all, pdf_invoice, images, documents, archives
    for (cat, expected_len) in [
        ("all", 7usize),
        ("pdf_invoice", 2),
        ("images", 1),
        ("documents", 3),
        ("archives", 1),
    ] {
        let resp = rpc::dispatch_rpc(
            &state,
            RpcRequest::new("attachments.list", serde_json::json!({ "category": cat })),
        )
        .await;
        assert!(resp.error.is_none(), "category={cat} err={:?}", resp.error);
        let items: Vec<plume_protocol::IndexedAttachmentItem> =
            serde_json::from_value(resp.result.unwrap()).unwrap();
        assert_eq!(
            items.len(),
            expected_len,
            "unexpected count for category={cat}: {items:?}"
        );
    }

    // 4. Account filter
    let gmail_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.list",
            serde_json::json!({ "account_id": "gmail" }),
        ),
    )
    .await;
    let gmail_items: Vec<plume_protocol::IndexedAttachmentItem> =
        serde_json::from_value(gmail_resp.result.unwrap()).unwrap();
    assert_eq!(gmail_items.len(), 2);
    assert!(gmail_items.iter().all(|i| i.account_id.as_str() == "gmail"));

    // 5. Query filter ("Stripe")
    let stripe_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("attachments.list", serde_json::json!({ "query": "Stripe" })),
    )
    .await;
    let stripe_items: Vec<plume_protocol::IndexedAttachmentItem> =
        serde_json::from_value(stripe_resp.result.unwrap()).unwrap();
    assert!(!stripe_items.is_empty());
    assert!(
        stripe_items
            .iter()
            .any(|i| i.filename == "Stripe-Receipt-2026-12.pdf")
    );
    assert!(
        stripe_items
            .iter()
            .all(|i| i.message_id.as_str() == "gmail:INBOX:110")
    );

    // 6. Invalid category returns ERR_INVALID_PARAMS
    let bad_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.list",
            serde_json::json!({ "category": "bogus_cat" }),
        ),
    )
    .await;
    let err = bad_resp.error.expect("invalid category must fail");
    assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);

    // 7. attachments.download returns genuine valid binary headers for PDF, PNG, ZIP
    let pdf_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.download",
            serde_json::json!({
                "message_id": "gmail:INBOX:110",
                "part_id": "stripe-receipt-pdf"
            }),
        ),
    )
    .await;
    assert!(pdf_resp.error.is_none());
    let pdf_dl: plume_protocol::AttachmentDownloadResult =
        serde_json::from_value(pdf_resp.result.unwrap()).unwrap();
    let pdf_bytes = B64.decode(&pdf_dl.data_base64).unwrap();
    assert!(pdf_bytes.starts_with(b"%PDF-"), "PDF magic header missing");
    assert!(pdf_bytes.ends_with(b"%%EOF\n"), "PDF EOF marker missing");

    let inv_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.download",
            serde_json::json!({
                "message_id": "work:INBOX:203",
                "part_id": "cloudops-invoice-pdf"
            }),
        ),
    )
    .await;
    let inv_dl: plume_protocol::AttachmentDownloadResult =
        serde_json::from_value(inv_resp.result.unwrap()).unwrap();
    let inv_bytes = B64.decode(&inv_dl.data_base64).unwrap();
    assert!(inv_bytes.starts_with(b"%PDF-"));

    let png_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.download",
            serde_json::json!({
                "message_id": "work:INBOX:200",
                "part_id": "icon-png"
            }),
        ),
    )
    .await;
    let png_dl: plume_protocol::AttachmentDownloadResult =
        serde_json::from_value(png_resp.result.unwrap()).unwrap();
    let png_bytes = B64.decode(&png_dl.data_base64).unwrap();
    assert!(
        png_bytes.starts_with(b"\x89PNG\r\n\x1a\n"),
        "PNG signature missing"
    );
    assert!(
        png_bytes.windows(4).any(|w| w == b"IEND"),
        "PNG IEND missing"
    );

    let zip_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "attachments.download",
            serde_json::json!({
                "message_id": "gmail:INBOX:110",
                "part_id": "release-zip"
            }),
        ),
    )
    .await;
    let zip_dl: plume_protocol::AttachmentDownloadResult =
        serde_json::from_value(zip_resp.result.unwrap()).unwrap();
    let zip_bytes = B64.decode(&zip_dl.data_base64).unwrap();
    assert!(
        zip_bytes.starts_with(b"PK\x03\x04"),
        "ZIP local header missing"
    );
    assert!(
        zip_bytes.windows(4).any(|w| w == b"PK\x05\x06"),
        "ZIP EOCD missing"
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_mode_rpc_saved_searches_templates_and_sender_profile() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-new-features-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    // Idempotent re-seed must not duplicate rows
    demo::seed_demo_data(&store).await.unwrap();

    let vault = Vault::open_in_dir(&dir).unwrap();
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

    // 1. Saved searches: seeded 2 demo views, upsert new, delete
    let list_ss = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("saved_searches.list", serde_json::json!({})),
    )
    .await;
    assert!(list_ss.error.is_none());
    let views: Vec<plume_core::SavedSearch> =
        serde_json::from_value(list_ss.result.unwrap()).unwrap();
    assert_eq!(views.len(), 2);
    assert_eq!(views[0].name, "账单与发票");
    assert_eq!(views[0].query, "has:attachment category:updates");
    assert_eq!(views[1].name, "VIP 未读");
    assert_eq!(views[1].query, "is:vip is:unread");

    let upsert_ss = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "saved_searches.upsert",
            serde_json::json!({
                "saved_search": {
                    "id": "",
                    "name": "GitHub Alerts",
                    "query": "from:github.com",
                    "icon": "",
                    "color": "",
                    "position": 5
                }
            }),
        ),
    )
    .await;
    assert!(upsert_ss.error.is_none());
    let created_ss: plume_core::SavedSearch =
        serde_json::from_value(upsert_ss.result.unwrap()).unwrap();
    assert!(!created_ss.id.is_empty());
    assert_eq!(created_ss.icon, "bookmark.fill");
    assert_eq!(created_ss.color, "indigo");

    let del_ss = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "saved_searches.delete",
            serde_json::json!({ "id": created_ss.id }),
        ),
    )
    .await;
    assert!(del_ss.error.is_none());
    assert_eq!(del_ss.result.unwrap()["deleted"], true);

    // 2. Reply templates: seeded 3 demo templates, upsert, record_use, delete
    let list_tpl = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("templates.list", serde_json::json!({})),
    )
    .await;
    assert!(list_tpl.error.is_none());
    let templates: Vec<plume_core::ReplyTemplate> =
        serde_json::from_value(list_tpl.result.unwrap()).unwrap();
    assert_eq!(templates.len(), 3);
    assert!(templates.iter().any(|t| t.shortcut == "ack"));
    assert!(templates.iter().any(|t| t.shortcut == "meet"));
    assert!(templates.iter().any(|t| t.shortcut == "thx"));

    let upsert_tpl = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "templates.upsert",
            serde_json::json!({
                "template": {
                    "id": "",
                    "title": "Follow-up Ping",
                    "shortcut": "/PING",
                    "body": "Hi {{sender_name}}, just checking in on {{subject}}."
                }
            }),
        ),
    )
    .await;
    assert!(upsert_tpl.error.is_none());
    let created_tpl: plume_core::ReplyTemplate =
        serde_json::from_value(upsert_tpl.result.unwrap()).unwrap();
    assert_eq!(created_tpl.shortcut, "ping");
    assert_eq!(created_tpl.usage_count, 0);

    let used_tpl_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "templates.record_use",
            serde_json::json!({ "id": created_tpl.id }),
        ),
    )
    .await;
    assert!(used_tpl_resp.error.is_none());
    let used_tpl: plume_core::ReplyTemplate =
        serde_json::from_value(used_tpl_resp.result.unwrap()).unwrap();
    assert_eq!(used_tpl.usage_count, 1);

    let del_tpl = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "templates.delete",
            serde_json::json!({ "id": created_tpl.id }),
        ),
    )
    .await;
    assert!(del_tpl.error.is_none());
    assert_eq!(del_tpl.result.unwrap()["deleted"], true);

    // 3. Sender profile: 林知遥 (zhiyao.lin@studio.example.com) has 2 demo messages, VIP=true, 3 attachments
    let prof_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "senders.profile",
            serde_json::json!({
                "sender_addr": "Zhiyao.Lin@Studio.Example.com",
                "recent_limit": 5
            }),
        ),
    )
    .await;
    assert!(prof_resp.error.is_none());
    let profile: plume_core::SenderProfile =
        serde_json::from_value(prof_resp.result.unwrap()).unwrap();
    assert_eq!(profile.sender_addr, "zhiyao.lin@studio.example.com");
    assert_eq!(profile.sender_name.as_deref(), Some("林知遥"));
    assert!(profile.total_messages >= 2);
    assert!(profile.unread_messages >= 1);
    assert!(profile.attachment_count >= 3);
    assert!(profile.is_vip);
    assert!(!profile.is_trusted_remote);
    assert!(profile.first_seen_ts.is_some());
    assert!(profile.last_seen_ts.is_some());
    assert!(!profile.recent_messages.is_empty());

    // Trust sender and verify is_trusted_remote flips to true
    let _ = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "privacy.trust_sender",
            serde_json::json!({ "sender_address": "zhiyao.lin@studio.example.com" }),
        ),
    )
    .await;
    let prof_trusted: plume_core::SenderProfile = serde_json::from_value(
        rpc::dispatch_rpc(
            &state,
            RpcRequest::new(
                "senders.profile",
                serde_json::json!({ "sender_addr": "zhiyao.lin@studio.example.com" }),
            ),
        )
        .await
        .result
        .unwrap(),
    )
    .unwrap();
    assert!(prof_trusted.is_trusted_remote);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_mode_rpc_labels_and_calendar_invites() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-labels-cal-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    // Idempotent re-seed must not duplicate labels
    demo::seed_demo_data(&store).await.unwrap();

    let vault = Vault::open_in_dir(&dir).unwrap();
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

    // 1. labels.list returns 4 seeded demo labels
    let list_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("labels.list", serde_json::json!({})),
    )
    .await;
    assert!(list_resp.error.is_none());
    let labels: Vec<plume_core::MailLabel> =
        serde_json::from_value(list_resp.result.unwrap()).unwrap();
    assert_eq!(labels.len(), 4);
    assert!(
        labels
            .iter()
            .any(|l| l.id == "demo-label-project" && l.name == "重要项目")
    );
    assert!(
        labels
            .iter()
            .any(|l| l.id == "demo-label-followup" && l.name == "待办跟进")
    );
    assert!(
        labels
            .iter()
            .any(|l| l.id == "demo-label-finance" && l.name == "财务报销")
    );
    assert!(
        labels
            .iter()
            .any(|l| l.id == "demo-label-client" && l.name == "客户沟通")
    );

    // 2. labels.upsert creates a new label, then updates it
    let upsert_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "labels.upsert",
            serde_json::json!({
                "label": {
                    "id": "custom-release",
                    "name": "发布清单",
                    "color": "purple",
                    "position": 4
                }
            }),
        ),
    )
    .await;
    assert!(
        upsert_resp.error.is_none(),
        "upsert err: {:?}",
        upsert_resp.error
    );
    let created_lbl: plume_core::MailLabel =
        serde_json::from_value(upsert_resp.result.unwrap()).unwrap();
    assert_eq!(created_lbl.id, "custom-release");
    assert_eq!(created_lbl.name, "发布清单");
    assert_eq!(created_lbl.color, "purple");

    // 3. messages.set_labels attaches custom-release to gmail:INBOX:101
    let set_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.set_labels",
            serde_json::json!({
                "message_id": "gmail:INBOX:101",
                "label_ids": ["custom-release", "demo-label-project"]
            }),
        ),
    )
    .await;
    assert!(
        set_resp.error.is_none(),
        "set_labels err: {:?}",
        set_resp.error
    );
    let attached: Vec<plume_core::MailLabel> =
        serde_json::from_value(set_resp.result.unwrap()).unwrap();
    assert_eq!(attached.len(), 2);

    // 4. messages.batch_set_labels adds custom-release to work:INBOX:206 and removes demo-label-project from gmail:INBOX:101
    let batch_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.batch_set_labels",
            serde_json::json!({
                "message_ids": ["gmail:INBOX:101", "work:INBOX:206"],
                "add_label_ids": ["custom-release"],
                "remove_label_ids": ["demo-label-project"]
            }),
        ),
    )
    .await;
    assert!(
        batch_resp.error.is_none(),
        "batch err: {:?}",
        batch_resp.error
    );
    assert_eq!(batch_resp.result.unwrap()["updated"], 2);

    // 5. messages.list with label_id filters to exact messages
    let list_by_lbl = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.list",
            serde_json::json!({
                "label_id": "custom-release",
                "limit": 20
            }),
        ),
    )
    .await;
    assert!(list_by_lbl.error.is_none());
    let lbl_msgs: Vec<plume_core::MessageSummary> =
        serde_json::from_value(list_by_lbl.result.unwrap()).unwrap();
    let lbl_msg_ids: HashSet<&str> = lbl_msgs.iter().map(|m| m.id.as_str()).collect();
    assert_eq!(lbl_msg_ids.len(), 2);
    assert!(lbl_msg_ids.contains("gmail:INBOX:101"));
    assert!(lbl_msg_ids.contains("work:INBOX:206"));

    // 6. messages.search with label: operator works by name and by id
    let search_by_name = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.search",
            serde_json::json!({
                "query": "label:发布清单",
                "limit": 20
            }),
        ),
    )
    .await;
    assert!(search_by_name.error.is_none());
    let search_msgs: Vec<plume_core::MessageSummary> =
        serde_json::from_value(search_by_name.result.unwrap()).unwrap();
    assert_eq!(search_msgs.len(), 2);

    // Also verify summary_matches_structured_query enforces label: filter
    let q_lbl_match = plume_core::parse_search_query("label:发布清单");
    assert!(rpc::summary_matches_structured_query(
        &search_msgs[0],
        &q_lbl_match,
        None
    ));
    let q_lbl_miss = plume_core::parse_search_query("label:财务报销");
    assert!(!rpc::summary_matches_structured_query(
        &search_msgs[0],
        &q_lbl_miss,
        None
    ));

    // 7. labels.delete removes custom-release
    let del_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "labels.delete",
            serde_json::json!({ "id": "custom-release" }),
        ),
    )
    .await;
    assert!(del_resp.error.is_none());
    assert_eq!(del_resp.result.unwrap()["deleted"], true);

    // 8. messages.read on seeded demo calendar invite (work:INBOX:207) populates calendar_invites
    let cal_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.read",
            serde_json::json!({ "message_id": "work:INBOX:207" }),
        ),
    )
    .await;
    assert!(
        cal_resp.error.is_none(),
        "cal read err: {:?}",
        cal_resp.error
    );
    let cal_detail: plume_core::MessageDetail =
        serde_json::from_value(cal_resp.result.unwrap()).unwrap();
    assert_eq!(cal_detail.calendar_invites.len(), 1);
    let inv = &cal_detail.calendar_invites[0];
    assert_eq!(inv.uid, "demo-q1-arch-review-2026@studio.example.com");
    assert_eq!(inv.summary, "Q1 产品架构评审会 / Q1 Architecture Review");
    assert_eq!(
        inv.conference_url.as_deref(),
        Some("https://zoom.us/j/98765432100")
    );
    assert_eq!(inv.organizer_name.as_deref(), Some("Lin Zhiyao"));
    assert_eq!(
        inv.organizer_email.as_deref(),
        Some("zhiyao.lin@studio.example.com")
    );
    assert_eq!(inv.attendees.len(), 3);
    assert_eq!(inv.rrule.as_deref(), Some("FREQ=WEEKLY;BYDAY=TH"));
    assert!(inv.start_ts.is_some());
    assert!(inv.end_ts.is_some());
    assert_eq!(cal_detail.summary.labels.len(), 2);

    // 9. messages.read on a normal non-calendar email returns empty calendar_invites
    let normal_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.read",
            serde_json::json!({ "message_id": "gmail:INBOX:101" }),
        ),
    )
    .await;
    assert!(normal_resp.error.is_none());
    let normal_detail: plume_core::MessageDetail =
        serde_json::from_value(normal_resp.result.unwrap()).unwrap();
    assert!(normal_detail.calendar_invites.is_empty());

    let _ = std::fs::remove_dir_all(&dir);
}
