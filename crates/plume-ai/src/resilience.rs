use std::collections::VecDeque;
use std::sync::{OnceLock, RwLock};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use plume_core::{AiBackend, AiConfig, CoreError, Result};
use serde::{Deserialize, Serialize};

use crate::AiClient;
use crate::observability::sanitize_error_summary;

pub const MAX_RESILIENCE_EVENTS: usize = 12;
const MAX_LAST_ERROR_CHARS: usize = 180;
const BACKOFF_BASE_MS: [u64; 3] = [350, 900, 1800];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CircuitState {
    #[default]
    Closed,
    Open,
    HalfOpen,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiResilienceEvent {
    pub id: String,
    pub timestamp_ts: i64,
    pub kind: String,
    pub target: String,
    pub detail: String,
    pub latency_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AiResilienceSnapshot {
    pub circuit_state: CircuitState,
    pub consecutive_failures: u32,
    pub failure_threshold: u8,
    pub cooldown_secs: u64,
    pub cooldown_remaining_secs: u64,
    pub max_retries: u8,
    pub total_retries: u64,
    pub total_failovers: u64,
    pub total_primary_failures: u64,
    pub fallback_enabled: bool,
    pub fallback_configured: bool,
    pub fallback_target: String,
    pub last_error: Option<String>,
    pub last_failover_ts: Option<i64>,
    pub recent_events: Vec<AiResilienceEvent>,
}

#[derive(Debug, Default)]
struct AiCircuitTracker {
    consecutive_failures: u32,
    open_until: Option<Instant>,
    total_retries: u64,
    total_failovers: u64,
    total_primary_failures: u64,
    last_error: Option<String>,
    last_failover_ts: Option<i64>,
    recent_events: VecDeque<AiResilienceEvent>,
}

impl AiCircuitTracker {
    fn effective_state(&self, now: Instant) -> (CircuitState, u64) {
        match self.open_until {
            Some(until) if until > now => {
                let remaining = until.saturating_duration_since(now).as_secs().max(1);
                (CircuitState::Open, remaining)
            }
            Some(_) => (CircuitState::HalfOpen, 0),
            None => (CircuitState::Closed, 0),
        }
    }

    fn push_event(&mut self, kind: &str, target: &str, detail: String, latency_ms: u64) {
        while self.recent_events.len() >= MAX_RESILIENCE_EVENTS {
            self.recent_events.pop_front();
        }
        self.recent_events.push_back(AiResilienceEvent {
            id: uuid::Uuid::new_v4().to_string(),
            timestamp_ts: now_unix_ts(),
            kind: kind.to_owned(),
            target: target.to_owned(),
            detail: truncate_detail(&sanitize_error_summary(&detail), MAX_LAST_ERROR_CHARS),
            latency_ms,
        });
    }
}

fn tracker() -> &'static RwLock<AiCircuitTracker> {
    static TRACKER: OnceLock<RwLock<AiCircuitTracker>> = OnceLock::new();
    TRACKER.get_or_init(|| RwLock::new(AiCircuitTracker::default()))
}

fn now_unix_ts() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

fn truncate_detail(s: &str, max_chars: usize) -> String {
    let trimmed = s.trim();
    if trimmed.chars().count() <= max_chars {
        trimmed.to_owned()
    } else {
        let mut out: String = trimmed.chars().take(max_chars).collect();
        out.push('…');
        out
    }
}

fn primary_target_label(config: &AiConfig) -> String {
    match config.backend {
        AiBackend::Api => {
            let model = config.model.trim();
            if model.is_empty() {
                "primary-api".to_owned()
            } else {
                model.to_owned()
            }
        }
        AiBackend::Cli => {
            let model = config.cli_model.trim();
            if model.is_empty() {
                format!("cli:{:?}", config.cli_preset).to_ascii_lowercase()
            } else {
                format!("cli:{:?}:{model}", config.cli_preset).to_ascii_lowercase()
            }
        }
    }
}

fn retry_backoff_duration(attempt_idx: usize) -> Duration {
    let base_ms = BACKOFF_BASE_MS
        .get(attempt_idx)
        .copied()
        .unwrap_or(*BACKOFF_BASE_MS.last().unwrap_or(&1800));
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| u64::from(d.subsec_nanos()))
        .unwrap_or(0);
    let jitter_span = (base_ms / 5).max(1);
    let jitter_ms = nanos % jitter_span;
    Duration::from_millis(base_ms.saturating_add(jitter_ms))
}

/// Classifies whether an AI call error is transient (safe for bounded backoff retry)
/// vs a permanent configuration/auth failure (`401`, `403`, invalid URL/model).
pub fn is_transient_error(err: &CoreError) -> bool {
    match err {
        CoreError::Network(_) => true,
        CoreError::Auth(_)
        | CoreError::Config(_)
        | CoreError::InvalidArgument(_)
        | CoreError::Secret(_)
        | CoreError::Crypto(_)
        | CoreError::NotFound(_) => false,
        CoreError::Protocol(msg) | CoreError::Proxy(msg) => is_transient_message(msg),
        CoreError::Io(io_err) => is_transient_message(&io_err.to_string()),
        CoreError::Serde(_) => false,
    }
}

