use super::*;
use plume_core::{
    AccountId, DomainTrustLevel, FolderPath, MailCategory, MailLabel, MailRule, MessageId,
    MessageSummary, MessageUid, OfflineQueueSnapshot, RulePreviewResult,
};

#[test]
fn daemon_event_serializes_with_snake_case_type_tag() {
    let ev = DaemonEvent::Heartbeat { ts: 1735276800 };
    let json = serde_json::to_string(&ev).unwrap();
    assert_eq!(json, r#"{"type":"heartbeat","ts":1735276800}"#);
    let parsed: DaemonEvent = serde_json::from_str(&json).unwrap();
    match parsed {
        DaemonEvent::Heartbeat { ts } => assert_eq!(ts, 1735276800),
        _ => panic!("wrong variant"),
    }
}

#[test]
fn rpc_request_roundtrip() {
    let req = RpcRequest::new("ping", serde_json::json!({}));
    let s = serde_json::to_string(&req).unwrap();
    let back: RpcRequest = serde_json::from_str(&s).unwrap();
    assert_eq!(back.method, "ping");
    assert_eq!(back.id, req.id);
}

#[test]
fn sync_progress_legacy_and_enriched_roundtrip() {
    let legacy_json =
        r#"{"type":"sync_progress","account_id":"acc-1","folder":"INBOX","synced":3}"#;
    let legacy: DaemonEvent = serde_json::from_str(legacy_json).unwrap();
    match legacy {
        DaemonEvent::SyncProgress {
            account_id,
            folder,
            synced,
            folder_display_name,
            completed_folders,
            total_folders,
            phase,
        } => {
            assert_eq!(account_id.0, "acc-1");
            assert_eq!(folder.0, "INBOX");
            assert_eq!(synced, 3);
            assert!(folder_display_name.is_none());
            assert!(completed_folders.is_none());
            assert!(total_folders.is_none());
            assert!(phase.is_none());
        }
        _ => panic!("wrong variant"),
    }

    let enriched = DaemonEvent::SyncProgress {
        account_id: AccountId::new("acc-1"),
        folder: FolderPath::new("INBOX"),
        synced: 5,
        folder_display_name: Some("Inbox".into()),
        completed_folders: Some(2),
        total_folders: Some(8),
        phase: Some("syncing_folder".into()),
    };
    let encoded = serde_json::to_string(&enriched).unwrap();
    assert!(encoded.contains(r#""completed_folders":2"#));
    assert!(encoded.contains(r#""total_folders":8"#));
    assert!(encoded.contains(r#""phase":"syncing_folder""#));
    let decoded: DaemonEvent = serde_json::from_str(&encoded).unwrap();
    match decoded {
        DaemonEvent::SyncProgress {
            completed_folders,
            total_folders,
            phase,
            folder_display_name,
            ..
        } => {
            assert_eq!(completed_folders, Some(2));
            assert_eq!(total_folders, Some(8));
            assert_eq!(phase.as_deref(), Some("syncing_folder"));
            assert_eq!(folder_display_name.as_deref(), Some("Inbox"));
        }
        _ => panic!("wrong variant"),
    }
}

#[test]
fn ai_stream_events_roundtrip_with_snake_case_tags() {
    let delta = DaemonEvent::AiStreamDelta {
        stream_id: "stream-1".to_owned(),
        message_id: MessageId::new("acc:INBOX:1"),
        kind: "summarize".to_owned(),
        delta: "Hello ".to_owned(),
    };
    let delta_json = serde_json::to_string(&delta).unwrap();
    let delta_val: Value = serde_json::from_str(&delta_json).unwrap();
    assert_eq!(delta_val["type"], "ai_stream_delta");
    assert_eq!(delta_val["stream_id"], "stream-1");
    assert_eq!(delta_val["message_id"], "acc:INBOX:1");
    assert_eq!(delta_val["kind"], "summarize");
    assert_eq!(delta_val["delta"], "Hello ");
    match serde_json::from_str::<DaemonEvent>(&delta_json).unwrap() {
        DaemonEvent::AiStreamDelta {
            stream_id,
            message_id,
            kind,
            delta,
        } => {
            assert_eq!(stream_id, "stream-1");
            assert_eq!(message_id.0, "acc:INBOX:1");
            assert_eq!(kind, "summarize");
            assert_eq!(delta, "Hello ");
        }
        _ => panic!("expected AiStreamDelta"),
    }

    let completed = DaemonEvent::AiStreamCompleted {
        stream_id: "stream-1".to_owned(),
        message_id: MessageId::new("acc:INBOX:1"),
        kind: "summarize".to_owned(),
        result: serde_json::json!({
            "tldr": "Budget approved",
            "bullet_points": ["Hire 2 engineers"]
        }),
    };
    let completed_json = serde_json::to_string(&completed).unwrap();
    let completed_val: Value = serde_json::from_str(&completed_json).unwrap();
    assert_eq!(completed_val["type"], "ai_stream_completed");
    assert_eq!(completed_val["result"]["tldr"], "Budget approved");
    match serde_json::from_str::<DaemonEvent>(&completed_json).unwrap() {
        DaemonEvent::AiStreamCompleted {
            stream_id,
            message_id,
            kind,
            result,
        } => {
            assert_eq!(stream_id, "stream-1");
            assert_eq!(message_id.0, "acc:INBOX:1");
            assert_eq!(kind, "summarize");
            assert_eq!(result["tldr"], "Budget approved");
        }
        _ => panic!("expected AiStreamCompleted"),
    }

    let err = DaemonEvent::AiStreamError {
        stream_id: "stream-2".to_owned(),
        message_id: MessageId::new("acc:INBOX:2"),
        kind: "draft_reply".to_owned(),
        error: "Canceled".to_owned(),
        canceled: true,
    };
    let err_json = serde_json::to_string(&err).unwrap();
    let err_val: Value = serde_json::from_str(&err_json).unwrap();
    assert_eq!(err_val["type"], "ai_stream_error");
    assert_eq!(err_val["canceled"], true);
    match serde_json::from_str::<DaemonEvent>(&err_json).unwrap() {
        DaemonEvent::AiStreamError {
            stream_id,
            message_id,
            kind,
            error,
            canceled,
        } => {
            assert_eq!(stream_id, "stream-2");
            assert_eq!(message_id.0, "acc:INBOX:2");
            assert_eq!(kind, "draft_reply");
            assert_eq!(error, "Canceled");
            assert!(canceled);
        }
        _ => panic!("expected AiStreamError"),
    }
}

#[test]
fn triage_and_ai_classify_params_and_result_roundtrip() {
    // MessageSetCategoryParams defaults apply_to_sender to false
    let minimal: MessageSetCategoryParams = serde_json::from_value(serde_json::json!({
        "message_id": "acc:INBOX:1",
        "category": "promotions"
    }))
    .unwrap();
    assert_eq!(minimal.message_id.0, "acc:INBOX:1");
    assert_eq!(minimal.category, MailCategory::Promotions);
    assert!(!minimal.apply_to_sender);

    let full: MessageSetCategoryParams = serde_json::from_value(serde_json::json!({
        "message_id": "acc:INBOX:2",
        "category": "primary",
        "apply_to_sender": true
    }))
    .unwrap();
    assert_eq!(full.category, MailCategory::Primary);
    assert!(full.apply_to_sender);

    // AiClassifyMessageParams defaults output_language to None
    let classify_min: AiClassifyMessageParams = serde_json::from_value(serde_json::json!({
        "message_id": "acc:INBOX:3"
    }))
    .unwrap();
    assert_eq!(classify_min.message_id.0, "acc:INBOX:3");
    assert!(classify_min.output_language.is_none());

    let classify_lang: AiClassifyMessageParams = serde_json::from_value(serde_json::json!({
        "message_id": "acc:INBOX:3",
        "output_language": "zh-CN"
    }))
    .unwrap();
    assert_eq!(classify_lang.output_language.as_deref(), Some("zh-CN"));

    // AiClassifyMessageResult round-trips message, category, and reason
    let summary = MessageSummary {
        id: MessageId::new("acc:INBOX:3"),
        account_id: AccountId::new("acc"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(3),
        message_id_header: None,
        thread_id: "t-3".to_owned(),
        subject: "Flash Sale".to_owned(),
        from: ProtoEmailAddress::new(Some("Shop".to_owned()), "deals@shop.example"),
        to: vec![],
        date_ts: 1_735_276_800,
        snippet: "50% off today".to_owned(),
        is_read: false,
        is_starred: false,
        is_draft: false,
        has_attachments: false,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        category: MailCategory::Promotions,
        category_source: "ai".to_owned(),
        unsubscribe_url: None,
        unsubscribe_mailto: None,
        unsubscribe_one_click: false,
        is_vip: false,
        is_pinned: false,
        is_muted: false,
        labels: Vec::new(),
    };
    let res = AiClassifyMessageResult {
        message: summary,
        category: MailCategory::Promotions,
        reason: "Promotional discount campaign".to_owned(),
    };
    let val = serde_json::to_value(&res).unwrap();
    assert_eq!(val["category"], "promotions");
    assert_eq!(val["reason"], "Promotional discount campaign");
    assert_eq!(val["message"]["category"], "promotions");
    assert_eq!(val["message"]["category_source"], "ai");
    let back: AiClassifyMessageResult = serde_json::from_value(val).unwrap();
    assert_eq!(back.category, MailCategory::Promotions);
    assert_eq!(back.reason, "Promotional discount campaign");
    assert_eq!(back.message.id.0, "acc:INBOX:3");
}

#[test]
fn subscription_and_ai_digest_params_and_results_roundtrip() {
    // SubscriptionUnsubscribeParams defaults message_id to None and archive_existing to false
    let unsub_min: SubscriptionUnsubscribeParams = serde_json::from_value(serde_json::json!({
        "sender_addr": "digest@example.com"
    }))
    .unwrap();
    assert_eq!(unsub_min.sender_addr, "digest@example.com");
    assert!(unsub_min.message_id.is_none());
    assert!(!unsub_min.archive_existing);

    let unsub_full: SubscriptionUnsubscribeParams = serde_json::from_value(serde_json::json!({
        "sender_addr": "digest@example.com",
        "message_id": "acc:INBOX:9",
        "archive_existing": true
    }))
    .unwrap();
    assert_eq!(
        unsub_full.message_id.as_ref().map(|m| m.0.as_str()),
        Some("acc:INBOX:9")
    );
    assert!(unsub_full.archive_existing);

    // SubscriptionUnsubscribeResult roundtrip
    let unsub_res = SubscriptionUnsubscribeResult {
        status: "unsubscribed_one_click".to_owned(),
        sender_addr: "digest@example.com".to_owned(),
        target_url: Some("https://digest.example.com/unsub".to_owned()),
        target_mailto: None,
        archived_count: 4,
        unsubscribed_at_ts: 1_735_300_000,
    };
    let unsub_val = serde_json::to_value(&unsub_res).unwrap();
    assert_eq!(unsub_val["status"], "unsubscribed_one_click");
    assert_eq!(unsub_val["archived_count"], 4);
    let unsub_back: SubscriptionUnsubscribeResult = serde_json::from_value(unsub_val).unwrap();
    assert_eq!(unsub_back.sender_addr, "digest@example.com");
    assert_eq!(
        unsub_back.target_url.as_deref(),
        Some("https://digest.example.com/unsub")
    );
    assert!(unsub_back.target_mailto.is_none());
    assert_eq!(unsub_back.unsubscribed_at_ts, 1_735_300_000);

    // SubscriptionArchiveSenderParams / Result
    let arch_p: SubscriptionArchiveSenderParams = serde_json::from_value(serde_json::json!({
        "sender_addr": "promo@shop.example"
    }))
    .unwrap();
    assert_eq!(arch_p.sender_addr, "promo@shop.example");
    let arch_res = SubscriptionArchiveSenderResult {
        sender_addr: "promo@shop.example".to_owned(),
        archived_count: 7,
    };
    let arch_back: SubscriptionArchiveSenderResult =
        serde_json::from_value(serde_json::to_value(&arch_res).unwrap()).unwrap();
    assert_eq!(arch_back.sender_addr, "promo@shop.example");
    assert_eq!(arch_back.archived_count, 7);

    // AiDigestSubscriptionsParams defaults output_language to None
    let dig_min: AiDigestSubscriptionsParams =
        serde_json::from_value(serde_json::json!({})).unwrap();
    assert!(dig_min.output_language.is_none());

    let dig_lang: AiDigestSubscriptionsParams = serde_json::from_value(serde_json::json!({
        "output_language": "zh-CN"
    }))
    .unwrap();
    assert_eq!(dig_lang.output_language.as_deref(), Some("zh-CN"));

    // AiDigestSubscriptionsResult roundtrip
    let dig_res = AiDigestSubscriptionsResult {
        headline: "本周订阅精选".to_owned(),
        items: vec![AiSubscriptionDigestItem {
            message_id: MessageId::new("acc:INBOX:10"),
            sender_name: "TLDR Tech".to_owned(),
            subject: "Rust 1.90 Released".to_owned(),
            takeaway: "Faster incremental builds and async improvements.".to_owned(),
        }],
        generated_at_ts: 1_735_300_123,
    };
    let dig_val = serde_json::to_value(&dig_res).unwrap();
    assert_eq!(dig_val["headline"], "本周订阅精选");
    assert_eq!(dig_val["items"][0]["message_id"], "acc:INBOX:10");
    let dig_back: AiDigestSubscriptionsResult = serde_json::from_value(dig_val).unwrap();
    assert_eq!(dig_back.items.len(), 1);
    assert_eq!(dig_back.items[0].sender_name, "TLDR Tech");
    assert_eq!(dig_back.generated_at_ts, 1_735_300_123);
}

#[test]
fn mail_rule_rpc_params_and_results_roundtrip() {
    let rule = MailRule {
        id: "rule-stripe".to_owned(),
        name: "Star Stripe invoices".to_owned(),
        enabled: true,
        account_id: Some(AccountId::new("work")),
        match_mode: plume_core::RuleMatchMode::All,
        conditions: vec![plume_core::RuleCondition {
            field: plume_core::RuleConditionField::FromDomain,
            op: plume_core::RuleConditionOp::Equals,
            value: "stripe.com".to_owned(),
        }],
        actions: vec![plume_core::RuleAction {
            kind: plume_core::RuleActionKind::Star,
            value: None,
        }],
        stop_processing: true,
        priority: 0,
        hit_count: 3,
        last_hit_ts: Some(1_735_300_000),
        created_at_ts: 1_735_200_000,
        updated_at_ts: 1_735_300_000,
    };

    let upsert = RuleUpsertParams { rule: rule.clone() };
    let upsert_back: RuleUpsertParams =
        serde_json::from_value(serde_json::to_value(&upsert).unwrap()).unwrap();
    assert_eq!(upsert_back.rule, rule);

    let del: RuleDeleteParams =
        serde_json::from_value(serde_json::json!({ "rule_id": "rule-stripe" })).unwrap();
    assert_eq!(del.rule_id, "rule-stripe");

    let prev_min: RulePreviewParams = serde_json::from_value(serde_json::json!({
        "rule": rule
    }))
    .unwrap();
    assert!(prev_min.limit.is_none());

    let prev_lim: RulePreviewParams = serde_json::from_value(serde_json::json!({
        "rule": rule,
        "limit": 12
    }))
    .unwrap();
    assert_eq!(prev_lim.limit, Some(12));

    let run_p: RuleRunParams =
        serde_json::from_value(serde_json::json!({ "rule_id": "rule-stripe" })).unwrap();
    assert_eq!(run_p.rule_id, "rule-stripe");

    let ai_min: AiParseRuleParams = serde_json::from_value(serde_json::json!({
        "prompt": "把来自 Stripe 的发票邮件标星"
    }))
    .unwrap();
    assert_eq!(ai_min.prompt, "把来自 Stripe 的发票邮件标星");
    assert!(ai_min.account_id.is_none());
    assert!(ai_min.target_language.is_none());

    let ai_full: AiParseRuleParams = serde_json::from_value(serde_json::json!({
        "prompt": "Star Stripe invoices",
        "account_id": "work",
        "target_language": "en"
    }))
    .unwrap();
    assert_eq!(
        ai_full.account_id.as_ref().map(AccountId::as_str),
        Some("work")
    );
    assert_eq!(ai_full.target_language.as_deref(), Some("en"));

    let parse_res = AiParseRuleResult {
        rule: rule.clone(),
        explanation: "Matches Stripe invoices and stars them.".to_owned(),
        preview: RulePreviewResult {
            matched_count: 2,
            samples: vec![],
        },
    };
    let parse_val = serde_json::to_value(&parse_res).unwrap();
    assert_eq!(parse_val["rule"]["id"], "rule-stripe");
    assert_eq!(parse_val["preview"]["matched_count"], 2);
    let parse_back: AiParseRuleResult = serde_json::from_value(parse_val).unwrap();
    assert_eq!(parse_back.rule, rule);
    assert_eq!(
        parse_back.explanation,
        "Matches Stripe invoices and stars them."
    );
    assert_eq!(parse_back.preview.matched_count, 2);
}

#[test]
fn ai_parse_search_params_and_result_roundtrip() {
    let min: AiParseSearchParams = serde_json::from_value(serde_json::json!({
        "query": "上周 GitHub 发来的带附件未读邮件"
    }))
    .unwrap();
    assert_eq!(min.query, "上周 GitHub 发来的带附件未读邮件");
    assert!(min.locale.is_none());
    assert!(min.today_date.is_none());

    let full: AiParseSearchParams = serde_json::from_value(serde_json::json!({
        "query": "unread emails from github last week",
        "locale": "en",
        "today_date": "2026-03-15"
    }))
    .unwrap();
    assert_eq!(full.query, "unread emails from github last week");
    assert_eq!(full.locale.as_deref(), Some("en"));
    assert_eq!(full.today_date.as_deref(), Some("2026-03-15"));

    let mut parsed = StructuredSearchQuery {
        from: vec!["github".to_owned()],
        has_attachment: Some(true),
        is_read: Some(false),
        after_date: Some("2026-03-08".to_owned()),
        ..Default::default()
    };
    parsed.normalize();

    let res = AiParseSearchResult {
        structured_query: parsed.to_query_string(),
        parsed: parsed.clone(),
        explanation: "已转换为 GitHub、带附件、未读、最近 7 天筛选条件。".to_owned(),
    };
    let val = serde_json::to_value(&res).unwrap();
    assert_eq!(
        val["structured_query"],
        "from:github has:attachment is:unread after:2026-03-08"
    );
    assert_eq!(val["parsed"]["from"][0], "github");
    assert_eq!(val["parsed"]["has_attachment"], true);
    assert_eq!(val["parsed"]["is_read"], false);
    let back: AiParseSearchResult = serde_json::from_value(val).unwrap();
    assert_eq!(back, res);
}

#[test]
fn attachments_list_params_and_indexed_item_roundtrip() {
    let min: AttachmentsListParams = serde_json::from_value(serde_json::json!({})).unwrap();
    assert!(min.category.is_none());
    assert!(min.account_id.is_none());
    assert!(min.query.is_none());
    assert_eq!(min.limit, 50);
    assert_eq!(min.offset, 0);

    let full: AttachmentsListParams = serde_json::from_value(serde_json::json!({
        "category": "pdf_invoice",
        "account_id": "gmail",
        "query": "Stripe",
        "limit": 25,
        "offset": 10
    }))
    .unwrap();
    assert_eq!(full.category.as_deref(), Some("pdf_invoice"));
    assert_eq!(
        full.account_id.as_ref().map(AccountId::as_str),
        Some("gmail")
    );
    assert_eq!(full.query.as_deref(), Some("Stripe"));
    assert_eq!(full.limit, 25);
    assert_eq!(full.offset, 10);

    let item = IndexedAttachmentItem {
        message_id: MessageId::new("gmail:INBOX:110"),
        account_id: AccountId::new("gmail"),
        part_id: "stripe-receipt-pdf".to_owned(),
        filename: "Stripe-Receipt-2026-12.pdf".to_owned(),
        content_type: "application/pdf".to_owned(),
        size_bytes: 1024,
        category: AttachmentCategory::PdfInvoice,
        is_inline: false,
        sender_name: Some("Stripe Billing".to_owned()),
        sender_addr: "billing@stripe.com".to_owned(),
        subject: "Your Stripe receipt for December 2026".to_owned(),
        message_date_ts: 1_767_000_000,
    };
    let val = serde_json::to_value(&item).unwrap();
    assert_eq!(val["category"], "pdf_invoice");
    assert_eq!(val["part_id"], "stripe-receipt-pdf");
    let back: IndexedAttachmentItem = serde_json::from_value(val).unwrap();
    assert_eq!(back, item);
}

#[test]
fn ai_briefing_and_ask_inbox_params_and_results_roundtrip() {
    // AiDailyBriefingParams defaults
    let brief_min: AiDailyBriefingParams = serde_json::from_value(serde_json::json!({})).unwrap();
    assert!(brief_min.locale.is_none());
    assert!(brief_min.window_hours.is_none());
    assert!(!brief_min.force_refresh);

    let brief_full: AiDailyBriefingParams = serde_json::from_value(serde_json::json!({
        "locale": "zh-Hans",
        "window_hours": 72,
        "force_refresh": true
    }))
    .unwrap();
    assert_eq!(brief_full.locale.as_deref(), Some("zh-Hans"));
    assert_eq!(brief_full.window_hours, Some(72));
    assert!(brief_full.force_refresh);

    // AiDailyBriefingResult roundtrip via re-exported types
    let briefing = AiDailyBriefingResult {
        headline: "2 urgent replies and 1 receipt waiting".to_owned(),
        generated_at_ts: 1_767_000_000,
        window_hours: 48,
        analyzed_count: 12,
        sections: vec![BriefingSection {
            kind: BriefingSectionKind::UrgentReplies,
            title: "Urgent Replies".to_owned(),
            items: vec![BriefingItem {
                message_id: MessageId::new("work:INBOX:201"),
                sender_name: "林知遥".to_owned(),
                subject: "Re: Plume macOS 原生客户端视觉与交互定稿评审".to_owned(),
                summary: "Needs confirmation on undo send and remote tracking pixel toggle."
                    .to_owned(),
                urgency: BriefingUrgency::High,
                date_ts: 1_766_999_100,
                is_read: true,
                is_starred: true,
                is_snoozed: false,
                is_archived: false,
            }],
        }],
    };
    let brief_val = serde_json::to_value(&briefing).unwrap();
    assert_eq!(brief_val["sections"][0]["kind"], "urgent_replies");
    assert_eq!(brief_val["sections"][0]["items"][0]["urgency"], "high");
    assert_eq!(brief_val["sections"][0]["items"][0]["is_read"], true);
    assert_eq!(brief_val["sections"][0]["items"][0]["is_starred"], true);
    assert_eq!(brief_val["sections"][0]["items"][0]["is_snoozed"], false);
    assert_eq!(brief_val["sections"][0]["items"][0]["is_archived"], false);
    let brief_back: AiDailyBriefingResult = serde_json::from_value(brief_val).unwrap();
    assert_eq!(brief_back, briefing);

    // AiAskInboxParams defaults & full
    let ask_min: AiAskInboxParams = serde_json::from_value(serde_json::json!({
        "question": "林知遥发了什么附件？"
    }))
    .unwrap();
    assert_eq!(ask_min.question, "林知遥发了什么附件？");
    assert!(ask_min.account_id.is_none());
    assert!(ask_min.locale.is_none());

    let ask_full: AiAskInboxParams = serde_json::from_value(serde_json::json!({
        "question": "What bills arrived?",
        "account_id": "gmail",
        "locale": "en"
    }))
    .unwrap();
    assert_eq!(ask_full.question, "What bills arrived?");
    assert_eq!(
        ask_full.account_id.as_ref().map(AccountId::as_str),
        Some("gmail")
    );
    assert_eq!(ask_full.locale.as_deref(), Some("en"));

    // AiAskInboxResult & InboxCitation roundtrip
    let ask_res = AiAskInboxResult {
        answer: "Stripe sent a receipt for $49.00.".to_owned(),
        citations: vec![InboxCitation {
            message_id: MessageId::new("gmail:INBOX:110"),
            sender_name: "Stripe Billing".to_owned(),
            subject: "Your Stripe receipt for December 2026".to_owned(),
            snippet: "Thank you for your payment of $49.00.".to_owned(),
            date_ts: 1_766_996_100,
        }],
        retrieved_count: 1,
    };
    let ask_val = serde_json::to_value(&ask_res).unwrap();
    assert_eq!(ask_val["citations"][0]["message_id"], "gmail:INBOX:110");
    assert_eq!(ask_val["retrieved_count"], 1);
    let ask_back: AiAskInboxResult = serde_json::from_value(ask_val).unwrap();
    assert_eq!(ask_back, ask_res);
}

#[test]
fn custom_labels_rpc_params_roundtrip() {
    let label = MailLabel {
        id: "lbl-finance".to_owned(),
        name: "Finance".to_owned(),
        color: "teal".to_owned(),
        position: 1,
        message_count: 4,
        created_at_ts: 1_767_000_000,
        updated_at_ts: 1_767_000_100,
    };
    let upsert = LabelUpsertParams {
        label: label.clone(),
    };
    let upsert_back: LabelUpsertParams =
        serde_json::from_value(serde_json::to_value(&upsert).unwrap()).unwrap();
    assert_eq!(upsert_back.label, label);

    let del: LabelDeleteParams =
        serde_json::from_value(serde_json::json!({ "id": "lbl-finance" })).unwrap();
    assert_eq!(del.id, "lbl-finance");

    let set_p: MessageSetLabelsParams = serde_json::from_value(serde_json::json!({
        "message_id": "acc:INBOX:1",
        "label_ids": ["lbl-finance", "lbl-q4"]
    }))
    .unwrap();
    assert_eq!(set_p.message_id.0, "acc:INBOX:1");
    assert_eq!(set_p.label_ids, vec!["lbl-finance", "lbl-q4"]);

    let batch_min: MessagesBatchSetLabelsParams = serde_json::from_value(serde_json::json!({
        "message_ids": ["acc:INBOX:1", "acc:INBOX:2"]
    }))
    .unwrap();
    assert_eq!(batch_min.message_ids.len(), 2);
    assert!(batch_min.add_label_ids.is_empty());
    assert!(batch_min.remove_label_ids.is_empty());

    let batch_full: MessagesBatchSetLabelsParams = serde_json::from_value(serde_json::json!({
        "message_ids": ["acc:INBOX:1"],
        "add_label_ids": ["lbl-finance"],
        "remove_label_ids": ["lbl-old"]
    }))
    .unwrap();
    assert_eq!(batch_full.add_label_ids, vec!["lbl-finance"]);
    assert_eq!(batch_full.remove_label_ids, vec!["lbl-old"]);

    let list_min: MessagesListParams = serde_json::from_value(serde_json::json!({})).unwrap();
    assert!(list_min.label_id.is_none());

    let list_lbl: MessagesListParams = serde_json::from_value(serde_json::json!({
        "label_id": "lbl-finance"
    }))
    .unwrap();
    assert_eq!(list_lbl.label_id.as_deref(), Some("lbl-finance"));
}

#[test]
fn thread_mute_params_roundtrip() {
    let p = ThreadMuteParams {
        thread_id: "thread-42".to_owned(),
        muted: true,
    };
    let val = serde_json::to_value(&p).unwrap();
    assert_eq!(val["thread_id"], "thread-42");
    assert_eq!(val["muted"], true);
    let back: ThreadMuteParams = serde_json::from_value(val).unwrap();
    assert_eq!(back, p);

    let unmute: ThreadMuteParams = serde_json::from_value(serde_json::json!({
        "thread_id": "thread-42",
        "muted": false
    }))
    .unwrap();
    assert!(!unmute.muted);
}

#[test]
fn offline_queue_rpc_params_and_event_roundtrip() {
    let retry_all: OfflineQueueRetryParams = serde_json::from_value(serde_json::json!({})).unwrap();
    assert!(retry_all.mutation_id.is_none());

    let retry_one: OfflineQueueRetryParams = serde_json::from_value(serde_json::json!({
        "mutation_id": "mut-1"
    }))
    .unwrap();
    assert_eq!(retry_one.mutation_id.as_deref(), Some("mut-1"));

    let discard: OfflineQueueDiscardParams = serde_json::from_value(serde_json::json!({
        "mutation_id": "mut-2"
    }))
    .unwrap();
    assert_eq!(discard.mutation_id, "mut-2");

    let ev = DaemonEvent::OfflineQueueUpdated {
        snapshot: OfflineQueueSnapshot::default(),
    };
    let val = serde_json::to_value(&ev).unwrap();
    assert_eq!(val["type"], "offline_queue_updated");
    assert_eq!(val["snapshot"]["total_count"], 0);
    let back: DaemonEvent = serde_json::from_value(val).unwrap();
    match back {
        DaemonEvent::OfflineQueueUpdated { snapshot } => assert_eq!(snapshot.total_count, 0),
        other => panic!("unexpected event variant: {other:?}"),
    }
}

#[test]
fn security_policy_rpc_params_roundtrip() {
    let list_all: SecurityListPoliciesParams =
        serde_json::from_value(serde_json::json!({})).unwrap();
    assert!(list_all.level.is_none());

    let list_blocked: SecurityListPoliciesParams =
        serde_json::from_value(serde_json::json!({ "level": "blocked" })).unwrap();
    assert_eq!(list_blocked.level, Some(DomainTrustLevel::Blocked));

    let upsert: SecurityUpsertPolicyParams = serde_json::from_value(serde_json::json!({
        "domain": "stripe.com",
        "level": "trusted",
        "note": "Billing partner"
    }))
    .unwrap();
    assert_eq!(upsert.domain, "stripe.com");
    assert_eq!(upsert.level, DomainTrustLevel::Trusted);
    assert_eq!(upsert.note.as_deref(), Some("Billing partner"));

    let upsert_preserve_note: SecurityUpsertPolicyParams =
        serde_json::from_value(serde_json::json!({
            "domain": "stripe.com",
            "level": "suspicious"
        }))
        .unwrap();
    assert_eq!(upsert_preserve_note.domain, "stripe.com");
    assert_eq!(upsert_preserve_note.level, DomainTrustLevel::Suspicious);
    assert!(upsert_preserve_note.note.is_none());

    let del: SecurityDeletePolicyParams =
        serde_json::from_value(serde_json::json!({ "domain": "stripe.com" })).unwrap();
    assert_eq!(del.domain, "stripe.com");

    let stats: SecurityPrivacyStatsParams =
        serde_json::from_value(serde_json::json!({ "top_limit": 5 })).unwrap();
    assert_eq!(stats.top_limit, Some(5));

    let sample_stats = plume_core::PrivacyShieldStats {
        total_trackers_blocked: 12,
        messages_scanned: 8,
        messages_with_trackers: 5,
        top_tracker_hosts: vec![plume_core::TrackerHostStat {
            host: "pixel.mailtrack.io".to_owned(),
            blocked_count: 6,
            message_count: 3,
        }],
        trusted_policy_count: 1,
        suspicious_policy_count: 1,
        blocked_policy_count: 1,
    };
    let policy = plume_core::DomainTrustPolicy {
        domain: "stripe.com".to_owned(),
        level: DomainTrustLevel::Trusted,
        note: "Billing".to_owned(),
        created_at_ts: 100,
        updated_at_ts: 100,
    };
    let stats_back: plume_core::PrivacyShieldStats =
        serde_json::from_value(serde_json::to_value(&sample_stats).unwrap()).unwrap();
    assert_eq!(stats_back, sample_stats);
    let policy_back: plume_core::DomainTrustPolicy =
        serde_json::from_value(serde_json::to_value(&policy).unwrap()).unwrap();
    assert_eq!(policy_back, policy);
}
