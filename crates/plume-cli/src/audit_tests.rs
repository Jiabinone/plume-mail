use crate::audit::{
    AuditFormat, AuditGrade, AuditSeverity, DomainPolicyLevelArg, SecurityAuditReport,
    SecurityPolicyAction, build_audit_report, build_audit_report_from_daemon,
    normalize_policy_domain, render_audit_markdown, render_audit_text, run_audit_with_io,
    run_security_policy_with_io,
};
use crate::commands::{CliArgs, CliCommand, ExitCode};
use clap::Parser;
use plume_protocol::{
    ERR_AUTH, ERR_INTERNAL, ERR_METHOD_NOT_FOUND, ProtoSecurityAuditFinding,
    ProtoSecurityAuditGrade, ProtoSecurityAuditReport, ProtoSecurityAuditSummary, RpcRequest,
    RpcResponse, SecurityAuditSeverity,
};
use serde_json::{Value, json};
use std::path::PathBuf;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

#[test]
fn normalize_policy_domain_validates_and_normalizes() {
    assert_eq!(
        normalize_policy_domain("  Example.COM. ").unwrap(),
        "example.com"
    );
    assert_eq!(
        normalize_policy_domain("security@mail.Partner.CO.UK").unwrap(),
        "mail.partner.co.uk"
    );

    assert!(normalize_policy_domain("").is_err());
    assert!(normalize_policy_domain("   ").is_err());
    assert!(normalize_policy_domain("https://example.com/login").is_err());
    assert!(normalize_policy_domain("example.com/path").is_err());
    assert!(normalize_policy_domain("bad domain.com").is_err());
    assert!(normalize_policy_domain("localhost").is_err());
    assert!(normalize_policy_domain("192.168.1.1").is_err());
    assert!(normalize_policy_domain("co.uk").is_err());
}

#[test]
fn build_audit_report_clean_inbox_scores_grade_a_and_zero_exit() {
    let stats = json!({
        "total_trackers_blocked": 0,
        "messages_scanned": 5,
        "messages_with_trackers": 0,
        "top_tracker_hosts": [],
        "trusted_policy_count": 1,
        "suspicious_policy_count": 0,
        "blocked_policy_count": 0
    });
    let policies = json!([
        {
            "domain": "stripe.com",
            "level": "trusted",
            "note": "Billing",
            "created_at_ts": 100,
            "updated_at_ts": 100
        }
    ]);
    let messages = json!([]);

    let report = build_audit_report(&stats, &policies, &messages);
    assert_eq!(report.grade, AuditGrade::A);
    assert_eq!(report.score, 100);
    assert_eq!(report.messages_audited, 0);
    assert_eq!(report.high_risk_count, 0);
    assert_eq!(report.medium_risk_count, 0);
    assert_eq!(report.low_risk_count, 0);
    assert_eq!(report.policies.trusted, 1);
    assert_eq!(report.policies.total, 1);
    assert!(!report.has_high_risk());
    assert_eq!(report.exit_code(true), 0);

    let text = render_audit_text(&report);
    assert!(text.contains("Grade: A (100/100)"));
    assert!(text.contains("No security findings detected."));

    let md = render_audit_markdown(&report);
    assert!(md.contains("# Plume Security & Privacy Audit"));
    assert!(md.contains("- **Grade**: `A` (100/100)"));
    assert!(md.contains("_No security findings detected._"));
}

#[test]
fn build_audit_report_tracker_heavy_inbox_grades_b_without_high_risk() {
    let stats = json!({
        "total_trackers_blocked": 24,
        "messages_scanned": 12,
        "messages_with_trackers": 7,
        "top_tracker_hosts": [
            { "host": "pixel.mailtrack.io", "blocked_count": 16, "message_count": 5 },
            { "host": "open.hubspot.net", "blocked_count": 8, "message_count": 2 }
        ],
        "trusted_policy_count": 0,
        "suspicious_policy_count": 0,
        "blocked_policy_count": 0
    });
    let messages = json!([
        {
            "id": "acc:INBOX:1",
            "subject": "Weekly Digest",
            "from": { "name": "Newsletter", "address": "news@digest.example" },
            "blocked_tracker_count": 6
        }
    ]);

    let report = build_audit_report(&stats, &json!([]), &messages);
    assert_eq!(report.grade, AuditGrade::B);
    assert_eq!(report.high_risk_count, 0);
    assert_eq!(report.low_risk_count, 2);
    assert_eq!(report.privacy.total_trackers_blocked, 24);
    assert_eq!(report.privacy.top_tracker_hosts.len(), 2);
    assert_eq!(report.exit_code(true), 0);

    let md = render_audit_markdown(&report);
    assert!(md.contains("| `pixel.mailtrack.io` | 16 | 5 |"));
    assert!(md.contains("plume subscriptions list"));
}

