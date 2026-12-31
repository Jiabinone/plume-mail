use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use clap::Parser;
use plume_core::{
    AccountId, CategoryBreakdownItem, EmailAddress, FolderPath, InboxInsightsOverview,
    InboxInsightsReport, MailCategory, MailLabel, MailRule, MessageId, MessageSummary, MessageUid,
    RuleAction, RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp, RuleMatchMode,
    RuleRunResult, TopSenderInsight,
};
use plume_protocol::{ERR_INVALID_PARAMS, ERR_NOT_FOUND, RpcRequest, RpcResponse};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixListener;

use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::workflow_cmds::{
    LabelsAction, RulesAction, RulesBatchRunSummary, format_insights_human,
    format_label_created_human, format_label_deleted_human, format_labels_list_human,
    format_labels_set_human, format_rule_run_human, format_rules_batch_run_human,
    format_rules_list_human, format_thread_human, resolve_set_label_ids, run_insights_with_io,
    run_labels_with_io, run_rules_with_io, run_thread_with_io,
};

fn sample_message(id: &str, subject: &str, ts: i64, unread: bool) -> MessageSummary {
    MessageSummary {
        id: MessageId::new(id),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(42),
        message_id_header: Some(format!("<{id}@example.test>")),
        thread_id: "thread-1".to_owned(),
        subject: subject.to_owned(),
        from: EmailAddress::new(Some("Alice".to_owned()), "alice@example.test"),
        to: vec![EmailAddress::new(None, "me@example.test")],
        date_ts: ts,
        snippet: "Hello team,\nPlease review the latest contract draft.".to_owned(),
        is_read: !unread,
        is_starred: unread,
        is_draft: false,
        has_attachments: unread,
        needs_reply: unread,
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

fn sample_label(id: &str, name: &str, color: &str, count: u64) -> MailLabel {
    MailLabel {
        id: id.to_owned(),
        name: name.to_owned(),
        color: color.to_owned(),
        position: 0,
        message_count: count,
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_000,
    }
}

fn sample_rule(id: &str, name: &str, enabled: bool, account: Option<&str>) -> MailRule {
    MailRule {
        id: id.to_owned(),
        name: name.to_owned(),
        enabled,
        account_id: account.map(AccountId::new),
        match_mode: RuleMatchMode::All,
        conditions: vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: "github.com".to_owned(),
        }],
        actions: vec![
            RuleAction {
                kind: RuleActionKind::MarkRead,
                value: None,
            },
            RuleAction {
                kind: RuleActionKind::SetCategory,
                value: Some("updates".to_owned()),
            },
        ],
        stop_processing: false,
        priority: 1,
        hit_count: 12,
        last_hit_ts: Some(1_700_000_100),
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_100,
    }
}

fn sample_insights_report() -> InboxInsightsReport {
    InboxInsightsReport {
        generated_at_ts: 1_700_000_000,
        account_id: Some(AccountId::new("work")),
        overview: InboxInsightsOverview {
            window_days: 7,
            total_received: 24,
            unread_count: 4,
            starred_count: 3,
            needs_reply_count: 2,
            read_rate_pct: 83.3,
            avg_per_day: 3.4,
            peak_hour_utc: Some(9),
        },
        daily_volume: vec![],
        categories: vec![
            CategoryBreakdownItem {
                category: "primary".to_owned(),
                count: 16,
                share_pct: 66.7,
            },
            CategoryBreakdownItem {
                category: "updates".to_owned(),
                count: 8,
                share_pct: 33.3,
            },
        ],
        hourly_distribution: vec![],
        top_senders: vec![TopSenderInsight {
            sender_addr: "alice@example.test".to_owned(),
            sender_name: Some("Alice".to_owned()),
            total_count: 10,
            unread_count: 1,
            read_rate_pct: 90.0,
        }],
    }
}

#[cfg(unix)]
fn short_test_socket() -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("pwf-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock = dir.join("rpc.sock");
    (dir, sock)
}

