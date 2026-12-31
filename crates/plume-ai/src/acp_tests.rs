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