#[test]
fn build_audit_report_detects_policy_matches_auth_failures_punycode_and_fails_on_high() {
    let stats = json!({
        "total_trackers_blocked": 3,
        "messages_scanned": 4,
        "messages_with_trackers": 1,
        "top_tracker_hosts": [],
        "trusted_policy_count": 0,
        "suspicious_policy_count": 1,
        "blocked_policy_count": 1
    });
    let policies = json!([
        {
            "domain": "evil-phish.example",
            "level": "blocked",
            "note": "Credential harvester",
            "created_at_ts": 100,
            "updated_at_ts": 100
        },
        {
            "domain": "sketchy.example",
            "level": "suspicious",
            "note": "Lookalike",
            "created_at_ts": 100,
            "updated_at_ts": 100
        }
    ]);
    let messages = json!([
        {
            "id": "m-blocked",
            "subject": "Urgent password reset",
            "from": { "name": "IT", "address": "help@sub.evil-phish.example" },
            "security": {
                "risk_level": "high",
                "signals": [
                    { "kind": "domain_policy_blocked", "severity": "high", "detail": "Blocked" }
                ]
            }
        },
        {
            "id": "m-suspicious",
            "subject": "Invoice",
            "from": { "name": "Billing", "address": "pay@sketchy.example" },
            "security": {
                "auth": { "spf": "fail", "dkim": "pass", "dmarc": "none" },
                "risk_level": "caution"
            }
        },
        {
            "id": "m-puny",
            "subject": "Account notice",
            "from": { "name": "Support", "address": "alert@xn--pple-43d.com" }
        }
    ]);

    let report = build_audit_report(&stats, &policies, &messages);
    assert_eq!(report.messages_audited, 3);
    assert_eq!(report.grade, AuditGrade::F);
    assert_eq!(report.high_risk_count, 2);
    assert_eq!(report.medium_risk_count, 2);
    assert!(report.has_high_risk());
    assert_eq!(report.exit_code(false), 0);
    assert_eq!(report.exit_code(true), 1);

    // Ensure domain_policy_blocked from both policy map and signals deduplicates per message
    let blocked_hits = report
        .findings
        .iter()
        .filter(|f| {
            f.message_id.as_deref() == Some("m-blocked") && f.category == "blocked_sender_domain"
        })
        .count();
    assert_eq!(blocked_hits, 1);

    assert!(
        report
            .findings
            .iter()
            .any(|f| f.severity == AuditSeverity::High && f.category == "punycode_homograph")
    );

    let json_text = serde_json::to_string_pretty(&report).expect("audit report serializes");
    let roundtrip: SecurityAuditReport = serde_json::from_str(&json_text).unwrap();
    assert_eq!(roundtrip, report);

    let text = render_audit_text(&report);
    assert!(text.contains("[HIGH] blocked_sender_domain"));
    assert!(text.contains("[MEDIUM] suspicious_sender_domain"));
}

#[test]
fn build_audit_report_single_high_risk_grades_c_or_lower() {
    let stats = json!({});
    let policies = json!([]);
    let messages = json!([
        {
            "id": "m1",
            "subject": "Verify now",
            "from": { "address": "spoof@unknown.example" },
            "security": {
                "auth": { "dmarc": "fail" },
                "risk_level": "high"
            }
        }
    ]);
    let report = build_audit_report(&stats, &policies, &messages);
    assert_eq!(report.high_risk_count, 1);
    assert_eq!(report.grade, AuditGrade::C);
    assert_eq!(report.score, 70);
    assert_eq!(report.exit_code(true), 1);
}