#[cfg(unix)]
async fn spawn_mock_rpc_server<F>(
    sock_path: &std::path::Path,
    expected_requests: usize,
    handler: F,
) -> (
    Arc<Mutex<Vec<(String, Value)>>>,
    tokio::task::JoinHandle<()>,
)
where
    F: Fn(&RpcRequest) -> RpcResponse + Send + Sync + 'static,
{
    let listener = UnixListener::bind(sock_path).unwrap();
    let recorded = Arc::new(Mutex::new(Vec::new()));
    let recorded_clone = Arc::clone(&recorded);
    let handler = Arc::new(handler);

    let handle = tokio::spawn(async move {
        for _ in 0..expected_requests {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            let req: RpcRequest = serde_json::from_str(line.trim()).unwrap();
            recorded_clone
                .lock()
                .unwrap()
                .push((req.method.clone(), req.params.clone()));
            let resp = handler(&req);
            let mut out = serde_json::to_string(&resp).unwrap();
            out.push('\n');
            w.write_all(out.as_bytes()).await.unwrap();
            w.flush().await.unwrap();
        }
    });

    (recorded, handle)
}

#[test]
fn cli_args_parse_thread_labels_rules_and_insights_flags() {
    let thread_args =
        CliArgs::try_parse_from(["plume", "--json", "thread", "msg-123"]).expect("parse thread");
    assert!(thread_args.json);
    assert!(matches!(
        thread_args.command,
        CliCommand::Thread { ref message_id } if message_id == "msg-123"
    ));

    let labels_create =
        CliArgs::try_parse_from(["plume", "labels", "create", "Finance", "--color", "teal"])
            .expect("parse labels create");
    assert!(matches!(
        labels_create.command,
        CliCommand::Labels {
            action: LabelsAction::Create { ref name, ref color }
        } if name == "Finance" && color.as_deref() == Some("teal")
    ));

    let labels_set = CliArgs::try_parse_from([
        "plume", "labels", "set", "msg-9", "--label", "lbl-1", "--label", "lbl-2",
    ])
    .expect("parse labels set");
    assert!(matches!(
        labels_set.command,
        CliCommand::Labels {
            action: LabelsAction::Set {
                ref message_id,
                ref labels,
                clear: false
            }
        } if message_id == "msg-9" && labels == &vec!["lbl-1".to_owned(), "lbl-2".to_owned()]
    ));

    let labels_clear = CliArgs::try_parse_from(["plume", "labels", "set", "msg-9", "--clear"])
        .expect("parse labels set --clear");
    assert!(matches!(
        labels_clear.command,
        CliCommand::Labels {
            action: LabelsAction::Set { clear: true, .. }
        }
    ));

    let rules_run = CliArgs::try_parse_from([
        "plume",
        "rules",
        "run",
        "--rule-id",
        "rule-7",
        "--account",
        "work",
    ])
    .expect("parse rules run");
    assert!(matches!(
        rules_run.command,
        CliCommand::Rules {
            action: RulesAction::Run {
                ref rule_id,
                ref account
            }
        } if rule_id.as_deref() == Some("rule-7") && account.as_deref() == Some("work")
    ));

    let insights_default =
        CliArgs::try_parse_from(["plume", "insights"]).expect("parse default insights");
    assert!(matches!(
        insights_default.command,
        CliCommand::Insights {
            days: 30,
            account: None
        }
    ));

    let insights_custom = CliArgs::try_parse_from([
        "plume",
        "--json",
        "insights",
        "--days",
        "7",
        "--account",
        "personal",
    ])
    .expect("parse custom insights");
    assert!(insights_custom.json);
    assert!(matches!(
        insights_custom.command,
        CliCommand::Insights {
            days: 7,
            account: Some(ref a)
        } if a == "personal"
    ));
}

#[test]
fn resolve_set_label_ids_validates_clear_and_label_combinations() {
    assert!(resolve_set_label_ids(&[], false).is_err());
    assert!(resolve_set_label_ids(&["lbl-1".to_owned()], true).is_err());
    assert!(resolve_set_label_ids(&["   ".to_owned()], false).is_err());
    assert_eq!(
        resolve_set_label_ids(&[], true).unwrap(),
        Vec::<String>::new()
    );
    assert_eq!(
        resolve_set_label_ids(
            &["lbl-1".to_owned(), "lbl-2".to_owned(), "lbl-1".to_owned()],
            false
        )
        .unwrap(),
        vec!["lbl-1".to_owned(), "lbl-2".to_owned()]
    );
}

