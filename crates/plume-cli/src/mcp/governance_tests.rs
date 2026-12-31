use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct GovernanceMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl GovernanceMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for GovernanceMockBackend {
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
async fn governance_tools_list_filters_by_readonly_triage_and_send_tiers() {
    let backend = GovernanceMockBackend::default();

    // Tier 0: ReadOnly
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
    for expected in [
        "plume_sender_profile",
        "plume_list_outbox",
        "plume_list_rules",
        "plume_list_saved_searches",
        "plume_storage_stats",
    ] {
        assert!(
            ro_names.contains(&expected),
            "missing readonly tool {expected}"
        );
    }
    for hidden in [
        "plume_set_sender_vip",
        "plume_mute_thread",
        "plume_cancel_outbox",
    ] {
        assert!(
            !ro_names.contains(&hidden),
            "unexpected tool {hidden} in readonly"
        );
    }

    // Tier 1: Triage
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
    assert!(triage_names.contains(&"plume_set_sender_vip"));
    assert!(triage_names.contains(&"plume_mute_thread"));
    assert!(triage_names.contains(&"plume_cancel_outbox"));

    // Tier 2: Send (without triage)
    let send_cfg = McpServerConfig {
        allow_triage: false,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };
    let send_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#,
        &send_cfg,
        &backend,
    )
    .await
    .unwrap();
    let send_names: Vec<&str> = send_resp["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|t| t["name"].as_str())
        .collect();
    assert!(send_names.contains(&"plume_send_message"));
    assert!(!send_names.contains(&"plume_cancel_outbox"));
    assert!(!send_names.contains(&"plume_set_sender_vip"));
    assert!(!send_names.contains(&"plume_mute_thread"));
}

#[tokio::test]
async fn governance_permission_denials_block_triage_and_send_before_rpc() {
    let backend = GovernanceMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (tool, args) in [
        (
            "plume_set_sender_vip",
            json!({ "sender_addr": "alice@example.com", "is_vip": true }),
        ),
        (
            "plume_mute_thread",
            json!({ "thread_id": "thr-1", "muted": true }),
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

    // Cancel outbox is also gated behind --allow-triage
    let cancel_req = json!({
        "jsonrpc": "2.0",
        "id": 11,
        "method": "tools/call",
        "params": { "name": "plume_cancel_outbox", "arguments": { "outbox_id": "obx-1" } }
    });
    let cancel_resp = handle_line(&cancel_req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(cancel_resp["result"]["isError"], true);
    let cancel_text = cancel_resp["result"]["content"][0]["text"]
        .as_str()
        .unwrap();
    assert!(
        cancel_text.contains("--allow-triage"),
        "unexpected error: {cancel_text}"
    );
    assert!(
        backend.recorded_calls().is_empty(),
        "denied governance calls must never invoke RpcBackend"
    );
}

#[tokio::test]
async fn readonly_governance_tools_validate_and_dispatch_exact_rpcs() {
    let backend = GovernanceMockBackend::default()
        .with_response(
            "senders.profile",
            json!({ "sender_addr": "vip@example.com", "is_vip": true, "unread_count": 2 }),
        )
        .with_response(
            "outbox.list",
            json!([
                { "id": "obx-1", "status": "scheduled", "subject": "Board deck" },
                { "id": "obx-2", "status": "failed", "subject": "Retry me" },
                { "id": "obx-3", "status": "undo_window", "subject": "Quick note" }
            ]),
        )
        .with_response("rules.list", json!([{ "id": "r1", "name": "Invoices" }]))
        .with_response(
            "saved_searches.list",
            json!([{ "id": "s1", "name": "Unread VIP" }]),
        )
        .with_response("storage.stats", json!({ "db_bytes": 4096 }));
    let cfg = McpServerConfig::default();

    // Invalid empty sender_addr rejected before RPC
    let bad_profile = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": { "name": "plume_sender_profile", "arguments": { "sender_addr": "   " } }
    });
    let bad_profile_resp = handle_line(&bad_profile.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_profile_resp["result"]["isError"], true);
    assert!(backend.recorded_calls().is_empty());

    // Invalid outbox status rejected before RPC
    let bad_outbox = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": { "name": "plume_list_outbox", "arguments": { "status": "bogus_status" } }
    });
    let bad_outbox_resp = handle_line(&bad_outbox.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_outbox_resp["result"]["isError"], true);
    assert!(backend.recorded_calls().is_empty());

    // Valid sender profile trims sender_addr and clamps recent_limit
    let profile_req = json!({
        "jsonrpc": "2.0",
        "id": 22,
        "method": "tools/call",
        "params": {
            "name": "plume_sender_profile",
            "arguments": { "sender_addr": "  vip@example.com ", "recent_limit": 200 }
        }
    });
    let profile_resp = handle_line(&profile_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(profile_resp["result"]["isError"], false);

    // Valid outbox list filters client-side by status
    let outbox_req = json!({
        "jsonrpc": "2.0",
        "id": 23,
        "method": "tools/call",
        "params": {
            "name": "plume_list_outbox",
            "arguments": { "status": "scheduled" }
        }
    });
    let outbox_resp = handle_line(&outbox_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(outbox_resp["result"]["isError"], false);
    let outbox_payload: Value = serde_json::from_str(
        outbox_resp["result"]["content"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert_eq!(outbox_payload["total"], 1);
    let outbox_items = outbox_payload["items"].as_array().unwrap();
    assert_eq!(outbox_items.len(), 1);
    assert_eq!(outbox_items[0]["id"], "obx-1");

    // rules, saved_searches, storage.stats
    for (id, tool) in [
        (24, "plume_list_rules"),
        (25, "plume_list_saved_searches"),
        (26, "plume_storage_stats"),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": {} }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    let calls = backend.recorded_calls();
    assert_eq!(
        calls[0],
        (
            "senders.profile".to_owned(),
            json!({ "sender_addr": "vip@example.com", "recent_limit": 50 })
        )
    );
    assert_eq!(
        calls[1],
        ("outbox.list".to_owned(), json!({ "pending_only": false }))
    );
    assert_eq!(calls[2], ("rules.list".to_owned(), json!({})));
    assert_eq!(calls[3], ("saved_searches.list".to_owned(), json!({})));
    assert_eq!(calls[4], ("storage.stats".to_owned(), json!({})));
}

#[tokio::test]
async fn triage_and_send_governance_tools_validate_and_dispatch() {
    let backend = GovernanceMockBackend::default();
    let full_cfg = McpServerConfig {
        allow_triage: true,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    // Validation errors before RPC
    for (id, tool, args) in [
        (
            30,
            "plume_set_sender_vip",
            json!({ "sender_addr": "alice@example.com" }),
        ),
        (
            31,
            "plume_set_sender_vip",
            json!({ "sender_addr": "", "is_vip": true }),
        ),
        (32, "plume_mute_thread", json!({ "thread_id": "thr-1" })),
        (
            33,
            "plume_mute_thread",
            json!({ "thread_id": "  ", "muted": false }),
        ),
        (34, "plume_cancel_outbox", json!({ "outbox_id": "  " })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &full_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for id {id}"
        );
    }
    assert!(backend.recorded_calls().is_empty());

    // Valid calls
    for (id, tool, args) in [
        (
            35,
            "plume_set_sender_vip",
            json!({ "sender_addr": " alice@example.com ", "is_vip": true }),
        ),
        (
            36,
            "plume_mute_thread",
            json!({ "thread_id": " thr-42 ", "muted": false }),
        ),
        (
            37,
            "plume_cancel_outbox",
            json!({ "outbox_id": " obx-99 " }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &full_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(
            resp["result"]["isError"], false,
            "unexpected error for id {id}"
        );
    }

    let calls = backend.recorded_calls();
    assert_eq!(
        calls[0],
        (
            "senders.set_vip".to_owned(),
            json!({ "sender_addr": "alice@example.com", "is_vip": true })
        )
    );
    assert_eq!(
        calls[1],
        (
            "threads.set_muted".to_owned(),
            json!({ "thread_id": "thr-42", "muted": false })
        )
    );
    assert_eq!(
        calls[2],
        ("send.cancel".to_owned(), json!({ "outbox_id": "obx-99" }))
    );
}

#[tokio::test]
async fn governance_resources_list_and_read_dispatch_exact_rpcs() {
    let backend = GovernanceMockBackend::default()
        .with_response("outbox.list", json!([]))
        .with_response("rules.list", json!([]))
        .with_response("storage.stats", json!({ "db_bytes": 1024 }));
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":40,"method":"resources/list"}"#,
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
    for expected in ["plume://outbox", "plume://rules", "plume://storage/stats"] {
        assert!(uris.contains(&expected), "missing resource {expected}");
    }

    for uri in ["plume://outbox", "plume://rules", "plume://storage/stats"] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 41,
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
        ("outbox.list".to_owned(), json!({ "pending_only": false }))
    );
    assert_eq!(calls[1], ("rules.list".to_owned(), json!({})));
    assert_eq!(calls[2], ("storage.stats".to_owned(), json!({})));
}

#[tokio::test]
async fn sender_briefing_prompt_lists_and_renders_with_and_without_window_hours() {
    let backend = GovernanceMockBackend::default();
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":50,"method":"prompts/list"}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    let prompts = list_resp["result"]["prompts"].as_array().unwrap();
    assert!(
        prompts.iter().any(|p| p["name"] == "sender_briefing"),
        "prompts/list must include sender_briefing"
    );

    // Missing required sender -> -32602
    let missing_sender = json!({
        "jsonrpc": "2.0",
        "id": 51,
        "method": "prompts/get",
        "params": { "name": "sender_briefing", "arguments": {} }
    });
    let missing_resp = handle_line(&missing_sender.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(missing_resp["error"]["code"], -32602);

    // Without window_hours (defaults to 168)
    let default_req = json!({
        "jsonrpc": "2.0",
        "id": 52,
        "method": "prompts/get",
        "params": { "name": "sender_briefing", "arguments": { "sender": "ceo@partner.com" } }
    });
    let default_resp = handle_line(&default_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let default_text = default_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(default_text.contains("ceo@partner.com"));
    assert!(default_text.contains("plume_sender_profile"));
    assert!(default_text.contains("plume_ask_inbox"));
    assert!(default_text.contains("168"));

    // With explicit window_hours clamped to 1..=720
    let custom_req = json!({
        "jsonrpc": "2.0",
        "id": 53,
        "method": "prompts/get",
        "params": {
            "name": "sender_briefing",
            "arguments": { "sender": "ceo@partner.com", "window_hours": 1000 }
        }
    });
    let custom_resp = handle_line(&custom_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let custom_text = custom_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(custom_text.contains("720"));
}
