#![forbid(unsafe_code)]

use std::collections::{HashSet, VecDeque};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Instant;

use plume_ai::{AiClient, TranslationGlossaryItem, all_telemetry_entries, detect_text_language};
use plume_core::{
    AI_AUTOPILOT_MAX_MAX_PER_TICK, AI_AUTOPILOT_MIN_MAX_PER_TICK, AiAutopilotConfig, AiBackend,
    AiScenario, AppSettings, MailCategory, MessageId, SecretValue, SmartFolder,
    extract_autopilot_sender_domain,
};
use plume_protocol::{
    AiAutopilotBudgetSnapshot, AiAutopilotCandidateItem, AiAutopilotCandidateStatus,
    AiAutopilotDryRunResult, AiAutopilotResetLogResult, AiAutopilotRunEntry,
    AiAutopilotRunNowResult, AiAutopilotStatusResult, AiTranslateResult, DaemonEvent,
};
use plume_store::ListMessagesQuery;
use plume_store::ops::match_glossary_entries_against_text;

use crate::{DaemonState, rpc};

const MAX_RECENT_RUNS: usize = 40;
const MAX_SCAN_UNREAD_MESSAGES: usize = 30;
const BACKGROUND_TICK_MIN_INTERVAL_SECS: i64 = 45;
const MAX_AUTO_GLOSSARY_ITEMS: usize = 30;

const DEMO_BASE_CALLS_TODAY: u32 = 12;
const DEMO_BASE_TOKENS_TODAY: u64 = 28_400;
const DEMO_DEFAULT_PRIVACY_DOMAIN: &str = "legal.internal";

#[derive(Debug, Default)]
struct AutopilotRuntimeState {
    utc_day: i64,
    recent_runs: VecDeque<AiAutopilotRunEntry>,
    warmed_today: u32,
    skipped_privacy_today: u32,
    last_run_ts: Option<i64>,
    last_tick_ts: Option<i64>,
    demo_warmed_ids: HashSet<String>,
    demo_classified_ids: HashSet<String>,
    demo_extra_calls: u32,
    demo_extra_tokens: u64,
    demo_log_cleared: bool,
}

impl AutopilotRuntimeState {
    fn ensure_day(&mut self, now_ts: i64) {
        let day = now_ts.div_euclid(86_400);
        if self.utc_day != day {
            self.utc_day = day;
            self.warmed_today = 0;
            self.skipped_privacy_today = 0;
            self.demo_extra_calls = 0;
            self.demo_extra_tokens = 0;
            self.demo_warmed_ids.clear();
            self.demo_classified_ids.clear();
        }
    }

    fn push_entry(&mut self, entry: AiAutopilotRunEntry) {
        self.recent_runs.push_front(entry);
        while self.recent_runs.len() > MAX_RECENT_RUNS {
            self.recent_runs.pop_back();
        }
    }
}

fn runtime_state() -> &'static Mutex<AutopilotRuntimeState> {
    static STATE: OnceLock<Mutex<AutopilotRuntimeState>> = OnceLock::new();
    STATE.get_or_init(|| Mutex::new(AutopilotRuntimeState::default()))
}

fn execution_lock() -> &'static tokio::sync::Mutex<()> {
    static LOCK: OnceLock<tokio::sync::Mutex<()>> = OnceLock::new();
    LOCK.get_or_init(|| tokio::sync::Mutex::new(()))
}

fn now_unix_ts() -> i64 {
    time::OffsetDateTime::now_utc().unix_timestamp()
}

fn effective_target_lang(settings: &AppSettings) -> String {
    let trimmed = settings.ai.target_language.trim();
    if trimmed.is_empty() { "zh-CN".to_owned() } else { trimmed.to_owned() }
}

fn normalize_primary_lang(code: &str) -> String {
    let norm = code.trim().to_ascii_lowercase().replace('_', "-");
    norm.split('-').next().filter(|s| !s.is_empty()).unwrap_or("en").to_owned()
}

