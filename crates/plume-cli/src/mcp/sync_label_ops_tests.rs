use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct SyncLabelMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Result<Value, String>>>>,
}

impl SyncLabelMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned
            .lock()
            .unwrap()
            .insert(method.to_owned(), Ok(val));
        self
    }

    fn with_error(self, method: &str, err: &str) -> Self {
        self.canned
            .lock()
            .unwrap()
            .insert(method.to_owned(), Err(err.to_owned()));
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for SyncLabelMockBackend {
    fn call<'a>(
        &'a self,
        req: &'a RpcRequest,
    ) -> Pin<Box<dyn Future<Output = Result<Value, String>> + 'a>> {
        let method = req.method.clone();
        let params = req.params.clone();
        self.calls.lock().unwrap().push((method.clone(), params));
        let canned = self.canned.lock().unwrap().get(&method).cloned();
        Box::pin(async move {
            match canned {
                Some(res) => res,
                None => Ok(json!({ "ok": true, "method": method })),
            }
        })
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
async fn sync_label_ops_tools_list_and_gating_respect_permission_tiers() {
    let backend = SyncLabelMockBackend::default();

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
    assert!(ro_names.contains(&"plume_list_sync_activity"));
    for hidden in [
        "plume_clear_sync_activity",
        "plume_upsert_label",
        "plume_delete_label",
        "plume_merge_labels",
        "plume_reorder_labels",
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
        "plume_list_sync_activity",
        "plume_clear_sync_activity",
        "plume_upsert_label",
        "plume_delete_label",
        "plume_merge_labels",
        "plume_reorder_labels",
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
        "plume_clear_sync_activity",
        "plume_upsert_label",
        "plume_delete_label",
        "plume_merge_labels",
        "plume_reorder_labels",
    ] {
        assert!(
            !send_names.contains(&hidden),
            "unexpected triage tool in send-only mode: {hidden}"
        );
    }

    for (id, tool, args) in [
        (10, "plume_clear_sync_activity", json!({ "confirm": true })),
        (
            11,
            "plume_upsert_label",
            json!({ "label": { "id": "lbl-1", "name": "Receipts", "color": "teal" } }),
        ),
        (12, "plume_delete_label", json!({ "id": "lbl-1" })),
        (
            13,
            "plume_merge_labels",
            json!({ "source_label_ids": ["lbl-a"], "target_label_id": "lbl-b" }),
        ),
        (
            14,
            "plume_reorder_labels",
            json!({ "label_ids": ["lbl-b", "lbl-a"] }),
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
async fn list_sync_activity_validates_filters_clamps_limit_and_forwards_rpc() {
    let backend = SyncLabelMockBackend::default().with_response(
        "sync.activity_log",
        json!({
            "generated_at_ts": 1700000000,
            "summary": { "total_count": 1, "success_count": 1, "warn_count": 0, "error_count": 0 },
            "entries": []
        }),
    );
    let ro_cfg = McpServerConfig::default();

    for bad_args in [
        json!({ "account_id": "" }),
        json!({ "account_id": "   " }),
        json!({ "account_id": 42 }),
        json!({ "level": "debug" }),
        json!({ "level": "" }),
        json!({ "level": 1 }),
        json!({ "limit": "50" }),
        json!({ "limit": -5 }),
        json!({ "limit": true }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 20,
            "method": "tools/call",
            "params": { "name": "plume_list_sync_activity", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &ro_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for {bad_args}"
        );
    }
    assert!(backend.recorded_calls().is_empty());

    let cases = [
        (
            21,
            json!({}),
            json!({ "account_id": null, "level": null, "limit": 100 }),
        ),
        (
            22,
            json!({ "account_id": " work ", "level": "warn", "limit": 0 }),
            json!({ "account_id": "work", "level": "warn", "limit": 1 }),
        ),
        (
            23,
            json!({ "level": "error", "limit": 999 }),
            json!({ "account_id": null, "level": "error", "limit": 250 }),
        ),
        (
            24,
            json!({ "level": "info", "limit": 40 }),
            json!({ "account_id": null, "level": "info", "limit": 40 }),
        ),
    ];

    for (id, args, expected_params) in cases {
        let req = json!({
            "jsonrpc": "2.0",
            "id": id,
            "method": "tools/call",
            "params": { "name": "plume_list_sync_activity", "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &ro_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], false);
        let latest = backend.recorded_calls().last().unwrap().clone();
        assert_eq!(latest, ("sync.activity_log".to_owned(), expected_params));
    }
}

#[tokio::test]
async fn clear_sync_activity_enforces_confirm_true_and_forwards_optional_account() {
    let backend = SyncLabelMockBackend::default()
        .with_response("sync.clear_activity_log", json!({ "cleared_count": 7 }));
    let cfg = triage_cfg();

    for bad_args in [
        json!({}),
        json!({ "confirm": false }),
        json!({ "confirm": "true" }),
        json!({ "account_id": "work" }),
        json!({ "account_id": "   ", "confirm": true }),
        json!({ "account_id": 123, "confirm": true }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 30,
            "method": "tools/call",
            "params": { "name": "plume_clear_sync_activity", "arguments": bad_args }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(resp["result"]["isError"], true);
        if bad_args.get("confirm").and_then(Value::as_bool) != Some(true) {
            let text = resp["result"]["content"][0]["text"].as_str().unwrap();
            assert!(
                text.contains("confirm: true"),
                "expected confirm guard error, got: {text}"
            );
        }
    }
    assert!(backend.recorded_calls().is_empty());

    let clear_all = json!({
        "jsonrpc": "2.0",
        "id": 31,
        "method": "tools/call",
        "params": { "name": "plume_clear_sync_activity", "arguments": { "confirm": true } }
    });
    assert_eq!(
        handle_line(&clear_all.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let clear_one = json!({
        "jsonrpc": "2.0",
        "id": 32,
        "method": "tools/call",
        "params": {
            "name": "plume_clear_sync_activity",
            "arguments": { "account_id": " personal ", "confirm": true }
        }
    });
    assert_eq!(
        handle_line(&clear_one.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "sync.clear_activity_log".to_owned(),
                json!({ "account_id": null })
            ),
            (
                "sync.clear_activity_log".to_owned(),
                json!({ "account_id": "personal" })
            ),
        ]
    );
}

#[tokio::test]
async fn upsert_and_delete_label_validate_fields_and_forward_rpc() {
    let backend = SyncLabelMockBackend::default()
        .with_response(
            "labels.upsert",
            json!({
                "id": "lbl-receipts",
                "name": "Receipts",
                "color": "teal",
                "position": 1,
                "message_count": 12,
                "created_at_ts": 100,
                "updated_at_ts": 200
            }),
        )
        .with_response("labels.delete", json!({ "deleted": true }));
    let cfg = triage_cfg();

    let too_long_name = "标".repeat(49);
    for bad_upsert in [
        json!({}),
        json!({ "label": "not-an-object" }),
        json!({ "label": { "id": "", "name": "Receipts", "color": "teal" } }),
        json!({ "label": { "id": "   ", "name": "Receipts", "color": "teal" } }),
        json!({ "label": { "id": "lbl-1", "name": "  ", "color": "teal" } }),
        json!({ "label": { "id": "lbl-1", "name": "Bad\nName", "color": "teal" } }),
        json!({ "label": { "id": "lbl-1", "name": too_long_name, "color": "teal" } }),
        json!({ "label": { "id": "lbl-1", "name": "Receipts", "color": "" } }),
        json!({ "label": { "id": "lbl-1", "name": "Receipts", "color": "neon-cyan" } }),
        json!({ "label": { "id": "lbl-1", "name": "Receipts" } }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 40,
            "method": "tools/call",
            "params": { "name": "plume_upsert_label", "arguments": bad_upsert }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for upsert: {bad_upsert}"
        );
    }

    for bad_delete in [
        json!({}),
        json!({ "id": "" }),
        json!({ "id": "   " }),
        json!({ "id": 9 }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 41,
            "method": "tools/call",
            "params": { "name": "plume_delete_label", "arguments": bad_delete }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for delete: {bad_delete}"
        );
    }
    assert!(backend.recorded_calls().is_empty());

    let upsert_req = json!({
        "jsonrpc": "2.0",
        "id": 42,
        "method": "tools/call",
        "params": {
            "name": "plume_upsert_label",
            "arguments": {
                "label": {
                    "id": " lbl-receipts ",
                    "name": "  Receipts  ",
                    "color": " TEAL ",
                    "position": 1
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

    let delete_req = json!({
        "jsonrpc": "2.0",
        "id": 43,
        "method": "tools/call",
        "params": {
            "name": "plume_delete_label",
            "arguments": { "id": " lbl-old " }
        }
    });
    assert_eq!(
        handle_line(&delete_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(calls[0].0, "labels.upsert");
    assert_eq!(calls[0].1["label"]["id"], "lbl-receipts");
    assert_eq!(calls[0].1["label"]["name"], "Receipts");
    assert_eq!(calls[0].1["label"]["color"], "teal");
    assert_eq!(calls[0].1["label"]["position"], 1);
    assert_eq!(
        calls[1],
        ("labels.delete".to_owned(), json!({ "id": "lbl-old" }))
    );
}

#[tokio::test]
async fn merge_and_reorder_labels_validate_arrays_and_propagate_daemon_errors() {
    let backend = SyncLabelMockBackend::default()
        .with_response(
            "labels.merge",
            json!({
                "merged_source_count": 2,
                "migrated_links": 5,
                "target_label": {
                    "id": "lbl-receipts",
                    "name": "Receipts",
                    "color": "teal",
                    "position": 0,
                    "message_count": 5,
                    "created_at_ts": 100,
                    "updated_at_ts": 200
                },
                "labels": []
            }),
        )
        .with_error("labels.reorder", "daemon rpc error (-32004): store busy");
    let cfg = triage_cfg();

    for bad_merge in [
        json!({}),
        json!({ "source_label_ids": [], "target_label_id": "lbl-receipts" }),
        json!({ "source_label_ids": ["   "], "target_label_id": "lbl-receipts" }),
        json!({ "source_label_ids": [123], "target_label_id": "lbl-receipts" }),
        json!({ "source_label_ids": ["lbl-receipts"], "target_label_id": "lbl-receipts" }),
        json!({ "source_label_ids": ["lbl-a", "lbl-receipts"], "target_label_id": "lbl-receipts" }),
        json!({ "source_label_ids": ["lbl-a"], "target_label_id": "   " }),
        json!({ "source_label_ids": ["lbl-a"], "target_label_id": "lbl-b", "delete_sources": "yes" }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 50,
            "method": "tools/call",
            "params": { "name": "plume_merge_labels", "arguments": bad_merge }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for merge: {bad_merge}"
        );
    }

    for bad_reorder in [
        json!({}),
        json!({ "label_ids": "lbl-a" }),
        json!({ "label_ids": [] }),
        json!({ "label_ids": ["lbl-a", ""] }),
        json!({ "label_ids": ["lbl-a", "   "] }),
        json!({ "label_ids": ["lbl-a", 42] }),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 51,
            "method": "tools/call",
            "params": { "name": "plume_reorder_labels", "arguments": bad_reorder }
        });
        let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
        assert_eq!(
            resp["result"]["isError"], true,
            "expected error for reorder: {bad_reorder}"
        );
    }
    assert!(backend.recorded_calls().is_empty());

    // Default delete_sources = true
    let merge_default = json!({
        "jsonrpc": "2.0",
        "id": 52,
        "method": "tools/call",
        "params": {
            "name": "plume_merge_labels",
            "arguments": {
                "source_label_ids": [" lbl-receipt ", "lbl-bill", "lbl-receipt"],
                "target_label_id": " lbl-receipts "
            }
        }
    });
    assert_eq!(
        handle_line(&merge_default.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    // Explicit delete_sources = false
    let merge_keep = json!({
        "jsonrpc": "2.0",
        "id": 53,
        "method": "tools/call",
        "params": {
            "name": "plume_merge_labels",
            "arguments": {
                "source_label_ids": ["lbl-a"],
                "target_label_id": "lbl-b",
                "delete_sources": false
            }
        }
    });
    assert_eq!(
        handle_line(&merge_keep.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        false
    );

    // Reorder valid payload + daemon error passthrough
    let reorder_req = json!({
        "jsonrpc": "2.0",
        "id": 54,
        "method": "tools/call",
        "params": {
            "name": "plume_reorder_labels",
            "arguments": { "label_ids": [" lbl-b ", "lbl-a", "lbl-b"] }
        }
    });
    let reorder_resp = handle_line(&reorder_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(reorder_resp["result"]["isError"], true);
    let reorder_err = reorder_resp["result"]["content"][0]["text"]
        .as_str()
        .unwrap();
    assert!(reorder_err.contains("store busy"));

    assert_eq!(
        backend.recorded_calls(),
        vec![
            (
                "labels.merge".to_owned(),
                json!({
                    "source_label_ids": ["lbl-receipt", "lbl-bill"],
                    "target_label_id": "lbl-receipts",
                    "delete_sources": true
                })
            ),
            (
                "labels.merge".to_owned(),
                json!({
                    "source_label_ids": ["lbl-a"],
                    "target_label_id": "lbl-b",
                    "delete_sources": false
                })
            ),
            (
                "labels.reorder".to_owned(),
                json!({ "label_ids": ["lbl-b", "lbl-a"] })
            ),
        ]
    );
}

#[tokio::test]
async fn sync_label_ops_resources_list_and_read() {
    let backend = SyncLabelMockBackend::default().with_response(
        "sync.activity_log",
        json!({
            "generated_at_ts": 1700000000,
            "summary": {
                "total_count": 2,
                "success_count": 1,
                "warn_count": 1,
                "error_count": 0,
                "avg_duration_ms": 140
            },
            "entries": []
        }),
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
    assert!(uris.contains(&"plume://sync/activity"));

    let read_res = handle_line(
        r#"{"jsonrpc":"2.0","id":61,"method":"resources/read","params":{"uri":"plume://sync/activity"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert!(read_res.get("error").is_none());
    let content = &read_res["result"]["contents"][0];
    assert_eq!(content["uri"], "plume://sync/activity");
    assert_eq!(content["mimeType"], "application/json");
    let parsed: Value = serde_json::from_str(content["text"].as_str().unwrap()).unwrap();
    assert_eq!(parsed["summary"]["total_count"], 2);
    assert_eq!(parsed["summary"]["avg_duration_ms"], 140);

    assert_eq!(
        backend.recorded_calls(),
        vec![(
            "sync.activity_log".to_owned(),
            json!({ "account_id": null, "level": null, "limit": null })
        )]
    );
}
