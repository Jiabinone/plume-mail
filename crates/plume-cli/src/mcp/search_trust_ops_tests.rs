use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct SearchTrustMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl SearchTrustMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for SearchTrustMockBackend {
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

fn triage_cfg() -> McpServerConfig {
    McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    }
}

fn send_only_cfg() -> McpServerConfig {
    McpServerConfig {
        allow_triage: false,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    }
}

#[tokio::test]
async fn search_trust_ops_tools_list_and_gating_respect_permission_tiers() {
    let backend = SearchTrustMockBackend::default();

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
        "plume_search_index_health",
        "plume_list_trusted_senders",
        "plume_list_sender_prefs",
        "plume_get_sender_pref",
    ] {
        assert!(
            ro_names.contains(&expected),
            "missing ReadOnly tool {expected}"
        );
    }
    for hidden in [
        "plume_maintain_search_index",
        "plume_trust_sender",
        "plume_untrust_sender",
        "plume_upsert_sender_pref",
    ] {
        assert!(
            !ro_names.contains(&hidden),
            "unexpected triage tool {hidden}"
        );
    }

    let triage_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#,
        &triage_cfg(),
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
    for expected in [
        "plume_search_index_health",
        "plume_list_trusted_senders",
        "plume_list_sender_prefs",
        "plume_get_sender_pref",
        "plume_maintain_search_index",
        "plume_trust_sender",
        "plume_untrust_sender",
        "plume_upsert_sender_pref",
    ] {
        assert!(
            triage_names.contains(&expected),
            "missing Triage tool {expected}"
        );
    }

    let send_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#,
        &send_only_cfg(),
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
    for hidden in [
        "plume_maintain_search_index",
        "plume_trust_sender",
        "plume_untrust_sender",
        "plume_upsert_sender_pref",
    ] {
        assert!(
            !send_names.contains(&hidden),
            "unexpected triage tool in send-only mode: {hidden}"
        );
    }

    for (id, tool, args) in [
        (
            10,
            "plume_maintain_search_index",
            json!({ "action": "optimize" }),
        ),
        (
            11,
            "plume_trust_sender",
            json!({ "sender_address": "alice@example.com" }),
        ),
        (
            12,
            "plume_untrust_sender",
            json!({ "sender_address": "alice@example.com" }),
        ),
        (
            13,
            "plume_upsert_sender_pref",
            json!({ "preference": { "sender_addr": "alice@example.com", "is_vip": true } }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &McpServerConfig::default(), &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(
            text.contains("--allow-triage"),
            "expected --allow-triage error for {tool}, got: {text}"
        );
    }
    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn search_index_health_forwards_integrity_flag_and_validates_types() {
    let backend = SearchTrustMockBackend::default().with_response(
        "search.index_health",
        json!({ "status": "healthy", "tokenizer": "trigram", "coverage_pct": 100.0 }),
    );
    let ro_cfg = McpServerConfig::default();

    let bad_req = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": {
            "name": "plume_search_index_health",
            "arguments": { "run_integrity_check": "yes" }
        }
    });
    let bad_resp = handle_line(&bad_req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_resp["result"]["isError"], true);
    assert!(backend.recorded_calls().is_empty());

    let default_req = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": { "name": "plume_search_index_health", "arguments": {} }
    });
    let default_resp = handle_line(&default_req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(default_resp["result"]["isError"], false);

    let explicit_req = json!({
        "jsonrpc": "2.0",
        "id": 22,
        "method": "tools/call",
        "params": {
            "name": "plume_search_index_health",
            "arguments": { "run_integrity_check": true }
        }
    });
    let explicit_resp = handle_line(&explicit_req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(explicit_resp["result"]["isError"], false);

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "search.index_health".to_owned(),
                json!({ "run_integrity_check": false })
            ),
            (
                "search.index_health".to_owned(),
                json!({ "run_integrity_check": true })
            ),
        ]
    );
}

