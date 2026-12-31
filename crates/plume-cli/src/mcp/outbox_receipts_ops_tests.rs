use super::*;
use crate::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig, RpcBackend};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::{Arc, Mutex};

#[derive(Clone, Default)]
struct OutboxReceiptsMockBackend {
    calls: Arc<Mutex<Vec<(String, Value)>>>,
    canned: Arc<Mutex<HashMap<String, Value>>>,
}

impl OutboxReceiptsMockBackend {
    fn with_response(self, method: &str, val: Value) -> Self {
        self.canned.lock().unwrap().insert(method.to_owned(), val);
        self
    }

    fn recorded_calls(&self) -> Vec<(String, Value)> {
        self.calls.lock().unwrap().clone()
    }
}

impl RpcBackend for OutboxReceiptsMockBackend {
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
async fn outbox_receipts_tools_list_respects_permission_tiers() {
    let backend = OutboxReceiptsMockBackend::default();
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

    assert!(ro_names.contains(&"plume_list_outbox"));
    assert!(ro_names.contains(&"plume_expense_summary"));
    assert!(!ro_names.contains(&"plume_cancel_outbox"));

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

    assert!(triage_names.contains(&"plume_list_outbox"));
    assert!(triage_names.contains(&"plume_expense_summary"));
    assert!(triage_names.contains(&"plume_cancel_outbox"));
}

#[tokio::test]
async fn cancel_outbox_requires_allow_triage() {
    let backend = OutboxReceiptsMockBackend::default();
    let ro_cfg = McpServerConfig::default();

    let req = json!({
        "jsonrpc": "2.0",
        "id": 10,
        "method": "tools/call",
        "params": {
            "name": "plume_cancel_outbox",
            "arguments": { "outbox_id": "obx-1" }
        }
    });
    let resp = handle_line(&req.to_string(), &ro_cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], true);
    let text = resp["result"]["content"][0]["text"].as_str().unwrap();
    assert!(text.contains("--allow-triage"), "unexpected error: {text}");
    assert!(backend.recorded_calls().is_empty());
}

