#![forbid(unsafe_code)]

use std::collections::HashSet;
use std::sync::Arc;

use plume_ai::{
    AiBatchAnalyzeOutput, AiClient, BatchEmailInput, MAX_BATCH_ANALYZE_MESSAGES,
    detect_text_language, normalize_batch_mode,
};
use plume_core::{AiBackend, AiConfig, AiScenario, CoreError, MessageDetail, MessageId};
use plume_protocol::{
    AiBatchAnalyzeParams, AiBatchAnalyzeResult, AiBatchFactRow, AiBatchTriageItem, ERR_INTERNAL,
    ERR_INVALID_PARAMS, ERR_NOT_FOUND, RpcResponse,
};
use serde_json::Value;

use super::{ok_serialized, parse_params};
use crate::DaemonState;

const AI_NOT_CONFIGURED_MSG: &str = "AI_NOT_CONFIGURED: AI Assistant is disabled. Enable and configure an AI provider in Settings -> AI.";
const MAX_EXCERPT_CHARS: usize = 600;

pub(super) async fn handle_ai_batch_analyze(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiBatchAnalyzeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    let mut unique_ids = Vec::new();
    let mut seen = HashSet::new();
    for msg_id in p.message_ids {
        let trimmed = msg_id.as_str().trim();
        if trimmed.is_empty() {
            continue;
        }
        if seen.insert(trimmed.to_owned()) {
            unique_ids.push(MessageId::new(trimmed));
            if unique_ids.len() >= MAX_BATCH_ANALYZE_MESSAGES {
                break;
            }
        }
    }

    if unique_ids.is_empty() {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, "message_ids must not be empty");
    }

    let settings = state.store.get_settings().await.unwrap_or_default();
    if !settings.ai.is_configured() && !state.config.demo_mode {
        return RpcResponse::err(id, ERR_INVALID_PARAMS, AI_NOT_CONFIGURED_MSG);
    }

    let mut inputs = Vec::with_capacity(unique_ids.len());
    for msg_id in unique_ids {
        if let Ok(detail) = state.store.get_message_detail(msg_id, false, true).await {
            inputs.push(build_batch_input(&detail));
        }
    }

    if inputs.is_empty() {
        return RpcResponse::err(id, ERR_NOT_FOUND, "no matching messages found for batch analysis");
    }

    let mode = normalize_batch_mode(&p.mode);
    let scenario = if mode == "priority_triage" || mode == "triage" {
        AiScenario::Triage
    } else {
        AiScenario::Analysis
    };
    let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario);
    let output_lang = effective_ai.resolved_output_language(p.output_language.as_deref());

    if settings.ai.is_configured() {
        let cache_key = build_batch_cache_key(
            &effective_ai,
            scenario,
            temp_override,
            mode,
            output_lang.as_deref(),
            &inputs,
        );
        if !p.force_refresh
            && let Ok(Some(cached_json)) = state.store.get_ai_cache(cache_key.clone()).await
            && let Ok(mut cached) = serde_json::from_str::<AiBatchAnalyzeResult>(&cached_json)
        {
            cached.cached = true;
            return ok_serialized(id, cached);
        }

        let api_key = settings
            .ai
            .api_key_vault_id
            .as_deref()
            .and_then(|k| state.vault.get(k).ok());
        let client = match AiClient::for_scenario(&settings.ai, api_key, scenario) {
            Ok(c) => c,
            Err(e) => return RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };

        return match client
            .analyze_message_batch(&inputs, mode, output_lang.as_deref())
            .await
        {
            Ok(output) => {
                let result = map_ai_output(output, false);
                if let Ok(json_str) = serde_json::to_string(&result) {
                    let _ = state
                        .store
                        .set_ai_cache(cache_key, "ai.batch_analyze".to_owned(), json_str)
                        .await;
                }
                ok_serialized(id, result)
            }
            Err(CoreError::InvalidArgument(msg)) => RpcResponse::err(id, ERR_INVALID_PARAMS, msg),
            Err(e) => RpcResponse::err(id, ERR_INTERNAL, e.to_string()),
        };
    }

    let explicit_req = p.output_language.as_deref().map(str::trim).filter(|s| {
        !s.is_empty() && !s.eq_ignore_ascii_case("auto") && !s.eq_ignore_ascii_case("follow_target")
    });
    let explicit_cfg = Some(settings.ai.output_language.trim()).filter(|s| {
        !s.is_empty() && !s.eq_ignore_ascii_case("auto") && !s.eq_ignore_ascii_case("follow_target")
    });
    let ui_locale = p.ui_locale.as_deref().map(str::trim).filter(|s| !s.is_empty());
    let resolved_demo_lang = explicit_req
        .or(explicit_cfg)
        .or(ui_locale)
        .or_else(|| output_lang.as_deref().map(str::trim).filter(|s| !s.is_empty()));
    let demo_result = build_demo_batch_result(&inputs, mode, resolved_demo_lang);
    ok_serialized(id, demo_result)
}

