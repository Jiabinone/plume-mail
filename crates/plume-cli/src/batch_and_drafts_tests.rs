use std::sync::{Arc, Mutex};

use clap::Parser;
use plume_core::{
    AccountId, EmailAddress, FolderInfo, FolderPath, MailCategory, MessageId, MessageSummary,
    MessageUid, SpecialUse,
};
use plume_protocol::{DraftSavedResult, ERR_NOT_FOUND, RpcRequest, RpcResponse};
use serde_json::{Value, json};
use time::macros::datetime;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::batch_and_drafts::{
    BatchAction, BatchCommandArgs, DraftsAction, parse_time_spec, resolve_target_timestamp,
    run_batch_with_io, run_drafts_with_io,
};
use crate::commands::{CliArgs, CliCommand, ExitCode, build_rpc_request_with_now};

fn sample_msg(id: &str, account: &str, subject: &str, is_draft: bool) -> MessageSummary {
    MessageSummary {
        id: MessageId::new(id),
        account_id: AccountId::new(account),
        folder_path: FolderPath::new(if is_draft { "Drafts" } else { "INBOX" }),
        uid: MessageUid(10),
        message_id_header: Some(format!("<{id}@example.test>")),
        thread_id: format!("t-{id}"),
        subject: subject.to_owned(),
        from: EmailAddress::new(Some("Alice".to_owned()), "alice@example.test"),
        to: vec![EmailAddress::new(None, "bob@example.test")],
        date_ts: 1_777_629_600,
        snippet: "Draft or message snippet".to_owned(),
        is_read: false,
        is_starred: false,
        is_draft,
        has_attachments: false,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        category: MailCategory::Primary,
        category_source: "rule".to_owned(),
        unsubscribe_url: None,
        unsubscribe_mailto: None,
        unsubscribe_one_click: false,
        is_vip: false,
        is_pinned: false,
        is_muted: false,
        labels: vec![],
    }
}

fn make_http_args(url: Option<String>, json_mode: bool, command: CliCommand) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: None,
        url,
        token_file: None,
        command,
    }
}

async fn spawn_mock_http_rpc_server<F>(
    expected_requests: usize,
    handler: F,
) -> (
    String,
    Arc<Mutex<Vec<(String, Value)>>>,
    tokio::task::JoinHandle<()>,
)
where
    F: Fn(&RpcRequest) -> RpcResponse + Send + Sync + 'static,
{
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let recorded = Arc::new(Mutex::new(Vec::new()));
    let recorded_clone = Arc::clone(&recorded);
    let handler = Arc::new(handler);

    let handle = tokio::spawn(async move {
        for _ in 0..expected_requests {
            let (mut stream, _) = listener.accept().await.unwrap();
            let mut buf = Vec::new();
            let mut tmp = [0u8; 4096];
            let header_end;
            loop {
                let n = stream.read(&mut tmp).await.unwrap();
                assert!(n > 0, "unexpected EOF reading HTTP request");
                buf.extend_from_slice(&tmp[..n]);
                if let Some(pos) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
                    header_end = pos + 4;
                    break;
                }
            }
            let headers = String::from_utf8_lossy(&buf[..header_end]);
            let content_len = headers
                .lines()
                .find_map(|line| {
                    let (k, v) = line.split_once(':')?;
                    if k.eq_ignore_ascii_case("content-length") {
                        v.trim().parse::<usize>().ok()
                    } else {
                        None
                    }
                })
                .unwrap_or(0);
            while buf.len() < header_end + content_len {
                let n = stream.read(&mut tmp).await.unwrap();
                assert!(n > 0, "unexpected EOF reading HTTP body");
                buf.extend_from_slice(&tmp[..n]);
            }
            let body = &buf[header_end..header_end + content_len];
            let req: RpcRequest = serde_json::from_slice(body).unwrap();
            recorded_clone
                .lock()
                .unwrap()
                .push((req.method.clone(), req.params.clone()));
            let resp = handler(&req);
            let resp_body = serde_json::to_string(&resp).unwrap();
            let http_resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                resp_body.len(),
                resp_body
            );
            stream.write_all(http_resp.as_bytes()).await.unwrap();
            stream.flush().await.unwrap();
        }
    });

    (format!("http://{addr}"), recorded, handle)
}

