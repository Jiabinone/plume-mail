use std::time::Duration;

use plume_core::{AiConfig, OpenAiProtocol, SecretValue};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::{AiClient, parse_polished_email_output, parse_streaming_summary};

#[test]
fn parse_streaming_summary_handles_editorial_lines_and_partial_text() {
    // 1. Standard editorial format with TL;DR prefix and mixed bullet markers
    let editorial = "\nTL;DR: Q4 hiring budget is approved.\n\n- Open two Rust engineer roles\n* Finalize interview rubric by Friday\n• Kick off recruiting next Monday\n";
    let parsed = parse_streaming_summary(editorial);
    assert_eq!(parsed.tldr, "Q4 hiring budget is approved.");
    assert_eq!(
        parsed.bullet_points,
        vec![
            "Open two Rust engineer roles".to_owned(),
            "Finalize interview rubric by Friday".to_owned(),
            "Kick off recruiting next Monday".to_owned(),
        ]
    );

    // 2. Chinese prefix & partial mid-stream text (incomplete bullet line)
    let partial_zh = "摘要：本周五下午召开版本评审会。\n- 提前提交测试报告\n- ";
    let parsed_zh = parse_streaming_summary(partial_zh);
    assert_eq!(parsed_zh.tldr, "本周五下午召开版本评审会。");
    assert_eq!(parsed_zh.bullet_points, vec!["提前提交测试报告".to_owned()]);

    // 3. Single-line partial text (first token burst)
    let single = "Still streaming the first";
    let parsed_single = parse_streaming_summary(single);
    assert_eq!(parsed_single.tldr, "Still streaming the first");
    assert!(parsed_single.bullet_points.is_empty());

    // 4. Empty / whitespace input never crashes
    let empty = parse_streaming_summary("   \n\t  ");
    assert_eq!(empty.tldr, "");
    assert!(empty.bullet_points.is_empty());

    // 5. Safety fallback when model outputs JSON AiSummaryResult anyway
    let json_raw =
        "```json\n{\"tldr\":\"Fallback summary\",\"bullet_points\":[\"Point A\",\"Point B\"]}\n```";
    let parsed_json = parse_streaming_summary(json_raw);
    assert_eq!(parsed_json.tldr, "Fallback summary");
    assert_eq!(
        parsed_json.bullet_points,
        vec!["Point A".to_owned(), "Point B".to_owned()]
    );

    // 6. Numbered list prefixes (1. / 2) / 1、) and plain takeaway lines after line 1
    let numbered = "Launch readiness check complete.\n1. Deploy staging build tonight\n2) Verify webhook signatures\n3、Notify customer success team\nFollow up with legal tomorrow\n1.\n2)\n";
    let parsed_numbered = parse_streaming_summary(numbered);
    assert_eq!(parsed_numbered.tldr, "Launch readiness check complete.");
    assert_eq!(
        parsed_numbered.bullet_points,
        vec![
            "Deploy staging build tonight".to_owned(),
            "Verify webhook signatures".to_owned(),
            "Notify customer success team".to_owned(),
            "Follow up with legal tomorrow".to_owned(),
        ]
    );
}

#[tokio::test]
async fn chat_completions_stream_surfaces_mid_stream_error_frame() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let _ = sock.read(&mut buf).await.unwrap();

        let header =
            "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
        sock.write_all(header.as_bytes()).await.unwrap();
        let chunks = [
            "data: {\"choices\":[{\"delta\":{\"content\":\"Partial summary...\"}}]}\n\n",
            "data: {\"error\":{\"message\":\"rate limit exceeded\"}}\n\n",
        ];
        for chunk in chunks {
            sock.write_all(chunk.as_bytes()).await.unwrap();
            sock.flush().await.unwrap();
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
        Some(SecretValue::new("sk-test")),
    )
    .unwrap();

    let mut deltas = Vec::new();
    let err = client
        .summarize_stream("Subject", "Body text", Some("en"), |d| deltas.push(d))
        .await
        .expect_err("mid-stream error frame must fail stream instead of returning partial text");
    assert_eq!(deltas, vec!["Partial summary...".to_owned()]);
    assert!(
        err.to_string().contains("rate limit exceeded"),
        "expected rate limit error, got: {err}"
    );
}

