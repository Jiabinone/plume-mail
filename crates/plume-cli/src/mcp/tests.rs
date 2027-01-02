use super::*;
use crate::commands::McpClientTarget;
use crate::mcp::config::{McpConfigOptions, render_client_config};
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, MIN_SEND_UNDO_SECS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::future::Future;
use std::path::PathBuf;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct MockRpcBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<std::collections::HashMap<String, Value>>>,
}

impl MockRpcBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for MockRpcBackend {
    fn call<'a>(
        &'a self,
        req: &'a RpcRequest,
    ) -> Pin<Box<dyn Future<Output = Result<Value, String>> + 'a>> {
        let method = req.method.clone();
        let params = req.params.clone();
        self.calls.lock().unwrap().push((method.clone(), params));
        let canned = self.canned.lock().unwrap().get(&method).cloned();
        Box::pin(
            async move { Ok(canned.unwrap_or_else(|| json!({ "ok": true, "method": method }))) },
        )
    }
}

#[tokio::test]
async fn initialize_ping_and_notification_handshake() {
    let backend = MockRpcBackend::default();
    let cfg = McpServerConfig::default();

    let init_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05"}}"#,
        &cfg,
        &backend,
    )
    .await
    .expect("initialize must respond");
    assert_eq!(init_resp["id"], 1);
    assert_eq!(init_resp["result"]["protocolVersion"], "2024-11-05");
    assert_eq!(init_resp["result"]["serverInfo"]["name"], "plume-mail");
    assert!(init_resp["result"]["capabilities"]["tools"].is_object());
    assert!(init_resp["result"]["capabilities"]["resources"].is_object());

    // Notification must produce no response
    let notif = handle_line(
        r#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
        &cfg,
        &backend,
    )
    .await;
    assert!(notif.is_none());

    // Ping responds with empty object
    let ping = handle_line(
        r#"{"jsonrpc":"2.0","id":"p1","method":"ping"}"#,
        &cfg,
        &backend,
    )
    .await
    .expect("ping must respond");
    assert_eq!(ping["id"], "p1");
    assert_eq!(ping["result"], json!({}));
}

