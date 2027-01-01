use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::scheduling_cmd::{
    DEFAULT_LIST_LIMIT, DEFAULT_OOO_PREVIEW_LIMIT, DEFAULT_PREVIEW_COUNT, OooAction,
    OooCommandArgs, RecurringAction, RecurringCommandArgs, format_ooo_config_human,
    format_ooo_list_human, format_ooo_log_human, format_ooo_preview_human,
    format_recurring_list_human, format_recurring_preview_human, format_recurring_runs_human,
    run_ooo_with_writers, run_recurring_with_writers,
};
use clap::Parser;
use plume_protocol::{RpcRequest, RpcResponse};
use serde_json::{Value, json};
use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

#[cfg(unix)]
fn short_sched_socket_dir() -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("ps-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    (dir.clone(), dir.join("s.sock"))
}

fn cli_args(sock: PathBuf, json_mode: bool, command: CliCommand) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: Some(sock),
        url: None,
        token_file: None,
        command,
    }
}

fn dummy_cli_args(json_mode: bool, command: CliCommand) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: Some(PathBuf::from("/tmp/nonexistent-plume-sched.sock")),
        url: None,
        token_file: None,
        command,
    }
}

fn write_temp_json(name: &str, content: &str) -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("ps-json-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let path = dir.join(name);
    std::fs::write(&path, content).unwrap();
    (dir, path)
}

fn sample_schedule_json() -> Value {
    json!({
        "id": "",
        "account_id": "work",
        "title": "Weekly Status",
        "to": [{ "name": "Team", "address": "team@example.com" }],
        "cc": [],
        "bcc": [],
        "subject": "Weekly Status Update",
        "text_body": "All green.",
        "cadence": "weekly",
        "hour": 9,
        "minute": 30,
        "tz_offset_minutes": 480,
        "weekday": 1,
        "enabled": true
    })
}

fn sample_ooo_config_json() -> Value {
    json!({
        "account_id": "work",
        "enabled": true,
        "start_ts": 1_700_000_000i64,
        "end_ts": 1_700_500_000i64,
        "subject_prefix": "Out of Office:",
        "body_template": "Back next Monday.",
        "only_known_senders": false,
        "reply_once_per_sender_days": 7,
        "excluded_domains": ["noreply.example.com"]
    })
}

#[test]
fn recurring_and_ooo_clap_subcommands_parse_all_variants() {
    let parsed = CliArgs::try_parse_from(["plume", "recurring", "list", "--account", "work"])
        .expect("parse recurring list");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::List { account: Some(ref a) }
        }) if a == "work"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "recurring", "upsert", "--file", "sched.json"])
        .expect("parse recurring upsert");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::Upsert { ref file }
        }) if file == &PathBuf::from("sched.json")
    ));

    let parsed = CliArgs::try_parse_from(["plume", "recurring", "delete", "s1", "--yes"])
        .expect("parse recurring delete");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::Delete { ref id, yes: true }
        }) if id == "s1"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "recurring", "pause", "s1"])
        .expect("parse recurring pause");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::Pause { ref id }
        }) if id == "s1"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "recurring", "resume", "s1"])
        .expect("parse recurring resume");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::Resume { ref id }
        }) if id == "s1"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "recurring", "runs", "s1"])
        .expect("parse recurring runs");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::Runs { ref schedule_id, limit }
        }) if schedule_id == "s1" && limit == DEFAULT_LIST_LIMIT
    ));

    let parsed = CliArgs::try_parse_from([
        "plume",
        "recurring",
        "preview",
        "--file",
        "sched.json",
        "--from-ts",
        "1700000000",
    ])
    .expect("parse recurring preview");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::Preview { count, from_ts: Some(1_700_000_000), .. }
        }) if count == DEFAULT_PREVIEW_COUNT
    ));

    let parsed = CliArgs::try_parse_from(["plume", "recurring", "run-now", "s1", "--yes"])
        .expect("parse recurring run-now");
    assert!(matches!(
        parsed.command,
        CliCommand::Recurring(RecurringCommandArgs {
            action: RecurringAction::RunNow { ref id, yes: true }
        }) if id == "s1"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "ooo", "list"]).expect("parse ooo list");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::List
        })
    ));

    let parsed = CliArgs::try_parse_from(["plume", "ooo", "get", "work"]).expect("parse ooo get");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::Get { ref account_id }
        }) if account_id == "work"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "ooo", "set", "--file", "ooo.json"])
        .expect("parse ooo set");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::Set { ref file }
        }) if file == &PathBuf::from("ooo.json")
    ));

    let parsed = CliArgs::try_parse_from([
        "plume", "ooo", "preview", "work", "--file", "ooo.json", "--limit", "30",
    ])
    .expect("parse ooo preview");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::Preview { ref account_id, file: Some(_), limit: 30 }
        }) if account_id == "work"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "ooo", "preview", "work"])
        .expect("parse ooo preview default");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::Preview { limit, .. }
        }) if limit == DEFAULT_OOO_PREVIEW_LIMIT
    ));

    let parsed = CliArgs::try_parse_from(["plume", "ooo", "log", "gmail", "--limit", "100"])
        .expect("parse ooo log");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::Log { ref account_id, limit: 100 }
        }) if account_id == "gmail"
    ));

    let parsed = CliArgs::try_parse_from([
        "plume",
        "ooo",
        "clear-log",
        "gmail",
        "--sender",
        "alice@example.com",
        "--yes",
    ])
    .expect("parse ooo clear-log");
    assert!(matches!(
        parsed.command,
        CliCommand::Ooo(OooCommandArgs {
            action: OooAction::ClearLog { ref account_id, sender: Some(ref s), yes: true }
        }) if account_id == "gmail" && s == "alice@example.com"
    ));
}

