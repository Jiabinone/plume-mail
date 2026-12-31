use super::*;
use crate::commands::{CliArgs, CliCommand, ExitCode, ExportFormat};
use crate::run_cli;
use clap::Parser;
use plume_core::{
    AccountId, AttachmentMeta, EmailAddress, FolderPath, MailCategory, MailLabel, MessageDetail,
    MessageId, MessageSecurityReport, MessageSummary, MessageUid,
};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixListener;

fn sample_detail(
    id: &str,
    thread_id: &str,
    subject: &str,
    from_name: Option<&str>,
    from_addr: &str,
    date_ts: i64,
    text_body: &str,
) -> MessageDetail {
    MessageDetail {
        summary: MessageSummary {
            id: MessageId::new(id),
            account_id: AccountId::new("acc-1"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(10),
            message_id_header: Some(format!("<{id}@example.com>")),
            thread_id: thread_id.to_owned(),
            subject: subject.to_owned(),
            from: EmailAddress::new(from_name.map(str::to_owned), from_addr),
            to: vec![EmailAddress::new(Some("Bob".to_owned()), "bob@example.com")],
            date_ts,
            snippet: String::new(),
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
            category_source: "rule".to_owned(),
            unsubscribe_url: None,
            unsubscribe_mailto: None,
            unsubscribe_one_click: false,
            is_vip: false,
            is_pinned: false,
            is_muted: false,
            labels: vec![MailLabel {
                id: "lbl-1".to_owned(),
                name: "Research: Notes".to_owned(),
                color: "blue".to_owned(),
                position: 0,
                message_count: 1,
                created_at_ts: 0,
                updated_at_ts: 0,
            }],
        },
        cc: vec![EmailAddress::new(None, "carol@example.com")],
        in_reply_to: None,
        references: vec![],
        text_body: text_body.to_owned(),
        html_body: None,
        sanitized_html: None,
        blocked_remote_count: 0,
        remote_allowed: false,
        sender_trusted: true,
        attachments: vec![AttachmentMeta {
            part_id: "1.2".to_owned(),
            filename: "q4|summary.pdf".to_owned(),
            content_type: "application/pdf".to_owned(),
            size_bytes: 1536,
            content_id: None,
            is_inline: false,
        }],
        security: MessageSecurityReport::default(),
        calendar_invites: vec![],
    }
}

#[test]
fn render_message_emits_escaped_yaml_frontmatter_body_and_attachments_table() {
    let detail = sample_detail(
        "msg-1",
        "thr-1",
        "Q4 \"Budget\": Review & Notes\nFollowup",
        Some("Alice \"A\""),
        "alice@example.com",
        1767225600, // 2026-01-01T00:00:00Z
        "Hello team,\n\nHere are the Q4 notes.",
    );

    let md = render_message_markdown(&detail, MarkdownExportOptions::default());

    assert!(md.starts_with("---\n"), "missing YAML opener:\n{md}");
    assert!(md.contains("id: \"msg-1\"\n"));
    assert!(md.contains("thread_id: \"thr-1\"\n"));
    assert!(md.contains("account_id: \"acc-1\"\n"));
    assert!(md.contains("folder: \"INBOX\"\n"));
    assert!(md.contains("subject: \"Q4 \\\"Budget\\\": Review & Notes\\nFollowup\"\n"));
    assert!(md.contains("from: \"Alice \\\"A\\\" <alice@example.com>\"\n"));
    assert!(md.contains("  - \"Bob <bob@example.com>\"\n"));
    assert!(md.contains("  - \"carol@example.com\"\n"));
    assert!(md.contains("date: \"2026-01-01T00:00:00Z\"\n"));
    assert!(md.contains("  - \"Research: Notes\"\n"));
    assert!(md.contains("attachments_count: 1\n"));
    assert!(md.contains("\n---\n"));
    assert!(md.contains("# Q4 \"Budget\": Review & Notes Followup"));
    assert!(md.contains("Hello team,\n\nHere are the Q4 notes."));
    assert!(md.contains("## Attachments"));
    assert!(md.contains("| q4\\|summary.pdf | application/pdf | 1.5 KB |"));
}

#[test]
fn render_message_converts_html_when_text_body_is_empty() {
    let mut detail = sample_detail(
        "msg-html",
        "thr-html",
        "Weekly Digest — 中文标题",
        None,
        "digest@example.com",
        1767225600,
        "   \n  ",
    );
    detail.attachments.clear();
    detail.sanitized_html = Some(
        r#"<html><head><style>.x{color:red}</style><script>alert(1)</script></head><body>
        <h1>Weekly Update</h1>
        <p>Check the <a href="https://example.com/docs?a=1&amp;b=2">release &amp; notes</a>.<br/>Line two.</p>
        <ul><li>First &lt;item&gt;</li><li>Second &#39;quoted&#39;</li></ul>
        <blockquote>Note &quot;from&quot; team&nbsp;here</blockquote>
        <pre><code>let x = 1 &lt; 2;</code></pre>
        </body></html>"#
            .to_owned(),
    );

    let md = render_message_markdown(&detail, MarkdownExportOptions::default());

    assert!(!md.contains("color:red"));
    assert!(!md.contains("alert(1)"));
    assert!(md.contains("# Weekly Update"));
    assert!(md.contains("[release & notes](https://example.com/docs?a=1&b=2)"));
    assert!(md.contains("Line two."));
    assert!(md.contains("- First <item>"));
    assert!(md.contains("- Second 'quoted'"));
    assert!(md.contains("> Note \"from\" team here"));
    assert!(md.contains("```\nlet x = 1 < 2;\n```"));
    assert!(!md.contains("## Attachments"));
}

#[test]
fn strip_quotes_removes_attribution_and_trailing_quotes_but_keeps_inline_content() {
    let mut detail = sample_detail(
        "msg-quote",
        "thr-q",
        "Re: Design",
        Some("Alice"),
        "alice@example.com",
        1767225600,
        "Inline quote check:\n\n> Keep this inline context.\n\nSounds good, let's ship it!\n\nOn Mon, Jan 1, 2026 at 9:00 AM Bob <bob@example.com> wrote:\n> Old thread message\n> More quoted lines",
    );
    detail.attachments.clear();

    let stripped = render_message_markdown(
        &detail,
        MarkdownExportOptions {
            group_threads: false,
            strip_quotes: true,
        },
    );
    assert!(stripped.contains("> Keep this inline context."));
    assert!(stripped.contains("Sounds good, let's ship it!"));
    assert!(!stripped.contains("On Mon, Jan 1, 2026"));
    assert!(!stripped.contains("Old thread message"));

    let mut outlook_detail = sample_detail(
        "msg-outlook",
        "thr-q2",
        "Re: Budget",
        Some("Bob"),
        "bob@example.com",
        1767225600,
        "Approved.\n\n-----Original Message-----\nFrom: Alice\nSent: Monday\n\nPrevious text",
    );
    outlook_detail.attachments.clear();
    let outlook_md = render_message_markdown(
        &outlook_detail,
        MarkdownExportOptions {
            group_threads: false,
            strip_quotes: true,
        },
    );
    assert!(outlook_md.contains("Approved."));
    assert!(!outlook_md.contains("Original Message"));
    assert!(!outlook_md.contains("Previous text"));

    let mut tail_quote_only = sample_detail(
        "msg-tail",
        "thr-q3",
        "Re: Tail",
        Some("Bob"),
        "bob@example.com",
        1767225600,
        "Confirmed.\n\n> Quoted line 1\n> Quoted line 2",
    );
    tail_quote_only.attachments.clear();
    let tail_md = render_message_markdown(
        &tail_quote_only,
        MarkdownExportOptions {
            group_threads: false,
            strip_quotes: true,
        },
    );
    assert!(tail_md.contains("Confirmed."));
    assert!(!tail_md.contains("Quoted line 1"));
}

#[test]
fn render_thread_markdown_sorts_chronologically_and_merges_frontmatter() {
    let mut m_later = sample_detail(
        "m-2",
        "thr-42",
        "Re: Architecture RFC",
        Some("Bob"),
        "bob@example.com",
        1767229200, // 01:00:00Z
        "LGTM!\n\nOn Thu, Jan 1, 2026 Alice wrote:\n> Initial RFC proposal",
    );
    m_later.summary.to = vec![EmailAddress::new(
        Some("Alice".to_owned()),
        "alice@example.com",
    )];
    m_later.summary.labels = vec![MailLabel {
        id: "lbl-2".to_owned(),
        name: "Engineering".to_owned(),
        color: "green".to_owned(),
        position: 1,
        message_count: 1,
        created_at_ts: 0,
        updated_at_ts: 0,
    }];
    m_later.attachments.clear();

    let mut m_earlier = sample_detail(
        "m-1",
        "thr-42",
        "Architecture RFC",
        Some("Alice"),
        "alice@example.com",
        1767225600, // 00:00:00Z
        "Initial RFC proposal",
    );
    m_earlier.attachments.clear();

    let md = render_thread_markdown(
        &[&m_later, &m_earlier],
        MarkdownExportOptions {
            group_threads: true,
            strip_quotes: true,
        },
    );

    assert!(md.contains("thread_id: \"thr-42\"\n"));
    assert!(md.contains("subject: \"Architecture RFC\"\n"));
    assert!(md.contains("message_count: 2\n"));
    assert!(md.contains("date_start: \"2026-01-01T00:00:00Z\"\n"));
    assert!(md.contains("date_end: \"2026-01-01T01:00:00Z\"\n"));
    assert!(md.contains("  - \"Alice <alice@example.com>\"\n"));
    assert!(md.contains("  - \"Bob <bob@example.com>\"\n"));
    assert!(md.contains("  - \"Research: Notes\"\n"));
    assert!(md.contains("  - \"Engineering\"\n"));

    let pos_first = md
        .find("## Alice <alice@example.com> — 2026-01-01T00:00:00Z")
        .unwrap();
    let pos_second = md
        .find("## Bob <bob@example.com> — 2026-01-01T01:00:00Z")
        .unwrap();
    assert!(pos_first < pos_second);
    assert!(md.contains("\n---\n\n## Bob <bob@example.com>"));
    assert!(!md.contains("On Thu, Jan 1, 2026 Alice wrote:"));
}

#[test]
fn export_markdown_file_and_dir_write_notes_and_verified_manifest() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let tmp = std::env::temp_dir().join(format!("pm-md-export-{short}"));
    let _ = std::fs::remove_dir_all(&tmp);
    std::fs::create_dir_all(&tmp).unwrap();

    let m1 = sample_detail(
        "m-1",
        "thr-1",
        "Project Kickoff: Phase 1",
        Some("Alice"),
        "alice@example.com",
        1767225600,
        "Kickoff notes",
    );
    let mut m2 = sample_detail(
        "m-2",
        "thr-1",
        "Re: Project Kickoff: Phase 1",
        Some("Bob"),
        "bob@example.com",
        1767229200,
        "Followup notes\n\n> Quoted",
    );
    m2.attachments.clear();

    // 1. Single-file export
    let single_path = tmp.join("nested/notes.md");
    let single_report = export_markdown_file(
        &[m1.clone(), m2.clone()],
        &single_path,
        MarkdownExportOptions::default(),
    )
    .unwrap();
    assert_eq!(single_report.format, "markdown");
    assert_eq!(single_report.exported_count, 2);
    assert!(single_report.manifest_path.is_none());
    let file_bytes = std::fs::read(&single_path).unwrap();
    assert_eq!(single_report.total_bytes, file_bytes.len() as u64);
    assert_eq!(single_report.sha256, sha256_hex(&file_bytes));

    // 2. Per-note directory export (grouped by thread)
    let dir_out = tmp.join("vault");
    let dir_report = export_markdown_dir(
        &[m1.clone(), m2.clone()],
        &dir_out,
        MarkdownExportOptions {
            group_threads: true,
            strip_quotes: true,
        },
    )
    .unwrap();
    assert_eq!(dir_report.format, "markdown");
    assert_eq!(dir_report.exported_count, 2);
    let manifest_path = std::path::PathBuf::from(dir_report.manifest_path.unwrap());
    assert!(manifest_path.is_file());

    let manifest_bytes = std::fs::read(&manifest_path).unwrap();
    let manifest: ExportManifest = serde_json::from_slice(&manifest_bytes).unwrap();
    assert_eq!(manifest.format, "markdown");
    assert_eq!(manifest.message_count, 1);
    assert_eq!(manifest.messages.len(), 1);
    assert_eq!(
        manifest.sha256,
        compute_manifest_entries_sha(&manifest.messages)
    );
    let entry = &manifest.messages[0];
    assert!(
        entry
            .filename
            .starts_with("2026-01-01_Project_Kickoff_Phase_1_")
    );
    assert!(entry.filename.ends_with(".md"));
    let note_bytes = std::fs::read(dir_out.join(&entry.filename)).unwrap();
    assert_eq!(entry.sha256, sha256_hex(&note_bytes));
    assert_eq!(entry.size_bytes, note_bytes.len() as u64);
    let note_text = String::from_utf8(note_bytes).unwrap();
    assert!(note_text.contains("message_count: 2"));
    assert!(!note_text.contains("> Quoted"));

    let _ = std::fs::remove_dir_all(&tmp);
}