#[tokio::test]
async fn tools_list_filters_strictly_by_permission_tier() {
    let backend = MockRpcBackend::default();

    // Tier 0 (default read-only)
    let ro_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#,
        &McpServerConfig::default(),
        &backend,
    )
    .await
    .unwrap();
    let ro_names: Vec<&str> = ro_resp["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|t| t["name"].as_str())
        .collect();
    assert_eq!(ro_names.len(), 66);
    assert!(ro_names.contains(&"plume_status"));
    assert!(ro_names.contains(&"plume_list_accounts"));
    assert!(ro_names.contains(&"plume_read_message"));
    assert!(ro_names.contains(&"plume_list_otps"));
    assert!(ro_names.contains(&"plume_sender_profile"));
    assert!(ro_names.contains(&"plume_list_outbox"));
    assert!(ro_names.contains(&"plume_list_rules"));
    assert!(ro_names.contains(&"plume_list_saved_searches"));
    assert!(ro_names.contains(&"plume_storage_stats"));
    assert!(ro_names.contains(&"plume_ask_inbox"));
    assert!(ro_names.contains(&"plume_list_screener_pending"));
    assert!(ro_names.contains(&"plume_list_subscriptions"));
    assert!(ro_names.contains(&"plume_sync_health"));
    assert!(ro_names.contains(&"plume_inbox_insights"));
    assert!(ro_names.contains(&"plume_list_rule_audit_log"));
    assert!(ro_names.contains(&"plume_preview_rule"));
    assert!(ro_names.contains(&"plume_list_screener_decisions"));
    assert!(ro_names.contains(&"plume_search_index_health"));
    assert!(ro_names.contains(&"plume_list_trusted_senders"));
    assert!(ro_names.contains(&"plume_list_sender_prefs"));
    assert!(ro_names.contains(&"plume_get_sender_pref"));
    assert!(!ro_names.contains(&"plume_flag_message"));
    assert!(!ro_names.contains(&"plume_decide_screener"));
    assert!(!ro_names.contains(&"plume_archive_subscription"));
    assert!(!ro_names.contains(&"plume_maintain_search_index"));
    assert!(!ro_names.contains(&"plume_trust_sender"));
    assert!(!ro_names.contains(&"plume_untrust_sender"));
    assert!(!ro_names.contains(&"plume_upsert_sender_pref"));
    assert!(!ro_names.contains(&"plume_send_message"));

    // Tier 1 (+ triage)
    let triage_cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };
    let triage_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#,
        &triage_cfg,
        &backend,
    )
    .await
    .unwrap();
    let triage_names: Vec<&str> = triage_resp["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|t| t["name"].as_str())
        .collect();
    assert_eq!(triage_names.len(), 114);
    assert!(triage_names.contains(&"plume_flag_message"));
    assert!(triage_names.contains(&"plume_move_message"));
    assert!(triage_names.contains(&"plume_snooze_message"));
    assert!(triage_names.contains(&"plume_followup_message"));
    assert!(triage_names.contains(&"plume_set_sender_vip"));
    assert!(triage_names.contains(&"plume_mute_thread"));
    assert!(triage_names.contains(&"plume_cancel_outbox"));
    assert!(triage_names.contains(&"plume_decide_screener"));
    assert!(triage_names.contains(&"plume_archive_subscription"));
    assert!(triage_names.contains(&"plume_clear_rule_audit_log"));
    assert!(triage_names.contains(&"plume_set_message_category"));
    assert!(triage_names.contains(&"plume_sync_account"));
    assert!(triage_names.contains(&"plume_upsert_rule"));
    assert!(triage_names.contains(&"plume_delete_rule"));
    assert!(triage_names.contains(&"plume_reset_screener"));
    assert!(triage_names.contains(&"plume_reset_sender_prefs"));
    assert!(triage_names.contains(&"plume_maintain_search_index"));
    assert!(triage_names.contains(&"plume_trust_sender"));
    assert!(triage_names.contains(&"plume_untrust_sender"));
    assert!(triage_names.contains(&"plume_upsert_sender_pref"));
    assert!(!triage_names.contains(&"plume_send_message"));
    assert!(!triage_names.contains(&"plume_unsubscribe_sender"));

    // Tier 2 (+ send)
    let full_cfg = McpServerConfig {
        allow_triage: true,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };
    let full_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#,
        &full_cfg,
        &backend,
    )
    .await
    .unwrap();
    let full_names: Vec<&str> = full_resp["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|t| t["name"].as_str())
        .collect();
    assert_eq!(full_names.len(), 119);
    let unique_full: std::collections::HashSet<&str> = full_names.iter().copied().collect();
    assert_eq!(
        unique_full.len(),
        full_names.len(),
        "duplicate tool names in tools/list"
    );
    assert!(full_names.contains(&"plume_send_message"));
    assert!(full_names.contains(&"plume_cancel_outbox"));
    assert!(full_names.contains(&"plume_unsubscribe_sender"));
}

#[tokio::test]
async fn permission_denied_blocks_triage_and_send_without_calling_backend() {
    let backend = MockRpcBackend::default();
    let ro_cfg = McpServerConfig::default();

    for triage_tool in [
        "plume_flag_message",
        "plume_move_message",
        "plume_snooze_message",
        "plume_followup_message",
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 10,
            "method": "tools/call",
            "params": { "name": triage_tool, "arguments": { "message_id": "m1" } }
        });
        let resp = handle_line(&req.to_string(), &ro_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("--allow-triage"), "unexpected error: {text}");
    }

    let send_req = json!({
        "jsonrpc": "2.0",
        "id": 11,
        "method": "tools/call",
        "params": {
            "name": "plume_send_message",
            "arguments": {
                "account": "work",
                "idempotency_key": "k1",
                "to": ["bob@example.com"],
                "subject": "Hi",
                "body": "Hello"
            }
        }
    });
    let resp = handle_line(&send_req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], true);
    let text = resp["result"]["content"][0]["text"].as_str().unwrap();
    assert!(text.contains("--allow-send"), "unexpected error: {text}");
    assert!(
        backend.recorded_calls().is_empty(),
        "denied tool calls must never reach daemon backend"
    );
}

#[tokio::test]
async fn read_message_blocks_remote_images_and_truncates_unicode_body() {
    let long_zh = "你好世界".repeat(30); // 120 chars
    let backend = MockRpcBackend::default().with_response(
        "messages.read",
        json!({
            "id": "m42",
            "subject": "Unicode Test",
            "text_body": long_zh
        }),
    );
    let cfg = McpServerConfig {
        allow_triage: false,
        allow_send: false,
        max_body_chars: 20,
    };

    let req = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": {
            "name": "plume_read_message",
            "arguments": { "message_id": "m42", "max_body_chars": 999 }
        }
    });
    let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
    assert_eq!(resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 1);
    assert_eq!(calls[0].0, "messages.read");
    assert_eq!(calls[0].1["allow_remote"], false);

    let payload: Value =
        serde_json::from_str(resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(payload["body_truncated"], true);
    let body = payload["text_body"].as_str().unwrap();
    assert!(body.ends_with("... [truncated]"));
    assert!(body.starts_with(&"你好世界".repeat(5)));
}