#[test]
fn clap_parses_audit_and_security_subcommands() {
    let audit_args = CliArgs::try_parse_from([
        "plume",
        "--json",
        "audit",
        "--account",
        "work",
        "--limit",
        "50",
        "--top-trackers",
        "12",
        "--format",
        "markdown",
        "--fail-on-high",
    ])
    .expect("plume audit should parse");
    assert!(audit_args.json);
    match audit_args.command {
        CliCommand::Audit {
            account,
            limit,
            top_trackers,
            format,
            fail_on_high,
        } => {
            assert_eq!(account.as_deref(), Some("work"));
            assert_eq!(limit, 50);
            assert_eq!(top_trackers, 12);
            assert_eq!(format, AuditFormat::Markdown);
            assert!(fail_on_high);
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let sec_list = CliArgs::try_parse_from(["plume", "security", "list", "--level", "blocked"])
        .expect("plume security list should parse");
    match sec_list.command {
        CliCommand::Security {
            action: SecurityPolicyAction::List { level },
        } => assert_eq!(level, Some(DomainPolicyLevelArg::Blocked)),
        other => panic!("unexpected command: {other:?}"),
    }

    let sec_set = CliArgs::try_parse_from([
        "plume",
        "security",
        "set",
        "evil.example",
        "--level",
        "suspicious",
        "--note",
        "Phishing lookalike",
    ])
    .expect("plume security set should parse");
    match sec_set.command {
        CliCommand::Security {
            action:
                SecurityPolicyAction::Set {
                    domain,
                    level,
                    note,
                },
        } => {
            assert_eq!(domain, "evil.example");
            assert_eq!(level, DomainPolicyLevelArg::Suspicious);
            assert_eq!(note.as_deref(), Some("Phishing lookalike"));
        }
        other => panic!("unexpected command: {other:?}"),
    }

    let sec_del = CliArgs::try_parse_from(["plume", "security", "delete", "evil.example"])
        .expect("plume security delete should parse");
    match sec_del.command {
        CliCommand::Security {
            action: SecurityPolicyAction::Delete { domain },
        } => assert_eq!(domain, "evil.example"),
        other => panic!("unexpected command: {other:?}"),
    }
}

#[cfg(unix)]
fn short_test_socket_dir() -> (PathBuf, PathBuf) {
    let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
    let dir = std::env::temp_dir().join(format!("pa-{short}"));
    std::fs::create_dir_all(&dir).unwrap();
    let sock = dir.join("s.sock");
    (dir, sock)
}

#[cfg(unix)]
async fn serve_mock_rpc_responses<F>(
    listener: tokio::net::UnixListener,
    count: usize,
    mut handler: F,
) where
    F: FnMut(String, &str, &Value) -> RpcResponse + Send + 'static,
{
    for _ in 0..count {
        let (stream, _) = listener.accept().await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut reader = BufReader::new(r);
        let mut req_line = String::new();
        reader.read_line(&mut req_line).await.unwrap();
        let parsed: RpcRequest = serde_json::from_str(req_line.trim()).unwrap();
        let resp = handler(parsed.id, &parsed.method, &parsed.params);
        let mut out = serde_json::to_string(&resp).unwrap();
        out.push('\n');
        w.write_all(out.as_bytes()).await.unwrap();
        w.flush().await.unwrap();
    }
}

#[cfg(unix)]
async fn serve_mock_rpcs<F>(listener: tokio::net::UnixListener, count: usize, mut handler: F)
where
    F: FnMut(&str, &Value) -> Value + Send + 'static,
{
    serve_mock_rpc_responses(listener, count, move |id, method, params| {
        RpcResponse::ok(id, handler(method, params))
    })
    .await;
}

#[cfg(unix)]
#[tokio::test]
async fn run_audit_with_io_fetches_rpcs_clamps_limit_and_enforces_fail_on_high() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        serve_mock_rpcs(listener, 3, |method, params| match method {
            "security.privacy_stats" => {
                assert_eq!(params["top_limit"], 5);
                json!({
                    "total_trackers_blocked": 4,
                    "messages_scanned": 2,
                    "messages_with_trackers": 1,
                    "top_tracker_hosts": [],
                    "trusted_policy_count": 0,
                    "suspicious_policy_count": 0,
                    "blocked_policy_count": 1
                })
            }
            "security.list_policies" => json!([
                {
                    "domain": "bad.example",
                    "level": "blocked",
                    "note": "Abuse",
                    "created_at_ts": 10,
                    "updated_at_ts": 10
                }
            ]),
            "security.audit_inbox" => {
                assert_eq!(params["account_id"], "work");
                assert_eq!(params["limit"], 500);
                assert_eq!(params["max_findings"], 100);
                json!({
                    "grade": "C",
                    "score": 68,
                    "generated_at_ts": 1767200000,
                    "summary": {
                        "scanned_messages": 12,
                        "high_risk_count": 1,
                        "caution_count": 1,
                        "auth_failure_count": 1,
                        "punycode_count": 0,
                        "blocked_domain_hits": 1,
                        "suspicious_domain_hits": 0,
                        "trackers_blocked": 4
                    },
                    "findings": [
                        {
                            "severity": "high",
                            "category": "dmarc_fail",
                            "message_id": "work:INBOX:9",
                            "subject": "Reset",
                            "sender_addr": "support@bad.example",
                            "domain": "bad.example",
                            "detail": "DMARC authentication failed",
                            "date_ts": 1767199900
                        },
                        {
                            "severity": "medium",
                            "category": "spf_fail",
                            "message_id": "work:INBOX:9",
                            "subject": "Reset",
                            "sender_addr": "support@bad.example",
                            "domain": "bad.example",
                            "detail": "SPF authentication failed",
                            "date_ts": 1767199900
                        },
                        {
                            "severity": "low",
                            "category": "reply_to_mismatch",
                            "message_id": "work:INBOX:9",
                            "subject": "Reset",
                            "sender_addr": "support@bad.example",
                            "domain": "bad.example",
                            "detail": "Reply-To domain 'phish-collect.example' differs from From domain 'bad.example'",
                            "date_ts": 1767199900
                        }
                    ]
                })
            }
            other => panic!("unexpected rpc method: {other}"),
        })
        .await;
    });

    let args = CliArgs {
        json: true,
        socket: Some(sock_path.clone()),
        url: None,
        token_file: None,
        command: CliCommand::Health,
    };

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_audit_with_io(
        &args,
        Some("work"),
        9999,
        5,
        AuditFormat::Text,
        true,
        &mut out,
        &mut err,
    )
    .await;

    assert_eq!(code, 1);
    assert!(err.is_empty());
    let parsed: SecurityAuditReport =
        serde_json::from_slice(&out).expect("stdout must be valid JSON audit report");
    assert_eq!(parsed.grade, AuditGrade::C);
    assert_eq!(parsed.score, 68);
    assert_eq!(parsed.messages_audited, 12);
    assert_eq!(parsed.high_risk_count, 1);
    assert_eq!(parsed.medium_risk_count, 1);
    assert_eq!(parsed.low_risk_count, 1);
    assert_eq!(parsed.policies.blocked, 1);
    assert!(parsed.findings.iter().any(|f| f.category == "dmarc_fail"));
    assert!(parsed.findings.iter().any(|f| f.category == "spf_fail"));
    assert!(
        parsed
            .findings
            .iter()
            .any(|f| f.category == "reply_to_mismatch")
    );

    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[test]
