use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use clap::Parser;
use plume_core::{
    AccountId, EmailAddress, FolderPath, MailCategory, MailRule, MessageId, MessageSummary,
    MessageUid, RuleAction, RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp,
    RuleExecutionLogEntry, RuleHitStat, RuleMatchMode, RulePreviewResult, RuleTriggerSource,
};
use plume_protocol::{ERR_INVALID_PARAMS, RpcRequest, RpcResponse, RuleAuditLogClearResult};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixListener;

use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::workflow_cmds::run_rules_with_io;

fn sample_rule(id: &str, name: &str) -> MailRule {
    MailRule {
        id: id.to_owned(),
        name: name.to_owned(),
        enabled: true,
        account_id: Some(AccountId::new("work")),
        match_mode: RuleMatchMode::All,
        conditions: vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: "github.com".to_owned(),
        }],
        actions: vec![RuleAction {
            kind: RuleActionKind::MarkRead,
            value: None,
        }],
        stop_processing: false,
        priority: 1,
        hit_count: 8,
        last_hit_ts: Some(1_700_000_200),
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_200,
    }
}

fn sample_log_entry() -> RuleExecutionLogEntry {
    RuleExecutionLogEntry {
        id: "log-1".to_owned(),
        rule_id: "r1".to_owned(),
        rule_name: "Work GitHub".to_owned(),
        message_id: "msg-1".to_owned(),
        account_id: "work".to_owned(),
        message_subject: "CI build passed".to_owned(),
        from_addr: "notifications@github.com".to_owned(),
        actions_summary: "mark_read, category:updates".to_owned(),
        trigger_source: RuleTriggerSource::AutoSync,
        executed_at_ts: 1_700_000_120,
    }
}

fn sample_preview_message() -> MessageSummary {
    MessageSummary {
        id: MessageId::new("msg-42"),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(42),
        message_id_header: None,
        thread_id: "t-42".to_owned(),
        subject: "Release PR ready".to_owned(),
        from: EmailAddress::new(Some("GitHub".to_owned()), "noreply@github.com"),
        to: vec![EmailAddress::new(None, "me@example.test")],
        date_ts: 1_700_000_300,
        snippet: "Looks good to merge".to_owned(),
        is_read: false,
        is_starred: false,
        is_draft: false,
        has_attachments: false,
        needs_reply: false,
        snooze_until_ts: None,
        follow_up_at_ts: None,
        otp_code: None,
        otp_service: None,
        category: MailCategory::Updates,
        category_source: "auto".to_owned(),
        unsubscribe_url: None,
        unsubscribe_mailto: None,
        unsubscribe_one_click: false,
        is_vip: false,
        is_pinned: false,
        is_muted: false,
        labels: vec![],
    }
}

async fn spawn_mock_unix_daemon<F>(handler: F) -> (PathBuf, PathBuf, tokio::task::JoinHandle<()>)
where
    F: Fn(&RpcRequest) -> RpcResponse + Send + Sync + 'static,
{
    let tmp_dir = PathBuf::from(format!(
        "/tmp/plume-ra-{}",
        &uuid::Uuid::new_v4().simple().to_string()[..8]
    ));
    std::fs::create_dir_all(&tmp_dir).unwrap();
    let sock = tmp_dir.join("s.sock");
    let listener = UnixListener::bind(&sock).unwrap();
    let handler = Arc::new(handler);

    let handle = tokio::spawn(async move {
        loop {
            let Ok((stream, _)) = listener.accept().await else {
                break;
            };
            let h = handler.clone();
            tokio::spawn(async move {
                let (reader, mut writer) = stream.into_split();
                let mut lines = BufReader::new(reader).lines();
                if let Ok(Some(line)) = lines.next_line().await
                    && let Ok(req) = serde_json::from_str::<RpcRequest>(&line)
                {
                    let resp = h(&req);
                    let mut out = serde_json::to_string(&resp).unwrap();
                    out.push('\n');
                    let _ = writer.write_all(out.as_bytes()).await;
                    let _ = writer.flush().await;
                }
            });
        }
    });

    (tmp_dir, sock, handle)
}

