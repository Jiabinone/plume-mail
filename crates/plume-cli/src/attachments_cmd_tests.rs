use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use clap::Parser;
use plume_core::{
    AccountId, AttachmentCategory, AttachmentMeta, EmailAddress, FolderPath, IndexedAttachmentItem,
    MailCategory, MessageDetail, MessageId, MessageSummary, MessageUid,
    security::MessageSecurityReport,
};
use plume_protocol::{AttachmentDownloadResult, RpcRequest, RpcResponse};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixListener;

use crate::attachments_cmd::{
    AttachmentsAction, AttachmentsCommandArgs, DEFAULT_LIST_LIMIT, DEFAULT_RECEIPTS_DAYS,
    DEFAULT_RECEIPTS_LIMIT, ReceiptReportFormat, build_receipts_report, extract_currency_amount,
    extract_merchant, filter_attachments, neutralize_csv_formula, normalize_category_filter,
    render_attachments_list_human, render_receipts_csv, render_receipts_markdown,
    render_receipts_text, resolve_non_colliding_path, run_attachments_with_io,
    sanitize_attachment_filename,
};
use crate::commands::{CliArgs, CliCommand, ExitCode};

#[cfg(unix)]
async fn spawn_mock_daemon<F>(handler: F) -> (PathBuf, tokio::task::JoinHandle<()>)
where
    F: Fn(RpcRequest) -> RpcResponse + Send + Sync + 'static,
{
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let sock_path = std::env::temp_dir().join(format!("pa-{short}.sock"));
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
                    let mut out = serde_json::to_string(&h(req)).unwrap();
                    out.push('\n');
                    let _ = writer.write_all(out.as_bytes()).await;
                }
            });
        }
    });
    (sock_path, handle)
}

async fn run_action(
    sock: &std::path::Path,
    json_mode: bool,
    action: AttachmentsAction,
    out: &mut Vec<u8>,
    err: &mut Vec<u8>,
) -> i32 {
    let opts = AttachmentsCommandArgs { action };
    let args = CliArgs {
        json: json_mode,
        socket: Some(sock.to_path_buf()),
        url: None,
        token_file: None,
        command: CliCommand::Attachments(opts.clone()),
    };
    run_attachments_with_io(&args, &opts, out, err).await
}

