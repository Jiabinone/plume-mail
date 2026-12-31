use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use clap::Parser;
use plume_core::{
    AccountId, EmailAddress, FolderPath, MailCategory, MessageId, MessageSummary, MessageUid,
    SenderPreference, SenderProfile,
};
use plume_protocol::{RpcRequest, RpcResponse, SenderPrefResult};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixListener;

use crate::commands::{CliArgs, CliCommand, ExitCode};
use crate::contacts_cmd::{
    ContactCategoryArg, ContactDisplayModeArg, ContactEngineArg, ContactsAction,
    ContactsCommandArgs, DEFAULT_DOSSIER_LIMIT, DEFAULT_LIST_LIMIT, filter_and_sort_contacts,
    format_contacts_list_human, format_prefs_cleared_human, format_sender_dossier_human,
    format_sender_prefs_human, format_vip_update_human, run_contacts_with_io,
    validate_and_normalize_email,
};

#[cfg(unix)]
async fn spawn_mock_daemon<F>(handler: F) -> (PathBuf, tokio::task::JoinHandle<()>)
where
    F: Fn(RpcRequest) -> RpcResponse + Send + Sync + 'static,
{
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let sock_path = std::env::temp_dir().join(format!("pc-{short}.sock"));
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

fn cli_args(sock: PathBuf, json_mode: bool, action: ContactsAction) -> CliArgs {
    CliArgs {
        json: json_mode,
        socket: Some(sock),
        url: None,
        token_file: None,
        command: CliCommand::Contacts(ContactsCommandArgs { action }),
    }
}

fn sample_pref(addr: &str, vip: Option<bool>, cat: Option<MailCategory>) -> SenderPreference {
    SenderPreference {
        sender_addr: addr.to_owned(),
        auto_translate: None,
        display_mode: None,
        engine: None,
        force_light_paper: None,
        default_category: cat,
        is_vip: vip,
        unsubscribed_at_ts: None,
        updated_at_ts: 1_700_000_000,
    }
}

fn sample_msg(id: &str, subject: &str, unread: bool, att: bool, date_ts: i64) -> MessageSummary {
    MessageSummary {
        id: MessageId::new(id),
        account_id: AccountId::new("work"),
        folder_path: FolderPath::new("INBOX"),
        uid: MessageUid(10),
        message_id_header: None,
        thread_id: "t-1".to_owned(),
        subject: subject.to_owned(),
        from: EmailAddress::new(Some("Alice".to_owned()), "alice@acme.com"),
        to: vec![EmailAddress::new(None, "me@acme.com")],
        date_ts,
        snippet: "Hello there".to_owned(),
        is_read: !unread,
        is_starred: false,
        is_draft: false,
        has_attachments: att,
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
        is_vip: true,
        is_pinned: false,
        is_muted: false,
        labels: Vec::new(),
    }
}

#[test]
fn clap_parses_contacts_subcommands_and_flags() {
    let list_bare = CliArgs::try_parse_from(["plume", "contacts", "list"]).unwrap();
    match list_bare.command {
        CliCommand::Contacts(ContactsCommandArgs {
            action: ContactsAction::List { vip, query, limit },
        }) => {
            assert!(!vip);
            assert_eq!(query, None);
            assert_eq!(limit, DEFAULT_LIST_LIMIT);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let list_filtered = CliArgs::try_parse_from([
        "plume", "contacts", "list", "--vip", "--query", "acme", "--limit", "25",
    ])
    .unwrap();
    match list_filtered.command {
        CliCommand::Contacts(ContactsCommandArgs {
            action: ContactsAction::List { vip, query, limit },
        }) => {
            assert!(vip);
            assert_eq!(query.as_deref(), Some("acme"));
            assert_eq!(limit, 25);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let dossier =
        CliArgs::try_parse_from(["plume", "contacts", "dossier", "alice@acme.com"]).unwrap();
    match dossier.command {
        CliCommand::Contacts(ContactsCommandArgs {
            action: ContactsAction::Dossier { email, limit },
        }) => {
            assert_eq!(email, "alice@acme.com");
            assert_eq!(limit, DEFAULT_DOSSIER_LIMIT);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let vip_on =
        CliArgs::try_parse_from(["plume", "contacts", "vip", "ceo@acme.com", "--on"]).unwrap();
    match vip_on.command {
        CliCommand::Contacts(ContactsCommandArgs {
            action: ContactsAction::Vip { email, on, off },
        }) => {
            assert_eq!(email, "ceo@acme.com");
            assert!(on && !off);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let prefs = CliArgs::try_parse_from([
        "plume",
        "contacts",
        "prefs",
        "alice@acme.com",
        "--vip",
        "true",
        "--category",
        "updates",
        "--auto-translate",
        "false",
        "--display-mode",
        "bilingual",
        "--engine",
        "ai",
        "--light-paper",
        "true",
    ])
    .unwrap();
    match prefs.command {
        CliCommand::Contacts(ContactsCommandArgs {
            action:
                ContactsAction::Prefs {
                    email,
                    vip,
                    category,
                    auto_translate,
                    display_mode,
                    engine,
                    light_paper,
                    clear,
                },
        }) => {
            assert_eq!(email, "alice@acme.com");
            assert_eq!(vip, Some(true));
            assert_eq!(category, Some(ContactCategoryArg::Updates));
            assert_eq!(auto_translate, Some(false));
            assert_eq!(display_mode, Some(ContactDisplayModeArg::Bilingual));
            assert_eq!(engine, Some(ContactEngineArg::Ai));
            assert_eq!(light_paper, Some(true));
            assert!(!clear);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    assert!(
        CliArgs::try_parse_from([
            "plume",
            "contacts",
            "prefs",
            "a@b.com",
            "--category",
            "bogus"
        ])
        .is_err()
    );
}

#[test]
fn validate_and_normalize_email_handles_valid_and_invalid_inputs() {
    assert_eq!(
        validate_and_normalize_email("  Alice@Acme.COM \n").unwrap(),
        "alice@acme.com"
    );
    assert!(validate_and_normalize_email("").is_err());
    assert!(validate_and_normalize_email("   ").is_err());
    assert!(validate_and_normalize_email("alice").is_err());
    assert!(validate_and_normalize_email("@acme.com").is_err());
    assert!(validate_and_normalize_email("alice@").is_err());
    assert!(validate_and_normalize_email("a@b@c.com").is_err());
    assert!(validate_and_normalize_email("alice smith@acme.com").is_err());
    assert!(validate_and_normalize_email("Alice <alice@acme.com>").is_err());
}

#[test]
fn filter_and_sort_contacts_sorts_vips_first_and_clamps_limit() {
    let mut b_vip = sample_pref("zeta@acme.com", Some(true), Some(MailCategory::Primary));
    b_vip.display_mode = Some("bilingual".to_owned());
    let mut a_non_vip = sample_pref("alpha@other.com", None, Some(MailCategory::Updates));
    a_non_vip.engine = Some("ai".to_owned());
    let c_vip = sample_pref("Bob@Acme.COM", Some(true), None);
    let d_promo = sample_pref(
        "deals@shop.com",
        Some(false),
        Some(MailCategory::Promotions),
    );

    let sorted = filter_and_sort_contacts(
        vec![
            d_promo.clone(),
            a_non_vip.clone(),
            b_vip.clone(),
            c_vip.clone(),
        ],
        false,
        None,
        50,
    );
    let addrs: Vec<&str> = sorted.iter().map(|p| p.sender_addr.as_str()).collect();
    assert_eq!(
        addrs,
        vec![
            "Bob@Acme.COM",
            "zeta@acme.com",
            "alpha@other.com",
            "deals@shop.com"
        ]
    );

    let vip_only = filter_and_sort_contacts(
        vec![
            d_promo.clone(),
            a_non_vip.clone(),
            b_vip.clone(),
            c_vip.clone(),
        ],
        true,
        None,
        50,
    );
    assert_eq!(vip_only.len(), 2);

    let by_mode = filter_and_sort_contacts(
        vec![d_promo.clone(), a_non_vip.clone(), b_vip.clone(), c_vip],
        false,
        Some("BILINGUAL"),
        50,
    );
    assert_eq!(by_mode.len(), 1);
    assert_eq!(by_mode[0].sender_addr, "zeta@acme.com");

    let by_cat = filter_and_sort_contacts(
        vec![d_promo.clone(), a_non_vip.clone(), b_vip.clone()],
        false,
        Some("updates"),
        50,
    );
    assert_eq!(by_cat.len(), 1);
    assert_eq!(by_cat[0].sender_addr, "alpha@other.com");

    let clamped_min = filter_and_sort_contacts(vec![d_promo, a_non_vip, b_vip], false, None, 0);
    assert_eq!(clamped_min.len(), 1);
}

#[test]
fn human_formatters_render_empty_and_populated_states() {
    assert_eq!(
        format_contacts_list_human(&[]),
        "No matching contacts found."
    );
    let mut pref = sample_pref("alice@acme.com", Some(true), Some(MailCategory::Primary));
    pref.auto_translate = Some(true);
    pref.display_mode = Some("bilingual".to_owned());
    pref.engine = Some("ai".to_owned());
    pref.force_light_paper = Some(true);
    let table = format_contacts_list_human(&[pref.clone()]);
    for needle in [
        "ADDRESS",
        "VIP",
        "alice@acme.com",
        "yes",
        "primary",
        "bilingual",
        "ai",
    ] {
        assert!(table.contains(needle), "missing {needle} in:\n{table}");
    }

    let profile = SenderProfile {
        sender_addr: "alice@acme.com".to_owned(),
        sender_name: Some("Alice Smith".to_owned()),
        total_messages: 12,
        unread_messages: 3,
        attachment_count: 4,
        first_seen_ts: Some(1_700_000_000),
        last_seen_ts: Some(1_700_100_000),
        is_vip: true,
        is_trusted_remote: true,
        preference: Some(pref.clone()),
        recent_messages: vec![sample_msg("msg-1", "Q4 Roadmap", true, true, 1_700_100_000)],
        colleagues: vec![],
    };
    let dossier = format_sender_dossier_human(&profile);
    for needle in [
        "Alice Smith <alice@acme.com>",
        "[VIP]",
        "[TRUSTED_REMOTE]",
        "12 total (3 unread)",
        "Attachments: 4",
        "Q4 Roadmap",
        "msg-1",
    ] {
        assert!(dossier.contains(needle), "missing {needle} in:\n{dossier}");
    }

    assert_eq!(
        format_vip_update_human("alice@acme.com", true),
        "Marked alice@acme.com as VIP."
    );
    assert_eq!(
        format_vip_update_human("alice@acme.com", false),
        "Removed VIP status from alice@acme.com."
    );
    assert_eq!(
        format_sender_prefs_human("alice@acme.com", None),
        "No preferences configured for alice@acme.com."
    );
    assert!(
        format_sender_prefs_human("alice@acme.com", Some(&pref))
            .contains("display_mode: bilingual")
    );
    assert_eq!(
        format_prefs_cleared_human("alice@acme.com", true),
        "Cleared preferences for alice@acme.com."
    );
    assert_eq!(
        format_prefs_cleared_human("alice@acme.com", false),
        "No preferences found for alice@acme.com (nothing cleared)."
    );
}

#[cfg(unix)]
#[tokio::test]
async fn contacts_list_and_dossier_round_trip_human_and_json() {
    let recorded = Arc::new(Mutex::new(Vec::<(String, Value)>::new()));
    let rec_clone = Arc::clone(&recorded);
    let (sock, handle) = spawn_mock_daemon(move |req| {
        rec_clone
            .lock()
            .unwrap()
            .push((req.method.clone(), req.params.clone()));
        match req.method.as_str() {
            "sender_prefs.list" => RpcResponse::ok(
                req.id,
                json!([
                    sample_pref("bob@acme.com", None, Some(MailCategory::Updates)),
                    sample_pref("alice@acme.com", Some(true), Some(MailCategory::Primary)),
                ]),
            ),
            "senders.profile" => {
                let addr = req.params["sender_addr"].as_str().unwrap().to_owned();
                let profile = SenderProfile {
                    sender_addr: addr.clone(),
                    sender_name: Some("Alice".to_owned()),
                    total_messages: 5,
                    unread_messages: 1,
                    attachment_count: 2,
                    first_seen_ts: Some(1_700_000_000),
                    last_seen_ts: Some(1_700_050_000),
                    is_vip: true,
                    is_trusted_remote: false,
                    preference: Some(sample_pref(&addr, Some(true), Some(MailCategory::Primary))),
                    recent_messages: vec![
                        sample_msg("m1", "First", true, false, 1_700_050_000),
                        sample_msg("m2", "Second", false, true, 1_700_040_000),
                    ],
                    colleagues: vec![],
                };
                RpcResponse::ok(req.id, serde_json::to_value(profile).unwrap())
            }
            other => RpcResponse::err(req.id, -32601, format!("unexpected {other}")),
        }
    })
    .await;

    // 1. list --vip --json
    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_contacts_with_io(
        &cli_args(
            sock.clone(),
            true,
            ContactsAction::List {
                vip: true,
                query: None,
                limit: 50,
            },
        ),
        &ContactsCommandArgs {
            action: ContactsAction::List {
                vip: true,
                query: None,
                limit: 50,
            },
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let parsed: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(parsed["count"], 1);
    assert_eq!(parsed["contacts"][0]["sender_addr"], "alice@acme.com");

    // 2. dossier with normalization and --limit 1 truncation
    let mut out2 = Vec::new();
    let mut err2 = Vec::new();
    let dossier_action = ContactsAction::Dossier {
        email: "  Alice@Acme.COM ".to_owned(),
        limit: 1,
    };
    let code2 = run_contacts_with_io(
        &cli_args(sock.clone(), true, dossier_action.clone()),
        &ContactsCommandArgs {
            action: dossier_action,
        },
        &mut out2,
        &mut err2,
    )
    .await;
    assert_eq!(code2, ExitCode::Ok as i32);
    let parsed2: SenderProfile = serde_json::from_slice(&out2).unwrap();
    assert_eq!(parsed2.sender_addr, "alice@acme.com");
    assert_eq!(parsed2.recent_messages.len(), 1);

    let calls = recorded.lock().unwrap();
    assert_eq!(calls[0].0, "sender_prefs.list");
    assert_eq!(calls[1].0, "senders.profile");
    assert_eq!(calls[1].1["sender_addr"], "alice@acme.com");
    assert_eq!(calls[1].1["recent_limit"], 1);

    handle.abort();
    let _ = std::fs::remove_file(&sock);
}

#[cfg(unix)]
#[tokio::test]
async fn contacts_vip_and_prefs_validation_merge_and_clear_round_trip() {
    let recorded = Arc::new(Mutex::new(Vec::<(String, Value)>::new()));
    let rec_clone = Arc::clone(&recorded);
    let (sock, handle) = spawn_mock_daemon(move |req| {
        rec_clone
            .lock()
            .unwrap()
            .push((req.method.clone(), req.params.clone()));
        match req.method.as_str() {
            "senders.set_vip" => {
                let addr = req.params["sender_addr"].as_str().unwrap().to_owned();
                let is_vip = req.params["is_vip"].as_bool().unwrap();
                let res = SenderPrefResult {
                    preference: is_vip.then(|| sample_pref(&addr, Some(true), None)),
                };
                RpcResponse::ok(req.id, serde_json::to_value(res).unwrap())
            }
            "sender_prefs.get" => {
                let addr = req.params["sender_addr"].as_str().unwrap().to_owned();
                let mut existing = sample_pref(&addr, Some(true), Some(MailCategory::Primary));
                existing.engine = Some("system".to_owned());
                existing.force_light_paper = Some(true);
                RpcResponse::ok(
                    req.id,
                    serde_json::to_value(SenderPrefResult {
                        preference: Some(existing),
                    })
                    .unwrap(),
                )
            }
            "sender_prefs.upsert" => {
                let pref: SenderPreference =
                    serde_json::from_value(req.params["preference"].clone()).unwrap();
                RpcResponse::ok(
                    req.id,
                    serde_json::to_value(SenderPrefResult {
                        preference: Some(pref),
                    })
                    .unwrap(),
                )
            }
            "sender_prefs.delete" => RpcResponse::ok(req.id, json!({ "deleted": true })),
            other => RpcResponse::err(req.id, -32601, format!("unexpected {other}")),
        }
    })
    .await;

    // 1. Conflicting/missing --on/--off returns ExitCode::Usage with JSON error
    for (on, off) in [(false, false), (true, true)] {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Vip {
            email: "alice@acme.com".to_owned(),
            on,
            off,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), true, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Usage as i32);
        let err_json: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(err_json["exit_code"], 2);
    }

    // 2. Invalid email returns ExitCode::Usage with JSON error
    {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Dossier {
            email: "not-an-email".to_owned(),
            limit: 10,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), true, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Usage as i32);
        let err_json: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(err_json["exit_code"], 2);
    }

    // 3. vip --on
    {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Vip {
            email: "CEO@Acme.COM".to_owned(),
            on: true,
            off: false,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), false, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32);
        assert_eq!(
            String::from_utf8(out).unwrap().trim(),
            "Marked ceo@acme.com as VIP."
        );
    }

    // 4. prefs partial update preserves existing engine & light_paper
    {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Prefs {
            email: "Alice@Acme.COM".to_owned(),
            vip: None,
            category: Some(ContactCategoryArg::Updates),
            auto_translate: Some(true),
            display_mode: Some(ContactDisplayModeArg::Bilingual),
            engine: None,
            light_paper: None,
            clear: false,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), true, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32);
        let val: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(val["sender_addr"], "alice@acme.com");
        assert_eq!(val["preference"]["is_vip"], true);
        assert_eq!(val["preference"]["default_category"], "updates");
        assert_eq!(val["preference"]["auto_translate"], true);
        assert_eq!(val["preference"]["display_mode"], "bilingual");
        assert_eq!(val["preference"]["engine"], "system");
        assert_eq!(val["preference"]["force_light_paper"], true);
    }

    // 5. prefs --clear with mutation flag returns ExitCode::Usage
    {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Prefs {
            email: "alice@acme.com".to_owned(),
            vip: Some(true),
            category: None,
            auto_translate: None,
            display_mode: None,
            engine: None,
            light_paper: None,
            clear: true,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), true, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Usage as i32);
    }

    // 6. prefs --clear calls sender_prefs.delete
    {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Prefs {
            email: "alice@acme.com".to_owned(),
            vip: None,
            category: None,
            auto_translate: None,
            display_mode: None,
            engine: None,
            light_paper: None,
            clear: true,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), true, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32);
        let val: Value = serde_json::from_slice(&out).unwrap();
        assert_eq!(val["deleted"], true);
    }

    // 7. prefs read-only calls sender_prefs.get only
    {
        let mut out = Vec::new();
        let mut err = Vec::new();
        let action = ContactsAction::Prefs {
            email: "alice@acme.com".to_owned(),
            vip: None,
            category: None,
            auto_translate: None,
            display_mode: None,
            engine: None,
            light_paper: None,
            clear: false,
        };
        let code = run_contacts_with_io(
            &cli_args(sock.clone(), false, action.clone()),
            &ContactsCommandArgs { action },
            &mut out,
            &mut err,
        )
        .await;
        assert_eq!(code, ExitCode::Ok as i32);
        let txt = String::from_utf8(out).unwrap();
        assert!(txt.contains("Preferences for alice@acme.com:"));
        assert!(txt.contains("vip: yes"));
    }

    let calls = recorded.lock().unwrap();
    let methods: Vec<&str> = calls.iter().map(|(m, _)| m.as_str()).collect();
    assert_eq!(
        methods,
        vec![
            "senders.set_vip",
            "sender_prefs.get",
            "sender_prefs.upsert",
            "sender_prefs.delete",
            "sender_prefs.get",
        ]
    );

    handle.abort();
    let _ = std::fs::remove_file(&sock);
}