pub(super) fn build_batch_input(detail: &MessageDetail) -> BatchEmailInput {
    let summary = &detail.summary;
    let sender_name = summary
        .from
        .name
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| summary.from.address.trim())
        .to_owned();
    let sender_addr = summary.from.address.trim().to_owned();
    let raw_body = if detail.text_body.trim().is_empty() {
        summary.snippet.as_str()
    } else {
        detail.text_body.as_str()
    };
    let collapsed_body: String = raw_body
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(MAX_EXCERPT_CHARS)
        .collect();
    let sample_for_lang = format!("{} {}", summary.subject, collapsed_body);
    let detected_language = detect_text_language(&sample_for_lang).to_owned();
    let attachment_names = detail
        .attachments
        .iter()
        .map(|a| a.filename.clone())
        .collect();

    BatchEmailInput {
        message_id: summary.id.as_str().to_owned(),
        sender_name,
        sender_addr,
        subject: summary.subject.trim().to_owned(),
        date_ts: summary.date_ts,
        snippet: summary.snippet.trim().to_owned(),
        body_excerpt: collapsed_body,
        is_read: summary.is_read,
        is_starred: summary.is_starred,
        needs_reply: summary.needs_reply,
        has_attachments: summary.has_attachments,
        attachment_names,
        detected_language,
    }
}

pub(super) fn build_batch_cache_key(
    effective_ai: &AiConfig,
    scenario: AiScenario,
    temp_override: Option<f32>,
    mode: &str,
    output_lang: Option<&str>,
    inputs: &[BatchEmailInput],
) -> String {
    let temp_tag = temp_override
        .map(|t| format!("t{:.2}", t))
        .unwrap_or_else(|| "td".to_owned());
    let backend_fp = match effective_ai.backend {
        AiBackend::Api => format!(
            "api:{:?}:{:?}:{}:{}:{}",
            effective_ai.api_protocol,
            effective_ai.reasoning_effort,
            temp_tag,
            effective_ai.base_url.trim(),
            effective_ai.model.trim()
        ),
        AiBackend::Cli => format!(
            "cli:{:?}:{:?}:{:?}:{}:{}:{}",
            effective_ai.cli_preset,
            effective_ai.cli_protocol,
            effective_ai.reasoning_effort,
            temp_tag,
            effective_ai.cli_model.trim(),
            effective_ai.cli_command.trim()
        ),
    };

    let mut tuples: Vec<String> = inputs
        .iter()
        .map(|item| {
            format!(
                "{}|{}|{}|{}|{}",
                item.message_id,
                item.date_ts,
                item.is_read as u8,
                item.is_starred as u8,
                item.needs_reply as u8
            )
        })
        .collect();
    tuples.sort();

    let mut hash: u64 = 0xcbf29ce484222325;
    for entry in &tuples {
        for b in entry.as_bytes() {
            hash ^= *b as u64;
            hash = hash.wrapping_mul(0x100000001b3);
        }
        hash ^= b'\n' as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }

    let lang = output_lang
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("auto");
    format!(
        "ai.batch_analyze:v1:{mode}:{}:{lang}:{backend_fp}:{hash:016x}",
        scenario.as_str()
    )
}

pub(super) fn map_ai_output(output: AiBatchAnalyzeOutput, cached: bool) -> AiBatchAnalyzeResult {
    AiBatchAnalyzeResult {
        mode: output.mode,
        output_language: output.output_language,
        headline: output.headline,
        key_findings: output.key_findings,
        comparison_rows: output
            .comparison_rows
            .into_iter()
            .map(|r| AiBatchFactRow {
                message_id: MessageId::new(r.message_id),
                sender: r.sender,
                topic: r.topic,
                key_value: r.key_value,
                detected_language: r.detected_language,
                translated_summary: r.translated_summary,
            })
            .collect(),
        triage_items: output
            .triage_items
            .into_iter()
            .map(|t| AiBatchTriageItem {
                message_id: MessageId::new(t.message_id),
                priority: t.priority,
                recommended_action: t.recommended_action,
                reason: t.reason,
            })
            .collect(),
        analyzed_count: output.analyzed_count,
        languages_detected: output.languages_detected,
        cached,
    }
}