#[test]
fn parse_time_spec_handles_relative_durations_and_rejects_zero_or_negative() {
    let now = datetime!(2026-05-01 10:00:00 UTC).unix_timestamp();

    assert_eq!(parse_time_spec("30m", now).unwrap(), now + 30 * 60);
    assert_eq!(parse_time_spec("2H", now).unwrap(), now + 2 * 3600);
    assert_eq!(parse_time_spec("1h30m", now).unwrap(), now + 5400);
    assert_eq!(parse_time_spec("1h 30m", now).unwrap(), now + 5400);
    assert_eq!(parse_time_spec("3d", now).unwrap(), now + 3 * 86_400);
    assert_eq!(parse_time_spec("1w", now).unwrap(), now + 7 * 86_400);

    assert!(parse_time_spec("", now).is_err());
    assert!(parse_time_spec("0m", now).is_err());
    assert!(parse_time_spec("0h0m", now).is_err());
    assert!(parse_time_spec("-30m", now).is_err());
    assert!(parse_time_spec("abc", now).is_err());
    assert!(parse_time_spec("99999999999999999w", now).is_err());
}

#[test]
fn parse_time_spec_handles_rfc3339_and_rejects_past_timestamps() {
    let now = datetime!(2026-05-01 10:00:00 UTC).unix_timestamp();

    let utc_target = datetime!(2026-05-02 09:00:00 UTC).unix_timestamp();
    assert_eq!(
        parse_time_spec("2026-05-02T09:00:00Z", now).unwrap(),
        utc_target
    );

    let offset_target = datetime!(2026-05-01 09:00:00 +08:00).unix_timestamp();
    // 09:00 +08:00 is 01:00 UTC (in the past relative to 10:00 UTC)
    assert!(offset_target <= now);
    assert!(parse_time_spec("2026-05-01T09:00:00+08:00", now).is_err());

    let future_offset = datetime!(2026-05-02 09:00:00 +08:00).unix_timestamp();
    assert_eq!(
        parse_time_spec("2026-05-02T09:00:00+08:00", now).unwrap(),
        future_offset
    );

    // Exact equality with now_ts is rejected as non-future
    assert!(parse_time_spec("2026-05-01T10:00:00Z", now).is_err());
}

#[test]
fn parse_time_spec_handles_natural_presets_deterministically() {
    // 2026-05-01 is Friday
    let morning = datetime!(2026-05-01 10:00:00 UTC).unix_timestamp();
    assert_eq!(
        parse_time_spec("tonight", morning).unwrap(),
        datetime!(2026-05-01 20:00:00 UTC).unix_timestamp()
    );
    assert_eq!(
        parse_time_spec("今晚", morning).unwrap(),
        datetime!(2026-05-01 20:00:00 UTC).unix_timestamp()
    );
    assert_eq!(
        parse_time_spec("tomorrow", morning).unwrap(),
        datetime!(2026-05-02 09:00:00 UTC).unix_timestamp()
    );
    assert_eq!(
        parse_time_spec("明天", morning).unwrap(),
        datetime!(2026-05-02 09:00:00 UTC).unix_timestamp()
    );
    assert_eq!(
        parse_time_spec("Tomorrow 9AM", morning).unwrap(),
        datetime!(2026-05-02 09:00:00 UTC).unix_timestamp()
    );
    // Friday -> next Monday is 2026-05-04
    assert_eq!(
        parse_time_spec("next week", morning).unwrap(),
        datetime!(2026-05-04 09:00:00 UTC).unix_timestamp()
    );
    assert_eq!(
        parse_time_spec("下周", morning).unwrap(),
        datetime!(2026-05-04 09:00:00 UTC).unix_timestamp()
    );

    // Late evening rolls tonight forward so result stays strictly in the future
    let late = datetime!(2026-05-01 22:30:00 UTC).unix_timestamp();
    assert!(parse_time_spec("tonight", late).unwrap() > late);

    // Monday -> next week is +7 days (next Monday)
    let monday = datetime!(2026-05-04 10:00:00 UTC).unix_timestamp();
    assert_eq!(
        parse_time_spec("next week", monday).unwrap(),
        datetime!(2026-05-11 09:00:00 UTC).unix_timestamp()
    );
}

