use plume_core::{
    AiBackend, AiCliPreset, AiCliProtocol, AiConfig, OpenAiProtocol, ReasoningEffort, SecretValue,
};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use super::spawn_scripted_http;
use crate::AiClient;
use crate::cli::strip_ansi;

#[tokio::test]
async fn summarize_calls_openai_compatible_endpoint() {
    let addr = spawn_scripted_http(vec![(
        200,
        r#"{"choices":[{"message":{"content":"{\"tldr\":\"Q4 budget approved\",\"bullet_points\":[\"Proceed with hiring\"]}"}}]}"#.to_owned(),
    )])
    .await;

    let cfg = AiConfig {
        enabled: true,
        api_protocol: OpenAiProtocol::ChatCompletions,
        base_url: format!("http://{addr}/v1"),
        model: "test-model".to_owned(),
        ..AiConfig::default()
    };
    let client = AiClient::new(cfg, Some(SecretValue::new("sk-test"))).unwrap();
    let res = client
        .summarize("Budget", "We approved the Q4 budget.", Some("zh-CN"))
        .await
        .unwrap();
    assert_eq!(res.tldr, "Q4 budget approved");
    assert_eq!(res.bullet_points, vec!["Proceed with hiring".to_owned()]);
}

#[tokio::test]
async fn responses_api_and_auto_fallback_work() {
    // First request (/chat/completions) returns 404, auto falls back to /responses
    let addr = spawn_scripted_http(vec![
        (404, r#"{"error":{"message":"not found"}}"#.to_owned()),
        (
            200,
            r#"{"output":[{"type":"message","content":[{"type":"output_text","text":"OK"}]}]}"#
                .to_owned(),
        ),
    ])
    .await;

    let cfg = AiConfig {
        enabled: true,
        api_protocol: OpenAiProtocol::Auto,
        base_url: format!("http://{addr}/v1"),
        model: "gpt-4o-mini".to_owned(),
        ..AiConfig::default()
    };
    let client = AiClient::new(cfg, Some(SecretValue::new("sk-test"))).unwrap();
    let test_res = client.test_connection().await;
    assert!(test_res.ok, "expected ok, got: {}", test_res.message);
    assert_eq!(test_res.protocol_used.as_deref(), Some("responses"));

    // Direct Responses API with output_text
    let addr2 = spawn_scripted_http(vec![(
        200,
        r#"{"output_text":"{\"translated_subject\":\"你好\",\"translated_body\":\"正文\"}"}"#
            .to_owned(),
    )])
    .await;
    let cfg2 = AiConfig {
        enabled: true,
        api_protocol: OpenAiProtocol::Responses,
        base_url: format!("http://{addr2}/v1"),
        model: "gpt-5.3-codex".to_owned(),
        ..AiConfig::default()
    };
    let client2 = AiClient::new(cfg2, Some(SecretValue::new("sk-test"))).unwrap();
    let (subj, body) = client2.translate("Hello", "Body", "zh-CN").await.unwrap();
    assert_eq!(subj, "你好");
    assert_eq!(body, "正文");
}

#[tokio::test]
async fn list_models_parses_standard_and_fallback_payloads() {
    let addr = spawn_scripted_http(vec![
        (
            200,
            r#"{"data":[{"id":"gpt-5-codex","owned_by":"openai"},{"id":"claude-sonnet-4","owned_by":"anthropic"},{"id":"gpt-5-codex","owned_by":"openai"}]}"#.to_owned(),
        ),
        (
            200,
            r#"{"models":["gemini-2.5-pro","deepseek-r1"]}"#.to_owned(),
        ),
    ])
    .await;

    let cfg = AiConfig {
        enabled: true,
        base_url: format!("http://{addr}/v1"),
        ..AiConfig::default()
    };
    let client = AiClient::new(cfg, Some(SecretValue::new("sk-test"))).unwrap();
    let m1 = client.list_models().await.unwrap();
    assert_eq!(m1.len(), 2);
    assert_eq!(m1[0].id, "claude-sonnet-4");
    assert_eq!(m1[1].id, "gpt-5-codex");

    let m2 = client.list_models().await.unwrap();
    assert_eq!(m2.len(), 2);
    assert_eq!(m2[0].id, "deepseek-r1");
    assert_eq!(m2[1].id, "gemini-2.5-pro");
}

#[tokio::test]
async fn custom_cli_runs_safely_without_shell_injection() {
    // Test AcpFirst fallback to headless stdin mode with /bin/cat (does not speak ACP)
    let cfg = AiConfig {
        enabled: true,
        backend: AiBackend::Cli,
        cli_preset: AiCliPreset::Custom,
        cli_protocol: AiCliProtocol::AcpFirst,
        cli_command: "/bin/cat".to_owned(),
        cli_timeout_secs: 15,
        ..AiConfig::default()
    };
    let client = AiClient::new(cfg, None).unwrap();
    let (out, tag) = client
        .complete_with_meta("SYS", "hello $(whoami) `id`")
        .await
        .unwrap();
    assert_eq!(tag, "cli:custom");
    assert!(out.contains("hello $(whoami) `id`"));

    // Test {prompt} arg mode with /bin/echo
    let cfg2 = AiConfig {
        enabled: true,
        backend: AiBackend::Cli,
        cli_preset: AiCliPreset::Custom,
        cli_protocol: AiCliProtocol::AcpFirst,
        cli_command: "/bin/echo {prompt}".to_owned(),
        cli_timeout_secs: 15,
        ..AiConfig::default()
    };
    let client2 = AiClient::new(cfg2, None).unwrap();
    let (out2, _) = client2
        .complete_with_meta("SYS", "plain text")
        .await
        .unwrap();
    assert!(out2.contains("plain text"));

    // Headless CLI fallback in complete_stream emits full stdout via on_delta
    let mut cli_deltas = Vec::new();
    let streamed = client
        .complete_stream("SYS", "headless stream payload", |d| cli_deltas.push(d))
        .await
        .unwrap();
    assert!(streamed.contains("headless stream payload"));
    assert_eq!(cli_deltas, vec![streamed]);

    // ANSI stripping
    assert_eq!(strip_ansi("\x1b[32mOK\x1b[0m"), "OK");
}

#[tokio::test]
async fn reasoning_effort_serializes_correctly_for_both_protocols() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        for idx in 0..3 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            let req_str = String::from_utf8_lossy(&buf[..n]).into_owned();
            captured_srv.lock().await.push(req_str);
            let body = if idx == 2 {
                r#"{"output_text":"OK"}"#
            } else {
                r#"{"choices":[{"message":{"content":"OK"}}]}"#
            };
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    // 1. Default -> neither reasoning_effort nor reasoning sent
    let c1 = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            reasoning_effort: ReasoningEffort::Default,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();
    assert!(c1.test_connection().await.ok);

    // 2. ChatCompletions + High -> reasoning_effort="high", temperature omitted
    let c2 = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            reasoning_effort: ReasoningEffort::High,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-6-luna".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();
    assert!(c2.test_connection().await.ok);

    // 3. Responses + Xhigh -> reasoning={"effort":"xhigh"}
    let c3 = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::Responses,
            reasoning_effort: ReasoningEffort::Xhigh,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-5.3-codex".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();
    assert!(c3.test_connection().await.ok);

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 3);
    assert!(!reqs[0].contains("reasoning_effort"));
    assert!(reqs[0].contains("\"temperature\""));
    assert!(reqs[1].contains("\"reasoning_effort\":\"high\""));
    assert!(!reqs[1].contains("\"temperature\""));
    assert!(reqs[2].contains("\"reasoning\":{\"effort\":\"xhigh\"}"));
}

