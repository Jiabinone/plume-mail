use std::collections::BTreeMap;
use std::path::Path;
use std::process::Stdio;
use std::sync::Arc;
use std::time::Duration;

use plume_core::{AiModelInfo, CoreError, ReasoningEffort, Result};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::process::{Child, ChildStdin, ChildStdout, Command};
use tokio::sync::Mutex;

struct AcpSession {
    child: Child,
    stdin: ChildStdin,
    stdout: tokio::io::Lines<BufReader<ChildStdout>>,
    stderr_tail: Arc<Mutex<String>>,
    next_id: u64,
}

impl AcpSession {
    async fn spawn(
        program: &Path,
        args: &[String],
        sandbox_dir: &Path,
        path_env: &str,
    ) -> Result<(Self, String)> {
        let canonical_dir =
            std::fs::canonicalize(sandbox_dir).unwrap_or_else(|_| sandbox_dir.to_path_buf());
        let cwd_str = canonical_dir.to_string_lossy().into_owned();

        let mut cmd = Command::new(program);
        cmd.args(args)
            .current_dir(&canonical_dir)
            .env("PATH", path_env)
            .env("NO_COLOR", "1")
            .kill_on_drop(true)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());

        let mut child = cmd.spawn().map_err(|e| {
            CoreError::Protocol(format!("spawn ACP server {}: {e}", program.display()))
        })?;

        let stdin = child
            .stdin
            .take()
            .ok_or_else(|| CoreError::Protocol("ACP child stdin unavailable".to_owned()))?;
        let stdout = child
            .stdout
            .take()
            .ok_or_else(|| CoreError::Protocol("ACP child stdout unavailable".to_owned()))?;
        let stderr_tail = Arc::new(Mutex::new(String::new()));
        if let Some(mut stderr) = child.stderr.take() {
            let tail = stderr_tail.clone();
            tokio::spawn(async move {
                let mut buf = [0u8; 2048];
                while let Ok(n) = stderr.read(&mut buf).await {
                    if n == 0 {
                        break;
                    }
                    let chunk = String::from_utf8_lossy(&buf[..n]);
                    let mut guard = tail.lock().await;
                    guard.push_str(&chunk);
                    if guard.len() > 4096 {
                        let start = guard.len() - 4096;
                        *guard = guard.split_off(start);
                    }
                }
            });
        }

