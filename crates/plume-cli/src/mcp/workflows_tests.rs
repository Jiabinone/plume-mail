use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct WorkflowMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl WorkflowMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for WorkflowMockBackend {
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
async fn initialize_advertises_prompts_capability() {
    let backend = WorkflowMockBackend::default();
    let cfg = McpServerConfig::default();

    let resp = handle_line(
        r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}"#,
        &cfg,
        &backend,
    )
    .await
    .expect("initialize must respond");

    assert_eq!(resp["result"]["protocolVersion"], "2025-03-26");
    assert_eq!(
        resp["result"]["capabilities"]["prompts"],
        json!({ "listChanged": false })
    );
}

#[tokio::test]
async fn prompts_list_and_get_cover_valid_and_invalid_cases() {
    let backend = WorkflowMockBackend::default();
    let cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":10,"method":"prompts/list"}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    let prompts = list_resp["result"]["prompts"].as_array().unwrap();
    let names: Vec<&str> = prompts.iter().filter_map(|p| p["name"].as_str()).collect();
    assert_eq!(
        names,
        vec![
            "morning_briefing",
            "inbox_zero_triage",
            "draft_reply",
            "extract_action_items",
            "receipts_expense_digest",
            "security_privacy_review",
            "sender_briefing",
            "automation_maintenance_audit",
            "bilingual_translate_and_reply",
            "multilingual_batch_executive_brief"
        ]
    );

    // Valid morning_briefing with string limit
    let briefing_req = json!({
        "jsonrpc": "2.0",
        "id": 11,
        "method": "prompts/get",
        "params": {
            "name": "morning_briefing",
            "arguments": { "language": "zh", "limit": "15" }
        }
    });
    let briefing_resp = handle_line(&briefing_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let msg_text = briefing_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(msg_text.contains("plume_daily_briefing"));
    assert!(msg_text.contains("zh-Hans"));
    assert!(msg_text.contains("15"));

    // Valid draft_reply with required message_id
    let draft_req = json!({
        "jsonrpc": "2.0",
        "id": 12,
        "method": "prompts/get",
        "params": {
            "name": "draft_reply",
            "arguments": {
                "message_id": "work:INBOX:42",
                "tone": "warm",
                "instructions": "Confirm Friday 2pm works."
            }
        }
    });
    let draft_resp = handle_line(&draft_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let draft_text = draft_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(draft_text.contains("work:INBOX:42"));
    assert!(draft_text.contains("plume_save_draft"));
    assert!(draft_text.contains("Confirm Friday 2pm works."));

    // Valid inbox_zero_triage & extract_action_items
    let triage_req = json!({
        "jsonrpc": "2.0",
        "id": 13,
        "method": "prompts/get",
        "params": { "name": "inbox_zero_triage", "arguments": { "account": "work", "max_messages": 10 } }
    });
    let triage_resp = handle_line(&triage_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert!(
        triage_resp["result"]["messages"][0]["content"]["text"]
            .as_str()
            .unwrap()
            .contains("work")
    );

    let actions_req = json!({
        "jsonrpc": "2.0",
        "id": 14,
        "method": "prompts/get",
        "params": { "name": "extract_action_items", "arguments": { "query": "Q4 budget" } }
    });
    let actions_resp = handle_line(&actions_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert!(
        actions_resp["result"]["messages"][0]["content"]["text"]
            .as_str()
            .unwrap()
            .contains("Q4 budget")
    );

    // Missing required message_id -> -32602
    let missing_arg = json!({
        "jsonrpc": "2.0",
        "id": 15,
        "method": "prompts/get",
        "params": { "name": "draft_reply", "arguments": { "tone": "formal" } }
    });
    let missing_resp = handle_line(&missing_arg.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(missing_resp["error"]["code"], -32602);

    // Unknown prompt -> -32602
    let unknown_prompt = json!({
        "jsonrpc": "2.0",
        "id": 16,
        "method": "prompts/get",
        "params": { "name": "nonexistent_prompt" }
    });
    let unknown_resp = handle_line(&unknown_prompt.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(unknown_resp["error"]["code"], -32602);
}

#[tokio::test]
async fn workflow_tools_respect_readonly_vs_triage_tiers() {
    let backend = WorkflowMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    let ro_list = handle_line(
        r#"{"jsonrpc":"2.0","id":20,"method":"tools/list"}"#,
        &ro_cfg,
        &backend,
    )
    .await
    .unwrap();
    let ro_names: Vec<&str> = ro_list["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|t| t["name"].as_str())
        .collect();
    for expected in [
        "plume_read_thread",
        "plume_list_labels",
        "plume_list_attachments",
        "plume_daily_briefing",
    ] {
        assert!(ro_names.contains(&expected), "missing {expected}");
    }
    assert!(!ro_names.contains(&"plume_apply_label"));
    assert!(!ro_names.contains(&"plume_save_draft"));

    // Denied under default ReadOnly config without reaching backend
    for (tool, args) in [
        (
            "plume_apply_label",
            json!({ "message_id": "m1", "label_ids": ["urgent"] }),
        ),
        (
            "plume_save_draft",
            json!({ "account_id": "work", "to": ["a@b.com"], "subject": "Hi", "text_body": "Body" }),
        ),
    ] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 21,
            "method": "tools/call",
            "params": { "name": tool, "arguments": args }
        });
        let resp = handle_line(&req.to_string(), &ro_cfg, &backend)
            .await
            .unwrap();
        assert_eq!(resp["result"]["isError"], true);
        assert!(
            resp["result"]["content"][0]["text"]
                .as_str()
                .unwrap()
                .contains("--allow-triage")
        );
    }
    assert!(backend.recorded_calls().is_empty());

    // Exposed when --allow-triage is set
    let triage_cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };
    let triage_list = handle_line(
        r#"{"jsonrpc":"2.0","id":22,"method":"tools/list"}"#,
        &triage_cfg,
        &backend,
    )
    .await
    .unwrap();
    let triage_names: Vec<&str> = triage_list["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(|t| t["name"].as_str())
        .collect();
    assert!(triage_names.contains(&"plume_apply_label"));
    assert!(triage_names.contains(&"plume_save_draft"));
}

#[tokio::test]
async fn read_thread_clamps_items_and_truncates_snippets() {
    let thread_items: Vec<Value> = (0..60)
        .map(|idx| {
            json!({
                "id": format!("work:INBOX:{idx}"),
                "subject": "Release thread",
                "snippet": "超长摘要".repeat(15),
                "text_body": "Body content ".repeat(10)
            })
        })
        .collect();
    let backend =
        WorkflowMockBackend::default().with_response("messages.thread", Value::Array(thread_items));
    let cfg = McpServerConfig {
        allow_triage: false,
        allow_send: false,
        max_body_chars: 16,
    };

    let req = json!({
        "jsonrpc": "2.0",
        "id": 30,
        "method": "tools/call",
        "params": {
            "name": "plume_read_thread",
            "arguments": { "message_id": "work:INBOX:1", "limit": 999, "max_body_chars": 99 }
        }
    });
    let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
    assert_eq!(resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 1);
    assert_eq!(calls[0].0, "messages.thread");
    assert_eq!(calls[0].1, json!({ "message_id": "work:INBOX:1" }));

    let parsed: Vec<Value> =
        serde_json::from_str(resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(parsed.len(), 50);
    assert_eq!(parsed[0]["snippet_truncated"], true);
    assert_eq!(parsed[0]["body_truncated"], true);
    assert!(
        parsed[0]["snippet"]
            .as_str()
            .unwrap()
            .ends_with("... [truncated]")
    );
}

#[tokio::test]
async fn readonly_workflow_tools_dispatch_exact_rpc_shapes() {
    let backend = WorkflowMockBackend::default()
        .with_response("labels.list", json!([{ "id": "lbl-1", "name": "Finance" }]))
        .with_response("attachments.list", json!([{ "filename": "invoice.pdf" }]))
        .with_response("ai.daily_briefing", json!({ "headline": "All clear" }));
    let cfg = McpServerConfig::default();

    // plume_list_labels
    let labels_req = json!({
        "jsonrpc": "2.0",
        "id": 40,
        "method": "tools/call",
        "params": { "name": "plume_list_labels", "arguments": {} }
    });
    let labels_resp = handle_line(&labels_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(labels_resp["result"]["isError"], false);

    // plume_list_attachments with limit clamped to 50
    let att_req = json!({
        "jsonrpc": "2.0",
        "id": 41,
        "method": "tools/call",
        "params": {
            "name": "plume_list_attachments",
            "arguments": {
                "category": "pdf_invoice",
                "account_id": "work",
                "query": "Stripe",
                "limit": 120
            }
        }
    });
    let att_resp = handle_line(&att_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(att_resp["result"]["isError"], false);

    // plume_daily_briefing maps output_language -> locale
    let brief_req = json!({
        "jsonrpc": "2.0",
        "id": 42,
        "method": "tools/call",
        "params": {
            "name": "plume_daily_briefing",
            "arguments": {
                "output_language": "zh-Hans",
                "window_hours": 24,
                "force_refresh": true
            }
        }
    });
    let brief_resp = handle_line(&brief_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(brief_resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 3);
    assert_eq!(calls[0], ("labels.list".to_owned(), json!({})));
    assert_eq!(calls[1].0, "attachments.list");
    assert_eq!(calls[1].1["category"], "pdf_invoice");
    assert_eq!(calls[1].1["account_id"], "work");
    assert_eq!(calls[1].1["query"], "Stripe");
    assert_eq!(calls[1].1["limit"], 50);
    assert_eq!(calls[2].0, "ai.daily_briefing");
    assert_eq!(calls[2].1["locale"], "zh-Hans");
    assert_eq!(calls[2].1["window_hours"], 24);
    assert_eq!(calls[2].1["force_refresh"], true);
}

#[tokio::test]
async fn triage_apply_label_and_save_draft_validate_and_never_send() {
    let backend = WorkflowMockBackend::default()
        .with_response("messages.set_labels", json!([{ "id": "lbl-1" }]))
        .with_response(
            "drafts.save",
            json!({ "uid": 77, "message_id": "work:Drafts:77" }),
        );
    let cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    // Invalid label_ids rejected without calling backend
    let bad_labels = json!({
        "jsonrpc": "2.0",
        "id": 50,
        "method": "tools/call",
        "params": {
            "name": "plume_apply_label",
            "arguments": { "message_id": "work:INBOX:1", "label_ids": ["valid", "  "] }
        }
    });
    let bad_resp = handle_line(&bad_labels.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_resp["result"]["isError"], true);
    assert!(backend.recorded_calls().is_empty());

    // Valid apply_label
    let ok_labels = json!({
        "jsonrpc": "2.0",
        "id": 51,
        "method": "tools/call",
        "params": {
            "name": "plume_apply_label",
            "arguments": { "message_id": "work:INBOX:1", "label_ids": ["lbl-1"] }
        }
    });
    let ok_resp = handle_line(&ok_labels.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(ok_resp["result"]["isError"], false);

    // Valid save_draft maps draft_uid -> replace_uid and never calls send.enqueue
    let save_draft = json!({
        "jsonrpc": "2.0",
        "id": 52,
        "method": "tools/call",
        "params": {
            "name": "plume_save_draft",
            "arguments": {
                "account_id": "work",
                "to": ["alice@example.com"],
                "cc": ["pm@example.com"],
                "subject": "Re: Q4 Roadmap",
                "text_body": "Sounds good, let's lock Friday.",
                "in_reply_to": "<msg-1@example.com>",
                "draft_uid": 77
            }
        }
    });
    let draft_resp = handle_line(&save_draft.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(draft_resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(
        calls[0],
        (
            "messages.set_labels".to_owned(),
            json!({ "message_id": "work:INBOX:1", "label_ids": ["lbl-1"] })
        )
    );
    assert_eq!(calls[1].0, "drafts.save");
    assert_eq!(calls[1].1["account_id"], "work");
    assert_eq!(calls[1].1["replace_uid"], 77);
    assert_eq!(calls[1].1["to"][0]["address"], "alice@example.com");
    assert_eq!(calls[1].1["cc"][0]["address"], "pm@example.com");
    assert_eq!(calls[1].1["subject"], "Re: Q4 Roadmap");
    assert_eq!(calls[1].1["text_body"], "Sounds good, let's lock Friday.");
    assert_eq!(calls[1].1["in_reply_to"], "<msg-1@example.com>");
    assert!(calls.iter().all(|(method, _)| method != "send.enqueue"));
}

#[tokio::test]
async fn workflow_resources_list_and_read() {
    let backend = WorkflowMockBackend::default()
        .with_response("labels.list", json!([{ "id": "vip", "name": "VIP" }]))
        .with_response(
            "ai.daily_briefing",
            json!({ "headline": "2 urgent replies" }),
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
    assert!(uris.contains(&"plume://labels"));
    assert!(uris.contains(&"plume://briefing/daily"));

    let labels_read = handle_line(
        r#"{"jsonrpc":"2.0","id":61,"method":"resources/read","params":{"uri":"plume://labels"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(
        labels_read["result"]["contents"][0]["uri"],
        "plume://labels"
    );

    let brief_read = handle_line(
        r#"{"jsonrpc":"2.0","id":62,"method":"resources/read","params":{"uri":"plume://briefing/daily"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(
        brief_read["result"]["contents"][0]["uri"],
        "plume://briefing/daily"
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls[0].0, "labels.list");
    assert_eq!(calls[1].0, "ai.daily_briefing");
}
