use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct AutomationOpsMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl AutomationOpsMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for AutomationOpsMockBackend {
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

#[tokio::test]
async fn automation_ops_tools_list_respects_permission_tiers() {
    let backend = AutomationOpsMockBackend::default();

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
        "plume_list_rules",
        "plume_list_retention_policies",
        "plume_preview_retention_policy",
        "plume_list_offline_queue",
    ] {
        assert!(
            ro_names.contains(&expected),
            "missing readonly tool {expected}"
        );
    }
    for hidden in [
        "plume_run_rule",
        "plume_run_retention_policy",
        "plume_retry_offline_queue",
        "plume_discard_offline_mutation",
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
        "plume_list_rules",
        "plume_list_retention_policies",
        "plume_preview_retention_policy",
        "plume_list_offline_queue",
        "plume_run_rule",
        "plume_run_retention_policy",
        "plume_retry_offline_queue",
        "plume_discard_offline_mutation",
    ] {
        assert!(triage_names.contains(&expected), "missing tool {expected}");
    }

    let send_only_cfg = McpServerConfig {
        allow_triage: false,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };
    let send_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#,
        &send_only_cfg,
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
    assert!(!send_names.contains(&"plume_run_rule"));
    assert!(!send_names.contains(&"plume_run_retention_policy"));
    assert!(!send_names.contains(&"plume_retry_offline_queue"));
    assert!(!send_names.contains(&"plume_discard_offline_mutation"));
}

