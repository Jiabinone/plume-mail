use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use plume_ai::{AiClient, TranslationGlossaryItem};
use plume_core::{AiBackend, AiConfig, AiScenario, OpenAiProtocol, ReasoningEffort};
use plume_protocol::{
    AiBenchmarkProbeParams, AiBenchmarkProbeResult, ERR_INVALID_PARAMS, RpcResponse,
    TranslationGlossaryParam,
};
use serde_json::Value;

use super::ai_stream::resolve_ai_api_key;
use super::{ok_serialized, parse_params};
use crate::DaemonState;

/// Handles `ai.benchmark_probe`: executes a non-destructive streaming translation probe
/// measuring true TTFT, total latency, throughput, glossary lock adherence, and fact fidelity.
pub(super) async fn handle_ai_benchmark_probe(
    state: &Arc<DaemonState>,
    id: &str,
    params: Value,
) -> RpcResponse {
    let p: AiBenchmarkProbeParams = match parse_params(params) {
        Ok(v) => v,
        Err(e) => return RpcResponse::err(id, ERR_INVALID_PARAMS, e),
    };

    if p.sample_subject.trim().is_empty() && p.sample_body.trim().is_empty() {
        return RpcResponse::err(
            id,
            ERR_INVALID_PARAMS,
            "benchmark sample_subject and sample_body cannot both be empty",
        );
    }

    let stored_ai = state.store.get_settings().await.unwrap_or_default().ai;
    let mut effective_cfg = p.config_override.clone().unwrap_or(stored_ai);

    if let Some(proto) = p.protocol_override {
        effective_cfg.api_protocol = proto;
    }
    if let Some(model) = p
        .model_override
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        match effective_cfg.backend {
            AiBackend::Api => effective_cfg.model = model.to_owned(),
            AiBackend::Cli => effective_cfg.cli_model = model.to_owned(),
        }
    }
    if let Some(effort) = p.reasoning_effort_override {
        effective_cfg.reasoning_effort = effort;
    }

    // Isolate benchmark arm temperature without accidentally inheriting unrelated saved route overrides.
    if let Some(temp) = p.temperature_override {
        let clamped_x100 = (temp.clamp(0.0, 1.5) * 100.0).round() as u16;
        effective_cfg.scenario_routes.translation.enabled = true;
        effective_cfg.scenario_routes.translation.model = None;
        effective_cfg.scenario_routes.translation.reasoning_effort = None;
        effective_cfg.scenario_routes.translation.output_language = None;
        effective_cfg.scenario_routes.translation.temperature_x100 = Some(clamped_x100);
    } else {
        effective_cfg.scenario_routes.translation.enabled = false;
    }

    let target_language = {
        let trimmed = p.target_language.trim();
        if !trimmed.is_empty() {
            trimmed.to_owned()
        } else if !effective_cfg.target_language.trim().is_empty() {
            effective_cfg.target_language.trim().to_owned()
        } else {
            "zh-CN".to_owned()
        }
    };
    let tone = p
        .tone
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("formal")
        .to_owned();

    let protocol_used = resolve_protocol_label(&effective_cfg);
    let model_used = resolve_model_label(&effective_cfg);
    let reasoning_label = reasoning_effort_label(effective_cfg.reasoning_effort).to_owned();

    let api_key = resolve_ai_api_key(state, &effective_cfg, p.api_key_plaintext).await;

    let should_simulate_demo = state.config.demo_mode
        && (!effective_cfg.enabled
            || (effective_cfg.backend == AiBackend::Api
                && api_key.is_none()
                && is_cloud_endpoint_requiring_key(&effective_cfg.base_url)));

    if should_simulate_demo {
        let result = run_demo_probe(
            &effective_cfg,
            &protocol_used,
            &model_used,
            &reasoning_label,
            &target_language,
            &p.sample_subject,
            &p.sample_body,
            &p.glossary,
            &p.expected_facts,
        )
        .await;
        return ok_serialized(id, result);
    }

    if !effective_cfg.enabled {
        return ok_serialized(
            id,
            build_error_result(
                protocol_used,
                model_used,
                reasoning_label,
                "AI Assistant is disabled. Enable AI and configure an endpoint in Settings -> AI to run live probes.".to_owned(),
            ),
        );
    }

    if !effective_cfg.is_configured() {
        return ok_serialized(
            id,
            build_error_result(
                protocol_used,
                model_used,
                reasoning_label,
                "AI endpoint URL or model is empty. Configure Base URL and Model first.".to_owned(),
            ),
        );
    }

    let client = match AiClient::for_scenario(&effective_cfg, api_key, AiScenario::Translation) {
        Ok(c) => c,
        Err(err) => {
            return ok_serialized(
                id,
                build_error_result(protocol_used, model_used, reasoning_label, err.to_string()),
            );
        }
    };

    let glossary_items: Vec<TranslationGlossaryItem> = p
        .glossary
        .iter()
        .map(|g| TranslationGlossaryItem {
            source: g.source.clone(),
            target: g.target.clone(),
            preserve_original: g.preserve_original,
            note: g.note.clone(),
        })
        .collect();

    let started = Instant::now();
    let first_delta_ms: Arc<Mutex<Option<u64>>> = Arc::new(Mutex::new(None));
    let first_delta_hook = Arc::clone(&first_delta_ms);
    let streamed_chars = Arc::new(AtomicU64::new(0));
    let streamed_chars_hook = Arc::clone(&streamed_chars);

    let stream_result = client
        .translate_stream(
            &p.sample_subject,
            &p.sample_body,
            &target_language,
            &tone,
            &glossary_items,
            move |delta| {
                if delta.is_empty() {
                    return;
                }
                streamed_chars_hook.fetch_add(delta.chars().count() as u64, Ordering::Relaxed);
                if let Ok(mut guard) = first_delta_hook.lock()
                    && guard.is_none()
                {
                    *guard = Some(started.elapsed().as_millis() as u64);
                }
            },
        )
        .await;

    let total_latency_ms = started.elapsed().as_millis().max(1) as u64;
    let measured_ttft_ms = first_delta_ms
        .lock()
        .ok()
        .and_then(|guard| *guard)
        .unwrap_or(total_latency_ms)
        .min(total_latency_ms);

    match stream_result {
        Ok(output) => {
            let parsed_chars = (output.translated_subject.chars().count()
                + output.translated_body.chars().count()) as u64;
            let output_chars = parsed_chars.max(streamed_chars.load(Ordering::Relaxed));
            let scored = score_probe_output(
                false,
                protocol_used,
                model_used,
                reasoning_label,
                measured_ttft_ms,
                total_latency_ms,
                output_chars,
                output.translated_subject,
                output.translated_body,
                &p.glossary,
                &p.expected_facts,
            );
            ok_serialized(id, scored)
        }
        Err(err) => ok_serialized(
            id,
            build_error_result(protocol_used, model_used, reasoning_label, err.to_string()),
        ),
    }
}