#[tokio::test]
async fn maintain_search_index_gates_rebuild_with_confirm_and_rejects_invalid_actions() {
    let backend = SearchTrustMockBackend::default().with_response(
        "search.maintain_index",
        json!({ "action": "optimize", "succeeded": true, "duration_ms": 12 }),
    );
    let cfg = triage_cfg();

    for bad_args in [
        json!({}),
        json!({ "action": "   " }),
        json!({ "action": "vacuum" }),
        json!({ "action": "rebuild" }),
        json!({ "action": "rebuild", "confirm": false }),
        json!({ "action": "rebuild", "confirm": "true" }),
        json!({ "action": "optimize", "confirm": "yes" }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 30,
            "method": "tools/call",
            "params": { "name": "plume_maintain_search_index", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for args {bad_args}"
        );
        if bad_args.get("action").and_then(Value::as_str) == Some("rebuild") {
            let text = resp["result"]["content"][0]["text"].as_str().unwrap();
            assert!(
                text.contains("confirm: true"),
                "expected confirm: true guard message, got: {text}"
            );
        }
    }
    assert!(backend.recorded_calls().is_empty());

    for (id, args) in [
        (31, json!({ "action": "integrity_check" })),
        (32, json!({ "action": "optimize" })),
        (33, json!({ "action": "rebuild", "confirm": true })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": "plume_maintain_search_index", "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "search.maintain_index".to_owned(),
                json!({ "action": "integrity_check" })
            ),
            (
                "search.maintain_index".to_owned(),
                json!({ "action": "optimize" })
            ),
            (
                "search.maintain_index".to_owned(),
                json!({ "action": "rebuild" })
            ),
        ]
    );
}

