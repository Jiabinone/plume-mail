#![forbid(unsafe_code)]

use plume_cli::mcp::tools::{DEFAULT_MAX_BODY_CHARS, McpServerConfig};
use plume_cli::mcp::{CliRpcBackend, handle_line, serve_stdio};
use plume_cli::{CliArgs, CliCommand, run_cli};
use plume_daemon::{DaemonConfig, ServeMode, run_daemon};
use serde_json::{Value, json};
use std::io::Cursor;
use std::path::PathBuf;
use std::time::Duration;
use tokio::io::BufReader;
use tokio::task::JoinHandle;

struct LiveDemoDaemon {
    dir: PathBuf,
    sock_path: PathBuf,
    handle: Option<JoinHandle<()>>,
}

impl LiveDemoDaemon {
    async fn start() -> Self {
        let short_id = &uuid::Uuid::new_v4().simple().to_string()[..12];
        let dir = PathBuf::from(format!("/tmp/pm-mcp-sec-{short_id}"));
        std::fs::create_dir_all(&dir).expect("create isolated daemon temp dir");
        let sock_path = dir.join("plume.sock");

        let cfg = DaemonConfig {
            home_dir: dir.clone(),
            mode: ServeMode::Socket,
            socket_path: Some(sock_path.clone()),
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        };

        let handle = tokio::spawn(async move {
            let _ = run_daemon(cfg).await;
        });

        let guard = Self {
            dir,
            sock_path,
            handle: Some(handle),
        };

        let mut ready = false;
        for _ in 0..80 {
            if guard.sock_path.exists() && run_cli(guard.cli_args()).await == 0 {
                ready = true;
                break;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        assert!(ready, "demo daemon did not become ready in time");
        guard
    }

    fn cli_args(&self) -> CliArgs {
        CliArgs {
            json: true,
            socket: Some(self.sock_path.clone()),
            url: None,
            token_file: None,
            command: CliCommand::Ping,
        }
    }

    async fn shutdown(mut self) {
        let shutdown_args = CliArgs {
            json: true,
            socket: Some(self.sock_path.clone()),
            url: None,
            token_file: None,
            command: CliCommand::Shutdown,
        };
        let _ = run_cli(shutdown_args).await;
        if let Some(mut handle) = self.handle.take()
            && tokio::time::timeout(Duration::from_secs(2), &mut handle)
                .await
                .is_err()
        {
            handle.abort();
        }
        let _ = std::fs::remove_dir_all(&self.dir);
    }
}

impl Drop for LiveDemoDaemon {
    fn drop(&mut self) {
        if let Some(handle) = self.handle.take() {
            handle.abort();
        }
        let _ = std::fs::remove_dir_all(&self.dir);
    }
}

async fn call_tool(
    cfg: &McpServerConfig,
    backend: &CliRpcBackend<'_>,
    id: u64,
    name: &str,
    arguments: Value,
) -> (bool, Value) {
    let req = json!({
        "jsonrpc": "2.0",
        "id": id,
        "method": "tools/call",
        "params": {
            "name": name,
            "arguments": arguments,
        }
    });
    let resp = handle_line(&req.to_string(), cfg, backend)
        .await
        .expect("tools/call must return a JSON-RPC response");
    assert_eq!(resp["jsonrpc"], "2.0");
    assert_eq!(resp["id"], id);
    assert!(resp.get("error").is_none(), "unexpected RPC error: {resp}");
    let is_error = resp["result"]["isError"].as_bool().unwrap_or(true);
    let text = resp["result"]["content"][0]["text"]
        .as_str()
        .expect("tool content text");
    let parsed = serde_json::from_str(text).unwrap_or_else(|_| Value::String(text.to_owned()));
    (is_error, parsed)
}

async fn read_resource_json(
    cfg: &McpServerConfig,
    backend: &CliRpcBackend<'_>,
    id: u64,
    uri: &str,
) -> Value {
    let req = json!({
        "jsonrpc": "2.0",
        "id": id,
        "method": "resources/read",
        "params": { "uri": uri }
    });
    let resp = handle_line(&req.to_string(), cfg, backend)
        .await
        .expect("resources/read must return a JSON-RPC response");
    assert_eq!(resp["jsonrpc"], "2.0");
    assert_eq!(resp["id"], id);
    assert!(resp.get("error").is_none(), "unexpected RPC error: {resp}");
    let content = &resp["result"]["contents"][0];
    assert_eq!(content["uri"], uri);
    assert_eq!(content["mimeType"], "application/json");
    let text = content["text"].as_str().expect("resource text");
    serde_json::from_str(text).expect("resource text must be valid JSON")
}

fn triage_config(max_body_chars: usize) -> McpServerConfig {
    McpServerConfig {
        allow_triage: true,
        allow_send: false,
        max_body_chars,
    }
}

#[tokio::test]
async fn e2e_permission_boundary_enforces_readonly_vs_allow_triage() {
    let daemon = LiveDemoDaemon::start().await;
    let args = daemon.cli_args();
    let backend = CliRpcBackend::new(&args);
    let ro_cfg = McpServerConfig::default();

    let list_resp = handle_line(
        r#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#,
        &ro_cfg,
        &backend,
    )
    .await
    .unwrap();
    let ro_names: Vec<&str> = list_resp["result"]["tools"]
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

    // Mutating tools must be denied under read-only config before hitting the live daemon.
    let (is_err, denied_policy) = call_tool(
        &ro_cfg,
        &backend,
        2,
        "plume_set_domain_policy",
        json!({ "domain": "blocked-ro.example", "level": "blocked" }),
    )
    .await;
    assert!(is_err);
    assert!(
        denied_policy
            .as_str()
            .unwrap_or("")
            .contains("--allow-triage"),
        "unexpected denial message: {denied_policy}"
    );

    let (is_err, denied_create) = call_tool(
        &ro_cfg,
        &backend,
        3,
        "plume_create_tempmail",
        json!({ "prefix": "ro_denied", "ttl_secs": 900 }),
    )
    .await;
    assert!(is_err);
    assert!(
        denied_create
            .as_str()
            .unwrap_or("")
            .contains("--allow-triage"),
        "unexpected denial message: {denied_create}"
    );

    // Read-only tools succeed against the live daemon and show no denied mutations persisted.
    let (is_err, aliases) = call_tool(&ro_cfg, &backend, 4, "plume_list_tempmail", json!({})).await;
    assert!(!is_err);
    let alias_arr = aliases.as_array().expect("aliases array");
    assert!(!alias_arr.is_empty());
    assert!(!alias_arr.iter().any(|a| {
        a["address"]
            .as_str()
            .unwrap_or("")
            .starts_with("ro_denied@")
    }));
    let first_alias_id = alias_arr[0]["id"].as_str().unwrap().to_owned();

    let (is_err, _msgs) = call_tool(
        &ro_cfg,
        &backend,
        5,
        "plume_read_tempmail_messages",
        json!({ "alias_id": first_alias_id }),
    )
    .await;
    assert!(!is_err);

    let (is_err, stats) = call_tool(&ro_cfg, &backend, 6, "plume_privacy_stats", json!({})).await;
    assert!(!is_err);
    assert!(
        !stats["policies"]
            .as_array()
            .unwrap()
            .iter()
            .any(|p| p["domain"] == "blocked-ro.example")
    );

    let (is_err, audit) = call_tool(&ro_cfg, &backend, 7, "plume_security_audit", json!({})).await;
    assert!(!is_err);
    assert!(audit["summary"]["scanned_messages"].as_u64().unwrap_or(0) > 0);

    daemon.shutdown().await;
}

#[tokio::test]
async fn e2e_live_security_audit_tool_and_resource() {
    let daemon = LiveDemoDaemon::start().await;
    let args = daemon.cli_args();
    let backend = CliRpcBackend::new(&args);
    let cfg = McpServerConfig::default();

    let (is_err, audit) = call_tool(
        &cfg,
        &backend,
        10,
        "plume_security_audit",
        json!({ "limit": 100, "max_findings": 10 }),
    )
    .await;
    assert!(!is_err, "audit failed: {audit}");

    let grade = audit["grade"].as_str().expect("audit grade");
    assert!(
        matches!(grade, "A" | "B" | "C" | "D" | "F"),
        "unexpected grade: {grade}"
    );
    let score = audit["score"].as_u64().expect("audit score");
    assert!(score <= 100, "score out of bounds: {score}");
    let total_scanned = audit["summary"]["scanned_messages"]
        .as_u64()
        .expect("scanned_messages");
    assert!(total_scanned > 0, "demo mailbox must have scanned messages");

    let findings = audit["findings"].as_array().expect("findings array");
    assert!(findings.len() <= 10);
    if let Some(first) = findings.first() {
        assert!(first["severity"].is_string());
        assert!(first["category"].is_string());
        assert!(first["sender_addr"].is_string());
        assert!(first["detail"].is_string());
        assert!(first["date_ts"].is_i64());
    }

    // Account-scoped audit against seeded "gmail" demo account.
    let (is_err, scoped) = call_tool(
        &cfg,
        &backend,
        11,
        "plume_security_audit",
        json!({ "account_id": "gmail", "limit": 50, "max_findings": 5 }),
    )
    .await;
    assert!(!is_err, "scoped audit failed: {scoped}");
    let scoped_scanned = scoped["summary"]["scanned_messages"]
        .as_u64()
        .expect("scoped scanned_messages");
    assert!(scoped_scanned > 0 && scoped_scanned <= total_scanned);

    // Read resource plume://security/audit
    let resource = read_resource_json(&cfg, &backend, 12, "plume://security/audit").await;
    assert!(resource["grade"].is_string());
    assert_eq!(resource["summary"]["scanned_messages"], total_scanned);
    assert!(resource["findings"].is_array());

    daemon.shutdown().await;
}

#[tokio::test]
async fn e2e_live_domain_policy_upsert_list_and_delete_roundtrip() {
    let daemon = LiveDemoDaemon::start().await;
    let args = daemon.cli_args();
    let backend = CliRpcBackend::new(&args);
    let cfg = triage_config(DEFAULT_MAX_BODY_CHARS);

    let (is_err, initial_stats) = call_tool(
        &cfg,
        &backend,
        20,
        "plume_privacy_stats",
        json!({ "top_limit": 5 }),
    )
    .await;
    assert!(!is_err);
    assert!(
        initial_stats["privacy_stats"]["messages_scanned"]
            .as_u64()
            .unwrap_or(0)
            > 0
    );
    assert!(
        initial_stats["privacy_stats"]["total_trackers_blocked"]
            .as_u64()
            .unwrap_or(0)
            > 0
    );
    let initial_blocked_count = initial_stats["privacy_stats"]["blocked_policy_count"]
        .as_u64()
        .unwrap();

    // Upsert a blocked domain policy with mixed case and whitespace.
    let (is_err, upserted) = call_tool(
        &cfg,
        &backend,
        21,
        "plume_set_domain_policy",
        json!({
            "domain": "  E2E-Audit.Example  ",
            "level": "blocked",
            "note": "E2E blocked domain"
        }),
    )
    .await;
    assert!(!is_err, "upsert failed: {upserted}");
    assert_eq!(upserted["domain"], "e2e-audit.example");
    assert_eq!(upserted["level"], "blocked");
    assert_eq!(upserted["note"], "E2E blocked domain");

    // Verify persistence via filtered plume_privacy_stats and resource read.
    let (is_err, blocked_stats) = call_tool(
        &cfg,
        &backend,
        22,
        "plume_privacy_stats",
        json!({ "level": "blocked" }),
    )
    .await;
    assert!(!is_err);
    assert_eq!(
        blocked_stats["privacy_stats"]["blocked_policy_count"],
        initial_blocked_count + 1
    );
    assert!(
        blocked_stats["policies"]
            .as_array()
            .unwrap()
            .iter()
            .any(|p| p["domain"] == "e2e-audit.example" && p["level"] == "blocked")
    );

    let policies_res = read_resource_json(&cfg, &backend, 23, "plume://security/policies").await;
    assert!(
        policies_res
            .as_array()
            .unwrap()
            .iter()
            .any(|p| p["domain"] == "e2e-audit.example" && p["level"] == "blocked")
    );

    // Update same domain to trusted.
    let (is_err, updated) = call_tool(
        &cfg,
        &backend,
        24,
        "plume_set_domain_policy",
        json!({
            "domain": "e2e-audit.example",
            "action": "set",
            "level": "trusted",
            "note": "Promoted in E2E"
        }),
    )
    .await;
    assert!(!is_err, "update failed: {updated}");
    assert_eq!(updated["level"], "trusted");

    let (is_err, trusted_stats) = call_tool(
        &cfg,
        &backend,
        25,
        "plume_privacy_stats",
        json!({ "level": "trusted" }),
    )
    .await;
    assert!(!is_err);
    assert!(
        trusted_stats["policies"]
            .as_array()
            .unwrap()
            .iter()
            .any(|p| p["domain"] == "e2e-audit.example" && p["level"] == "trusted")
    );

    // Delete via action="delete" and confirm removal.
    let (is_err, deleted) = call_tool(
        &cfg,
        &backend,
        26,
        "plume_set_domain_policy",
        json!({
            "domain": "e2e-audit.example",
            "action": "delete"
        }),
    )
    .await;
    assert!(!is_err, "delete failed: {deleted}");
    assert_eq!(deleted["deleted"], true);

    let policies_after_delete =
        read_resource_json(&cfg, &backend, 27, "plume://security/policies").await;
    assert!(
        !policies_after_delete
            .as_array()
            .unwrap()
            .iter()
            .any(|p| p["domain"] == "e2e-audit.example")
    );

    // Also verify level="clear" removes a policy.
    let (is_err, _) = call_tool(
        &cfg,
        &backend,
        28,
        "plume_set_domain_policy",
        json!({ "domain": "e2e-clear.example", "level": "suspicious" }),
    )
    .await;
    assert!(!is_err);
    let (is_err, cleared) = call_tool(
        &cfg,
        &backend,
        29,
        "plume_set_domain_policy",
        json!({ "domain": "e2e-clear.example", "level": "clear" }),
    )
    .await;
    assert!(!is_err);
    assert_eq!(cleared["deleted"], true);

    // Deleting a non-existent policy returns deleted: false from live SQLite store.
    let (is_err, missing_del) = call_tool(
        &cfg,
        &backend,
        30,
        "plume_set_domain_policy",
        json!({ "domain": "never-existed.example", "action": "delete" }),
    )
    .await;
    assert!(!is_err);
    assert_eq!(missing_del["deleted"], false);

    daemon.shutdown().await;
}

#[tokio::test]
async fn e2e_live_tempmail_list_create_and_read_messages_roundtrip() {
    let daemon = LiveDemoDaemon::start().await;
    let args = daemon.cli_args();
    let backend = CliRpcBackend::new(&args);
    let cfg = triage_config(32);

    let (is_err, initial_list) =
        call_tool(&cfg, &backend, 30, "plume_list_tempmail", json!({})).await;
    assert!(!is_err, "list tempmail failed: {initial_list}");
    let aliases = initial_list.as_array().expect("aliases array");
    let seeded = aliases
        .iter()
        .find(|a| a["address"] == "signup-9f2a@temp.plume.local")
        .expect("seeded demo tempmail alias must exist");
    assert!(seeded["message_count"].as_u64().unwrap_or(0) >= 1);
    let seeded_id = seeded["id"].as_str().unwrap().to_owned();

    // Read messages on seeded alias and verify server max_body_chars truncation works live.
    let (is_err, seeded_msgs) = call_tool(
        &cfg,
        &backend,
        31,
        "plume_read_tempmail_messages",
        json!({ "alias_id": seeded_id, "limit": 10, "max_body_chars": 16 }),
    )
    .await;
    assert!(
        !is_err,
        "read seeded tempmail messages failed: {seeded_msgs}"
    );
    let msgs = seeded_msgs.as_array().expect("messages array");
    assert!(!msgs.is_empty());
    assert_eq!(msgs[0]["from_addr"], "verify@demo-saas.dev");
    assert_eq!(msgs[0]["otp_code"], "619402");
    assert_eq!(msgs[0]["body_truncated"], true);
    let body = msgs[0]["text_body"].as_str().unwrap();
    assert!(body.ends_with("... [truncated]"));
    assert!(body.chars().count() <= 16 + "\n... [truncated]".chars().count());

    // Create a new TempMail alias.
    let (is_err, created) = call_tool(
        &cfg,
        &backend,
        32,
        "plume_create_tempmail",
        json!({
            "prefix": "e2e_live",
            "domain": "Temp.Plume.Test",
            "note": "Live E2E alias",
            "ttl_secs": 900
        }),
    )
    .await;
    assert!(!is_err, "create tempmail failed: {created}");
    assert_eq!(created["address"], "e2e_live@temp.plume.test");
    assert_eq!(created["domain"], "temp.plume.test");
    assert_eq!(created["note"], "Live E2E alias");
    assert_eq!(created["message_count"], 0);
    let new_id = created["id"].as_str().unwrap().to_owned();

    // Confirm new alias appears in both plume_list_tempmail and resource read.
    let (is_err, updated_list) =
        call_tool(&cfg, &backend, 33, "plume_list_tempmail", json!({})).await;
    assert!(!is_err);
    assert!(
        updated_list
            .as_array()
            .unwrap()
            .iter()
            .any(|a| a["id"] == new_id && a["address"] == "e2e_live@temp.plume.test")
    );

    let resource_aliases = read_resource_json(&cfg, &backend, 34, "plume://tempmail/aliases").await;
    assert!(
        resource_aliases
            .as_array()
            .unwrap()
            .iter()
            .any(|a| a["id"] == new_id)
    );

    // New alias has zero messages initially.
    let (is_err, new_msgs) = call_tool(
        &cfg,
        &backend,
        35,
        "plume_read_tempmail_messages",
        json!({ "alias_id": new_id }),
    )
    .await;
    assert!(!is_err);
    assert_eq!(new_msgs, json!([]));

    daemon.shutdown().await;
}

#[tokio::test]
async fn e2e_serve_stdio_multiline_framing_against_live_daemon() {
    let daemon = LiveDemoDaemon::start().await;
    let args = daemon.cli_args();
    let backend = CliRpcBackend::new(&args);
    let cfg = triage_config(DEFAULT_MAX_BODY_CHARS);

    let input_lines = [
        json!({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": { "protocolVersion": "2025-03-26", "clientInfo": { "name": "e2e" } }
        }),
        json!({
            "jsonrpc": "2.0",
            "method": "notifications/initialized"
        }),
        json!({
            "jsonrpc": "2.0",
            "id": 2,
            "method": "tools/call",
            "params": {
                "name": "plume_security_audit",
                "arguments": { "limit": 50, "max_findings": 5 }
            }
        }),
        json!({
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": {
                "name": "plume_set_domain_policy",
                "arguments": {
                    "domain": "stdio-e2e.example",
                    "level": "suspicious",
                    "note": "stdio check"
                }
            }
        }),
        json!({
            "jsonrpc": "2.0",
            "id": 4,
            "method": "resources/read",
            "params": { "uri": "plume://security/policies" }
        }),
        json!({
            "jsonrpc": "2.0",
            "id": 5,
            "method": "resources/read",
            "params": { "uri": "plume://tempmail/aliases" }
        }),
    ];
    let payload = input_lines
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";

    let reader = BufReader::new(Cursor::new(payload.into_bytes()));
    let mut out = Vec::new();
    serve_stdio(reader, &mut out, &cfg, &backend)
        .await
        .expect("serve_stdio succeeds");

    let stdout_str = String::from_utf8(out).expect("utf8 stdio output");
    let responses: Vec<Value> = stdout_str
        .lines()
        .map(|l| serde_json::from_str(l).expect("valid ndjson response"))
        .collect();

    // Notification (no id) must not emit a response.
    assert_eq!(
        responses.len(),
        5,
        "unexpected response count: {stdout_str}"
    );

    assert_eq!(responses[0]["id"], 1);
    assert_eq!(responses[0]["result"]["protocolVersion"], "2025-03-26");
    assert_eq!(responses[0]["result"]["serverInfo"]["name"], "plume-mail");

    assert_eq!(responses[1]["id"], 2);
    assert_eq!(responses[1]["result"]["isError"], false);
    let audit_val: Value = serde_json::from_str(
        responses[1]["result"]["content"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert!(audit_val["summary"]["scanned_messages"].as_u64().unwrap() > 0);

    assert_eq!(responses[2]["id"], 3);
    assert_eq!(responses[2]["result"]["isError"], false);
    let policy_val: Value = serde_json::from_str(
        responses[2]["result"]["content"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert_eq!(policy_val["domain"], "stdio-e2e.example");
    assert_eq!(policy_val["level"], "suspicious");

    assert_eq!(responses[3]["id"], 4);
    assert_eq!(
        responses[3]["result"]["contents"][0]["uri"],
        "plume://security/policies"
    );
    let policies: Value = serde_json::from_str(
        responses[3]["result"]["contents"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert!(
        policies
            .as_array()
            .unwrap()
            .iter()
            .any(|p| p["domain"] == "stdio-e2e.example")
    );

    assert_eq!(responses[4]["id"], 5);
    assert_eq!(
        responses[4]["result"]["contents"][0]["uri"],
        "plume://tempmail/aliases"
    );
    let aliases: Value = serde_json::from_str(
        responses[4]["result"]["contents"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert!(!aliases.as_array().unwrap().is_empty());

    daemon.shutdown().await;
}