#[test]
fn resolve_target_timestamp_enforces_exclusivity_and_preserves_legacy_ts() {
    let now = datetime!(2026-05-01 10:00:00 UTC).unix_timestamp();

    assert_eq!(
        resolve_target_timestamp(Some(1_700_000_000), None, None, now).unwrap(),
        1_700_000_000
    );
    assert_eq!(
        resolve_target_timestamp(None, Some("2h"), None, now).unwrap(),
        now + 7200
    );
    assert_eq!(
        resolve_target_timestamp(None, None, Some("tomorrow 9am"), now).unwrap(),
        datetime!(2026-05-02 09:00:00 UTC).unix_timestamp()
    );

    assert!(resolve_target_timestamp(None, None, None, now).is_err());
    assert!(resolve_target_timestamp(Some(123), Some("1h"), None, now).is_err());
    assert!(resolve_target_timestamp(None, Some("1h"), Some("tonight"), now).is_err());
    assert!(resolve_target_timestamp(Some(123), None, Some("tonight"), now).is_err());
}

#[test]
fn snooze_and_followup_cli_parsing_and_request_building_remain_backward_compatible() {
    let now = datetime!(2026-05-01 10:00:00 UTC).unix_timestamp();

    let legacy_snooze =
        CliArgs::try_parse_from(["plume", "snooze", "m1", "--until-ts", "1700000000"])
            .expect("legacy snooze --until-ts");
    let req = build_rpc_request_with_now(&legacy_snooze.command, now).unwrap();
    assert_eq!(req.method, "snooze.set");
    assert_eq!(req.params["until_ts"], 1_700_000_000);

    let rel_snooze =
        CliArgs::try_parse_from(["plume", "snooze", "m1", "--in", "1h30m"]).expect("snooze --in");
    let req = build_rpc_request_with_now(&rel_snooze.command, now).unwrap();
    assert_eq!(req.method, "snooze.set");
    assert_eq!(req.params["until_ts"], now + 5400);

    let natural_followup =
        CliArgs::try_parse_from(["plume", "followup", "m2", "--at", "tomorrow 9am"])
            .expect("followup --at");
    let req = build_rpc_request_with_now(&natural_followup.command, now).unwrap();
    assert_eq!(req.method, "followup.set");
    assert_eq!(
        req.params["remind_at_ts"],
        datetime!(2026-05-02 09:00:00 UTC).unix_timestamp()
    );

    let conflict_snooze = CliArgs::try_parse_from([
        "plume",
        "snooze",
        "m1",
        "--until-ts",
        "1700000000",
        "--in",
        "2h",
    ])
    .expect("clap parses both flags; semantic check rejects conflict");
    assert!(build_rpc_request_with_now(&conflict_snooze.command, now).is_err());

    let cancel_conflict =
        CliArgs::try_parse_from(["plume", "snooze", "m1", "--cancel", "--until", "tonight"])
            .expect("clap parses cancel + until");
    assert!(build_rpc_request_with_now(&cancel_conflict.command, now).is_err());

    let dismiss_conflict =
        CliArgs::try_parse_from(["plume", "followup", "m2", "--dismiss", "--in", "30m"])
            .expect("clap parses dismiss + in");
    assert!(build_rpc_request_with_now(&dismiss_conflict.command, now).is_err());

    assert!(matches!(legacy_snooze.command, CliCommand::Snooze { .. }));
}

