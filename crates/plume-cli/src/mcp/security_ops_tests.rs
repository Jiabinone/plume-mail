use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct SecurityOpsMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl SecurityOpsMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for SecurityOpsMockBackend {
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
async fn security_ops_tools_list_respects_permission_tiers() {
    let backend = SecurityOpsMockBackend::default();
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
        "plume_security_audit",
        "plume_privacy_stats",
        "plume_list_tempmail",
        "plume_read_tempmail_messages",
    ] {
        assert!(
            ro_names.contains(&expected),
            "missing readonly tool {expected}"
        );
    }
    assert!(!ro_names.contains(&"plume_set_domain_policy"));
    assert!(!ro_names.contains(&"plume_create_tempmail"));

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
    assert!(triage_names.contains(&"plume_set_domain_policy"));
    assert!(triage_names.contains(&"plume_create_tempmail"));
}

#[tokio::test]
async fn triage_security_ops_tools_rejected_when_allow_triage_is_false() {
    let backend = SecurityOpsMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    for (tool, args) in [
        (
            "plume_set_domain_policy",
            json!({ "domain": "stripe.com", "level": "trusted" }),
        ),
        (
            "plume_create_tempmail",
            json!({ "prefix": "signup", "ttl_secs": 3600 }),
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
async fn security_audit_clamps_limit_and_max_findings_and_forwards_account() {
    let backend = SecurityOpsMockBackend::default().with_response(
        "security.audit_inbox",
        json!({ "grade": "A", "findings": [] }),
    );
    let cfg = McpServerConfig::default();

    let default_req = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": { "name": "plume_security_audit", "arguments": {} }
    });
    assert_eq!(
        handle_line(&default_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let clamped_req = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": {
            "name": "plume_security_audit",
            "arguments": { "account_id": "work", "limit": 9999, "max_findings": 0 }
        }
    });
    assert_eq!(
        handle_line(&clamped_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(
        calls[0],
        (
            "security.audit_inbox".to_owned(),
            json!({ "account_id": null, "limit": 200, "max_findings": 20 })
        )
    );
    assert_eq!(
        calls[1],
        (
            "security.audit_inbox".to_owned(),
            json!({ "account_id": "work", "limit": 500, "max_findings": 1 })
        )
    );
}

#[tokio::test]
async fn privacy_stats_combines_stats_and_policies_with_clamping_and_level_filter() {
    let backend = SecurityOpsMockBackend::default()
        .with_response(
            "security.privacy_stats",
            json!({ "total_trackers_blocked": 14, "top_hosts": [] }),
        )
        .with_response(
            "security.list_policies",
            json!([{ "domain": "tracker.io", "level": "blocked" }]),
        );
    let cfg = McpServerConfig::default();

    let bad_level = json!({
        "jsonrpc": "2.0",
        "id": 30,
        "method": "tools/call",
        "params": {
            "name": "plume_privacy_stats",
            "arguments": { "level": "unknown_level" }
        }
    });
    assert_eq!(
        handle_line(&bad_level.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        true
    );
    assert!(backend.recorded_calls().is_empty());

    let ok_req = json!({
        "jsonrpc": "2.0",
        "id": 31,
        "method": "tools/call",
        "params": {
            "name": "plume_privacy_stats",
            "arguments": { "top_limit": 99, "level": "blocked" }
        }
    });
    let ok_resp = handle_line(&ok_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(ok_resp["result"]["isError"], false);
    let payload: Value =
        serde_json::from_str(ok_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(payload["privacy_stats"]["total_trackers_blocked"], 14);
    assert_eq!(payload["policies"][0]["domain"], "tracker.io");

    let default_req = json!({
        "jsonrpc": "2.0",
        "id": 32,
        "method": "tools/call",
        "params": {
            "name": "plume_privacy_stats",
            "arguments": { "top_limit": 0, "level": "default" }
        }
    });
    assert_eq!(
        handle_line(&default_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 4);
    assert_eq!(
        calls[0],
        (
            "security.privacy_stats".to_owned(),
            json!({ "top_limit": 25 })
        )
    );
    assert_eq!(
        calls[1],
        (
            "security.list_policies".to_owned(),
            json!({ "level": "blocked" })
        )
    );
    assert_eq!(
        calls[2],
        (
            "security.privacy_stats".to_owned(),
            json!({ "top_limit": 1 })
        )
    );
    assert_eq!(
        calls[3],
        (
            "security.list_policies".to_owned(),
            json!({ "level": null })
        )
    );
}

#[tokio::test]
async fn set_domain_policy_normalizes_rejects_invalid_and_routes_upsert_vs_delete() {
    let backend = SecurityOpsMockBackend::default();
    let cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    for invalid_domain in [
        "",
        "   ",
        "user@example.com",
        "https://evil.com",
        "http://evil.com/path",
        "evil.com/login",
        "localhost",
        "bad domain.com",
        "a.",
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 40,
            "method": "tools/call",
            "params": {
                "name": "plume_set_domain_policy",
                "arguments": { "domain": invalid_domain, "level": "blocked" }
            }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected domain '{invalid_domain}' to be rejected"
        );
    }
    assert!(
        backend.recorded_calls().is_empty(),
        "invalid domains must be rejected before RPC"
    );

    // Upsert via level="trusted" with mixed-case and whitespace
    let upsert_req = json!({
        "jsonrpc": "2.0",
        "id": 41,
        "method": "tools/call",
        "params": {
            "name": "plume_set_domain_policy",
            "arguments": {
                "domain": "  Stripe.COM  ",
                "action": "set",
                "level": "trusted",
                "note": "Billing partner"
            }
        }
    });
    assert_eq!(
        handle_line(&upsert_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    // Delete via level="default"
    let clear_via_level = json!({
        "jsonrpc": "2.0",
        "id": 42,
        "method": "tools/call",
        "params": {
            "name": "plume_set_domain_policy",
            "arguments": {
                "domain": "Evil.Example.Org",
                "level": "default"
            }
        }
    });
    assert_eq!(
        handle_line(&clear_via_level.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    // Delete via action="delete"
    let delete_via_action = json!({
        "jsonrpc": "2.0",
        "id": 43,
        "method": "tools/call",
        "params": {
            "name": "plume_set_domain_policy",
            "arguments": {
                "domain": "spam.net",
                "action": "delete"
            }
        }
    });
    assert_eq!(
        handle_line(&delete_via_action.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 3);
    assert_eq!(
        calls[0],
        (
            "security.upsert_policy".to_owned(),
            json!({ "domain": "stripe.com", "level": "trusted", "note": "Billing partner" })
        )
    );
    assert_eq!(
        calls[1],
        (
            "security.delete_policy".to_owned(),
            json!({ "domain": "evil.example.org" })
        )
    );
    assert_eq!(
        calls[2],
        (
            "security.delete_policy".to_owned(),
            json!({ "domain": "spam.net" })
        )
    );
}

#[tokio::test]
async fn tempmail_list_read_and_create_validate_clamp_and_truncate() {
    let msgs: Vec<Value> = (0..30)
        .map(|i| {
            json!({
                "id": format!("tm-{i}"),
                "alias_id": "alias-1",
                "from_addr": "verify@example.com",
                "subject": "Code",
                "text_body": "Verification body content that is longer than twenty chars",
                "html_body": "<p>HTML body longer than twenty chars</p>",
                "otp_code": "123456",
                "received_at_ts": 1_700_000_000 + i
            })
        })
        .collect();
    let backend = SecurityOpsMockBackend::default()
        .with_response(
            "tempmail.list",
            json!([{ "id": "alias-1", "address": "a@tmp.plume" }]),
        )
        .with_response("tempmail.messages", Value::Array(msgs))
        .with_response(
            "tempmail.create",
            json!({ "id": "alias-2", "address": "dev_1@tmp.plume" }),
        );

    let ro_cfg = McpServerConfig {
        allow_triage: false,
        allow_send: false,
        max_body_chars: 20,
    };

    // List tempmail
    let list_req = json!({
        "jsonrpc": "2.0",
        "id": 50,
        "method": "tools/call",
        "params": { "name": "plume_list_tempmail", "arguments": {} }
    });
    assert_eq!(
        handle_line(&list_req.to_string(), &ro_cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    // Read tempmail messages: clamps limit and truncates body
    let read_req = json!({
        "jsonrpc": "2.0",
        "id": 51,
        "method": "tools/call",
        "params": {
            "name": "plume_read_tempmail_messages",
            "arguments": { "alias_id": "alias-1", "limit": 5, "max_body_chars": 999 }
        }
    });
    let read_resp = handle_line(&read_req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(read_resp["result"]["isError"], false);
    let items: Vec<Value> =
        serde_json::from_str(read_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(items.len(), 5);
    assert_eq!(items[0]["body_truncated"], true);
    assert!(
        items[0]["text_body"]
            .as_str()
            .unwrap()
            .ends_with("... [truncated]")
    );
    assert!(
        items[0]["html_body"]
            .as_str()
            .unwrap()
            .ends_with("... [truncated]")
    );

    // Create tempmail under triage cfg
    let triage_cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    // Invalid prefix rejected before RPC
    for bad_prefix in ["bad prefix", "user@bad", "a.b", &"x".repeat(33)] {
        let bad_req = json!({
            "jsonrpc": "2.0",
            "id": 52,
            "method": "tools/call",
            "params": {
                "name": "plume_create_tempmail",
                "arguments": { "prefix": bad_prefix }
            }
        });
        assert_eq!(
            handle_line(&bad_req.to_string(), &triage_cfg, &backend)
                .await
                .unwrap()["result"]["isError"],
            true,
            "expected prefix '{bad_prefix}' to be rejected"
        );
    }

    // Valid create clamps ttl_secs (60 -> 300, 999999 -> 86400)
    let create_low = json!({
        "jsonrpc": "2.0",
        "id": 53,
        "method": "tools/call",
        "params": {
            "name": "plume_create_tempmail",
            "arguments": {
                "prefix": "dev_test-1",
                "domain": "Temp.Example.COM",
                "note": "CI signup",
                "ttl_secs": 60
            }
        }
    });
    let create_high = json!({
        "jsonrpc": "2.0",
        "id": 54,
        "method": "tools/call",
        "params": {
            "name": "plume_create_tempmail",
            "arguments": { "ttl_secs": 999_999 }
        }
    });
    assert_eq!(
        handle_line(&create_low.to_string(), &triage_cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );
    assert_eq!(
        handle_line(&create_high.to_string(), &triage_cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 4);
    assert_eq!(calls[0], ("tempmail.list".to_owned(), json!({})));
    assert_eq!(
        calls[1],
        (
            "tempmail.messages".to_owned(),
            json!({ "alias_id": "alias-1" })
        )
    );
    assert_eq!(
        calls[2],
        (
            "tempmail.create".to_owned(),
            json!({
                "domain": "temp.example.com",
                "prefix": "dev_test-1",
                "note": "CI signup",
                "ttl_secs": 300
            })
        )
    );
    assert_eq!(
        calls[3],
        (
            "tempmail.create".to_owned(),
            json!({
                "domain": null,
                "prefix": null,
                "note": null,
                "ttl_secs": 86400
            })
        )
    );
}

#[tokio::test]
async fn security_ops_resources_list_and_read() {
    let backend = SecurityOpsMockBackend::default()
        .with_response("security.audit_inbox", json!({ "grade": "A" }))
        .with_response(
            "security.list_policies",
            json!([{ "domain": "stripe.com" }]),
        )
        .with_response("tempmail.list", json!([{ "id": "alias-1" }]));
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
    for expected in [
        "plume://security/audit",
        "plume://security/policies",
        "plume://tempmail/aliases",
    ] {
        assert!(uris.contains(&expected), "missing resource {expected}");
    }

    for uri in [
        "plume://security/audit",
        "plume://security/policies",
        "plume://tempmail/aliases",
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 61,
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
        (
            "security.audit_inbox".to_owned(),
            json!({ "account_id": null, "limit": 200, "max_findings": 20 })
        )
    );
    assert_eq!(
        calls[1],
        (
            "security.list_policies".to_owned(),
            json!({ "level": null })
        )
    );
    assert_eq!(calls[2], ("tempmail.list".to_owned(), json!({})));
}

#[tokio::test]
async fn validation_rejects_bad_numeric_and_missing_required_params() {
    let backend = SecurityOpsMockBackend::default();
    let cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    for (tool, args) in [
        ("plume_security_audit", json!({ "limit": -5 })),
        ("plume_privacy_stats", json!({ "top_limit": "ten" })),
        ("plume_read_tempmail_messages", json!({ "alias_id": "   " })),
        ("plume_set_domain_policy", json!({ "domain": "stripe.com" })),
        (
            "plume_set_domain_policy",
            json!({ "domain": "stripe.com", "action": "set" }),
        ),
        (
            "plume_set_domain_policy",
            json!({ "domain": "stripe.com", "action": "drop" }),
        ),
        (
            "plume_create_tempmail",
            json!({ "domain": "https://bad.com", "ttl_secs": 3600 }),
        ),
        ("plume_create_tempmail", json!({ "ttl_secs": -1 })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 90,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected {tool} with {args} to fail validation"
        );
    }
    assert!(
        backend.recorded_calls().is_empty(),
        "invalid parameters must fail before reaching RPC backend"
    );
}
