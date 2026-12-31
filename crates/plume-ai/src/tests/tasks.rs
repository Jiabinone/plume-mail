use plume_core::{AiConfig, CoreError, MailCategory, OpenAiProtocol};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::{
    AiClassification, AiClient, AiOtpResult, AiSubscriptionDigestOutput, SubscriptionDigestInput,
    parse_ai_otp_output,
};

#[tokio::test]
async fn classify_message_parses_fenced_json_and_falls_back_on_invalid_category() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"```json\n{\"category\":\"promotions\",\"reason\":\"限时促销折扣广告邮件\"}\n```"}}]}"#,
            r#"{"choices":[{"message":{"content":"{\"category\":\"unknown_bucket\",\"reason\":\"Ambiguous commercial outreach\"}"}}]}"#,
            r#"{"choices":[{"message":{"content":"Looks like a direct personal note"}}]}"#,
        ];
        for body in replies {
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
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    // 1. Valid fenced JSON with explicit zh-CN output_language
    let res1: AiClassification = client
        .classify_message(
            "双十一满减优惠券限时领",
            "商城活动 <deals@shop.example>",
            "全场5折起，点击立即抢购。",
            Some("zh-CN"),
        )
        .await
        .unwrap();
    assert_eq!(res1.category, plume_core::MailCategory::Promotions);
    assert_eq!(res1.reason, "限时促销折扣广告邮件");

    // 2. Invalid category falls back safely to Primary
    let res2 = client
        .classify_message(
            "Quick intro",
            "sales@vendor.io",
            "Would love to show you our SaaS platform.",
            Some("en"),
        )
        .await
        .unwrap();
    assert_eq!(res2.category, plume_core::MailCategory::Primary);
    assert_eq!(res2.reason, "Ambiguous commercial outreach");

    // 3. Plain non-JSON response falls back safely to Primary
    let res3 = client
        .classify_message("Lunch?", "friend@example.com", "Free at noon?", None)
        .await
        .unwrap();
    assert_eq!(res3.category, plume_core::MailCategory::Primary);
    assert_eq!(res3.reason, "Looks like a direct personal note");

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 3);
    assert!(reqs[0].contains("Simplified Chinese (zh-CN)"));
    assert!(reqs[0].contains("deals@shop.example"));
    assert!(reqs[1].contains("English"));
    assert!(reqs[2].contains("email's language"));
}

#[tokio::test]
async fn digest_subscriptions_parses_fenced_json_handles_fallback_and_empty_input() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"```json\n{\"headline\":\"今日 2 份科技订阅核心动态\",\"items\":[{\"message_id\":\"acc:INBOX:10\",\"sender_name\":\"TLDR Tech\",\"subject\":\"Rust 1.90\",\"takeaway\":\"增量编译提速 30%，async 生态进一步完善。\"},{\"message_id\":\"acc:INBOX:11\",\"sender_name\":\"Stratechery\",\"subject\":\"AI Hardware\",\"takeaway\":\"端侧推理芯片竞争转向能效比与本地隐私。\"}]}\n```"}}]}"#,
            r#"{"choices":[{"message":{"content":"Here is a quick summary of your unread newsletters.\n- Rust 1.90 shipped faster incremental builds."}}]}"#,
        ];
        for body in replies {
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
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    // 0. Empty input short-circuits without hitting server
    let empty = client
        .digest_subscriptions(&[], Some("zh-CN"))
        .await
        .unwrap();
    assert!(empty.headline.is_empty());
    assert!(empty.items.is_empty());

    let inputs = [
        SubscriptionDigestInput {
            message_id: "acc:INBOX:10",
            sender_name: "TLDR Tech",
            subject: "Rust 1.90",
            snippet: "Incremental compilation is 30% faster in Rust 1.90.",
        },
        SubscriptionDigestInput {
            message_id: "acc:INBOX:11",
            sender_name: "Stratechery",
            subject: "AI Hardware",
            snippet: "Local inference shifts toward efficiency and privacy.",
        },
    ];

    // 1. Valid fenced JSON response with zh-CN output_language
    let res1: AiSubscriptionDigestOutput = client
        .digest_subscriptions(&inputs, Some("zh-CN"))
        .await
        .unwrap();
    assert_eq!(res1.headline, "今日 2 份科技订阅核心动态");
    assert_eq!(res1.items.len(), 2);
    assert_eq!(res1.items[0].message_id, "acc:INBOX:10");
    assert_eq!(res1.items[0].sender_name, "TLDR Tech");
    assert_eq!(
        res1.items[0].takeaway,
        "增量编译提速 30%，async 生态进一步完善。"
    );
    assert_eq!(res1.items[1].message_id, "acc:INBOX:11");

    // 2. Non-JSON response degrades gracefully without failing
    let res2 = client
        .digest_subscriptions(&inputs, Some("en"))
        .await
        .unwrap();
    assert_eq!(
        res2.headline,
        "Here is a quick summary of your unread newsletters."
    );
    assert_eq!(res2.items.len(), 2);
    assert_eq!(res2.items[0].message_id, "acc:INBOX:10");
    assert_eq!(
        res2.items[0].takeaway,
        "Incremental compilation is 30% faster in Rust 1.90."
    );

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 2);
    assert!(reqs[0].contains("Simplified Chinese (zh-CN)"));
    assert!(reqs[0].contains("acc:INBOX:10"));
    assert!(reqs[0].contains("TLDR Tech"));
    assert!(reqs[1].contains("English"));
}