#[tokio::test]
async fn summarize_stream_parses_chat_completions_sse_deltas() {
    let captured = std::sync::Arc::new(tokio::sync::Mutex::new(String::new()));
    let captured_srv = captured.clone();
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        let (mut sock, _) = listener.accept().await.unwrap();
        let mut buf = [0u8; 8192];
        let n = sock.read(&mut buf).await.unwrap();
        *captured_srv.lock().await = String::from_utf8_lossy(&buf[..n]).into_owned();

        let header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n";
        sock.write_all(header.as_bytes()).await.unwrap();
        sock.flush().await.unwrap();

        let sse_chunks = [
            "data: {\"choices\":[{\"delta\":{\"content\":\"Q4 预算已获批\"}}]}\n\n",
            "data: {\"choices\":[{\"delta\":{\"content\":\"。\\n- 招聘两名\"}}]}\n\n",
            "data: {\"choices\":[{\"delta\":{\"content\":\"工程师\\n- 下周启动\"}}]}\n\n",
            "data: [DONE]\n\n",
        ];
        for chunk in sse_chunks {
            sock.write_all(chunk.as_bytes()).await.unwrap();
            sock.flush().await.unwrap();
            tokio::time::sleep(Duration::from_millis(2)).await;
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
        Some(SecretValue::new("sk-test")),
    )
    .unwrap();

    let mut deltas = Vec::new();
    let summary = client
        .summarize_stream(
            "Q4 Budget",
            "The Q4 engineering budget is approved.",
            Some("zh-CN"),
            |d| deltas.push(d),
        )
        .await
        .unwrap();

    assert_eq!(
        deltas,
        vec![
            "Q4 预算已获批".to_owned(),
            "。\n- 招聘两名".to_owned(),
            "工程师\n- 下周启动".to_owned(),
        ]
    );
    assert_eq!(summary.tldr, "Q4 预算已获批。");
    assert_eq!(
        summary.bullet_points,
        vec!["招聘两名工程师".to_owned(), "下周启动".to_owned()]
    );
    let req_raw = captured.lock().await.clone();
    assert!(req_raw.contains("\"stream\":true"));
    assert!(req_raw.contains("Simplified Chinese (zh-CN)"));
}

#[tokio::test]
async fn draft_reply_stream_parses_responses_api_sse_and_json_fallback() {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();

    tokio::spawn(async move {
        // 1. Responses API SSE stream
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            sock.write_all(header.as_bytes()).await.unwrap();
            let events = [
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Hi Alice, \"}\n\n",
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Thursday works great!\"}\n\n",
                "event: response.completed\ndata: {\"type\":\"response.completed\"}\n\n",
            ];
            for ev in events {
                sock.write_all(ev.as_bytes()).await.unwrap();
                sock.flush().await.unwrap();
                tokio::time::sleep(Duration::from_millis(2)).await;
            }
        }
        // 2. Non-SSE application/json fallback on Responses API
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let body = r#"{"output_text":"Sure, let us move to Friday."}"#;
            let resp = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
        // 3. Auto fallback: Chat Completions 404 -> Responses SSE
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let body = r#"{"error":{"message":"not found"}}"#;
            let resp = format!(
                "HTTP/1.1 404 Not Found\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                body.len(),
                body
            );
            sock.write_all(resp.as_bytes()).await.unwrap();
        }
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let _ = sock.read(&mut buf).await.unwrap();
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            sock.write_all(header.as_bytes()).await.unwrap();
            let ev = "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Auto fallback worked!\"}\n\ndata: [DONE]\n\n";
            sock.write_all(ev.as_bytes()).await.unwrap();
            sock.flush().await.unwrap();
        }
    });

    // Case 1: Responses SSE
    let client_resp = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::Responses,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-5.3-codex".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();
    let mut d1 = Vec::new();
    let (subj1, body1) = client_resp
        .draft_reply_stream(
            "Sync",
            "Alice <alice@example.com>",
            "Thursday?",
            Some("Confirm"),
            Some("en"),
            |d| d1.push(d),
        )
        .await
        .unwrap();
    assert_eq!(subj1, "Re: Sync");
    assert_eq!(
        d1,
        vec!["Hi Alice, ".to_owned(), "Thursday works great!".to_owned()]
    );
    assert_eq!(body1, "Hi Alice, Thursday works great!");

    // Case 2: Non-SSE application/json fallback
    let mut d2 = Vec::new();
    let (subj2, body2) = client_resp
        .draft_reply_stream(
            "Re: Sync",
            "Alice <alice@example.com>",
            "Thursday?",
            Some("Move to Friday"),
            Some("en"),
            |d| d2.push(d),
        )
        .await
        .unwrap();
    assert_eq!(subj2, "Re: Sync");
    assert_eq!(d2, vec!["Sure, let us move to Friday.".to_owned()]);
    assert_eq!(body2, "Sure, let us move to Friday.");

    // Case 3: OpenAiProtocol::Auto fallback from Chat 404 -> Responses SSE
    let client_auto = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::Auto,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-4o-mini".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();
    let mut d3 = Vec::new();
    let (_, body3) = client_auto
        .draft_reply_stream("Sync", "Alice", "Hello", None, None, |d| d3.push(d))
        .await
        .unwrap();
    assert_eq!(d3, vec!["Auto fallback worked!".to_owned()]);
    assert_eq!(body3, "Auto fallback worked!");
}

