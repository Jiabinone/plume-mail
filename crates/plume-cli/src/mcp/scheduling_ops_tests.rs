use crate::mcp::handle_line;
use crate::mcp::scheduling_ops::{read_scheduling_ops_resource, scheduling_ops_tool_tier};
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend, ToolTier};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct SchedulingOpsMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl SchedulingOpsMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for SchedulingOpsMockBackend {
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

fn ro_cfg() -> McpServerConfig {
    McpServerConfig::default()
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

#[test]
fn scheduling_ops_tool_tiers_match_spec() {
    for name in [
        "plume_list_recurring",
        "plume_list_recurring_runs",
        "plume_preview_recurring",
        "plume_list_ooo",
        "plume_get_ooo",
        "plume_preview_ooo",
        "plume_list_ooo_log",
    ] {
        assert_eq!(
            scheduling_ops_tool_tier(name),
            Some(ToolTier::ReadOnly),
            "expected ReadOnly for {name}"
        );
    }

    for name in [
        "plume_set_recurring_paused",
        "plume_delete_recurring",
        "plume_set_ooo",
        "plume_clear_ooo_log",
    ] {
        assert_eq!(
            scheduling_ops_tool_tier(name),
            Some(ToolTier::Triage),
            "expected Triage for {name}"
        );
    }

    for name in ["plume_upsert_recurring", "plume_run_recurring_now"] {
        assert_eq!(
            scheduling_ops_tool_tier(name),
            Some(ToolTier::Send),
            "expected Send for {name}"
        );
    }

    assert_eq!(scheduling_ops_tool_tier("plume_unknown_tool"), None);
}

#[tokio::test]
async fn scheduling_ops_tools_list_respects_permission_tiers() {
    let backend = SchedulingOpsMockBackend::default();

    let list_names = |cfg: McpServerConfig| {
        let backend = backend.clone();
        async move {
            let resp = handle_line(
                r#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#,
                &cfg,
                &backend,
            )
            .await
            .unwrap();
            resp["result"]["tools"]
                .as_array()
                .unwrap()
                .iter()
                .filter_map(|t| t["name"].as_str().map(str::to_owned))
                .collect::<Vec<_>>()
        }
    };

    let ro = list_names(ro_cfg()).await;
    let triage = list_names(triage_cfg()).await;
    let send_only = list_names(send_only_cfg()).await;
    let full = list_names(full_cfg()).await;

    let ro_expected = [
        "plume_list_recurring",
        "plume_list_recurring_runs",
        "plume_preview_recurring",
        "plume_list_ooo",
        "plume_get_ooo",
        "plume_preview_ooo",
        "plume_list_ooo_log",
    ];
    let triage_expected = [
        "plume_set_recurring_paused",
        "plume_delete_recurring",
        "plume_set_ooo",
        "plume_clear_ooo_log",
    ];
    let send_expected = ["plume_upsert_recurring", "plume_run_recurring_now"];

    for name in ro_expected {
        assert!(ro.iter().any(|n| n == name), "ro missing {name}");
        assert!(triage.iter().any(|n| n == name), "triage missing {name}");
        assert!(
            send_only.iter().any(|n| n == name),
            "send_only missing {name}"
        );
        assert!(full.iter().any(|n| n == name), "full missing {name}");
    }

    for name in triage_expected {
        assert!(!ro.iter().any(|n| n == name), "ro exposed {name}");
        assert!(triage.iter().any(|n| n == name), "triage missing {name}");
        assert!(
            !send_only.iter().any(|n| n == name),
            "send_only exposed {name}"
        );
        assert!(full.iter().any(|n| n == name), "full missing {name}");
    }

    for name in send_expected {
        assert!(!ro.iter().any(|n| n == name), "ro exposed {name}");
        assert!(!triage.iter().any(|n| n == name), "triage exposed {name}");
        assert!(
            send_only.iter().any(|n| n == name),
            "send_only missing {name}"
        );
        assert!(full.iter().any(|n| n == name), "full missing {name}");
    }
}

#[tokio::test]
async fn scheduling_ops_denies_insufficient_permissions_without_calling_backend() {
    let backend = SchedulingOpsMockBackend::default();

    for (tool, args) in [
        (
            "plume_set_recurring_paused",
            json!({ "id": "s1", "paused": true }),
        ),
        ("plume_delete_recurring", json!({ "id": "s1" })),
        (
            "plume_set_ooo",
            json!({ "config": { "account_id": "work", "enabled": true } }),
        ),
        ("plume_clear_ooo_log", json!({ "account_id": "work" })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 10,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &ro_cfg(), &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("--allow-triage"), "unexpected error: {text}");
    }

    for (tool, args) in [
        (
            "plume_upsert_recurring",
            json!({ "schedule": { "account_id": "work", "title": "Weekly" } }),
        ),
        ("plume_run_recurring_now", json!({ "id": "s1" })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 11,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &triage_cfg(), &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("--allow-send"), "unexpected error: {text}");
    }

    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn readonly_recurring_and_ooo_tools_dispatch_and_clamp_bounds() {
    let backend = SchedulingOpsMockBackend::default()
        .with_response("recurring.list", json!({ "schedules": [] }))
        .with_response("recurring.list_runs", json!({ "runs": [] }))
        .with_response("recurring.preview", json!({ "timestamps": [1700000000] }))
        .with_response("accounts.list_ooo", json!({ "configs": [] }))
        .with_response(
            "accounts.get_ooo",
            json!({ "account_id": "work", "enabled": false }),
        )
        .with_response(
            "accounts.preview_ooo",
            json!({ "account_id": "work", "eligible_count": 1, "skipped_count": 0, "items": [] }),
        )
        .with_response("accounts.list_ooo_log", json!({ "entries": [] }));
    let cfg = ro_cfg();

    let schedule_obj = json!({
        "id": "",
        "account_id": "work",
        "title": "Monday Check-in",
        "to": [{ "address": "team@example.com" }],
        "subject": "Check-in",
        "cadence": "weekly",
        "hour": 9,
        "minute": 0
    });
    let ooo_override = json!({
        "account_id": "work",
        "enabled": true,
        "subject_prefix": "OOO:"
    });

    let cases = [
        (20, "plume_list_recurring", json!({})),
        (
            21,
            "plume_list_recurring",
            json!({ "account_id": "  work  " }),
        ),
        (
            22,
            "plume_list_recurring_runs",
            json!({ "schedule_id": " s1 " }),
        ),
        (
            23,
            "plume_list_recurring_runs",
            json!({ "schedule_id": "s1", "limit": 0 }),
        ),
        (
            24,
            "plume_list_recurring_runs",
            json!({ "schedule_id": "s1", "limit": 999 }),
        ),
        (
            25,
            "plume_preview_recurring",
            json!({ "schedule": schedule_obj }),
        ),
        (
            26,
            "plume_preview_recurring",
            json!({ "schedule": schedule_obj, "count": 99, "from_ts": 1700000000 }),
        ),
        (27, "plume_list_ooo", json!({})),
        (28, "plume_get_ooo", json!({ "account_id": "  work " })),
        (29, "plume_preview_ooo", json!({ "account_id": "work" })),
        (
            30,
            "plume_preview_ooo",
            json!({ "account_id": "work", "config": ooo_override, "limit": 500 }),
        ),
        (31, "plume_list_ooo_log", json!({ "account_id": " gmail " })),
        (
            32,
            "plume_list_ooo_log",
            json!({ "account_id": "gmail", "limit": 0 }),
        ),
        (
            33,
            "plume_list_ooo_log",
            json!({ "account_id": "gmail", "limit": 999 }),
        ),
    ];

    for (id, tool, args) in cases {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], false,
            "failed tool {tool} id={id}"
        );
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("recurring.list".to_owned(), json!({})),
            ("recurring.list".to_owned(), json!({ "account_id": "work" })),
            (
                "recurring.list_runs".to_owned(),
                json!({ "schedule_id": "s1", "limit": 50 })
            ),
            (
                "recurring.list_runs".to_owned(),
                json!({ "schedule_id": "s1", "limit": 1 })
            ),
            (
                "recurring.list_runs".to_owned(),
                json!({ "schedule_id": "s1", "limit": 200 })
            ),
            (
                "recurring.preview".to_owned(),
                json!({ "schedule": schedule_obj, "count": 5 })
            ),
            (
                "recurring.preview".to_owned(),
                json!({ "schedule": schedule_obj, "count": 20, "from_ts": 1700000000 })
            ),
            ("accounts.list_ooo".to_owned(), json!({})),
            (
                "accounts.get_ooo".to_owned(),
                json!({ "account_id": "work" })
            ),
            (
                "accounts.preview_ooo".to_owned(),
                json!({ "account_id": "work", "limit": 20 })
            ),
            (
                "accounts.preview_ooo".to_owned(),
                json!({ "account_id": "work", "config": ooo_override, "limit": 100 })
            ),
            (
                "accounts.list_ooo_log".to_owned(),
                json!({ "account_id": "gmail", "limit": 50 })
            ),
            (
                "accounts.list_ooo_log".to_owned(),
                json!({ "account_id": "gmail", "limit": 1 })
            ),
            (
                "accounts.list_ooo_log".to_owned(),
                json!({ "account_id": "gmail", "limit": 200 })
            ),
        ]
    );
}

