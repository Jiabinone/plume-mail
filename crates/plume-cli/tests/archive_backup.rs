#![forbid(unsafe_code)]

mod common;

use common::sample_message;
use plume_cli::{
    ArchiveAction, CliArgs, CliCommand, ExportFormat,
    archive::{inspect_archive, write_mbox},
    backup::{BACKUP_SCHEMA_VERSION, PlumeBackupBundle},
    run_cli,
};
use plume_core::{
    DomainTrustLevel, DomainTrustPolicy, MailCategory, MailLabel, MailRule, ReplyTemplate,
    RuleAction, RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp, RuleMatchMode,
    SavedSearch, SenderPreference,
};

#[test]
fn backup_bundle_verifies_sha256_rejects_tamper_and_excludes_credentials() {
    let bundle = PlumeBackupBundle::new(
        1767100000,
        vec![MailRule {
            id: "r1".to_owned(),
            name: "Star VIP".to_owned(),
            enabled: true,
            account_id: None,
            match_mode: RuleMatchMode::All,
            conditions: vec![RuleCondition {
                field: RuleConditionField::FromDomain,
                op: RuleConditionOp::Equals,
                value: "example.com".to_owned(),
            }],
            actions: vec![RuleAction {
                kind: RuleActionKind::Star,
                value: None,
            }],
            stop_processing: false,
            priority: 1,
            hit_count: 0,
            last_hit_ts: None,
            created_at_ts: 1767000000,
            updated_at_ts: 1767000000,
        }],
        vec![SavedSearch {
            id: "s1".to_owned(),
            name: "Unread VIP".to_owned(),
            query: "is:vip is:unread".to_owned(),
            icon: "crown.fill".to_owned(),
            color: "amber".to_owned(),
            position: 0,
            created_at_ts: 1767000000,
            updated_at_ts: 1767000000,
        }],
        vec![MailLabel {
            id: "l1".to_owned(),
            name: "Finance".to_owned(),
            color: "teal".to_owned(),
            position: 0,
            message_count: 2,
            created_at_ts: 1767000000,
            updated_at_ts: 1767000000,
        }],
        vec![ReplyTemplate {
            id: "t1".to_owned(),
            title: "Ack".to_owned(),
            shortcut: "ack".to_owned(),
            body: "Got it, thanks!".to_owned(),
            usage_count: 1,
            created_at_ts: 1767000000,
            updated_at_ts: 1767000000,
        }],
        vec![SenderPreference {
            sender_addr: "vip@example.com".to_owned(),
            auto_translate: Some(false),
            display_mode: None,
            engine: None,
            force_light_paper: Some(true),
            default_category: Some(MailCategory::Primary),
            is_vip: Some(true),
            unsubscribed_at_ts: None,
            updated_at_ts: 1767000000,
        }],
        vec!["trusted@example.com".to_owned()],
        vec![DomainTrustPolicy {
            domain: "stripe.com".to_owned(),
            level: DomainTrustLevel::Trusted,
            note: "Verified billing partner".to_owned(),
            created_at_ts: 1767000000,
            updated_at_ts: 1767000000,
        }],
    )
    .unwrap();

    assert_eq!(bundle.schema_version, BACKUP_SCHEMA_VERSION);
    assert_eq!(bundle.sha256.len(), 64);
    assert!(bundle.verify().is_ok());

    let serialized = serde_json::to_string_pretty(&bundle).unwrap();
    for forbidden in [
        "password",
        "secret_plaintext",
        "api_key",
        "oauth",
        "refresh_token",
        "access_token",
        "master.key",
        "vault",
    ] {
        assert!(
            !serialized.contains(forbidden),
            "backup bundle must never contain credential field '{forbidden}'"
        );
    }

    let round_trip: PlumeBackupBundle = serde_json::from_str(&serialized).unwrap();
    assert!(round_trip.verify().is_ok());

    let mut tampered = round_trip.clone();
    tampered
        .trusted_senders
        .push("evil@attacker.com".to_owned());
    assert!(
        tampered.verify().is_err(),
        "tampered payload must fail verify"
    );

    let mut bad_version = round_trip;
    bad_version.schema_version = 99;
    let err = bad_version.verify().unwrap_err();
    assert!(err.contains("schema_version"), "unexpected err: {err}");
}