#[tokio::test]
async fn summarize_includes_explicit_output_language_instruction() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        for _ in 0..2 {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            captured_srv
                .lock()
                .await
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            let body = r#"{"choices":[{"message":{"content":"{\"tldr\":\"摘要\",\"bullet_points\":[]}"}}]}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();
    let _ = client
        .summarize("AWS Alert", "Suspicious activity", Some("zh-CN"))
        .await
        .unwrap();
    let _ = client
        .summarize("AWS Alert", "Suspicious activity", None)
        .await
        .unwrap();

    let reqs = captured.lock().await;
    assert!(reqs[0].contains("Simplified Chinese (zh-CN)"));
    assert!(reqs[1].contains("email's language"));
}

#[tokio::test]
async fn draft_reply_transmits_custom_instruction_and_output_language() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(Vec::<String>::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        let replies = [
            r#"{"choices":[{"message":{"content":"你好，确认参会，方便先发一下会议议程吗？"}}]}"#,
            r#"{"choices":[{"message":{"content":"Thanks, sounds good!"}}]}"#,
        ];
        for body in replies {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            captured_srv
                .lock()
                .await
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::ChatCompletions,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    let (subj1, body1) = client
        .draft_reply(
            "Q3 Launch Sync",
            "Alice <alice@example.com>",
            "Can we meet Thursday at 3pm?",
            Some("接受邀请并询问议程"),
            Some("zh-CN"),
        )
        .await
        .unwrap();
    assert_eq!(subj1, "Re: Q3 Launch Sync");
    assert_eq!(body1, "你好，确认参会，方便先发一下会议议程吗？");

    let (subj2, body2) = client
        .draft_reply(
            "Re: Q3 Launch Sync",
            "Alice <alice@example.com>",
            "Sounds good!",
            None,
            None,
        )
        .await
        .unwrap();
    assert_eq!(subj2, "Re: Q3 Launch Sync");
    assert_eq!(body2, "Thanks, sounds good!");

    let reqs = captured.lock().await;
    assert_eq!(reqs.len(), 2);
    assert!(reqs[0].contains("接受邀请并询问议程"));
    assert!(reqs[0].contains("Simplified Chinese (zh-CN)"));
    assert!(reqs[1].contains("Write a polite, concise reply."));
}