fn is_transient_message(msg: &str) -> bool {
    let lower = msg.to_ascii_lowercase();
    if lower.contains("401")
        || lower.contains("403")
        || lower.contains("unauthorized")
        || lower.contains("forbidden")
        || lower.contains("invalid_api_key")
        || lower.contains("invalid api key")
        || lower.contains("base url is empty")
        || lower.contains("model is empty")
    {
        return false;
    }
    lower.contains("429")
        || lower.contains("500")
        || lower.contains("502")
        || lower.contains("503")
        || lower.contains("504")
        || lower.contains("timeout")
        || lower.contains("timed out")
        || lower.contains("rate limit")
        || lower.contains("rate_limit")
        || lower.contains("too many requests")
        || lower.contains("overloaded")
        || lower.contains("temporarily unavailable")
        || lower.contains("service unavailable")
        || lower.contains("bad gateway")
        || lower.contains("gateway timeout")
        || lower.contains("connection reset")
        || lower.contains("connection refused")
        || lower.contains("broken pipe")
        || lower.contains("unexpected eof")
        || lower.contains("try again")
}

/// Returns a point-in-time snapshot of the process-wide primary circuit breaker and fallback status.
pub fn resilience_snapshot(config: &AiConfig) -> AiResilienceSnapshot {
    let now = Instant::now();
    let guard = tracker()
        .read()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    let (circuit_state, cooldown_remaining_secs) = guard.effective_state(now);
    AiResilienceSnapshot {
        circuit_state,
        consecutive_failures: guard.consecutive_failures,
        failure_threshold: config.fallback.effective_threshold(),
        cooldown_secs: config.fallback.effective_cooldown_secs(),
        cooldown_remaining_secs,
        max_retries: config.fallback.effective_max_retries(),
        total_retries: guard.total_retries,
        total_failovers: guard.total_failovers,
        total_primary_failures: guard.total_primary_failures,
        fallback_enabled: config.fallback.enabled,
        fallback_configured: config.fallback.is_configured(),
        fallback_target: config.fallback.target_label(),
        last_error: guard.last_error.clone(),
        last_failover_ts: guard.last_failover_ts,
        recent_events: guard.recent_events.iter().rev().cloned().collect(),
    }
}

/// Immediately closes the primary circuit breaker and clears consecutive failure streaks.
pub fn reset_circuit() {
    let mut guard = tracker()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.consecutive_failures = 0;
    guard.open_until = None;
    guard.last_error = None;
    guard.push_event(
        "circuit_closed",
        "primary",
        "Circuit breaker manually reset to closed".to_owned(),
        0,
    );
}

fn current_circuit_state() -> CircuitState {
    let now = Instant::now();
    let guard = tracker()
        .read()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.effective_state(now).0
}

fn record_retry(target: &str, attempt: u8, max_retries: u8, delay_ms: u64, err: &CoreError) {
    let mut guard = tracker()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.total_retries = guard.total_retries.saturating_add(1);
    let detail = format!(
        "Retry {attempt}/{max_retries} after {delay_ms}ms: {}",
        truncate_detail(&sanitize_error_summary(&err.to_string()), 120)
    );
    guard.push_event("retry", target, detail, delay_ms);
}

fn record_primary_success(target: &str, latency_ms: u64) {
    let mut guard = tracker()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    let was_degraded = guard.open_until.is_some() || guard.consecutive_failures > 0;
    guard.consecutive_failures = 0;
    guard.open_until = None;
    if was_degraded {
        guard.push_event(
            "primary_recovered",
            target,
            "Primary endpoint recovered; circuit closed".to_owned(),
            latency_ms,
        );
    }
}

fn record_primary_failure(
    target: &str,
    err: &CoreError,
    threshold: u8,
    cooldown_secs: u64,
    latency_ms: u64,
) {
    let mut guard = tracker()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    let was_half_open = matches!(guard.effective_state(Instant::now()).0, CircuitState::HalfOpen);
    guard.consecutive_failures = guard.consecutive_failures.saturating_add(1);
    guard.total_primary_failures = guard.total_primary_failures.saturating_add(1);
    let sanitized = truncate_detail(&sanitize_error_summary(&err.to_string()), MAX_LAST_ERROR_CHARS);
    guard.last_error = Some(sanitized.clone());

    if was_half_open || guard.consecutive_failures >= u32::from(threshold) {
        guard.open_until = Some(Instant::now() + Duration::from_secs(cooldown_secs));
        let detail = format!(
            "Circuit opened for {cooldown_secs}s after {} consecutive failures: {sanitized}",
            guard.consecutive_failures
        );
        guard.push_event("circuit_open", target, detail, latency_ms);
    }
}