        let session = Self {
            child,
            stdin,
            stdout: BufReader::new(stdout).lines(),
            stderr_tail,
            next_id: 1,
        };
        Ok((session, cwd_str))
    }

    async fn send_json(&mut self, msg: &Value) -> Result<()> {
        let mut line = serde_json::to_string(msg)?;
        line.push('\n');
        self.stdin
            .write_all(line.as_bytes())
            .await
            .map_err(|e| CoreError::Protocol(format!("ACP write failed: {e}")))?;
        self.stdin
            .flush()
            .await
            .map_err(|e| CoreError::Protocol(format!("ACP flush failed: {e}")))?;
        Ok(())
    }

    async fn call_request(
        &mut self,
        method: &str,
        params: Value,
        mut collected_chunks: Option<&mut String>,
        mut on_delta: Option<&mut (dyn FnMut(String) + Send)>,
    ) -> Result<Value> {
        let req_id = self.next_id;
        self.next_id += 1;

        let req = json!({
            "jsonrpc": "2.0",
            "id": req_id,
            "method": method,
            "params": params
        });
        self.send_json(&req).await?;

        while let Some(line) = self
            .stdout
            .next_line()
            .await
            .map_err(|e| CoreError::Protocol(format!("ACP read failed: {e}")))?
        {
            let trimmed = line.trim();
            if trimmed.is_empty() || !trimmed.starts_with('{') {
                continue;
            }
            let Ok(msg) = serde_json::from_str::<Value>(trimmed) else {
                continue;
            };

            // Server -> Client JSON-RPC request (both `id` and `method` present):
            // STRICT SECURITY GUARD: never approve tool permissions or fs/terminal access.
            if let (Some(srv_id), Some(srv_method)) =
                (msg.get("id"), msg.get("method").and_then(Value::as_str))
            {
                self.handle_server_request(srv_id.clone(), srv_method, msg.get("params"))
                    .await?;
                continue;
            }

            // Notification (e.g. `session/update`)
            if let Some(notif_method) = msg.get("method").and_then(Value::as_str) {
                if notif_method == "session/update"
                    && let Some(chunk) = extract_agent_message_chunk(msg.get("params"))
                    && !chunk.is_empty()
                {
                    if let Some(out) = collected_chunks.as_deref_mut() {
                        out.push_str(&chunk);
                    }
                    if let Some(cb) = on_delta.as_deref_mut() {
                        cb(chunk);
                    }
                }
                continue;
            }

            // Matching response for our request
            if msg.get("id").and_then(Value::as_u64) == Some(req_id) {
                if let Some(err) = msg.get("error") {
                    let message = err
                        .get("message")
                        .and_then(Value::as_str)
                        .unwrap_or("unknown ACP error");
                    return Err(CoreError::Protocol(format!(
                        "ACP {method} error: {message}"
                    )));
                }
                return Ok(msg.get("result").cloned().unwrap_or(Value::Null));
            }
        }

        let stderr = self.stderr_tail.lock().await.trim().to_owned();
        if stderr.is_empty() {
            Err(CoreError::Protocol(format!(
                "ACP server closed stdout while waiting for {method}"
            )))
        } else {
            let preview: String = stderr.chars().take(260).collect();
            Err(CoreError::Protocol(format!(
                "ACP server exited during {method}: {preview}"
            )))
        }
    }

    async fn handle_server_request(
        &mut self,
        srv_id: Value,
        method: &str,
        params: Option<&Value>,
    ) -> Result<()> {
        if method == "session/request_permission" {
            let reject_option_id = params
                .and_then(|p| p.get("options"))
                .and_then(Value::as_array)
                .and_then(|opts| {
                    opts.iter().find_map(|opt| {
                        let kind = opt.get("kind").and_then(Value::as_str)?;
                        if kind == "reject_once" || kind == "reject_always" {
                            opt.get("optionId")
                                .or_else(|| opt.get("id"))
                                .and_then(Value::as_str)
                                .map(ToOwned::to_owned)
                        } else {
                            None
                        }
                    })
                });
            let outcome = if let Some(opt_id) = reject_option_id {
                json!({ "outcome": "selected", "optionId": opt_id })
            } else {
                json!({ "outcome": "cancelled" })
            };
            let reply = json!({
                "jsonrpc": "2.0",
                "id": srv_id,
                "result": { "outcome": outcome }
            });
            self.send_json(&reply).await
        } else {
            let reply = json!({
                "jsonrpc": "2.0",
                "id": srv_id,
                "error": {
                    "code": -32601,
                    "message": "Client capability disabled in read-only email sandbox"
                }
            });
            self.send_json(&reply).await
        }
    }

    async fn shutdown(mut self, session_id: Option<&str>, supports_close: bool) {
        if supports_close && let Some(sid) = session_id {
            let _ = tokio::time::timeout(
                Duration::from_secs(2),
                self.call_request("session/close", json!({ "sessionId": sid }), None, None),
            )
            .await;
        }
        let _ = self.child.start_kill();
        let _ = tokio::time::timeout(Duration::from_secs(2), self.child.wait()).await;
    }
}

#[allow(clippy::too_many_arguments)]
pub async fn complete_via_acp(
    program: &Path,
    args: &[String],
    sandbox_dir: &Path,
    path_env: &str,
    model: Option<&str>,
    reasoning_effort: ReasoningEffort,
    prompt: &str,
    timeout_secs: u64,
) -> Result<String> {
    complete_via_acp_stream(
        program,
        args,
        sandbox_dir,
        path_env,
        model,
        reasoning_effort,
        prompt,
        timeout_secs,
        |_| {},
    )
    .await
}

#[allow(clippy::too_many_arguments)]
pub async fn complete_via_acp_stream<F>(
    program: &Path,
    args: &[String],
    sandbox_dir: &Path,
    path_env: &str,
    model: Option<&str>,
    reasoning_effort: ReasoningEffort,
    prompt: &str,
    timeout_secs: u64,
    mut on_delta: F,
) -> Result<String>
where
    F: FnMut(String) + Send,
{
    let clamped = timeout_secs.clamp(15, 300);
    tokio::time::timeout(
        Duration::from_secs(clamped),
        complete_via_acp_inner(
            program,
            args,
            sandbox_dir,
            path_env,
            model,
            reasoning_effort,
            prompt,
            &mut on_delta,
        ),
    )
    .await
    .map_err(|_| CoreError::Network(format!("ACP request timed out after {clamped}s")))?
}