fn temp_dir_for(tag: &str) -> PathBuf {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("plume-att-{tag}-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

#[allow(clippy::too_many_arguments)]
fn sample_item(
    msg_id: &str,
    part_id: &str,
    filename: &str,
    category: AttachmentCategory,
    size_bytes: u64,
    sender_name: Option<&str>,
    sender_addr: &str,
    subject: &str,
    message_date_ts: i64,
) -> IndexedAttachmentItem {
    IndexedAttachmentItem {
        message_id: MessageId::new(msg_id),
        account_id: AccountId::new("work"),
        part_id: part_id.to_owned(),
        filename: filename.to_owned(),
        content_type: match category {
            AttachmentCategory::PdfInvoice => "application/pdf",
            AttachmentCategory::Images => "image/png",
            AttachmentCategory::Archives => "application/zip",
            _ => "application/octet-stream",
        }
        .to_owned(),
        size_bytes,
        category,
        is_inline: false,
        sender_name: sender_name.map(str::to_owned),
        sender_addr: sender_addr.to_owned(),
        subject: subject.to_owned(),
        message_date_ts,
    }
}

fn sample_message_detail(msg_id: &str, attachments: Vec<AttachmentMeta>) -> MessageDetail {
    MessageDetail {
        summary: MessageSummary {
            id: MessageId::new(msg_id),
            account_id: AccountId::new("work"),
            folder_path: FolderPath::new("INBOX"),
            uid: MessageUid(42),
            message_id_header: None,
            thread_id: "t-1".to_owned(),
            subject: "Attachments".to_owned(),
            from: EmailAddress::new(Some("Billing".to_owned()), "billing@acme.com"),
            to: vec![EmailAddress::new(None, "me@acme.com")],
            date_ts: 1_770_000_000,
            snippet: "Attached files".to_owned(),
            is_read: true,
            is_starred: false,
            is_draft: false,
            has_attachments: !attachments.is_empty(),
            needs_reply: false,
            snooze_until_ts: None,
            follow_up_at_ts: None,
            otp_code: None,
            otp_service: None,
            category: MailCategory::Updates,
            category_source: "rule".to_owned(),
            unsubscribe_url: None,
            unsubscribe_mailto: None,
            unsubscribe_one_click: false,
            is_vip: false,
            is_pinned: false,
            is_muted: false,
            labels: Vec::new(),
        },
        cc: Vec::new(),
        in_reply_to: None,
        references: Vec::new(),
        text_body: "See attachments".to_owned(),
        html_body: None,
        sanitized_html: None,
        blocked_remote_count: 0,
        remote_allowed: false,
        sender_trusted: false,
        attachments,
        security: MessageSecurityReport::default(),
        calendar_invites: Vec::new(),
    }
}

#[test]
fn clap_parses_attachments_subcommands_and_flags() {
    let list_def = CliArgs::try_parse_from(["plume", "attachments", "list"]).unwrap();
    let CliCommand::Attachments(AttachmentsCommandArgs {
        action:
            AttachmentsAction::List {
                account,
                category,
                query,
                from,
                min_size_kb,
                limit,
                offset,
            },
    }) = list_def.command
    else {
        panic!("expected attachments list");
    };
    assert_eq!(
        (account, category, query, from, min_size_kb),
        (None, None, None, None, None)
    );
    assert_eq!((limit, offset), (DEFAULT_LIST_LIMIT, 0));

    let list_full = CliArgs::try_parse_from([
        "plume",
        "--json",
        "attachments",
        "list",
        "--account",
        "work",
        "--category",
        "pdf",
        "--query",
        "invoice",
        "--from",
        "stripe",
        "--min-size-kb",
        "12",
        "--limit",
        "25",
        "--offset",
        "10",
    ])
    .unwrap();
    assert!(list_full.json);
    let CliCommand::Attachments(AttachmentsCommandArgs {
        action:
            AttachmentsAction::List {
                account,
                category,
                query,
                from,
                min_size_kb,
                limit,
                offset,
            },
    }) = list_full.command
    else {
        panic!("expected attachments list");
    };
    assert_eq!(account.as_deref(), Some("work"));
    assert_eq!(category.as_deref(), Some("pdf"));
    assert_eq!(query.as_deref(), Some("invoice"));
    assert_eq!(from.as_deref(), Some("stripe"));
    assert_eq!((min_size_kb, limit, offset), (Some(12), 25, 10));

    let dl_part = CliArgs::try_parse_from([
        "plume",
        "attachments",
        "download",
        "gmail:INBOX:110",
        "--part",
        "stripe-receipt-pdf",
    ])
    .unwrap();
    let CliCommand::Attachments(AttachmentsCommandArgs {
        action:
            AttachmentsAction::Download {
                message_id,
                part,
                all,
                out,
                force,
            },
    }) = dl_part.command
    else {
        panic!("expected attachments download");
    };
    assert_eq!(message_id, "gmail:INBOX:110");
    assert_eq!(part.as_deref(), Some("stripe-receipt-pdf"));
    assert!(!all && !force && out.as_path() == std::path::Path::new("."));

    let dl_all = CliArgs::try_parse_from([
        "plume",
        "attachments",
        "download",
        "m-1",
        "--all",
        "--out",
        "/tmp/receipts",
        "--force",
    ])
    .unwrap();
    let CliCommand::Attachments(AttachmentsCommandArgs {
        action:
            AttachmentsAction::Download {
                message_id,
                part,
                all,
                out,
                force,
            },
    }) = dl_all.command
    else {
        panic!("expected attachments download");
    };
    assert_eq!(message_id, "m-1");
    assert_eq!(part, None);
    assert!(all && force && out.as_path() == std::path::Path::new("/tmp/receipts"));

    let rc_def = CliArgs::try_parse_from(["plume", "attachments", "receipts"]).unwrap();
    let CliCommand::Attachments(AttachmentsCommandArgs {
        action:
            AttachmentsAction::Receipts {
                account,
                days,
                limit,
                format,
                output,
            },
    }) = rc_def.command
    else {
        panic!("expected attachments receipts");
    };
    assert_eq!(
        (account, days, limit, format, output),
        (
            None,
            DEFAULT_RECEIPTS_DAYS,
            DEFAULT_RECEIPTS_LIMIT,
            ReceiptReportFormat::Text,
            None
        )
    );

    let rc_csv = CliArgs::try_parse_from([
        "plume",
        "attachments",
        "receipts",
        "--account",
        "gmail",
        "--days",
        "90",
        "--limit",
        "350",
        "--format",
        "csv",
        "--output",
        "expenses.csv",
    ])
    .unwrap();
    let CliCommand::Attachments(AttachmentsCommandArgs {
        action:
            AttachmentsAction::Receipts {
                account,
                days,
                limit,
                format,
                output,
            },
    }) = rc_csv.command
    else {
        panic!("expected attachments receipts");
    };
    assert_eq!(account.as_deref(), Some("gmail"));
    assert_eq!((days, limit, format), (90, 350, ReceiptReportFormat::Csv));
    assert_eq!(output, Some(PathBuf::from("expenses.csv")));
}

#[test]
fn normalizes_category_aliases_and_rejects_unknown_categories() {
    assert_eq!(normalize_category_filter(None).unwrap(), None);
    assert_eq!(normalize_category_filter(Some("all")).unwrap(), None);
    for (raw, expected) in [
        ("pdf", "pdf_invoice"),
        ("Receipt", "pdf_invoice"),
        ("pdf_invoice", "pdf_invoice"),
        ("image", "images"),
        ("doc", "documents"),
        ("archive", "archives"),
        ("other", "other"),
    ] {
        assert_eq!(
            normalize_category_filter(Some(raw)).unwrap().as_deref(),
            Some(expected)
        );
    }
    assert!(normalize_category_filter(Some("")).is_err());
    assert!(normalize_category_filter(Some("videos")).is_err());
}

#[test]
fn sanitizes_unsafe_filenames_and_deduplicates_collisions() {
    assert_eq!(
        sanitize_attachment_filename("../../etc/passwd", "p1"),
        "passwd"
    );
    assert_eq!(
        sanitize_attachment_filename(r"dir\evil.pdf", "p1"),
        "evil.pdf"
    );
    assert_eq!(sanitize_attachment_filename("a/b.pdf", "p1"), "b.pdf");
    assert_eq!(
        sanitize_attachment_filename("in\0voice\n.pdf", "p1"),
        "invoice.pdf"
    );
    assert_eq!(
        sanitize_attachment_filename("", "part-1"),
        "attachment-part-1"
    );
    assert_eq!(
        sanitize_attachment_filename("..", "part/2"),
        "attachment-part_2"
    );
    assert_eq!(sanitize_attachment_filename(".", "0"), "attachment-0");
    assert_eq!(sanitize_attachment_filename("...", "9"), "attachment-9");

    let dir = temp_dir_for("collide");
    std::fs::write(dir.join("invoice.pdf"), b"first").unwrap();
    assert_eq!(
        resolve_non_colliding_path(&dir, "invoice.pdf", false),
        dir.join("invoice (2).pdf")
    );
    std::fs::write(dir.join("invoice (2).pdf"), b"second").unwrap();
    assert_eq!(
        resolve_non_colliding_path(&dir, "invoice.pdf", false),
        dir.join("invoice (3).pdf")
    );
    assert_eq!(
        resolve_non_colliding_path(&dir, "invoice.pdf", true),
        dir.join("invoice.pdf")
    );
    std::fs::write(dir.join("README"), b"readme").unwrap();
    assert_eq!(
        resolve_non_colliding_path(&dir, "README", false),
        dir.join("README (2)")
    );
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn extracts_multi_currency_amounts_including_european_decimals() {
    assert_eq!(
        extract_currency_amount("Your Stripe receipt for $142.50"),
        Some(("USD", 142.5))
    );
    assert_eq!(
        extract_currency_amount("Cloud invoice ¥1,280.00"),
        Some(("CNY", 1280.0))
    );
    assert_eq!(
        extract_currency_amount("Rechnung EUR 89,90"),
        Some(("EUR", 89.9))
    );
    assert_eq!(
        extract_currency_amount("Rechnung EUR 1.234,56"),
        Some(("EUR", 1234.56))
    );
    assert_eq!(
        extract_currency_amount("Tokyo hotel JPY 12000"),
        Some(("JPY", 12000.0))
    );
    assert_eq!(
        extract_currency_amount("Shinkansen ticket 12000 JPY"),
        Some(("JPY", 12000.0))
    );
    assert_eq!(
        extract_currency_amount("Hotel receipt ¥12000 JPY"),
        Some(("JPY", 12000.0))
    );
    assert_eq!(
        extract_currency_amount("London transit £49.95"),
        Some(("GBP", 49.95))
    );
    assert_eq!(
        extract_currency_amount("receipt-USD-49.90.pdf"),
        Some(("USD", 49.9))
    );
    assert_eq!(extract_currency_amount("Invoice #2026-1208"), None);
    assert_eq!(extract_currency_amount("Report USD 2026.12.01"), None);
}

#[test]
fn aggregates_receipts_across_currencies_and_respects_days_window() {
    let now_ts = 1_780_000_000;
    let recent = now_ts - 5 * 86_400;
    let older = now_ts - 45 * 86_400;
    let items = vec![
        sample_item(
            "m1",
            "p1",
            "stripe.pdf",
            AttachmentCategory::PdfInvoice,
            2048,
            Some("Stripe"),
            "receipts@stripe.com",
            "Your receipt for $142.50",
            recent,
        ),
        sample_item(
            "m2",
            "p1",
            "cloud.pdf",
            AttachmentCategory::PdfInvoice,
            4096,
            Some("AliCloud"),
            "billing@alibabacloud.com",
            "Electronic invoice ¥1,280.00",
            recent - 100,
        ),
        sample_item(
            "m3",
            "p1",
            "hetzner.pdf",
            AttachmentCategory::PdfInvoice,
            1024,
            None,
            "billing@hetzner.com",
            "Invoice EUR 89,90",
            recent - 200,
        ),
        sample_item(
            "m4",
            "p1",
            "ana-receipt.png",
            AttachmentCategory::Images,
            1500,
            Some("noreply"),
            "receipt@ana.co.jp",
            "Flight ticket JPY 12000",
            recent - 300,
        ),
        sample_item(
            "m5",
            "p1",
            "stale.pdf",
            AttachmentCategory::PdfInvoice,
            1000,
            Some("Old"),
            "old@vendor.com",
            "Receipt $999.00",
            older,
        ),
        sample_item(
            "m6",
            "p1",
            "logo.png",
            AttachmentCategory::Images,
            512,
            Some("Design"),
            "hello@design.io",
            "Brand guidelines",
            recent,
        ),
    ];

    let report = build_receipts_report(&items, 30, Some("work".to_owned()), now_ts);
    assert_eq!(report.receipt_count, 4);
    assert_eq!(report.totals_by_currency.len(), 4);
    assert_eq!(
        (
            report.totals_by_currency[0].currency.as_str(),
            report.totals_by_currency[0].total_amount
        ),
        ("CNY", 1280.0)
    );
    assert_eq!(
        (
            report.totals_by_currency[1].currency.as_str(),
            report.totals_by_currency[1].total_amount
        ),
        ("EUR", 89.9)
    );
    assert_eq!(
        (
            report.totals_by_currency[2].currency.as_str(),
            report.totals_by_currency[2].total_amount
        ),
        ("JPY", 12000.0)
    );
    assert_eq!(
        (
            report.totals_by_currency[3].currency.as_str(),
            report.totals_by_currency[3].total_amount
        ),
        ("USD", 142.5)
    );
    assert_eq!(report.entries[3].merchant, "ana.co.jp");
    assert_eq!(
        extract_merchant(Some("noreply"), "a@uber.com", "r.pdf"),
        "uber.com"
    );
}

#[test]
fn neutralizes_csv_formulas_and_renders_markdown_and_text_reports() {
    assert_eq!(neutralize_csv_formula("=SUM(A1)"), "'=SUM(A1)");
    assert_eq!(neutralize_csv_formula("+cmd"), "'+cmd");
    assert_eq!(neutralize_csv_formula("-1"), "'-1");
    assert_eq!(neutralize_csv_formula("@HYPERLINK(x)"), "'@HYPERLINK(x)");
    assert_eq!(neutralize_csv_formula("\tcmd"), "'\tcmd");
    assert_eq!(neutralize_csv_formula("\rcmd"), "'\rcmd");
    assert_eq!(neutralize_csv_formula(" =1+1"), "' =1+1");
    assert_eq!(neutralize_csv_formula("Stripe"), "Stripe");

    let now_ts = 1_780_000_000;
    let items = vec![sample_item(
        "m1",
        "p1",
        "=evil.pdf",
        AttachmentCategory::PdfInvoice,
        1234,
        Some("Stripe, Inc."),
        "billing@stripe.com",
        "+cmd|calc $49.00",
        now_ts - 60,
    )];
    let report = build_receipts_report(&items, 30, None, now_ts);

    let csv = render_receipts_csv(&report);
    assert!(csv.starts_with('\u{FEFF}'));
    assert!(csv.contains("'=evil.pdf"));
    assert!(csv.contains("'+cmd|calc $49.00"));
    assert!(csv.contains("\"Stripe, Inc.\""));
    assert!(csv.contains("\r\n"));

    let md = render_receipts_markdown(&report);
    assert!(md.starts_with("# Plume Receipts & Expense Ledger\n"));
    assert!(
        md.contains("| Date | Merchant | Currency | Amount | Filename | Sender | Message ID |")
    );
    assert!(md.contains("| USD | 1 | 49.00 |"));
    assert!(md.contains("## Totals by Currency"));

    let text = render_receipts_text(&report);
    assert!(text.contains("Plume Receipts & Expense Ledger (last 30 days, scope: all accounts)"));
    assert!(text.contains("USD: 49.00 (1 receipt)"));
}

#[test]
fn filters_and_renders_attachments_list_table() {
    let items = vec![
        sample_item(
            "m1",
            "p1",
            "invoice.pdf",
            AttachmentCategory::PdfInvoice,
            4096,
            Some("Stripe"),
            "receipts@stripe.com",
            "Invoice",
            1_770_000_000,
        ),
        sample_item(
            "m2",
            "p2",
            "tiny.png",
            AttachmentCategory::Images,
            500,
            Some("GitHub"),
            "noreply@github.com",
            "Avatar",
            1_770_000_000,
        ),
    ];
    let filtered = filter_attachments(items, Some("stripe"), Some(2));
    assert_eq!(filtered.len(), 1);
    assert_eq!(filtered[0].filename, "invoice.pdf");
    let table = render_attachments_list_human(&filtered);
    assert!(
        table.contains("MESSAGE_ID") && table.contains("4.0 KB") && table.contains("invoice.pdf")
    );
    assert_eq!(
        render_attachments_list_human(&[]),
        "No matching attachments found."
    );
}

#[cfg(unix)]
#[tokio::test]
async fn attachments_list_and_download_work_end_to_end_against_mock_daemon() {
    let recorded = Arc::new(Mutex::new(Vec::<(String, Value)>::new()));
    let recorded_srv = Arc::clone(&recorded);

    let (sock, handle) = spawn_mock_daemon(move |req| {
        recorded_srv
            .lock()
            .unwrap()
            .push((req.method.clone(), req.params.clone()));
        match req.method.as_str() {
            "attachments.list" => RpcResponse::ok(
                req.id,
                json!([
                    sample_item(
                        "m1",
                        "p1",
                        "Stripe-Receipt.pdf",
                        AttachmentCategory::PdfInvoice,
                        4096,
                        Some("Stripe"),
                        "billing@stripe.com",
                        "Receipt $49.00",
                        1_770_000_000
                    ),
                    sample_item(
                        "m2",
                        "p2",
                        "small.pdf",
                        AttachmentCategory::PdfInvoice,
                        512,
                        Some("Other"),
                        "other@example.com",
                        "Tiny",
                        1_770_000_000
                    ),
                ]),
            ),
            "messages.read" => {
                let detail = sample_message_detail(
                    "m1",
                    vec![
                        AttachmentMeta {
                            part_id: "p1".to_owned(),
                            filename: "../../evil.pdf".to_owned(),
                            content_type: "application/pdf".to_owned(),
                            size_bytes: 5,
                            content_id: None,
                            is_inline: false,
                        },
                        AttachmentMeta {
                            part_id: "p-inline".to_owned(),
                            filename: "logo.png".to_owned(),
                            content_type: "image/png".to_owned(),
                            size_bytes: 3,
                            content_id: Some("cid:logo".to_owned()),
                            is_inline: true,
                        },
                        AttachmentMeta {
                            part_id: "p2".to_owned(),
                            filename: r"sub\note.txt".to_owned(),
                            content_type: "text/plain".to_owned(),
                            size_bytes: 4,
                            content_id: None,
                            is_inline: false,
                        },
                    ],
                );
                RpcResponse::ok(req.id, serde_json::to_value(detail).unwrap())
            }
            "attachments.download" => {
                let (filename, content_type, data) =
                    match req.params["part_id"].as_str().unwrap_or("") {
                        "p1" => ("../../evil.pdf", "application/pdf", b"pdf-1".as_slice()),
                        "p2" => (r"sub\note.txt", "text/plain", b"note".as_slice()),
                        _ => ("", "application/octet-stream", b"x".as_slice()),
                    };
                RpcResponse::ok(
                    req.id,
                    serde_json::to_value(AttachmentDownloadResult {
                        filename: filename.to_owned(),
                        content_type: content_type.to_owned(),
                        size_bytes: data.len() as u64,
                        data_base64: B64.encode(data),
                    })
                    .unwrap(),
                )
            }
            _ => RpcResponse::err(req.id, -32601, "method not found"),
        }
    })
    .await;

    let (mut out, mut err) = (Vec::new(), Vec::new());
    let code = run_action(
        &sock,
        true,
        AttachmentsAction::List {
            account: Some("work".to_owned()),
            category: Some("receipt".to_owned()),
            query: None,
            from: Some("stripe".to_owned()),
            min_size_kb: Some(2),
            limit: 20,
            offset: 0,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let list_json: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(list_json["count"], 1);
    assert_eq!(list_json["attachments"][0]["part_id"], "p1");

    out.clear();
    err.clear();
    let bad_cat = run_action(
        &sock,
        false,
        AttachmentsAction::List {
            account: None,
            category: Some("bogus".to_owned()),
            query: None,
            from: None,
            min_size_kb: None,
            limit: 10,
            offset: 0,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(bad_cat, ExitCode::Usage as i32);

    out.clear();
    err.clear();
    let missing_flag = run_action(
        &sock,
        false,
        AttachmentsAction::Download {
            message_id: "m1".to_owned(),
            part: None,
            all: false,
            out: PathBuf::from("."),
            force: false,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(missing_flag, ExitCode::Usage as i32);

    let dl_dir = temp_dir_for("dl");
    std::fs::write(dl_dir.join("evil.pdf"), b"existing").unwrap();
    out.clear();
    err.clear();
    let dl_code = run_action(
        &sock,
        true,
        AttachmentsAction::Download {
            message_id: "m1".to_owned(),
            part: None,
            all: true,
            out: dl_dir.join("nested"),
            force: false,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(dl_code, ExitCode::Ok as i32);
    let dl_json: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(dl_json["count"], 2);
    assert_eq!(dl_json["saved_files"][0]["filename"], "evil.pdf");
    assert_eq!(dl_json["saved_files"][1]["filename"], "note.txt");
    assert_eq!(
        std::fs::read(dl_dir.join("nested/evil.pdf")).unwrap(),
        b"pdf-1"
    );
    assert_eq!(
        std::fs::read(dl_dir.join("nested/note.txt")).unwrap(),
        b"note"
    );

    out.clear();
    err.clear();
    let dl_dup = run_action(
        &sock,
        true,
        AttachmentsAction::Download {
            message_id: "m1".to_owned(),
            part: Some("p1".to_owned()),
            all: false,
            out: dl_dir.clone(),
            force: false,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(dl_dup, ExitCode::Ok as i32);
    assert_eq!(
        std::fs::read(dl_dir.join("evil (2).pdf")).unwrap(),
        b"pdf-1"
    );
    assert_eq!(std::fs::read(dl_dir.join("evil.pdf")).unwrap(), b"existing");
    assert_eq!(recorded.lock().unwrap()[0].1["category"], "pdf_invoice");

    handle.abort();
    let _ = std::fs::remove_file(&sock);
    let _ = std::fs::remove_dir_all(&dl_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn receipts_paginates_and_writes_csv_file_with_bom() {
    let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
    let (sock, handle) = spawn_mock_daemon(move |req| match req.method.as_str() {
        "attachments.list" => {
            let offset = req.params["offset"].as_u64().unwrap_or(0);
            let limit = req.params["limit"].as_u64().unwrap_or(200) as usize;
            if offset == 0 {
                let mut page: Vec<IndexedAttachmentItem> = (0..limit)
                    .map(|idx| {
                        sample_item(
                            &format!("m-{idx}"),
                            "p1",
                            &format!("r-{idx}.pdf"),
                            AttachmentCategory::PdfInvoice,
                            1024,
                            Some("Vendor"),
                            "v@vendor.com",
                            "Receipt $10.00",
                            now_ts - 60,
                        )
                    })
                    .collect();
                page[0].subject = "=SUM(A1) $10.00".to_owned();
                RpcResponse::ok(req.id, serde_json::to_value(page).unwrap())
            } else {
                RpcResponse::ok(
                    req.id,
                    json!([sample_item(
                        "m-last",
                        "p1",
                        "last.pdf",
                        AttachmentCategory::PdfInvoice,
                        1024,
                        Some("EuroShop"),
                        "shop@euro.de",
                        "Order EUR 89,90",
                        now_ts - 120
                    )]),
                )
            }
        }
        _ => RpcResponse::err(req.id, -32601, "not found"),
    })
    .await;

    let dir = temp_dir_for("receipts");
    let csv_path = dir.join("out/expenses.csv");
    let (mut out, mut err) = (Vec::new(), Vec::new());
    let code = run_action(
        &sock,
        true,
        AttachmentsAction::Receipts {
            account: None,
            days: 30,
            limit: 250,
            format: ReceiptReportFormat::Csv,
            output: Some(csv_path.clone()),
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, ExitCode::Ok as i32);
    let meta: Value = serde_json::from_slice(&out).unwrap();
    assert_eq!(
        (meta["receipt_count"].as_u64(), meta["format"].as_str()),
        (Some(201), Some("csv"))
    );

    let bytes = std::fs::read(&csv_path).unwrap();
    assert!(bytes.starts_with(&[0xEF, 0xBB, 0xBF]));
    let text = String::from_utf8(bytes).unwrap();
    assert!(text.contains("'=SUM(A1) $10.00") && text.contains("EUR,89.90"));

    out.clear();
    err.clear();
    let bad_days = run_action(
        &sock,
        false,
        AttachmentsAction::Receipts {
            account: None,
            days: 0,
            limit: 10,
            format: ReceiptReportFormat::Text,
            output: None,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(bad_days, ExitCode::Usage as i32);

    handle.abort();
    let _ = std::fs::remove_file(&sock);
    let _ = std::fs::remove_dir_all(&dir);
}
