use super::tools::{
    MAX_LIST_LIMIT, McpServerConfig, RpcBackend, ToolTier, opt_str, req_str, rpc_request,
};
use plume_core::{AccountId, OutboxId, OutboxStatus};
use plume_protocol::{AttachmentsListParams, OutboxCancelParams, OutboxListParams};
use serde_json::{Map, Value, json};
use std::collections::{BTreeMap, HashMap};

const DEFAULT_OUTBOX_LIMIT: u64 = 20;
const MIN_EXPENSE_LIMIT: u64 = 1;
const MAX_EXPENSE_LIMIT: u64 = 200;
const DEFAULT_EXPENSE_LIMIT: u64 = 50;
const MAX_TOP_VENDORS: usize = 20;

const SUPPORTED_CURRENCIES: &[&str] = &["USD", "EUR", "GBP", "CNY", "JPY"];
const VALID_OUTBOX_STATUSES: &[&str] = &[
    "undo_window",
    "scheduled",
    "queued",
    "sending",
    "sent",
    "archived_in_sent",
    "canceled",
    "failed",
];

/// Permission tier lookup for Scheduled Outbox and Receipt Expense MCP tools.
pub fn outbox_receipts_tool_tier(name: &str) -> Option<ToolTier> {
    match name {
        "plume_list_outbox" | "plume_expense_summary" => Some(ToolTier::ReadOnly),
        "plume_cancel_outbox" => Some(ToolTier::Triage),
        _ => None,
    }
}

/// Return MCP `tools/list` descriptors for Outbox and Receipt tools visible under `config`.
pub fn outbox_receipts_tools(config: &McpServerConfig) -> Vec<Value> {
    let mut tools = vec![
        json!({
            "name": "plume_list_outbox",
            "description": "List pending, undo-window, or scheduled outgoing emails in the Outbox (read-only).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "status": {
                        "type": "string",
                        "enum": VALID_OUTBOX_STATUSES,
                        "description": "Optional client-side status filter (e.g. scheduled, undo_window, queued, failed)."
                    },
                    "pending_only": {
                        "type": "boolean",
                        "description": "When true (default when status is omitted), return only pending/scheduled/undo-window items."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": 1,
                        "maximum": MAX_LIST_LIMIT,
                        "description": "Maximum outbox items to return (clamped to 1..=50, default 20)."
                    }
                },
                "additionalProperties": false
            }
        }),
        json!({
            "name": "plume_expense_summary",
            "description": "Deterministically aggregate PDF receipts and invoices by currency and vendor from local attachments.",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "account_id": {
                        "type": "string",
                        "description": "Optional account ID to scope receipt aggregation."
                    },
                    "query": {
                        "type": "string",
                        "description": "Optional search query across filename, sender, and subject."
                    },
                    "limit": {
                        "type": "integer",
                        "minimum": MIN_EXPENSE_LIMIT,
                        "maximum": MAX_EXPENSE_LIMIT,
                        "description": "Maximum receipt attachments to aggregate (clamped to 1..=200, default 50)."
                    }
                },
                "additionalProperties": false
            }
        }),
    ];

    if config.allow_triage {
        tools.push(json!({
            "name": "plume_cancel_outbox",
            "description": "Cancel a pending or scheduled outgoing email in the Outbox before dispatch (requires --allow-triage).",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "outbox_id": {
                        "type": "string",
                        "description": "Target outbox item ID to cancel."
                    }
                },
                "required": ["outbox_id"],
                "additionalProperties": false
            }
        }));
    }

    tools
}

/// Dispatch an Outbox or Receipt Expense tool call if `name` is owned by `outbox_receipts_ops`.
pub async fn call_outbox_receipts_tool<B: RpcBackend>(
    name: &str,
    args: &Value,
    backend: &B,
) -> Option<Result<Value, String>> {
    match name {
        "plume_list_outbox" => Some(dispatch_list_outbox(args, backend).await),
        "plume_cancel_outbox" => Some(dispatch_cancel_outbox(args, backend).await),
        "plume_expense_summary" => Some(dispatch_expense_summary(args, backend).await),
        _ => None,
    }
}