#[test]
fn formatters_render_human_readable_and_empty_states_cleanly() {
    assert_eq!(format_thread_human(&[]), "Thread is empty (0 messages).");

    let mut m1 = sample_message(
        "550e8400-e29b-41d4-a716-446655440000",
        "Q4 Roadmap",
        1_700_000_000,
        false,
    );
    m1.is_muted = true;
    m1.labels = vec![sample_label("lbl-1", "Roadmap", "indigo", 2)];
    let m2 = sample_message("msg-2", "Q4 Roadmap", 1_700_000_600, true);
    let thread_text = format_thread_human(&[m1, m2]);
    assert!(thread_text.contains("Thread: Q4 Roadmap (2 message(s)) [MUTED]"));
    assert!(thread_text.contains("[1] [READ] Alice <alice@example.test>"));
    assert!(thread_text.contains("id:550e8400-e29b-41d..."));
    assert!(thread_text.contains("labels: Roadmap (indigo)"));
    assert!(thread_text.contains("[2] [UNREAD][STAR][NEEDS_REPLY][ATT]"));
    assert!(thread_text.contains("id:msg-2"));

    assert_eq!(format_labels_list_human(&[]), "No custom labels.");
    let labels_text = format_labels_list_human(&[sample_label("l1", "VIP", "amber", 5)]);
    assert!(labels_text.contains("Labels (1):"));
    assert!(labels_text.contains("VIP (id: l1, color: amber, messages: 5)"));
    assert_eq!(
        format_label_created_human(&sample_label("l2", "Billing", "teal", 0)),
        "Created label \"Billing\" (id: l2, color: teal)"
    );
    assert_eq!(format_label_deleted_human("l2", true), "Deleted label l2.");
    assert_eq!(
        format_label_deleted_human("l2", false),
        "Label l2 not found (not deleted)."
    );
    assert_eq!(
        format_labels_set_human("m1", &[], true),
        "Cleared all labels on message m1."
    );
    assert_eq!(
        format_labels_set_human("m1", &[sample_label("l1", "VIP", "amber", 1)], false),
        "Updated labels on message m1 (1): VIP (l1)"
    );

    assert_eq!(format_rules_list_human(&[]), "No mail rules configured.");
    let rules_text = format_rules_list_human(&[
        sample_rule("r1", "GitHub Auto-Read", true, Some("work")),
        sample_rule("r2", "Paused Rule", false, None),
    ]);
    assert!(rules_text.contains("Mail Rules (2):"));
    assert!(
        rules_text.contains(
            "[ON] GitHub Auto-Read (id: r1, scope: work, match: all, 1 cond(s), hits: 12)"
        )
    );
    assert!(rules_text.contains("actions: mark_read, set_category(updates)"));
    assert!(rules_text.contains("[OFF] Paused Rule (id: r2, scope: all"));

    let run_res = RuleRunResult {
        matched_count: 2,
        affected_message_ids: vec![MessageId::new("m1"), MessageId::new("m2")],
        affected_account_ids: vec![AccountId::new("work")],
        affected_messages: vec![],
    };
    let single_run_text = format_rule_run_human("r1", &run_res);
    assert!(single_run_text.contains("Rule r1: matched 2 message(s), updated 2 message(s)."));
    assert!(single_run_text.contains("Affected accounts: work"));

    let empty_batch = RulesBatchRunSummary {
        rules_executed: 0,
        total_matched: 0,
        total_updated: 0,
        account_id: Some("work".to_owned()),
        runs: vec![],
    };
    assert_eq!(
        format_rules_batch_run_human(&empty_batch),
        "No enabled rules matched account scope 'work'."
    );

    let insights_text = format_insights_human(&sample_insights_report());
    assert!(insights_text.contains("Inbox Insights (last 7 days, scope: work)"));
    assert!(
        insights_text.contains("Received: 24 (3.4/day) | Read Rate: 83.3% | Peak Hour: 09:00 UTC")
    );
    assert!(insights_text.contains("Unread: 4 | Needs Reply: 2 | Starred: 3"));
    assert!(insights_text.contains("primary: 16 (66.7%)"));
    assert!(
        insights_text.contains("1. Alice <alice@example.test> — 10 msg(s) (1 unread, 90.0% read)")
    );
}