#[tokio::test]
async fn parse_mail_rule_parses_fenced_json_and_rejects_invalid_or_destructive_rules() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"```json\n{\"name\":\"Stripe 发票自动标星\",\"match_mode\":\"all\",\"conditions\":[{\"field\":\"from_domain\",\"op\":\"equals\",\"value\":\"stripe.com\"},{\"field\":\"subject\",\"op\":\"contains\",\"value\":\"Invoice\"}],\"actions\":[{\"kind\":\"star\",\"value\":null},{\"kind\":\"set_category\",\"value\":\"primary\"}],\"stop_processing\":true,\"explanation\":\"自动将来自 Stripe 且主题包含 Invoice 的邮件标星并归类为主要。\"}\n```"}}]}"#,
            r#"{"choices":[{"message":{"content":"{\"name\":\"Delete spam\",\"match_mode\":\"all\",\"conditions\":[{\"field\":\"category\",\"op\":\"is\",\"value\":\"promotions\"}],\"actions\":[{\"kind\":\"delete\",\"value\":null}],\"stop_processing\":false,\"explanation\":\"Deletes promo emails\"}"}}]}"#,
            r#"{"choices":[{"message":{"content":"{\"name\":\"Broken rule\",\"match_mode\":\"all\",\"conditions\":[],\"actions\":[{\"kind\":\"star\",\"value\":null}],\"stop_processing\":false,\"explanation\":\"Missing conditions\"}"}}]}"#,
        ];
        for body in replies {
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
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    // 0. Empty prompt is rejected before hitting the server
    let empty_err = client
        .parse_mail_rule("   ", None, &[], Some("zh-CN"))
        .await
        .unwrap_err();
    assert!(matches!(empty_err, CoreError::InvalidArgument(_)));

    // 1. Valid fenced JSON returns a validated MailRule draft + explanation
    let folders = vec![
        "INBOX".to_owned(),
        "Archive".to_owned(),
        "Finance".to_owned(),
    ];
    let (rule, explanation) = client
        .parse_mail_rule(
            "把所有来自 Stripe 且主题含 Invoice 的邮件标星并归类为主要",
            Some(plume_core::AccountId::new("work")),
            &folders,
            Some("zh-CN"),
        )
        .await
        .unwrap();
    assert!(!rule.id.is_empty());
    assert_eq!(rule.name, "Stripe 发票自动标星");
    assert!(rule.enabled);
    assert_eq!(
        rule.account_id.as_ref().map(plume_core::AccountId::as_str),
        Some("work")
    );
    assert_eq!(rule.match_mode, plume_core::RuleMatchMode::All);
    assert_eq!(rule.conditions.len(), 2);
    assert_eq!(rule.actions.len(), 2);
    assert!(rule.stop_processing);
    assert!(rule.created_at_ts > 0);
    assert_eq!(rule.updated_at_ts, rule.created_at_ts);
    assert_eq!(
        explanation,
        "自动将来自 Stripe 且主题包含 Invoice 的邮件标星并归类为主要。"
    );
    assert!(plume_core::validate_rule(&rule).is_ok());

    // 2. Unsupported destructive action (`delete`) is rejected cleanly
    let delete_err = client
        .parse_mail_rule("Delete all promotions", None, &[], Some("en"))
        .await
        .unwrap_err();
    assert!(
        matches!(
            delete_err,
            CoreError::Protocol(_) | CoreError::InvalidArgument(_)
        ),
        "expected protocol/invalid error for unsupported action, got {delete_err:?}"
    );

    // 3. Semantically invalid rule (empty conditions) is rejected by validate_rule
    let invalid_err = client
        .parse_mail_rule("Star everything", None, &[], Some("en"))
        .await
        .unwrap_err();
    assert!(matches!(invalid_err, CoreError::InvalidArgument(_)));

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 3);
    assert!(reqs[0].contains("Finance"));
    assert!(reqs[0].contains("Simplified Chinese (zh-CN)"));
    assert!(reqs[0].contains("NEVER output delete"));
}