#[tokio::test]
async fn drafts_list_queries_drafts_smart_folder_and_renders_json_and_human() {
    let (url, calls, server) = spawn_mock_http_rpc_server(2, |req| {
        assert_eq!(req.method, "messages.list");
        assert_eq!(req.params["smart_folder"], "drafts");
        assert_eq!(req.params["account_id"], "work");
        assert_eq!(req.params["limit"], 10);
        RpcResponse::ok(
            req.id.clone(),
            serde_json::to_value(vec![sample_msg("d1", "work", "Q2 Plan Draft", true)]).unwrap(),
        )
    })
    .await;

    let action = DraftsAction::List {
        account: Some("work".to_owned()),
        limit: 10,
    };

    let mut out_json = Vec::new();
    let mut err_json = Vec::new();
    let args_json = make_http_args(
        Some(url.clone()),
        true,
        CliCommand::Drafts {
            action: DraftsAction::List {
                account: Some("work".to_owned()),
                limit: 10,
            },
        },
    );
    let code = run_drafts_with_io(&args_json, &action, &mut out_json, &mut err_json).await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert!(err_json.is_empty());
    let parsed: Value = serde_json::from_slice(&out_json).unwrap();
    assert_eq!(parsed[0]["id"], "d1");

    let mut out_human = Vec::new();
    let mut err_human = Vec::new();
    let args_human = make_http_args(
        Some(url),
        false,
        CliCommand::Drafts {
            action: DraftsAction::List {
                account: Some("work".to_owned()),
                limit: 10,
            },
        },
    );
    let code_human = run_drafts_with_io(&args_human, &action, &mut out_human, &mut err_human).await;
    assert_eq!(code_human, ExitCode::Ok as i32);
    let text = String::from_utf8(out_human).unwrap();
    assert!(text.contains("Drafts (1)"));
    assert!(text.contains("Q2 Plan Draft"));

    server.await.unwrap();
    assert_eq!(calls.lock().unwrap().len(), 2);
}

#[tokio::test]
async fn drafts_save_calls_drafts_save_rpc_and_never_send_enqueue() {
    let (url, calls, server) = spawn_mock_http_rpc_server(1, |req| {
        assert_eq!(req.method, "drafts.save");
        assert_ne!(req.method, "send.enqueue");
        assert_eq!(req.params["account_id"], "work");
        assert_eq!(req.params["to"][0]["address"], "alice@example.test");
        assert_eq!(req.params["cc"][0]["address"], "bob@example.test");
        assert_eq!(req.params["subject"], "Contract Update");
        assert_eq!(req.params["text_body"], "Draft body");
        assert_eq!(req.params["in_reply_to"], "<orig@example.test>");
        assert_eq!(req.params["replace_uid"], 42);
        RpcResponse::ok(
            req.id.clone(),
            serde_json::to_value(DraftSavedResult {
                uid: MessageUid(99),
                message_id: MessageId::new("work:Drafts:99"),
            })
            .unwrap(),
        )
    })
    .await;

    let action = DraftsAction::Save {
        account: "work".to_owned(),
        to: vec!["alice@example.test".to_owned()],
        cc: vec!["bob@example.test".to_owned()],
        subject: "Contract Update".to_owned(),
        body: "Draft body".to_owned(),
        in_reply_to: Some("<orig@example.test>".to_owned()),
        replace_uid: Some(42),
    };
    let args = make_http_args(
        Some(url),
        true,
        CliCommand::Drafts {
            action: DraftsAction::Save {
                account: "work".to_owned(),
                to: vec!["alice@example.test".to_owned()],
                cc: vec!["bob@example.test".to_owned()],
                subject: "Contract Update".to_owned(),
                body: "Draft body".to_owned(),
                in_reply_to: Some("<orig@example.test>".to_owned()),
                replace_uid: Some(42),
            },
        },
    );
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_drafts_with_io(&args, &action, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);
    let parsed: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(parsed["uid"], 99);
    assert_eq!(parsed["message_id"], "work:Drafts:99");

    server.await.unwrap();
    assert_eq!(calls.lock().unwrap().len(), 1);
}

