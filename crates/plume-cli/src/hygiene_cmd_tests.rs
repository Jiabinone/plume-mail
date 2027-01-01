use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::hygiene_cmd::{
    DEFAULT_DUPLICATES_LIMIT, DEFAULT_HOGS_LIMIT, DuplicatesAction, DuplicatesCommandArgs,
    MAX_EVICT_BATCH, OutboxAction, OutboxCommandArgs, StorageAction, StorageCommandArgs,
    format_bytes, format_cleanup_duplicates_human, format_evict_cache_human,
    format_muted_threads_human, format_outbox_discard_human, format_outbox_inspect_human,
    format_outbox_list_human, format_outbox_retry_human, format_prune_cache_human,
    format_scan_duplicates_human, format_space_hogs_human, format_vacuum_human,
    run_muted_with_writers, run_outbox_with_writers, run_storage_with_writers,
};
use clap::Parser;
use plume_protocol::{RpcRequest, RpcResponse};
use serde_json::{Value, json};
use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

#[cfg(unix)]
fn short_hygiene_socket_dir() -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("ph-{short}"));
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
        socket: Some(PathBuf::from("/tmp/nonexistent-plume-hygiene.sock")),
        url: None,
        token_file: None,
        command,
    }
}

#[test]
fn hygiene_clap_subcommands_parse_all_variants() {
    let parsed = CliArgs::try_parse_from(["plume", "storage", "hogs", "--account", "work"])
        .expect("parse storage hogs");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Hogs { account: Some(ref a), limit }
        }) if a == "work" && limit == DEFAULT_HOGS_LIMIT
    ));

    let parsed = CliArgs::try_parse_from(["plume", "storage", "evict", "m1", "m2", "--dry-run"])
        .expect("parse storage evict");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Evict { ref message_ids, dry_run: true, yes: false }
        }) if message_ids == &["m1", "m2"]
    ));

    let parsed = CliArgs::try_parse_from([
        "plume",
        "storage",
        "duplicates",
        "scan",
        "--account",
        "gmail",
    ])
    .expect("parse duplicates scan");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Duplicates(DuplicatesCommandArgs {
                action: DuplicatesAction::Scan { account: Some(ref a), limit }
            })
        }) if a == "gmail" && limit == DEFAULT_DUPLICATES_LIMIT
    ));

    let parsed = CliArgs::try_parse_from([
        "plume",
        "storage",
        "duplicates",
        "cleanup",
        "d1",
        "d2",
        "--yes",
    ])
    .expect("parse duplicates cleanup");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Duplicates(DuplicatesCommandArgs {
                action: DuplicatesAction::Cleanup { ref message_ids, dry_run: false, yes: true }
            })
        }) if message_ids == &["d1", "d2"]
    ));

    let parsed = CliArgs::try_parse_from([
        "plume",
        "storage",
        "prune",
        "--older-than-days",
        "14",
        "--include-ai-cache",
    ])
    .expect("parse storage prune");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Prune {
                older_than_days: Some(14),
                no_attachments: false,
                include_ai_cache: true
            }
        })
    ));

    let parsed = CliArgs::try_parse_from(["plume", "storage", "prune", "--no-attachments"])
        .expect("parse storage prune --no-attachments");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Prune {
                older_than_days: None,
                no_attachments: true,
                include_ai_cache: false
            }
        })
    ));

    let parsed =
        CliArgs::try_parse_from(["plume", "storage", "vacuum"]).expect("parse storage vacuum");
    assert!(matches!(
        parsed.command,
        CliCommand::Storage(StorageCommandArgs {
            action: StorageAction::Vacuum
        })
    ));

    let parsed = CliArgs::try_parse_from(["plume", "outbox", "--pending-only"])
        .expect("parse legacy outbox --pending-only");
    assert!(matches!(
        parsed.command,
        CliCommand::Outbox(OutboxCommandArgs {
            pending_only: true,
            action: None
        })
    ));

    let parsed = CliArgs::try_parse_from(["plume", "outbox", "list", "--pending-only"])
        .expect("parse outbox list");
    assert!(matches!(
        parsed.command,
        CliCommand::Outbox(OutboxCommandArgs {
            pending_only: false,
            action: Some(OutboxAction::List { pending_only: true })
        })
    ));

    let parsed = CliArgs::try_parse_from(["plume", "outbox", "inspect", "obx-1"])
        .expect("parse outbox inspect");
    assert!(matches!(
        parsed.command,
        CliCommand::Outbox(OutboxCommandArgs {
            pending_only: false,
            action: Some(OutboxAction::Inspect { ref outbox_id })
        }) if outbox_id == "obx-1"
    ));

    let parsed =
        CliArgs::try_parse_from(["plume", "outbox", "retry", "obx-2"]).expect("parse outbox retry");
    assert!(matches!(
        parsed.command,
        CliCommand::Outbox(OutboxCommandArgs {
            pending_only: false,
            action: Some(OutboxAction::Retry { ref outbox_id })
        }) if outbox_id == "obx-2"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "outbox", "discard", "obx-3", "--yes"])
        .expect("parse outbox discard");
    assert!(matches!(
        parsed.command,
        CliCommand::Outbox(OutboxCommandArgs {
            pending_only: false,
            action: Some(OutboxAction::Discard { ref outbox_id, yes: true })
        }) if outbox_id == "obx-3"
    ));

    let parsed = CliArgs::try_parse_from(["plume", "muted"]).expect("parse muted");
    assert!(matches!(parsed.command, CliCommand::Muted));
}