#[allow(clippy::too_many_arguments)]
async fn complete_via_acp_inner(
    program: &Path,
    args: &[String],
    sandbox_dir: &Path,
    path_env: &str,
    model: Option<&str>,
    reasoning_effort: ReasoningEffort,
    prompt: &str,
    on_delta: &mut (dyn FnMut(String) + Send),
) -> Result<String> {
    let (mut acp, cwd_str) = AcpSession::spawn(program, args, sandbox_dir, path_env).await?;

    let init_res = acp
        .call_request(
            "initialize",
            json!({
                "protocolVersion": 1,
                "clientCapabilities": {},
                "clientInfo": { "name": "plume-mail", "version": env!("CARGO_PKG_VERSION") }
            }),
            None,
            None,
        )
        .await;
    let init_val = match init_res {
        Ok(v) => v,
        Err(e) => {
            acp.shutdown(None, false).await;
            return Err(e);
        }
    };

    let supports_close = init_val
        .pointer("/agentCapabilities/sessionCapabilities/close")
        .is_some()
        || init_val
            .pointer("/agentCapabilities/session_capabilities/close")
            .is_some();

    let new_res = acp
        .call_request(
            "session/new",
            json!({
                "cwd": cwd_str,
                "mcpServers": []
            }),
            None,
            None,
        )
        .await;
    let new_val = match new_res {
        Ok(v) => v,
        Err(e) => {
            acp.shutdown(None, false).await;
            return Err(e);
        }
    };

    let Some(session_id) = new_val
        .get("sessionId")
        .or_else(|| new_val.get("session_id"))
        .and_then(Value::as_str)
        .map(ToOwned::to_owned)
    else {
        acp.shutdown(None, false).await;
        return Err(CoreError::Protocol(
            "ACP session/new did not return sessionId".to_owned(),
        ));
    };

    // Best-effort model configuration (non-fatal if server ignores)
    if let Some(target_model) = model.map(str::trim).filter(|s| !s.is_empty()) {
        if has_config_option_value(&new_val, "model", target_model) {
            let _ = acp
                .call_request(
                    "session/set_config_option",
                    json!({
                        "sessionId": session_id,
                        "configId": "model",
                        "value": target_model
                    }),
                    None,
                    None,
                )
                .await;
        } else {
            let _ = acp
                .call_request(
                    "session/set_model",
                    json!({
                        "sessionId": session_id,
                        "modelId": target_model
                    }),
                    None,
                    None,
                )
                .await;
        }
    }

    // Best-effort thinking level configuration (non-fatal if unsupported)
    if let Some(effort_str) = reasoning_effort.as_api_str()
        && let Some((config_id, mapped_val)) = resolve_thought_config_option(&new_val, effort_str)
    {
        let _ = acp
            .call_request(
                "session/set_config_option",
                json!({
                    "sessionId": session_id,
                    "configId": config_id,
                    "value": mapped_val
                }),
                None,
                None,
            )
            .await;
    }

    let mut collected = String::new();
    let prompt_res = acp
        .call_request(
            "session/prompt",
            json!({
                "sessionId": session_id,
                "prompt": [{ "type": "text", "text": prompt }]
            }),
            Some(&mut collected),
            Some(on_delta),
        )
        .await;

    acp.shutdown(Some(&session_id), supports_close).await;

    let prompt_val = prompt_res?;
    if collected.trim().is_empty()
        && let Some(fallback_text) = prompt_val.get("text").and_then(Value::as_str)
    {
        collected.push_str(fallback_text);
        if !fallback_text.is_empty() {
            on_delta(fallback_text.to_owned());
        }
    }

    let final_text = collected.trim().to_owned();
    if final_text.is_empty() {
        return Err(CoreError::Protocol(
            "ACP session/prompt returned empty text".to_owned(),
        ));
    }
    Ok(final_text)
}