fn is_eligible(status: AiAutopilotCandidateStatus) -> bool {
    matches!(
        status,
        AiAutopilotCandidateStatus::EligibleTranslate
            | AiAutopilotCandidateStatus::EligibleClassify
    )
}

#[allow(clippy::too_many_arguments)]
fn make_run_entry(
    prefix: &str,
    timestamp_ts: i64,
    cand: &AiAutopilotCandidateItem,
    action: &str,
    outcome: &str,
    tokens_used: u64,
    latency_ms: u64,
    reason: String,
) -> AiAutopilotRunEntry {
    AiAutopilotRunEntry {
        id: format!("{prefix}-{}", uuid::Uuid::new_v4().simple()),
        timestamp_ts,
        message_id: cand.message_id.clone(),
        subject: cand.subject.clone(),
        sender_domain: cand.sender_domain.clone(),
        detected_language: cand.detected_language.clone(),
        target_language: cand.target_language.clone(),
        action: action.to_owned(),
        outcome: outcome.to_owned(),
        tokens_used,
        latency_ms,
        reason,
    }
}

fn telemetry_usage_today(now_ts: i64) -> (u32, u64) {
    let day_start = now_ts - now_ts.rem_euclid(86_400);
    let mut calls: u32 = 0;
    let mut tokens: u64 = 0;
    for entry in all_telemetry_entries() {
        if entry.timestamp_ts >= day_start {
            calls = calls.saturating_add(1);
            let used = entry.input_tokens.unwrap_or(0).saturating_add(entry.output_tokens.unwrap_or(0));
            tokens = tokens.saturating_add(used);
        }
    }
    (calls, tokens)
}

fn compute_budget_snapshot(
    cfg: &AiAutopilotConfig,
    is_demo: bool,
    now_ts: i64,
) -> AiAutopilotBudgetSnapshot {
    let sanitized = cfg.sanitized();
    let (live_calls, live_tokens) = telemetry_usage_today(now_ts);

    let (calls_today, tokens_today) = {
        let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
        guard.ensure_day(now_ts);
        if is_demo && live_calls == 0 {
            (
                DEMO_BASE_CALLS_TODAY.saturating_add(guard.demo_extra_calls),
                DEMO_BASE_TOKENS_TODAY.saturating_add(guard.demo_extra_tokens),
            )
        } else {
            (
                live_calls.saturating_add(guard.demo_extra_calls),
                live_tokens.saturating_add(guard.demo_extra_tokens),
            )
        }
    };

    AiAutopilotBudgetSnapshot {
        calls_today,
        daily_call_cap: sanitized.daily_call_cap,
        tokens_today,
        daily_token_cap: sanitized.daily_token_cap,
        budget_exhausted: calls_today >= sanitized.daily_call_cap
            || tokens_today >= sanitized.daily_token_cap,
        remaining_calls: sanitized.daily_call_cap.saturating_sub(calls_today),
        remaining_tokens: sanitized.daily_token_cap.saturating_sub(tokens_today),
    }
}

fn build_translate_cache_key(
    message_id: &MessageId,
    settings: &AppSettings,
    target_language: &str,
) -> String {
    let (eff, temp) = settings.ai.resolved_for_scenario(AiScenario::Translation);
    let t_tag = temp.map(|t| format!("t{:.2}", t)).unwrap_or_else(|| "td".to_owned());
    let fp = match eff.backend {
        AiBackend::Api => format!(
            "api:{:?}:{:?}:{}:{}:{}",
            eff.api_protocol, eff.reasoning_effort, t_tag, eff.base_url.trim(), eff.model.trim()
        ),
        AiBackend::Cli => format!(
            "cli:{:?}:{:?}:{:?}:{}:{}",
            eff.cli_preset, eff.cli_protocol, eff.reasoning_effort, eff.cli_model.trim(), eff.cli_command.trim()
        ),
    };
    format!("ai.translate:{message_id}:{target_language}:{fp}")
}

fn estimate_translation_tokens(subject: &str, body_or_snippet: &str) -> u64 {
    let chars = subject.chars().count().saturating_add(body_or_snippet.chars().count());
    ((chars / 3) as u64).clamp(180, 3_600).saturating_add(340)
}