pub(super) fn build_demo_batch_result(
    inputs: &[BatchEmailInput],
    mode: &str,
    output_lang: Option<&str>,
) -> AiBatchAnalyzeResult {
    let resolved_lang = match output_lang {
        Some(code) => code.to_owned(),
        None => {
            let zh_hits = inputs
                .iter()
                .filter(|i| i.detected_language == "zh")
                .count();
            if zh_hits * 2 >= inputs.len() {
                "zh-Hans".to_owned()
            } else {
                "en".to_owned()
            }
        }
    };
    let is_zh = resolved_lang.to_ascii_lowercase().starts_with("zh");

    let mut languages_detected = Vec::new();
    let mut comparison_rows = Vec::with_capacity(inputs.len());
    let mut triage_items = Vec::with_capacity(inputs.len());
    let mut amounts_found = Vec::new();
    let mut deadline_hits = 0usize;
    let mut attachments_total = 0usize;

    for item in inputs {
        if !languages_detected
            .iter()
            .any(|l: &String| l == &item.detected_language)
        {
            languages_detected.push(item.detected_language.clone());
        }
        attachments_total += item.attachment_names.len();

        let full_text = format!("{} {} {}", item.subject, item.snippet, item.body_excerpt);
        let amount = extract_first_amount(&full_text);
        if let Some(ref amt) = amount {
            amounts_found.push(amt.clone());
        }
        let deadline = extract_deadline_cue(&full_text, is_zh);
        if deadline.is_some() {
            deadline_hits += 1;
        }

        let (priority, action, reason) = classify_demo_triage(item, &amount, &deadline, is_zh);
        let key_value = pick_demo_key_value(mode, item, &amount, &deadline, priority, is_zh);
        let translated_summary = build_demo_row_summary(item, is_zh);

        comparison_rows.push(AiBatchFactRow {
            message_id: MessageId::new(&item.message_id),
            sender: item.sender_name.clone(),
            topic: if item.subject.is_empty() {
                if is_zh {
                    "（无主题）".to_owned()
                } else {
                    "(No Subject)".to_owned()
                }
            } else {
                item.subject.clone()
            },
            key_value,
            detected_language: item.detected_language.clone(),
            translated_summary,
        });

        triage_items.push(AiBatchTriageItem {
            message_id: MessageId::new(&item.message_id),
            priority: priority.to_owned(),
            recommended_action: action.to_owned(),
            reason,
        });
    }

    triage_items.sort_by_key(|t| match t.priority.as_str() {
        "p0" => 0u8,
        "p1" => 1u8,
        _ => 2u8,
    });

    let p0_count = triage_items.iter().filter(|t| t.priority == "p0").count();
    let p1_count = triage_items.iter().filter(|t| t.priority == "p1").count();
    let p2_count = triage_items.iter().filter(|t| t.priority == "p2").count();

    let headline = build_demo_headline(
        mode,
        inputs.len(),
        p0_count,
        p1_count,
        p2_count,
        &amounts_found,
        deadline_hits,
        &languages_detected,
        is_zh,
    );
    let key_findings = build_demo_findings(
        inputs,
        p0_count,
        p1_count,
        p2_count,
        &amounts_found,
        deadline_hits,
        attachments_total,
        &languages_detected,
        is_zh,
    );

    AiBatchAnalyzeResult {
        mode: mode.to_owned(),
        output_language: resolved_lang,
        headline,
        key_findings,
        comparison_rows,
        triage_items,
        analyzed_count: inputs.len(),
        languages_detected,
        cached: false,
    }
}

