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
struct RuleAuditMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl RuleAuditMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for RuleAuditMockBackend {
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
        hit_count: 5,
        last_hit_ts: Some(1_700_000_000),
        created_at_ts: 1_700_000_000,
        updated_at_ts: 1_700_000_000,
    }
}

#[tokio::test]
async fn rule_audit_ops_tools_list_respects_permission_tiers() {
    let backend = RuleAuditMockBackend::default();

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
        "plume_list_rule_audit_log",
        "plume_list_rule_hit_stats",
        "plume_list_templates",
        "plume_preview_rule",
    ] {
        assert!(
            ro_names.contains(&expected),
            "missing readonly tool {expected}"
        );
    }
    for hidden in ["plume_clear_rule_audit_log", "plume_set_message_category"] {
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
        "plume_list_rule_audit_log",
        "plume_list_rule_hit_stats",
        "plume_list_templates",
        "plume_preview_rule",
        "plume_clear_rule_audit_log",
        "plume_set_message_category",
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
    assert!(!send_names.contains(&"plume_clear_rule_audit_log"));
    assert!(!send_names.contains(&"plume_set_message_category"));
}

#[tokio::test]
async fn rule_audit_triage_tools_require_allow_triage() {
    let backend = RuleAuditMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (tool, args) in [
        ("plume_clear_rule_audit_log", json!({})),
        (
            "plume_set_message_category",
            json!({ "message_id": "m1", "category": "updates" }),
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
async fn list_rule_audit_log_clamps_limit_and_validates_filters() {
    let backend = RuleAuditMockBackend::default().with_response(
        "rules.audit_log",
        json!([{
            "id": "log-1",
            "rule_id": "r1",
            "rule_name": "GitHub",
            "message_id": "m1",
            "account_id": "work",
            "message_subject": "PR #12",
            "from_addr": "noreply@github.com",
            "actions_summary": "mark_read",
            "trigger_source": "auto_sync",
            "executed_at_ts": 1_700_000_050
        }]),
    );
    let cfg = McpServerConfig::default();

    for bad_args in [
        json!({ "rule_id": "   " }),
        json!({ "account_id": "" }),
        json!({ "limit": -1 }),
        json!({ "limit": "50" }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 20,
            "method": "tools/call",
            "params": { "name": "plume_list_rule_audit_log", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }
    assert!(backend.recorded_calls().is_empty());

    for (id, args) in [
        (21, json!({})),
        (
            22,
            json!({ "rule_id": " r1 ", "account_id": " work ", "limit": 0 }),
        ),
        (23, json!({ "limit": 999 })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": "plume_list_rule_audit_log", "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "rules.audit_log".to_owned(),
                json!({ "rule_id": Value::Null, "account_id": Value::Null, "limit": 50 })
            ),
            (
                "rules.audit_log".to_owned(),
                json!({ "rule_id": "r1", "account_id": "work", "limit": 1 })
            ),
            (
                "rules.audit_log".to_owned(),
                json!({ "rule_id": Value::Null, "account_id": Value::Null, "limit": 200 })
            ),
        ]
    );
}

#[tokio::test]
async fn list_hit_stats_and_templates_dispatch_exact_rpcs() {
    let backend = RuleAuditMockBackend::default()
        .with_response(
            "rules.hit_stats",
            json!([{ "rule_id": "r1", "rule_name": "GitHub", "hit_count_logged": 4, "last_hit_ts": 1_700_000_050 }]),
        )
        .with_response(
            "templates.list",
            json!([{ "id": "tpl-1", "title": "Thanks", "shortcut": "thx", "body": "Thank you!" }]),
        );
    let cfg = McpServerConfig::default();

    let stats_resp = handle_line(
        &json!({
            "jsonrpc": "2.0",
            "id": 30,
            "method": "tools/call",
            "params": { "name": "plume_list_rule_hit_stats", "arguments": {} }
        })
        .to_string(),
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(stats_resp["result"]["isError"], false);
    let stats_json: Value =
        serde_json::from_str(stats_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(stats_json[0]["hit_count_logged"], 4);

    let tpl_resp = handle_line(
        &json!({
            "jsonrpc": "2.0",
            "id": 31,
            "method": "tools/call",
            "params": { "name": "plume_list_templates", "arguments": {} }
        })
        .to_string(),
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(tpl_resp["result"]["isError"], false);
    let tpl_json: Value =
        serde_json::from_str(tpl_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(tpl_json[0]["shortcut"], "thx");

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("rules.hit_stats".to_owned(), json!({})),
            ("templates.list".to_owned(), json!({})),
        ]
    );
}

#[tokio::test]
async fn preview_rule_looks_up_rule_clamps_limit_and_errors_when_missing() {
    let r1 = sample_mail_rule("r1", "GitHub");
    let backend = RuleAuditMockBackend::default()
        .with_response("rules.list", json!([r1.clone()]))
        .with_response(
            "rules.preview",
            json!({ "matched_count": 3, "samples": [] }),
        );
    let cfg = McpServerConfig::default();

    // Missing or invalid params rejected before backend
    for bad_args in [
        json!({}),
        json!({ "rule_id": "   " }),
        json!({ "rule_id": "r1", "limit": -3 }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 40,
            "method": "tools/call",
            "params": { "name": "plume_preview_rule", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
    }
    assert!(backend.recorded_calls().is_empty());

    // Missing rule_id in rules.list returns clear error and never calls rules.preview
    let missing_resp = handle_line(
        &json!({
            "jsonrpc": "2.0",
            "id": 41,
            "method": "tools/call",
            "params": { "name": "plume_preview_rule", "arguments": { "rule_id": "unknown-rule" } }
        })
        .to_string(),
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(missing_resp["result"]["isError"], true);
    assert!(
        missing_resp["result"]["content"][0]["text"]
            .as_str()
            .unwrap()
            .contains("unknown-rule")
    );
    assert_eq!(
        backend.recorded_calls(),
        vec![("rules.list".to_owned(), json!({}))]
    );

    // Valid hit with limit clamping (default 20, 0 -> 1, 999 -> 50)
    for (id, args) in [
        (42, json!({ "rule_id": " r1 " })),
        (43, json!({ "rule_id": "r1", "limit": 0 })),
        (44, json!({ "rule_id": "r1", "limit": 999 })),
    ] {
        let resp = handle_line(
            &json!({
                "jsonrpc": "2.0",
                "id": id,
                "method": "tools/call",
                "params": { "name": "plume_preview_rule", "arguments": args }
            })
            .to_string(),
            &cfg,
            &backend,
        )
        .await
        .unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 7);
    assert_eq!(calls[2].0, "rules.preview");
    assert_eq!(calls[2].1["rule"]["id"], "r1");
    assert_eq!(calls[2].1["limit"], 20);
    assert_eq!(calls[4].1["limit"], 1);
    assert_eq!(calls[6].1["limit"], 50);
}

#[tokio::test]
async fn clear_audit_log_and_set_category_validate_and_dispatch() {
    let backend = RuleAuditMockBackend::default()
        .with_response("rules.clear_audit_log", json!({ "deleted_count": 7 }))
        .with_response(
            "messages.set_category",
            json!({ "id": "m1", "category": "newsletters" }),
        );
    let cfg = triage_cfg();

    // Validation failures must not hit backend
    for (tool, bad_args) in [
        ("plume_clear_rule_audit_log", json!({ "rule_id": "  " })),
        (
            "plume_clear_rule_audit_log",
            json!({ "older_than_days": -1 }),
        ),
        (
            "plume_clear_rule_audit_log",
            json!({ "older_than_days": "7" }),
        ),
        (
            "plume_set_message_category",
            json!({ "category": "primary" }),
        ),
        (
            "plume_set_message_category",
            json!({ "message_id": "   ", "category": "primary" }),
        ),
        (
            "plume_set_message_category",
            json!({ "message_id": "m1", "category": "promo" }),
        ),
        (
            "plume_set_message_category",
            json!({ "message_id": "m1", "category": "spam" }),
        ),
        (
            "plume_set_message_category",
            json!({ "message_id": "m1", "category": "updates", "apply_to_sender": "yes" }),
        ),
    ] {
        let resp = handle_line(
            &json!({
                "jsonrpc": "2.0",
                "id": 50,
                "method": "tools/call",
                "params": { "name": tool, "arguments": bad_args }
            })
            .to_string(),
            &cfg,
            &backend,
        )
        .await
        .unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for {tool} with {bad_args}"
        );
    }
    assert!(backend.recorded_calls().is_empty());

    // Valid clear_rule_audit_log (all vs filtered)
    for (id, args) in [
        (51, json!({})),
        (52, json!({ "rule_id": " r1 ", "older_than_days": 14 })),
        (53, json!({ "older_than_days": 0 })),
    ] {
        let resp = handle_line(
            &json!({
                "jsonrpc": "2.0",
                "id": id,
                "method": "tools/call",
                "params": { "name": "plume_clear_rule_audit_log", "arguments": args }
            })
            .to_string(),
            &cfg,
            &backend,
        )
        .await
        .unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    // Valid set_message_category (default apply_to_sender=false, explicit true)
    for (id, args) in [
        (54, json!({ "message_id": " m1 ", "category": "primary" })),
        (
            55,
            json!({ "message_id": "m2", "category": "newsletters", "apply_to_sender": true }),
        ),
        (56, json!({ "message_id": "m3", "category": "promotions" })),
        (
            57,
            json!({ "message_id": "m4", "category": "updates", "apply_to_sender": false }),
        ),
    ] {
        let resp = handle_line(
            &json!({
                "jsonrpc": "2.0",
                "id": id,
                "method": "tools/call",
                "params": { "name": "plume_set_message_category", "arguments": args }
            })
            .to_string(),
            &cfg,
            &backend,
        )
        .await
        .unwrap();
        assert_eq!(resp["result"]["isError"], false);
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "rules.clear_audit_log".to_owned(),
                json!({ "rule_id": Value::Null, "older_than_days": Value::Null })
            ),
            (
                "rules.clear_audit_log".to_owned(),
                json!({ "rule_id": "r1", "older_than_days": 14 })
            ),
            (
                "rules.clear_audit_log".to_owned(),
                json!({ "rule_id": Value::Null, "older_than_days": 0 })
            ),
            (
                "messages.set_category".to_owned(),
                json!({ "message_id": "m1", "category": "primary", "apply_to_sender": false })
            ),
            (
                "messages.set_category".to_owned(),
                json!({ "message_id": "m2", "category": "newsletters", "apply_to_sender": true })
            ),
            (
                "messages.set_category".to_owned(),
                json!({ "message_id": "m3", "category": "promotions", "apply_to_sender": false })
            ),
            (
                "messages.set_category".to_owned(),
                json!({ "message_id": "m4", "category": "updates", "apply_to_sender": false })
            ),
        ]
    );
}

#[tokio::test]
async fn rule_audit_ops_resources_list_and_read() {
    let backend = RuleAuditMockBackend::default()
        .with_response("rules.audit_log", json!([{ "id": "log-1" }]))
        .with_response(
            "rules.hit_stats",
            json!([{ "rule_id": "r1", "hit_count_logged": 2 }]),
        )
        .with_response(
            "templates.list",
            json!([{ "id": "tpl-1", "title": "Quick Ack" }]),
        );
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":60,"method":"resources/list"}"#,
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
    assert!(uris.contains(&"plume://rules/audit-log"));
    assert!(uris.contains(&"plume://rules/hit-stats"));
    assert!(uris.contains(&"plume://templates"));

    for (id, uri) in [
        (61, "plume://rules/audit-log"),
        (62, "plume://rules/hit-stats"),
        (63, "plume://templates"),
    ] {
        let resp = handle_line(
            &json!({
                "jsonrpc": "2.0",
                "id": id,
                "method": "resources/read",
                "params": { "uri": uri }
            })
            .to_string(),
            &cfg,
            &backend,
        )
        .await
        .unwrap();
        assert_eq!(resp["result"]["contents"][0]["uri"], uri);
        assert_eq!(
            resp["result"]["contents"][0]["mimeType"],
            "application/json"
        );
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "rules.audit_log".to_owned(),
                json!({ "rule_id": Value::Null, "account_id": Value::Null, "limit": 50 })
            ),
            ("rules.hit_stats".to_owned(), json!({})),
            ("templates.list".to_owned(), json!({})),
        ]
    );
}