fn merge_daemon_audit_report_surfaces_spf_dkim_dmarc_and_spoofing_findings() {
    let stats = json!({
        "total_trackers_blocked": 14,
        "messages_scanned": 120,
        "messages_with_trackers": 6,
        "top_tracker_hosts": [
            { "host": "pixel.tracker.test", "blocked_count": 10, "message_count": 4 }
        ],
        "trusted_policy_count": 2,
        "suspicious_policy_count": 1,
        "blocked_policy_count": 1
    });
    let policies = json!([
        {
            "domain": "trusted.example",
            "level": "trusted",
            "note": "Partner",
            "created_at_ts": 10,
            "updated_at_ts": 10
        }
    ]);
    let daemon_report = ProtoSecurityAuditReport {
        grade: ProtoSecurityAuditGrade::D,
        score: 50,
        generated_at_ts: 1_700_000_000,
        summary: ProtoSecurityAuditSummary {
            scanned_messages: 42,
            high_risk_count: 1,
            caution_count: 2,
            auth_failure_count: 3,
            punycode_count: 0,
            blocked_domain_hits: 0,
            suspicious_domain_hits: 0,
            trackers_blocked: 14,
        },
        findings: vec![
            ProtoSecurityAuditFinding {
                severity: SecurityAuditSeverity::Medium,
                category: "spf_fail".to_owned(),
                message_id: Some("m-spf".to_owned()),
                subject: Some("Wire update".to_owned()),
                sender_addr: "billing@vendor.example".to_owned(),
                domain: Some("vendor.example".to_owned()),
                detail: "SPF authentication failed".to_owned(),
                date_ts: 100,
            },
            ProtoSecurityAuditFinding {
                severity: SecurityAuditSeverity::Medium,
                category: "dkim_fail".to_owned(),
                message_id: Some("m-spf".to_owned()),
                subject: Some("Wire update".to_owned()),
                sender_addr: "billing@vendor.example".to_owned(),
                domain: Some("vendor.example".to_owned()),
                detail: "DKIM signature verification failed".to_owned(),
                date_ts: 100,
            },
            ProtoSecurityAuditFinding {
                severity: SecurityAuditSeverity::High,
                category: "dmarc_fail".to_owned(),
                message_id: Some("m-dmarc".to_owned()),
                subject: Some("Urgent login".to_owned()),
                sender_addr: "security@spoofed.example".to_owned(),
                domain: Some("spoofed.example".to_owned()),
                detail: "DMARC authentication failed".to_owned(),
                date_ts: 200,
            },
            ProtoSecurityAuditFinding {
                severity: SecurityAuditSeverity::High,
                category: "display_name_spoof".to_owned(),
                message_id: Some("m-spoof".to_owned()),
                subject: Some("CEO Request".to_owned()),
                sender_addr: "attacker@gmail.com".to_owned(),
                domain: Some("gmail.com".to_owned()),
                detail: "Display name mimics executive contact".to_owned(),
                date_ts: 300,
            },
        ],
    };

    let report = build_audit_report_from_daemon(&stats, &policies, &daemon_report);
    assert_eq!(report.messages_audited, 42);
    assert_eq!(report.high_risk_count, 2);
    assert_eq!(report.medium_risk_count, 2);
    assert_eq!(report.low_risk_count, 1);
    assert_eq!(report.grade, AuditGrade::D);
    assert_eq!(report.score, 50);
    assert_eq!(report.policies.trusted, 2);
    assert_eq!(report.policies.total, 4);
    assert_eq!(report.findings[0].severity, AuditSeverity::High);
    assert!(report.findings.iter().any(|f| f.category == "spf_fail"));
    assert!(report.findings.iter().any(|f| f.category == "dkim_fail"));
    assert!(report.findings.iter().any(|f| f.category == "dmarc_fail"));
    assert!(
        report
            .findings
            .iter()
            .any(|f| f.category == "display_name_spoof"
                && f.sender.as_deref() == Some("attacker@gmail.com"))
    );
    assert!(
        report
            .findings
            .iter()
            .any(|f| f.category == "tracker_density")
    );
    assert_eq!(report.exit_code(true), 1);

    let text = render_audit_text(&report);
    assert!(text.contains("[HIGH] dmarc_fail"));
    assert!(text.contains("[MEDIUM] spf_fail"));
}