/// Read-only MCP resources exposed for Scheduled Outbox and Receipt Expenses.
pub fn outbox_receipts_resources() -> Vec<Value> {
    vec![
        json!({
            "uri": "plume://outbox/scheduled",
            "name": "Scheduled Outbox",
            "description": "Pending and scheduled outgoing emails awaiting dispatch.",
            "mimeType": "application/json"
        }),
        json!({
            "uri": "plume://attachments/receipts",
            "name": "Receipt & Invoice Summary",
            "description": "Structured expense summary across PDF receipts and invoices.",
            "mimeType": "application/json"
        }),
    ]
}

/// Read a Scheduled Outbox or Receipt Expense MCP resource by URI.
pub async fn read_outbox_receipts_resource<B: RpcBackend>(
    uri: &str,
    backend: &B,
) -> Option<Result<Value, (i32, String)>> {
    match uri {
        "plume://outbox/scheduled" => {
            let res = match rpc_request("outbox.list", OutboxListParams { pending_only: true }) {
                Ok(req) => backend.call(&req).await.map_err(|e| (-32603, e)),
                Err(e) => Err((-32603, e)),
            };
            Some(res)
        }
        "plume://attachments/receipts" => {
            let args = json!({ "limit": DEFAULT_EXPENSE_LIMIT });
            Some(
                dispatch_expense_summary(&args, backend)
                    .await
                    .map_err(|e| (-32603, e)),
            )
        }
        _ => None,
    }
}

fn clamp_u64_param(
    args: &Value,
    key: &str,
    min: u64,
    max: u64,
    default: u64,
) -> Result<u64, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default),
        Some(v) => v.as_u64().map(|n| n.clamp(min, max)).ok_or_else(|| {
            format!("invalid params: parameter '{key}' must be a non-negative integer")
        }),
    }
}

fn opt_bool_param(args: &Value, key: &str, default: bool) -> Result<bool, String> {
    match args.get(key) {
        None | Some(Value::Null) => Ok(default),
        Some(v) => v
            .as_bool()
            .ok_or_else(|| format!("invalid params: parameter '{key}' must be a boolean")),
    }
}

fn extract_array_items(val: &Value, keys: &[&str]) -> Vec<Value> {
    match val {
        Value::Array(items) => items.clone(),
        Value::Object(obj) => {
            for key in keys {
                if let Some(Value::Array(items)) = obj.get(*key) {
                    return items.clone();
                }
            }
            Vec::new()
        }
        _ => Vec::new(),
    }
}

fn parse_outbox_status(args: &Value) -> Result<Option<OutboxStatus>, String> {
    let Some(raw) = args.get("status") else {
        return Ok(None);
    };
    if raw.is_null() {
        return Ok(None);
    }
    let s = raw
        .as_str()
        .map(str::trim)
        .filter(|v| !v.is_empty())
        .ok_or_else(|| {
            "invalid params: parameter 'status' must be a non-empty string".to_owned()
        })?;
    let normalized = s.to_ascii_lowercase();
    serde_json::from_value::<OutboxStatus>(Value::String(normalized))
        .map(Some)
        .map_err(|_| {
            format!(
                "invalid params: invalid outbox status '{s}'; expected one of: {}",
                VALID_OUTBOX_STATUSES.join(", ")
            )
        })
}

fn item_matches_status(item: &Value, target: OutboxStatus) -> bool {
    item.get("status")
        .cloned()
        .and_then(|v| serde_json::from_value::<OutboxStatus>(v).ok())
        == Some(target)
}

async fn dispatch_list_outbox<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let status_filter = parse_outbox_status(args)?;
    let default_pending_only = status_filter.is_none();
    let pending_only = opt_bool_param(args, "pending_only", default_pending_only)?;
    let limit = clamp_u64_param(
        args,
        "limit",
        1,
        MAX_LIST_LIMIT as u64,
        DEFAULT_OUTBOX_LIMIT,
    )? as usize;

    let req = rpc_request("outbox.list", OutboxListParams { pending_only })?;
    let val = backend.call(&req).await?;
    let mut items = extract_array_items(&val, &["items", "outbox"]);
    if let Some(target) = status_filter {
        items.retain(|item| item_matches_status(item, target));
    }
    let total = items.len();
    items.truncate(limit);

    Ok(json!({
        "pending_only": pending_only,
        "total": total,
        "items": items,
    }))
}