#[tokio::test]
async fn triage_and_send_tools_dispatch_exact_rpcs() {
    let backend = SchedulingOpsMockBackend::default();
    let cfg = full_cfg();

    let schedule_obj = json!({
        "id": "",
        "account_id": "work",
        "title": "Friday Digest",
        "to": [{ "address": "team@example.com" }],
        "subject": "Digest",
        "cadence": "weekly",
        "hour": 17,
        "minute": 0
    });
    let ooo_cfg = json!({
        "account_id": "work",
        "enabled": true,
        "body_template": "Away until Monday."
    });

    for (id, tool, args) in [
        (
            40,
            "plume_set_recurring_paused",
            json!({ "id": "  sched-1  ", "paused": true }),
        ),
        (41, "plume_delete_recurring", json!({ "id": " sched-2 " })),
        (42, "plume_set_ooo", json!({ "config": ooo_cfg })),
        (43, "plume_clear_ooo_log", json!({ "account_id": " work " })),
        (
            44,
            "plume_clear_ooo_log",
            json!({ "account_id": "work", "sender_addr": "  bob@example.com " }),
        ),
        (
            45,
            "plume_upsert_recurring",
            json!({ "schedule": schedule_obj }),
        ),
        (46, "plume_run_recurring_now", json!({ "id": " sched-3 " })),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], false, "failed tool {tool}");
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "recurring.set_paused".to_owned(),
                json!({ "id": "sched-1", "paused": true })
            ),
            ("recurring.delete".to_owned(), json!({ "id": "sched-2" })),
            ("accounts.set_ooo".to_owned(), json!({ "config": ooo_cfg })),
            (
                "accounts.clear_ooo_log".to_owned(),
                json!({ "account_id": "work" })
            ),
            (
                "accounts.clear_ooo_log".to_owned(),
                json!({ "account_id": "work", "sender_addr": "bob@example.com" })
            ),
            (
                "recurring.upsert".to_owned(),
                json!({ "schedule": schedule_obj })
            ),
            ("recurring.run_now".to_owned(), json!({ "id": "sched-3" })),
        ]
    );
}