#[tokio::test]
async fn list_outbox_clamps_limit_defaults_pending_only_and_returns_bounded_summary() {
    let items: Vec<Value> = (0..30)
        .map(|i| {
            json!({
                "id": format!("obx-{i}"),
                "subject": format!("Scheduled #{i}"),
                "status": "scheduled"
            })
        })
        .collect();
    let backend =
        OutboxReceiptsMockBackend::default().with_response("outbox.list", Value::Array(items));
    let cfg = McpServerConfig::default();

    // Default pending_only=true, limit=20
    let default_req = json!({
        "jsonrpc": "2.0",
        "id": 20,
        "method": "tools/call",
        "params": { "name": "plume_list_outbox", "arguments": {} }
    });
    let default_resp = handle_line(&default_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(default_resp["result"]["isError"], false);
    let payload: Value = serde_json::from_str(
        default_resp["result"]["content"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert_eq!(payload["total"], 30);
    assert_eq!(payload["items"].as_array().unwrap().len(), 20);

    // Explicit pending_only=false and limit=99 -> clamped to 50 (returns all 30)
    let all_req = json!({
        "jsonrpc": "2.0",
        "id": 21,
        "method": "tools/call",
        "params": {
            "name": "plume_list_outbox",
            "arguments": { "pending_only": false, "limit": 99 }
        }
    });
    let all_resp = handle_line(&all_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(all_resp["result"]["isError"], false);
    let all_payload: Value =
        serde_json::from_str(all_resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(all_payload["total"], 30);
    assert_eq!(all_payload["items"].as_array().unwrap().len(), 30);

    // Invalid types rejected before RPC
    for bad_args in [json!({ "pending_only": "yes" }), json!({ "limit": -3 })] {
        let bad_req = json!({
            "jsonrpc": "2.0",
            "id": 22,
            "method": "tools/call",
            "params": { "name": "plume_list_outbox", "arguments": bad_args }
        });
        assert_eq!(
            handle_line(&bad_req.to_string(), &cfg, &backend)
                .await
                .unwrap()["result"]["isError"],
            true
        );
    }

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 2);
    assert_eq!(
        calls[0],
        ("outbox.list".to_owned(), json!({ "pending_only": true }))
    );
    assert_eq!(
        calls[1],
        ("outbox.list".to_owned(), json!({ "pending_only": false }))
    );
}

#[tokio::test]
async fn cancel_outbox_validates_id_and_dispatches_send_cancel() {
    let backend = OutboxReceiptsMockBackend::default().with_response(
        "send.cancel",
        json!({ "id": "obx-42", "status": "canceled" }),
    );
    let cfg = McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars: DEFAULT_MAX_BODY_CHARS,
    };

    for bad_args in [json!({}), json!({ "outbox_id": "   " })] {
        let req = json!({
            "jsonrpc": "2.0",
            "id": 30,
            "method": "tools/call",
            "params": { "name": "plume_cancel_outbox", "arguments": bad_args }
        });
        assert_eq!(
            handle_line(&req.to_string(), &cfg, &backend).await.unwrap()["result"]["isError"],
            true
        );
    }
    assert!(backend.recorded_calls().is_empty());

    let ok_req = json!({
        "jsonrpc": "2.0",
        "id": 31,
        "method": "tools/call",
        "params": {
            "name": "plume_cancel_outbox",
            "arguments": { "outbox_id": "  obx-42  " }
        }
    });
    let resp = handle_line(&ok_req.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(resp["result"]["isError"], false);

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 1);
    assert_eq!(
        calls[0],
        ("send.cancel".to_owned(), json!({ "outbox_id": "obx-42" }))
    );
}

#[test]
fn extract_currency_amount_parses_supported_patterns_and_rejects_noise() {
    use super::outbox_receipts_ops::extract_currency_amount;

    assert_eq!(
        extract_currency_amount("Your Stripe receipt ($42.50)"),
        Some(("USD", 42.5))
    );
    assert_eq!(
        extract_currency_amount("Invoice US$1,280.00 USD"),
        Some(("USD", 1280.0))
    );
    assert_eq!(
        extract_currency_amount("Invoice USD 120.00"),
        Some(("USD", 120.0))
    );
    assert_eq!(
        extract_currency_amount("receipt_USD_120.00.pdf"),
        Some(("USD", 120.0))
    );
    assert_eq!(
        extract_currency_amount("receipt_$50.pdf"),
        Some(("USD", 50.0))
    );
    assert_eq!(
        extract_currency_amount("Order total €89.99"),
        Some(("EUR", 89.99))
    );
    assert_eq!(
        extract_currency_amount("Total: 89.99 EUR"),
        Some(("EUR", 89.99))
    );
    assert_eq!(
        extract_currency_amount("Receipt £15.00"),
        Some(("GBP", 15.0))
    );
    assert_eq!(
        extract_currency_amount("Order 15.00 GBP"),
        Some(("GBP", 15.0))
    );
    assert_eq!(
        extract_currency_amount("订单完成 ¥199"),
        Some(("CNY", 199.0))
    );
    assert_eq!(
        extract_currency_amount("发票总额 ￥1,200.50"),
        Some(("CNY", 1200.5))
    );
    assert_eq!(
        extract_currency_amount("报销单 CNY 300"),
        Some(("CNY", 300.0))
    );
    assert_eq!(
        extract_currency_amount("Tokyo Hotel 12,500 JPY"),
        Some(("JPY", 12500.0))
    );
    assert_eq!(
        extract_currency_amount("Hotel receipt JPY 1500"),
        Some(("JPY", 1500.0))
    );
    assert_eq!(
        extract_currency_amount("JP¥1500 receipt"),
        Some(("JPY", 1500.0))
    );

    // Non-amount / unsupported prefix noise returns None
    assert_eq!(extract_currency_amount("Stripe-Receipt-2026-12.pdf"), None);
    assert_eq!(extract_currency_amount("$foo USD bar"), None);
    assert_eq!(extract_currency_amount("CA$42.50"), None);
    assert_eq!(extract_currency_amount("USD 12abc"), None);
}

#[tokio::test]
async fn expense_summary_aggregates_currencies_vendors_and_handles_missing_amounts() {
    let attachments = json!([
        {
            "message_id": "work:INBOX:1",
            "account_id": "work",
            "part_id": "1.2",
            "filename": "Stripe-Receipt-2026-12.pdf",
            "content_type": "application/pdf",
            "size_bytes": 12000,
            "category": "pdf_invoice",
            "is_inline": false,
            "sender_name": "Stripe",
            "sender_addr": "billing@stripe.com",
            "subject": "Your receipt from Stripe ($42.50)",
            "message_date_ts": 1_700_000_100
        },
        {
            "message_id": "work:INBOX:2",
            "account_id": "work",
            "part_id": "1.2",
            "filename": "invoice_USD_120.00.pdf",
            "content_type": "application/pdf",
            "size_bytes": 8000,
            "category": "pdf_invoice",
            "is_inline": false,
            "sender_name": "Stripe Billing",
            "sender_addr": "receipts@stripe.com",
            "subject": "December Invoice",
            "message_date_ts": 1_700_000_200
        },
        {
            "message_id": "gmail:INBOX:3",
            "account_id": "gmail",
            "part_id": "1.2",
            "filename": "hotel_tokyo.pdf",
            "content_type": "application/pdf",
            "size_bytes": 15000,
            "category": "pdf_invoice",
            "is_inline": false,
            "sender_name": "Shinjuku Hotel",
            "sender_addr": "desk@hotel.jp",
            "subject": "Stay receipt 12,500 JPY",
            "message_date_ts": 1_700_000_300
        },
        {
            "message_id": "gmail:INBOX:4",
            "account_id": "gmail",
            "part_id": "1.2",
            "filename": "cloud_statement.pdf",
            "content_type": "application/pdf",
            "size_bytes": 5000,
            "category": "pdf_invoice",
            "is_inline": false,
            "sender_name": null,
            "sender_addr": "noreply@cloud.example",
            "subject": "Monthly statement available",
            "message_date_ts": 1_700_000_400
        }
    ]);

    let backend =
        OutboxReceiptsMockBackend::default().with_response("attachments.list", attachments);
    let cfg = McpServerConfig::default();

    let req = json!({
        "jsonrpc": "2.0",
        "id": 40,
        "method": "tools/call",
        "params": {
            "name": "plume_expense_summary",
            "arguments": {
                "account_id": "work",
                "query": "Stripe",
                "limit": 500
            }
        }
    });
    let resp = handle_line(&req.to_string(), &cfg, &backend).await.unwrap();
    assert_eq!(resp["result"]["isError"], false);

    let payload: Value =
        serde_json::from_str(resp["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(payload["receipt_count"], 4);
    assert_eq!(payload["total_size_bytes"], 40000);
    assert_eq!(payload["by_currency"]["USD"]["count"], 2);
    assert_eq!(payload["by_currency"]["USD"]["total_amount"], 162.5);
    assert_eq!(payload["by_currency"]["JPY"]["count"], 1);
    assert_eq!(payload["by_currency"]["JPY"]["total_amount"], 12500.0);

    let vendors = payload["by_vendor"].as_array().unwrap();
    assert_eq!(vendors[0]["domain"], "stripe.com");
    assert_eq!(vendors[0]["count"], 2);
    assert_eq!(vendors[0]["total_size_bytes"], 20000);

    let items = payload["items"].as_array().unwrap();
    assert_eq!(items.len(), 4);
    assert_eq!(items[0]["from_addr"], "billing@stripe.com");
    assert_eq!(items[0]["date_ts"], 1_700_000_100);
    assert_eq!(items[0]["detected_currency"], "USD");
    assert_eq!(items[0]["detected_amount"], 42.5);
    assert_eq!(items[1]["detected_currency"], "USD");
    assert_eq!(items[1]["detected_amount"], 120.0);
    assert!(items[3].get("detected_currency").is_none());
    assert!(items[3].get("detected_amount").is_none());

    // Invalid limit rejected before RPC
    let bad_req = json!({
        "jsonrpc": "2.0",
        "id": 41,
        "method": "tools/call",
        "params": {
            "name": "plume_expense_summary",
            "arguments": { "limit": -1 }
        }
    });
    assert_eq!(
        handle_line(&bad_req.to_string(), &cfg, &backend)
            .await
            .unwrap()["result"]["isError"],
        true
    );

    let calls = backend.recorded_calls();
    assert_eq!(calls.len(), 1);
    assert_eq!(calls[0].0, "attachments.list");
    assert_eq!(calls[0].1["category"], "pdf_invoice");
    assert_eq!(calls[0].1["account_id"], "work");
    assert_eq!(calls[0].1["query"], "Stripe");
    assert_eq!(calls[0].1["limit"], 200);
}

#[tokio::test]
async fn outbox_and_receipts_resources_list_and_read() {
    let backend = OutboxReceiptsMockBackend::default()
        .with_response(
            "outbox.list",
            json!([{ "id": "obx-1", "status": "scheduled", "subject": "Follow-up" }]),
        )
        .with_response(
            "attachments.list",
            json!([{
                "message_id": "work:INBOX:10",
                "filename": "receipt.pdf",
                "sender_name": "AWS",
                "sender_addr": "no-reply@amazonaws.com",
                "subject": "AWS Invoice €89.99",
                "message_date_ts": 1_700_000_500,
                "size_bytes": 4096
            }]),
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
    assert!(uris.contains(&"plume://outbox/scheduled"));
    assert!(uris.contains(&"plume://attachments/receipts"));

    let outbox_read = handle_line(
        r#"{"jsonrpc":"2.0","id":51,"method":"resources/read","params":{"uri":"plume://outbox/scheduled"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(
        outbox_read["result"]["contents"][0]["uri"],
        "plume://outbox/scheduled"
    );

    let receipts_read = handle_line(
        r#"{"jsonrpc":"2.0","id":52,"method":"resources/read","params":{"uri":"plume://attachments/receipts"}}"#,
        &cfg,
        &backend,
    )
    .await
    .unwrap();
    assert_eq!(
        receipts_read["result"]["contents"][0]["uri"],
        "plume://attachments/receipts"
    );
    let summary: Value = serde_json::from_str(
        receipts_read["result"]["contents"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert_eq!(summary["receipt_count"], 1);
    assert_eq!(summary["by_currency"]["EUR"]["total_amount"], 89.99);

    let calls = backend.recorded_calls();
    assert_eq!(
        calls[0],
        ("outbox.list".to_owned(), json!({ "pending_only": true }))
    );
    assert_eq!(calls[1].0, "attachments.list");
    assert_eq!(calls[1].1["category"], "pdf_invoice");
    assert_eq!(calls[1].1["limit"], 50);
}

#[tokio::test]
async fn new_prompts_render_in_en_and_zh_and_validate_args() {
    let backend = OutboxReceiptsMockBackend::default();
    let cfg = McpServerConfig::default();

    let receipts_zh = json!({
        "jsonrpc": "2.0",
        "id": 60,
        "method": "prompts/get",
        "params": {
            "name": "receipts_expense_digest",
            "arguments": { "account": "work", "language": "zh", "limit": 99 }
        }
    });
    let r_resp = handle_line(&receipts_zh.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let r_text = r_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(r_text.contains("plume_expense_summary"));
    assert!(r_text.contains("plume_list_attachments"));
    assert!(r_text.contains("work"));
    assert!(r_text.contains("zh-Hans"));
    assert!(r_text.contains("50"));

    let security_en = json!({
        "jsonrpc": "2.0",
        "id": 61,
        "method": "prompts/get",
        "params": {
            "name": "security_privacy_review",
            "arguments": { "account": "gmail", "language": "en", "limit": "15" }
        }
    });
    let s_resp = handle_line(&security_en.to_string(), &cfg, &backend)
        .await
        .unwrap();
    let s_text = s_resp["result"]["messages"][0]["content"]["text"]
        .as_str()
        .unwrap();
    assert!(s_text.contains("plume_security_audit"));
    assert!(s_text.contains("plume_privacy_stats"));
    assert!(s_text.contains("gmail"));
    assert!(s_text.contains("English"));
    assert!(s_text.contains("15"));

    let bad_prompt = json!({
        "jsonrpc": "2.0",
        "id": 62,
        "method": "prompts/get",
        "params": {
            "name": "receipts_expense_digest",
            "arguments": { "limit": -5 }
        }
    });
    let bad_resp = handle_line(&bad_prompt.to_string(), &cfg, &backend)
        .await
        .unwrap();
    assert_eq!(bad_resp["error"]["code"], -32602);
}