#[tokio::test]
async fn read_message_truncates_oversized_sanitized_html() {
    let oversized_html = format!("<div class=\"mail\">{}</div>", "正文内容".repeat(40));
    let backend = MockRpcBackend::default().with_response(
        "messages.read",
        json!({
            "id": "m43",
            "subject": "Sanitized HTML Cap",
            "text_body": "short text",
            "sanitized_html": oversized_html
        }),
    );
    let cfg = McpServerConfig {
        allow_triage: false,
        allow_send: false,
        max_body_chars: 24,
    };

    let req = json!({
        "jsonrpc": "2.0",
        "id": 22,
        "method": "tools/call",
        "params": {
            "name": "plume_read_message",
            "arguments": { "message_id": "m43", "max_body_chars": 24 }
        }
    });
    let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
    assert_eq!(resp["result"]["isError"], false);

    let payload: Value =
        serde_json::from_str(resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(payload["body_truncated"], true);
    assert_eq!(payload["text_body"], "short text");

    let sanitized = payload["sanitized_html"].as_str().unwrap();
    let expected_prefix: String = oversized_html.chars().take(24).collect();
    assert_eq!(sanitized, format!("{expected_prefix}\n... [truncated]"));
}

#[tokio::test]
async fn list_messages_clamps_limit_to_50() {
    let backend = MockRpcBackend::default();
    let cfg = McpServerConfig::default();

    let req = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": {
            "name": "plume_list_messages",
            "arguments": { "limit": 500, "unread": true }
        }
    });
    let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
    assert_eq!(resp["result"]["isError"], false);
    let calls = backend.recorded_calls();
    assert_eq!(calls[0].0, "messages.list");
    assert_eq!(calls[0].1["limit"], 50);
    assert_eq!(calls[0].1["unread_only"], true);
    assert_eq!(calls[0].1["smart_folder"], "unified_inbox");
}

#[tokio::test]
async fn send_message_enforces_idempotency_recipients_and_min_undo_window() {
    let backend = MockRpcBackend::default();
    let cfg = McpServerConfig {
        allow_triage: false,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    // Missing/empty idempotency key
    let bad_idem = json!({
        "jsonrpc": "2.0",
        "id": 30,
        "method": "tools/call",
        "params": {
            "name": "plume_send_message",
            "arguments": {
                "account": "work",
                "idempotency_key": "   ",
                "to": ["bob@example.com"],
                "subject": "Hi",
                "body": "Hello"
            }
        }
    });
    let resp = handle_line(&bad_idem.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], true);

    // Empty recipients
    let bad_to = json!({
        "jsonrpc": "2.0",
        "id": 31,
        "method": "tools/call",
        "params": {
            "name": "plume_send_message",
            "arguments": {
                "account": "work",
                "idempotency_key": "req-1",
                "to": [],
                "subject": "Hi",
                "body": "Hello"
            }
        }
    });
    let resp = handle_line(&bad_to.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], true);

    // undo_secs < 5 rejected
    let bad_undo = json!({
        "jsonrpc": "2.0",
        "id": 32,
        "method": "tools/call",
        "params": {
            "name": "plume_send_message",
            "arguments": {
                "account": "work",
                "idempotency_key": "req-2",
                "to": ["bob@example.com"],
                "subject": "Hi",
                "body": "Hello",
                "undo_secs": 3
            }
        }
    });
    let resp = handle_line(&bad_undo.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], true);
    let err_text = resp["result"]["content"][0]["text"].as_str().unwrap();
    assert!(err_text.contains("undo_secs"));
    assert!(backend.recorded_calls().is_empty());

    // Valid send without explicit undo_secs defaults to MIN_SEND_UNDO_SECS (5)
    let ok_send = json!({
        "jsonrpc": "2.0",
        "id": 33,
        "method": "tools/call",
        "params": {
            "name": "plume_send_message",
            "arguments": {
                "account": "work",
                "idempotency_key": "req-3",
                "to": ["bob@example.com"],
                "subject": "Quarterly Update",
                "body": "Attached summary."
            }
        }
    });
    let resp = handle_line(&ok_send.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], false);
    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 1);
    assert_eq!(calls[0].0, "send.enqueue");
    assert_eq!(calls[0].1["idempotency_key"], "req-3");
    assert_eq!(calls[0].1["undo_window_secs"], MIN_SEND_UNDO_SECS);
}