#[tokio::test]
async fn validation_rejects_invalid_days_and_flag_combinations_with_usage_code() {
    let bad_days_args =
        CliArgs::try_parse_from(["plume", "--json", "insights", "--days", "0"]).unwrap();
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_insights_with_io(&bad_days_args, 0, None, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Usage as i32);
    let parsed: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(parsed["exit_code"], ExitCode::Usage as i32);
    assert!(parsed["error"].as_str().unwrap().contains("1 and 365"));

    let high_days_args = CliArgs::try_parse_from(["plume", "insights", "--days", "366"]).unwrap();
    out.clear();
    err.clear();
    let code = run_insights_with_io(&high_days_args, 366, None, &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(
        String::from_utf8(err.clone())
            .unwrap()
            .contains("1 and 365")
    );

    let conflict_args = CliArgs::try_parse_from([
        "plume", "labels", "set", "msg-1", "--clear", "--label", "lbl-1",
    ])
    .unwrap();
    if let CliCommand::Labels { ref action } = conflict_args.command {
        out.clear();
        err.clear();
        let code = run_labels_with_io(&conflict_args, action, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::Usage as i32);
        assert!(String::from_utf8(err.clone()).unwrap().contains("--clear"));
    }

    let empty_set_args = CliArgs::try_parse_from(["plume", "labels", "set", "msg-1"]).unwrap();
    if let CliCommand::Labels { ref action } = empty_set_args.command {
        out.clear();
        err.clear();
        let code = run_labels_with_io(&empty_set_args, action, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::Usage as i32);
        assert!(String::from_utf8(err.clone()).unwrap().contains("--label"));
    }

    let empty_thread_args = CliArgs::try_parse_from(["plume", "thread", "   "]).unwrap();
    out.clear();
    err.clear();
    let code = run_thread_with_io(&empty_thread_args, "   ", &mut out, &mut err).await;
    assert_eq!(code, ExitCode::Usage as i32);
}

#[cfg(unix)]
#[tokio::test]
async fn end_to_end_thread_and_insights_mock_rpc_human_and_json() {
    let (tmp_dir, sock) = short_test_socket();
    let msgs = vec![
        sample_message("m1", "Launch Plan", 1_700_000_000, false),
        sample_message("m2", "Launch Plan", 1_700_000_300, true),
    ];
    let report = sample_insights_report();
    let msgs_val = serde_json::to_value(&msgs).unwrap();
    let report_val = serde_json::to_value(&report).unwrap();

    let (recorded, server) =
        spawn_mock_rpc_server(&sock, 4, move |req| match req.method.as_str() {
            "messages.thread" => RpcResponse::ok(req.id.clone(), msgs_val.clone()),
            "inbox.insights" => RpcResponse::ok(req.id.clone(), report_val.clone()),
            other => RpcResponse::err(
                req.id.clone(),
                ERR_INVALID_PARAMS,
                format!("unexpected {other}"),
            ),
        })
        .await;

    let sock_str = sock.to_string_lossy().into_owned();

    // 1. plume thread (human)
    let args = CliArgs::try_parse_from(["plume", "--socket", &sock_str, "thread", "m1"]).unwrap();
    let mut out = Vec::new();
    let mut err = Vec::new();
    assert_eq!(run_thread_with_io(&args, "m1", &mut out, &mut err).await, 0);
    let human_thread = String::from_utf8(out).unwrap();
    assert!(human_thread.contains("Thread: Launch Plan (2 message(s))"));
    assert!(err.is_empty());

    // 2. plume --json thread (json passthrough)
    let args_json =
        CliArgs::try_parse_from(["plume", "--json", "--socket", &sock_str, "thread", "m1"])
            .unwrap();
    let mut out = Vec::new();
    let mut err = Vec::new();
    assert_eq!(
        run_thread_with_io(&args_json, "m1", &mut out, &mut err).await,
        0
    );
    let parsed_thread: Vec<MessageSummary> = serde_json::from_slice(&out).unwrap();
    assert_eq!(parsed_thread.len(), 2);

    // 3. plume insights (human)
    let ins_args = CliArgs::try_parse_from([
        "plume",
        "--socket",
        &sock_str,
        "insights",
        "--days",
        "7",
        "--account",
        "work",
    ])
    .unwrap();
    let mut out = Vec::new();
    let mut err = Vec::new();
    assert_eq!(
        run_insights_with_io(&ins_args, 7, Some("work"), &mut out, &mut err).await,
        0
    );
    let human_ins = String::from_utf8(out).unwrap();
    assert!(human_ins.contains("Inbox Insights (last 7 days, scope: work)"));

    // 4. plume --json insights (json passthrough)
    let ins_json = CliArgs::try_parse_from([
        "plume",
        "--json",
        "--socket",
        &sock_str,
        "insights",
        "--days",
        "7",
        "--account",
        "work",
    ])
    .unwrap();
    let mut out = Vec::new();
    let mut err = Vec::new();
    assert_eq!(
        run_insights_with_io(&ins_json, 7, Some("work"), &mut out, &mut err).await,
        0
    );
    let parsed_ins: InboxInsightsReport = serde_json::from_slice(&out).unwrap();
    assert_eq!(parsed_ins.overview.total_received, 24);

    server.await.unwrap();
    let calls = recorded.lock().unwrap();
    assert_eq!(
        calls[0],
        ("messages.thread".to_owned(), json!({ "message_id": "m1" }))
    );
    assert_eq!(
        calls[2],
        (
            "inbox.insights".to_owned(),
            json!({ "window_days": 7, "account_id": "work" })
        )
    );
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn end_to_end_labels_and_rules_mock_rpc_lifecycle() {
    let (tmp_dir, sock) = short_test_socket();
    let lbl = sample_label("lbl-vip", "VIP", "teal", 3);
    let rules = vec![
        sample_rule("r1", "Work GitHub", true, Some("work")),
        sample_rule("r2", "Disabled Rule", false, Some("work")),
        sample_rule("r3", "Personal Only", true, Some("personal")),
    ];
    let lbl_clone = lbl.clone();

    let (recorded, server) =
        spawn_mock_rpc_server(&sock, 9, move |req| match req.method.as_str() {
            "labels.list" => {
                RpcResponse::ok(req.id.clone(), serde_json::to_value([&lbl_clone]).unwrap())
            }
            "labels.upsert" => {
                let mut created: MailLabel =
                    serde_json::from_value(req.params["label"].clone()).unwrap();
                created.id = "lbl-new".to_owned();
                RpcResponse::ok(req.id.clone(), serde_json::to_value(created).unwrap())
            }
            "messages.set_labels" => {
                let ids = req.params["label_ids"].as_array().unwrap();
                if ids.is_empty() {
                    RpcResponse::ok(req.id.clone(), json!([]))
                } else {
                    RpcResponse::ok(req.id.clone(), serde_json::to_value([&lbl_clone]).unwrap())
                }
            }
            "labels.delete" => RpcResponse::ok(req.id.clone(), json!({ "deleted": true })),
            "rules.list" => RpcResponse::ok(req.id.clone(), serde_json::to_value(&rules).unwrap()),
            "rules.run" => {
                let rid = req.params["rule_id"].as_str().unwrap();
                if rid == "missing" {
                    RpcResponse::err(req.id.clone(), ERR_NOT_FOUND, "rule not found")
                } else {
                    RpcResponse::ok(
                        req.id.clone(),
                        serde_json::to_value(RuleRunResult {
                            matched_count: 2,
                            affected_message_ids: vec![MessageId::new("m1"), MessageId::new("m2")],
                            affected_account_ids: vec![AccountId::new("work")],
                            affected_messages: vec![],
                        })
                        .unwrap(),
                    )
                }
            }
            other => RpcResponse::err(
                req.id.clone(),
                ERR_INVALID_PARAMS,
                format!("unexpected {other}"),
            ),
        })
        .await;

    let sock_str = sock.to_string_lossy().into_owned();

    // labels list, create, set (deduped), set --clear, delete
    let cases = [
        vec!["plume", "--socket", &sock_str, "labels", "list"],
        vec![
            "plume", "--socket", &sock_str, "labels", "create", "VIP", "--color", "teal",
        ],
        vec![
            "plume", "--socket", &sock_str, "labels", "set", "m1", "--label", "lbl-vip", "--label",
            "lbl-vip",
        ],
        vec![
            "plume", "--socket", &sock_str, "labels", "set", "m1", "--clear",
        ],
        vec![
            "plume", "--socket", &sock_str, "labels", "delete", "lbl-vip",
        ],
    ];
    for argv in cases {
        let args = CliArgs::try_parse_from(argv).unwrap();
        if let CliCommand::Labels { ref action } = args.command {
            let mut out = Vec::new();
            let mut err = Vec::new();
            assert_eq!(
                run_labels_with_io(&args, action, &mut out, &mut err).await,
                0
            );
            assert!(err.is_empty());
        }
    }

    // rules list
    let r_list =
        CliArgs::try_parse_from(["plume", "--socket", &sock_str, "rules", "list"]).unwrap();
    if let CliCommand::Rules { ref action } = r_list.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&r_list, action, &mut out, &mut err).await,
            0
        );
        assert!(String::from_utf8(out).unwrap().contains("Work GitHub"));
    }

    // rules run --account work (calls rules.list then rules.run ONLY for r1)
    let r_batch = CliArgs::try_parse_from([
        "plume",
        "--json",
        "--socket",
        &sock_str,
        "rules",
        "run",
        "--account",
        "work",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = r_batch.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&r_batch, action, &mut out, &mut err).await,
            0
        );
        let summary: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(summary["rules_executed"], 1);
        assert_eq!(summary["total_matched"], 2);
        assert_eq!(summary["total_updated"], 2);
        assert_eq!(summary["runs"][0]["rule_id"], "r1");
    }

    // rules run --rule-id missing -> ERR_NOT_FOUND maps to ExitCode::NotFound
    let r_missing = CliArgs::try_parse_from([
        "plume",
        "--socket",
        &sock_str,
        "rules",
        "run",
        "--rule-id",
        "missing",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = r_missing.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_rules_with_io(&r_missing, action, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::NotFound as i32);
        assert!(String::from_utf8(err).unwrap().contains("rule not found"));
    }

    server.await.unwrap();
    let calls = recorded.lock().unwrap();
    assert_eq!(calls[0].0, "labels.list");
    assert_eq!(calls[1].0, "labels.upsert");
    assert_eq!(calls[1].1["label"]["name"], "VIP");
    assert_eq!(calls[1].1["label"]["color"], "teal");
    assert_eq!(
        calls[2],
        (
            "messages.set_labels".to_owned(),
            json!({ "message_id": "m1", "label_ids": ["lbl-vip"] })
        )
    );
    assert_eq!(
        calls[3],
        (
            "messages.set_labels".to_owned(),
            json!({ "message_id": "m1", "label_ids": [] })
        )
    );
    assert_eq!(
        calls[4],
        ("labels.delete".to_owned(), json!({ "id": "lbl-vip" }))
    );
    assert_eq!(calls[5].0, "rules.list");
    assert_eq!(calls[6].0, "rules.list");
    assert_eq!(
        calls[7],
        ("rules.run".to_owned(), json!({ "rule_id": "r1" }))
    );
    assert_eq!(
        calls[8],
        ("rules.run".to_owned(), json!({ "rule_id": "missing" }))
    );

    let _ = std::fs::remove_dir_all(&tmp_dir);
}