fn classify_demo_triage(
    item: &BatchEmailInput,
    amount: &Option<String>,
    deadline: &Option<String>,
    is_zh: bool,
) -> (&'static str, &'static str, String) {
    let lower = format!("{} {}", item.subject, item.snippet).to_ascii_lowercase();
    let is_urgent_kw = lower.contains("urgent")
        || lower.contains("asap")
        || lower.contains("failed")
        || lower.contains("overdue")
        || lower.contains("security")
        || lower.contains("action required")
        || lower.contains("紧急")
        || lower.contains("截止")
        || lower.contains("加急");
    let is_newsletter_kw = lower.contains("digest")
        || lower.contains("newsletter")
        || lower.contains("weekly")
        || lower.contains("unsubscribe")
        || lower.contains("promotion")
        || lower.contains("周报")
        || lower.contains("简讯");

    if item.needs_reply || is_urgent_kw {
        let action = if item.needs_reply { "reply" } else { "star" };
        let reason = if is_zh {
            if let Some(dl) = deadline {
                format!("含明确时间节点（{dl}）且等待处理，建议优先回复或加星。")
            } else {
                "标记为待回复或包含紧急信号，建议设为 P0 优先处理。".to_owned()
            }
        } else if let Some(dl) = deadline {
            format!("Contains time-sensitive cue ({dl}) and needs prompt response.")
        } else {
            "Marked as needing reply or carries urgent signals; prioritize first.".to_owned()
        };
        return ("p0", action, reason);
    }

    if item.is_starred || amount.is_some() || deadline.is_some() || !item.is_read {
        let action = if item.is_starred { "keep" } else { "snooze" };
        let reason = if is_zh {
            if let Some(amt) = amount {
                format!("涉及关键金额/商业条款（{amt}），建议本周核对并跟进。")
            } else if let Some(dl) = deadline {
                format!("包含截止/日程线索（{dl}），建议纳入近期跟进。")
            } else {
                "未读或已关注邮件，建议稍后集中处理。".to_owned()
            }
        } else if let Some(amt) = amount {
            format!("Mentions commercial figure ({amt}); review and follow up this week.")
        } else if let Some(dl) = deadline {
            format!("Includes schedule cue ({dl}); keep on your follow-up radar.")
        } else {
            "Unread or starred item worth a scheduled review.".to_owned()
        };
        return ("p1", action, reason);
    }

    let reason = if is_zh {
        if is_newsletter_kw {
            "订阅简讯或周期通知，已读且无待办，可一键归档。"
        } else {
            "已读参考类信息，未检测到紧急截止或回复要求，可安全归档。"
        }
    } else if is_newsletter_kw {
        "Routine digest or newsletter with no pending action; safe to archive."
    } else {
        "Read informational update with no urgent blocker; safe to archive."
    };
    ("p2", "archive", reason.to_owned())
}

fn pick_demo_key_value(
    mode: &str,
    item: &BatchEmailInput,
    amount: &Option<String>,
    deadline: &Option<String>,
    priority: &str,
    is_zh: bool,
) -> String {
    match mode {
        "compare_quotes" => {
            if let Some(amt) = amount {
                return amt.clone();
            }
            if !item.attachment_names.is_empty() {
                return if is_zh {
                    format!("附件 {} 份", item.attachment_names.len())
                } else {
                    format!("{} attachment(s)", item.attachment_names.len())
                };
            }
        }
        "commitments_deadlines" => {
            if let Some(dl) = deadline {
                return dl.clone();
            }
            if item.needs_reply {
                return if is_zh {
                    "等待回复确认".to_owned()
                } else {
                    "Awaiting reply".to_owned()
                };
            }
        }
        "priority_triage" => {
            return match (priority, is_zh) {
                ("p0", true) => "P0 · 立即处理".to_owned(),
                ("p0", false) => "P0 · Immediate".to_owned(),
                ("p1", true) => "P1 · 本周跟进".to_owned(),
                ("p1", false) => "P1 · Follow-up".to_owned(),
                (_, true) => "P2 · 可归档".to_owned(),
                (_, false) => "P2 · Archive".to_owned(),
            };
        }
        _ => {
            if let Some(amt) = amount {
                return amt.clone();
            }
            if let Some(dl) = deadline {
                return dl.clone();
            }
        }
    }

    if item.needs_reply {
        if is_zh { "待回复".to_owned() } else { "Needs reply".to_owned() }
    } else if !item.is_read {
        if is_zh { "未读".to_owned() } else { "Unread".to_owned() }
    } else if item.has_attachments {
        if is_zh { "含附件".to_owned() } else { "Has attachment".to_owned() }
    } else if is_zh {
        "参考信息".to_owned()
    } else {
        "FYI".to_owned()
    }
}

