pub mod ai_ops_bridge;
pub mod ai_translate_ops;
pub mod automation_ops;
pub mod config;
pub mod governance;
pub mod hygiene_ops;
pub mod inbox_ops;
pub mod ops_control;
pub mod outbox_receipts_ops;
pub mod prompts;
pub mod rule_audit_ops;
pub mod scheduling_ops;
pub mod search_trust_ops;
pub mod security_ops;
pub mod sync_label_ops;
pub mod tools;
pub mod workflows;

#[cfg(test)]
mod automation_ops_tests;
#[cfg(test)]
mod governance_tests;
#[cfg(test)]
mod hygiene_ops_tests;
#[cfg(test)]
mod inbox_ops_tests;
#[cfg(test)]
mod ops_control_tests;
#[cfg(test)]
mod outbox_receipts_ops_tests;
#[cfg(test)]
mod rule_audit_ops_tests;
#[cfg(test)]
mod scheduling_ops_tests;
#[cfg(test)]
mod search_trust_ops_tests;
#[cfg(test)]
mod security_ops_tests;
#[cfg(test)]
mod sync_label_ops_tests;
#[cfg(test)]
mod tests;
#[cfg(test)]
mod workflows_tests;

use crate::commands::{CliArgs, ExitCode, McpClientTarget};
use crate::rpc_client::send_rpc;
use config::{McpConfigOptions, render_client_config};
use plume_protocol::RpcRequest;
use serde_json::{Value, json};
use std::future::Future;
use std::pin::Pin;
use tokio::io::{AsyncBufRead, AsyncBufReadExt, AsyncWrite, AsyncWriteExt, BufReader};
use tools::{McpServerConfig, RpcBackend, call_tool, list_resources, list_tools, read_resource};

pub const DEFAULT_PROTOCOL_VERSION: &str = "2024-11-05";
const SUPPORTED_PROTOCOL_VERSIONS: &[&str] = &["2025-03-26", "2024-11-05"];

const ERR_PARSE: i32 = -32700;
const ERR_METHOD_NOT_FOUND: i32 = -32601;
const ERR_INVALID_PARAMS: i32 = -32602;

pub struct CliRpcBackend<'a>(pub &'a CliArgs);

impl<'a> CliRpcBackend<'a> {
    pub fn new(args: &'a CliArgs) -> Self {
        Self(args)
    }
}

impl RpcBackend for CliRpcBackend<'_> {
    fn call<'a>(
        &'a self,
        req: &'a RpcRequest,
    ) -> Pin<Box<dyn Future<Output = Result<Value, String>> + 'a>> {
        Box::pin(async move {
            let resp = send_rpc(self.0, req).await.map_err(|(_code, msg)| msg)?;
            if let Some(err) = resp.error {
                return Err(format!("daemon rpc error ({}): {}", err.code, err.message));
            }
            Ok(resp.result.unwrap_or(Value::Null))
        })
    }
}

pub async fn run_mcp(
    args: &CliArgs,
    allow_triage: bool,
    allow_send: bool,
    max_body_chars: usize,
    print_config: Option<McpClientTarget>,
) -> i32 {
    if let Some(target) = print_config {
        let opts = McpConfigOptions::from_cli_args(args, allow_triage, allow_send, max_body_chars);
        let cfg = render_client_config(target, &opts);
        match serde_json::to_string_pretty(&cfg) {
            Ok(s) => {
                println!("{s}");
                return ExitCode::Ok as i32;
            }
            Err(e) => {
                eprintln!("error: failed to serialize mcp config: {e}");
                return ExitCode::RemoteError as i32;
            }
        }
    }

    let config = McpServerConfig {
        allow_triage,
        allow_send,
        max_body_chars: max_body_chars.max(1),
    };
    let backend = CliRpcBackend(args);
    let reader = BufReader::new(tokio::io::stdin());
    let writer = tokio::io::stdout();

    if let Err(e) = serve_stdio(reader, writer, &config, &backend).await {
        eprintln!("plume mcp transport error: {e}");
        return ExitCode::RemoteError as i32;
    }
    ExitCode::Ok as i32
}

pub async fn serve_stdio<R, W, B>(
    mut reader: R,
    mut writer: W,
    config: &McpServerConfig,
    backend: &B,
) -> std::io::Result<()>
where
    R: AsyncBufRead + Unpin,
    W: AsyncWrite + Unpin,
    B: RpcBackend,
{
    let mut line = String::new();
    loop {
        line.clear();
        let n = reader.read_line(&mut line).await?;
        if n == 0 {
            break;
        }
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }

        if let Some(resp) = handle_line(trimmed, config, backend).await {
            let mut out = serde_json::to_string(&resp)
                .unwrap_or_else(|_| r#"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"serialize error"}}"#.to_owned());
            out.push('\n');
            writer.write_all(out.as_bytes()).await?;
            writer.flush().await?;
        }
    }
    Ok(())
}