pub async fn list_models_via_acp(
    program: &Path,
    args: &[String],
    sandbox_dir: &Path,
    path_env: &str,
    timeout_secs: u64,
) -> Result<Vec<AiModelInfo>> {
    let clamped = timeout_secs.clamp(10, 60);
    tokio::time::timeout(
        Duration::from_secs(clamped),
        list_models_via_acp_inner(program, args, sandbox_dir, path_env),
    )
    .await
    .map_err(|_| CoreError::Network(format!("ACP model discovery timed out after {clamped}s")))?
}

async fn list_models_via_acp_inner(
    program: &Path,
    args: &[String],
    sandbox_dir: &Path,
    path_env: &str,
) -> Result<Vec<AiModelInfo>> {
    let (mut acp, cwd_str) = AcpSession::spawn(program, args, sandbox_dir, path_env).await?;

    let init_val = match acp
        .call_request(
            "initialize",
            json!({
                "protocolVersion": 1,
                "clientCapabilities": {},
                "clientInfo": { "name": "plume-mail", "version": env!("CARGO_PKG_VERSION") }
            }),
            None,
            None,
        )
        .await
    {
        Ok(v) => v,
        Err(e) => {
            acp.shutdown(None, false).await;
            return Err(e);
        }
    };

    let supports_close = init_val
        .pointer("/agentCapabilities/sessionCapabilities/close")
        .is_some();

    let new_val = match acp
        .call_request(
            "session/new",
            json!({
                "cwd": cwd_str,
                "mcpServers": []
            }),
            None,
            None,
        )
        .await
    {
        Ok(v) => v,
        Err(e) => {
            acp.shutdown(None, false).await;
            return Err(e);
        }
    };

    let session_id = new_val
        .get("sessionId")
        .or_else(|| new_val.get("session_id"))
        .and_then(Value::as_str)
        .map(ToOwned::to_owned);
    acp.shutdown(session_id.as_deref(), supports_close).await;

    let models = extract_models_from_session_new(&new_val);
    if models.is_empty() {
        return Err(CoreError::Protocol(
            "ACP server did not advertise any available models".to_owned(),
        ));
    }
    Ok(models)
}

fn extract_agent_message_chunk(params: Option<&Value>) -> Option<String> {
    let update = params?.get("update")?;
    let kind = update.get("sessionUpdate").and_then(Value::as_str)?;
    if kind != "agent_message_chunk" {
        return None;
    }
    let content = update.get("content")?;
    if let Some(text) = content.get("text").and_then(Value::as_str) {
        return Some(text.to_owned());
    }
    if let Some(arr) = content.as_array() {
        let joined: String = arr
            .iter()
            .filter_map(|item| {
                let t = item.get("type").and_then(Value::as_str).unwrap_or("text");
                if t == "text" {
                    item.get("text").and_then(Value::as_str)
                } else {
                    None
                }
            })
            .collect();
        if !joined.is_empty() {
            return Some(joined);
        }
    }
    None
}

fn has_config_option_value(session_new: &Value, config_id: &str, value: &str) -> bool {
    let Some(opts) = session_new.get("configOptions").and_then(Value::as_array) else {
        return false;
    };
    opts.iter().any(|opt| {
        opt.get("id").and_then(Value::as_str) == Some(config_id)
            && opt
                .get("options")
                .and_then(Value::as_array)
                .is_some_and(|arr| {
                    arr.iter()
                        .any(|item| item.get("value").and_then(Value::as_str) == Some(value))
                })
    })
}

fn resolve_thought_config_option(session_new: &Value, effort: &str) -> Option<(String, String)> {
    let opts = session_new.get("configOptions")?.as_array()?;
    let target = opts.iter().find(|opt| {
        let id = opt.get("id").and_then(Value::as_str).unwrap_or_default();
        let cat = opt
            .get("category")
            .and_then(Value::as_str)
            .unwrap_or_default();
        id == "thought_level" || cat == "thought_level" || id == "reasoning_effort"
    })?;
    let config_id = target.get("id")?.as_str()?.to_owned();
    let available: Vec<&str> = target
        .get("options")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(|item| item.get("value").and_then(Value::as_str))
                .collect()
        })
        .unwrap_or_default();

    if available.is_empty() || available.contains(&effort) {
        return Some((config_id, effort.to_owned()));
    }
    if effort == "none" && available.contains(&"low") {
        return Some((config_id, "low".to_owned()));
    }
    None
}