#[tokio::test]
async fn automation_triage_tools_require_allow_triage() {
    let backend = AutomationOpsMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (tool, args) in [
        ("plume_run_rule", json!({ "rule_id": "rule-1" })),
        (
            "plume_run_retention_policy",
            json!({ "policy_id": "pol-1" }),
        ),
        ("plume_retry_offline_queue", json!({})),
        (
            "plume_discard_offline_mutation",
            json!({ "mutation_id": "mut-1" }),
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

    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn readonly_automation_and_queue_tools_dispatch_exact_rpcs() {
    let backend = AutomationOpsMockBackend::default()
        .with_response(
            "rules.list",
            json!([
                { "id": "r1", "name": "VIP Star", "enabled": true },
                { "id": "r2", "name": "Old Newsletters", "enabled": false },
                { "id": "r3", "name": "Receipts Label", "enabled": true }
            ]),
        )
        .with_response(
            "retention.list",
            json!({
                "policies": [
                    { "id": "ret-otp", "name": "OTP Sweep", "enabled": true }
                ]
            }),
        )
        .with_response(
            "offline_queue.list",
            json!({
                "items": [{ "id": "mut-1", "status": "failed" }],
                "pending_count": 0,
                "failed_count": 1,
                "total_count": 1
            }),
        );
    let cfg = McpServerConfig::default();

    // plume_list_rules
    let rules_req = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": { "name": "plume_list_rules", "arguments": {} }
    });
    let rules_resp = handle_line(&rules_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(rules_resp["result"]["isError"], false);
    let rules_payload: Value =
        serde_json::from_str(rules_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(rules_payload["total_count"], 3);
    assert_eq!(rules_payload["enabled_count"], 2);
    assert_eq!(rules_payload["rules"].as_array().unwrap().len(), 3);

    // plume_list_retention_policies
    let ret_req = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": { "name": "plume_list_retention_policies", "arguments": {} }
    });
    let ret_resp = handle_line(&ret_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(ret_resp["result"]["isError"], false);
    let ret_payload: Value =
        serde_json::from_str(ret_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(ret_payload["policies"][0]["id"], "ret-otp");

    // plume_list_offline_queue
    let q_req = json!({
        "jsonrpc": "2.0",
        "id": 22,
        "method": "tools/call",
        "params": { "name": "plume_list_offline_queue", "arguments": {} }
    });
    let q_resp = handle_line(&q_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(q_resp["result"]["isError"], false);
    let q_payload: Value =
        serde_json::from_str(q_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(q_payload["failed_count"], 1);
    assert_eq!(q_payload["items"][0]["id"], "mut-1");

    let calls = backend.recorded_calls();
    assert_eq!(
        calls,
        vec![
            ("rules.list".to_owned(), json!({})),
            ("retention.list".to_owned(), json!({})),
            ("offline_queue.list".to_owned(), json!({})),
        ]
    );
}

#[tokio::test]
async fn preview_retention_policy_validates_id_and_clamps_sample_limit() {
    let backend = AutomationOpsMockBackend::default().with_response(
        "retention.preview",
        json!({ "policy_id": "ret-1", "matched_count": 4, "sample_messages": [] }),
    );
    let cfg = McpServerConfig::default();

    // Validation failures must not hit backend
    for bad_args in [
        json!({}),
        json!({ "policy_id": "   " }),
        json!({ "policy_id": "ret-1", "sample_limit": -2 }),
        json!({ "policy_id": "ret-1", "sample_limit": "ten" }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 30,
            "method": "tools/call",
            "params": { "name": "plume_preview_retention_policy", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }
    assert!(backend.recorded_calls().is_empty());

    // Default sample_limit = 10, clamped 0 -> 1, 999 -> 50, trimmed policy_id
    for (id, args) in [
        (31, json!({ "policy_id": "  ret-1  " })),
        (32, json!({ "policy_id": "ret-1", "sample_limit": 0 })),
        (33, json!({ "policy_id": "ret-1", "sample_limit": 999 })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": "plume_preview_retention_policy", "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    let calls = backend.recorded_calls();
    assert_eq!(
        calls,
        vec![
            (
                "retention.preview".to_owned(),
                json!({ "policy_id": "ret-1", "sample_limit": 10 })
            ),
            (
                "retention.preview".to_owned(),
                json!({ "policy_id": "ret-1", "sample_limit": 1 })
            ),
            (
                "retention.preview".to_owned(),
                json!({ "policy_id": "ret-1", "sample_limit": 50 })
            ),
        ]
    );
}

#[tokio::test]
async fn triage_tools_validate_ids_and_dispatch_exact_rpcs() {
    let backend = AutomationOpsMockBackend::default();
    let cfg = triage_cfg();

    // Empty / invalid IDs rejected before calling backend
    for (tool, bad_args) in [
        ("plume_run_rule", json!({})),
        ("plume_run_rule", json!({ "rule_id": "   " })),
        ("plume_run_retention_policy", json!({})),
        ("plume_run_retention_policy", json!({ "policy_id": "" })),
        ("plume_retry_offline_queue", json!({ "mutation_id": "  " })),
        ("plume_retry_offline_queue", json!({ "mutation_id": 123 })),
        ("plume_discard_offline_mutation", json!({})),
        (
            "plume_discard_offline_mutation",
            json!({ "mutation_id": "\t\n" }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 40,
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

    // Valid calls with trimmed IDs + retry all vs retry specific
    for (id, tool, args) in [
        (41, "plume_run_rule", json!({ "rule_id": "  rule-9  " })),
        (
            42,
            "plume_run_retention_policy",
            json!({ "policy_id": " pol-7 " }),
        ),
        (43, "plume_retry_offline_queue", json!({})),
        (
            44,
            "plume_retry_offline_queue",
            json!({ "mutation_id": " mut-42 " }),
        ),
        (
            45,
            "plume_discard_offline_mutation",
            json!({ "mutation_id": " mut-99 " }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], false,
            "unexpected error for {tool}"
        );
    }

    let calls = backend.recorded_calls();
    assert_eq!(
        calls,
        vec![
            ("rules.run".to_owned(), json!({ "rule_id": "rule-9" })),
            ("retention.run".to_owned(), json!({ "policy_id": "pol-7" })),
            (
                "offline_queue.retry_now".to_owned(),
                json!({ "mutation_id": Value::Null })
            ),
            (
                "offline_queue.retry_now".to_owned(),
                json!({ "mutation_id": "mut-42" })
            ),
            (
                "offline_queue.discard".to_owned(),
                json!({ "mutation_id": "mut-99" })
            ),
        ]
    );
}

#[tokio::test]
async fn automation_ops_resources_list_and_read() {
    let backend = AutomationOpsMockBackend::default()
        .with_response("rules.list", json!([{ "id": "r1", "enabled": true }]))
        .with_response("retention.list", json!({ "policies": [{ "id": "p1" }] }))
        .with_response(
            "offline_queue.list",
            json!({ "items": [], "pending_count": 0, "failed_count": 0, "total_count": 0 }),
        );
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":50,"method":"resources/list"}"#,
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
    assert!(uris.contains(&"plume://automation/rules"));
    assert!(uris.contains(&"plume://automation/retention"));
    assert!(uris.contains(&"plume://sync/offline-queue"));

    for (id, uri) in [
        (51, "plume://automation/rules"),
        (52, "plume://automation/retention"),
        (53, "plume://sync/offline-queue"),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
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

    let rules_text = handle_line(
        r#"{"jsonrpc":"2.0","id":54,"method":"resources/read","params":{"uri":"plume://automation/rules"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap()["result"]["contents"][0]["text"]
        .as_str()
        .unwrap()
        .to_owned();
    let rules_json: Value = serde_json::from_str(&rules_text).unwrap();
    assert_eq!(rules_json["total_count"], 1);
    assert_eq!(rules_json["enabled_count"], 1);

    let calls = backend.recorded_calls();
    assert_eq!(
        calls,
        vec![
            ("rules.list".to_owned(), json!({})),
            ("retention.list".to_owned(), json!({})),
            ("offline_queue.list".to_owned(), json!({})),
            ("rules.list".to_owned(), json!({})),
        ]
    );
}

#[tokio::test]
async fn automation_maintenance_audit_prompt_supports_en_and_zh() {
    let backend = AutomationOpsMockBackend::default();
    let cfg = McpServerConfig::default();

    let en_req = json!({
        "jsonrpc": "2.0",
        "id": 60,
        "method": "prompts/get",
        "params": { "name": "automation_maintenance_audit", "arguments": {} }
    });
    let en_resp = handle_line(&en_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let en_text = en_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(en_text.contains("English (en)"));
    assert!(en_text.contains("plume_list_rules"));
    assert!(en_text.contains("plume_preview_retention_policy"));
    assert!(en_text.contains("plume_list_offline_queue"));

    let zh_req = json!({
        "jsonrpc": "2.0",
        "id": 61,
        "method": "prompts/get",
        "params": { "name": "automation_maintenance_audit", "arguments": { "language": "zh" } }
    });
    let zh_resp = handle_line(&zh_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let zh_text = zh_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(zh_text.contains("zh-Hans"));

    let bad_lang = json!({
        "jsonrpc": "2.0",
        "id": 62,
        "method": "prompts/get",
        "params": { "name": "automation_maintenance_audit", "arguments": { "language": 42 } }
    });
    let bad_resp = handle_line(&bad_lang.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_resp["error"]["code"], -32602);
}