#[tokio::test]
async fn destructive_and_send_actions_require_yes_flag_before_rpc() {
    let delete_opts = RecurringCommandArgs {
        action: RecurringAction::Delete {
            id: "s1".to_owned(),
            yes: false,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_recurring_with_writers(
        &dummy_cli_args(false, CliCommand::Recurring(delete_opts.clone())),
        &delete_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(String::from_utf8(err).unwrap().contains("--yes"));

    let mut json_out = Vec::new();
    let mut json_err = Vec::new();
    let code = run_recurring_with_writers(
        &dummy_cli_args(true, CliCommand::Recurring(delete_opts.clone())),
        &delete_opts,
        &mut json_out,
        &mut json_err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    let err_json: Value = serde_json::from_slice(&json_out).unwrap();
    assert_eq!(err_json["exit_code"], ExitCode::Usage as i32);
    assert!(err_json["error"].as_str().unwrap().contains("--yes"));

    let run_now_opts = RecurringCommandArgs {
        action: RecurringAction::RunNow {
            id: "s1".to_owned(),
            yes: false,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_recurring_with_writers(
        &dummy_cli_args(false, CliCommand::Recurring(run_now_opts.clone())),
        &run_now_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(String::from_utf8(err).unwrap().contains("--yes"));

    let clear_opts = OooCommandArgs {
        action: OooAction::ClearLog {
            account_id: "gmail".to_owned(),
            sender: None,
            yes: false,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_ooo_with_writers(
        &dummy_cli_args(false, CliCommand::Ooo(clear_opts.clone())),
        &clear_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(String::from_utf8(err).unwrap().contains("--yes"));
}

#[tokio::test]
async fn validation_rejects_empty_ids_invalid_files_and_out_of_range_bounds() {
    let (dir, bad_json_path) = write_temp_json("bad.json", "[1, 2, 3]");
    let (_, missing_fields_path) = write_temp_json("empty_obj.json", "{}");

    let recurring_bad_cases = [
        RecurringCommandArgs {
            action: RecurringAction::List {
                account: Some("  ".to_owned()),
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Pause {
                id: "   ".to_owned(),
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Runs {
                schedule_id: "s1".to_owned(),
                limit: 0,
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Runs {
                schedule_id: "s1".to_owned(),
                limit: 201,
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Preview {
                file: bad_json_path.clone(),
                count: 5,
                from_ts: None,
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Preview {
                file: missing_fields_path.clone(),
                count: 5,
                from_ts: None,
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Preview {
                file: dir.join("does-not-exist.json"),
                count: 5,
                from_ts: None,
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Preview {
                file: bad_json_path.clone(),
                count: 21,
                from_ts: None,
            },
        },
    ];

    for opts in recurring_bad_cases {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_recurring_with_writers(
            &dummy_cli_args(false, CliCommand::Recurring(opts.clone())),
            &opts,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(
            code,
            ExitCode::Usage as i32,
            "expected usage error for {opts:?}"
        );
    }

    let ooo_bad_cases = [
        OooCommandArgs {
            action: OooAction::Get {
                account_id: "  ".to_owned(),
            },
        },
        OooCommandArgs {
            action: OooAction::Set {
                file: bad_json_path.clone(),
            },
        },
        OooCommandArgs {
            action: OooAction::Set {
                file: missing_fields_path.clone(),
            },
        },
        OooCommandArgs {
            action: OooAction::Preview {
                account_id: "work".to_owned(),
                file: None,
                limit: 0,
            },
        },
        OooCommandArgs {
            action: OooAction::Preview {
                account_id: "work".to_owned(),
                file: None,
                limit: 101,
            },
        },
        OooCommandArgs {
            action: OooAction::Log {
                account_id: "work".to_owned(),
                limit: 201,
            },
        },
        OooCommandArgs {
            action: OooAction::ClearLog {
                account_id: "work".to_owned(),
                sender: Some("   ".to_owned()),
                yes: true,
            },
        },
    ];

    for opts in ooo_bad_cases {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_ooo_with_writers(
            &dummy_cli_args(false, CliCommand::Ooo(opts.clone())),
            &opts,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(
            code,
            ExitCode::Usage as i32,
            "expected usage error for {opts:?}"
        );
    }

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn human_formatters_render_empty_and_populated_outputs() {
    assert_eq!(
        format_recurring_list_human(&json!({ "schedules": [] })),
        "No recurring schedules configured."
    );
    let sched_table = format_recurring_list_human(&json!({
        "schedules": [{
            "id": "sched-1",
            "account_id": "work",
            "title": "Friday Digest",
            "to": [{ "address": "team@example.com" }],
            "subject": "Digest",
            "cadence": "weekly",
            "hour": 17,
            "minute": 5,
            "tz_offset_minutes": 480,
            "weekday": 5,
            "enabled": true,
            "run_count": 3,
            "next_run_ts": 1700000000
        }]
    }));
    assert!(sched_table.contains("sched-1"));
    assert!(sched_table.contains("Friday Digest"));
    assert!(sched_table.contains("enabled"));
    assert!(sched_table.contains("weekly 17:05"));

    assert_eq!(
        format_recurring_runs_human(&json!({ "runs": [] })),
        "No recurring run entries found."
    );
    let runs_table = format_recurring_runs_human(&json!({
        "runs": [{
            "id": "run-1",
            "schedule_id": "sched-1",
            "scheduled_for_ts": 1700000000,
            "outbox_id": "obx-9",
            "status": "manual",
            "created_at_ts": 1700000005
        }]
    }));
    assert!(runs_table.contains("run-1"));
    assert!(runs_table.contains("manual"));
    assert!(runs_table.contains("obx-9"));

    assert_eq!(
        format_recurring_preview_human(&json!({ "timestamps": [] })),
        "No upcoming runs scheduled."
    );
    let preview_txt = format_recurring_preview_human(&json!({ "timestamps": [1700000000] }));
    assert!(preview_txt.contains("1."));
    assert!(preview_txt.contains("2023-11-14"));

    assert_eq!(
        format_ooo_list_human(&json!({ "configs": [] })),
        "No out-of-office configurations saved."
    );
    let ooo_list = format_ooo_list_human(&json!({
        "configs": [{
            "account_id": "work",
            "enabled": true,
            "subject_prefix": "OOO:",
            "reply_once_per_sender_days": 7
        }]
    }));
    assert!(ooo_list.contains("work"));
    assert!(ooo_list.contains("enabled"));
    assert!(ooo_list.contains("7d"));

    let ooo_single = format_ooo_config_human(&sample_ooo_config_json());
    assert!(ooo_single.contains("Account: work"));
    assert!(ooo_single.contains("Status: enabled"));
    assert!(ooo_single.contains("Cooldown: 7 day(s)"));

    let ooo_preview = format_ooo_preview_human(&json!({
        "account_id": "work",
        "evaluated_at_ts": 1700000000,
        "eligible_count": 1,
        "skipped_count": 1,
        "items": [
            {
                "message_id": "m1",
                "sender_addr": "alice@example.com",
                "subject": "Question",
                "date_ts": 1700000000,
                "eligible": true,
                "skip_reason": null
            },
            {
                "message_id": "m2",
                "sender_addr": "noreply@example.com",
                "subject": "Alert",
                "date_ts": 1700000000,
                "eligible": false,
                "skip_reason": "automated_or_list"
            }
        ]
    }));
    assert!(ooo_preview.contains("eligible=1, skipped=1"));
    assert!(ooo_preview.contains("alice@example.com"));
    assert!(ooo_preview.contains("automated_or_list"));

    assert_eq!(
        format_ooo_log_human(&json!({ "entries": [] })),
        "No out-of-office cooldown log entries found."
    );
    let ooo_log = format_ooo_log_human(&json!({
        "entries": [{
            "account_id": "gmail",
            "sender_addr": "david@partner.dev",
            "last_replied_ts": 1700000000
        }]
    }));
    assert!(ooo_log.contains("gmail"));
    assert!(ooo_log.contains("david@partner.dev"));
}

#[cfg(unix)]
#[tokio::test]
async fn recurring_and_ooo_commands_execute_rpc_end_to_end_with_json_and_files() {
    let (sock_dir, sock_path) = short_sched_socket_dir();
    let (json_dir, sched_path) = write_temp_json("sched.json", &sample_schedule_json().to_string());
    let ooo_path = json_dir.join("ooo.json");
    std::fs::write(&ooo_path, sample_ooo_config_json().to_string()).unwrap();
    let wrapped_sched_path = json_dir.join("wrapped_sched.json");
    std::fs::write(
        &wrapped_sched_path,
        json!({ "schedule": sample_schedule_json() }).to_string(),
    )
    .unwrap();
    let override_ooo_path = json_dir.join("override_ooo.json");
    std::fs::write(
        &override_ooo_path,
        json!({ "enabled": true, "subject_prefix": "Vacation:" }).to_string(),
    )
    .unwrap();

    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();
    let server = tokio::spawn(async move {
        let mut recorded = Vec::new();
        for _ in 0..14 {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            let req: RpcRequest = serde_json::from_str(line.trim()).unwrap();
            recorded.push((req.method.clone(), req.params.clone()));
            let result = match req.method.as_str() {
                "recurring.list" => json!({ "schedules": [sample_schedule_json()] }),
                "recurring.upsert" => sample_schedule_json(),
                "recurring.delete" => json!({ "deleted": true }),
                "recurring.set_paused" => {
                    let mut s = sample_schedule_json();
                    s["enabled"] = json!(!req.params["paused"].as_bool().unwrap_or(false));
                    s
                }
                "recurring.list_runs" => json!({ "runs": [] }),
                "recurring.preview" => json!({ "timestamps": [1_700_000_000] }),
                "recurring.run_now" => json!({
                    "outbox_item": { "id": "obx-1" },
                    "run_entry": { "id": "run-1" }
                }),
                "accounts.list_ooo" => json!({ "configs": [sample_ooo_config_json()] }),
                "accounts.get_ooo" | "accounts.set_ooo" => sample_ooo_config_json(),
                "accounts.preview_ooo" => json!({
                    "account_id": "work",
                    "evaluated_at_ts": 1_700_000_000,
                    "eligible_count": 0,
                    "skipped_count": 0,
                    "items": []
                }),
                "accounts.list_ooo_log" => json!({ "entries": [] }),
                "accounts.clear_ooo_log" => json!({ "removed": 2 }),
                other => json!({ "unexpected": other }),
            };
            let resp = RpcResponse::ok(req.id, result);
            w.write_all(format!("{}\n", serde_json::to_string(&resp).unwrap()).as_bytes())
                .await
                .unwrap();
            w.flush().await.unwrap();
        }
        recorded
    });

    // 1. recurring upsert --file in --json mode
    let upsert_opts = RecurringCommandArgs {
        action: RecurringAction::Upsert { file: sched_path },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_recurring_with_writers(
        &cli_args(
            sock_path.clone(),
            true,
            CliCommand::Recurring(upsert_opts.clone()),
        ),
        &upsert_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let upsert_json: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(upsert_json["title"], "Weekly Status");

    // 2. recurring delete --yes in human mode
    let del_opts = RecurringCommandArgs {
        action: RecurringAction::Delete {
            id: "sched-1".to_owned(),
            yes: true,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_recurring_with_writers(
        &cli_args(
            sock_path.clone(),
            false,
            CliCommand::Recurring(del_opts.clone()),
        ),
        &del_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert!(
        String::from_utf8(out)
            .unwrap()
            .contains("Deleted recurring schedule sched-1")
    );

    // 3. ooo set --file in --json mode
    let set_opts = OooCommandArgs {
        action: OooAction::Set { file: ooo_path },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_ooo_with_writers(
        &cli_args(sock_path.clone(), true, CliCommand::Ooo(set_opts.clone())),
        &set_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let ooo_json: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(ooo_json["account_id"], "work");

    // 4. ooo clear-log --yes in human mode
    let clear_opts = OooCommandArgs {
        action: OooAction::ClearLog {
            account_id: "work".to_owned(),
            sender: Some("bob@example.com".to_owned()),
            yes: true,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_ooo_with_writers(
        &cli_args(
            sock_path.clone(),
            false,
            CliCommand::Ooo(clear_opts.clone()),
        ),
        &clear_opts,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let clear_txt = String::from_utf8(out).unwrap();
    assert!(clear_txt.contains("Cleared 2"));
    assert!(clear_txt.contains("bob@example.com"));

    // 5..14 remaining recurring & ooo actions
    let remaining_recurring = [
        RecurringCommandArgs {
            action: RecurringAction::List {
                account: Some("work".to_owned()),
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Pause {
                id: "s1".to_owned(),
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Resume {
                id: "s1".to_owned(),
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Runs {
                schedule_id: "s1".to_owned(),
                limit: 25,
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::Preview {
                file: wrapped_sched_path,
                count: 3,
                from_ts: Some(1_700_000_000),
            },
        },
        RecurringCommandArgs {
            action: RecurringAction::RunNow {
                id: "s1".to_owned(),
                yes: true,
            },
        },
    ];
    for opts in remaining_recurring {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_recurring_with_writers(
            &cli_args(
                sock_path.clone(),
                false,
                CliCommand::Recurring(opts.clone()),
            ),
            &opts,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32, "failed {opts:?}");
        assert!(!out.is_empty());
    }

    let remaining_ooo = [
        OooCommandArgs {
            action: OooAction::List,
        },
        OooCommandArgs {
            action: OooAction::Get {
                account_id: "work".to_owned(),
            },
        },
        OooCommandArgs {
            action: OooAction::Preview {
                account_id: "work".to_owned(),
                file: Some(override_ooo_path),
                limit: 15,
            },
        },
        OooCommandArgs {
            action: OooAction::Log {
                account_id: "work".to_owned(),
                limit: 40,
            },
        },
    ];
    for opts in remaining_ooo {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_ooo_with_writers(
            &cli_args(sock_path.clone(), false, CliCommand::Ooo(opts.clone())),
            &opts,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32, "failed {opts:?}");
        assert!(!out.is_empty());
    }

    let recorded = server.await.unwrap();
    assert_eq!(recorded.len(), 14);
    assert_eq!(recorded[0].0, "recurring.upsert");
    assert!(recorded[0].1["schedule"].is_object());
    assert_eq!(
        recorded[1],
        ("recurring.delete".to_owned(), json!({ "id": "sched-1" }))
    );
    assert_eq!(recorded[2].0, "accounts.set_ooo");
    assert!(recorded[2].1["config"].is_object());
    assert_eq!(
        recorded[3],
        (
            "accounts.clear_ooo_log".to_owned(),
            json!({ "account_id": "work", "sender_addr": "bob@example.com" })
        )
    );
    assert_eq!(
        recorded[4],
        ("recurring.list".to_owned(), json!({ "account_id": "work" }))
    );
    assert_eq!(
        recorded[5],
        (
            "recurring.set_paused".to_owned(),
            json!({ "id": "s1", "paused": true })
        )
    );
    assert_eq!(
        recorded[6],
        (
            "recurring.set_paused".to_owned(),
            json!({ "id": "s1", "paused": false })
        )
    );
    assert_eq!(
        recorded[7],
        (
            "recurring.list_runs".to_owned(),
            json!({ "schedule_id": "s1", "limit": 25 })
        )
    );
    assert_eq!(recorded[8].0, "recurring.preview");
    assert_eq!(recorded[8].1["count"], 3);
    assert_eq!(recorded[8].1["from_ts"], 1_700_000_000);
    assert_eq!(
        recorded[9],
        ("recurring.run_now".to_owned(), json!({ "id": "s1" }))
    );
    assert_eq!(recorded[10], ("accounts.list_ooo".to_owned(), json!({})));
    assert_eq!(
        recorded[11],
        (
            "accounts.get_ooo".to_owned(),
            json!({ "account_id": "work" })
        )
    );
    assert_eq!(recorded[12].0, "accounts.preview_ooo");
    assert_eq!(recorded[12].1["config"]["account_id"], "work");
    assert_eq!(recorded[12].1["limit"], 15);
    assert_eq!(
        recorded[13],
        (
            "accounts.list_ooo_log".to_owned(),
            json!({ "account_id": "work", "limit": 40 })
        )
    );

    let _ = std::fs::remove_dir_all(&sock_dir);
    let _ = std::fs::remove_dir_all(&json_dir);
}