#[tokio::test]
async fn drafts_validation_rejects_invalid_inputs_without_rpc() {
    let invalid_actions = [
        DraftsAction::List {
            account: Some("   ".to_owned()),
            limit: 10,
        },
        DraftsAction::List {
            account: None,
            limit: 0,
        },
        DraftsAction::Save {
            account: "".to_owned(),
            to: vec![],
            cc: vec![],
            subject: "hi".to_owned(),
            body: "body".to_owned(),
            in_reply_to: None,
            replace_uid: None,
        },
        DraftsAction::Save {
            account: "work".to_owned(),
            to: vec![" ".to_owned()],
            cc: vec![],
            subject: "hi".to_owned(),
            body: "body".to_owned(),
            in_reply_to: None,
            replace_uid: None,
        },
        DraftsAction::Save {
            account: "work".to_owned(),
            to: vec![],
            cc: vec![],
            subject: "hi".to_owned(),
            body: "body".to_owned(),
            in_reply_to: None,
            replace_uid: Some(0),
        },
    ];

    for action in &invalid_actions {
        let args = make_http_args(None, false, CliCommand::Ping);
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_drafts_with_io(&args, action, &mut out, &mut err).await;
        assert_eq!(
            code,
            ExitCode::Usage as i32,
            "expected Usage for {action:?}"
        );
    }
}

#[test]
fn batch_cli_parses_flags_both_before_and_after_action_subcommand() {
    let a = CliArgs::try_parse_from([
        "plume",
        "batch",
        "--query",
        "from:github",
        "--dry-run",
        "archive",
    ])
    .expect("flags before subcommand");
    let b = CliArgs::try_parse_from([
        "plume",
        "batch",
        "archive",
        "--query",
        "from:github",
        "--dry-run",
    ])
    .expect("flags after subcommand");

    for parsed in [a, b] {
        match parsed.command {
            CliCommand::Batch(batch) => {
                assert_eq!(batch.query.as_deref(), Some("from:github"));
                assert!(batch.dry_run);
                assert_eq!(batch.limit, 50);
                assert!(matches!(batch.action, BatchAction::Archive));
            }
            other => panic!("expected Batch, got {other:?}"),
        }
    }
}

#[tokio::test]
async fn batch_guards_reject_invalid_selectors_limit_exceeded_and_delete_without_yes() {
    let base = |action: BatchAction| BatchCommandArgs {
        query: None,
        smart: None,
        ids: vec![],
        account: None,
        limit: 50,
        dry_run: false,
        yes: false,
        action,
    };

    let mut no_target = base(BatchAction::MarkRead);
    no_target.limit = 50;

    let mut both_targets = base(BatchAction::MarkRead);
    both_targets.query = Some("invoice".to_owned());
    both_targets.smart = Some("unified_inbox".to_owned());

    let mut over_limit = base(BatchAction::MarkRead);
    over_limit.ids = vec!["m1".to_owned()];
    over_limit.limit = 201;

    let mut ids_exceed_limit = base(BatchAction::MarkRead);
    ids_exceed_limit.ids = vec!["m1".to_owned(), "m2".to_owned(), "m3".to_owned()];
    ids_exceed_limit.limit = 2;

    let mut delete_no_yes = base(BatchAction::Delete);
    delete_no_yes.ids = vec!["m1".to_owned()];

    let mut bad_move = base(BatchAction::Move {
        to: "  ".to_owned(),
    });
    bad_move.ids = vec!["m1".to_owned()];

    let mut bad_label = base(BatchAction::Label {
        label_id: "".to_owned(),
    });
    bad_label.ids = vec!["m1".to_owned()];

    for (label, case) in [
        ("no_target", no_target),
        ("both_targets", both_targets),
        ("over_limit", over_limit),
        ("ids_exceed_limit", ids_exceed_limit),
        ("delete_no_yes", delete_no_yes),
        ("bad_move", bad_move),
        ("bad_label", bad_label),
    ] {
        let args = make_http_args(None, false, CliCommand::Ping);
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_batch_with_io(&args, &case, &mut out, &mut err).await;
        assert_eq!(
            code,
            ExitCode::Usage as i32,
            "expected Usage for {label}, stderr={}",
            String::from_utf8_lossy(&err)
        );
    }
}

