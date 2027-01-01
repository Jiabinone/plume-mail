use crate::mcp::handle_line;
use crate::mcp::hygiene_ops::{hygiene_ops_tool_tier, read_hygiene_ops_resource};
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend, ToolTier};
use plume_protocol::{RpcRequest, STORAGE_EVICT_CACHE_MAX_IDS};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct HygieneOpsMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl HygieneOpsMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for HygieneOpsMockBackend {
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
fn hygiene_ops_tool_tiers_match_spec() {
    for name in [
        "plume_storage_space_hogs",
        "plume_scan_duplicates",
        "plume_list_muted_threads",
        "plume_get_outbox_request",
    ] {
        assert_eq!(
            hygiene_ops_tool_tier(name),
            Some(ToolTier::ReadOnly),
            "expected ReadOnly for {name}"
        );
    }

    for name in [
        "plume_evict_message_cache",
        "plume_cleanup_duplicates",
        "plume_prune_cache",
        "plume_vacuum_storage",
        "plume_discard_outbox",
    ] {
        assert_eq!(
            hygiene_ops_tool_tier(name),
            Some(ToolTier::Triage),
            "expected Triage for {name}"
        );
    }

    assert_eq!(
        hygiene_ops_tool_tier("plume_retry_outbox"),
        Some(ToolTier::Send),
        "plume_retry_outbox must strictly require Send tier"
    );
    assert_eq!(hygiene_ops_tool_tier("plume_unknown_hygiene"), None);
}

#[tokio::test]
async fn hygiene_ops_tools_list_respects_permission_tiers() {
    let backend = HygieneOpsMockBackend::default();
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
        "plume_storage_space_hogs",
        "plume_scan_duplicates",
        "plume_list_muted_threads",
        "plume_get_outbox_request",
    ];
    let triage_expected = [
        "plume_evict_message_cache",
        "plume_cleanup_duplicates",
        "plume_prune_cache",
        "plume_vacuum_storage",
        "plume_discard_outbox",
    ];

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

    assert!(!ro.iter().any(|n| n == "plume_retry_outbox"));
    assert!(!triage.iter().any(|n| n == "plume_retry_outbox"));
    assert!(send_only.iter().any(|n| n == "plume_retry_outbox"));
    assert!(full.iter().any(|n| n == "plume_retry_outbox"));
}

#[tokio::test]
async fn hygiene_ops_denies_insufficient_permissions_without_calling_backend() {
    let backend = HygieneOpsMockBackend::default();

    for (tool, args) in [
        (
            "plume_evict_message_cache",
            json!({ "message_ids": ["m1"] }),
        ),
        ("plume_cleanup_duplicates", json!({ "message_ids": ["m2"] })),
        ("plume_prune_cache", json!({ "older_than_days": 30 })),
        ("plume_vacuum_storage", json!({})),
        ("plume_discard_outbox", json!({ "outbox_id": "obx-1" })),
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

    for cfg in [ro_cfg(), triage_cfg()] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 11,
            "method": "tools/call",
            "params": { "name": "plume_retry_outbox", "arguments": { "outbox_id": "obx-1" } }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
        let text = resp["result"]["content"][0]["text"].as_str().unwrap();
        assert!(text.contains("--allow-send"), "unexpected error: {text}");
    }

    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn readonly_hygiene_tools_dispatch_and_clamp_bounds() {
    let backend = HygieneOpsMockBackend::default()
        .with_response(
            "storage.space_hogs",
            json!({ "top_messages": [], "top_senders": [], "total_reclaimable_bytes": 0 }),
        )
        .with_response(
            "storage.scan_duplicates",
            json!({ "total_groups": 0, "total_redundant_copies": 0, "total_reclaimable_bytes": 0, "groups": [] }),
        )
        .with_response("threads.list_muted", json!(["thr-1", "thr-2"]))
        .with_response(
            "outbox.get_request",
            json!({
                "item": { "id": "obx-1", "status": "failed" },
                "request": { "account_id": "work", "subject": "Retry me" }
            }),
        );
    let cfg = ro_cfg();

    for (id, tool, args) in [
        (20, "plume_storage_space_hogs", json!({})),
        (
            21,
            "plume_storage_space_hogs",
            json!({ "account_id": " work ", "limit": 0 }),
        ),
        (22, "plume_storage_space_hogs", json!({ "limit": 999 })),
        (23, "plume_scan_duplicates", json!({})),
        (
            24,
            "plume_scan_duplicates",
            json!({ "account_id": " gmail ", "limit": 0 }),
        ),
        (25, "plume_scan_duplicates", json!({ "limit": 500 })),
        (26, "plume_list_muted_threads", json!({})),
        (
            27,
            "plume_get_outbox_request",
            json!({ "outbox_id": "  obx-1  " }),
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
            "failed tool {tool} id={id}"
        );
    }

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("storage.space_hogs".to_owned(), json!({ "limit": 10 })),
            (
                "storage.space_hogs".to_owned(),
                json!({ "account_id": "work", "limit": 1 })
            ),
            ("storage.space_hogs".to_owned(), json!({ "limit": 100 })),
            ("storage.scan_duplicates".to_owned(), json!({ "limit": 50 })),
            (
                "storage.scan_duplicates".to_owned(),
                json!({ "account_id": "gmail", "limit": 1 })
            ),
            (
                "storage.scan_duplicates".to_owned(),
                json!({ "limit": 200 })
            ),
            ("threads.list_muted".to_owned(), json!({})),
            (
                "outbox.get_request".to_owned(),
                json!({ "outbox_id": "obx-1" })
            ),
        ]
    );
}