fn build_error_result(
    protocol_used: String,
    model_used: String,
    reasoning_effort: String,
    error: String,
) -> AiBenchmarkProbeResult {
    AiBenchmarkProbeResult {
        ok: false,
        error: Some(error),
        is_demo_simulated: false,
        protocol_used,
        model_used,
        reasoning_effort,
        ttft_ms: 0,
        total_latency_ms: 0,
        output_chars: 0,
        chars_per_sec: 0.0,
        translated_subject: String::new(),
        translated_body: String::new(),
        glossary_total: 0,
        glossary_matched: 0,
        glossary_score_pct: 0,
        matched_terms: Vec::new(),
        missed_terms: Vec::new(),
        facts_total: 0,
        facts_preserved: 0,
        facts_score_pct: 0,
        missing_facts: Vec::new(),
        overall_score: 0,
    }
}

#[allow(clippy::too_many_arguments)]
fn score_probe_output(
    is_demo_simulated: bool,
    protocol_used: String,
    model_used: String,
    reasoning_effort: String,
    ttft_ms: u64,
    total_latency_ms: u64,
    output_chars: u64,
    translated_subject: String,
    translated_body: String,
    glossary: &[TranslationGlossaryParam],
    expected_facts: &[String],
) -> AiBenchmarkProbeResult {
    let combined = format!("{translated_subject}\n{translated_body}");
    let combined_lower = combined.to_lowercase();
    let combined_compact = normalize_fact_token(&combined);

    let mut glossary_total: u32 = 0;
    let mut glossary_matched: u32 = 0;
    let mut matched_terms: Vec<String> = Vec::new();
    let mut missed_terms: Vec<String> = Vec::new();

    for item in glossary {
        let source = item.source.trim();
        if source.is_empty() {
            continue;
        }
        let target_opt = item
            .target
            .as_deref()
            .map(str::trim)
            .filter(|s| !s.is_empty());

        glossary_total = glossary_total.saturating_add(1);
        let (expected_token, display_label) = if item.preserve_original || target_opt.is_none() {
            (source, source.to_owned())
        } else {
            let mapped = target_opt.unwrap_or(source);
            (mapped, format!("{source} → {mapped}"))
        };

        let matched = combined.contains(expected_token)
            || combined_lower.contains(&expected_token.to_lowercase());
        if matched {
            glossary_matched = glossary_matched.saturating_add(1);
            matched_terms.push(display_label);
        } else {
            missed_terms.push(display_label);
        }
    }

    let glossary_score_pct = if glossary_total == 0 {
        100
    } else {
        ((f64::from(glossary_matched) / f64::from(glossary_total)) * 100.0)
            .round()
            .clamp(0.0, 100.0) as u8
    };

    let mut facts_total: u32 = 0;
    let mut facts_preserved: u32 = 0;
    let mut missing_facts: Vec<String> = Vec::new();

    for raw_fact in expected_facts {
        let fact = raw_fact.trim();
        if fact.is_empty() {
            continue;
        }
        facts_total = facts_total.saturating_add(1);
        let fact_lower = fact.to_lowercase();
        let fact_compact = normalize_fact_token(fact);
        let preserved = combined.contains(fact)
            || combined_lower.contains(&fact_lower)
            || (!fact_compact.is_empty() && combined_compact.contains(&fact_compact));
        if preserved {
            facts_preserved = facts_preserved.saturating_add(1);
        } else {
            missing_facts.push(fact.to_owned());
        }
    }

    let facts_score_pct = if facts_total == 0 {
        100
    } else {
        ((f64::from(facts_preserved) / f64::from(facts_total)) * 100.0)
            .round()
            .clamp(0.0, 100.0) as u8
    };

    let speed_score = compute_speed_score(ttft_ms, total_latency_ms);
    let overall_score = (0.40 * f64::from(glossary_score_pct)
        + 0.35 * f64::from(facts_score_pct)
        + 0.25 * speed_score)
        .round()
        .clamp(0.0, 100.0) as u8;

    let chars_per_sec = if total_latency_ms > 0 {
        let raw_cps = (output_chars as f64) * 1000.0 / (total_latency_ms as f64);
        (raw_cps * 10.0).round() / 10.0
    } else {
        0.0
    };

    AiBenchmarkProbeResult {
        ok: true,
        error: None,
        is_demo_simulated,
        protocol_used,
        model_used,
        reasoning_effort,
        ttft_ms,
        total_latency_ms,
        output_chars,
        chars_per_sec,
        translated_subject,
        translated_body,
        glossary_total,
        glossary_matched,
        glossary_score_pct,
        matched_terms,
        missed_terms,
        facts_total,
        facts_preserved,
        facts_score_pct,
        missing_facts,
        overall_score,
    }
}