fn record_failover_success(target: &str, reason: &str, latency_ms: u64) {
    let mut guard = tracker()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.total_failovers = guard.total_failovers.saturating_add(1);
    guard.last_failover_ts = Some(now_unix_ts());
    guard.push_event("failover", target, reason.to_owned(), latency_ms);
}

fn record_failover_failure(target: &str, err: &CoreError, latency_ms: u64) {
    let mut guard = tracker()
        .write()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    let detail = format!("Fallback provider failed: {}", err);
    guard.push_event("failover_failed", target, detail, latency_ms);
}

fn ensure_fallback_protocol_tag(protocol: String) -> String {
    if protocol.ends_with("|fallback") {
        protocol
    } else {
        format!("{protocol}|fallback")
    }
}

/// Executes an AI completion with bounded transient retries, process-wide circuit breaker
/// protection, and automatic single-hop failover to the configured backup backend.
pub(crate) async fn execute_with_resilience(
    client: &AiClient,
    system: &str,
    user: &str,
) -> Result<(String, String)> {
    if client.is_fallback_client {
        return client.complete_once_raw(system, user).await;
    }

    let fallback_cfg = &client.config.fallback;
    let max_retries = fallback_cfg.effective_max_retries();
    let threshold = fallback_cfg.effective_threshold();
    let cooldown_secs = fallback_cfg.effective_cooldown_secs();
    let fallback_ready = fallback_cfg.is_configured();
    let primary_target = primary_target_label(&client.config);
    let fallback_target = fallback_cfg.target_label();

    // Fast-path failover when the primary circuit is open and a valid fallback is configured.
    if current_circuit_state() == CircuitState::Open
        && fallback_ready
        && let Some(fb_client) = client.build_fallback_client()?
    {
        let started = Instant::now();
        match fb_client.complete_once_raw(system, user).await {
            Ok((text, proto)) => {
                let latency_ms = started.elapsed().as_millis() as u64;
                record_failover_success(
                    &fallback_target,
                    "Primary circuit open; routed directly to fallback",
                    latency_ms,
                );
                return Ok((text, ensure_fallback_protocol_tag(proto)));
            }
            Err(fb_err) => {
                let latency_ms = started.elapsed().as_millis() as u64;
                record_failover_failure(&fallback_target, &fb_err, latency_ms);
                return Err(fb_err);
            }
        }
    }

    // Attempt primary backend with bounded exponential backoff on transient failures.
    let primary_started = Instant::now();
    let mut attempt: u8 = 0;
    let primary_err = loop {
        match client.complete_once_raw(system, user).await {
            Ok((text, proto)) => {
                let latency_ms = primary_started.elapsed().as_millis() as u64;
                record_primary_success(&primary_target, latency_ms);
                return Ok((text, proto));
            }
            Err(err) => {
                if attempt < max_retries && is_transient_error(&err) {
                    let delay = retry_backoff_duration(usize::from(attempt));
                    let next_attempt = attempt.saturating_add(1);
                    tracing::warn!(
                        target = %primary_target,
                        attempt = next_attempt,
                        max_retries,
                        delay_ms = delay.as_millis() as u64,
                        error = %err,
                        "transient AI error; retrying after backoff"
                    );
                    record_retry(
                        &primary_target,
                        next_attempt,
                        max_retries,
                        delay.as_millis() as u64,
                        &err,
                    );
                    tokio::time::sleep(delay).await;
                    attempt = next_attempt;
                    continue;
                }
                break err;
            }
        }
    };

    let primary_latency_ms = primary_started.elapsed().as_millis() as u64;
    record_primary_failure(
        &primary_target,
        &primary_err,
        threshold,
        cooldown_secs,
        primary_latency_ms,
    );

    if fallback_ready {
        match client.build_fallback_client() {
            Ok(Some(fb_client)) => {
                let fb_started = Instant::now();
                match fb_client.complete_once_raw(system, user).await {
                    Ok((text, proto)) => {
                        let fb_latency_ms = fb_started.elapsed().as_millis() as u64;
                        let reason = format!(
                            "Primary ({primary_target}) failed; succeeded via fallback ({fallback_target})"
                        );
                        record_failover_success(&fallback_target, &reason, fb_latency_ms);
                        return Ok((text, ensure_fallback_protocol_tag(proto)));
                    }
                    Err(fb_err) => {
                        let fb_latency_ms = fb_started.elapsed().as_millis() as u64;
                        record_failover_failure(&fallback_target, &fb_err, fb_latency_ms);
                        return Err(CoreError::Protocol(format!(
                            "primary failed ({primary_err}); fallback ({fallback_target}) failed ({fb_err})"
                        )));
                    }
                }
            }
            Ok(None) => {}
            Err(build_err) => {
                record_failover_failure(&fallback_target, &build_err, 0);
            }
        }
    }

    Err(primary_err)
}