#[test]
fn clap_parses_markdown_format_alias_and_note_flags() {
    let parsed_md = CliArgs::try_parse_from([
        "plume",
        "export",
        "--format",
        "md",
        "--output-dir",
        "/tmp/notes",
        "--group-threads",
        "--strip-quotes",
    ])
    .unwrap();
    match parsed_md.command {
        CliCommand::Export {
            format,
            output_dir,
            group_threads,
            strip_quotes,
            ..
        } => {
            assert_eq!(format, ExportFormat::Markdown);
            assert_eq!(output_dir, Some(std::path::PathBuf::from("/tmp/notes")));
            assert!(group_threads);
            assert!(strip_quotes);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let parsed_full = CliArgs::try_parse_from([
        "plume",
        "export",
        "--format",
        "markdown",
        "--output",
        "/tmp/out.md",
    ])
    .unwrap();
    match parsed_full.command {
        CliCommand::Export {
            format,
            output,
            group_threads,
            strip_quotes,
            ..
        } => {
            assert_eq!(format, ExportFormat::Markdown);
            assert_eq!(output, Some(std::path::PathBuf::from("/tmp/out.md")));
            assert!(!group_threads);
            assert!(!strip_quotes);
        }
        other => panic!("unexpected command: {other:?}"),
    }
}

#[tokio::test]
async fn run_cli_validates_markdown_flags_and_exports_via_mock_daemon() {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("pm-md-cli-{short}"));
    std::fs::create_dir_all(&dir).unwrap();

    // Reject --group-threads on mbox
    let bad_flag_code = run_cli(CliArgs {
        json: true,
        socket: Some(dir.join("missing.sock")),
        url: None,
        token_file: None,
        command: CliCommand::Export {
            format: ExportFormat::Mbox,
            output: Some(dir.join("a.mbox")),
            output_dir: None,
            account: None,
            folder: None,
            smart: None,
            query: None,
            unread: false,
            limit: None,
            group_threads: true,
            strip_quotes: false,
        },
    })
    .await;
    assert_eq!(bad_flag_code, ExitCode::Usage as i32);

    // Reject markdown without --output or --output-dir
    let missing_out_code = run_cli(CliArgs {
        json: true,
        socket: Some(dir.join("missing.sock")),
        url: None,
        token_file: None,
        command: CliCommand::Export {
            format: ExportFormat::Markdown,
            output: None,
            output_dir: None,
            account: None,
            folder: None,
            smart: None,
            query: None,
            unread: false,
            limit: None,
            group_threads: false,
            strip_quotes: false,
        },
    })
    .await;
    assert_eq!(missing_out_code, ExitCode::Usage as i32);

    // Successful export via mock unix socket daemon
    let sock_path = dir.join("mock.sock");
    let listener = UnixListener::bind(&sock_path).unwrap();
    let msg = sample_detail(
        "m-cli",
        "thr-cli",
        "CLI Export Test",
        Some("Alice"),
        "alice@example.com",
        1767225600,
        "Hello Markdown\n\n> Quoted reply",
    );
    let msg_clone = msg.clone();

    let server = tokio::spawn(async move {
        loop {
            let Ok((stream, _)) = listener.accept().await else {
                break;
            };
            let detail = msg_clone.clone();
            tokio::spawn(async move {
                let (r, mut w) = stream.into_split();
                let mut lines = BufReader::new(r).lines();
                while let Ok(Some(line)) = lines.next_line().await {
                    let req: plume_protocol::RpcRequest = serde_json::from_str(&line).unwrap();
                    let resp = match req.method.as_str() {
                        "messages.list" => plume_protocol::RpcResponse::ok(
                            req.id,
                            serde_json::to_value(vec![detail.summary.clone()]).unwrap(),
                        ),
                        "messages.read" => plume_protocol::RpcResponse::ok(
                            req.id,
                            serde_json::to_value(detail.clone()).unwrap(),
                        ),
                        _ => plume_protocol::RpcResponse::err(
                            req.id,
                            plume_protocol::ERR_METHOD_NOT_FOUND,
                            "unexpected",
                        ),
                    };
                    let encoded = format!("{}\n", serde_json::to_string(&resp).unwrap());
                    let _ = w.write_all(encoded.as_bytes()).await;
                }
            });
        }
    });

    let out_md = dir.join("exported.md");
    let ok_code = run_cli(CliArgs {
        json: true,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Export {
            format: ExportFormat::Markdown,
            output: Some(out_md.clone()),
            output_dir: None,
            account: None,
            folder: None,
            smart: None,
            query: None,
            unread: false,
            limit: None,
            group_threads: false,
            strip_quotes: true,
        },
    })
    .await;
    assert_eq!(ok_code, ExitCode::Ok as i32);
    let content = std::fs::read_to_string(&out_md).unwrap();
    assert!(content.contains("Hello Markdown"));
    assert!(!content.contains("Quoted reply"));

    server.abort();
    let _ = std::fs::remove_dir_all(&dir);
}