fn compute_speed_score(ttft_ms: u64, total_latency_ms: u64) -> f64 {
    let ttft_score = if ttft_ms <= 350 {
        100.0
    } else if ttft_ms >= 3500 {
        0.0
    } else {
        100.0 * (1.0 - ((ttft_ms - 350) as f64 / 3150.0))
    };
    let total_score = if total_latency_ms <= 1200 {
        100.0
    } else if total_latency_ms >= 12_000 {
        0.0
    } else {
        100.0 * (1.0 - ((total_latency_ms - 1200) as f64 / 10_800.0))
    };
    (0.60 * ttft_score + 0.40 * total_score).clamp(0.0, 100.0)
}

fn normalize_fact_token(input: &str) -> String {
    input
        .chars()
        .filter(|c| !c.is_whitespace() && *c != ',' && *c != '_')
        .flat_map(char::to_lowercase)
        .collect()
}

fn resolve_protocol_label(cfg: &AiConfig) -> String {
    match cfg.backend {
        AiBackend::Cli => "cli".to_owned(),
        AiBackend::Api => match cfg.api_protocol {
            OpenAiProtocol::Responses => "responses".to_owned(),
            OpenAiProtocol::ChatCompletions => "chat_completions".to_owned(),
            OpenAiProtocol::Auto => {
                if cfg.model.to_ascii_lowercase().contains("codex")
                    || cfg.model.to_ascii_lowercase().contains("gpt-5")
                {
                    "responses".to_owned()
                } else {
                    "auto".to_owned()
                }
            }
        },
    }
}

