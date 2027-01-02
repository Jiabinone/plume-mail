use crate::*;
use plume_protocol::RpcRequest;

#[tokio::test]
async fn ai_parse_search_demo_mode_handles_zh_and_en_queries_and_messages_search_roundtrip() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-search-demo-{short}"));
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

    // 1. Blank query returns ERR_INVALID_PARAMS
    let blank = rpc::dispatch_rpc(
        &state,
        RpcRequest::new("ai.parse_search", serde_json::json!({ "query": "   " })),
    )
    .await;
    assert_eq!(
        blank.error.as_ref().map(|e| e.code),
        Some(plume_protocol::ERR_INVALID_PARAMS)
    );

    // 2. ZH natural-language query with relative week date
    let zh_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_search",
            serde_json::json!({
                "query": "上周 GitHub 发来的带附件未读邮件",
                "locale": "zh-Hans",
                "today_date": "2026-03-15"
            }),
        ),
    )
    .await;
    assert!(
        zh_resp.error.is_none(),
        "zh ai.parse_search failed: {:?}",
        zh_resp.error
    );
    let zh: plume_protocol::AiParseSearchResult =
        serde_json::from_value(zh_resp.result.unwrap()).unwrap();
    assert_eq!(zh.parsed.from, vec!["github"]);
    assert_eq!(zh.parsed.has_attachment, Some(true));
    assert_eq!(zh.parsed.is_read, Some(false));
    assert_eq!(zh.parsed.after_date.as_deref(), Some("2026-03-08"));
    assert_eq!(zh.parsed.after_ts, Some(1_772_928_000));
    assert_eq!(
        zh.structured_query,
        "from:github has:attachment is:unread after:2026-03-08"
    );
    assert!(!zh.explanation.is_empty());

    // 3. EN natural-language query
    let en_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_search",
            serde_json::json!({
                "query": "unread starred emails with attachments from studio last week",
                "locale": "en",
                "today_date": "2026-03-15"
            }),
        ),
    )
    .await;
    assert!(
        en_resp.error.is_none(),
        "en ai.parse_search failed: {:?}",
        en_resp.error
    );
    let en: plume_protocol::AiParseSearchResult =
        serde_json::from_value(en_resp.result.unwrap()).unwrap();
    assert_eq!(en.parsed.from, vec!["studio"]);
    assert_eq!(en.parsed.is_read, Some(false));
    assert_eq!(en.parsed.is_starred, Some(true));
    assert_eq!(en.parsed.has_attachment, Some(true));
    assert_eq!(en.parsed.after_date.as_deref(), Some("2026-03-08"));
    assert!(en.parsed.account.is_none());
    assert!(!en.explanation.is_empty());

    // 4. Month-boundary yesterday + category query
    let yest_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_search",
            serde_json::json!({
                "query": "昨天的促销邮件",
                "locale": "zh-Hans",
                "today_date": "2026-03-01"
            }),
        ),
    )
    .await;
    assert!(yest_resp.error.is_none());
    let yest: plume_protocol::AiParseSearchResult =
        serde_json::from_value(yest_resp.result.unwrap()).unwrap();
    assert_eq!(
        yest.parsed.category,
        Some(plume_core::MailCategory::Promotions)
    );
    assert_eq!(yest.parsed.after_date.as_deref(), Some("2026-02-28"));
    assert_eq!(yest.parsed.before_date.as_deref(), Some("2026-02-28"));

    // 5. Account-scoped query ("Personal Gmail 里星标邮件") + messages.search round-trip
    let acct_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_search",
            serde_json::json!({
                "query": "Personal Gmail 里星标邮件",
                "locale": "zh-Hans",
                "today_date": "2026-03-15"
            }),
        ),
    )
    .await;
    assert!(acct_resp.error.is_none());
    let acct: plume_protocol::AiParseSearchResult =
        serde_json::from_value(acct_resp.result.unwrap()).unwrap();
    assert_eq!(acct.parsed.account.as_deref(), Some("Personal Gmail"));
    assert_eq!(acct.parsed.is_starred, Some(true));
    assert_eq!(
        acct.structured_query,
        r#"is:starred account:"Personal Gmail""#
    );

    let search_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "messages.search",
            serde_json::json!({ "query": acct.structured_query, "limit": 20 }),
        ),
    )
    .await;
    assert!(search_resp.error.is_none());
    let hits: Vec<plume_core::MessageSummary> =
        serde_json::from_value(search_resp.result.unwrap()).unwrap();
    assert!(
        hits.iter()
            .all(|m| m.account_id.as_str() == "gmail" && m.is_starred)
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn ai_parse_search_real_mode_errors_when_unconfigured_and_calls_ai_when_configured() {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-search-real-{short}"));
    let uploads_dir = dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir).unwrap();
    let store = Store::open_in_memory().unwrap();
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

    // 1. Unconfigured AI in non-demo mode returns clear ERR_INVALID_PARAMS
    let err_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_search",
            serde_json::json!({ "query": "unread emails from github" }),
        ),
    )
    .await;
    let err = err_resp
        .error
        .expect("expected error when AI is unconfigured");
    assert_eq!(err.code, plume_protocol::ERR_INVALID_PARAMS);
    assert!(err.message.contains("AI"));

    // 2. Configure AI pointing at mock server + add an account with a secret
    let captured = Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let body = r#"{"choices":[{"message":{"content":"{\"from\":[\"github\"],\"has_attachment\":true,\"is_read\":false,\"after_date\":\"2026-03-08\",\"explanation\":\"Matches unread GitHub emails with attachments.\"}"}}]}"#;
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let n = sock.read(&mut buf).await.unwrap();
        captured_srv
            .lock()
            .await
            .push(String::from_utf8_lossy(&buf[..n]).into_owned());
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let acct_cfg = serde_json::json!({
        "id": "work",
        "display_name": "Work Mail",
        "email": { "name": "Me", "address": "me@work.example" },
        "color": "blue",
        "protocol": "imap_smtp",
        "enabled": true,
        "sync_on_start": false
    });
    let _ = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "accounts.upsert",
            serde_json::json!({ "config": acct_cfg, "secret_plaintext": "top-secret-pw" }),
        ),
    )
    .await;

    let mut settings = state.store.get_settings().await.unwrap();
    settings.ai.enabled = true;
    settings.ai.base_url = format!("http://{addr}/v1");
    settings.ai.model = "gpt-4o-mini".to_owned();
    settings.ai.api_protocol = plume_core::OpenAiProtocol::ChatCompletions;
    state.store.save_settings(settings).await.unwrap();

    let ok_resp = rpc::dispatch_rpc(
        &state,
        RpcRequest::new(
            "ai.parse_search",
            serde_json::json!({
                "query": "unread github emails with attachment last week",
                "locale": "en",
                "today_date": "2026-03-15"
            }),
        ),
    )
    .await;
    assert!(
        ok_resp.error.is_none(),
        "real ai.parse_search failed: {:?}",
        ok_resp.error
    );
    let parsed: plume_protocol::AiParseSearchResult =
        serde_json::from_value(ok_resp.result.unwrap()).unwrap();
    assert_eq!(
        parsed.structured_query,
        "from:github has:attachment is:unread after:2026-03-08"
    );
    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 1);
    assert!(reqs[0].contains("Work Mail"));
    assert!(
        !reqs[0].contains("top-secret-pw"),
        "never leak secrets to AI"
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn remote_structured_post_filter_checks_all_structured_fields() {
    let summary = plume_core::MessageSummary {
        id: MessageId::new("gmail:INBOX:7"),
        account_id: AccountId::new("gmail"),
        folder_path: plume_core::FolderPath::new("INBOX"),
        uid: plume_core::MessageUid(7),
        message_id_header: None,
        thread_id: "t-7".to_owned(),
        subject: "Weekly Invoice".to_owned(),
        from: plume_core::EmailAddress::new(
            Some("GitHub Billing".to_owned()),
            "billing@github.com",
        ),
        to: vec![plume_core::EmailAddress::new(
            Some("Jiabin".to_owned()),
            "me@gmail.com",
        )],
        date_ts: 1_773_532_800, // 2026-03-15T00:00:00Z
        snippet: "Invoice attached".to_owned(),
        is_read: false,
        is_starred: true,
        is_draft: false,
        has_attachments: true,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        category: plume_core::MailCategory::Primary,
        category_source: "heuristic".to_owned(),
        unsubscribe_url: None,
        unsubscribe_mailto: None,
        unsubscribe_one_click: false,
        is_vip: false,
        is_pinned: false,
        is_muted: false,
        labels: Vec::new(),
    };

    let q_match = plume_core::parse_search_query(
        "from:github to:me@gmail.com has:attachment is:unread is:starred category:primary after:2026-03-01 before:2026-03-31 account:gmail",
    );
    let allowed = Some(vec![AccountId::new("gmail")]);
    assert!(rpc::summary_matches_structured_query(
        &summary,
        &q_match,
        allowed.as_deref()
    ));

    let wrong_acct = Some(vec![AccountId::new("work")]);
    assert!(!rpc::summary_matches_structured_query(
        &summary,
        &q_match,
        wrong_acct.as_deref()
    ));

    let empty_acct: Option<Vec<AccountId>> = Some(vec![]);
    assert!(!rpc::summary_matches_structured_query(
        &summary,
        &q_match,
        empty_acct.as_deref()
    ));

    let wrong_cat = plume_core::parse_search_query("category:promotions");
    assert!(!rpc::summary_matches_structured_query(
        &summary, &wrong_cat, None
    ));

    let wrong_date = plume_core::parse_search_query("after:2026-03-16");
    assert!(!rpc::summary_matches_structured_query(
        &summary,
        &wrong_date,
        None
    ));

    let q_muted = plume_core::parse_search_query("is:muted");
    assert!(!rpc::summary_matches_structured_query(
        &summary, &q_muted, None
    ));
    let mut muted_summary = summary;
    muted_summary.is_muted = true;
    assert!(rpc::summary_matches_structured_query(
        &muted_summary,
        &q_muted,
        None
    ));
}

#[test]
fn resolve_matching_account_ids_handles_case_insensitive_id_and_unicode_display_name() {
    let configs = vec![plume_core::AccountConfig {
        id: AccountId::new("work"),
        display_name: "Équipe Paris".to_owned(),
        email: plume_core::EmailAddress::new(None, "me@work.example"),
        color: plume_core::AccountColor::Blue,
        protocol: plume_core::AccountProtocol::ImapSmtp,
        enabled: true,
        sync_on_start: false,
        proxy: None,
        imap: None,
        smtp: None,
        jmap_session_url: None,
        oauth: None,
        secret: None,
        signature: None,
    }];

    assert_eq!(
        rpc::resolve_matching_account_ids(&configs, "WORK"),
        vec![AccountId::new("work")]
    );
    assert_eq!(
        rpc::resolve_matching_account_ids(&configs, "équipe paris"),
        vec![AccountId::new("work")]
    );
    assert_eq!(
        rpc::resolve_matching_account_ids(&configs, "ME@WORK.EXAMPLE"),
        vec![AccountId::new("work")]
    );
}

#[tokio::test]
async fn ai_parse_search_demo_mode_preserves_keywords_zh_senders_recipients_and_guards_account() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = PathBuf::from(format!("/tmp/plume-ai-search-demo2-{short}"));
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

    let run = |query: &str, locale: &str| {
        let state = state.clone();
        let query = query.to_owned();
        let locale = locale.to_owned();
        async move {
            let resp = rpc::dispatch_rpc(
                &state,
                RpcRequest::new(
                    "ai.parse_search",
                    serde_json::json!({
                        "query": query,
                        "locale": locale,
                        "today_date": "2026-03-15"
                    }),
                ),
            )
            .await;
            assert!(
                resp.error.is_none(),
                "error for `{query}`: {:?}",
                resp.error
            );
            serde_json::from_value::<plume_protocol::AiParseSearchResult>(resp.result.unwrap())
                .unwrap()
        }
    };

    // 1. ZH sender name ("来自王明的未读邮件")
    let zh_sender = run("来自王明的未读邮件", "zh-Hans").await;
    assert_eq!(zh_sender.parsed.from, vec!["王明"]);
    assert_eq!(zh_sender.parsed.is_read, Some(false));
    assert!(zh_sender.parsed.account.is_none());

    // 2. Meaningful non-stopword leftover keyword ("unread emails about SQLite")
    let en_kw = run("unread emails about SQLite", "en").await;
    assert_eq!(en_kw.parsed.is_read, Some(false));
    assert_eq!(en_kw.parsed.text_terms, vec!["SQLite"]);
    assert!(en_kw.parsed.account.is_none());

    // 3. "from icloud" must NOT false-trigger account:iCloud
    let from_icloud = run("from icloud", "en").await;
    assert_eq!(from_icloud.parsed.account, None);
    assert_eq!(from_icloud.parsed.from, vec!["icloud"]);

    // 4. "emails about work in March" must NOT false-trigger account:work
    let about_work = run("emails about work in March", "en").await;
    assert_eq!(about_work.parsed.account, None);
    assert!(
        about_work
            .parsed
            .text_terms
            .iter()
            .any(|t| t.eq_ignore_ascii_case("work"))
    );
    assert!(
        about_work
            .parsed
            .text_terms
            .iter()
            .any(|t| t.eq_ignore_ascii_case("March"))
    );

    // 5. "to <email>" routes to `to:` instead of `from:` (cross-language expansion preserves "invoice")
    let en_to = run("emails sent to alice@example.com about invoice", "en").await;
    assert_eq!(en_to.parsed.to, vec!["alice@example.com"]);
    assert!(en_to.parsed.from.is_empty());
    assert_eq!(en_to.parsed.text_terms.len(), 1);
    assert!(
        en_to.parsed.text_terms[0]
            .split('|')
            .any(|t| t.eq_ignore_ascii_case("invoice")),
        "expected 'invoice' in text_terms: {:?}",
        en_to.parsed.text_terms
    );

    // 6. "发给 <email>" routes to `to:` instead of `from:` (cross-language expansion preserves "合同")
    let zh_to = run("发给 bob@example.com 的合同邮件", "zh-Hans").await;
    assert_eq!(zh_to.parsed.to, vec!["bob@example.com"]);
    assert!(zh_to.parsed.from.is_empty());
    assert_eq!(zh_to.parsed.text_terms.len(), 1);
    assert!(
        zh_to.parsed.text_terms[0].split('|').any(|t| t == "合同"),
        "expected '合同' in text_terms: {:?}",
        zh_to.parsed.text_terms
    );

    // 7. Explicit account phrasing still triggers account:
    let explicit_acct = run("starred emails in work account", "en").await;
    assert_eq!(explicit_acct.parsed.is_starred, Some(true));
    assert_eq!(
        explicit_acct.parsed.account.as_deref(),
        Some("Work AliMail")
    );

    let _ = std::fs::remove_dir_all(&dir);
}