async fn dispatch_cancel_outbox<B: RpcBackend>(args: &Value, backend: &B) -> Result<Value, String> {
    let outbox_id = req_str(args, "outbox_id").map_err(|e| format!("invalid params: {e}"))?;
    let req = rpc_request(
        "send.cancel",
        OutboxCancelParams {
            outbox_id: OutboxId::new(outbox_id),
        },
    )?;
    backend.call(&req).await
}

async fn dispatch_expense_summary<B: RpcBackend>(
    args: &Value,
    backend: &B,
) -> Result<Value, String> {
    let account_id = opt_str(args, "account_id")
        .or_else(|| opt_str(args, "account"))
        .map(AccountId::new);
    let query = opt_str(args, "query").map(str::to_owned);
    let limit = clamp_u64_param(
        args,
        "limit",
        MIN_EXPENSE_LIMIT,
        MAX_EXPENSE_LIMIT,
        DEFAULT_EXPENSE_LIMIT,
    )? as usize;

    let req = rpc_request(
        "attachments.list",
        AttachmentsListParams {
            category: Some("pdf_invoice".to_owned()),
            account_id,
            query,
            limit,
            offset: 0,
        },
    )?;
    let val = backend.call(&req).await?;
    let mut raw_items = extract_array_items(&val, &["items", "attachments"]);
    raw_items.truncate(limit);

    Ok(aggregate_receipts(&raw_items))
}

struct VendorAgg {
    vendor: String,
    domain: Option<String>,
    count: usize,
    total_size_bytes: u64,
}

fn round_2dp(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

fn aggregate_receipts(raw_items: &[Value]) -> Value {
    let mut total_size_bytes: u64 = 0;
    let mut by_currency: BTreeMap<&'static str, (usize, f64)> = BTreeMap::new();
    let mut vendors: HashMap<String, VendorAgg> = HashMap::new();
    let mut items = Vec::with_capacity(raw_items.len());

    for raw in raw_items {
        let message_id = raw
            .get("message_id")
            .and_then(Value::as_str)
            .unwrap_or_default();
        let filename = raw
            .get("filename")
            .and_then(Value::as_str)
            .unwrap_or_default();
        let from_addr = raw
            .get("sender_addr")
            .or_else(|| raw.get("from_addr"))
            .and_then(Value::as_str)
            .map(str::trim)
            .unwrap_or_default();
        let sender_name = raw
            .get("sender_name")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty());
        let subject = raw
            .get("subject")
            .and_then(Value::as_str)
            .unwrap_or_default();
        let date_ts = raw
            .get("message_date_ts")
            .or_else(|| raw.get("date_ts"))
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let size_bytes = raw.get("size_bytes").and_then(Value::as_u64).unwrap_or(0);

        total_size_bytes = total_size_bytes.saturating_add(size_bytes);

        let domain = from_addr
            .rsplit_once('@')
            .map(|(_, d)| d.trim().to_ascii_lowercase())
            .filter(|d| !d.is_empty());
        let vendor_key = domain
            .clone()
            .or_else(|| sender_name.map(|n| n.to_ascii_lowercase()))
            .or_else(|| (!from_addr.is_empty()).then(|| from_addr.to_ascii_lowercase()))
            .unwrap_or_else(|| "unknown".to_owned());
        let vendor_display = sender_name
            .map(str::to_owned)
            .or_else(|| domain.clone())
            .or_else(|| (!from_addr.is_empty()).then(|| from_addr.to_owned()))
            .unwrap_or_else(|| "unknown".to_owned());

        let v_entry = vendors.entry(vendor_key).or_insert_with(|| VendorAgg {
            vendor: vendor_display,
            domain,
            count: 0,
            total_size_bytes: 0,
        });
        v_entry.count += 1;
        v_entry.total_size_bytes = v_entry.total_size_bytes.saturating_add(size_bytes);

        let detected =
            extract_currency_amount(subject).or_else(|| extract_currency_amount(filename));
        let mut compact = Map::new();
        compact.insert(
            "message_id".to_owned(),
            Value::String(message_id.to_owned()),
        );
        compact.insert("filename".to_owned(), Value::String(filename.to_owned()));
        compact.insert("from_addr".to_owned(), Value::String(from_addr.to_owned()));
        compact.insert("subject".to_owned(), Value::String(subject.to_owned()));
        compact.insert("date_ts".to_owned(), json!(date_ts));
        compact.insert("size_bytes".to_owned(), json!(size_bytes));
        if let Some((currency, amount)) = detected {
            let rounded = round_2dp(amount);
            let c_entry = by_currency.entry(currency).or_insert((0, 0.0));
            c_entry.0 += 1;
            c_entry.1 += rounded;
            compact.insert(
                "detected_currency".to_owned(),
                Value::String(currency.to_owned()),
            );
            compact.insert("detected_amount".to_owned(), json!(rounded));
        }
        items.push(Value::Object(compact));
    }

    let mut currency_map = Map::new();
    for (curr, (count, sum)) in by_currency {
        currency_map.insert(
            curr.to_owned(),
            json!({
                "count": count,
                "total_amount": round_2dp(sum),
            }),
        );
    }

    let mut vendor_list: Vec<VendorAgg> = vendors.into_values().collect();
    vendor_list.sort_by(|a, b| {
        b.count
            .cmp(&a.count)
            .then_with(|| b.total_size_bytes.cmp(&a.total_size_bytes))
            .then_with(|| a.vendor.cmp(&b.vendor))
    });
    vendor_list.truncate(MAX_TOP_VENDORS);
    let by_vendor: Vec<Value> = vendor_list
        .into_iter()
        .map(|v| {
            json!({
                "vendor": v.vendor,
                "domain": v.domain,
                "count": v.count,
                "total_size_bytes": v.total_size_bytes,
            })
        })
        .collect();

    json!({
        "receipt_count": items.len(),
        "total_size_bytes": total_size_bytes,
        "by_currency": Value::Object(currency_map),
        "by_vendor": by_vendor,
        "items": items,
    })
}