#[tokio::test]
async fn batch_dry_run_previews_delete_without_yes_and_makes_no_mutations() {
    let (url, calls, server) = spawn_mock_http_rpc_server(1, |req| {
        assert_eq!(req.method, "messages.search");
        assert_eq!(req.params["query"], "newsletter");
        assert_eq!(req.params["limit"], 50);
        RpcResponse::ok(
            req.id.clone(),
            serde_json::to_value(vec![
                sample_msg("m1", "work", "Weekly Digest", false),
                sample_msg("m2", "work", "Promo Deal", false),
            ])
            .unwrap(),
        )
    })
    .await;

    let batch = BatchCommandArgs {
        query: Some("newsletter".to_owned()),
        smart: None,
        ids: vec![],
        account: None,
        limit: 50,
        dry_run: true,
        yes: false,
        action: BatchAction::Delete,
    };
    let args = make_http_args(Some(url), true, CliCommand::Ping);
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_batch_with_io(&args, &batch, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert!(err.is_empty());

    let report: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(report["action"], "delete");
    assert_eq!(report["dry_run"], true);
    assert_eq!(report["matched"], 2);
    assert_eq!(report["succeeded"], 0);
    assert_eq!(report["failed"], 0);
    assert_eq!(report["targets"].as_array().unwrap().len(), 2);
    assert_eq!(report["targets"][0]["status"], "dry_run");

    server.await.unwrap();
    assert_eq!(calls.lock().unwrap().len(), 1);
}

#[tokio::test]
async fn batch_archive_resolves_special_use_archive_and_falls_back_to_archive() {
    // 1 messages.list + 2 folders.list (cached per account) + 2 messages.move = 5 requests
    let (url, calls, server) = spawn_mock_http_rpc_server(5, |req| match req.method.as_str() {
        "messages.list" => {
            assert_eq!(req.params["smart_folder"], "unified_inbox");
            RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(vec![
                    sample_msg("m1", "work", "Work item", false),
                    sample_msg("m2", "personal", "Personal item", false),
                ])
                .unwrap(),
            )
        }
        "folders.list" => {
            let acct = req.params["account_id"].as_str().unwrap();
            let folders = if acct == "work" {
                vec![FolderInfo {
                    account_id: AccountId::new("work"),
                    path: FolderPath::new("[Gmail]/All Mail"),
                    display_name: "All Mail".to_owned(),
                    special_use: SpecialUse::Archive,
                    unread_count: 0,
                    total_count: 10,
                }]
            } else {
                vec![FolderInfo {
                    account_id: AccountId::new("personal"),
                    path: FolderPath::new("INBOX"),
                    display_name: "INBOX".to_owned(),
                    special_use: SpecialUse::Inbox,
                    unread_count: 1,
                    total_count: 5,
                }]
            };
            RpcResponse::ok(req.id.clone(), serde_json::to_value(folders).unwrap())
        }
        "messages.move" => {
            let mid = req.params["message_id"].as_str().unwrap();
            let to = req.params["to_folder"].as_str().unwrap();
            if mid == "m1" {
                assert_eq!(to, "[Gmail]/All Mail");
            } else {
                assert_eq!(to, "Archive");
            }
            RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(sample_msg(mid, "work", "Moved", false)).unwrap(),
            )
        }
        other => panic!("unexpected rpc method {other}"),
    })
    .await;

    let batch = BatchCommandArgs {
        query: None,
        smart: Some("unified_inbox".to_owned()),
        ids: vec![],
        account: None,
        limit: 50,
        dry_run: false,
        yes: false,
        action: BatchAction::Archive,
    };
    let args = make_http_args(Some(url), true, CliCommand::Ping);
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_batch_with_io(&args, &batch, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);

    let report: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(report["action"], "archive");
    assert_eq!(report["matched"], 2);
    assert_eq!(report["succeeded"], 2);
    assert_eq!(report["failed"], 0);

    server.await.unwrap();
    assert_eq!(calls.lock().unwrap().len(), 5);
}