fn resolve_model_label(cfg: &AiConfig) -> String {
    let raw = match cfg.backend {
        AiBackend::Api => cfg.model.trim(),
        AiBackend::Cli => cfg.cli_model.trim(),
    };
    if raw.is_empty() {
        "gpt-4o-mini".to_owned()
    } else {
        raw.to_owned()
    }
}

fn reasoning_effort_label(effort: ReasoningEffort) -> &'static str {
    match effort {
        ReasoningEffort::Default => "default",
        ReasoningEffort::None => "none",
        ReasoningEffort::Low => "low",
        ReasoningEffort::Medium => "medium",
        ReasoningEffort::High => "high",
        ReasoningEffort::Xhigh => "xhigh",
    }
}

fn is_cloud_endpoint_requiring_key(base_url: &str) -> bool {
    let lower = base_url.trim().to_ascii_lowercase();
    if lower.is_empty() {
        return true;
    }
    !(lower.contains("127.0.0.1") || lower.contains("localhost") || lower.contains("::1"))
}

#[allow(clippy::too_many_arguments)]
async fn run_demo_probe(
    cfg: &AiConfig,
    protocol_used: &str,
    model_used: &str,
    reasoning_label: &str,
    target_language: &str,
    sample_subject: &str,
    sample_body: &str,
    glossary: &[TranslationGlossaryParam],
    expected_facts: &[String],
) -> AiBenchmarkProbeResult {
    let pause_ms = if cfg!(test) { 4 } else { 180 };
    tokio::time::sleep(Duration::from_millis(pause_ms)).await;

    let is_responses = matches!(cfg.api_protocol, OpenAiProtocol::Responses)
        || protocol_used == "responses";
    let model_lower = model_used.to_ascii_lowercase();
    let is_fast_tier = model_lower.contains("mini")
        || model_lower.contains("flash")
        || model_lower.contains("nano")
        || model_lower.contains("haiku");

    let (effort_ttft_delta, effort_total_delta, effort_precision_bonus): (u64, u64, bool) =
        match cfg.reasoning_effort {
            ReasoningEffort::None => (0, 0, false),
            ReasoningEffort::Low | ReasoningEffort::Default => (65, 220, false),
            ReasoningEffort::Medium => (210, 560, true),
            ReasoningEffort::High => (440, 1080, true),
            ReasoningEffort::Xhigh => (680, 1520, true),
        };

    let base_ttft = if is_responses { 245 } else { 370 };
    let model_ttft_adj: u64 = if is_fast_tier { 0 } else { 115 };
    let ttft_ms = base_ttft + model_ttft_adj + effort_ttft_delta;

    let base_total = if is_responses { 980 } else { 1340 };
    let model_total_adj: u64 = if is_fast_tier { 0 } else { 290 };
    let total_latency_ms = (base_total + model_total_adj + effort_total_delta).max(ttft_ms + 320);

    // Subtle, realistic differentiation: Responses API or Medium/High reasoning locks every glossary rule;
    // legacy Chat Completions with Low/None reasoning may paraphrase one non-locked mapped term.
    let drop_last_mapped_term = !is_responses && !effort_precision_bonus;
    let (translated_subject, translated_body) = build_demo_translation(
        sample_subject,
        sample_body,
        target_language,
        glossary,
        drop_last_mapped_term,
    );

    let output_chars =
        (translated_subject.chars().count() + translated_body.chars().count()) as u64;

    score_probe_output(
        true,
        protocol_used.to_owned(),
        model_used.to_owned(),
        reasoning_label.to_owned(),
        ttft_ms,
        total_latency_ms,
        output_chars,
        translated_subject,
        translated_body,
        glossary,
        expected_facts,
    )
}