#[tokio::test]
async fn polish_text_stream_streams_sse_parses_subject_and_strips_fences() {
    use std::sync::{Arc, Mutex};
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let captured_requests: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(Vec::new()));
    let reqs_server = Arc::clone(&captured_requests);

    tokio::spawn(async move {
        // 1. Responses SSE stream with SUBJECT + --- + body
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            reqs_server
                .lock()
                .unwrap()
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            sock.write_all(header.as_bytes()).await.unwrap();
            let events = [
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"SUBJECT: Product Launch Sync — Tue 10:00 AM\\n---\\n\"}\n\n",
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Hi Alex,\\n\\nPlease confirm Tuesday at 10:00 AM.\"}\n\n",
                "event: response.completed\ndata: {\"type\":\"response.completed\"}\n\n",
            ];
            for ev in events {
                sock.write_all(ev.as_bytes()).await.unwrap();
                sock.flush().await.unwrap();
                tokio::time::sleep(Duration::from_millis(2)).await;
            }
        }
        // 2. Responses SSE body-only wrapped in markdown fences (include_subject = false)
        {
            let (mut sock, _) = listener.accept().await.unwrap();
            let mut buf = [0u8; 8192];
            let n = sock.read(&mut buf).await.unwrap();
            reqs_server
                .lock()
                .unwrap()
                .push(String::from_utf8_lossy(&buf[..n]).into_owned());
            let header =
                "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n";
            sock.write_all(header.as_bytes()).await.unwrap();
            let events = [
                "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"```\\nCould you confirm Tuesday at 10:00 AM?\\n```\"}\n\n",
                "event: response.completed\ndata: {\"type\":\"response.completed\"}\n\n",
            ];
            for ev in events {
                sock.write_all(ev.as_bytes()).await.unwrap();
                sock.flush().await.unwrap();
            }
        }
    });

    let client = AiClient::new(
        AiConfig {
            enabled: true,
            api_protocol: OpenAiProtocol::Responses,
            base_url: format!("http://{addr}/v1"),
            model: "gpt-5.3-codex".to_owned(),
            ..AiConfig::default()
        },
        None,
    )
    .unwrap();

    // Case 1: include_subject = true with professional style
    let mut deltas1 = Vec::new();
    let (subj1, body1) = client
        .polish_text_stream(
            "launch sync",
            "hey alex confirm tue 10:00 am",
            "professional",
            true,
            |d| deltas1.push(d),
        )
        .await
        .unwrap();
    assert_eq!(deltas1.len(), 2);
    assert_eq!(subj1, "Product Launch Sync — Tue 10:00 AM");
    assert_eq!(body1, "Hi Alex,\n\nPlease confirm Tuesday at 10:00 AM.");

    // Case 2: include_subject = false with polite style preserves original subject and strips fences
    let mut deltas2 = Vec::new();
    let (subj2, body2) = client
        .polish_text_stream(
            "Original Subject",
            "confirm tue 10:00 am",
            "polite",
            false,
            |d| deltas2.push(d),
        )
        .await
        .unwrap();
    assert_eq!(subj2, "Original Subject");
    assert_eq!(body2, "Could you confirm Tuesday at 10:00 AM?");

    let recorded = captured_requests.lock().unwrap();
    assert_eq!(recorded.len(), 2);
    assert!(recorded[0].contains("professional business tone"));
    assert!(recorded[0].contains("STRICTLY preserve all factual details"));
    assert!(recorded[1].contains("warm, respectful, and diplomatic"));

    // Parser edge cases
    let (zh_subj, zh_body) = parse_polished_email_output(
        "主题：下周评审时间确认\n---\n您好，请确认周二上午 10:00。",
        "原主题",
        true,
    );
    assert_eq!(zh_subj, "下周评审时间确认");
    assert_eq!(zh_body, "您好，请确认周二上午 10:00。");

    let (fallback_subj, fallback_body) =
        parse_polished_email_output("Plain body without header", "原主题", true);
    assert_eq!(fallback_subj, "原主题");
    assert_eq!(fallback_body, "Plain body without header");
}