#[tokio::test]
async fn parse_mail_rule_normalizes_loose_ai_fields_and_values() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let body = r#"{"choices":[{"message":{"content":"{\"name\":\"  Clean promo newsletters  \",\"match_mode\":\"all\",\"conditions\":[{\"field\":\"from_domain\",\"op\":\"is\",\"value\":\"@Stripe.COM\"},{\"field\":\"has_attachment\",\"op\":\"equals\",\"value\":\"TRUE\"},{\"field\":\"category\",\"op\":\"equals\",\"value\":\"promo\"}],\"actions\":[{\"kind\":\"star\",\"value\":\"ignored\"},{\"kind\":\"set_category\",\"value\":\"newsletter\"},{\"kind\":\"mark_needs_reply\",\"value\":\" FALSE \"}],\"stop_processing\":false,\"explanation\":\"  Canonicalizes loose AI output.  \"}"}}]}"#;
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let _ = sock.read(&mut buf).await.unwrap();
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    let (rule, explanation) = client
        .parse_mail_rule("Normalize promo newsletters", None, &[], Some("en"))
        .await
        .unwrap();

    assert_eq!(rule.name, "Clean promo newsletters");
    assert_eq!(explanation, "Canonicalizes loose AI output.");
    assert_eq!(rule.conditions[0].op, plume_core::RuleConditionOp::Equals);
    assert_eq!(rule.conditions[0].value, "stripe.com");
    assert_eq!(rule.conditions[1].op, plume_core::RuleConditionOp::Is);
    assert_eq!(rule.conditions[1].value, "true");
    assert_eq!(rule.conditions[2].op, plume_core::RuleConditionOp::Is);
    assert_eq!(rule.conditions[2].value, "promotions");
    assert_eq!(rule.actions[0].value, None);
    assert_eq!(rule.actions[1].value.as_deref(), Some("newsletters"));
    assert_eq!(rule.actions[2].value.as_deref(), Some("false"));
    assert!(plume_core::validate_rule(&rule).is_ok());
}