/// Deterministically extracts the first supported currency and amount from `text`.
///
/// Supports symbol prefixes (`$`, `€`, `£`, `¥`, `￥`, `US$`, `CN¥`, `JP¥`) and
/// ISO-4217 prefix/suffix forms (`USD`, `EUR`, `GBP`, `CNY`, `JPY`).
/// Bare `¥`/`￥` defaults to `"CNY"` unless `"JPY"` appears as a separate token in `text`.
pub fn extract_currency_amount(text: &str) -> Option<(&'static str, f64)> {
    let bytes = text.as_bytes();
    for (idx, ch) in text.char_indices() {
        if let Some((curr, after_sym)) = match_symbol_at(text, idx, ch) {
            let skipped = skip_spaces(bytes, after_sym);
            if let Some((amt, _)) = parse_amount_prefix(&text[skipped..], false) {
                return Some((curr, amt));
            }
        }

        if let Some((curr, after_iso)) = match_iso_prefix_at(text, idx) {
            let after_sep = skip_iso_separators(bytes, after_iso);
            if (after_sep > after_iso || bytes.get(after_iso).is_some_and(u8::is_ascii_digit))
                && let Some((amt, _)) = parse_amount_prefix(&text[after_sep..], false)
            {
                return Some((curr, amt));
            }
        }

        if bytes[idx].is_ascii_digit()
            && is_num_start_boundary(text, idx)
            && let Some((amt, num_len)) = parse_amount_prefix(&text[idx..], true)
        {
            let after_num = idx + num_len;
            let after_sep = skip_iso_separators(bytes, after_num);
            if let Some(curr) = match_iso_suffix_at(text, after_sep) {
                return Some((curr, amt));
            }
        }
    }
    None
}

fn match_symbol_at(text: &str, idx: usize, ch: char) -> Option<(&'static str, usize)> {
    let after = idx + ch.len_utf8();
    let prefix = &text[..idx];
    let prev_char = prefix.chars().next_back();

    match ch {
        '$' if has_word_suffix(prefix, "US")
            || prev_char.is_none_or(|c| !c.is_ascii_alphabetic()) =>
        {
            Some(("USD", after))
        }
        '€' if prev_char.is_none_or(|c| !c.is_ascii_alphabetic()) => Some(("EUR", after)),
        '£' if prev_char.is_none_or(|c| !c.is_ascii_alphabetic()) => Some(("GBP", after)),
        '¥' | '￥' => {
            if has_word_suffix(prefix, "JP") {
                Some(("JPY", after))
            } else if has_word_suffix(prefix, "CN") {
                Some(("CNY", after))
            } else if prev_char.is_none_or(|c| !c.is_ascii_alphabetic()) {
                let curr = if contains_iso_token(text, "JPY") {
                    "JPY"
                } else {
                    "CNY"
                };
                Some((curr, after))
            } else {
                None
            }
        }
        _ => None,
    }
}

