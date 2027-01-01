use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_core::{
    AccountId, MailRule, RuleAction, RuleActionKind, RuleCondition, RuleConditionField,
    RuleConditionOp, RuleMatchMode,
};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct OpsControlMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl OpsControlMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for OpsControlMockBackend {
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

fn full_cfg() -> McpServerConfig {
    McpServerConfig {
        allow_triage: true,
        allow_send: true,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    }
}

fn sample_mail_rule(id: &str, name: &str) -> MailRule {
    MailRule {
        id: id.to_owned(),
        name: name.to_owned(),
        enabled: true,
        account_id: Some(AccountId::new("work")),
        match_mode: RuleMatchMode::All,
        conditions: vec![RuleCondition {
            field: RuleConditionField::FromDomain,
            op: RuleConditionOp::Equals,
            value: "github.com".to_owned(),
        }],
        actions: vec![RuleAction {
            kind: RuleActionKind::MarkRead,
            value: None,
        }],
        stop_processing: false,
        priority: 1,
        hit_count: 0,
        last_hit_ts: None,
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_000,
    }
}

#[tokio::test]
async fn ops_control_tools_list_respects_permission_tiers() {
    let backend = OpsControlMockBackend::default();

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
    assert!(ro_names.contains(&"plume_list_screener_decisions"));
    for hidden in [
        "plume_sync_account",
        "plume_upsert_rule",
        "plume_delete_rule",
        "plume_reset_screener",
        "plume_reset_sender_prefs",
        "plume_unsubscribe_sender",
    ] {
        assert!(!ro_names.contains(&hidden), "unexpected tool {hidden}");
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
        "plume_list_screener_decisions",
        "plume_sync_account",
        "plume_upsert_rule",
        "plume_delete_rule",
        "plume_reset_screener",
        "plume_reset_sender_prefs",
    ] {
        assert!(triage_names.contains(&expected), "missing tool {expected}");
    }
    assert!(!triage_names.contains(&"plume_unsubscribe_sender"));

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
    assert!(send_names.contains(&"plume_list_screener_decisions"));
    assert!(send_names.contains(&"plume_unsubscribe_sender"));
    for hidden in [
        "plume_sync_account",
        "plume_upsert_rule",
        "plume_delete_rule",
        "plume_reset_screener",
        "plume_reset_sender_prefs",
    ] {
        assert!(
            !send_names.contains(&hidden),
            "unexpected triage tool {hidden}"
        );
    }

    let full_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":4,"method":"tools/list"}"#,
        &full_cfg(),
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
    for expected in [
        "plume_list_screener_decisions",
        "plume_sync_account",
        "plume_upsert_rule",
        "plume_delete_rule",
        "plume_reset_screener",
        "plume_reset_sender_prefs",
        "plume_unsubscribe_sender",
    ] {
        assert!(full_names.contains(&expected), "missing tool {expected}");
    }
}

#[tokio::test]
async fn ops_control_permission_gates_block_without_calling_backend() {
    let backend = OpsControlMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (tool, args) in [
        ("plume_sync_account", json!({ "account_id": "work" })),
        (
            "plume_upsert_rule",
            json!({ "rule": sample_mail_rule("r1", "GitHub") }),
        ),
        (
            "plume_delete_rule",
            json!({ "rule_id": "r1", "confirm": true }),
        ),
        (
            "plume_reset_screener",
            json!({ "sender_address": "news@example.com" }),
        ),
        (
            "plume_reset_sender_prefs",
            json!({ "sender_addr": "news@example.com" }),
        ),
    ] {
        for cfg in [&ro_cfg, &send_only_cfg()] {
            let req = json!({
                "jsonrpc": "2.0",
                "id": 10,
                "method": "tools/call",
                "params": { "name": tool, "arguments": args }
            });
            let resp = handle_line(&req.to_string(), cfg, &backend).await.unwrap();
            assert_eq!(resp["result"]["isError"], true);
            let text = resp["result"]["content"][0]["text"].as_str().unwrap();
            assert!(text.contains("--allow-triage"), "unexpected error: {text}");
        }
    }

    for cfg in [&ro_cfg, &triage_cfg()] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 11,
            "method": "tools/call",
            "params": {
                "name": "plume_unsubscribe_sender",
                "arguments": { "sender_addr": "news@example.com", "confirm": true }
            }
        });
        let resp = handle_line(&req.to_string(), cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("--allow-send"), "unexpected error: {text}");
    }

    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn list_screener_decisions_clamps_limit_and_reads_resource() {
    let backend = OpsControlMockBackend::default().with_response(
        "screener.list_decisions",
        json!({
            "decisions": [{
                "sender_address": "digest@example.com",
                "display_name": "Digest",
                "decision": "approved_feed"
            }],
            "summary": { "pending_count": 0, "approved_count": 1 }
        }),
    );
    let cfg = McpServerConfig::default();

    for bad_args in [json!({ "limit": -1 }), json!({ "limit": "50" })] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 20,
            "method": "tools/call",
            "params": { "name": "plume_list_screener_decisions", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }
    assert!(backend.recorded_calls().is_empty());

    for (id, args) in [
        (21, json!({})),
        (22, json!({ "limit": 0 })),
        (23, json!({ "limit": 500 })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": "plume_list_screener_decisions", "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    let list_res = handle_line(
        r#"{"jsonrpc":"2.0","id":24,"method":"resources/list"}"#,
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
    assert!(uris.contains(&"plume://screener/decisions"));

    let read_res = handle_line(
        r#"{"jsonrpc":"2.0","id":25,"method":"resources/read","params":{"uri":"plume://screener/decisions"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert!(read_res.get("error").is_none());
    let content = &read_res["result"]["contents"][0];
    assert_eq!(content["uri"], "plume://screener/decisions");
    assert_eq!(content["mimeType"], "application/json");
    let parsed: Value = serde_json::from_str(content["text"].as_str().unwrap()).unwrap();
    assert_eq!(
        parsed["decisions"][0]["sender_address"],
        "digest@example.com"
    );

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("screener.list_decisions".to_owned(), json!({ "limit": 50 })),
            ("screener.list_decisions".to_owned(), json!({ "limit": 1 })),
            (
                "screener.list_decisions".to_owned(),
                json!({ "limit": 100 })
            ),
            ("screener.list_decisions".to_owned(), json!({ "limit": 50 })),
        ]
    );
}

#[tokio::test]
async fn sync_account_and_sender_resets_validate_and_dispatch() {
    let backend = OpsControlMockBackend::default()
        .with_response("accounts.sync_now", json!({ "started": true }))
        .with_response("screener.reset", json!({ "removed": true }))
        .with_response("sender_prefs.delete", json!({ "deleted": true }));
    let cfg = triage_cfg();

    for (tool, bad_args) in [
        ("plume_sync_account", json!({})),
        ("plume_sync_account", json!({ "account_id": "   " })),
        ("plume_reset_screener", json!({})),
        ("plume_reset_screener", json!({ "sender_address": "" })),
        ("plume_reset_sender_prefs", json!({})),
        ("plume_reset_sender_prefs", json!({ "sender_addr": "\t" })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 30,
            "method": "tools/call",
            "params": { "name": tool, "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }
    assert!(backend.recorded_calls().is_empty());

    for (id, tool, args) in [
        (31, "plume_sync_account", json!({ "account_id": " work " })),
        (
            32,
            "plume_reset_screener",
            json!({ "sender_address": " first@example.com " }),
        ),
        (
            33,
            "plume_reset_sender_prefs",
            json!({ "sender_addr": " vip@example.com " }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "accounts.sync_now".to_owned(),
                json!({ "account_id": "work" })
            ),
            (
                "screener.reset".to_owned(),
                json!({ "sender_address": "first@example.com" })
            ),
            (
                "sender_prefs.delete".to_owned(),
                json!({ "sender_addr": "vip@example.com" })
            ),
        ]
    );
}

#[tokio::test]
async fn upsert_and_delete_rule_validate_mail_rule_and_confirm_guard() {
    let valid_rule = sample_mail_rule("r-github", "GitHub Digest");
    let mut invalid_empty_name = valid_rule.clone();
    invalid_empty_name.name = "   ".to_owned();
    let mut invalid_no_conditions = valid_rule.clone();
    invalid_no_conditions.conditions.clear();

    let backend = OpsControlMockBackend::default()
        .with_response("rules.upsert", json!(valid_rule))
        .with_response("rules.delete", json!({ "deleted": true }));
    let cfg = triage_cfg();

    for bad_upsert in [
        json!({}),
        json!({ "rule": "not-an-object" }),
        json!({ "rule": { "name": "Missing fields" } }),
        json!({ "rule": invalid_empty_name }),
        json!({ "rule": invalid_no_conditions }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 40,
            "method": "tools/call",
            "params": { "name": "plume_upsert_rule", "arguments": bad_upsert }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }

    for bad_delete in [
        json!({ "rule_id": "r-github" }),
        json!({ "rule_id": "r-github", "confirm": false }),
        json!({ "rule_id": "r-github", "confirm": "true" }),
        json!({ "rule_id": "   ", "confirm": true }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 41,
            "method": "tools/call",
            "params": { "name": "plume_delete_rule", "arguments": bad_delete }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
        if bad_delete.get("confirm").and_then(Value::as_bool) != Some(true) {
            let text = resp["result"]["content"][0]["text"].as_str().unwrap();
            assert!(
                text.contains("requires confirm: true"),
                "expected confirm error, got: {text}"
            );
        }
    }
    assert!(backend.recorded_calls().is_empty());

    let upsert_req = json!({
        "jsonrpc": "2.0",
        "id": 42,
        "method": "tools/call",
        "params": {
            "name": "plume_upsert_rule",
            "arguments": { "rule": valid_rule }
        }
    });
    let upsert_resp = handle_line(&upsert_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(upsert_resp["result"]["isError"], false);

    let delete_req = json!({
        "jsonrpc": "2.0",
        "id": 43,
        "method": "tools/call",
        "params": {
            "name": "plume_delete_rule",
            "arguments": { "rule_id": " r-github ", "confirm": true }
        }
    });
    let delete_resp = handle_line(&delete_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(delete_resp["result"]["isError"], false);

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("rules.upsert".to_owned(), json!({ "rule": valid_rule })),
            ("rules.delete".to_owned(), json!({ "rule_id": "r-github" })),
        ]
    );
}

#[tokio::test]
async fn unsubscribe_sender_enforces_confirm_true_and_dispatches_exact_payload() {
    let backend = OpsControlMockBackend::default().with_response(
        "subscriptions.unsubscribe",
        json!({ "status": "unsubscribed_one_click", "archived_count": 3 }),
    );
    let cfg = send_only_cfg();

    for bad_args in [
        json!({ "sender_addr": "news@example.com" }),
        json!({ "sender_addr": "news@example.com", "confirm": false }),
        json!({ "sender_addr": "news@example.com", "confirm": "true" }),
        json!({ "sender_addr": "   ", "confirm": true }),
        json!({ "sender_addr": "news@example.com", "message_id": " ", "confirm": true }),
        json!({ "sender_addr": "news@example.com", "archive_existing": "yes", "confirm": true }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 50,
            "method": "tools/call",
            "params": { "name": "plume_unsubscribe_sender", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
        if bad_args.get("confirm").and_then(Value::as_bool) != Some(true) {
            let text = resp["result"]["content"][0]["text"].as_str().unwrap();
            assert!(
                text.contains("requires confirm: true"),
                "expected confirm error, got: {text}"
            );
        }
    }
    assert!(backend.recorded_calls().is_empty());

    let min_req = json!({
        "jsonrpc": "2.0",
        "id": 51,
        "method": "tools/call",
        "params": {
            "name": "plume_unsubscribe_sender",
            "arguments": {
                "sender_addr": " news@example.com ",
                "confirm": true
            }
        }
    });
    let min_resp = handle_line(&min_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(min_resp["result"]["isError"], false);

    let full_req = json!({
        "jsonrpc": "2.0",
        "id": 52,
        "method": "tools/call",
        "params": {
            "name": "plume_unsubscribe_sender",
            "arguments": {
                "sender_addr": "digest@example.com",
                "message_id": " msg-42 ",
                "archive_existing": true,
                "confirm": true
            }
        }
    });
    let full_resp = handle_line(&full_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(full_resp["result"]["isError"], false);

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "subscriptions.unsubscribe".to_owned(),
                json!({
                    "sender_addr": "news@example.com",
                    "message_id": Value::Null,
                    "archive_existing": false
                })
            ),
            (
                "subscriptions.unsubscribe".to_owned(),
                json!({
                    "sender_addr": "digest@example.com",
                    "message_id": "msg-42",
                    "archive_existing": true
                })
            ),
        ]
    );
}