pub async fn handle_line<B: RpcBackend>(
    line: &str,
    config: &McpServerConfig,
    backend: &B,
) -> Option<Value> {
    let msg: Value = match serde_json::from_str(line) {
        Ok(v) => v,
        Err(e) => {
            return Some(json_rpc_error(
                Value::Null,
                ERR_PARSE,
                &format!("parse error: {e}"),
            ));
        }
    };

    let id = msg.get("id").cloned();
    let Some(method) = msg.get("method").and_then(Value::as_str) else {
        return id.map(|req_id| {
            json_rpc_error(req_id, ERR_INVALID_PARAMS, "missing string 'method' field")
        });
    };

    let params = msg.get("params").cloned().unwrap_or_else(|| json!({}));

    // Notifications (no id) must not emit responses.
    let req_id = id?;

    let response = match method {
        "initialize" => {
            let requested = params
                .get("protocolVersion")
                .and_then(Value::as_str)
                .unwrap_or(DEFAULT_PROTOCOL_VERSION);
            let negotiated = if SUPPORTED_PROTOCOL_VERSIONS.contains(&requested) {
                requested
            } else {
                DEFAULT_PROTOCOL_VERSION
            };
            json_rpc_ok(
                req_id,
                json!({
                    "protocolVersion": negotiated,
                    "capabilities": {
                        "tools": { "listChanged": false },
                        "resources": { "subscribe": false, "listChanged": false },
                        "prompts": { "listChanged": false }
                    },
                    "serverInfo": {
                        "name": "plume-mail",
                        "version": env!("CARGO_PKG_VERSION")
                    }
                }),
            )
        }
        "ping" => json_rpc_ok(req_id, json!({})),
        "tools/list" => json_rpc_ok(req_id, json!({ "tools": list_tools(config) })),
        "tools/call" => {
            let Some(name) = params.get("name").and_then(Value::as_str) else {
                return Some(json_rpc_error(
                    req_id,
                    ERR_INVALID_PARAMS,
                    "missing required string 'params.name'",
                ));
            };
            let tool_args = params
                .get("arguments")
                .cloned()
                .unwrap_or_else(|| json!({}));
            if !tool_args.is_object() {
                return Some(json_rpc_error(
                    req_id,
                    ERR_INVALID_PARAMS,
                    "'params.arguments' must be a JSON object",
                ));
            }
            let result = call_tool(name, &tool_args, config, backend).await;
            json_rpc_ok(req_id, result)
        }
        "resources/list" => json_rpc_ok(req_id, json!({ "resources": list_resources() })),
        "resources/read" => {
            let Some(uri) = params.get("uri").and_then(Value::as_str) else {
                return Some(json_rpc_error(
                    req_id,
                    ERR_INVALID_PARAMS,
                    "missing required string 'params.uri'",
                ));
            };
            match read_resource(uri, backend).await {
                Ok(res) => json_rpc_ok(req_id, res),
                Err((code, message)) => json_rpc_error(req_id, code, &message),
            }
        }
        "prompts/list" => json_rpc_ok(req_id, json!({ "prompts": prompts::list_prompts() })),
        "prompts/get" => {
            let Some(name) = params.get("name").and_then(Value::as_str) else {
                return Some(json_rpc_error(
                    req_id,
                    ERR_INVALID_PARAMS,
                    "missing required string 'params.name'",
                ));
            };
            let prompt_args = match params.get("arguments") {
                None | Some(Value::Null) => json!({}),
                Some(v) if v.is_object() => v.clone(),
                Some(_) => {
                    return Some(json_rpc_error(
                        req_id,
                        ERR_INVALID_PARAMS,
                        "'params.arguments' must be a JSON object",
                    ));
                }
            };
            match prompts::get_prompt(name, &prompt_args) {
                Ok(res) => json_rpc_ok(req_id, res),
                Err((code, message)) => json_rpc_error(req_id, code, &message),
            }
        }
        other => json_rpc_error(
            req_id,
            ERR_METHOD_NOT_FOUND,
            &format!("method not found: {other}"),
        ),
    };

    Some(response)
}

fn json_rpc_ok(id: Value, result: Value) -> Value {
    json!({
        "jsonrpc": "2.0",
        "id": id,
        "result": result
    })
}

fn json_rpc_error(id: Value, code: i32, message: &str) -> Value {
    json!({
        "jsonrpc": "2.0",
        "id": id,
        "error": {
            "code": code,
            "message": message
        }
    })
}
