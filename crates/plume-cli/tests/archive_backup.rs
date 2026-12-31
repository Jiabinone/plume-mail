#![forbid(unsafe_code)]

use plume_cli::{
    ArchiveAction, CliArgs, CliCommand, ExportFormat,
    archive::{
        ExportManifest, export_eml_dir, inspect_archive, sanitize_filename_component,
        synthesize_eml, write_mbox,
    },
    backup::{BACKUP_SCHEMA_VERSION, PlumeBackupBundle},
    run_cli,
};
use plume_core::{
    AccountId, DomainTrustLevel, DomainTrustPolicy, EmailAddress, FolderPath, MailCategory,
    MailLabel, MailRule, MessageDetail, MessageId, MessageSummary, MessageUid, ReplyTemplate,
    RuleAction, RuleActionKind, RuleCondition, RuleConditionField, RuleConditionOp, RuleMatchMode,
    SavedSearch, SenderPreference, security::MessageSecurityReport,
};

fn sample_message(
    id: &str,
    from_name: Option<&str>,
    from_addr: &str,
    subject: &str,
    date_ts: i64,
    text_body: &str,
    html_body: Option<&str>,
) -> MessageDetail {
    MessageDetail {
        summary: MessageSummary {
            id: MessageId::new(id),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(101),
            message_id_header: Some(format!("<{id}@example.com>")),
            thread_id: format!("thread-{id}"),
            subject: subject.to_owned(),
            from: EmailAddress::new(from_name.map(ToOwned::to_owned), from_addr),
            to: vec![EmailAddress::new(
                Some("Bob Receiver".to_owned()),
                "bob@example.com",
            )],
            date_ts,
            snippet: text_body.chars().take(60).collect(),
            is_read: true,
            is_starred: false,
            is_draft: false,
            has_attachments: false,
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            category: MailCategory::Primary,
            category_source: "default".to_owned(),
            unsubscribe_url: None,
            unsubscribe_mailto: None,
            unsubscribe_one_click: false,
            is_vip: false,
            is_pinned: false,
            is_muted: false,
            labels: Vec::new(),
        },
        cc: vec![EmailAddress::new(None, "cc@example.com")],
        in_reply_to: Some("<parent@example.com>".to_owned()),
        references: vec![
            "<root@example.com>".to_owned(),
            "<parent@example.com>".to_owned(),
        ],
        text_body: text_body.to_owned(),
        html_body: html_body.map(ToOwned::to_owned),
        sanitized_html: None,
        blocked_remote_count: 0,
        remote_allowed: false,
        sender_trusted: false,
        attachments: Vec::new(),
        security: MessageSecurityReport::default(),
        calendar_invites: Vec::new(),
    }
}

#[test]
fn synthesize_eml_sanitizes_crlf_and_formats_multipart_alternative() {
    let msg = sample_message(
        "msg-1",
        Some("Alice\r\nBcc: evil@attacker.com"),
        "alice@example.com",
        "Quarterly Report\r\nX-Injected: bad",
        1767100000,
        "Hello Bob,\nFrom the team: please review.\n>From yesterday.",
        Some("<p>Hello <b>Bob</b></p>"),
    );

    let eml = synthesize_eml(&msg);

    assert!(
        !eml.contains("\r\nBcc: evil@attacker.com"),
        "CRLF injection in From display name must be stripped"
    );
    assert!(
        !eml.contains("\r\nX-Injected: bad"),
        "CRLF injection in Subject must be stripped"
    );
    assert!(eml.contains("Message-ID: <msg-1@example.com>\r\n"));
    assert!(eml.contains("In-Reply-To: <parent@example.com>\r\n"));
    assert!(eml.contains("References: <root@example.com> <parent@example.com>\r\n"));
    assert!(eml.contains("Content-Type: multipart/alternative; boundary=\""));
    assert!(eml.contains("Content-Type: text/plain; charset=\"utf-8\""));
    assert!(eml.contains("Content-Type: text/html; charset=\"utf-8\""));
    assert!(eml.contains("<p>Hello <b>Bob</b></p>"));
}