#[tokio::test]
async fn parse_search_query_parses_strict_and_fenced_json_and_rejects_empty() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"{\"from\":[\"github\"],\"to\":[],\"has_attachment\":true,\"is_read\":false,\"is_starred\":null,\"category\":null,\"after_date\":\"2026-03-08\",\"before_date\":null,\"account\":\"Personal Gmail\",\"text_terms\":[\"release\"],\"explanation\":\"筛选 Personal Gmail 中最近 7 天来自 GitHub 的带附件未读邮件。\"}"}}]}"#,
            r#"{"choices":[{"message":{"content":"```json\n{\"from\":[\"stripe\"],\"to\":[\"finance@company.com\"],\"has_attachment\":true,\"is_read\":null,\"is_starred\":true,\"category\":\"promo\",\"after\":\"2026/03/01\",\"before\":\"2026-03-15\",\"account\":null,\"text_terms\":[\"invoice\"],\"explanation\":\"Filters starred Stripe promotional emails with attachments in early March.\"}\n```"}}]}"#,
        ];
        for body in replies {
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
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    // 0. Empty query rejected before hitting server
    let empty_err = client
        .parse_search_query("   ", "2026-03-15", &[], Some("zh-CN"))
        .await
        .unwrap_err();
    assert!(matches!(empty_err, CoreError::InvalidArgument(_)));

    // 1. Strict JSON with account hints and locale
    let accounts = vec![(
        "gmail".to_owned(),
        "Personal Gmail".to_owned(),
        "me@gmail.com".to_owned(),
    )];
    let res1 = client
        .parse_search_query(
            "上周 Personal Gmail 里 GitHub 发来的带附件未读 release 邮件",
            "2026-03-15",
            &accounts,
            Some("zh-CN"),
        )
        .await
        .unwrap();
    assert_eq!(res1.parsed.from, vec!["github"]);
    assert_eq!(res1.parsed.has_attachment, Some(true));
    assert_eq!(res1.parsed.is_read, Some(false));
    assert_eq!(res1.parsed.after_date.as_deref(), Some("2026-03-08"));
    assert_eq!(res1.parsed.after_ts, Some(1_772_928_000)); // 2026-03-08T00:00:00Z
    assert_eq!(res1.parsed.account.as_deref(), Some("Personal Gmail"));
    assert_eq!(res1.parsed.text_terms, vec!["release"]);
    assert_eq!(
        res1.structured_query,
        r#"from:github has:attachment is:unread after:2026-03-08 account:"Personal Gmail" release"#
    );
    assert_eq!(
        res1.explanation,
        "筛选 Personal Gmail 中最近 7 天来自 GitHub 的带附件未读邮件。"
    );

    // 2. Markdown-fenced JSON with after/before aliases and loose category
    let res2 = client
        .parse_search_query(
            "starred stripe promo invoices with attachment in early March",
            "2026-03-15",
            &accounts,
            Some("en"),
        )
        .await
        .unwrap();
    assert_eq!(res2.parsed.from, vec!["stripe"]);
    assert_eq!(res2.parsed.to, vec!["finance@company.com"]);
    assert_eq!(res2.parsed.has_attachment, Some(true));
    assert_eq!(res2.parsed.is_starred, Some(true));
    assert_eq!(res2.parsed.category, Some(MailCategory::Promotions));
    assert_eq!(res2.parsed.after_date.as_deref(), Some("2026-03-01"));
    assert_eq!(res2.parsed.before_date.as_deref(), Some("2026-03-15"));
    assert_eq!(res2.parsed.before_ts, Some(1_773_619_199)); // 2026-03-15T23:59:59Z
    assert_eq!(
        res2.structured_query,
        "from:stripe to:finance@company.com has:attachment is:starred category:promotions after:2026-03-01 before:2026-03-15 invoice"
    );

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 2);
    assert!(reqs[0].contains("2026-03-15"));
    assert!(reqs[0].contains("Personal Gmail"));
    assert!(reqs[0].contains("me@gmail.com"));
    assert!(reqs[0].contains("Simplified Chinese (zh-CN)"));
}