#[tokio::test]
async fn clear_log_requires_yes_guard_without_hitting_daemon() {
    let args_human = CliArgs::try_parse_from([
        "plume",
        "--socket",
        "/tmp/nonexistent-plume.sock",
        "rules",
        "clear-log",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = args_human.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_rules_with_io(&args_human, action, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::Usage as i32);
        assert!(out.is_empty());
        assert!(String::from_utf8(err).unwrap().contains("--yes"));
    } else {
        panic!("expected Rules command");
    }

    let args_json = CliArgs::try_parse_from([
        "plume",
        "--json",
        "--socket",
        "/tmp/nonexistent-plume.sock",
        "rules",
        "clear-log",
        "--rule-id",
        "r1",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = args_json.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_rules_with_io(&args_json, action, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::Usage as i32);
        let parsed: Value = serde_json::from_slice(&out).unwrap();
        assert!(parsed["error"].as_str().unwrap().contains("--yes"));
    }
}

#[tokio::test]
async fn rule_audit_cli_validates_empty_flags_before_rpc() {
    for argv in [
        vec![
            "plume",
            "--socket",
            "/tmp/nonexistent.sock",
            "rules",
            "audit-log",
            "--rule-id",
            "   ",
        ],
        vec![
            "plume",
            "--socket",
            "/tmp/nonexistent.sock",
            "rules",
            "audit-log",
            "--account",
            "",
        ],
        vec![
            "plume",
            "--socket",
            "/tmp/nonexistent.sock",
            "rules",
            "clear-log",
            "--rule-id",
            " ",
            "--yes",
        ],
        vec![
            "plume",
            "--socket",
            "/tmp/nonexistent.sock",
            "rules",
            "preview",
            "   ",
        ],
    ] {
        let args = CliArgs::try_parse_from(argv).unwrap();
        if let CliCommand::Rules { ref action } = args.command {
            let mut out = Vec::new();
            let mut err = Vec::new();
            let code = run_rules_with_io(&args, action, &mut out, &mut err).await;
            assert_eq!(code, ExitCode::Usage as i32);
            assert!(!err.is_empty());
        }
    }
}

#[tokio::test]
async fn rule_audit_cli_executes_all_four_subcommands_human_and_json() {
    let recorded: Arc<Mutex<Vec<(String, Value)>>> = Arc::new(Mutex::new(Vec::new()));
    let recorded_srv = recorded.clone();

    let (tmp_dir, sock, server) = spawn_mock_unix_daemon(move |req| {
        recorded_srv
            .lock()
            .unwrap()
            .push((req.method.clone(), req.params.clone()));
        match req.method.as_str() {
            "rules.audit_log" => RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(vec![sample_log_entry()]).unwrap(),
            ),
            "rules.hit_stats" => RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(vec![RuleHitStat {
                    rule_id: "r1".to_owned(),
                    rule_name: "Work GitHub".to_owned(),
                    hit_count_logged: 12,
                    last_hit_ts: 1_700_000_200,
                }])
                .unwrap(),
            ),
            "rules.clear_audit_log" => RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(RuleAuditLogClearResult { deleted_count: 5 }).unwrap(),
            ),
            "rules.list" => RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(vec![sample_rule("r1", "Work GitHub")]).unwrap(),
            ),
            "rules.preview" => RpcResponse::ok(
                req.id.clone(),
                serde_json::to_value(RulePreviewResult {
                    matched_count: 3,
                    samples: vec![sample_preview_message()],
                })
                .unwrap(),
            ),
            other => RpcResponse::err(
                req.id.clone(),
                ERR_INVALID_PARAMS,
                format!("unexpected {other}"),
            ),
        }
    })
    .await;

    let sock_str = sock.to_string_lossy().into_owned();

    // 1. audit-log (human + limit clamping 999 -> 200)
    let log_human = CliArgs::try_parse_from([
        "plume",
        "--socket",
        &sock_str,
        "rules",
        "audit-log",
        "--rule-id",
        "r1",
        "--account",
        "work",
        "--limit",
        "999",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = log_human.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&log_human, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        assert!(err.is_empty());
        let text = String::from_utf8(out).unwrap();
        assert!(text.contains("Work GitHub"));
        assert!(text.contains("CI build passed"));
        assert!(text.contains("mark_read, category:updates"));
    }

    // 2. audit-log (--json)
    let log_json = CliArgs::try_parse_from([
        "plume",
        "--json",
        "--socket",
        &sock_str,
        "rules",
        "audit-log",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = log_json.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&log_json, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let parsed: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(parsed[0]["id"], "log-1");
    }

    // 3. stats (human + json)
    let stats_human =
        CliArgs::try_parse_from(["plume", "--socket", &sock_str, "rules", "stats"]).unwrap();
    if let CliCommand::Rules { ref action } = stats_human.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&stats_human, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let text = String::from_utf8(out).unwrap();
        assert!(text.contains("Work GitHub"));
        assert!(text.contains("12 hit(s)"));
    }

    let stats_json =
        CliArgs::try_parse_from(["plume", "--json", "--socket", &sock_str, "rules", "stats"])
            .unwrap();
    if let CliCommand::Rules { ref action } = stats_json.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&stats_json, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let parsed: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(parsed[0]["hit_count_logged"], 12);
    }

    // 4. clear-log --yes (human + json)
    let clear_human = CliArgs::try_parse_from([
        "plume",
        "--socket",
        &sock_str,
        "rules",
        "clear-log",
        "--rule-id",
        "r1",
        "--older-than-days",
        "30",
        "--yes",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = clear_human.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&clear_human, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let text = String::from_utf8(out).unwrap();
        assert!(text.contains("5"));
    }

    let clear_json = CliArgs::try_parse_from([
        "plume",
        "--json",
        "--socket",
        &sock_str,
        "rules",
        "clear-log",
        "--yes",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = clear_json.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&clear_json, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let parsed: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(parsed["deleted_count"], 5);
    }

    // 5. preview hit (human + json + limit clamping) & missing rule_id (NotFound)
    let preview_human = CliArgs::try_parse_from([
        "plume", "--socket", &sock_str, "rules", "preview", "r1", "--limit", "200",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = preview_human.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&preview_human, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let text = String::from_utf8(out).unwrap();
        assert!(text.contains("Work GitHub"));
        assert!(text.contains("Release PR ready"));
    }

    let preview_json = CliArgs::try_parse_from([
        "plume", "--json", "--socket", &sock_str, "rules", "preview", "r1",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = preview_json.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        assert_eq!(
            run_rules_with_io(&preview_json, action, &mut out, &mut err).await,
            ExitCode::Ok as i32
        );
        let parsed: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(parsed["matched_count"], 3);
        assert_eq!(parsed["samples"][0]["id"], "msg-42");
    }

    let preview_missing = CliArgs::try_parse_from([
        "plume",
        "--socket",
        &sock_str,
        "rules",
        "preview",
        "missing-id",
    ])
    .unwrap();
    if let CliCommand::Rules { ref action } = preview_missing.command {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_rules_with_io(&preview_missing, action, &mut out, &mut err).await;
        assert_eq!(code, ExitCode::NotFound as i32);
        assert!(String::from_utf8(err).unwrap().contains("missing-id"));
    }

    server.abort();
    let calls = recorded.lock().unwrap();
    assert_eq!(
        calls[0],
        (
            "rules.audit_log".to_owned(),
            json!({ "rule_id": "r1", "account_id": "work", "limit": 200 })
        )
    );
    assert_eq!(
        calls[1],
        (
            "rules.audit_log".to_owned(),
            json!({ "rule_id": Value::Null, "account_id": Value::Null, "limit": 50 })
        )
    );
    assert_eq!(calls[2].0, "rules.hit_stats");
    assert_eq!(calls[3].0, "rules.hit_stats");
    assert_eq!(
        calls[4],
        (
            "rules.clear_audit_log".to_owned(),
            json!({ "rule_id": "r1", "older_than_days": 30 })
        )
    );
    assert_eq!(
        calls[5],
        (
            "rules.clear_audit_log".to_owned(),
            json!({ "rule_id": Value::Null, "older_than_days": Value::Null })
        )
    );
    assert_eq!(calls[6].0, "rules.list");
    assert_eq!(calls[7].0, "rules.preview");
    assert_eq!(calls[7].1["rule"]["id"], "r1");
    assert_eq!(calls[7].1["limit"], 50);
    assert_eq!(calls[8].0, "rules.list");
    assert_eq!(calls[9].0, "rules.preview");
    assert_eq!(calls[9].1["limit"], 20);
    assert_eq!(calls[10].0, "rules.list");

    let _ = std::fs::remove_dir_all(&tmp_dir);
}