fn has_word_suffix(prefix: &str, tag: &str) -> bool {
    if prefix.len() < tag.len() {
        return false;
    }
    let split = prefix.len() - tag.len();
    if !prefix.is_char_boundary(split) {
        return false;
    }
    prefix[split..].eq_ignore_ascii_case(tag)
        && prefix[..split]
            .chars()
            .next_back()
            .is_none_or(|c| !c.is_ascii_alphanumeric())
}

fn contains_iso_token(text: &str, code: &str) -> bool {
    text.char_indices()
        .any(|(i, _)| match_iso_suffix_at(text, i) == Some(code) && is_word_start(text, i))
}

fn is_word_start(text: &str, idx: usize) -> bool {
    text[..idx]
        .chars()
        .next_back()
        .is_none_or(|c| !c.is_ascii_alphanumeric())
}

fn is_num_start_boundary(text: &str, idx: usize) -> bool {
    text[..idx]
        .chars()
        .next_back()
        .is_none_or(|c| !c.is_ascii_alphanumeric() && c != '.' && c != ',')
}

fn match_iso_code(slice: &str) -> Option<&'static str> {
    if slice.len() < 3 || !slice.is_char_boundary(3) {
        return None;
    }
    let candidate = &slice[..3];
    SUPPORTED_CURRENCIES
        .iter()
        .copied()
        .find(|code| candidate.eq_ignore_ascii_case(code))
}

fn match_iso_prefix_at(text: &str, idx: usize) -> Option<(&'static str, usize)> {
    if !is_word_start(text, idx) {
        return None;
    }
    let code = match_iso_code(&text[idx..])?;
    let after = idx + 3;
    if text[after..]
        .chars()
        .next()
        .is_some_and(|c| c.is_ascii_alphabetic())
    {
        return None;
    }
    Some((code, after))
}

fn match_iso_suffix_at(text: &str, idx: usize) -> Option<&'static str> {
    let code = match_iso_code(&text[idx..])?;
    let after = idx + 3;
    if text[after..]
        .chars()
        .next()
        .is_some_and(|c| c.is_ascii_alphanumeric())
    {
        return None;
    }
    Some(code)
}

fn skip_spaces(bytes: &[u8], mut idx: usize) -> usize {
    while idx < bytes.len() && bytes[idx] == b' ' {
        idx += 1;
    }
    idx
}

fn skip_iso_separators(bytes: &[u8], mut idx: usize) -> usize {
    while idx < bytes.len() && matches!(bytes[idx], b' ' | b'_' | b'-') {
        idx += 1;
    }
    idx
}

fn parse_amount_prefix(s: &str, allow_trailing_alpha: bool) -> Option<(f64, usize)> {
    let bytes = s.as_bytes();
    if bytes.is_empty() || !bytes[0].is_ascii_digit() {
        return None;
    }

    let mut i = 0;
    while i < bytes.len() {
        if bytes[i].is_ascii_digit() {
            i += 1;
        } else if bytes[i] == b','
            && i > 0
            && i + 3 < bytes.len()
            && bytes[i + 1].is_ascii_digit()
            && bytes[i + 2].is_ascii_digit()
            && bytes[i + 3].is_ascii_digit()
            && !bytes.get(i + 4).is_some_and(u8::is_ascii_digit)
        {
            i += 4;
        } else {
            break;
        }
    }

    if i + 1 < bytes.len() && bytes[i] == b'.' && bytes[i + 1].is_ascii_digit() {
        i += 1;
        while i < bytes.len() && bytes[i].is_ascii_digit() {
            i += 1;
        }
        if i + 1 < bytes.len() && bytes[i] == b'.' && bytes[i + 1].is_ascii_digit() {
            return None;
        }
    }

    if !allow_trailing_alpha
        && s[i..]
            .chars()
            .next()
            .is_some_and(|c| c.is_ascii_alphabetic())
    {
        return None;
    }

    let cleaned: String = s[..i].chars().filter(|&c| c != ',').collect();
    let val: f64 = cleaned.parse().ok()?;
    (val.is_finite() && val >= 0.0).then_some((val, i))
}