#[cfg(unix)]
#[tokio::test]
async fn run_audit_with_io_prefers_security_audit_inbox_without_messages_list() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        serve_mock_rpcs(listener, 3, |method, params| match method {
            "security.privacy_stats" => json!({
                "total_trackers_blocked": 2,
                "messages_scanned": 10,
                "messages_with_trackers": 1,
                "top_tracker_hosts": [],
                "trusted_policy_count": 0,
                "suspicious_policy_count": 0,
                "blocked_policy_count": 0
            }),
            "security.list_policies" => json!([]),
            "security.audit_inbox" => {
                assert_eq!(params["account_id"], "work");
                assert_eq!(params["limit"], 500);
                assert_eq!(params["max_findings"], 100);
                json!({
                    "grade": "B",
                    "score": 80,
                    "generated_at_ts": 1_700_000_000,
                    "summary": {
                        "scanned_messages": 10,
                        "high_risk_count": 1,
                        "caution_count": 1,
                        "auth_failure_count": 2,
                        "punycode_count": 0,
                        "blocked_domain_hits": 0,
                        "suspicious_domain_hits": 0,
                        "trackers_blocked": 2
                    },
                    "findings": [
                        {
                            "severity": "high",
                            "category": "dmarc_fail",
                            "message_id": "work:INBOX:1",
                            "subject": "Account suspended",
                            "sender_addr": "phish@evil.example",
                            "domain": "evil.example",
                            "detail": "DMARC authentication failed",
                            "date_ts": 500
                        },
                        {
                            "severity": "medium",
                            "category": "spf_fail",
                            "message_id": "work:INBOX:2",
                            "subject": "Receipt",
                            "sender_addr": "mail@partner.example",
                            "domain": "partner.example",
                            "detail": "SPF authentication failed",
                            "date_ts": 400
                        }
                    ]
                })
            }
            "messages.list" => {
                panic!("messages.list must not be called when security.audit_inbox succeeds")
            }
            other => panic!("unexpected rpc method: {other}"),
        })
        .await;
    });

    let args = CliArgs {
        json: true,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Health,
    };

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_audit_with_io(
        &args,
        Some("work"),
        999,
        5,
        AuditFormat::Text,
        true,
        &mut out,
        &mut err,
    )
    .await;

    assert_eq!(code, 1);
    assert!(err.is_empty());
    let report: SecurityAuditReport = serde_json::from_slice(&out).unwrap();
    assert_eq!(report.messages_audited, 10);
    assert_eq!(report.high_risk_count, 1);
    assert_eq!(report.medium_risk_count, 1);
    assert!(report.findings.iter().any(|f| f.category == "dmarc_fail"));
    assert!(report.findings.iter().any(|f| f.category == "spf_fail"));

    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}

