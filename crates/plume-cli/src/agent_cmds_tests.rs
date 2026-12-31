use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use clap::Parser;
use plume_core::{
    AccountId, AccountProtocol, AccountSyncHealth, AiAskInboxResult, FolderPath, InboxCitation,
    MailCategory, MessageId, MessageUid, OfflineMutationItem, OfflineMutationKind,
    OfflineMutationPayload, OfflineMutationStatus, OfflineQueueSnapshot, ScreenerCandidate,
    ScreenerDecision, ScreenerDecisionRecord, ScreenerSummary, SubscriptionSenderSummary,
    SyncHealthReport, SyncHealthState,
};
use plume_protocol::{
    RpcRequest, RpcResponse, ScreenerDecideResult, ScreenerListPendingResult,
    SubscriptionArchiveSenderResult,
};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixListener;

use crate::agent_cmds::{
    AskOptions, CombinedHealthOutput, ScreenerAction, ScreenerCliDecision, SubscriptionsAction,
    format_ask_inbox_human, format_health_human, format_screener_decide_human,
    format_screener_pending_human, format_subscription_archive_human,
    format_subscriptions_list_human, run_ask_with_io, run_health_with_io, run_screener_with_io,
    run_subscriptions_with_io,
};
use crate::commands::{CliArgs, CliCommand, ExitCode};

async fn spawn_mock_daemon<F>(handler: F) -> (PathBuf, tokio::task::JoinHandle<()>)
where
    F: Fn(RpcRequest) -> RpcResponse + Send + Sync + 'static,
{
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let sock_path = std::env::temp_dir().join(format!("pa-{short}.sock"));
    let _ = std::fs::remove_file(&sock_path);
    let listener = UnixListener::bind(&sock_path).unwrap();
    let handler = Arc::new(handler);
    let handle = tokio::spawn(async move {
        while let Ok((stream, _)) = listener.accept().await {
            let h = Arc::clone(&handler);
            tokio::spawn(async move {
                let (reader, mut writer) = stream.into_split();
                let mut lines = BufReader::new(reader).lines();
                if let Ok(Some(line)) = lines.next_line().await
                    && let Ok(req) = serde_json::from_str::<RpcRequest>(&line)
                {
                    let resp = h(req);
                    let mut out = serde_json::to_string(&resp).unwrap();
                    out.push('\n');
                    let _ = writer.write_all(out.as_bytes()).await;
                }
            });
        }
    });
    (sock_path, handle)
}

fn cli_args_for_socket(sock: PathBuf, json_mode: bool, command: CliCommand) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: Some(sock),
        url: None,
        token_file: None,
        command,
    }
}

