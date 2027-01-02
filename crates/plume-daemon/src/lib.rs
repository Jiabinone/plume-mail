pub mod ai_autopilot;
pub mod attachments;
pub mod demo;
pub mod rpc;
pub mod scheduler;
pub mod server;
pub mod sync_activity;
pub mod sync_worker;

use crate::sync_activity::{StoredSyncActivityEvent, push_sync_event, take_duration_ms};
use plume_core::{
    AccountId, MessageId, SecretValue, SyncActivityKind, SyncHealthState, Vault,
    scrub_sync_error_message,
};
use plume_protocol::{DaemonEvent, OAuthSessionStatus};
use plume_store::{Store, StoredAiTelemetryTrace};
use std::collections::{HashMap, HashSet, VecDeque};
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::Instant;
use tokio::sync::{Mutex, broadcast, watch};

static NEXT_AI_STREAM_RUN_ID: AtomicU64 = AtomicU64::new(1);

pub fn next_ai_stream_run_id() -> u64 {
    NEXT_AI_STREAM_RUN_ID.fetch_add(1, Ordering::Relaxed)
}

pub struct OAuthSessionEntry {
    pub status: OAuthSessionStatus,
    pub abort_handle: Option<tokio::task::AbortHandle>,
}

pub struct ActiveAiStream {
    pub run_id: u64,
    pub message_id: MessageId,
    pub kind: String,
    pub canceled: Arc<AtomicBool>,
    pub abort_handle: tokio::task::AbortHandle,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServeMode {
    Socket,
    Http,
    Both,
}

#[derive(Debug, Clone)]
pub struct DaemonConfig {
    pub home_dir: PathBuf,
    pub mode: ServeMode,
    pub socket_path: Option<PathBuf>,
    pub http_listen: Option<String>,
    pub api_token: Option<SecretValue>,
    pub webhook_secret: Option<SecretValue>,
    pub demo_mode: bool,
}

#[derive(Debug, Clone)]
pub struct AccountSyncHealthTelemetry {
    pub state: SyncHealthState,
    pub idle_active: bool,
    pub last_sync_ts: Option<i64>,
    pub consecutive_errors: u32,
    pub backoff_secs: Option<u64>,
    pub next_retry_ts: Option<i64>,
    pub last_error: Option<String>,
    pub active_started_at: Option<Instant>,
    pub recent_events: VecDeque<StoredSyncActivityEvent>,
    pub demo_activity_cleared: bool,
}

impl Default for AccountSyncHealthTelemetry {
    fn default() -> Self {
        Self {
            state: SyncHealthState::Healthy,
            idle_active: false,
            last_sync_ts: None,
            consecutive_errors: 0,
            backoff_secs: None,
            next_retry_ts: None,
            last_error: None,
            active_started_at: None,
            recent_events: VecDeque::new(),
            demo_activity_cleared: false,
        }
    }
}

pub struct DaemonState {
    pub config: DaemonConfig,
    pub store: Store,
    pub vault: Vault,
    pub uploads_dir: PathBuf,
    pub events_tx: broadcast::Sender<DaemonEvent>,
    pub shutdown_tx: watch::Sender<bool>,
    pub sync_config_tx: watch::Sender<u64>,
    pub active_account_syncs: Mutex<HashSet<AccountId>>,
    pub started_at: Instant,
    pub api_token: Option<SecretValue>,
    pub webhook_secret: Option<SecretValue>,
    pub oauth_sessions: Mutex<HashMap<String, OAuthSessionEntry>>,
    pub active_ai_streams: Mutex<HashMap<String, ActiveAiStream>>,
    pub label_sync_locks: std::sync::Mutex<HashMap<AccountId, Arc<Mutex<()>>>>,
    pub offline_queue_lock: Mutex<()>,
    pub sync_health: std::sync::Mutex<HashMap<AccountId, AccountSyncHealthTelemetry>>,
}

impl DaemonState {
    pub fn db_path(&self) -> PathBuf {
        if self.config.demo_mode {
            self.config.home_dir.join("plume-demo.db")
        } else {
            self.config.home_dir.join("plume.db")
        }
    }

    pub fn attachment_cache_dir(&self) -> PathBuf {
        self.config.home_dir.join("attachment-cache")
    }