#[cfg(unix)]
#[tokio::test]
async fn run_audit_with_io_falls_back_on_unknown_method_and_surfaces_auth_errors() {
    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        serve_mock_rpc_responses(listener, 4, |id, method, _params| match method {
            "security.privacy_stats" => RpcResponse::ok(id, json!({})),
            "security.list_policies" => RpcResponse::ok(id, json!([])),
            "security.audit_inbox" => {
                RpcResponse::err(id, ERR_INTERNAL, "unknown method: security.audit_inbox")
            }
            "messages.list" => RpcResponse::ok(
                id,
                json!([
                    {
                        "id": "m1",
                        "subject": "Notice",
                        "from": { "address": "alert@xn--pple-43d.com" }
                    }
                ]),
            ),
            other => panic!("unexpected rpc method: {other}"),
        })
        .await;
    });

    let args = CliArgs {
        json: true,
        socket: Some(sock_path.clone()),
        url: None,
        token_file: None,
        command: CliCommand::Health,
    };

    let mut out = Vec::new();
    let mut err = Vec::new();
    let code = run_audit_with_io(
        &args,
        None,
        20,
        5,
        AuditFormat::Text,
        true,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(code, 1);
    let report: SecurityAuditReport = serde_json::from_slice(&out).unwrap();
    assert!(
        report
            .findings
            .iter()
            .any(|f| f.category == "punycode_homograph")
    );
    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);

    // Non-unsupported RPC errors (e.g. ERR_AUTH) must NOT silently fall back to messages.list.
    let (tmp_dir2, sock_path2) = short_test_socket_dir();
    let listener2 = tokio::net::UnixListener::bind(&sock_path2).unwrap();
    let server2 = tokio::spawn(async move {
        serve_mock_rpc_responses(listener2, 3, |id, method, _params| match method {
            "security.privacy_stats" => RpcResponse::ok(id, json!({})),
            "security.list_policies" => RpcResponse::ok(id, json!([])),
            "security.audit_inbox" => RpcResponse::err(id, ERR_AUTH, "token expired"),
            "messages.list" => panic!("must not fall back on auth errors"),
            other => panic!("unexpected rpc method: {other}"),
        })
        .await;
    });

    let auth_args = CliArgs {
        socket: Some(sock_path2),
        ..args
    };
    out.clear();
    err.clear();
    let auth_code = run_audit_with_io(
        &auth_args,
        None,
        20,
        5,
        AuditFormat::Text,
        false,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(auth_code, ExitCode::Auth as i32);
    server2.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir2);

    // ERR_METHOD_NOT_FOUND must also fall back to messages.list.
    let (tmp_dir3, sock_path3) = short_test_socket_dir();
    let listener3 = tokio::net::UnixListener::bind(&sock_path3).unwrap();
    let server3 = tokio::spawn(async move {
        serve_mock_rpc_responses(listener3, 4, |id, method, _params| match method {
            "security.privacy_stats" => RpcResponse::ok(id, json!({})),
            "security.list_policies" => RpcResponse::ok(id, json!([])),
            "security.audit_inbox" => {
                RpcResponse::err(id, ERR_METHOD_NOT_FOUND, "method not found")
            }
            "messages.list" => RpcResponse::ok(
                id,
                json!([
                    {
                        "id": "m2",
                        "subject": "Alert",
                        "from": { "address": "alert@xn--pple-43d.com" }
                    }
                ]),
            ),
            other => panic!("unexpected rpc method: {other}"),
        })
        .await;
    });

    let fallback_args = CliArgs {
        socket: Some(sock_path3),
        ..auth_args
    };
    out.clear();
    err.clear();
    let fallback_code = run_audit_with_io(
        &fallback_args,
        None,
        20,
        5,
        AuditFormat::Text,
        true,
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(fallback_code, 1);
    let fallback_report: SecurityAuditReport = serde_json::from_slice(&out).unwrap();
    assert!(
        fallback_report
            .findings
            .iter()
            .any(|f| f.category == "punycode_homograph")
    );
    server3.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir3);
}