fn build_demo_row_summary(item: &BatchEmailInput, is_zh: bool) -> String {
    let base: String = if !item.snippet.is_empty() {
        item.snippet.chars().take(110).collect()
    } else {
        item.body_excerpt.chars().take(110).collect()
    };
    let clean = base.trim();
    if clean.is_empty() {
        return if is_zh {
            format!("来自 {} 的主题更新。", item.sender_name)
        } else {
            format!("Update from {}.", item.sender_name)
        };
    }
    let cross_lang = (is_zh && item.detected_language != "zh")
        || (!is_zh && item.detected_language != "en");
    if cross_lang {
        let lang_upper = item.detected_language.to_ascii_uppercase();
        if is_zh {
            format!("[{lang_upper} 原文要点] {clean}")
        } else {
            format!("[{lang_upper} summary] {clean}")
        }
    } else {
        clean.to_owned()
    }
}

#[allow(clippy::too_many_arguments)]
fn build_demo_headline(
    mode: &str,
    total: usize,
    p0: usize,
    p1: usize,
    p2: usize,
    amounts: &[String],
    deadline_hits: usize,
    languages: &[String],
    is_zh: bool,
) -> String {
    let multi_lang = languages.len() > 1;
    if is_zh {
        match mode {
            "compare_quotes" => {
                if !amounts.is_empty() {
                    format!(
                        "共对比 {total} 封邮件，提取到 {} 项关键金额/报价（{}），另有 {p0} 封需优先确认。",
                        amounts.len(),
                        amounts.iter().take(3).cloned().collect::<Vec<_>>().join(" / ")
                    )
                } else {
                    format!("已完成 {total} 封邮件横向对比，其中 {p0} 封高优先、{p1} 封待核对。")
                }
            }
            "commitments_deadlines" => format!(
                "在 {total} 封邮件中识别出 {deadline_hits} 处时间节点与 {p0} 项紧急承诺，建议先处理 P0 再清理 {p2} 封低优先邮件。"
            ),
            "priority_triage" => format!(
                "智能分拣完成：{total} 封邮件划分为 {p0} 封 P0 紧急、{p1} 封 P1 跟进与 {p2} 封 P2 可归档。"
            ),
            _ if multi_lang => format!(
                "已跨语种融合 {total} 封邮件（{}）：{p0} 封需立即关注，{p2} 封可一键归档。",
                languages.iter().map(|l| l.to_ascii_uppercase()).collect::<Vec<_>>().join("/")
            ),
            _ => format!(
                "已综合分析 {total} 封选中邮件：{p0} 封 P0 优先处理，{p1} 封 P1 本周跟进，{p2} 封 P2 可安全归档。"
            ),
        }
    } else {
        match mode {
            "compare_quotes" => {
                if !amounts.is_empty() {
                    format!(
                        "Compared {total} emails and surfaced {} commercial figures ({}), with {p0} urgent decision item(s).",
                        amounts.len(),
                        amounts.iter().take(3).cloned().collect::<Vec<_>>().join(" / ")
                    )
                } else {
                    format!("Compared {total} selected emails: {p0} urgent item(s) and {p1} follow-up(s) to review.")
                }
            }
            "commitments_deadlines" => format!(
                "Detected {deadline_hits} deadline cue(s) and {p0} urgent commitment(s) across {total} selected emails."
            ),
            "priority_triage" => format!(
                "Smart triage split {total} emails into {p0} P0 urgent, {p1} P1 follow-up, and {p2} P2 archive candidates."
            ),
            _ if multi_lang => format!(
                "Synthesized {total} cross-language emails ({}): {p0} urgent item(s) require action and {p2} can be archived.",
                languages.iter().map(|l| l.to_ascii_uppercase()).collect::<Vec<_>>().join("/")
            ),
            _ => format!(
                "Synthesized {total} selected emails: {p0} P0 immediate, {p1} P1 follow-up, and {p2} P2 safe to archive."
            ),
        }
    }
}