#[tokio::test]
async fn yes_safeguard_and_dry_run_work_offline_without_rpc() {
    // 1. evict without --yes -> Usage error
    let evict_no_yes = StorageCommandArgs {
        action: StorageAction::Evict {
            message_ids: vec!["m1".to_owned()],
            dry_run: false,
            yes: false,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_storage_with_writers(
        &dummy_cli_args(false, CliCommand::Storage(evict_no_yes.clone())),
        &evict_no_yes,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(String::from_utf8(err).unwrap().contains("--yes"));

    // 2. evict --dry-run succeeds without --yes or daemon (both human & json)
    let evict_dry = StorageCommandArgs {
        action: StorageAction::Evict {
            message_ids: vec![" m1 ".to_owned(), "m2".to_owned()],
            dry_run: true,
            yes: false,
        },
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_storage_with_writers(
        &dummy_cli_args(true, CliCommand::Storage(evict_dry.clone())),
        &evict_dry,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let preview: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(preview["dry_run"], true);
    assert_eq!(preview["count"], 2);
    assert_eq!(preview["message_ids"], json!(["m1", "m2"]));

    // 3. duplicates cleanup without --yes -> Usage error (json error mode)
    let dup_no_yes = StorageCommandArgs {
        action: StorageAction::Duplicates(DuplicatesCommandArgs {
            action: DuplicatesAction::Cleanup {
                message_ids: vec!["d1".to_owned()],
                dry_run: false,
                yes: false,
            },
        }),
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_storage_with_writers(
        &dummy_cli_args(true, CliCommand::Storage(dup_no_yes.clone())),
        &dup_no_yes,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    let err_json: Value = serde_json::from_slice(&out).unwrap();
    assert!(err_json["error"].as_str().unwrap().contains("--yes"));

    // 4. duplicates cleanup --dry-run succeeds offline
    let dup_dry = StorageCommandArgs {
        action: StorageAction::Duplicates(DuplicatesCommandArgs {
            action: DuplicatesAction::Cleanup {
                message_ids: vec!["d1".to_owned()],
                dry_run: true,
                yes: false,
            },
        }),
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_storage_with_writers(
        &dummy_cli_args(false, CliCommand::Storage(dup_dry.clone())),
        &dup_dry,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert!(String::from_utf8(out).unwrap().contains("Dry run"));

    // 5. outbox discard without --yes -> Usage error
    let discard_no_yes = OutboxCommandArgs {
        pending_only: false,
        action: Some(OutboxAction::Discard {
            outbox_id: "obx-1".to_owned(),
            yes: false,
        }),
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_outbox_with_writers(
        &dummy_cli_args(false, CliCommand::Outbox(discard_no_yes.clone())),
        &discard_no_yes,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Usage as i32);
    assert!(String::from_utf8(err).unwrap().contains("--yes"));
}

#[tokio::test]
async fn validation_rejects_invalid_bounds_empty_ids_and_conflicting_flags() {
    let oversized: Vec<String> = (0..=MAX_EVICT_BATCH).map(|i| format!("m-{i}")).collect();
    let storage_bad_cases = [
        StorageCommandArgs {
            action: StorageAction::Hogs {
                account: Some("   ".to_owned()),
                limit: 10,
            },
        },
        StorageCommandArgs {
            action: StorageAction::Hogs {
                account: None,
                limit: 0,
            },
        },
        StorageCommandArgs {
            action: StorageAction::Hogs {
                account: None,
                limit: 101,
            },
        },
        StorageCommandArgs {
            action: StorageAction::Evict {
                message_ids: vec!["  ".to_owned()],
                dry_run: true,
                yes: false,
            },
        },
        StorageCommandArgs {
            action: StorageAction::Evict {
                message_ids: oversized,
                dry_run: true,
                yes: false,
            },
        },
        StorageCommandArgs {
            action: StorageAction::Duplicates(DuplicatesCommandArgs {
                action: DuplicatesAction::Scan {
                    account: Some("".to_owned()),
                    limit: 50,
                },
            }),
        },
        StorageCommandArgs {
            action: StorageAction::Duplicates(DuplicatesCommandArgs {
                action: DuplicatesAction::Scan {
                    account: None,
                    limit: 201,
                },
            }),
        },
        StorageCommandArgs {
            action: StorageAction::Prune {
                older_than_days: Some(30),
                no_attachments: true,
                include_ai_cache: false,
            },
        },
    ];

    for opts in storage_bad_cases {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_storage_with_writers(
            &dummy_cli_args(false, CliCommand::Storage(opts.clone())),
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

    let outbox_bad_cases = [
        OutboxCommandArgs {
            pending_only: false,
            action: Some(OutboxAction::Inspect {
                outbox_id: "   ".to_owned(),
            }),
        },
        OutboxCommandArgs {
            pending_only: false,
            action: Some(OutboxAction::Retry {
                outbox_id: "".to_owned(),
            }),
        },
        OutboxCommandArgs {
            pending_only: true,
            action: Some(OutboxAction::Inspect {
                outbox_id: "obx-1".to_owned(),
            }),
        },
    ];

    for opts in outbox_bad_cases {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_outbox_with_writers(
            &dummy_cli_args(false, CliCommand::Outbox(opts.clone())),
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
}

#[test]
fn human_formatters_render_empty_and_populated_outputs() {
    assert_eq!(format_bytes(512), "512 B");
    assert_eq!(format_bytes(2048), "2.0 KB");
    assert_eq!(format_bytes(3 * 1024 * 1024), "3.00 MB");

    assert_eq!(
        format_space_hogs_human(&json!({ "top_messages": [], "top_senders": [] })),
        "No cached messages or attachments contributing to storage footprint."
    );
    let hogs = format_space_hogs_human(&json!({
        "total_reclaimable_bytes": 4_194_304,
        "top_messages": [{
            "message_id": "m1",
            "account_id": "work",
            "subject": "Quarterly Deck",
            "from_address": "ceo@example.com",
            "body_bytes": 1024,
            "attachment_bytes": 4_193_280,
            "attachment_count": 2,
            "total_bytes": 4_194_304
        }],
        "top_senders": [{
            "sender_address": "ceo@example.com",
            "message_count": 3,
            "attachment_count": 2,
            "total_bytes": 4_194_304
        }]
    }));
    assert!(hogs.contains("4.00 MB"));
    assert!(hogs.contains("Quarterly Deck"));
    assert!(hogs.contains("ceo@example.com"));

    let evict = format_evict_cache_human(&json!({
        "evicted_messages": 2,
        "reclaimed_body_bytes": 2048,
        "reclaimed_attachment_bytes": 1048576
    }));
    assert!(evict.contains("2 message(s)"));
    assert!(evict.contains("metadata preserved"));

    assert_eq!(
        format_scan_duplicates_human(&json!({ "groups": [] })),
        "No duplicate messages found."
    );
    let dups = format_scan_duplicates_human(&json!({
        "total_groups": 1,
        "total_redundant_copies": 2,
        "total_reclaimable_bytes": 8192,
        "groups": [{
            "keep_copy": { "message_id": "keep-1" },
            "redundant_copies": [{ "message_id": "dup-1" }, { "message_id": "dup-2" }],
            "reclaimable_bytes": 8192,
            "from_addr": "news@example.com",
            "subject": "Weekly Digest"
        }]
    }));
    assert!(dups.contains("keep-1"));
    assert!(dups.contains("dup-1,dup-2"));

    assert!(
        format_cleanup_duplicates_human(&json!({
            "removed_count": 2,
            "skipped_last_copy_count": 1,
            "reclaimed_bytes": 8192
        }))
        .contains("skipped 1")
    );
    assert!(
        format_prune_cache_human(&json!({
            "pruned_attachments": 4,
            "reclaimed_attachment_bytes": 2048,
            "cleared_ai_entries": 3,
            "reclaimed_ai_bytes": 1024,
            "total_reclaimed_bytes": 3072
        }))
        .contains("4 attachment file(s)")
    );
    assert!(
        format_vacuum_human(&json!({
            "before_bytes": 4096,
            "after_bytes": 2048,
            "reclaimed_bytes": 2048
        }))
        .contains("VACUUM complete")
    );

    assert_eq!(format_outbox_list_human(&json!([])), "Outbox is empty.");
    let obx_list = format_outbox_list_human(&json!([{
        "id": "obx-1",
        "status": "failed",
        "account_id": "work",
        "attempts": 3,
        "to": [{ "address": "bob@example.com" }],
        "subject": "Contract",
        "last_error": "535 auth failed"
    }]));
    assert!(obx_list.contains("obx-1"));
    assert!(obx_list.contains("535 auth failed"));

    let obx_inspect = format_outbox_inspect_human(&json!({
        "item": {
            "id": "obx-1",
            "status": "failed",
            "account_id": "work",
            "attempts": 2,
            "created_at_ts": 1700000000,
            "updated_at_ts": 1700000060,
            "last_error": "421 timeout"
        },
        "request": {
            "to": [{ "address": "bob@example.com" }],
            "cc": [],
            "subject": "Contract",
            "text_body": "See attached.",
            "attachments": [{ "upload_id": "u1" }]
        }
    }));
    assert!(obx_inspect.contains("Outbox ID: obx-1"));
    assert!(obx_inspect.contains("421 timeout"));
    assert!(obx_inspect.contains("Attachments: 1"));

    assert!(
        format_outbox_retry_human(
            &json!({ "id": "obx-1", "status": "queued", "account_id": "work" })
        )
        .contains("Re-queued outbox item obx-1")
    );
    assert!(
        format_outbox_discard_human(
            &json!({ "id": "obx-2", "status": "failed", "account_id": "work" })
        )
        .contains("Discarded outbox item obx-2")
    );
    assert_eq!(format_muted_threads_human(&json!([])), "No muted threads.");
    assert!(format_muted_threads_human(&json!(["thr-1", "thr-2"])).contains("Muted Threads (2):"));
}

#[cfg(unix)]
#[tokio::test]
async fn hygiene_commands_execute_rpc_end_to_end_over_unix_socket() {
    let (sock_dir, sock_path) = short_hygiene_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        let mut recorded = Vec::new();
        for _ in 0..11 {
            let (stream, _) = listener.accept().await.unwrap();
            let (r, mut w) = stream.into_split();
            let mut reader = BufReader::new(r);
            let mut line = String::new();
            reader.read_line(&mut line).await.unwrap();
            let req: RpcRequest = serde_json::from_str(line.trim()).unwrap();
            recorded.push((req.method.clone(), req.params.clone()));
            let result = match req.method.as_str() {
                "storage.space_hogs" => json!({
                    "top_messages": [],
                    "top_senders": [],
                    "total_reclaimable_bytes": 1024
                }),
                "storage.evict_message_cache" => json!({
                    "evicted_messages": 2,
                    "reclaimed_body_bytes": 512,
                    "reclaimed_attachment_bytes": 1024
                }),
                "storage.scan_duplicates" => json!({
                    "total_groups": 1,
                    "total_redundant_copies": 1,
                    "total_reclaimable_bytes": 2048,
                    "groups": []
                }),
                "storage.cleanup_duplicates" => json!({
                    "removed_count": 1,
                    "skipped_last_copy_count": 0,
                    "reclaimed_bytes": 2048
                }),
                "storage.prune_cache" => json!({
                    "pruned_attachments": 3,
                    "reclaimed_attachment_bytes": 4096,
                    "cleared_ai_entries": 1,
                    "reclaimed_ai_bytes": 256,
                    "total_reclaimed_bytes": 4352
                }),
                "storage.vacuum" => json!({
                    "before_bytes": 8192,
                    "after_bytes": 4096,
                    "reclaimed_bytes": 4096
                }),
                "outbox.list" => {
                    json!([{ "id": "obx-1", "status": "failed", "account_id": "work", "attempts": 1 }])
                }
                "outbox.get_request" => json!({
                    "item": { "id": "obx-1", "status": "failed", "account_id": "work", "attempts": 1 },
                    "request": { "account_id": "work", "subject": "Hello", "to": [{ "address": "a@b.com" }] }
                }),
                "outbox.retry" => {
                    json!({ "id": "obx-1", "status": "queued", "account_id": "work" })
                }
                "outbox.discard" => {
                    json!({ "id": "obx-2", "status": "failed", "account_id": "work" })
                }
                "threads.list_muted" => json!(["thr-1"]),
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

    let storage_calls = [
        (
            true,
            StorageCommandArgs {
                action: StorageAction::Hogs {
                    account: Some("work".to_owned()),
                    limit: 5,
                },
            },
        ),
        (
            false,
            StorageCommandArgs {
                action: StorageAction::Evict {
                    message_ids: vec!["m1".to_owned(), "m2".to_owned()],
                    dry_run: false,
                    yes: true,
                },
            },
        ),
        (
            true,
            StorageCommandArgs {
                action: StorageAction::Duplicates(DuplicatesCommandArgs {
                    action: DuplicatesAction::Scan {
                        account: Some("gmail".to_owned()),
                        limit: 25,
                    },
                }),
            },
        ),
        (
            false,
            StorageCommandArgs {
                action: StorageAction::Duplicates(DuplicatesCommandArgs {
                    action: DuplicatesAction::Cleanup {
                        message_ids: vec!["dup-1".to_owned()],
                        dry_run: false,
                        yes: true,
                    },
                }),
            },
        ),
        (
            false,
            StorageCommandArgs {
                action: StorageAction::Prune {
                    older_than_days: None,
                    no_attachments: true,
                    include_ai_cache: false,
                },
            },
        ),
        (
            true,
            StorageCommandArgs {
                action: StorageAction::Vacuum,
            },
        ),
    ];

    for (json_mode, opts) in storage_calls {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_storage_with_writers(
            &cli_args(
                sock_path.clone(),
                json_mode,
                CliCommand::Storage(opts.clone()),
            ),
            &opts,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32, "failed {opts:?}");
        if json_mode {
            let _: Value = serde_json::from_slice(&out).unwrap();
        }
    }

    let outbox_calls = [
        (
            false,
            OutboxCommandArgs {
                pending_only: true,
                action: None,
            },
        ),
        (
            true,
            OutboxCommandArgs {
                pending_only: false,
                action: Some(OutboxAction::Inspect {
                    outbox_id: "obx-1".to_owned(),
                }),
            },
        ),
        (
            false,
            OutboxCommandArgs {
                pending_only: false,
                action: Some(OutboxAction::Retry {
                    outbox_id: "obx-1".to_owned(),
                }),
            },
        ),
        (
            false,
            OutboxCommandArgs {
                pending_only: false,
                action: Some(OutboxAction::Discard {
                    outbox_id: "obx-2".to_owned(),
                    yes: true,
                }),
            },
        ),
    ];

    for (json_mode, opts) in outbox_calls {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let code = run_outbox_with_writers(
            &cli_args(
                sock_path.clone(),
                json_mode,
                CliCommand::Outbox(opts.clone()),
            ),
            &opts,
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32, "failed {opts:?}");
        if json_mode {
            let _: Value = serde_json::from_slice(&out).unwrap();
        }
    }

    let mut muted_out = Vec::new();
    let mut muted_err = Vec::new();
    let code = run_muted_with_writers(
        &cli_args(sock_path.clone(), true, CliCommand::Muted),
        &mut muted_out,
        &mut muted_err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    assert_eq!(
        serde_json::from_slice::<Value>(&muted_out).unwrap(),
        json!(["thr-1"])
    );

    let recorded = server.await.unwrap();
    assert_eq!(
        recorded,
        vec![
            (
                "storage.space_hogs".to_owned(),
                json!({ "account_id": "work", "limit": 5 })
            ),
            (
                "storage.evict_message_cache".to_owned(),
                json!({ "message_ids": ["m1", "m2"] })
            ),
            (
                "storage.scan_duplicates".to_owned(),
                json!({ "account_id": "gmail", "limit": 25 })
            ),
            (
                "storage.cleanup_duplicates".to_owned(),
                json!({ "message_ids": ["dup-1"] })
            ),
            (
                "storage.prune_cache".to_owned(),
                json!({
                    "older_than_days": null,
                    "include_ai_cache": null,
                    "ai_cache_only": true
                })
            ),
            ("storage.vacuum".to_owned(), json!({})),
            ("outbox.list".to_owned(), json!({ "pending_only": true })),
            (
                "outbox.get_request".to_owned(),
                json!({ "outbox_id": "obx-1" })
            ),
            ("outbox.retry".to_owned(), json!({ "outbox_id": "obx-1" })),
            ("outbox.discard".to_owned(), json!({ "outbox_id": "obx-2" })),
            ("threads.list_muted".to_owned(), json!({})),
        ]
    );

    let _ = std::fs::remove_dir_all(&sock_dir);
}