    pub fn record_sync_started(&self, account_id: &AccountId) {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Syncing;
        entry.idle_active = false;
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.active_started_at = Some(Instant::now());
        push_sync_event(
            &mut entry.recent_events,
            now_ts,
            SyncActivityKind::Started,
            None,
            None,
            entry.consecutive_errors,
            None,
        );
    }

    pub fn record_sync_idle(&self, account_id: &AccountId) {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        entry.state = SyncHealthState::Idle;
        entry.idle_active = true;
        entry.consecutive_errors = 0;
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.last_error = None;
        entry.active_started_at = None;
        push_sync_event(
            &mut entry.recent_events,
            now_ts,
            SyncActivityKind::IdleEntered,
            None,
            None,
            0,
            None,
        );
    }

    pub fn record_sync_success(&self, account_id: &AccountId, now_ts: i64) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        let duration_ms = take_duration_ms(&mut entry.active_started_at);
        entry.state = SyncHealthState::Healthy;
        entry.idle_active = false;
        entry.last_sync_ts = Some(now_ts);
        entry.consecutive_errors = 0;
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.last_error = None;
        push_sync_event(
            &mut entry.recent_events,
            now_ts,
            SyncActivityKind::Succeeded,
            duration_ms,
            None,
            0,
            None,
        );
    }

    pub fn record_sync_backoff(
        &self,
        account_id: &AccountId,
        error: String,
        backoff_secs: u64,
        now_ts: i64,
    ) {
        let scrubbed = scrub_sync_error_message(&error);
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        let duration_ms = take_duration_ms(&mut entry.active_started_at);
        entry.state = SyncHealthState::Backoff;
        entry.idle_active = false;
        entry.consecutive_errors = entry.consecutive_errors.saturating_add(1);
        entry.backoff_secs = Some(backoff_secs);
        entry.next_retry_ts = Some(now_ts.saturating_add(backoff_secs as i64));
        entry.last_error = Some(scrubbed.clone());
        let consecutive = entry.consecutive_errors;
        push_sync_event(
            &mut entry.recent_events,
            now_ts,
            SyncActivityKind::Backoff,
            duration_ms,
            Some(backoff_secs),
            consecutive,
            Some(&scrubbed),
        );
    }

    pub fn record_sync_error(&self, account_id: &AccountId, error: String) {
        let now_ts = time::OffsetDateTime::now_utc().unix_timestamp();
        let scrubbed = scrub_sync_error_message(&error);
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        let entry = map.entry(account_id.clone()).or_default();
        let duration_ms = take_duration_ms(&mut entry.active_started_at);
        entry.state = SyncHealthState::Error;
        entry.idle_active = false;
        entry.consecutive_errors = entry.consecutive_errors.saturating_add(1);
        entry.backoff_secs = None;
        entry.next_retry_ts = None;
        entry.last_error = Some(scrubbed.clone());
        let consecutive = entry.consecutive_errors;
        push_sync_event(
            &mut entry.recent_events,
            now_ts,
            SyncActivityKind::Error,
            duration_ms,
            None,
            consecutive,
            Some(&scrubbed),
        );
    }

    pub fn clear_sync_activity(
        &self,
        account_filter: Option<&AccountId>,
        known_demo_accounts: &[AccountId],
    ) -> u64 {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        sync_activity::clear_sync_activity_map(
            &mut map,
            account_filter,
            known_demo_accounts,
            self.config.demo_mode,
        )
    }

    pub fn sync_activity_report(
        &self,
        accounts: &[plume_core::AccountInfo],
        account_filter: Option<&AccountId>,
        level_filter: Option<plume_core::SyncActivityLevel>,
        limit: Option<usize>,
        now_ts: i64,
    ) -> plume_core::SyncActivityReport {
        let telemetry = self.sync_health_snapshot();
        if self.config.demo_mode {
            demo::build_demo_sync_activity_report(
                accounts,
                &telemetry,
                account_filter,
                level_filter,
                limit,
                now_ts,
            )
        } else {
            sync_activity::build_sync_activity_report(
                accounts,
                &telemetry,
                account_filter,
                level_filter,
                limit,
                now_ts,
            )
        }
    }

    pub fn remove_sync_health(&self, account_id: &AccountId) {
        let mut map = self.sync_health.lock().unwrap_or_else(|e| e.into_inner());
        map.remove(account_id);
    }