#[tokio::test]
async fn triage_and_send_hygiene_tools_dispatch_exact_rpcs() {
    let backend = HygieneOpsMockBackend::default();
    let cfg = full_cfg();

    for (id, tool, args) in [
        (
            30,
            "plume_evict_message_cache",
            json!({ "message_ids": [" m1 ", "m2"] }),
        ),
        (
            31,
            "plume_cleanup_duplicates",
            json!({ "message_ids": [" dup-1 ", "dup-2"] }),
        ),
        (
            32,
            "plume_prune_cache",
            json!({ "older_than_days": 14, "prune_attachments": true, "include_ai_cache": true }),
        ),
        (
            33,
            "plume_prune_cache",
            json!({ "prune_attachments": false }),
        ),
        (34, "plume_vacuum_storage", json!({})),
        (
            35,
            "plume_discard_outbox",
            json!({ "outbox_id": " obx-dead " }),
        ),
        (
            36,
            "plume_retry_outbox",
            json!({ "outbox_id": " obx-fail " }),
        ),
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
                "storage.evict_message_cache".to_owned(),
                json!({ "message_ids": ["m1", "m2"] })
            ),
            (
                "storage.cleanup_duplicates".to_owned(),
                json!({ "message_ids": ["dup-1", "dup-2"] })
            ),
            (
                "storage.prune_cache".to_owned(),
                json!({
                    "older_than_days": 14,
                    "include_ai_cache": true,
                    "ai_cache_only": null
                })
            ),
            (
                "storage.prune_cache".to_owned(),
                json!({
                    "older_than_days": null,
                    "include_ai_cache": null,
                    "ai_cache_only": true
                })
            ),
            ("storage.vacuum".to_owned(), json!({})),
            (
                "outbox.discard".to_owned(),
                json!({ "outbox_id": "obx-dead" })
            ),
            (
                "outbox.retry".to_owned(),
                json!({ "outbox_id": "obx-fail" })
            ),
        ]
    );
}

#[tokio::test]
async fn hygiene_ops_rejects_invalid_inputs_before_calling_backend() {
    let backend = HygieneOpsMockBackend::default();
    let cfg = full_cfg();
    let oversized_ids: Vec<String> = (0..=STORAGE_EVICT_CACHE_MAX_IDS)
        .map(|i| format!("m-{i}"))
        .collect();

    let invalid_cases = [
        ("plume_storage_space_hogs", json!({ "account_id": "   " })),
        ("plume_storage_space_hogs", json!({ "limit": -1 })),
        ("plume_scan_duplicates", json!({ "account_id": "" })),
        ("plume_scan_duplicates", json!({ "limit": "many" })),
        ("plume_get_outbox_request", json!({})),
        ("plume_get_outbox_request", json!({ "outbox_id": "  " })),
        ("plume_evict_message_cache", json!({})),
        ("plume_evict_message_cache", json!({ "message_ids": [] })),
        (
            "plume_evict_message_cache",
            json!({ "message_ids": ["  "] }),
        ),
        ("plume_evict_message_cache", json!({ "message_ids": [123] })),
        (
            "plume_evict_message_cache",
            json!({ "message_ids": oversized_ids }),
        ),
        ("plume_cleanup_duplicates", json!({ "message_ids": [] })),
        ("plume_cleanup_duplicates", json!({ "message_ids": ["\t"] })),
        (
            "plume_prune_cache",
            json!({ "prune_attachments": false, "older_than_days": 7 }),
        ),
        (
            "plume_prune_cache",
            json!({ "prune_attachments": false, "include_ai_cache": false }),
        ),
        ("plume_prune_cache", json!({ "older_than_days": -5 })),
        ("plume_prune_cache", json!({ "prune_attachments": "no" })),
        ("plume_discard_outbox", json!({ "outbox_id": "" })),
        ("plume_retry_outbox", json!({})),
        ("plume_retry_outbox", json!({ "outbox_id": "   " })),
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
async fn hygiene_ops_resources_list_read_and_unknown_uri() {
    let backend = HygieneOpsMockBackend::default()
        .with_response(
            "storage.scan_duplicates",
            json!({ "total_groups": 1, "total_redundant_copies": 1, "total_reclaimable_bytes": 1024, "groups": [] }),
        )
        .with_response("threads.list_muted", json!(["thr-muted-1"]));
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
    assert!(uris.contains(&"plume://storage/duplicates"));
    assert!(uris.contains(&"plume://threads/muted"));

    for (id, uri) in [
        (61, "plume://storage/duplicates"),
        (62, "plume://threads/muted"),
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
        read_hygiene_ops_resource("plume://unknown/hygiene", &backend)
            .await
            .is_none()
    );

    assert_eq!(
        backend.recorded_calls(),
        vec![
            ("storage.scan_duplicates".to_owned(), json!({})),
            ("threads.list_muted".to_owned(), json!({})),
        ]
    );
}