#[tokio::test]
async fn batch_actions_label_flags_move_delete_and_partial_failures() {
    // 2 ids -> label (2 calls) + delete with partial failure (2 calls) = 4 calls
    let (url, calls, server) = spawn_mock_http_rpc_server(4, |req| match req.method.as_str() {
        "messages.batch_set_labels" => {
            assert_eq!(req.params["add_label_ids"], json!(["lbl-vip"]));
            RpcResponse::ok(req.id.clone(), json!({ "updated": 1 }))
        }
        "messages.delete" => {
            if req.params["message_id"] == "m2" {
                RpcResponse::err(req.id.clone(), ERR_NOT_FOUND, "message not found")
            } else {
                RpcResponse::ok(
                    req.id.clone(),
                    serde_json::to_value(sample_msg("m1", "work", "Deleted", false)).unwrap(),
                )
            }
        }
        other => panic!("unexpected rpc method {other}"),
    })
    .await;

    let label_batch = BatchCommandArgs {
        query: None,
        smart: None,
        ids: vec!["m1".to_owned(), "m2".to_owned()],
        account: None,
        limit: 50,
        dry_run: false,
        yes: false,
        action: BatchAction::Label {
            label_id: "lbl-vip".to_owned(),
        },
    };
    let args_json = make_http_args(Some(url.clone()), true, CliCommand::Ping);
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_batch_with_io(&args_json, &label_batch, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Ok as i32);
    let label_report: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(label_report["action"], "label");
    assert_eq!(label_report["succeeded"], 2);
    assert_eq!(label_report["failed"], 0);

    let delete_batch = BatchCommandArgs {
        query: None,
        smart: None,
        ids: vec!["m1".to_owned(), "m2".to_owned()],
        account: None,
        limit: 50,
        dry_run: false,
        yes: true,
        action: BatchAction::Delete,
    };
    let args_human = make_http_args(Some(url), false, CliCommand::Ping);
    let mut out2 = Vec::new();
    let mut err2 = Vec::new();
    let code2 = run_batch_with_io(&args_human, &delete_batch, &mut out2, &mut err2).await;
    assert_eq!(code2, ExitCode::RemoteError as i32);
    let text = String::from_utf8(out2).unwrap();
    assert!(text.contains("succeeded 1, failed 1"));
    assert!(text.contains("m2"));
    assert!(text.contains("message not found"));

    server.await.unwrap();
    assert_eq!(calls.lock().unwrap().len(), 4);
}

#[tokio::test]
async fn batch_flag_and_move_actions_dispatch_expected_rpcs() {
    let (url, calls, server) = spawn_mock_http_rpc_server(5, |req| match req.method.as_str() {
        "messages.set_flags" => RpcResponse::ok(
            req.id.clone(),
            serde_json::to_value(sample_msg("m1", "work", "Flagged", false)).unwrap(),
        ),
        "messages.move" => RpcResponse::ok(
            req.id.clone(),
            serde_json::to_value(sample_msg("m1", "work", "Moved", false)).unwrap(),
        ),
        other => panic!("unexpected rpc method {other}"),
    })
    .await;

    let actions = [
        BatchAction::MarkRead,
        BatchAction::MarkUnread,
        BatchAction::Star,
        BatchAction::Unstar,
        BatchAction::Move {
            to: "Receipts".to_owned(),
        },
    ];
    for action in actions {
        let batch = BatchCommandArgs {
            query: None,
            smart: None,
            ids: vec!["m1".to_owned()],
            account: None,
            limit: 50,
            dry_run: false,
            yes: false,
            action,
        };
        let args = make_http_args(Some(url.clone()), true, CliCommand::Ping);
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_batch_with_io(&args, &batch, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::Ok as i32);
    }

    server.await.unwrap();
    let recorded = calls.lock().unwrap();
    assert_eq!(recorded.len(), 5);
    assert_eq!(recorded[0].1["flags"]["read"], true);
    assert_eq!(recorded[1].1["flags"]["read"], false);
    assert_eq!(recorded[2].1["flags"]["starred"], true);
    assert_eq!(recorded[3].1["flags"]["starred"], false);
    assert_eq!(recorded[4].0, "messages.move");
    assert_eq!(recorded[4].1["to_folder"], "Receipts");
}