#[test]
fn clap_parses_ask_screener_subscriptions_and_health_commands() {
    let ask = CliArgs::try_parse_from([
        "plume",
        "--json",
        "ask",
        "Where is my invoice?",
        "--account",
        "work",
        "--window-hours",
        "48",
        "--lang",
        "zh-Hans",
        "--from",
        "alice@acme.com",
        "--vip",
        "--has-attachment",
    ])
    .unwrap();
    assert!(ask.json);
    match ask.command {
        CliCommand::Ask {
            question,
            account,
            window_hours,
            lang,
            from,
            vip,
            has_attachment,
        } => {
            assert_eq!(question, "Where is my invoice?");
            assert_eq!(account.as_deref(), Some("work"));
            assert_eq!(window_hours, Some(48));
            assert_eq!(lang.as_deref(), Some("zh-Hans"));
            assert_eq!(from.as_deref(), Some("alice@acme.com"));
            assert!(vip);
            assert!(has_attachment);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let pending =
        CliArgs::try_parse_from(["plume", "screener", "pending", "--limit", "15"]).unwrap();
    match pending.command {
        CliCommand::Screener {
            action: ScreenerAction::Pending { limit },
        } => assert_eq!(limit, 15),
        other => panic!("unexpected command: {other:?}"),
    }

    let decide = CliArgs::try_parse_from([
        "plume",
        "screener",
        "decide",
        "hello@new.example",
        "--decision",
        "feed",
    ])
    .unwrap();
    match decide.command {
        CliCommand::Screener {
            action:
                ScreenerAction::Decide {
                    sender_addr,
                    decision,
                    display_name,
                },
        } => {
            assert_eq!(sender_addr, "hello@new.example");
            assert_eq!(decision, ScreenerCliDecision::Feed);
            assert!(display_name.is_none());
        }
        other => panic!("unexpected command: {other:?}"),
    }

    // Invalid decision rejected by Clap
    assert!(
        CliArgs::try_parse_from([
            "plume",
            "screener",
            "decide",
            "hello@new.example",
            "--decision",
            "spam",
        ])
        .is_err()
    );

    let sub_list =
        CliArgs::try_parse_from(["plume", "subscriptions", "list", "--limit", "10"]).unwrap();
    match sub_list.command {
        CliCommand::Subscriptions {
            action: SubscriptionsAction::List { limit },
        } => assert_eq!(limit, 10),
        other => panic!("unexpected command: {other:?}"),
    }

    let sub_arch =
        CliArgs::try_parse_from(["plume", "subscriptions", "archive", "news@digest.example"])
            .unwrap();
    match sub_arch.command {
        CliCommand::Subscriptions {
            action: SubscriptionsAction::Archive { sender_addr },
        } => assert_eq!(sender_addr, "news@digest.example"),
        other => panic!("unexpected command: {other:?}"),
    }

    let health = CliArgs::try_parse_from(["plume", "--json", "health"]).unwrap();
    assert!(health.json);
    assert!(matches!(health.command, CliCommand::Health));

    let bare_ask = CliArgs::try_parse_from(["plume", "ask", "Any receipts?"]).unwrap();
    assert!(!bare_ask.json);
    match bare_ask.command {
        CliCommand::Ask {
            question,
            account,
            window_hours,
            lang,
            from,
            vip,
            has_attachment,
        } => {
            assert_eq!(question, "Any receipts?");
            assert!(account.is_none());
            assert!(window_hours.is_none());
            assert!(lang.is_none());
            assert!(from.is_none());
            assert!(!vip);
            assert!(!has_attachment);
        }
        other => panic!("unexpected command: {other:?}"),
    }
}

#[test]
fn human_formatters_render_populated_and_empty_states() {
    let ask_with_citations = AiAskInboxResult {
        answer: "Stripe sent INV-2026 on Monday.".to_owned(),
        citations: vec![InboxCitation {
            message_id: MessageId::new("work:INBOX:12"),
            sender_name: "Stripe Billing".to_owned(),
            subject: "Invoice INV-2026".to_owned(),
            snippet: "Your receipt for $49.00".to_owned(),
            date_ts: 1_767_000_000,
        }],
        retrieved_count: 3,
    };
    let rendered_ask = format_ask_inbox_human(&ask_with_citations);
    assert!(rendered_ask.contains("Stripe sent INV-2026 on Monday."));
    assert!(rendered_ask.contains("work:INBOX:12"));
    assert!(rendered_ask.contains("Stripe Billing"));

    let ask_empty = AiAskInboxResult {
        answer: "No matching emails found.".to_owned(),
        citations: vec![],
        retrieved_count: 0,
    };
    let rendered_empty_ask = format_ask_inbox_human(&ask_empty);
    assert!(rendered_empty_ask.contains("No matching emails found."));
    assert!(!rendered_empty_ask.contains("Citations:"));

    let empty_screener = ScreenerListPendingResult {
        candidates: vec![],
        summary: ScreenerSummary::default(),
    };
    assert!(
        format_screener_pending_human(&empty_screener)
            .to_ascii_lowercase()
            .contains("no pending")
    );

    let full_screener = ScreenerListPendingResult {
        candidates: vec![ScreenerCandidate {
            sender_address: "founder@acme.io".to_owned(),
            display_name: "Acme Founder".to_owned(),
            domain: "acme.io".to_owned(),
            message_count: 2,
            latest_message_id: "work:INBOX:99".to_owned(),
            latest_subject: "Quick partnership note".to_owned(),
            latest_snippet: "Hi there".to_owned(),
            latest_received_at: 1_767_000_000,
        }],
        summary: ScreenerSummary {
            pending_count: 1,
            approved_primary_count: 4,
            approved_feed_count: 2,
            screened_out_count: 1,
        },
    };
    let rendered_screener = format_screener_pending_human(&full_screener);
    assert!(rendered_screener.contains("founder@acme.io"));
    assert!(rendered_screener.contains("Quick partnership note"));

    let decide_res = ScreenerDecideResult {
        record: ScreenerDecisionRecord {
            sender_address: "founder@acme.io".to_owned(),
            display_name: "Acme Founder".to_owned(),
            decision: ScreenerDecision::ApprovedPrimary,
            decided_at: 1_767_000_100,
        },
        affected_messages: 2,
        summary: ScreenerSummary::default(),
    };
    let rendered_decide = format_screener_decide_human(&decide_res);
    assert!(rendered_decide.contains("founder@acme.io"));
    assert!(rendered_decide.contains("2"));

    assert!(
        format_subscriptions_list_human(&[])
            .to_ascii_lowercase()
            .contains("no subscription")
    );

    let subs = vec![SubscriptionSenderSummary {
        sender_addr: "digest@rust.org".to_owned(),
        sender_name: Some("This Week in Rust".to_owned()),
        account_id: AccountId::new("work"),
        category: MailCategory::Newsletters,
        total_count: 12,
        recent_30d_count: 4,
        unread_count: 3,
        read_rate_pct: 75,
        is_inactive: false,
        latest_message_id: MessageId::new("work:INBOX:50"),
        latest_subject: "TWiR #600".to_owned(),
        latest_date_ts: 1_767_000_000,
        unsubscribe_url: Some("https://rust.org/unsub".to_owned()),
        unsubscribe_mailto: None,
        unsubscribe_one_click: true,
        unsubscribed_at_ts: None,
    }];
    let rendered_subs = format_subscriptions_list_human(&subs);
    assert!(rendered_subs.contains("digest@rust.org"));
    assert!(rendered_subs.contains("12"));

    let arch_res = SubscriptionArchiveSenderResult {
        sender_addr: "digest@rust.org".to_owned(),
        archived_count: 9,
    };
    let rendered_arch = format_subscription_archive_human(&arch_res);
    assert!(rendered_arch.contains("digest@rust.org"));
    assert!(rendered_arch.contains("9"));

    let health = CombinedHealthOutput {
        sync_health: SyncHealthReport {
            generated_at_ts: 1_767_000_000,
            accounts: vec![AccountSyncHealth {
                account_id: AccountId::new("work"),
                display_name: "Work".to_owned(),
                email: "me@work.com".to_owned(),
                protocol: AccountProtocol::ImapSmtp,
                state: SyncHealthState::Backoff,
                idle_active: false,
                last_sync_ts: Some(1_766_999_000),
                consecutive_errors: 2,
                backoff_secs: Some(30),
                next_retry_ts: Some(1_767_000_030),
                last_error: Some("IMAP timeout".to_owned()),
            }],
        },
        offline_queue: OfflineQueueSnapshot::from_items(vec![OfflineMutationItem {
            id: "mut-1".to_owned(),
            account_id: AccountId::new("work"),
            account_display_name: Some("Work".to_owned()),
            message_id: MessageId::new("work:INBOX:1"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(1),
            subject: "Budget review".to_owned(),
            kind: OfflineMutationKind::MoveMessage,
            payload: OfflineMutationPayload::MoveMessage {
                to_folder: FolderPath::new("Archive"),
            },
            status: OfflineMutationStatus::Retrying,
            attempts: 1,
            max_attempts: 5,
            next_retry_ts: Some(1_767_000_030),
            last_error: Some("offline".to_owned()),
            created_at_ts: 1_766_999_900,
            updated_at_ts: 1_766_999_950,
        }]),
    };
    let rendered_health = format_health_human(&health);
    assert!(rendered_health.contains("me@work.com"));
    assert!(rendered_health.contains("backoff"));
    assert!(rendered_health.contains("IMAP timeout"));
    assert!(rendered_health.contains("mut-1"));
}

#[tokio::test]
async fn cli_agent_commands_dispatch_rpc_and_support_json_and_validation() {
    let seen: Arc<Mutex<Vec<(String, Value)>>> = Arc::new(Mutex::new(Vec::new()));
    let seen_clone = Arc::clone(&seen);

    let (sock, handle) = spawn_mock_daemon(move |req| {
        seen_clone
            .lock()
            .unwrap()
            .push((req.method.clone(), req.params.clone()));
        let payload = match req.method.as_str() {
            "ai.ask_inbox" => json!({
                "answer": "Found 1 invoice.",
                "citations": [],
                "retrieved_count": 1
            }),
            "screener.list_pending" => json!({
                "candidates": [],
                "summary": {
                    "pending_count": 0,
                    "approved_primary_count": 0,
                    "approved_feed_count": 0,
                    "screened_out_count": 0
                }
            }),
            "screener.decide" => json!({
                "record": {
                    "sender_address": "new@example.com",
                    "display_name": "New",
                    "decision": "approved_feed",
                    "decided_at": 1767000000
                },
                "affected_messages": 1,
                "summary": {
                    "pending_count": 0,
                    "approved_primary_count": 0,
                    "approved_feed_count": 1,
                    "screened_out_count": 0
                }
            }),
            "subscriptions.list" => json!([
                {
                    "sender_addr": "a@news.test",
                    "sender_name": "News A",
                    "account_id": "work",
                    "category": "newsletters",
                    "total_count": 5,
                    "recent_30d_count": 2,
                    "unread_count": 1,
                    "read_rate_pct": 80,
                    "is_inactive": false,
                    "latest_message_id": "work:INBOX:1",
                    "latest_subject": "Issue 1",
                    "latest_date_ts": 1767000000
                },
                {
                    "sender_addr": "b@news.test",
                    "sender_name": "News B",
                    "account_id": "work",
                    "category": "promotions",
                    "total_count": 3,
                    "recent_30d_count": 1,
                    "unread_count": 0,
                    "read_rate_pct": 100,
                    "is_inactive": false,
                    "latest_message_id": "work:INBOX:2",
                    "latest_subject": "Promo 2",
                    "latest_date_ts": 1766999000
                }
            ]),
            "subscriptions.archive_sender" => json!({
                "sender_addr": "a@news.test",
                "archived_count": 4
            }),
            "sync.health" => json!({
                "generated_at_ts": 1767000000,
                "accounts": []
            }),
            "offline_queue.list" => json!({
                "items": [],
                "pending_count": 0,
                "failed_count": 0,
                "total_count": 0
            }),
            _ => json!({}),
        };
        RpcResponse::ok(req.id, payload)
    })
    .await;

    let mut out = Vec::new();
    let mut err = Vec::new();

    // Empty question or empty --from returns Usage without hitting daemon
    let bad_ask = cli_args_for_socket(sock.clone(), true, CliCommand::Ping);
    assert_eq!(
        run_ask_with_io(&bad_ask, "   ", AskOptions::default(), &mut out, &mut err).await,
        ExitCode::Usage as i32
    );
    assert_eq!(
        run_ask_with_io(
            &bad_ask,
            "Any invoices?",
            AskOptions {
                from: Some("   "),
                ..Default::default()
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Usage as i32
    );
    // Empty sender_addr rejected without hitting daemon
    assert_eq!(
        run_screener_with_io(
            &bad_ask,
            &ScreenerAction::Decide {
                sender_addr: "  ".to_owned(),
                decision: ScreenerCliDecision::Inbox,
                display_name: None,
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Usage as i32
    );
    assert_eq!(
        run_subscriptions_with_io(
            &bad_ask,
            &SubscriptionsAction::Archive {
                sender_addr: "  ".to_owned(),
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Usage as i32
    );
    assert!(seen.lock().unwrap().is_empty());

    // Valid ask with --json and scoped filter flags (2000h passes through unchanged within 1..=8760)
    out.clear();
    let ask_args = cli_args_for_socket(sock.clone(), true, CliCommand::Ping);
    assert_eq!(
        run_ask_with_io(
            &ask_args,
            "Any Stripe receipts?",
            AskOptions {
                account: Some("work"),
                window_hours: Some(2000),
                lang: Some("en"),
                from: Some(" billing@stripe.com "),
                vip_only: true,
                has_attachment: true,
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Ok as i32
    );
    let ask_json: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(ask_json["answer"], "Found 1 invoice.");

    // Boundary clamps: > 8760 clamps to 8760, 0 clamps to 1
    out.clear();
    assert_eq!(
        run_ask_with_io(
            &ask_args,
            "Annual audit receipts?",
            AskOptions {
                window_hours: Some(10_000),
                ..Default::default()
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Ok as i32
    );
    out.clear();
    assert_eq!(
        run_ask_with_io(
            &ask_args,
            "Just arrived?",
            AskOptions {
                window_hours: Some(0),
                ..Default::default()
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Ok as i32
    );

    // Screener pending + decide
    out.clear();
    let scr_args = cli_args_for_socket(sock.clone(), true, CliCommand::Ping);
    assert_eq!(
        run_screener_with_io(
            &scr_args,
            &ScreenerAction::Pending { limit: 100 },
            &mut out,
            &mut err
        )
        .await,
        ExitCode::Ok as i32
    );
    out.clear();
    assert_eq!(
        run_screener_with_io(
            &scr_args,
            &ScreenerAction::Decide {
                sender_addr: "new@example.com".to_owned(),
                decision: ScreenerCliDecision::Feed,
                display_name: Some("New".to_owned()),
            },
            &mut out,
            &mut err
        )
        .await,
        ExitCode::Ok as i32
    );

    // Subscriptions list with --limit 1 truncates JSON output to 1
    out.clear();
    let sub_args = cli_args_for_socket(sock.clone(), true, CliCommand::Ping);
    assert_eq!(
        run_subscriptions_with_io(
            &sub_args,
            &SubscriptionsAction::List { limit: 1 },
            &mut out,
            &mut err
        )
        .await,
        ExitCode::Ok as i32
    );
    let sub_json: Vec<Value> = serde_json::from_slice(&out).unwrap();
    assert_eq!(sub_json.len(), 1);

    // Subscriptions archive
    out.clear();
    assert_eq!(
        run_subscriptions_with_io(
            &sub_args,
            &SubscriptionsAction::Archive {
                sender_addr: "a@news.test".to_owned()
            },
            &mut out,
            &mut err
        )
        .await,
        ExitCode::Ok as i32
    );

    // Health with --json combines sync_health + offline_queue
    out.clear();
    let health_args = cli_args_for_socket(sock.clone(), true, CliCommand::Health);
    assert_eq!(
        run_health_with_io(&health_args, &mut out, &mut err).await,
        ExitCode::Ok as i32
    );
    let health_json: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(health_json["sync_health"]["generated_at_ts"], 1767000000);
    assert_eq!(health_json["offline_queue"]["total_count"], 0);

    let recorded = seen.lock().unwrap().clone();
    assert_eq!(recorded[0].0, "ai.ask_inbox");
    assert_eq!(recorded[0].1["window_hours"], 2000);
    assert_eq!(recorded[0].1["locale"], "en");
    assert_eq!(recorded[0].1["sender"], "billing@stripe.com");
    assert_eq!(recorded[0].1["vip_only"], true);
    assert_eq!(recorded[0].1["has_attachment"], true);
    assert_eq!(recorded[1].0, "ai.ask_inbox");
    assert_eq!(recorded[1].1["window_hours"], 8760);
    assert_eq!(recorded[2].0, "ai.ask_inbox");
    assert_eq!(recorded[2].1["window_hours"], 1);
    assert_eq!(
        recorded[3],
        ("screener.list_pending".to_owned(), json!({ "limit": 50 }))
    );
    assert_eq!(recorded[4].0, "screener.decide");
    assert_eq!(recorded[4].1["decision"], "approved_feed");
    assert_eq!(recorded[5].0, "subscriptions.list");
    assert_eq!(
        recorded[6],
        (
            "subscriptions.archive_sender".to_owned(),
            json!({ "sender_addr": "a@news.test" })
        )
    );
    assert_eq!(recorded[7].0, "sync.health");
    assert_eq!(recorded[8].0, "offline_queue.list");

    handle.abort();
    let _ = std::fs::remove_file(&sock);
}

#[tokio::test]
async fn ask_defaults_whitespace_from_and_human_output() {
    let seen: Arc<Mutex<Vec<(String, Value)>>> = Arc::new(Mutex::new(Vec::new()));
    let seen_clone = Arc::clone(&seen);

    let (sock, handle) = spawn_mock_daemon(move |req| {
        seen_clone
            .lock()
            .unwrap()
            .push((req.method.clone(), req.params.clone()));
        let question = req.params["question"].as_str().unwrap_or_default();
        let payload = if question.contains("nothing") {
            json!({
                "answer": "No matching emails found.",
                "citations": [],
                "retrieved_count": 0
            })
        } else {
            json!({
                "answer": "Stripe sent receipt #42.",
                "citations": [{
                    "message_id": "work:INBOX:42",
                    "sender_name": "Stripe Billing",
                    "subject": "Receipt #42",
                    "snippet": "Paid $19.00",
                    "date_ts": 1767000000
                }],
                "retrieved_count": 1
            })
        };
        RpcResponse::ok(req.id, payload)
    })
    .await;

    let human_args = cli_args_for_socket(sock.clone(), false, CliCommand::Ping);
    let mut out = Vec::new();
    let mut err = Vec::new();

    // Whitespace-only --from is rejected in human mode without hitting daemon
    assert_eq!(
        run_ask_with_io(
            &human_args,
            "Any receipts?",
            AskOptions {
                from: Some("   "),
                ..Default::default()
            },
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Usage as i32
    );
    assert!(out.is_empty());
    assert!(String::from_utf8_lossy(&err).contains("--from must not be empty"));
    assert!(seen.lock().unwrap().is_empty());

    // Default omitted options omit optional filter keys and render citations in human mode
    out.clear();
    err.clear();
    assert_eq!(
        run_ask_with_io(
            &human_args,
            "  Any Stripe receipt?  ",
            AskOptions::default(),
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Ok as i32
    );
    assert!(err.is_empty());
    let stdout_cited = String::from_utf8(out.clone()).unwrap();
    assert!(stdout_cited.contains("Stripe sent receipt #42."));
    assert!(stdout_cited.contains("Citations:"));
    assert!(stdout_cited.contains("[work:INBOX:42] Stripe Billing — Receipt #42"));
    assert!(stdout_cited.contains("(retrieved 1 local email(s))"));

    // Empty citations edge case renders cleanly without "Citations:" section
    out.clear();
    err.clear();
    assert_eq!(
        run_ask_with_io(
            &human_args,
            "Any nothing?",
            AskOptions::default(),
            &mut out,
            &mut err,
        )
        .await,
        ExitCode::Ok as i32
    );
    assert!(err.is_empty());
    let stdout_empty = String::from_utf8(out).unwrap();
    assert!(stdout_empty.contains("No matching emails found."));
    assert!(stdout_empty.contains("(retrieved 0 local email(s))"));
    assert!(!stdout_empty.contains("Citations:"));

    let recorded = seen.lock().unwrap().clone();
    assert_eq!(recorded.len(), 2);
    assert_eq!(
        recorded[0],
        (
            "ai.ask_inbox".to_owned(),
            json!({ "question": "Any Stripe receipt?" })
        )
    );
    assert_eq!(
        recorded[1],
        (
            "ai.ask_inbox".to_owned(),
            json!({ "question": "Any nothing?" })
        )
    );

    handle.abort();
    let _ = std::fs::remove_file(&sock);
}