#[tokio::test]
async fn trusted_senders_tools_dispatch_exact_rpc_methods_and_validate_addr() {
    let backend = SearchTrustMockBackend::default()
        .with_response("privacy.list_trusted", json!(["alerts@github.com"]))
        .with_response("privacy.trust_sender", json!({ "trusted": true }))
        .with_response("privacy.untrust_sender", json!({ "trusted": false }));
    let cfg = triage_cfg();

    for (tool, bad_args) in [
        ("plume_trust_sender", json!({})),
        ("plume_trust_sender", json!({ "sender_address": "   " })),
        ("plume_untrust_sender", json!({ "sender_address": "" })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 40,
            "method": "tools/call",
            "params": { "name": tool, "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }
    assert!(backend.recorded_calls().is_empty());

    let list_req = json!({
        "jsonrpc": "2.0",
        "id": 41,
        "method": "tools/call",
        "params": { "name": "plume_list_trusted_senders", "arguments": {} }
    });
    let list_resp = handle_line(&list_req.to_string(), &McpServerConfig::default(), &backend)
        .await
        .unwrap();
    assert_eq!(list_resp["result"]["isError"], false);

    let trust_req = json!({
        "jsonrpc": "2.0",
        "id": 42,
        "method": "tools/call",
        "params": {
            "name": "plume_trust_sender",
            "arguments": { "sender_address": " alerts@github.com " }
        }
    });
    let trust_resp = handle_line(&trust_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(trust_resp["result"]["isError"], false);

    let untrust_req = json!({
        "jsonrpc": "2.0",
        "id": 43,
        "method": "tools/call",
        "params": {
            "name": "plume_untrust_sender",
            "arguments": { "sender_address": " old@example.com " }
        }
    });
    let untrust_resp = handle_line(&untrust_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(untrust_resp["result"]["isError"], false);

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("privacy.list_trusted".to_owned(), json!({})),
            (
                "privacy.trust_sender".to_owned(),
                json!({ "sender_address": "alerts@github.com" })
            ),
            (
                "privacy.untrust_sender".to_owned(),
                json!({ "sender_address": "old@example.com" })
            ),
        ]
    );
}

#[tokio::test]
async fn sender_prefs_tools_preserve_partial_upsert_object_and_validate_inputs() {
    let backend = SearchTrustMockBackend::default()
        .with_response("sender_prefs.list", json!([]))
        .with_response("sender_prefs.get", json!({ "preference": Value::Null }))
        .with_response(
            "sender_prefs.upsert",
            json!({ "preference": { "sender_addr": "alice@example.com", "is_vip": true } }),
        );
    let cfg = triage_cfg();

    for (tool, bad_args) in [
        ("plume_get_sender_pref", json!({})),
        ("plume_get_sender_pref", json!({ "sender_addr": "   " })),
        ("plume_upsert_sender_pref", json!({})),
        (
            "plume_upsert_sender_pref",
            json!({ "preference": "not-an-object" }),
        ),
        ("plume_upsert_sender_pref", json!({ "preference": {} })),
        (
            "plume_upsert_sender_pref",
            json!({ "preference": { "sender_addr": "  " } }),
        ),
        (
            "plume_upsert_sender_pref",
            json!({ "preference": { "sender_addr": "alice@example.com", "is_vip": "yes" } }),
        ),
        (
            "plume_upsert_sender_pref",
            json!({ "preference": { "sender_addr": "alice@example.com", "default_category": "invalid_cat" } }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 50,
            "method": "tools/call",
            "params": { "name": tool, "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for {tool} with {bad_args}"
        );
    }
    assert!(backend.recorded_calls().is_empty());

    let list_req = json!({
        "jsonrpc": "2.0",
        "id": 51,
        "method": "tools/call",
        "params": { "name": "plume_list_sender_prefs", "arguments": {} }
    });
    assert_eq!(
        handle_line(&list_req.to_string(), &McpServerConfig::default(), &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let get_req = json!({
        "jsonrpc": "2.0",
        "id": 52,
        "method": "tools/call",
        "params": {
            "name": "plume_get_sender_pref",
            "arguments": { "sender_addr": " alice@example.com " }
        }
    });
    assert_eq!(
        handle_line(&get_req.to_string(), &McpServerConfig::default(), &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let upsert_req = json!({
        "jsonrpc": "2.0",
        "id": 53,
        "method": "tools/call",
        "params": {
            "name": "plume_upsert_sender_pref",
            "arguments": {
                "preference": {
                    "sender_addr": " alice@example.com ",
                    "is_vip": true
                }
            }
        }
    });
    assert_eq!(
        handle_line(&upsert_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 3);
    assert_eq!(calls[0], ("sender_prefs.list".to_owned(), json!({})));
    assert_eq!(
        calls[1],
        (
            "sender_prefs.get".to_owned(),
            json!({ "sender_addr": "alice@example.com" })
        )
    );
    assert_eq!(calls[2].0, "sender_prefs.upsert");
    assert_eq!(
        calls[2].1,
        json!({
            "preference": {
                "sender_addr": "alice@example.com",
                "is_vip": true
            }
        })
    );
    // Crucial: omitted fields must NOT be synthesized so rpc/organization.rs preserves existing DB values.
    let sent_pref = calls[2].1["preference"].as_object().unwrap();
    for omitted_key in [
        "auto_translate",
        "display_mode",
        "engine",
        "force_light_paper",
        "default_category",
        "unsubscribed_at_ts",
        "updated_at_ts",
    ] {
        assert!(
            !sent_pref.contains_key(omitted_key),
            "omitted key '{omitted_key}' must not be synthesized"
        );
    }
}

#[tokio::test]
async fn search_trust_ops_resources_list_and_read() {
    let backend = SearchTrustMockBackend::default()
        .with_response(
            "search.index_health",
            json!({ "status": "healthy", "tokenizer": "trigram", "message_count": 42 }),
        )
        .with_response(
            "privacy.list_trusted",
            json!(["alerts@github.com", "security@apple.com"]),
        );
    let cfg = McpServerConfig::default();

    let list_res = handle_line(
        r#"{"jsonrpc":"2.0","id":60,"method":"resources/list"}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    let uris: Vec<&str> = list_res["result"]["resources"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|r| r["uri"].as_str())
        .collect();
    assert!(uris.contains(&"plume://search/index-health"));
    assert!(uris.contains(&"plume://privacy/trusted-senders"));

    let read_health = handle_line(
        r#"{"jsonrpc":"2.0","id":61,"method":"resources/read","params":{"uri":"plume://search/index-health"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert!(read_health.get("error").is_none());
    let health_content = &read_health["result"]["contents"][0];
    assert_eq!(health_content["uri"], "plume://search/index-health");
    assert_eq!(health_content["mimeType"], "application/json");
    let health_json: Value =
        serde_json::from_str(health_content["text"].as_str().unwrap()).unwrap();
    assert_eq!(health_json["status"], "healthy");

    let read_trusted = handle_line(
        r#"{"jsonrpc":"2.0","id":62,"method":"resources/read","params":{"uri":"plume://privacy/trusted-senders"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert!(read_trusted.get("error").is_none());
    let trusted_content = &read_trusted["result"]["contents"][0];
    assert_eq!(trusted_content["uri"], "plume://privacy/trusted-senders");
    assert_eq!(trusted_content["mimeType"], "application/json");
    let trusted_json: Value =
        serde_json::from_str(trusted_content["text"].as_str().unwrap()).unwrap();
    assert_eq!(
        trusted_json,
        json!(["alerts@github.com", "security@apple.com"])
    );

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "search.index_health".to_owned(),
                json!({ "run_integrity_check": false })
            ),
            ("privacy.list_trusted".to_owned(), json!({})),
        ]
    );
}