#[tokio::test]
async fn mock_rpc_backup_and_restore_dry_run_and_idempotent_apply() {
    use plume_protocol::{RpcRequest, RpcResponse};
    use std::sync::Arc;
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
    use tokio::net::UnixListener;
    use tokio::sync::Mutex;

    let short_id = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::path::PathBuf::from(format!("/tmp/pm-rpc-{short_id}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock_path = dir.join("mock.sock");
    let backup_path = dir.join("plume-config.json");

    let recorded_methods: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(Vec::new()));
    let recorded_clone = Arc::clone(&recorded_methods);

    let listener = UnixListener::bind(&sock_path).unwrap();
    let server = tokio::spawn(async move {
        loop {
            let Ok((stream, _)) = listener.accept().await else {
                break;
            };
            let recorded = Arc::clone(&recorded_clone);
            tokio::spawn(async move {
                let (r, mut w) = stream.into_split();
                let mut reader = BufReader::new(r);
                let mut line = String::new();
                if reader.read_line(&mut line).await.unwrap_or(0) == 0 {
                    return;
                }
                let req: RpcRequest = serde_json::from_str(&line).unwrap();
                recorded.lock().await.push(req.method.clone());

                let resp = match req.method.as_str() {
                    "rules.list" => RpcResponse::ok(
                        req.id,
                        serde_json::json!([{
                            "id": "rule-1",
                            "name": "Demo Rule",
                            "enabled": true,
                            "account_id": null,
                            "match_mode": "all",
                            "conditions": [{ "field": "subject", "op": "contains", "value": "invoice" }],
                            "actions": [{ "kind": "star", "value": null }],
                            "stop_processing": false,
                            "priority": 0,
                            "hit_count": 0,
                            "last_hit_ts": null,
                            "created_at_ts": 1767000000,
                            "updated_at_ts": 1767000000
                        }]),
                    ),
                    "saved_searches.list" => RpcResponse::ok(
                        req.id,
                        serde_json::json!([{
                            "id": "ss-1",
                            "name": "Invoices",
                            "query": "has:attachment",
                            "icon": "doc.text.fill",
                            "color": "teal",
                            "position": 0,
                            "created_at_ts": 1767000000,
                            "updated_at_ts": 1767000000
                        }]),
                    ),
                    "labels.list" => RpcResponse::ok(
                        req.id,
                        serde_json::json!([{
                            "id": "lbl-1",
                            "name": "Finance",
                            "color": "teal",
                            "position": 0,
                            "message_count": 0,
                            "created_at_ts": 1767000000,
                            "updated_at_ts": 1767000000
                        }]),
                    ),
                    "templates.list" => RpcResponse::ok(
                        req.id,
                        serde_json::json!([{
                            "id": "tpl-1",
                            "title": "Ack",
                            "shortcut": "ack",
                            "body": "Received!",
                            "usage_count": 0,
                            "created_at_ts": 1767000000,
                            "updated_at_ts": 1767000000
                        }]),
                    ),
                    "sender_prefs.list" => RpcResponse::ok(
                        req.id,
                        serde_json::json!([{
                            "sender_addr": "boss@example.com",
                            "auto_translate": null,
                            "display_mode": null,
                            "engine": null,
                            "force_light_paper": null,
                            "default_category": "primary",
                            "is_vip": true,
                            "unsubscribed_at_ts": null,
                            "updated_at_ts": 1767000000
                        }]),
                    ),
                    "privacy.list_trusted" => {
                        RpcResponse::ok(req.id, serde_json::json!(["trusted@example.com"]))
                    }
                    "security.list_policies" => RpcResponse::ok(
                        req.id,
                        serde_json::json!([{
                            "domain": "stripe.com",
                            "level": "trusted",
                            "note": "Verified billing",
                            "created_at_ts": 1767000000,
                            "updated_at_ts": 1767000000
                        }]),
                    ),
                    "rules.upsert" => RpcResponse::ok(req.id, req.params["rule"].clone()),
                    "saved_searches.upsert" => {
                        RpcResponse::ok(req.id, req.params["saved_search"].clone())
                    }
                    "labels.upsert" => RpcResponse::ok(req.id, req.params["label"].clone()),
                    "templates.upsert" => RpcResponse::ok(req.id, req.params["template"].clone()),
                    "sender_prefs.upsert" => RpcResponse::ok(
                        req.id,
                        serde_json::json!({ "preference": req.params["preference"].clone() }),
                    ),
                    "privacy.trust_sender" => {
                        RpcResponse::ok(req.id, serde_json::json!({ "trusted": true }))
                    }
                    "security.upsert_policy" => RpcResponse::ok(
                        req.id,
                        serde_json::json!({
                            "domain": req.params["domain"].clone(),
                            "level": req.params["level"].clone(),
                            "note": req.params["note"].clone(),
                            "created_at_ts": 1767000000,
                            "updated_at_ts": 1767000000
                        }),
                    ),
                    other => RpcResponse::err(req.id, -32601, format!("unexpected rpc {other}")),
                };
                let mut out = serde_json::to_string(&resp).unwrap();
                out.push('\n');
                let _ = w.write_all(out.as_bytes()).await;
            });
        }
    });

    let base_args = |command: CliCommand| CliArgs {
        json: true,
        socket: Some(sock_path.clone()),
        url: None,
        token_file: None,
        command,
    };

    // 1. Run `backup`
    let code = run_cli(base_args(CliCommand::Backup {
        output: backup_path.clone(),
    }))
    .await;
    assert_eq!(code, 0);
    assert!(backup_path.is_file());

    let bundle: PlumeBackupBundle =
        serde_json::from_slice(&std::fs::read(&backup_path).unwrap()).unwrap();
    assert!(bundle.verify().is_ok());
    assert_eq!(bundle.counts().domain_policies, 1);
    assert_eq!(bundle.counts().total, 7);

    // 2. Run `restore --dry-run` -> must not emit any write RPCs
    recorded_methods.lock().await.clear();
    let code = run_cli(base_args(CliCommand::Restore {
        input: backup_path.clone(),
        dry_run: true,
    }))
    .await;
    assert_eq!(code, 0);
    assert!(
        recorded_methods.lock().await.is_empty(),
        "dry-run restore must make zero mutating RPC calls"
    );

    // 3. Run `restore` twice (idempotency check)
    for _ in 0..2 {
        recorded_methods.lock().await.clear();
        let code = run_cli(base_args(CliCommand::Restore {
            input: backup_path.clone(),
            dry_run: false,
        }))
        .await;
        assert_eq!(code, 0);
        let calls = recorded_methods.lock().await.clone();
        for expected in [
            "rules.upsert",
            "saved_searches.upsert",
            "labels.upsert",
            "templates.upsert",
            "sender_prefs.upsert",
            "privacy.trust_sender",
            "security.upsert_policy",
        ] {
            assert!(
                calls.iter().any(|m| m == expected),
                "expected RPC {expected} in {calls:?}"
            );
        }
    }

    // 4. Tamper backup file and confirm restore rejects BEFORE any RPC calls
    let mut tampered = bundle.clone();
    tampered
        .trusted_senders
        .push("intruder@evil.com".to_owned());
    std::fs::write(&backup_path, serde_json::to_vec(&tampered).unwrap()).unwrap();
    recorded_methods.lock().await.clear();
    let code = run_cli(base_args(CliCommand::Restore {
        input: backup_path.clone(),
        dry_run: false,
    }))
    .await;
    assert_ne!(code, 0);
    assert!(recorded_methods.lock().await.is_empty());

    // 5. Offline `archive inspect` CLI test (using ExportFormat reference too)
    let _ = ExportFormat::Mbox;
    let mbox_path = dir.join("sample.mbox");
    let msg = sample_message(
        "cli-inspect-1",
        Some("Alice"),
        "alice@example.com",
        "Inspect Test",
        1767100000,
        "Hello",
        None,
    );
    let mut buf = Vec::new();
    write_mbox(&[msg], &mut buf).unwrap();
    std::fs::write(&mbox_path, &buf).unwrap();

    let inspect_code = run_cli(CliArgs {
        json: true,
        socket: None,
        url: None,
        token_file: None,
        command: CliCommand::Archive {
            action: ArchiveAction::Inspect { path: mbox_path },
        },
    })
    .await;
    assert_eq!(inspect_code, 0);

    server.abort();
    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn live_demo_daemon_smoke_test_export_inspect_backup_restore() {
    use plume_daemon::{DaemonConfig, ServeMode, run_daemon};

    let short_id = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::path::PathBuf::from(format!("/tmp/pm-demo-{short_id}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock_path = dir.join("plume.sock");

    let cfg = DaemonConfig {
        home_dir: dir.clone(),
        mode: ServeMode::Socket,
        socket_path: Some(sock_path.clone()),
        http_listen: None,
        api_token: None,
        webhook_secret: None,
        demo_mode: true,
    };

    let daemon_handle = tokio::spawn(async move {
        let _ = run_daemon(cfg).await;
    });

    let make_args = |command: CliCommand| CliArgs {
        json: true,
        socket: Some(sock_path.clone()),
        url: None,
        token_file: None,
        command,
    };

    // Wait for daemon socket to become ready
    let mut ready = false;
    for _ in 0..50 {
        if sock_path.exists() && run_cli(make_args(CliCommand::Ping)).await == 0 {
            ready = true;
            break;
        }
        tokio::time::sleep(std::time::Duration::from_millis(50)).await;
    }
    assert!(ready, "demo daemon did not become ready in time");

    // 1. Export MBOX from demo unified inbox
    let mbox_path = dir.join("demo-inbox.mbox");
    let code = run_cli(make_args(CliCommand::Export {
        format: ExportFormat::Mbox,
        output: Some(mbox_path.clone()),
        output_dir: None,
        account: None,
        folder: None,
        smart: Some("unified_inbox".to_owned()),
        query: None,
        unread: false,
        limit: Some(10),
        group_threads: false,
        strip_quotes: false,
    }))
    .await;
    assert_eq!(code, 0);
    let mbox_report = inspect_archive(&mbox_path).unwrap();
    assert!(mbox_report.valid, "warnings: {:?}", mbox_report.warnings);
    assert!(mbox_report.message_count > 0);
    assert!(mbox_report.message_count <= 10);

    // 2. Export EML directory filtered by query
    let eml_dir = dir.join("demo-attachments-eml");
    let code = run_cli(make_args(CliCommand::Export {
        format: ExportFormat::Eml,
        output: None,
        output_dir: Some(eml_dir.clone()),
        account: None,
        folder: None,
        smart: None,
        query: Some("has:attachment".to_owned()),
        unread: false,
        limit: Some(10),
        group_threads: false,
        strip_quotes: false,
    }))
    .await;
    assert_eq!(code, 0);
    assert!(eml_dir.join("manifest.json").is_file());
    let eml_report = inspect_archive(&eml_dir).unwrap();
    assert!(eml_report.valid, "warnings: {:?}", eml_report.warnings);
    assert!(eml_report.message_count > 0);

    // 3. Vault-safe backup against live demo daemon
    let backup_path = dir.join("demo-backup.json");
    let code = run_cli(make_args(CliCommand::Backup {
        output: backup_path.clone(),
    }))
    .await;
    assert_eq!(code, 0);
    let bundle_bytes = std::fs::read(&backup_path).unwrap();
    let bundle_str = String::from_utf8(bundle_bytes).unwrap();
    for forbidden in [
        "password",
        "secret",
        "oauth",
        "token",
        "vault",
        "master.key",
    ] {
        assert!(
            !bundle_str.contains(forbidden),
            "demo backup must not expose '{forbidden}'"
        );
    }
    let bundle: PlumeBackupBundle = serde_json::from_str(&bundle_str).unwrap();
    assert!(bundle.verify().is_ok());
    assert!(bundle.rules.len() >= 2);
    assert!(bundle.saved_searches.len() >= 2);
    assert!(bundle.labels.len() >= 4);
    assert!(bundle.templates.len() >= 3);
    assert!(bundle.sender_preferences.len() >= 2);

    // 4. Dry-run restore + live idempotent restore
    let code = run_cli(make_args(CliCommand::Restore {
        input: backup_path.clone(),
        dry_run: true,
    }))
    .await;
    assert_eq!(code, 0);

    let code = run_cli(make_args(CliCommand::Restore {
        input: backup_path,
        dry_run: false,
    }))
    .await;
    assert_eq!(code, 0);

    // Shutdown cleanly
    let _ = run_cli(make_args(CliCommand::Shutdown)).await;
    let _ = tokio::time::timeout(std::time::Duration::from_secs(2), daemon_handle).await;
    let _ = std::fs::remove_dir_all(&dir);
}