#[tokio::test]
async fn scheduling_ops_rejects_invalid_inputs_before_calling_backend() {
    let backend = SchedulingOpsMockBackend::default();
    let cfg = full_cfg();

    let invalid_cases = [
        ("plume_list_recurring", json!({ "account_id": "   " })),
        ("plume_list_recurring", json!({ "account_id": 123 })),
        ("plume_list_recurring_runs", json!({})),
        ("plume_list_recurring_runs", json!({ "schedule_id": "  " })),
        (
            "plume_list_recurring_runs",
            json!({ "schedule_id": "s1", "limit": -5 }),
        ),
        ("plume_preview_recurring", json!({})),
        (
            "plume_preview_recurring",
            json!({ "schedule": "not-an-object" }),
        ),
        (
            "plume_preview_recurring",
            json!({ "schedule": [], "count": 5 }),
        ),
        (
            "plume_preview_recurring",
            json!({ "schedule": { "title": "x" }, "from_ts": "bad" }),
        ),
        ("plume_get_ooo", json!({})),
        ("plume_get_ooo", json!({ "account_id": "" })),
        ("plume_preview_ooo", json!({ "account_id": "  " })),
        (
            "plume_preview_ooo",
            json!({ "account_id": "work", "config": "bad" }),
        ),
        (
            "plume_preview_ooo",
            json!({ "account_id": "work", "limit": "many" }),
        ),
        ("plume_list_ooo_log", json!({})),
        ("plume_list_ooo_log", json!({ "account_id": "\t" })),
        ("plume_set_recurring_paused", json!({ "id": "s1" })),
        (
            "plume_set_recurring_paused",
            json!({ "id": "  ", "paused": true }),
        ),
        (
            "plume_set_recurring_paused",
            json!({ "id": "s1", "paused": "yes" }),
        ),
        ("plume_delete_recurring", json!({ "id": "" })),
        ("plume_set_ooo", json!({})),
        ("plume_set_ooo", json!({ "config": [1, 2, 3] })),
        ("plume_clear_ooo_log", json!({ "account_id": "" })),
        (
            "plume_clear_ooo_log",
            json!({ "account_id": "work", "sender_addr": "  " }),
        ),
        ("plume_upsert_recurring", json!({})),
        ("plume_upsert_recurring", json!({ "schedule": 42 })),
        ("plume_run_recurring_now", json!({ "id": "  " })),
    ];

    for (tool, bad_args) in invalid_cases {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 99,
            "method": "tools/call",
            "params": { "name": tool, "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected validation error for {tool} with {bad_args}"
        );
    }

    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn scheduling_ops_resources_list_read_and_unknown_uri() {
    let backend = SchedulingOpsMockBackend::default()
        .with_response("recurring.list", json!({ "schedules": [{ "id": "s1" }] }))
        .with_response(
            "accounts.list_ooo",
            json!({ "configs": [{ "account_id": "work" }] }),
        );
    let cfg = ro_cfg();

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
    assert!(uris.contains(&"plume://automation/recurring"));
    assert!(uris.contains(&"plume://accounts/ooo"));

    for (id, uri) in [
        (61, "plume://automation/recurring"),
        (62, "plume://accounts/ooo"),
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

    assert!(
        read_scheduling_ops_resource("plume://unknown/resource", &backend)
            .await
            .is_none()
    );

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("recurring.list".to_owned(), json!({})),
            ("accounts.list_ooo".to_owned(), json!({})),
        ]
    );
}
