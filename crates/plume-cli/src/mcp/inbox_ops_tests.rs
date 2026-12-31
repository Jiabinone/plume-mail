use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct InboxOpsMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl InboxOpsMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for InboxOpsMockBackend {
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
async fn inbox_ops_tools_list_respects_permission_tiers() {
    let backend = InboxOpsMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    let ro_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#,
        &ro_cfg,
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

    for expected in [
        "plume_ask_inbox",
        "plume_list_screener_pending",
        "plume_list_subscriptions",
        "plume_sync_health",
        "plume_inbox_insights",
    ] {
        assert!(
            ro_names.contains(&expected),
            "missing readonly tool {expected}"
        );
    }
    assert!(!ro_names.contains(&"plume_decide_screener"));
    assert!(!ro_names.contains(&"plume_archive_subscription"));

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
    assert!(triage_names.contains(&"plume_decide_screener"));
    assert!(triage_names.contains(&"plume_archive_subscription"));
}

#[tokio::test]
async fn triage_inbox_ops_tools_rejected_when_allow_triage_is_false() {
    let backend = InboxOpsMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (tool, args) in [
        (
            "plume_decide_screener",
            json!({ "sender_addr": "new@example.com", "decision": "inbox" }),
        ),
        (
            "plume_archive_subscription",
            json!({ "sender_addr": "digest@example.com" }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 10,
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
        "denied triage tools must never reach RPC backend"
    );
}

#[tokio::test]
async fn ask_inbox_validates_question_and_clamps_window_hours() {
    let backend = InboxOpsMockBackend::default().with_response(
        "ai.ask_inbox",
        json!({
            "answer": "Stripe sent invoice INV-42.",
            "citations": [],
            "retrieved_count": 1
        }),
    );
    let cfg = McpServerConfig::default();

    // Empty question rejected before backend call
    let bad_req = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": { "name": "plume_ask_inbox", "arguments": { "question": "   " } }
    });
    let bad_resp = handle_line(&bad_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_resp["result"]["isError"], true);
    assert!(backend.recorded_calls().is_empty());

    // Valid ask passes through 2000 within 1..=8760 and maps output_language -> locale
    let ok_req = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": {
            "name": "plume_ask_inbox",
            "arguments": {
                "question": "Where is my Stripe invoice?",
                "account_id": "work",
                "window_hours": 2000,
                "output_language": "zh-Hans"
            }
        }
    });
    let ok_resp = handle_line(&ok_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(ok_resp["result"]["isError"], false);

    // Upper clamp check (20_000 -> 8760)
    let high_req = json!({
        "jsonrpc": "2.0",
        "id": 215,
        "method": "tools/call",
        "params": {
            "name": "plume_ask_inbox",
            "arguments": {
                "question": "Annual tax receipts?",
                "window_hours": 20_000
            }
        }
    });
    let high_resp = handle_line(&high_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(high_resp["result"]["isError"], false);

    // Lower clamp check (0 -> 1)
    let low_req = json!({
        "jsonrpc": "2.0",
        "id": 22,
        "method": "tools/call",
        "params": {
            "name": "plume_ask_inbox",
            "arguments": {
                "question": "Recent alerts?",
                "window_hours": 0
            }
        }
    });
    let low_resp = handle_line(&low_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(low_resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 3);
    assert_eq!(calls[0].0, "ai.ask_inbox");
    assert_eq!(calls[0].1["question"], "Where is my Stripe invoice?");
    assert_eq!(calls[0].1["account_id"], "work");
    assert_eq!(calls[0].1["window_hours"], 2000);
    assert_eq!(calls[0].1["locale"], "zh-Hans");
    assert_eq!(calls[1].1["window_hours"], 8760);
    assert_eq!(calls[2].1["window_hours"], 1);
}

#[tokio::test]
async fn ask_inbox_schema_exposes_and_forwards_sender_vip_and_attachment_filters() {
    let backend = InboxOpsMockBackend::default().with_response(
        "ai.ask_inbox",
        json!({
            "answer": "Filtered result.",
            "citations": [],
            "retrieved_count": 1
        }),
    );
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":23,"method":"tools/list"}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    let ask_tool = list_resp["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .find(|t| t["name"] == "plume_ask_inbox")
        .expect("plume_ask_inbox must be listed");
    let props = &ask_tool["inputSchema"]["properties"];
    assert_eq!(props["window_hours"]["minimum"], 1);
    assert_eq!(props["window_hours"]["maximum"], 8760);
    assert_eq!(props["sender"]["type"], "string");
    assert_eq!(props["vip_only"]["type"], "boolean");
    assert_eq!(props["has_attachment"]["type"], "boolean");

    // Non-boolean vip_only rejected before backend call
    let bad_vip = json!({
        "jsonrpc": "2.0",
        "id": 24,
        "method": "tools/call",
        "params": {
            "name": "plume_ask_inbox",
            "arguments": { "question": "invoices", "vip_only": "yes" }
        }
    });
    assert_eq!(
        handle_line(&bad_vip.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        true
    );
    assert!(backend.recorded_calls().is_empty());

    // Valid call forwards trimmed sender, vip_only, has_attachment, and clamped window_hours
    let ok_req = json!({
        "jsonrpc": "2.0",
        "id": 25,
        "method": "tools/call",
        "params": {
            "name": "plume_ask_inbox",
            "arguments": {
                "question": "invoices",
                "window_hours": 48,
                "sender": "  alice@acme.com ",
                "vip_only": true,
                "has_attachment": true
            }
        }
    });
    let ok_resp = handle_line(&ok_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(ok_resp["result"]["isError"], false);

    // Blank sender is omitted cleanly
    let blank_sender_req = json!({
        "jsonrpc": "2.0",
        "id": 26,
        "method": "tools/call",
        "params": {
            "name": "plume_ask_inbox",
            "arguments": {
                "question": "invoices",
                "sender": "   ",
                "vip_only": false
            }
        }
    });
    assert_eq!(
        handle_line(&blank_sender_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(calls[0].0, "ai.ask_inbox");
    assert_eq!(calls[0].1["window_hours"], 48);
    assert_eq!(calls[0].1["sender"], "alice@acme.com");
    assert_eq!(calls[0].1["vip_only"], true);
    assert_eq!(calls[0].1["has_attachment"], true);
    assert!(calls[1].1.get("sender").is_none());
    assert_eq!(calls[1].1["vip_only"], false);
}

#[tokio::test]
async fn readonly_screener_subscriptions_sync_and_insights_dispatch_and_clamp() {
    let subs: Vec<Value> = (0..60)
        .map(|i| json!({ "sender_addr": format!("news{i}@example.com"), "total_count": 3 }))
        .collect();
    let backend = InboxOpsMockBackend::default()
        .with_response(
            "screener.list_pending",
            json!({ "candidates": [], "summary": { "pending_count": 0 } }),
        )
        .with_response("subscriptions.list", Value::Array(subs))
        .with_response("sync.health", json!({ "accounts": [] }))
        .with_response(
            "offline_queue.list",
            json!({ "pending_count": 1, "failed_count": 0, "total_count": 1, "items": [] }),
        )
        .with_response(
            "inbox.insights",
            json!({ "overview": { "window_days": 7 } }),
        );
    let cfg = McpServerConfig::default();

    // Screener pending clamps limit to 50
    let scr_req = json!({
        "jsonrpc": "2.0",
        "id": 30,
        "method": "tools/call",
        "params": { "name": "plume_list_screener_pending", "arguments": { "limit": 999 } }
    });
    let scr_resp = handle_line(&scr_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(scr_resp["result"]["isError"], false);

    // Subscriptions list clamps returned array to 1..=50 (explicit limit 5 -> 5)
    let sub_req = json!({
        "jsonrpc": "2.0",
        "id": 31,
        "method": "tools/call",
        "params": { "name": "plume_list_subscriptions", "arguments": { "limit": 5 } }
    });
    let sub_resp = handle_line(&sub_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(sub_resp["result"]["isError"], false);
    let sub_payload: Vec<Value> =
        serde_json::from_str(sub_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(sub_payload.len(), 5);

    // Sync health merges sync.health + offline_queue.list
    let sync_req = json!({
        "jsonrpc": "2.0",
        "id": 32,
        "method": "tools/call",
        "params": { "name": "plume_sync_health", "arguments": {} }
    });
    let sync_resp = handle_line(&sync_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(sync_resp["result"]["isError"], false);
    let sync_payload: Value =
        serde_json::from_str(sync_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert!(sync_payload["sync_health"]["accounts"].is_array());
    assert_eq!(sync_payload["offline_queue"]["pending_count"], 1);

    // Inbox insights clamps days to 7..=90
    let ins_low = json!({
        "jsonrpc": "2.0",
        "id": 33,
        "method": "tools/call",
        "params": { "name": "plume_inbox_insights", "arguments": { "days": 2, "account_id": "work" } }
    });
    let ins_high = json!({
        "jsonrpc": "2.0",
        "id": 34,
        "method": "tools/call",
        "params": { "name": "plume_inbox_insights", "arguments": { "days": 365 } }
    });
    assert_eq!(
        handle_line(&ins_low.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );
    assert_eq!(
        handle_line(&ins_high.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(
        calls[0],
        ("screener.list_pending".to_owned(), json!({ "limit": 50 }))
    );
    assert_eq!(calls[1], ("subscriptions.list".to_owned(), json!({})));
    assert_eq!(calls[2], ("sync.health".to_owned(), json!({})));
    assert_eq!(calls[3], ("offline_queue.list".to_owned(), json!({})));
    assert_eq!(
        calls[4],
        (
            "inbox.insights".to_owned(),
            json!({ "window_days": 7, "account_id": "work" })
        )
    );
    assert_eq!(
        calls[5],
        (
            "inbox.insights".to_owned(),
            json!({ "window_days": 90, "account_id": null })
        )
    );
}

#[tokio::test]
async fn triage_decide_screener_and_archive_subscription_validate_and_dispatch() {
    let backend = InboxOpsMockBackend::default();
    let cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    // Empty sender_addr rejected
    let empty_sender = json!({
        "jsonrpc": "2.0",
        "id": 40,
        "method": "tools/call",
        "params": {
            "name": "plume_decide_screener",
            "arguments": { "sender_addr": "  ", "decision": "inbox" }
        }
    });
    assert_eq!(
        handle_line(&empty_sender.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        true
    );

    // Invalid decision rejected (strictly inbox | feed | block)
    let bad_decision = json!({
        "jsonrpc": "2.0",
        "id": 41,
        "method": "tools/call",
        "params": {
            "name": "plume_decide_screener",
            "arguments": { "sender_addr": "a@b.com", "decision": "approved_primary" }
        }
    });
    assert_eq!(
        handle_line(&bad_decision.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        true
    );

    // Empty sender_addr for archive_subscription rejected
    let empty_arch = json!({
        "jsonrpc": "2.0",
        "id": 42,
        "method": "tools/call",
        "params": {
            "name": "plume_archive_subscription",
            "arguments": { "sender_addr": "" }
        }
    });
    assert_eq!(
        handle_line(&empty_arch.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        true
    );
    assert!(backend.recorded_calls().is_empty());

    // Valid decide_screener for all 3 variants + archive_subscription
    for (idx, (raw_dec, expected_rpc)) in [
        ("inbox", "approved_primary"),
        ("feed", "approved_feed"),
        ("block", "screened_out"),
    ]
    .into_iter()
    .enumerate()
    {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 50 + idx,
            "method": "tools/call",
            "params": {
                "name": "plume_decide_screener",
                "arguments": {
                    "sender_addr": "sender@example.com",
                    "display_name": "Sender",
                    "decision": raw_dec
                }
            }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
        let calls = backend.recorded_calls();
        assert_eq!(calls.last().unwrap().0, "screener.decide");
        assert_eq!(
            calls.last().unwrap().1["sender_address"],
            "sender@example.com"
        );
        assert_eq!(calls.last().unwrap().1["display_name"], "Sender");
        assert_eq!(calls.last().unwrap().1["decision"], expected_rpc);
    }

    let arch_req = json!({
        "jsonrpc": "2.0",
        "id": 60,
        "method": "tools/call",
        "params": {
            "name": "plume_archive_subscription",
            "arguments": { "sender_addr": "digest@example.com" }
        }
    });
    let arch_resp = handle_line(&arch_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(arch_resp["result"]["isError"], false);
    let calls = backend.recorded_calls();
    assert_eq!(
        calls.last().unwrap(),
        &(
            "subscriptions.archive_sender".to_owned(),
            json!({ "sender_addr": "digest@example.com" })
        )
    );
}

#[tokio::test]
async fn inbox_ops_resources_list_and_read() {
    let backend = InboxOpsMockBackend::default()
        .with_response("screener.list_pending", json!({ "candidates": [] }))
        .with_response(
            "subscriptions.list",
            json!([{ "sender_addr": "news@example.com" }]),
        )
        .with_response("sync.health", json!({ "accounts": [] }))
        .with_response("offline_queue.list", json!({ "pending_count": 0 }));
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":70,"method":"resources/list"}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    let uris: Vec<&str> = list_resp["result"]["resources"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|r| r["uri"].as_str())
        .collect();
    for expected in [
        "plume://screener/pending",
        "plume://subscriptions",
        "plume://sync/health",
    ] {
        assert!(uris.contains(&expected), "missing resource {expected}");
    }

    for uri in [
        "plume://screener/pending",
        "plume://subscriptions",
        "plume://sync/health",
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 71,
            "method": "resources/read",
            "params": { "uri": uri }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["contents"][0]["uri"], uri);
        assert_eq!(
            resp["result"]["contents"][0]["mimeType"],
            "application/json"
        );
    }

    let calls = backend.recorded_calls();
    assert_eq!(
        calls[0],
        ("screener.list_pending".to_owned(), json!({ "limit": 50 }))
    );
    assert_eq!(calls[1], ("subscriptions.list".to_owned(), json!({})));
    assert_eq!(calls[2], ("sync.health".to_owned(), json!({})));
    assert_eq!(calls[3], ("offline_queue.list".to_owned(), json!({})));
}