#[cfg(unix)]
#[tokio::test]
async fn run_security_policy_with_io_validates_and_dispatches_list_set_delete() {
    let args = CliArgs {
        json: false,
        socket: None,
        url: None,
        token_file: None,
        command: CliCommand::Health,
    };
    let mut out = Vec::new();
    let mut err = Vec::new();
    let bad_code = run_security_policy_with_io(
        &args,
        &SecurityPolicyAction::Set {
            domain: "https://bad.example/path".to_owned(),
            level: DomainPolicyLevelArg::Blocked,
            note: None,
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(bad_code, ExitCode::Usage as i32);
    assert!(!err.is_empty());

    let (tmp_dir, sock_path) = short_test_socket_dir();
    let listener = tokio::net::UnixListener::bind(&sock_path).unwrap();

    let server = tokio::spawn(async move {
        serve_mock_rpcs(listener, 3, |method, params| match method {
            "security.upsert_policy" => {
                assert_eq!(params["domain"], "partner.co.uk");
                assert_eq!(params["level"], "trusted");
                assert_eq!(params["note"], "Verified partner");
                json!({
                    "domain": "partner.co.uk",
                    "level": "trusted",
                    "note": "Verified partner",
                    "created_at_ts": 100,
                    "updated_at_ts": 100
                })
            }
            "security.list_policies" => {
                assert_eq!(params["level"], "trusted");
                json!([
                    {
                        "domain": "partner.co.uk",
                        "level": "trusted",
                        "note": "Verified partner",
                        "created_at_ts": 100,
                        "updated_at_ts": 100
                    }
                ])
            }
            "security.delete_policy" => {
                assert_eq!(params["domain"], "partner.co.uk");
                json!({ "deleted": true })
            }
            other => panic!("unexpected rpc method: {other}"),
        })
        .await;
    });

    let rpc_args = CliArgs {
        json: false,
        socket: Some(sock_path),
        url: None,
        token_file: None,
        command: CliCommand::Health,
    };

    out.clear();
    err.clear();
    let set_code = run_security_policy_with_io(
        &rpc_args,
        &SecurityPolicyAction::Set {
            domain: "ops@PARTNER.CO.UK.".to_owned(),
            level: DomainPolicyLevelArg::Trusted,
            note: Some("Verified partner".to_owned()),
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(set_code, 0);
    assert!(String::from_utf8_lossy(&out).contains("partner.co.uk -> trusted"));

    out.clear();
    let list_code = run_security_policy_with_io(
        &rpc_args,
        &SecurityPolicyAction::List {
            level: Some(DomainPolicyLevelArg::Trusted),
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(list_code, 0);
    assert!(String::from_utf8_lossy(&out).contains("partner.co.uk\t[trusted]\tVerified partner"));

    out.clear();
    let del_code = run_security_policy_with_io(
        &rpc_args,
        &SecurityPolicyAction::Delete {
            domain: "PARTNER.CO.UK".to_owned(),
        },
        &mut out,
        &mut err,
    )
    .await;
    assert_eq!(del_code, 0);
    assert!(String::from_utf8_lossy(&out).contains("Deleted policy for partner.co.uk"));

    server.await.unwrap();
    let _ = std::fs::remove_dir_all(&tmp_dir);
}