#[tokio::test]
async fn parse_search_query_sanitizes_invalid_dates_categories_and_blank_fields() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let body = r#"{"choices":[{"message":{"content":"{\"from\":[\"  github  \",\" \"],\"to\":[\"\"],\"has_attachment\":false,\"is_read\":null,\"is_starred\":false,\"category\":\"unknown-cat\",\"after_date\":\"2023-02-29\",\"before_date\":\"not-a-date\",\"account\":\"   \",\"text_terms\":[\"  WAL  \",\"\"],\"explanation\":\"   \"}"}}]}"#;
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let _ = sock.read(&mut buf).await.unwrap();
        let resp = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            body.len(),
            body
        );
        sock.write_all(resp.as_bytes()).await.unwrap();
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    let res = client
        .parse_search_query("github WAL", "2026-03-15", &[], Some("en"))
        .await
        .unwrap();
    assert_eq!(res.parsed.from, vec!["github"]);
    assert!(res.parsed.to.is_empty());
    assert_eq!(res.parsed.has_attachment, None);
    assert_eq!(res.parsed.is_starred, None);
    assert_eq!(res.parsed.category, None);
    assert_eq!(res.parsed.after_date, None);
    assert_eq!(res.parsed.after_ts, None);
    assert_eq!(res.parsed.before_date, None);
    assert_eq!(res.parsed.before_ts, None);
    assert_eq!(res.parsed.account, None);
    assert_eq!(res.parsed.text_terms, vec!["WAL"]);
    assert_eq!(res.structured_query, "from:github WAL");
    assert!(!res.explanation.is_empty());
}

#[tokio::test]
async fn parse_search_query_tolerates_null_fields_scalar_strings_and_surrounding_prose() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"Sure, here is the structured search:\n{\"from\":\"github\",\"to\":null,\"has_attachment\":true,\"is_read\":false,\"is_starred\":null,\"category\":\"subscriptions\",\"after_date\":null,\"before_date\":null,\"account\":null,\"text_terms\":\"invoice\",\"explanation\":null}\nHope that helps!"}}]}"#,
            r#"{"choices":[{"message":{"content":"Here is the JSON:\n```json\n{\"from\":null,\"to\":\"alice@example.com\",\"text_terms\":null,\"category\":\"notification\",\"explanation\":\"Matches updates sent to Alice.\"}\n```\nDone."}}]}"#,
        ];
        for body in replies {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    let res1 = client
        .parse_search_query("github unread invoice", "2026-03-15", &[], Some("en"))
        .await
        .unwrap();
    assert_eq!(res1.parsed.from, vec!["github"]);
    assert!(res1.parsed.to.is_empty());
    assert_eq!(res1.parsed.has_attachment, Some(true));
    assert_eq!(res1.parsed.is_read, Some(false));
    assert_eq!(res1.parsed.category, Some(MailCategory::Newsletters));
    assert_eq!(res1.parsed.text_terms, vec!["invoice"]);
    assert_eq!(
        res1.structured_query,
        "from:github has:attachment is:unread category:newsletters invoice"
    );
    assert_eq!(res1.explanation, res1.structured_query);

    let res2 = client
        .parse_search_query("updates to alice", "2026-03-15", &[], Some("en"))
        .await
        .unwrap();
    assert!(res2.parsed.from.is_empty());
    assert_eq!(res2.parsed.to, vec!["alice@example.com"]);
    assert!(res2.parsed.text_terms.is_empty());
    assert_eq!(res2.parsed.category, Some(MailCategory::Updates));
    assert_eq!(
        res2.structured_query,
        "to:alice@example.com category:updates"
    );
    assert_eq!(res2.explanation, "Matches updates sent to Alice.");
}

#[test]
fn parse_ai_otp_output_handles_valid_fenced_and_invalid_responses() {
    let valid =
        parse_ai_otp_output(r#"{"is_otp": true, "code": "527695", "service": "Microsoft"}"#);
    assert_eq!(
        valid,
        AiOtpResult {
            is_otp: true,
            code: Some("527695".to_owned()),
            service: Some("Microsoft".to_owned()),
        }
    );

    let fenced = parse_ai_otp_output(
        "```json\n{\"is_otp\": true, \"code\": \" 849-201 \", \"service\": \"Linear\"}\n```",
    );
    assert!(fenced.is_otp);
    assert_eq!(fenced.code.as_deref(), Some("849-201"));
    assert_eq!(fenced.service.as_deref(), Some("Linear"));

    let non_otp =
        parse_ai_otp_output(r#"{"is_otp": false, "code": "98052", "service": "Microsoft"}"#);
    assert!(!non_otp.is_otp);
    assert!(non_otp.code.is_none());

    let malformed = parse_ai_otp_output("Sorry, I cannot extract a code.");
    assert!(!malformed.is_otp);
    assert!(malformed.code.is_none());
}