fn extract_models_from_session_new(session_new: &Value) -> Vec<AiModelInfo> {
    let mut dedup: BTreeMap<String, Option<String>> = BTreeMap::new();

    if let Some(arr) = session_new
        .pointer("/models/availableModels")
        .and_then(Value::as_array)
    {
        for item in arr {
            if let Some(id) = item
                .get("modelId")
                .or_else(|| item.get("id"))
                .and_then(Value::as_str)
                .map(str::trim)
                .filter(|s| !s.is_empty())
            {
                let name = item
                    .get("name")
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                    .map(ToOwned::to_owned);
                dedup.entry(id.to_owned()).or_insert(name);
            }
        }
    }

    if dedup.is_empty()
        && let Some(opts) = session_new.get("configOptions").and_then(Value::as_array)
    {
        for opt in opts {
            if opt.get("id").and_then(Value::as_str) == Some("model")
                && let Some(arr) = opt.get("options").and_then(Value::as_array)
            {
                for item in arr {
                    if let Some(id) = item
                        .get("value")
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                    {
                        let name = item
                            .get("name")
                            .and_then(Value::as_str)
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .map(ToOwned::to_owned);
                        dedup.entry(id.to_owned()).or_insert(name);
                    }
                }
            }
        }
    }

    dedup
        .into_iter()
        .map(|(id, owned_by)| AiModelInfo { id, owned_by })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    const MOCK_ACP_PY: &str = r#"
import json, sys

seen_config = []
perm_outcome = None

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    msg = json.loads(line)
    mid = msg.get("id")
    method = msg.get("method")
    params = msg.get("params", {})

    if method == "initialize":
        print(json.dumps({
            "jsonrpc": "2.0",
            "id": mid,
            "result": {
                "protocolVersion": 1,
                "agentCapabilities": {"sessionCapabilities": {"close": {}}},
                "agentInfo": {"name": "Mock ACP", "version": "1.0"}
            }
        }), flush=True)
    elif method == "session/new":
        print(json.dumps({
            "jsonrpc": "2.0",
            "id": mid,
            "result": {
                "sessionId": "sess-123",
                "models": {
                    "availableModels": [
                        {"modelId": "gemini-4-neon-high", "name": "Gemini Neon (High)"},
                        {"modelId": "claude-sonnet-5-5-medium", "name": "Claude Sonnet 5.5"}
                    ]
                },
                "configOptions": [
                    {"id": "model", "type": "select", "options": [{"value": "gemini-4-neon", "name": "Neon"}]},
                    {"id": "thought_level", "type": "select", "options": [{"value": "low"}, {"value": "medium"}, {"value": "high"}]}
                ]
            }
        }), flush=True)
    elif method == "session/set_config_option":
        seen_config.append((params.get("configId"), params.get("value")))
        print(json.dumps({"jsonrpc": "2.0", "id": mid, "result": {}}), flush=True)
    elif method == "session/prompt":
        # Emit a thought chunk (must be ignored)
        print(json.dumps({
            "jsonrpc": "2.0",
            "method": "session/update",
            "params": {"sessionId": "sess-123", "update": {"sessionUpdate": "agent_thought_chunk", "content": {"type": "text", "text": "SECRET_THOUGHT"}}}
        }), flush=True)
        # Emit a permission request (must be denied immediately by client)
        print(json.dumps({
            "jsonrpc": "2.0",
            "id": 999,
            "method": "session/request_permission",
            "params": {
                "sessionId": "sess-123",
                "options": [
                    {"optionId": "allow-1", "kind": "allow_once"},
                    {"optionId": "reject-1", "kind": "reject_once"}
                ]
            }
        }), flush=True)
        # Read client's permission response
        perm_line = sys.stdin.readline().strip()
        perm_msg = json.loads(perm_line)
        perm_outcome = perm_msg.get("result", {}).get("outcome")
        # Stream answer chunks
        print(json.dumps({
            "jsonrpc": "2.0",
            "method": "session/update",
            "params": {"sessionId": "sess-123", "update": {"sessionUpdate": "agent_message_chunk", "content": {"type": "text", "text": f"OK:{seen_config}:{perm_outcome}"}}}
        }), flush=True)
        print(json.dumps({"jsonrpc": "2.0", "id": mid, "result": {"stopReason": "end_turn"}}), flush=True)
    elif method == "session/close":
        print(json.dumps({"jsonrpc": "2.0", "id": mid, "result": {}}), flush=True)
        break
"#;

    #[tokio::test]
    async fn acp_handshake_streaming_permission_denial_and_models_work() {
        let td = std::env::temp_dir().join(format!("plume-acp-test-{}", std::process::id()));
        std::fs::create_dir_all(&td).unwrap();

        let args = vec!["-u".to_owned(), "-c".to_owned(), MOCK_ACP_PY.to_owned()];
        let py = Path::new("python3");
        let path_env = std::env::var("PATH").unwrap_or_default();

        let models = list_models_via_acp(py, &args, &td, &path_env, 15)
            .await
            .unwrap();
        assert_eq!(models.len(), 2);
        assert_eq!(models[0].id, "claude-sonnet-5-5-medium");
        assert_eq!(models[1].id, "gemini-4-neon-high");

        let reply = complete_via_acp(
            py,
            &args,
            &td,
            &path_env,
            Some("gemini-4-neon"),
            ReasoningEffort::High,
            "ping",
            15,
        )
        .await
        .unwrap();

        assert!(reply.starts_with("OK:"), "unexpected reply: {reply}");
        assert!(!reply.contains("SECRET_THOUGHT"));
        assert!(reply.contains("('model', 'gemini-4-neon')"));
        assert!(reply.contains("('thought_level', 'high')"));
        assert!(reply.contains("reject-1"));

        let _ = std::fs::remove_dir_all(&td);
    }

    const MOCK_ACP_STREAM_PY: &str = r#"
import json, sys, time

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    msg = json.loads(line)
    mid = msg.get("id")
    method = msg.get("method")

    if method == "initialize":
        print(json.dumps({
            "jsonrpc": "2.0",
            "id": mid,
            "result": {
                "protocolVersion": 1,
                "agentCapabilities": {"sessionCapabilities": {"close": {}}},
                "agentInfo": {"name": "Mock ACP Stream", "version": "1.0"}
            }
        }), flush=True)
    elif method == "session/new":
        print(json.dumps({
            "jsonrpc": "2.0",
            "id": mid,
            "result": { "sessionId": "sess-stream" }
        }), flush=True)
    elif method == "session/prompt":
        for piece in ["First line\n", "- Bullet one\n", "- Bullet two"]:
            print(json.dumps({
                "jsonrpc": "2.0",
                "method": "session/update",
                "params": {
                    "sessionId": "sess-stream",
                    "update": {
                        "sessionUpdate": "agent_message_chunk",
                        "content": {"type": "text", "text": piece}
                    }
                }
            }), flush=True)
            time.sleep(0.025)
        print(json.dumps({"jsonrpc": "2.0", "id": mid, "result": {"stopReason": "end_turn"}}), flush=True)
    elif method == "session/close":
        print(json.dumps({"jsonrpc": "2.0", "id": mid, "result": {}}), flush=True)
        break
"#;

    #[tokio::test]
    async fn acp_streaming_forwards_agent_message_chunks_incrementally() {
        let td = std::env::temp_dir().join(format!("plume-acp-stream-test-{}", std::process::id()));
        std::fs::create_dir_all(&td).unwrap();

        let args = vec![
            "-u".to_owned(),
            "-c".to_owned(),
            MOCK_ACP_STREAM_PY.to_owned(),
        ];
        let py = Path::new("python3");
        let path_env = std::env::var("PATH").unwrap_or_default();

        let mut received: Vec<(std::time::Instant, String)> = Vec::new();
        let reply = complete_via_acp_stream(
            py,
            &args,
            &td,
            &path_env,
            None,
            ReasoningEffort::Default,
            "summarize",
            15,
            |delta| {
                received.push((std::time::Instant::now(), delta));
            },
        )
        .await
        .unwrap();
        let finished_at = std::time::Instant::now();

        let texts: Vec<&str> = received.iter().map(|(_, s)| s.as_str()).collect();
        assert_eq!(
            texts,
            vec!["First line\n", "- Bullet one\n", "- Bullet two"]
        );
        assert_eq!(reply, "First line\n- Bullet one\n- Bullet two");
        assert!(
            finished_at.duration_since(received[0].0) >= Duration::from_millis(25),
            "first chunk should arrive live before prompt completes"
        );

        let _ = std::fs::remove_dir_all(&td);
    }
}
