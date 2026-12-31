use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn rules_rpc_crud_readonly_preview_and_run_updates_hit_count_and_counts() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-rules-rpc-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    // Idempotent second seed call must not duplicate rules
    demo::seed_demo_data(&store).await.unwrap();

    let vault = Vault::open_in_dir(&dir).unwrap();
    let (events_tx, mut events_rx) = broadcast::channel(64);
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

    // 1. rules.list exposes the 2 seeded demo rules
    let list_resp =
        rpc::dispatch_rpc(&state, RpcRequest::new("rules.list", serde_json::json!({}))).await;
    assert!(
        list_resp.error.is_none(),
        "rules.list failed: {:?}",
        list_resp.error
    );
    let seeded: Vec<plume_core::MailRule> =
        serde_json::from_value(list_resp.result.unwrap()).unwrap();
    assert_eq!(seeded.len(), 2);
    assert_eq!(seeded[0].name, "GitHub 安全提醒自动标星");
    assert!(seeded[0].enabled);
    assert_eq!(seeded[0].priority, 0);
    assert!(seeded[0].stop_processing);
    assert_eq!(seeded[1].name, "推广促销自动归档");
    assert!(!seeded[1].enabled);
    assert_eq!(seeded[1].priority, 10);

    // 2. rules.upsert rejects invalid rules (empty name / empty conditions)
    let bad_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "rules.upsert",
            serde_json::json!({
                "rule": {
                    "id": "",
                    "name": "   ",
                    "enabled": true,
                    "match_mode": "all",
                    "conditions": [],
                    "actions": [{ "kind": "star", "value": null }]
                }
            }),
        ),
    )
    .await;
    assert!(bad_resp.error.is_some());
    assert_eq!(
        bad_resp.error.unwrap().code,
        plume_protocol::ERR_INVALID_PARAMS
    );

    // 3. rules.upsert generates UUID when id is blank and sets timestamps
    let draft_rule = plume_core::MailRule {
        id: String::new(),
        name: "Star Design Weekly".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: plume_core::RuleMatchMode::All,
        conditions: vec![plume_core::RuleCondition {
            field: plume_core::RuleConditionField::FromDomain,
            op: plume_core::RuleConditionOp::Equals,
            value: "designweekly.io".to_owned(),
        }],
        actions: vec![
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::MarkRead,
                value: None,
            },
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::Star,
                value: None,
            },
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::SetCategory,
                value: Some("primary".to_owned()),
            },
        ],
        stop_processing: false,
        priority: 5,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 0,
        updated_at_ts: 0,
    };
    let upsert_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.upsert", serde_json::json!({ "rule": draft_rule })),
    )
    .await;
    assert!(
        upsert_resp.error.is_none(),
        "rules.upsert failed: {:?}",
        upsert_resp.error
    );
    let saved: plume_core::MailRule = serde_json::from_value(upsert_resp.result.unwrap()).unwrap();
    assert!(!saved.id.is_empty());
    assert!(saved.created_at_ts > 0);
    assert!(saved.updated_at_ts > 0);

    // 4. rules.preview matches without mutating message state or hit_count
    let preview_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "rules.preview",
            serde_json::json!({ "rule": saved, "limit": 5 }),
        ),
    )
    .await;
    assert!(
        preview_resp.error.is_none(),
        "rules.preview failed: {:?}",
        preview_resp.error
    );
    let preview: plume_core::RulePreviewResult =
        serde_json::from_value(preview_resp.result.unwrap()).unwrap();
    assert_eq!(preview.matched_count, 1);
    assert_eq!(preview.samples.len(), 1);
    assert_eq!(preview.samples[0].id.as_str(), "gmail:INBOX:102");

    let before_detail = state
        .store
        .get_message_detail(MessageId::new("gmail:INBOX:102"), false, true)
        .await
        .unwrap();
    assert!(!before_detail.summary.is_read, "preview must be read-only");
    assert!(
        !before_detail.summary.is_starred,
        "preview must be read-only"
    );

    // Drain any prior events
    while events_rx.try_recv().is_ok() {}

    // 5. rules.run executes actions, increments hit_count, and emits MessageUpdated + CountsUpdated
    let run_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.run", serde_json::json!({ "rule_id": saved.id })),
    )
    .await;
    assert!(
        run_resp.error.is_none(),
        "rules.run failed: {:?}",
        run_resp.error
    );
    let run_res: plume_core::RuleRunResult =
        serde_json::from_value(run_resp.result.unwrap()).unwrap();
    assert_eq!(run_res.matched_count, 1);
    assert_eq!(
        run_res.affected_message_ids,
        vec![MessageId::new("gmail:INBOX:102")]
    );
    assert_eq!(run_res.affected_account_ids, vec![AccountId::new("gmail")]);

    let after_detail = state
        .store
        .get_message_detail(MessageId::new("gmail:INBOX:102"), false, true)
        .await
        .unwrap();
    assert!(after_detail.summary.is_read);
    assert!(after_detail.summary.is_starred);
    assert_eq!(
        after_detail.summary.category,
        plume_core::MailCategory::Primary
    );
    assert_eq!(after_detail.summary.category_source, "user_rule");

    let refreshed_rule = state.store.get_mail_rule(saved.id.clone()).await.unwrap();
    assert_eq!(refreshed_rule.hit_count, 1);
    assert!(refreshed_rule.last_hit_ts.is_some());

    let mut saw_msg_updated = false;
    let mut saw_counts_updated = false;
    while let Ok(ev) = events_rx.try_recv() {
        match ev {
            DaemonEvent::MessageUpdated { message_id, .. }
                if message_id.as_str() == "gmail:INBOX:102" =>
            {
                saw_msg_updated = true;
            }
            DaemonEvent::CountsUpdated { .. } => {
                saw_counts_updated = true;
            }
            _ => {}
        }
    }
    assert!(saw_msg_updated, "rules.run must emit MessageUpdated");
    assert!(saw_counts_updated, "rules.run must emit CountsUpdated");

    // 6. rules.delete removes the rule and returns false on second delete
    let del1 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.delete", serde_json::json!({ "rule_id": saved.id })),
    )
    .await;
    assert!(del1.error.is_none());
    assert_eq!(del1.result.unwrap()["deleted"], true);

    let del2 = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.delete", serde_json::json!({ "rule_id": saved.id })),
    )
    .await;
    assert!(del2.error.is_none());
    assert_eq!(del2.result.unwrap()["deleted"], false);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_parse_rule_demo_mode_parses_bilingual_prompts_and_never_autosaves() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-rule-demo-{short}"));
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

    // 0. Empty prompt rejected
    let empty = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.parse_rule", serde_json::json!({ "prompt": "   " })),
    )
    .await;
    assert_eq!(
        empty.error.as_ref().map(|e| e.code),
        Some(plume_protocol::ERR_INVALID_PARAMS)
    );

    // 1. Chinese prompt with domain + promotions + mark_read + archive
    let zh_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_rule",
            serde_json::json!({
                "prompt": "把来自 navicat.com.cn 的推广促销邮件标记已读并归档",
                "target_language": "zh-CN"
            }),
        ),
    )
    .await;
    assert!(
        zh_resp.error.is_none(),
        "zh ai.parse_rule failed: {:?}",
        zh_resp.error
    );
    let zh_res: plume_protocol::AiParseRuleResult =
        serde_json::from_value(zh_resp.result.unwrap()).unwrap();
    assert!(plume_core::validate_rule(&zh_res.rule).is_ok());
    assert!(!zh_res.explanation.is_empty());
    assert!(
        zh_res
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::MarkRead)
    );
    assert!(
        zh_res
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::Archive)
    );
    assert_eq!(zh_res.preview.matched_count, 1);
    assert_eq!(zh_res.preview.samples[0].id.as_str(), "gmail:INBOX:104");

    // 2. English prompt with attachment + domain + star + set_category primary
    let en_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_rule",
            serde_json::json!({
                "prompt": "Star emails with attachments from studio.example.com and set category primary",
                "target_language": "en"
            }),
        ),
    )
    .await;
    assert!(
        en_resp.error.is_none(),
        "en ai.parse_rule failed: {:?}",
        en_resp.error
    );
    let en_res: plume_protocol::AiParseRuleResult =
        serde_json::from_value(en_resp.result.unwrap()).unwrap();
    assert!(plume_core::validate_rule(&en_res.rule).is_ok());
    assert!(!en_res.explanation.is_empty());
    assert!(en_res.rule.conditions.iter().any(|c| {
        c.field == plume_core::RuleConditionField::HasAttachment && c.value == "true"
    }));
    assert!(
        en_res
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::Star)
    );
    assert_eq!(en_res.preview.matched_count, 2);
    assert_eq!(en_res.preview.samples[0].id.as_str(), "work:INBOX:201");

    // 3. Never auto-saves drafts and never mutates matched messages
    let rules = state.store.list_mail_rules().await.unwrap();
    assert_eq!(rules.len(), 2, "ai.parse_rule must never auto-save rules");
    let promo_msg = state
        .store
        .get_message_detail(MessageId::new("gmail:INBOX:104"), false, true)
        .await
        .unwrap();
    assert_eq!(promo_msg.summary.folder_path.as_str(), "INBOX");
    assert!(!promo_msg.summary.is_read);

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_parse_rule_real_mode_requires_ai_and_calls_provider_with_preview() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-rule-real-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();

    let acct = plume_core::AccountConfig {
        id: AccountId::new("work"),
        display_name: "Work".to_owned(),
        email: plume_core::EmailAddress::new(Some("Me".to_owned()), "me@work.example"),
        color: plume_core::AccountColor::Blue,
        protocol: plume_core::AccountProtocol::ImapSmtp,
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
    store.upsert_account(acct).await.unwrap();
    store
        .upsert_folders(
            AccountId::new("work"),
            vec![
                plume_core::FolderInfo {
                    account_id: AccountId::new("work"),
                    path: plume_core::FolderPath::new("INBOX"),
                    display_name: "Inbox".to_owned(),
                    special_use: plume_core::SpecialUse::Inbox,
                    unread_count: 1,
                    total_count: 1,
                },
                plume_core::FolderInfo {
                    account_id: AccountId::new("work"),
                    path: plume_core::FolderPath::new("Finance"),
                    display_name: "Finance".to_owned(),
                    special_use: plume_core::SpecialUse::Custom,
                    unread_count: 0,
                    total_count: 0,
                },
            ],
        )
        .await
        .unwrap();
    let now = time::OffsetDateTime::now_utc().unix_timestamp();
    store
        .upsert_message(plume_store::UpsertMessageInput {
            id: MessageId::new("work:INBOX:77"),
            account_id: AccountId::new("work"),
            folder_path: plume_core::FolderPath::new("INBOX"),
            uid: plume_core::MessageUid(77),
            message_id_header: Some("<inv-77@stripe.com>".to_owned()),
            thread_id: "thread-inv-77".to_owned(),
            in_reply_to: None,
            references: vec![],
            subject: "Your Stripe Invoice #42".to_owned(),
            from_name: Some("Stripe Billing".to_owned()),
            from_addr: "billing@mail.stripe.com".to_owned(),
            to: vec![plume_core::EmailAddress::new(None, "me@work.example")],
            cc: vec![],
            date_ts: now,
            snippet: "Invoice ready".to_owned(),
            text_body: "Your Stripe invoice is ready.".to_owned(),
            html_body: None,
            attachments: vec![],
            is_read: false,
            is_starred: false,
            is_draft: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            is_automated: true,
            list_unsubscribe_url: None,
            list_unsubscribe_mailto: None,
            list_unsubscribe_post: false,
            authentication_results: None,
            reply_to: None,
            raw_size: 512,
        })
        .await
        .unwrap();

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
            demo_mode: false,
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

    // 1. Real mode without AI enabled returns ERR_INVALID_PARAMS
    let disabled_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_rule",
            serde_json::json!({ "prompt": "Star Stripe invoices" }),
        ),
    )
    .await;
    assert_eq!(
        disabled_resp.error.as_ref().map(|e| e.code),
        Some(plume_protocol::ERR_INVALID_PARAMS)
    );

    // 2. Configure AI pointing to local mock server
    let captured = Arc::new(Mutex::new(String::new()));
    let captured_srv = captured.clone();
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let n = sock.read(&mut buf).await.unwrap();
        *captured_srv.lock().await = String::from_utf8_lossy(&buf[..n]).into_owned();
        let body = r#"{"choices":[{"message":{"content":"```json\n{\"name\":\"Stripe Invoices\",\"match_mode\":\"all\",\"conditions\":[{\"field\":\"from_domain\",\"op\":\"equals\",\"value\":\"stripe.com\"},{\"field\":\"subject\",\"op\":\"contains\",\"value\":\"Invoice\"}],\"actions\":[{\"kind\":\"star\",\"value\":null},{\"kind\":\"move_to_folder\",\"value\":\"Finance\"}],\"stop_processing\":false,\"explanation\":\"Stars Stripe invoices and moves them to Finance.\"}\n```"}}]}"#;
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_rule",
            serde_json::json!({
                "prompt": "Star Stripe invoices and move to Finance",
                "account_id": "work",
                "target_language": "en"
            }),
        ),
    )
    .await;
    assert!(
        resp.error.is_none(),
        "real ai.parse_rule failed: {:?}",
        resp.error
    );
    let parsed: plume_protocol::AiParseRuleResult =
        serde_json::from_value(resp.result.unwrap()).unwrap();
    assert_eq!(parsed.rule.name, "Stripe Invoices");
    assert_eq!(parsed.rule.account_id, Some(AccountId::new("work")));
    assert_eq!(parsed.preview.matched_count, 1);
    assert_eq!(parsed.preview.samples[0].id.as_str(), "work:INBOX:77");
    assert!(captured.lock().await.contains("Finance"));

    // Never auto-saved
    assert!(state.store.list_mail_rules().await.unwrap().is_empty());

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn demo_parse_mail_rule_avoids_read_substring_false_positives_and_sim_incoming_uses_unique_headers()
 {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-rules-nb-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
    demo::seed_demo_data(&store).await.unwrap();
    let vault = Vault::open_in_dir(&dir).unwrap();
    let (events_tx, _) = broadcast::channel(64);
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

    // 1. Prompt containing "thread" and "already" must NOT falsely trigger MarkRead
    let resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_rule",
            serde_json::json!({
                "prompt": "Star emails from github.com about this thread that are already tagged",
                "target_language": "en"
            }),
        ),
    )
    .await;
    assert!(
        resp.error.is_none(),
        "ai.parse_rule failed: {:?}",
        resp.error
    );
    let parsed: plume_protocol::AiParseRuleResult =
        serde_json::from_value(resp.result.unwrap()).unwrap();
    assert!(
        !parsed
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::MarkRead),
        "bare 'read' inside 'thread'/'already' must not trigger MarkRead"
    );
    assert!(
        parsed
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::Star)
    );

    // Positive phrase "mark as read" STILL triggers MarkRead
    let resp_read = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_rule",
            serde_json::json!({
                "prompt": "Mark as read and archive emails from github.com",
                "target_language": "en"
            }),
        ),
    )
    .await;
    assert!(resp_read.error.is_none());
    let parsed_read: plume_protocol::AiParseRuleResult =
        serde_json::from_value(resp_read.result.unwrap()).unwrap();
    assert!(
        parsed_read
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::MarkRead)
    );
    assert!(
        parsed_read
            .rule
            .actions
            .iter()
            .any(|a| a.kind == plume_core::RuleActionKind::Archive)
    );

    // 1b. rules.preview and rules.upsert normalize loose AI inputs via normalize_rule
    let loose_rule = plume_core::MailRule {
        id: "rule-loose-rpc".to_owned(),
        name: "  Loose RPC Rule  ".to_owned(),
        enabled: true,
        account_id: None,
        match_mode: plume_core::RuleMatchMode::All,
        conditions: vec![
            plume_core::RuleCondition {
                field: plume_core::RuleConditionField::Category,
                op: plume_core::RuleConditionOp::Equals,
                value: "promo".to_owned(),
            },
            plume_core::RuleCondition {
                field: plume_core::RuleConditionField::HasUnsubscribe,
                op: plume_core::RuleConditionOp::Equals,
                value: "TRUE".to_owned(),
            },
        ],
        actions: vec![
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::Star,
                value: Some("unused".to_owned()),
            },
            plume_core::RuleAction {
                kind: plume_core::RuleActionKind::SetCategory,
                value: Some("newsletter".to_owned()),
            },
        ],
        stop_processing: false,
        priority: 20,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 0,
        updated_at_ts: 0,
    };
    let pv_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.preview", serde_json::json!({ "rule": loose_rule })),
    )
    .await;
    assert!(
        pv_resp.error.is_none(),
        "rules.preview failed: {:?}",
        pv_resp.error
    );
    let up_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("rules.upsert", serde_json::json!({ "rule": loose_rule })),
    )
    .await;
    assert!(
        up_resp.error.is_none(),
        "rules.upsert failed: {:?}",
        up_resp.error
    );
    let saved_norm: plume_core::MailRule = serde_json::from_value(up_resp.result.unwrap()).unwrap();
    assert_eq!(saved_norm.name, "Loose RPC Rule");
    assert_eq!(saved_norm.conditions[0].op, plume_core::RuleConditionOp::Is);
    assert_eq!(saved_norm.conditions[0].value, "promotions");
    assert_eq!(saved_norm.conditions[1].op, plume_core::RuleConditionOp::Is);
    assert_eq!(saved_norm.conditions[1].value, "true");
    assert_eq!(saved_norm.actions[0].value, None);
    assert_eq!(saved_norm.actions[1].value.as_deref(), Some("newsletters"));

    // 2. Rapid demo.simulate_incoming calls produce distinct message_id_header values
    let sim_a = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "demo.simulate_incoming",
            serde_json::json!({
                "account_id": "gmail",
                "from_name": "Alice",
                "from_address": "alice@example.org",
                "subject": "Ping 1",
                "body": "Body 1"
            }),
        ),
    )
    .await;
    let sim_b = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "demo.simulate_incoming",
            serde_json::json!({
                "account_id": "gmail",
                "from_name": "Alice",
                "from_address": "alice@example.org",
                "subject": "Ping 2",
                "body": "Body 2"
            }),
        ),
    )
    .await;
    let id_a = MessageId::new(sim_a.result.unwrap()["message_id"].as_str().unwrap());
    let id_b = MessageId::new(sim_b.result.unwrap()["message_id"].as_str().unwrap());
    let detail_a = state.store.get_message_summary(id_a).await.unwrap();
    let detail_b = state.store.get_message_summary(id_b).await.unwrap();
    assert_ne!(
        detail_a.message_id_header, detail_b.message_id_header,
        "rapid demo.simulate_incoming messages must have unique Message-ID headers"
    );

    let _ = std::fs::remove_dir_all(&dir);
}