// (id, subject, sender_address, sender_domain, lang, est_tokens, prewarmed_default, privacy_default)
type DemoSpec = (&'static str, &'static str, &'static str, &'static str, &'static str, u64, bool, bool);

const DEMO_SPECS: [DemoSpec; 4] = [
    ("demo-ap-ja-01", "【至急確認】Q2 ロボティクス部品調達契約書の最終条項について", "procurement@kuroda-robotics.jp", "kuroda-robotics.jp", "ja", 1_480, false, false),
    ("demo-ap-de-02", "Sicherheitsupdate: ISO-27001 Audit-Checkliste für Rechenzentrum Berlin", "security@rheinwerk-cloud.de", "rheinwerk-cloud.de", "de", 1_120, false, false),
    ("demo-ap-fr-03", "Renouvellement annuel — Contrat Atelier Lumière Paris 2027", "comptes@lumiere-atelier.fr", "lumiere-atelier.fr", "fr", 940, true, false),
    ("demo-ap-en-04", "Privileged & Confidential: Board Equity Transfer Addendum", "counsel@legal.internal", DEMO_DEFAULT_PRIVACY_DOMAIN, "en", 760, false, true),
];

fn demo_seeded_recent_runs(target_language: &str, now_ts: i64) -> Vec<AiAutopilotRunEntry> {
    let mk = |id: &str, age: i64, mid: &str, subj: &str, dom: &str, lang: &str, act: &str, out: &str, tok: u64, lat: u64, reason: String| AiAutopilotRunEntry {
        id: id.to_owned(), timestamp_ts: now_ts.saturating_sub(age), message_id: mid.to_owned(),
        subject: subj.to_owned(), sender_domain: dom.to_owned(), detected_language: lang.to_owned(),
        target_language: target_language.to_owned(), action: act.to_owned(), outcome: out.to_owned(),
        tokens_used: tok, latency_ms: lat, reason,
    };
    vec![
        mk("demo-ap-run-01", 240, "demo-ap-fr-03", DEMO_SPECS[2].1, DEMO_SPECS[2].3, "fr", "pretranslate", "warmed", 940, 620, "Pre-translated French renewal notice into ai_cache".to_owned()),
        mk("demo-ap-run-02", 540, "demo-ap-en-04", DEMO_SPECS[3].1, DEMO_DEFAULT_PRIVACY_DOMAIN, "en", "skip", "skipped", 0, 2, format!("Protected by excluded privacy domain ({DEMO_DEFAULT_PRIVACY_DOMAIN})")),
        mk("demo-ap-run-03", 1_180, "demo-ap-ja-01", DEMO_SPECS[0].1, DEMO_SPECS[0].3, "ja", "classify", "classified", 310, 390, "Classified as Primary (direct supplier contract)".to_owned()),
    ]
}

fn evaluate_demo_candidates(
    cfg: &AiAutopilotConfig,
    target_language: &str,
    budget: &AiAutopilotBudgetSnapshot,
    now_ts: i64,
) -> Vec<AiAutopilotCandidateItem> {
    let target_base = normalize_primary_lang(target_language);
    let (warmed_ids, classified_ids) = {
        let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
        guard.ensure_day(now_ts);
        (guard.demo_warmed_ids.clone(), guard.demo_classified_ids.clone())
    };

    DEMO_SPECS
        .iter()
        .map(|&(mid, subject, addr, domain, lang, est, prewarmed, privacy_default)| {
            let domain_excluded = cfg.is_domain_excluded(domain)
                || (privacy_default && cfg.excluded_sender_domains.is_empty());

            let (status, estimated_tokens, reason) = if domain_excluded {
                (AiAutopilotCandidateStatus::SkippedExcludedDomain, 0, format!("Excluded privacy domain ({domain})"))
            } else if prewarmed || warmed_ids.contains(mid) {
                (AiAutopilotCandidateStatus::SkippedCached, 0, "Translation already cached in SQLite ai_cache".to_owned())
            } else if budget.budget_exhausted {
                (AiAutopilotCandidateStatus::SkippedBudgetCap, 0, "Daily AI call or token cap reached".to_owned())
            } else if cfg.pretranslate_foreign && lang != target_base {
                (AiAutopilotCandidateStatus::EligibleTranslate, est, format!("Unread foreign message ({lang} -> {target_language}) ready for cache warm-up"))
            } else if cfg.auto_classify_inbox && !classified_ids.contains(mid) {
                (AiAutopilotCandidateStatus::EligibleClassify, 340, "Ready for background AI smart triage classification".to_owned())
            } else if lang == target_base {
                (AiAutopilotCandidateStatus::SkippedSameLanguage, 0, format!("Matches target language ({target_language})"))
            } else {
                (AiAutopilotCandidateStatus::SkippedCached, 0, "No pending autopilot action for current policy".to_owned())
            };

            AiAutopilotCandidateItem {
                message_id: mid.to_owned(),
                subject: subject.to_owned(),
                sender_address: addr.to_owned(),
                sender_domain: domain.to_owned(),
                detected_language: lang.to_owned(),
                target_language: target_language.to_owned(),
                status,
                estimated_tokens,
                reason,
            }
        })
        .collect()
}

async fn evaluate_live_candidates(
    state: &Arc<DaemonState>,
    settings: &AppSettings,
    cfg: &AiAutopilotConfig,
    budget: &AiAutopilotBudgetSnapshot,
) -> Vec<AiAutopilotCandidateItem> {
    let Ok(messages) = state
        .store
        .list_messages(ListMessagesQuery {
            smart_folder: Some(SmartFolder::UnifiedInbox),
            account_id: None,
            folder: None,
            unread_only: true,
            sender: None,
            category_filter: None,
            label_id: None,
            limit: MAX_SCAN_UNREAD_MESSAGES,
            offset: 0,
        })
        .await
    else {
        return Vec::new();
    };

    let target_language = effective_target_lang(settings);
    let target_base = normalize_primary_lang(&target_language);
    let mut candidates = Vec::new();

    for msg in messages {
        if cfg.vip_and_primary_only && !msg.is_vip && msg.category != MailCategory::Primary {
            continue;
        }
        let sender_domain = extract_autopilot_sender_domain(&msg.from.address);
        let detected_language = detect_text_language(&format!("{} {}", msg.subject, msg.snippet)).to_owned();
        let needs_classify = cfg.auto_classify_inbox && msg.category_source != "ai" && msg.category_source != "user";

        let (status, estimated_tokens, reason) = if cfg.is_domain_excluded(&sender_domain) {
            (AiAutopilotCandidateStatus::SkippedExcludedDomain, 0, format!("Excluded privacy domain ({sender_domain})"))
        } else if budget.budget_exhausted {
            (AiAutopilotCandidateStatus::SkippedBudgetCap, 0, "Daily AI call or token cap reached".to_owned())
        } else {
            let cache_key = build_translate_cache_key(&msg.id, settings, &target_language);
            let already_cached = state.store.get_ai_cache(cache_key).await.ok().flatten().is_some();
            let is_foreign = detected_language != target_base;

            if cfg.pretranslate_foreign && is_foreign && !already_cached {
                (
                    AiAutopilotCandidateStatus::EligibleTranslate,
                    estimate_translation_tokens(&msg.subject, &msg.snippet),
                    format!("Unread foreign email ({detected_language} -> {target_language}) ready for pre-translation"),
                )
            } else if needs_classify {
                (AiAutopilotCandidateStatus::EligibleClassify, 380, "Pending AI smart triage classification".to_owned())
            } else if !is_foreign {
                (AiAutopilotCandidateStatus::SkippedSameLanguage, 0, format!("Matches target language ({target_language})"))
            } else {
                (AiAutopilotCandidateStatus::SkippedCached, 0, "Translation already cached in SQLite ai_cache".to_owned())
            }
        };

        candidates.push(AiAutopilotCandidateItem {
            message_id: msg.id.0,
            subject: msg.subject,
            sender_address: msg.from.address,
            sender_domain,
            detected_language,
            target_language: target_language.clone(),
            status,
            estimated_tokens,
            reason,
        });
    }

    candidates
}

async fn collect_candidates(
    state: &Arc<DaemonState>,
    settings: &AppSettings,
    cfg: &AiAutopilotConfig,
    budget: &AiAutopilotBudgetSnapshot,
    now_ts: i64,
) -> Vec<AiAutopilotCandidateItem> {
    if state.config.demo_mode {
        let target = effective_target_lang(settings);
        evaluate_demo_candidates(cfg, &target, budget, now_ts)
    } else {
        evaluate_live_candidates(state, settings, cfg, budget).await
    }
}

/// Returns current autopilot config, daily budget gauges, queue counts, and activity log.
pub async fn get_autopilot_status(state: &Arc<DaemonState>) -> AiAutopilotStatusResult {
    let now_ts = now_unix_ts();
    let settings = state.store.get_settings().await.unwrap_or_default();
    let cfg = settings.ai.autopilot.sanitized();
    let is_demo = state.config.demo_mode;
    let budget = compute_budget_snapshot(&cfg, is_demo, now_ts);
    let candidates = collect_candidates(state, &settings, &cfg, &budget, now_ts).await;
    let pending_candidate_count = candidates.iter().filter(|c| is_eligible(c.status)).count() as u32;
    let privacy_in_scan = candidates
        .iter()
        .filter(|c| c.status == AiAutopilotCandidateStatus::SkippedExcludedDomain)
        .count() as u32;
    let target_language = effective_target_lang(&settings);

    let (warmed_today, skipped_privacy_today, last_run_ts, recent_runs) = {
        let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
        guard.ensure_day(now_ts);
        let mut runs: Vec<AiAutopilotRunEntry> = guard.recent_runs.iter().cloned().collect();
        let mut warmed = guard.warmed_today;
        let mut skipped_privacy = guard.skipped_privacy_today.max(privacy_in_scan);
        let mut last_ts = guard.last_run_ts;

        if is_demo && runs.is_empty() && !guard.demo_log_cleared {
            runs = demo_seeded_recent_runs(&target_language, now_ts);
            warmed = warmed.max(1);
            skipped_privacy = skipped_privacy.max(1);
            last_ts = last_ts.or(Some(now_ts.saturating_sub(240)));
        }
        (warmed, skipped_privacy, last_ts, runs)
    };

    AiAutopilotStatusResult {
        config: cfg,
        budget,
        pending_candidate_count,
        warmed_today,
        skipped_privacy_today,
        last_run_ts,
        recent_runs,
        is_demo,
    }
}

/// Evaluates current inbox candidates with zero LLM calls and zero token consumption.
pub async fn dry_run_autopilot(state: &Arc<DaemonState>) -> AiAutopilotDryRunResult {
    let now_ts = now_unix_ts();
    let settings = state.store.get_settings().await.unwrap_or_default();
    let cfg = settings.ai.autopilot.sanitized();
    let is_demo = state.config.demo_mode;
    let budget = compute_budget_snapshot(&cfg, is_demo, now_ts);
    let candidates = collect_candidates(state, &settings, &cfg, &budget, now_ts).await;
    let eligible_count = candidates.iter().filter(|c| is_eligible(c.status)).count() as u32;
    let estimated_total_tokens: u64 = candidates
        .iter()
        .filter(|c| is_eligible(c.status))
        .map(|c| c.estimated_tokens)
        .sum();

    AiAutopilotDryRunResult { budget, candidates, eligible_count, estimated_total_tokens, is_demo }
}

/// Clears the in-memory autopilot activity timeline and returns the updated status.
pub async fn reset_autopilot_log(state: &Arc<DaemonState>) -> AiAutopilotResetLogResult {
    let now_ts = now_unix_ts();
    let cleared_count = {
        let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
        guard.ensure_day(now_ts);
        let prev = guard.recent_runs.len() as u32;
        guard.recent_runs.clear();
        let was_demo_visible = state.config.demo_mode && !guard.demo_log_cleared && prev == 0;
        guard.demo_log_cleared = true;
        if was_demo_visible { 3 } else { prev }
    };
    let status = get_autopilot_status(state).await;
    AiAutopilotResetLogResult { cleared_count, status }
}

/// Periodic maintenance hook invoked from `scheduler::process_maintenance_tick`.
pub async fn process_autopilot_tick(state: &Arc<DaemonState>) {
    if state.config.demo_mode {
        return;
    }
    let now_ts = now_unix_ts();
    let should_run = {
        let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
        guard.ensure_day(now_ts);
        match guard.last_tick_ts {
            Some(prev) if now_ts.saturating_sub(prev) < BACKGROUND_TICK_MIN_INTERVAL_SECS => false,
            _ => {
                guard.last_tick_ts = Some(now_ts);
                true
            }
        }
    };
    if !should_run {
        return;
    }
    let Ok(settings) = state.store.get_settings().await else { return };
    let cfg = settings.ai.autopilot.sanitized();
    if !cfg.enabled || !settings.ai.is_configured() {
        return;
    }
    let Ok(_guard) = execution_lock().try_lock() else { return };
    let _ = run_autopilot_cycle(state, &settings, &cfg, cfg.max_per_tick, false).await;
}

/// Manually executes one autopilot batch respecting `max_per_tick` and hard daily budget caps.
pub async fn run_autopilot_now(
    state: &Arc<DaemonState>,
    max_items: Option<u8>,
) -> Result<AiAutopilotRunNowResult, String> {
    let settings = state.store.get_settings().await.unwrap_or_default();
    let cfg = settings.ai.autopilot.sanitized();
    let limit = max_items
        .unwrap_or(cfg.max_per_tick)
        .clamp(AI_AUTOPILOT_MIN_MAX_PER_TICK, AI_AUTOPILOT_MAX_MAX_PER_TICK);

    let _guard = execution_lock().lock().await;
    let is_demo = state.config.demo_mode;
    if !is_demo && !settings.ai.is_configured() {
        return Err(
            "AI Assistant is disabled or not configured. Enable an API or CLI backend in Settings -> AI."
                .to_owned(),
        );
    }
    Ok(run_autopilot_cycle(state, &settings, &cfg, limit, is_demo).await)
}

fn record_runtime_entry(
    entry: &AiAutopilotRunEntry,
    is_demo: bool,
    demo_delta: Option<(String, bool, u64)>,
) {
    let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
    guard.ensure_day(entry.timestamp_ts);
    guard.last_run_ts = Some(entry.timestamp_ts);
    if is_demo {
        guard.demo_log_cleared = false;
    }
    if let Some((mid, is_translate, tokens)) = demo_delta {
        guard.demo_extra_calls = guard.demo_extra_calls.saturating_add(1);
        guard.demo_extra_tokens = guard.demo_extra_tokens.saturating_add(tokens);
        if is_translate {
            guard.demo_warmed_ids.insert(mid);
            guard.warmed_today = guard.warmed_today.saturating_add(1);
        } else {
            guard.demo_classified_ids.insert(mid);
        }
    } else if entry.outcome == "warmed" {
        guard.warmed_today = guard.warmed_today.saturating_add(1);
    }
    guard.push_entry(entry.clone());
}

fn resolve_keys(state: &Arc<DaemonState>, settings: &AppSettings) -> (Option<SecretValue>, Option<SecretValue>) {
    let primary = settings.ai.api_key_vault_id.as_deref().and_then(|k| state.vault.get(k).ok());
    let fallback = settings.ai.fallback.api_key_vault_id.as_deref().and_then(|k| state.vault.get(k).ok());
    (primary, fallback)
}

async fn load_matching_glossary(state: &Arc<DaemonState>, text: &str) -> Vec<TranslationGlossaryItem> {
    let enabled = state.store.list_translation_glossary(None, None, true).await.unwrap_or_default();
    if enabled.is_empty() {
        return Vec::new();
    }
    let matched = match_glossary_entries_against_text(&enabled, text, MAX_AUTO_GLOSSARY_ITEMS);
    let selected = if !matched.is_empty() {
        matched
    } else {
        enabled.into_iter().take(MAX_AUTO_GLOSSARY_ITEMS).collect()
    };
    selected
        .into_iter()
        .map(|entry| {
            let target = (!entry.preserve_original && !entry.target_term.trim().is_empty())
                .then_some(entry.target_term);
            let preserve_original = entry.preserve_original || target.is_none();
            let note = (!entry.note.trim().is_empty()).then_some(entry.note);
            TranslationGlossaryItem { source: entry.source_term, target, preserve_original, note }
        })
        .collect()
}

async fn run_autopilot_cycle(
    state: &Arc<DaemonState>,
    settings: &AppSettings,
    cfg: &AiAutopilotConfig,
    limit: u8,
    is_demo: bool,
) -> AiAutopilotRunNowResult {
    let now_ts = now_unix_ts();
    let initial_budget = compute_budget_snapshot(cfg, is_demo, now_ts);
    let candidates = collect_candidates(state, settings, cfg, &initial_budget, now_ts).await;

    let mut processed_count = 0u32;
    let mut warmed_count = 0u32;
    let mut classified_count = 0u32;
    let mut skipped_count = 0u32;
    let mut budget_capped = initial_budget.budget_exhausted;
    let mut new_entries = Vec::new();

    for cand in candidates {
        if cand.status == AiAutopilotCandidateStatus::SkippedExcludedDomain {
            if !is_demo {
                let mut guard = runtime_state().lock().unwrap_or_else(|e| e.into_inner());
                guard.ensure_day(now_ts);
                guard.skipped_privacy_today = guard.skipped_privacy_today.saturating_add(1);
            }
            skipped_count = skipped_count.saturating_add(1);
            continue;
        }
        if !is_eligible(cand.status) {
            budget_capped |= cand.status == AiAutopilotCandidateStatus::SkippedBudgetCap;
            skipped_count = skipped_count.saturating_add(1);
            continue;
        }
        if processed_count >= u32::from(limit) {
            break;
        }

        let step_now = now_unix_ts();
        if compute_budget_snapshot(cfg, is_demo, step_now).budget_exhausted {
            budget_capped = true;
            let cap_entry = make_run_entry(
                "ap-cap", step_now, &cand, "skip", "budget_capped", 0, 1,
                "Stopped by daily AI call/token budget guard".to_owned(),
            );
            record_runtime_entry(&cap_entry, is_demo, None);
            new_entries.push(cap_entry);
            break;
        }

        let (entry, demo_delta) = if is_demo {
            let is_tr = cand.status == AiAutopilotCandidateStatus::EligibleTranslate;
            let reason = if is_tr {
                format!("Demo pre-translated ({} -> {}) into ai_cache", cand.detected_language, cand.target_language)
            } else {
                "Demo smart triage updated message category to Primary".to_owned()
            };
            let ev = make_run_entry(
                "ap-demo", step_now, &cand,
                if is_tr { "pretranslate" } else { "classify" },
                if is_tr { "warmed" } else { "classified" },
                cand.estimated_tokens, if is_tr { 540 } else { 320 }, reason,
            );
            (ev, Some((cand.message_id.clone(), is_tr, cand.estimated_tokens)))
        } else {
            let Some(ev) = execute_live_candidate(state, settings, &cand, step_now).await else {
                skipped_count = skipped_count.saturating_add(1);
                continue;
            };
            (ev, None)
        };

        if entry.outcome == "warmed" {
            warmed_count = warmed_count.saturating_add(1);
            processed_count = processed_count.saturating_add(1);
        } else if entry.outcome == "classified" {
            classified_count = classified_count.saturating_add(1);
            processed_count = processed_count.saturating_add(1);
        }
        record_runtime_entry(&entry, is_demo, demo_delta);
        new_entries.push(entry);
    }

    let status = get_autopilot_status(state).await;
    AiAutopilotRunNowResult {
        processed_count,
        warmed_count,
        classified_count,
        skipped_count,
        budget_capped: budget_capped || status.budget.budget_exhausted,
        entries: new_entries,
        status,
    }
}

async fn execute_live_candidate(
    state: &Arc<DaemonState>,
    settings: &AppSettings,
    cand: &AiAutopilotCandidateItem,
    live_now: i64,
) -> Option<AiAutopilotRunEntry> {
    let msg_id = MessageId::new(cand.message_id.clone());
    let detail = state.store.get_message_detail(msg_id.clone(), false, true).await.ok()?;
    let body = if detail.text_body.trim().is_empty() {
        detail.summary.snippet.as_str()
    } else {
        detail.text_body.as_str()
    };
    let (api_key, fallback_key) = resolve_keys(state, settings);
    let (_, tokens_before) = telemetry_usage_today(live_now);
    let started = Instant::now();

    match cand.status {
        AiAutopilotCandidateStatus::EligibleTranslate => {
            let glossary = load_matching_glossary(state, &format!("{}\n{}", detail.summary.subject, body)).await;
            let res = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Translation) {
                Ok(c) => c
                    .with_fallback_key(fallback_key)
                    .translate_with_options(&detail.summary.subject, body, &cand.target_language, Some("natural"), &glossary)
                    .await,
                Err(e) => Err(e),
            };
            match res {
                Ok((translated_subject, translated_body)) => {
                    let payload = AiTranslateResult {
                        target_language: cand.target_language.clone(),
                        translated_subject,
                        translated_body,
                    };
                    if let Ok(json_str) = serde_json::to_string(&payload) {
                        let key = build_translate_cache_key(&msg_id, settings, &cand.target_language);
                        let _ = state.store.set_ai_cache(key, "ai.translate".to_owned(), json_str).await;
                    }
                    let finish_ts = now_unix_ts();
                    let (_, tokens_after) = telemetry_usage_today(finish_ts);
                    let used = tokens_after.saturating_sub(tokens_before).max(cand.estimated_tokens);
                    Some(make_run_entry(
                        "ap-tr", finish_ts, cand, "pretranslate", "warmed", used,
                        started.elapsed().as_millis() as u64,
                        format!("Pre-translated ({} -> {}) with {} glossary terms", cand.detected_language, cand.target_language, glossary.len()),
                    ))
                }
                Err(err) => Some(make_run_entry(
                    "ap-err", now_unix_ts(), cand, "pretranslate", "error", 0,
                    started.elapsed().as_millis() as u64, format!("Pre-translation failed: {err}"),
                )),
            }
        }
        AiAutopilotCandidateStatus::EligibleClassify => {
            let (effective_triage, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);
            let output_lang = effective_triage.resolved_output_language(None);
            let res = match AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage) {
                Ok(c) => c
                    .with_fallback_key(fallback_key)
                    .classify_message(&detail.summary.subject, detail.summary.from.display_label(), body, output_lang.as_deref())
                    .await,
                Err(e) => Err(e),
            };
            match res {
                Ok(cls) => {
                    let finish_ts = now_unix_ts();
                    if let Ok(updated) = state
                        .store
                        .set_message_category(msg_id, cls.category, "ai".to_owned(), false, finish_ts)
                        .await
                    {
                        let _ = state.events_tx.send(DaemonEvent::MessageUpdated {
                            message_id: updated.id,
                            account_id: updated.account_id,
                        });
                        rpc::emit_counts(state).await;
                    }
                    let (_, tokens_after) = telemetry_usage_today(finish_ts);
                    let used = tokens_after.saturating_sub(tokens_before).max(cand.estimated_tokens);
                    Some(make_run_entry(
                        "ap-cls", finish_ts, cand, "classify", "classified", used,
                        started.elapsed().as_millis() as u64,
                        format!("Classified as {}: {}", cls.category.as_str(), cls.reason),
                    ))
                }
                Err(err) => Some(make_run_entry(
                    "ap-err", now_unix_ts(), cand, "classify", "error", 0,
                    started.elapsed().as_millis() as u64, format!("Smart triage failed: {err}"),
                )),
            }
        }
        _ => None,
    }
}