    pub fn sync_health_snapshot(&self) -> HashMap<AccountId, AccountSyncHealthTelemetry> {
        self.sync_health
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    pub fn account_label_sync_lock(&self, account_id: &AccountId) -> Arc<Mutex<()>> {
        let mut map = self
            .label_sync_locks
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        Arc::clone(
            map.entry(account_id.clone())
                .or_insert_with(|| Arc::new(Mutex::new(()))),
        )
    }
}

pub fn default_plume_home() -> PathBuf {
    if let Ok(custom) = std::env::var("PLUME_HOME")
        && !custom.trim().is_empty()
    {
        return PathBuf::from(custom);
    }
    if let Ok(home) = std::env::var("HOME") {
        return PathBuf::from(home).join(".plume");
    }
    PathBuf::from(".plume")
}

fn stored_trace_to_entry(trace: StoredAiTelemetryTrace) -> plume_ai::AiTelemetryEntry {
    plume_ai::AiTelemetryEntry {
        id: trace.id,
        timestamp_ts: trace.timestamp_ts,
        scenario: trace.scenario,
        model: trace.model,
        protocol: trace.protocol,
        sse_fallback: trace.sse_fallback,
        reasoning_chunks: trace.reasoning_chunks,
        latency_ms: trace.latency_ms,
        input_tokens: trace.input_tokens,
        output_tokens: trace.output_tokens,
        reasoning_tokens: trace.reasoning_tokens,
        ok: trace.ok,
        error_summary: trace.error_summary,
    }
}

fn entry_to_stored_trace(entry: &plume_ai::AiTelemetryEntry) -> StoredAiTelemetryTrace {
    StoredAiTelemetryTrace {
        id: entry.id.clone(),
        timestamp_ts: entry.timestamp_ts,
        scenario: entry.scenario,
        model: entry.model.clone(),
        protocol: entry.protocol.clone(),
        sse_fallback: entry.sse_fallback,
        reasoning_chunks: entry.reasoning_chunks,
        latency_ms: entry.latency_ms,
        input_tokens: entry.input_tokens,
        output_tokens: entry.output_tokens,
        reasoning_tokens: entry.reasoning_tokens,
        ok: entry.ok,
        error_summary: entry.error_summary.clone(),
    }
}

pub async fn run_daemon(
    config: DaemonConfig,
) -> Result<(), Box<dyn std::error::Error + Send + Sync>> {
    std::fs::create_dir_all(&config.home_dir)?;
    let uploads_dir = config.home_dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir)?;
    let attachment_cache_dir = config.home_dir.join("attachment-cache");
    std::fs::create_dir_all(&attachment_cache_dir)?;

    let db_path = if config.demo_mode {
        config.home_dir.join("plume-demo.db")
    } else {
        config.home_dir.join("plume.db")
    };
    let store = Store::open_without_backfill(&db_path)?;
    let vault = Vault::open_in_dir(&config.home_dir)?;

    if config.demo_mode {
        plume_ai::set_ai_telemetry_sink(None);
        demo::seed_demo_data(&store).await?;
        demo::seed_demo_attachment_cache(&attachment_cache_dir);
    } else {
        match store
            .list_ai_telemetry_traces(plume_ai::MAX_AI_TELEMETRY_ENTRIES)
            .await
        {
            Ok(persisted) if !persisted.is_empty() => {
                let hydrated = persisted.len();
                let entries: Vec<plume_ai::AiTelemetryEntry> =
                    persisted.into_iter().map(stored_trace_to_entry).collect();
                plume_ai::hydrate_ai_telemetry(entries);
                tracing::info!(
                    hydrated,
                    "hydrated persisted AI telemetry traces on daemon startup"
                );
            }
            Ok(_) => {}
            Err(err) => {
                tracing::warn!(
                    error = %err,
                    "failed to hydrate persisted AI telemetry traces on daemon startup"
                );
            }
        }

        let telemetry_store = store.clone();
        plume_ai::set_ai_telemetry_sink(Some(Arc::new(move |entry| {
            let trace = entry_to_stored_trace(entry);
            let store_clone = telemetry_store.clone();
            if let Ok(handle) = tokio::runtime::Handle::try_current() {
                handle.spawn(async move {
                    if let Err(err) = store_clone.insert_ai_telemetry_trace(trace, 200).await {
                        tracing::debug!(error = %err, "failed to persist AI telemetry trace");
                    }
                });
            }
        })));

        let now = time::OffsetDateTime::now_utc().unix_timestamp();
        match store.requeue_stale_retrying_mutations(None, now).await {
            Ok(recovered) if recovered > 0 => {
                tracing::info!(
                    recovered,
                    "recovered stale retrying offline mutations on daemon startup"
                );
            }
            Ok(_) => {}
            Err(err) => {
                tracing::warn!(
                    error = %err,
                    "failed to recover stale retrying offline mutations on daemon startup"
                );
            }
        }
    }