#[tokio::test]
async fn resources_list_and_read_work_and_reject_unknown_uri() {
    let backend = MockRpcBackend::default()
        .with_response("status", json!({ "running": true, "unread": 4 }))
        .with_response("otp.list", json!([{ "code": "482910" }]));
    let cfg = McpServerConfig::default();

    let list = handle_line(
        r#"{"jsonrpc":"2.0","id":40,"method":"resources/list"}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    let uris: Vec<&str> = list["result"]["resources"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|r| r["uri"].as_str())
        .collect();
    assert_eq!(
        uris,
        vec![
            "plume://status",
            "plume://inbox/recent",
            "plume://otps/recent",
            "plume://labels",
            "plume://briefing/daily",
            "plume://screener/pending",
            "plume://subscriptions",
            "plume://sync/health",
            "plume://ai/telemetry",
            "plume://ai/glossary",
            "plume://ai/translation-memory",
            "plume://ai/autopilot-status",
            "plume://security/audit",
            "plume://security/policies",
            "plume://tempmail/aliases",
            "plume://outbox/scheduled",
            "plume://attachments/receipts",
            "plume://outbox",
            "plume://rules",
            "plume://storage/stats",
            "plume://automation/rules",
            "plume://automation/retention",
            "plume://sync/offline-queue",
            "plume://automation/recurring",
            "plume://accounts/ooo",
            "plume://storage/duplicates",
            "plume://threads/muted",
            "plume://rules/audit-log",
            "plume://rules/hit-stats",
            "plume://templates",
            "plume://screener/decisions",
            "plume://search/index-health",
            "plume://privacy/trusted-senders",
            "plume://sync/activity"
        ]
    );

    let read_status = handle_line(
        r#"{"jsonrpc":"2.0","id":41,"method":"resources/read","params":{"uri":"plume://status"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(
        read_status["result"]["contents"][0]["uri"],
        "plume://status"
    );
    assert_eq!(
        read_status["result"]["contents"][0]["mimeType"],
        "application/json"
    );

    let unknown = handle_line(
        r#"{"jsonrpc":"2.0","id":42,"method":"resources/read","params":{"uri":"plume://secrets/vault"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(unknown["error"]["code"], -32602);
}

#[tokio::test]
async fn serve_stdio_handles_session_and_jsonrpc_errors() {
    let backend = MockRpcBackend::default();
    let cfg = McpServerConfig::default();
    let input = concat!(
        "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"ping\"}\n",
        "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n",
        "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"unknown/method\"}\n",
        "{invalid json\n"
    );
    let mut output = Vec::new();
    serve_stdio(input.as_bytes(), &mut output, &cfg, &backend)
        .await
        .unwrap();

    let out_str = String::from_utf8(output).unwrap();
    let lines: Vec<Value> = out_str
        .lines()
        .map(|l| serde_json::from_str(l).unwrap())
        .collect();
    assert_eq!(lines.len(), 3);
    assert_eq!(lines[0]["id"], 1);
    assert_eq!(lines[0]["result"], json!({}));
    assert_eq!(lines[1]["id"], 2);
    assert_eq!(lines[1]["error"]["code"], -32601);
    assert_eq!(lines[2]["id"], Value::Null);
    assert_eq!(lines[2]["error"]["code"], -32700);
}

#[test]
fn print_config_generates_valid_mcp_servers_json() {
    let local_opts = McpConfigOptions {
        executable: "/usr/local/bin/plume".to_owned(),
        socket: Some(PathBuf::from("/tmp/plume.sock")),
        url: None,
        token_file: None,
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };
    let claude = render_client_config(McpClientTarget::Claude, &local_opts);
    assert_eq!(
        claude["mcpServers"]["plume-mail"]["command"],
        "/usr/local/bin/plume"
    );
    assert_eq!(
        claude["mcpServers"]["plume-mail"]["args"],
        json!(["--socket", "/tmp/plume.sock", "mcp", "--allow-triage"])
    );

    let remote_opts = McpConfigOptions {
        executable: "/opt/plume/plume".to_owned(),
        socket: None,
        url: Some("https://mail.example.com".to_owned()),
        token_file: Some(PathBuf::from("/etc/plume/api.token")),
        allow_triage: true,
        allow_send: true,
        max_body_chars: 4000,
    };
    let generic = render_client_config(McpClientTarget::Generic, &remote_opts);
    assert_eq!(generic["mcpServers"]["plume-mail"]["type"], "stdio");
    assert_eq!(
        generic["mcpServers"]["plume-mail"]["args"],
        json!([
            "--url",
            "https://mail.example.com",
            "--token-file",
            "/etc/plume/api.token",
            "mcp",
            "--allow-triage",
            "--allow-send",
            "--max-body-chars",
            "4000"
        ])
    );
}

#[tokio::test]
async fn mcp_inbox_ops_permission_gating_and_dispatch() {
    let backend = MockRpcBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (id, tool, args) in [
        (
            100,
            "plume_decide_screener",
            json!({ "sender_addr": "new@example.com", "decision": "inbox" }),
        ),
        (
            101,
            "plume_archive_subscription",
            json!({ "sender_addr": "digest@example.com" }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &ro_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("--allow-triage"), "unexpected error: {text}");
    }
    assert!(
        backend.recorded_calls().is_empty(),
        "denied inbox-ops triage calls must never reach daemon backend"
    );

    let triage_cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    let decide_req = json!({
        "jsonrpc": "2.0",
        "id": 102,
        "method": "tools/call",
        "params": {
            "name": "plume_decide_screener",
            "arguments": {
                "sender_addr": "new@example.com",
                "display_name": "New Sender",
                "decision": "feed"
            }
        }
    });
    let decide_resp = handle_line(&decide_req.to_string(), &triage_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(decide_resp["result"]["isError"], false);

    let arch_req = json!({
        "jsonrpc": "2.0",
        "id": 103,
        "method": "tools/call",
        "params": {
            "name": "plume_archive_subscription",
            "arguments": { "sender_addr": "digest@example.com" }
        }
    });
    let arch_resp = handle_line(&arch_req.to_string(), &triage_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(arch_resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(
        calls[0],
        (
            "screener.decide".to_owned(),
            json!({
                "sender_address": "new@example.com",
                "display_name": "New Sender",
                "decision": "approved_feed"
            })
        )
    );
    assert_eq!(
        calls[1],
        (
            "subscriptions.archive_sender".to_owned(),
            json!({ "sender_addr": "digest@example.com" })
        )
    );
}

#[tokio::test]
async fn mcp_inbox_ops_resources_read_dispatch() {
    let backend = MockRpcBackend::default()
        .with_response(
            "screener.list_pending",
            json!({
                "candidates": [{ "sender_address": "first@example.com" }],
                "summary": { "pending_count": 1 }
            }),
        )
        .with_response(
            "subscriptions.list",
            json!([{ "sender_addr": "news@example.com", "total_count": 4 }]),
        )
        .with_response(
            "sync.health",
            json!({ "accounts": [{ "account_id": "work", "state": "healthy" }] }),
        )
        .with_response(
            "offline_queue.list",
            json!({ "pending_count": 2, "failed_count": 0, "total_count": 2, "items": [] }),
        );
    let cfg = McpServerConfig::default();

    for (id, uri) in [
        (110, "plume://screener/pending"),
        (111, "plume://subscriptions"),
        (112, "plume://sync/health"),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "resources/read",
            "params": { "uri": uri }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert!(
            resp.get("error").is_none(),
            "unexpected error for {uri}: {resp}"
        );
        let content = &resp["result"]["contents"][0];
        assert_eq!(content["uri"], uri);
        assert_eq!(content["mimeType"], "application/json");
        let parsed: Value = serde_json::from_str(content["text"].as_str().unwrap()).unwrap();
        match uri {
            "plume://screener/pending" => {
                assert_eq!(
                    parsed["candidates"][0]["sender_address"],
                    "first@example.com"
                );
            }
            "plume://subscriptions" => {
                assert_eq!(parsed[0]["sender_addr"], "news@example.com");
            }
            "plume://sync/health" => {
                assert_eq!(parsed["sync_health"]["accounts"][0]["account_id"], "work");
                assert_eq!(parsed["offline_queue"]["pending_count"], 2);
            }
            _ => unreachable!(),
        }
    }

    let calls = backend.recorded_calls();
    assert_eq!(
        calls,
        vec![
            ("screener.list_pending".to_owned(), json!({ "limit": 50 })),
            ("subscriptions.list".to_owned(), json!({})),
            ("sync.health".to_owned(), json!({})),
            ("offline_queue.list".to_owned(), json!({})),
        ]
    );
}