#[allow(clippy::too_many_arguments)]
fn build_demo_findings(
    inputs: &[BatchEmailInput],
    p0: usize,
    p1: usize,
    p2: usize,
    amounts: &[String],
    deadline_hits: usize,
    attachments_total: usize,
    languages: &[String],
    is_zh: bool,
) -> Vec<String> {
    let mut findings = Vec::new();
    let unread = inputs.iter().filter(|i| !i.is_read).count();

    if is_zh {
        findings.push(format!(
            "优先级分布：P0（立即处理）{p0} 封、P1（本周跟进）{p1} 封、P2（可归档）{p2} 封，其中未读 {unread} 封。"
        ));
        if !amounts.is_empty() {
            findings.push(format!(
                "检测到关键金额/报价：{}，建议在下方对比矩阵中核对发件人与对应条款。",
                amounts.iter().take(4).cloned().collect::<Vec<_>>().join("、")
            ));
        }
        if deadline_hits > 0 {
            findings.push(format!(
                "共有 {deadline_hits} 封邮件包含明确的截止时间或日程线索，建议优先标星锁定。"
            ));
        }
        if languages.len() > 1 {
            findings.push(format!(
                "检测到多语种混合（{}），已统一汇总为简体中文便于快速横向比对。",
                languages.iter().map(|l| l.to_ascii_uppercase()).collect::<Vec<_>>().join(" / ")
            ));
        } else if attachments_total > 0 {
            findings.push(format!(
                "选中集合共关联 {attachments_total} 个附件，点击对比表任意行可直接打开原邮件查看。"
            ));
        }
    } else {
        findings.push(format!(
            "Priority breakdown: {p0} P0 immediate, {p1} P1 follow-up, and {p2} P2 low-priority ({unread} unread)."
        ));
        if !amounts.is_empty() {
            findings.push(format!(
                "Detected financial figures: {}. Review each sender side-by-side in the matrix below.",
                amounts.iter().take(4).cloned().collect::<Vec<_>>().join(", ")
            ));
        }
        if deadline_hits > 0 {
            findings.push(format!(
                "{deadline_hits} email(s) reference a concrete deadline or timing commitment; star P0 items to prevent slippage."
            ));
        }
        if languages.len() > 1 {
            findings.push(format!(
                "Cross-language batch ({}) unified into English for rapid comparison.",
                languages.iter().map(|l| l.to_ascii_uppercase()).collect::<Vec<_>>().join(" / ")
            ));
        } else if attachments_total > 0 {
            findings.push(format!(
                "{attachments_total} attachment(s) referenced across this selection; click any row below to inspect the source message."
            ));
        }
    }

    findings
}

fn extract_first_amount(text: &str) -> Option<String> {
    for token in text.split_whitespace() {
        let cleaned = token.trim_matches(|c: char| matches!(c, ',' | '.' | ';' | ':' | ')' | '(' | ']' | '['));
        if cleaned.is_empty() {
            continue;
        }
        let has_currency_prefix = cleaned.starts_with('$')
            || cleaned.starts_with('€')
            || cleaned.starts_with('£')
            || cleaned.starts_with('¥')
            || cleaned.starts_with('￥');
        if has_currency_prefix && cleaned.chars().any(|c| c.is_ascii_digit()) {
            return Some(cleaned.to_owned());
        }
    }
    let upper = text.to_ascii_uppercase();
    for code in ["USD ", "EUR ", "CNY ", "RMB ", "JPY ", "GBP "] {
        if let Some(idx) = upper.find(code)
            && let Some(rest) = text.get(idx..)
        {
            let candidate: String = rest
                .split_whitespace()
                .take(2)
                .collect::<Vec<_>>()
                .join(" ")
                .trim_matches(|c: char| matches!(c, ',' | '.' | ';' | ':' | ')' | '('))
                .to_owned();
            if candidate.chars().any(|c| c.is_ascii_digit()) {
                return Some(candidate);
            }
        }
    }
    None
}

fn extract_deadline_cue(text: &str, is_zh: bool) -> Option<String> {
    let lower = text.to_ascii_lowercase();
    let cues: &[(&str, &str, &str)] = &[
        ("eod", "今日下班前 (EOD)", "Due EOD"),
        ("today", "今日截止", "Due today"),
        ("tomorrow", "明日截止", "Due tomorrow"),
        ("friday", "本周五截止", "Due Friday"),
        ("monday", "下周一节点", "Due Monday"),
        ("deadline", "含明确截止日", "Explicit deadline"),
        ("overdue", "已逾期风险", "Overdue"),
        ("expires", "即将到期", "Expiring soon"),
        ("今天", "今日处理", "Today"),
        ("明天", "明日节点", "Tomorrow"),
        ("本周五", "本周五截止", "Due Friday"),
        ("截止", "含截止时间", "Deadline noted"),
        ("到期", "即将到期", "Expiring soon"),
    ];
    for (needle, zh_label, en_label) in cues {
        if lower.contains(needle) || text.contains(needle) {
            return Some(if is_zh {
                (*zh_label).to_owned()
            } else {
                (*en_label).to_owned()
            });
        }
    }
    None
}