#[test]
fn mbox_round_trip_escapes_from_lines_and_inspect_reports_metadata() {
    let dir = std::env::temp_dir().join(format!("plume-mbox-test-{}", uuid::Uuid::new_v4()));
    std::fs::create_dir_all(&dir).unwrap();
    let mbox_path = dir.join("inbox.mbox");

    let msg1 = sample_message(
        "m1",
        Some("Alice"),
        "alice@example.com",
        "First message",
        1767000000,
        "Line 1\nFrom Alice: this line starts with From space\n>From earlier\nEnd.",
        None,
    );
    let msg2 = sample_message(
        "m2",
        Some("林知遥"),
        "zhiyao@studio.example.com",
        "关于下周发布计划",
        1767100000,
        "确认方案。",
        Some("<p>确认方案。</p>"),
    );

    let mut buf = Vec::new();
    let count = write_mbox(&[msg1, msg2], &mut buf).unwrap();
    assert_eq!(count, 2);
    std::fs::write(&mbox_path, &buf).unwrap();

    let raw = String::from_utf8(buf).unwrap();
    assert!(
        raw.starts_with("From alice@example.com "),
        "MBOX must start with RFC 4155 From_ separator"
    );
    assert!(
        raw.contains("\n>From Alice: this line starts with From space\n"),
        "Body lines starting with 'From ' must be escaped as '>From '"
    );

    let report = inspect_archive(&mbox_path).unwrap();
    assert_eq!(report.kind, "mbox");
    assert_eq!(report.message_count, 2);
    assert_eq!(report.unique_senders, 2);
    assert!(report.valid, "warnings: {:?}", report.warnings);
    assert!(report.warnings.is_empty());
    let range = report.date_range.expect("date range must be populated");
    assert_eq!(range.earliest_ts, 1767000000);
    assert_eq!(range.latest_ts, 1767100000);
    assert_eq!(report.sha256.len(), 64);

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn eml_dir_export_prevents_path_traversal_and_inspect_verifies_manifest() {
    let dir = std::env::temp_dir().join(format!("plume-eml-test-{}", uuid::Uuid::new_v4()));
    let out_dir = dir.join("export");

    assert_eq!(
        sanitize_filename_component("../../etc/passwd", 64),
        "etc_passwd"
    );
    assert_eq!(sanitize_filename_component("...", 64), "message");

    let msg1 = sample_message(
        "e1",
        Some("Attacker"),
        "a@example.com",
        "../../etc/passwd\r\n\0",
        1767000100,
        "Body 1",
        None,
    );
    let msg2 = sample_message(
        "e2",
        Some("Finance"),
        "billing@example.com",
        "2026-12 财务报销/发票: #42",
        1767050000,
        "Invoice attached",
        Some("<p>Invoice attached</p>"),
    );

    let report = export_eml_dir(&[msg1, msg2], &out_dir).unwrap();
    assert_eq!(report.format, "eml");
    assert_eq!(report.exported_count, 2);
    assert!(report.total_bytes > 0);
    let manifest_path = std::path::PathBuf::from(report.manifest_path.expect("manifest path"));
    assert!(manifest_path.is_file());

    let manifest: ExportManifest =
        serde_json::from_slice(&std::fs::read(&manifest_path).unwrap()).unwrap();
    assert_eq!(manifest.message_count, 2);
    for entry in &manifest.messages {
        assert!(!entry.filename.contains('/'));
        assert!(!entry.filename.contains('\\'));
        assert!(!entry.filename.contains(".."));
        assert!(out_dir.join(&entry.filename).is_file());
    }

    // Inspect directory
    let dir_inspect = inspect_archive(&out_dir).unwrap();
    assert_eq!(dir_inspect.kind, "eml_dir");
    assert_eq!(dir_inspect.message_count, 2);
    assert_eq!(dir_inspect.unique_senders, 2);
    assert!(dir_inspect.valid, "warnings: {:?}", dir_inspect.warnings);

    // Inspect single EML file
    let single_path = out_dir.join(&manifest.messages[0].filename);
    let single_inspect = inspect_archive(&single_path).unwrap();
    assert_eq!(single_inspect.kind, "eml_file");
    assert_eq!(single_inspect.message_count, 1);
    assert!(
        single_inspect.valid,
        "warnings: {:?}",
        single_inspect.warnings
    );

    // Tamper with one EML file and verify manifest checksum mismatch is flagged
    std::fs::write(&single_path, b"From: a@example.com\r\nSubject: Tampered\r\nDate: Wed, 30 Dec 2026 12:00:00 +0000\r\n\r\nhi").unwrap();
    let tampered_inspect = inspect_archive(&out_dir).unwrap();
    assert!(!tampered_inspect.valid);
    assert!(
        tampered_inspect
            .warnings
            .iter()
            .any(|w| w.contains("checksum mismatch")),
        "expected checksum mismatch warning, got {:?}",
        tampered_inspect.warnings
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn inspect_archive_reports_malformed_mbox_warnings() {
    let dir = std::env::temp_dir().join(format!("plume-bad-mbox-{}", uuid::Uuid::new_v4()));
    std::fs::create_dir_all(&dir).unwrap();
    let mbox_path = dir.join("broken.mbox");

    std::fs::write(
        &mbox_path,
        "orphan line without From separator\nFrom bob@example.com Wed Dec 30 12:00:00 2026\nX-Only: header\n\nBody\n",
    )
    .unwrap();

    let report = inspect_archive(&mbox_path).unwrap();
    assert!(!report.valid);
    assert_eq!(report.message_count, 1);
    assert!(report.warnings.iter().any(|w| w.contains("From ")));
    assert!(
        report
            .warnings
            .iter()
            .any(|w| w.contains("missing From header"))
    );
    assert!(
        report
            .warnings
            .iter()
            .any(|w| w.contains("missing Subject header"))
    );
    assert!(
        report
            .warnings
            .iter()
            .any(|w| w.contains("missing Date header"))
    );

    let _ = std::fs::remove_dir_all(&dir);
}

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

#[test]
fn inspect_eml_dir_flags_tampered_manifest_sha_count_mismatch_and_unindexed_files() {
    let dir = std::env::temp_dir().join(format!("plume-eml-manifest-{}", uuid::Uuid::new_v4()));
    let out_dir = dir.join("export");

    let msg = sample_message(
        "m-manifest",
        Some("Alice"),
        "alice@example.com",
        "Manifest Integrity",
        1767000500,
        "Hello",
        None,
    );
    let report = export_eml_dir(&[msg], &out_dir).unwrap();
    let manifest_path = std::path::PathBuf::from(report.manifest_path.unwrap());

    // 1. Tamper manifest.sha256 and message_count
    let mut manifest: ExportManifest =
        serde_json::from_slice(&std::fs::read(&manifest_path).unwrap()).unwrap();
    manifest.sha256 = "0".repeat(64);
    manifest.message_count = 99;
    std::fs::write(
        &manifest_path,
        serde_json::to_vec_pretty(&manifest).unwrap(),
    )
    .unwrap();

    // 2. Drop an extra unindexed .eml file on disk
    std::fs::write(
        out_dir.join("9999_extra.eml"),
        b"From: rogue@example.com\r\nSubject: Extra\r\nDate: Wed, 30 Dec 2026 12:00:00 +0000\r\n\r\nSneaky",
    )
    .unwrap();

    let inspect = inspect_archive(&out_dir).unwrap();
    assert!(!inspect.valid);
    assert!(
        inspect
            .warnings
            .iter()
            .any(|w| w.contains("manifest sha256 mismatch")),
        "expected manifest sha256 mismatch warning, got {:?}",
        inspect.warnings
    );
    assert!(
        inspect
            .warnings
            .iter()
            .any(|w| w.contains("manifest message_count")),
        "expected manifest message_count mismatch warning, got {:?}",
        inspect.warnings
    );
    assert!(
        inspect
            .warnings
            .iter()
            .any(|w| w.contains("unindexed .eml file '9999_extra.eml'")),
        "expected unindexed .eml warning, got {:?}",
        inspect.warnings
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn empty_subject_header_passes_export_and_inspect_round_trip() {
    let dir = std::env::temp_dir().join(format!("plume-empty-subj-{}", uuid::Uuid::new_v4()));
    let eml_dir = dir.join("eml");
    let mbox_path = dir.join("empty-subject.mbox");

    let msg = sample_message(
        "m-empty-subj",
        Some("Alice"),
        "alice@example.com",
        "",
        1767000600,
        "Body with intentionally empty subject",
        None,
    );

    // EML round-trip
    export_eml_dir(std::slice::from_ref(&msg), &eml_dir).unwrap();
    let eml_report = inspect_archive(&eml_dir).unwrap();
    assert!(
        eml_report.valid,
        "empty Subject: header must pass EML inspect, warnings: {:?}",
        eml_report.warnings
    );

    // MBOX round-trip
    let mut buf = Vec::new();
    write_mbox(&[msg], &mut buf).unwrap();
    std::fs::write(&mbox_path, &buf).unwrap();
    let mbox_report = inspect_archive(&mbox_path).unwrap();
    assert!(
        mbox_report.valid,
        "empty Subject: header must pass MBOX inspect, warnings: {:?}",
        mbox_report.warnings
    );

    let _ = std::fs::remove_dir_all(&dir);
}

#[tokio::test]
async fn cli_export_rejects_conflicting_flags_and_expands_query_window_for_post_filters() {
    use plume_cli::ExitCode;
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
    use tokio::net::UnixListener;

    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::path::PathBuf::from(format!("/tmp/pm-exp-edge-{short}"));
    std::fs::create_dir_all(&dir).unwrap();

    // 1. Conflicting flag rejections (must fail before touching daemon)
    let conflict_cases = [
        // --format mbox with --output-dir
        CliCommand::Export {
            format: ExportFormat::Mbox,
            output: None,
            output_dir: Some(dir.join("out_dir")),
            account: None,
            folder: None,
            smart: None,
            query: None,
            unread: false,
            limit: None,
        },
        // both --output and --output-dir set
        CliCommand::Export {
            format: ExportFormat::Eml,
            output: Some(dir.join("a.mbox")),
            output_dir: Some(dir.join("b_dir")),
            account: None,
            folder: None,
            smart: None,
            query: None,
            unread: false,
            limit: None,
        },
        // both --query and --smart set
        CliCommand::Export {
            format: ExportFormat::Mbox,
            output: Some(dir.join("c.mbox")),
            output_dir: None,
            account: None,
            folder: None,
            smart: Some("unified_inbox".to_owned()),
            query: Some("invoice".to_owned()),
            unread: false,
            limit: None,
        },
        // blank --query
        CliCommand::Export {
            format: ExportFormat::Mbox,
            output: Some(dir.join("d.mbox")),
            output_dir: None,
            account: None,
            folder: None,
            smart: None,
            query: Some("   ".to_owned()),
            unread: false,
            limit: None,
        },
    ];

    for cmd in conflict_cases {
        let code = run_cli(CliArgs {
            json: true,
            socket: Some(dir.join("nonexistent.sock")),
            url: None,
            token_file: None,
            command: cmd,
        })
        .await;
        assert_eq!(code, ExitCode::Usage as i32);
    }

    // 2. --query + --unread + --limit 1 must request a >= 500 search window so post-filtering finds unread msg
    let sock_path = dir.join("mock.sock");
    let listener = UnixListener::bind(&sock_path).unwrap();

    let mut read_msg = sample_message(
        "m-read",
        Some("Alice"),
        "alice@example.com",
        "Invoice 1",
        1767000100,
        "Read body",
        None,
    );
    read_msg.summary.is_read = true;

    let mut unread_msg = sample_message(
        "m-unread",
        Some("Bob"),
        "bob@example.com",
        "Invoice 2",
        1767000200,
        "Unread body",
        None,
    );
    unread_msg.summary.is_read = false;

    let seen_search_limit = std::sync::Arc::new(std::sync::atomic::AtomicUsize::new(0));
    let seen_limit_clone = std::sync::Arc::clone(&seen_search_limit);
    let read_clone = read_msg.clone();
    let unread_clone = unread_msg.clone();

    let server = tokio::spawn(async move {
        loop {
            let Ok((stream, _)) = listener.accept().await else {
                break;
            };
            let seen_limit_inner = std::sync::Arc::clone(&seen_limit_clone);
            let read_inner = read_clone.clone();
            let unread_inner = unread_clone.clone();
            tokio::spawn(async move {
                let (r, mut w) = stream.into_split();
                let mut lines = BufReader::new(r).lines();
                while let Ok(Some(line)) = lines.next_line().await {
                    let req: plume_protocol::RpcRequest = serde_json::from_str(&line).unwrap();
                    let resp = match req.method.as_str() {
                        "messages.search" => {
                            let lim = req.params["limit"].as_u64().unwrap_or(0) as usize;
                            seen_limit_inner.store(lim, std::sync::atomic::Ordering::SeqCst);
                            plume_protocol::RpcResponse::ok(
                                req.id,
                                serde_json::to_value(vec![
                                    read_inner.summary.clone(),
                                    unread_inner.summary.clone(),
                                ])
                                .unwrap(),
                            )
                        }
                        "messages.read" => {
                            let mid = req.params["message_id"].as_str().unwrap_or("");
                            let detail = if mid == "m-unread" {
                                unread_inner.clone()
                            } else {
                                read_inner.clone()
                            };
                            plume_protocol::RpcResponse::ok(
                                req.id,
                                serde_json::to_value(detail).unwrap(),
                            )
                        }
                        _ => plume_protocol::RpcResponse::err(
                            req.id,
                            plume_protocol::ERR_METHOD_NOT_FOUND,
                            "unexpected method",
                        ),
                    };
                    let encoded = format!("{}\n", serde_json::to_string(&resp).unwrap());
                    let _ = w.write_all(encoded.as_bytes()).await;
                }
            });
        }
    });

    let mbox_out = dir.join("unread-query.mbox");
    let code = run_cli(CliArgs {
        json: true,
        socket: Some(sock_path.clone()),
        url: None,
        token_file: None,
        command: CliCommand::Export {
            format: ExportFormat::Mbox,
            output: Some(mbox_out.clone()),
            output_dir: None,
            account: None,
            folder: None,
            smart: None,
            query: Some("Invoice".to_owned()),
            unread: true,
            limit: Some(1),
        },
    })
    .await;
    assert_eq!(code, 0);
    assert!(
        seen_search_limit.load(std::sync::atomic::Ordering::SeqCst) >= 500,
        "search window must be expanded before post-filtering"
    );
    let report = inspect_archive(&mbox_out).unwrap();
    assert!(report.valid, "warnings: {:?}", report.warnings);
    assert_eq!(report.message_count, 1);
    assert_eq!(report.top_senders[0].address, "bob@example.com");

    server.abort();
    let _ = std::fs::remove_dir_all(&dir);
}