    let (events_tx, _) = broadcast::channel(512);
    let (shutdown_tx, _) = watch::channel(false);
    let (sync_config_tx, _) = watch::channel(0u64);

    let state = Arc::new(DaemonState {
        api_token: config.api_token.clone(),
        webhook_secret: config.webhook_secret.clone(),
        config: config.clone(),
        store,
        vault,
        uploads_dir,
        events_tx,
        shutdown_tx: shutdown_tx.clone(),
        sync_config_tx,
        active_account_syncs: Mutex::new(HashSet::new()),
        started_at: Instant::now(),
        oauth_sessions: Mutex::new(HashMap::new()),
        active_ai_streams: Mutex::new(HashMap::new()),
        label_sync_locks: std::sync::Mutex::new(HashMap::new()),
        offline_queue_lock: Mutex::new(()),
        sync_health: std::sync::Mutex::new(HashMap::new()),
    });

    scheduler::spawn_scheduler(Arc::clone(&state));
    sync_worker::spawn_background_sync(Arc::clone(&state));

    // Ctrl-C / SIGTERM graceful shutdown
    let sd = shutdown_tx.clone();
    tokio::spawn(async move {
        let _ = tokio::signal::ctrl_c().await;
        tracing::info!("received shutdown signal");
        let _ = sd.send(true);
    });

    let mut handles = Vec::new();
    #[cfg(unix)]
    if matches!(config.mode, ServeMode::Socket | ServeMode::Both)
        && let Some(sock) = config.socket_path.clone()
    {
        let st = Arc::clone(&state);
        handles.push(tokio::spawn(async move {
            if let Err(e) = server::serve_unix_socket(st, sock).await {
                tracing::error!("unix socket server error: {e}");
            }
        }));
    }

    if matches!(config.mode, ServeMode::Http | ServeMode::Both)
        && let Some(addr) = config.http_listen.clone()
    {
        let st = Arc::clone(&state);
        handles.push(tokio::spawn(async move {
            if let Err(e) = server::serve_http(st, addr).await {
                tracing::error!("http server error: {e}");
            }
        }));
    }

    // Run one-time category backfill & historical needs_reply cleanup asynchronously after
    // listeners are spawned so socket binding is never delayed on large databases.
    if !config.demo_mode {
        let st = Arc::clone(&state);
        tokio::spawn(async move {
            let mut changed = 0usize;
            match st.store.backfill_verification_codes_if_needed().await {
                Ok(updated) => {
                    if updated > 0 {
                        tracing::info!(
                            updated,
                            "backfilled historical verification codes in background"
                        );
                        changed += updated;
                    }
                }
                Err(e) => tracing::warn!("background verification code backfill failed: {e}"),
            }
            match st.store.backfill_mail_categories_if_needed().await {
                Ok(updated) => {
                    if updated > 0 {
                        tracing::info!(
                            updated,
                            "backfilled historical mail categories in background"
                        );
                        changed += updated;
                    }
                }
                Err(e) => tracing::warn!("background mail category backfill failed: {e}"),
            }
            match st.store.reclassify_historical_needs_reply().await {
                Ok(cleared) => {
                    if cleared > 0 {
                        tracing::info!(
                            cleared,
                            "reclassified historical needs_reply flags and cleared non-human/replied entries"
                        );
                        changed += cleared;
                    }
                }
                Err(e) => tracing::warn!("background needs_reply cleanup failed: {e}"),
            }
            match st.store.backfill_message_attachments_if_needed().await {
                Ok(inserted) => {
                    if inserted > 0 {
                        tracing::info!(
                            inserted,
                            "backfilled historical message attachments index in background"
                        );
                        changed += inserted;
                    }
                }
                Err(e) => tracing::warn!("background message attachments backfill failed: {e}"),
            }
            if changed > 0 {
                rpc::emit_counts(&st).await;
            }
        });
    }

    for h in handles {
        let _ = h.await;
    }
    Ok(())
}

#[cfg(test)]
mod tests;
