#![forbid(unsafe_code)]

mod common;

use common::sample_message;
use plume_cli::{
    CliArgs, CliCommand, ExportFormat,
    archive::{
        ExportManifest, export_eml_dir, inspect_archive, sanitize_filename_component,
        synthesize_eml, write_mbox,
    },
    run_cli,
};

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
            group_threads: false,
            strip_quotes: false,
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
            group_threads: false,
            strip_quotes: false,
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
            group_threads: false,
            strip_quotes: false,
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
            group_threads: false,
            strip_quotes: false,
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
            group_threads: false,
            strip_quotes: false,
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