fn build_demo_translation(
    subject: &str,
    body: &str,
    target_language: &str,
    glossary: &[TranslationGlossaryParam],
    relax_one_mapped_term: bool,
) -> (String, String) {
    let subj_lower = subject.to_ascii_lowercase();
    let lang_lower = target_language.to_ascii_lowercase();

    // Built-in Suite 1: SaaS Enterprise Contract Renewal (EN -> ZH)
    if (subj_lower.contains("msa") || subj_lower.contains("renewal") || body.contains("Plume Cloud"))
        && lang_lower.starts_with("zh")
    {
        let term_net30 = if relax_one_mapped_term {
            "30天付款周期"
        } else {
            "净30天付款"
        };
        return (
            "Plume Cloud 年度主服务协议（MSA）续约确认 — $48,500".to_owned(),
            format!(
                "您好，\n\n附件为 Plume Cloud 企业版年度续约方案，合同总金额为 $48,500，服务可用性承诺 SLA 99.95%。\n\
                 请于 2026-04-15 前完成电子签署，付款条款按{term_net30}执行，并支持零信任审计日志与多区域数据驻留。\n\n\
                 如有条款修订建议，请直接回复本邮件。"
            ),
        );
    }

    // Built-in Suite 2: Japanese Executive Schedule (JA -> EN)
    if (subject.contains("東京") || body.contains("Shinkansen") || body.contains("羽田"))
        && lang_lower.starts_with("en")
    {
        let term_ringi = if relax_one_mapped_term {
            "internal approval sign-off"
        } else {
            "Ringi approval"
        };
        return (
            "Tokyo Executive Briefing Schedule — 2026-05-12 (14:30 JST)".to_owned(),
            format!(
                "Dear Leadership Team,\n\n\
                 We have finalized the Q2 Tokyo briefing at Marunouchi Trust Tower on 2026-05-12 at 14:30 JST.\n\
                 The Shinkansen transfer from Shinagawa departs at 09:15 JST, and final {term_ringi} for the ¥2,400,000 budget must be completed before 18:00 JST.\n\n\
                 Best regards,\nKenji Sato"
            ),
        );
    }

    // Built-in Suite 3: European Invoice & VAT Reconciliation (DE -> ZH)
    if (subj_lower.contains("rechnung") || body.contains("MwSt") || body.contains("IBAN"))
        && lang_lower.starts_with("zh")
    {
        let term_vat = if relax_one_mapped_term {
            "税费明细"
        } else {
            "增值税（MwSt）"
        };
        return (
            "发票对账通知 #INV-2026-0891 — 金额 €18,450.00".to_owned(),
            format!(
                "尊敬的财务团队：\n\n\
                 请查收 2026 年第一季度云基础设施结算单 #INV-2026-0891，应付总额为 €18,450.00（含 19% {term_vat}）。\n\
                 请于 2026-04-30 前通过 SEPA 转账至指定 IBAN 账户 DE89370400440532013000，并在附言中注明发票编号。\n\n\
                 此致\n柏林财务中心"
            ),
        );
    }

    // Generic / Custom snippet deterministic translation preserving glossary & facts.
    let mut rendered_subject = if lang_lower.starts_with("zh") {
        format!("[译文] {}", subject.trim())
    } else if lang_lower.starts_with("ja") {
        format!("[翻訳] {}", subject.trim())
    } else {
        format!("[Translated · {}] {}", target_language, subject.trim())
    };
    let mut rendered_body = body.trim().to_owned();

    let mut applied_mapped = 0usize;
    let total_mapped = glossary
        .iter()
        .filter(|g| !g.preserve_original && g.target.as_deref().is_some_and(|t| !t.trim().is_empty()))
        .count();

    for item in glossary {
        let src = item.source.trim();
        if src.is_empty() {
            continue;
        }
        if !item.preserve_original
            && let Some(target) = item.target.as_deref().map(str::trim).filter(|s| !s.is_empty())
        {
            applied_mapped += 1;
            if relax_one_mapped_term && total_mapped > 0 && applied_mapped == total_mapped {
                continue;
            }
            rendered_subject = rendered_subject.replace(src, target);
            rendered_body = rendered_body.replace(src, target);
        }
    }

    let prefix = if lang_lower.starts_with("zh") {
        "【基准演示译文】\n"
    } else {
        "[Benchmark Demo Translation]\n"
    };
    (rendered_subject, format!("{prefix}{rendered_body}"))
}
