use crate::{DaemonState, rpc};
use plume_core::{AccountConfig, AccountId, AccountProtocol, FolderPath, SecretSource, SpecialUse};
use plume_imap::{IdleEvent, ImapBackend};
use std::collections::HashMap;
use std::sync::Arc;
use std::time::Instant;
use tokio::sync::watch;
use tokio::task::JoinHandle;
use tokio::time::{Duration, sleep};

#[derive(Debug, Clone, PartialEq, Eq)]
struct WorkerSignature {
    enabled: bool,
    protocol: AccountProtocol,
    email: String,
    imap_host: Option<String>,
    imap_port: Option<u16>,
    imap_tls: Option<bool>,
    imap_starttls: Option<bool>,
    imap_use_xoauth2: Option<bool>,
    imap_user: Option<String>,
    jmap_session_url: Option<String>,
    oauth_provider: Option<String>,
    oauth_client_id: Option<String>,
    oauth_client_secret_key: Option<String>,
    oauth_token_file: Option<String>,
    secret: Option<SecretSource>,
    proxy: Option<String>,
    imap_idle_enabled: bool,
    background_sync_interval_secs: u64,
}

impl WorkerSignature {
    fn from_config(cfg: &AccountConfig, imap_idle_enabled: bool, interval_secs: u64) -> Self {
        Self {
            enabled: cfg.enabled,
            protocol: cfg.protocol,
            email: cfg.email.address.clone(),
            imap_host: cfg.imap.as_ref().map(|i| i.host.clone()),
            imap_port: cfg.imap.as_ref().map(|i| i.port),
            imap_tls: cfg.imap.as_ref().map(|i| i.tls),
            imap_starttls: cfg.imap.as_ref().map(|i| i.starttls),
            imap_use_xoauth2: cfg.imap.as_ref().map(|i| i.use_xoauth2),
            imap_user: cfg.imap.as_ref().and_then(|i| i.username.clone()),
            jmap_session_url: cfg.jmap_session_url.clone(),
            oauth_provider: cfg.oauth.as_ref().map(|o| o.provider.clone()),
            oauth_client_id: cfg.oauth.as_ref().map(|o| o.client_id.clone()),
            oauth_client_secret_key: cfg.oauth.as_ref().and_then(|o| o.client_secret_key.clone()),
            oauth_token_file: cfg.oauth.as_ref().map(|o| o.token_file.clone()),
            secret: cfg.secret.clone(),
            proxy: cfg.proxy.clone(),
            imap_idle_enabled,
            background_sync_interval_secs: interval_secs,
        }
    }
}

struct WorkerHandle {
    cancel_tx: watch::Sender<bool>,
    signature: WorkerSignature,
    task: JoinHandle<()>,
}

impl WorkerHandle {
    fn stop(self) {
        let _ = self.cancel_tx.send(true);
        self.task.abort();
    }
}

pub fn spawn_background_sync(state: Arc<DaemonState>) {
    if state.config.demo_mode {
        return;
    }
    let mut shutdown_rx = state.shutdown_tx.subscribe();
    let mut config_rx = state.sync_config_tx.subscribe();

    tokio::spawn(async move {
        // Brief grace delay so initial daemon startup & UI bootstrap RPCs stay instant.
        tokio::select! {
            _ = shutdown_rx.changed() => {
                if *shutdown_rx.borrow() {
                    return;
                }
            }
            _ = sleep(Duration::from_secs(2)) => {}
        }

        let mut workers: HashMap<AccountId, WorkerHandle> = HashMap::new();
        reconcile_workers(&state, &mut workers).await;

        let mut safety_tick = tokio::time::interval(Duration::from_secs(60));
        safety_tick.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);

        loop {
            tokio::select! {
                _ = shutdown_rx.changed() => {
                    if *shutdown_rx.borrow() {
                        break;
                    }
                }
                res = config_rx.changed() => {
                    if res.is_err() {
                        break;
                    }
                    reconcile_workers(&state, &mut workers).await;
                }
                _ = safety_tick.tick() => {
                    reconcile_workers(&state, &mut workers).await;
                }
            }
        }

        for (_, handle) in workers.drain() {
            handle.stop();
        }
    });
}

async fn reconcile_workers(
    state: &Arc<DaemonState>,
    workers: &mut HashMap<AccountId, WorkerHandle>,
) {
    let settings = state.store.get_settings().await.unwrap_or_default();
    let accounts = state.store.list_account_infos().await.unwrap_or_default();

    let mut desired: HashMap<AccountId, WorkerSignature> = HashMap::new();
    for acct in accounts {
        if !acct.enabled {
            continue;
        }
        let Ok(cfg) = state.store.get_account_config(acct.id.clone()).await else {
            continue;
        };
        let wants_idle = cfg.protocol == AccountProtocol::ImapSmtp && settings.imap_idle_enabled;
        let wants_poll = settings.background_sync_interval_secs > 0;
        if !wants_idle && !wants_poll {
            continue;
        }
        let sig = WorkerSignature::from_config(
            &cfg,
            settings.imap_idle_enabled,
            settings.background_sync_interval_secs,
        );
        desired.insert(acct.id, sig);
    }

    // Stop removed or changed workers
    let to_remove: Vec<AccountId> = workers
        .iter()
        .filter_map(|(id, handle)| {
            if handle.task.is_finished() {
                return Some(id.clone());
            }
            match desired.get(id) {
                Some(sig) if sig == &handle.signature => None,
                _ => Some(id.clone()),
            }
        })
        .collect();
    for id in to_remove {
        if let Some(handle) = workers.remove(&id) {
            handle.stop();
        }
    }

    // Spawn missing workers
    for (id, sig) in desired {
        if workers.contains_key(&id) {
            continue;
        }
        let (cancel_tx, cancel_rx) = watch::channel(false);
        let st = Arc::clone(state);
        let aid = id.clone();
        let task = tokio::spawn(async move {
            run_account_worker(st, aid, cancel_rx).await;
        });
        workers.insert(
            id,
            WorkerHandle {
                cancel_tx,
                signature: sig,
                task,
            },
        );
    }
}

async fn run_account_worker(
    state: Arc<DaemonState>,
    account_id: AccountId,
    mut cancel_rx: watch::Receiver<bool>,
) {
    let mut shutdown_rx = state.shutdown_tx.subscribe();

    // Catch any mail that arrived while the daemon was offline, unless this is a brand-new account
    // whose folders haven't been synced yet (the UI immediately triggers a full initial sync).
    let existing_folders = state
        .store
        .list_folders(Some(account_id.clone()))
        .await
        .unwrap_or_default();
    if existing_folders.is_empty() {
        if !sleep_interruptible(3, &mut cancel_rx, &mut shutdown_rx).await {
            return;
        }
    } else if let Err(err) = rpc::sync_inbox_silent(&state, &account_id).await {
        tracing::debug!(account_id = %account_id, error = %err, "initial silent inbox sync failed");
        state.record_sync_error(&account_id, err);
    }

    let mut last_secondary = Instant::now();
    let mut backoff_secs = 2u64;
    let mut idle_supported = true;

    loop {
        if *cancel_rx.borrow() || *shutdown_rx.borrow() {
            break;
        }

        let settings = state.store.get_settings().await.unwrap_or_default();
        let cfg = match state.store.get_account_config(account_id.clone()).await {
            Ok(c) if c.enabled => c,
            _ => break,
        };

        let use_idle = cfg.protocol == AccountProtocol::ImapSmtp
            && settings.imap_idle_enabled
            && idle_supported;

        if use_idle {
            let secret = match rpc::resolve_account_secret(&state, &cfg).await {
                Ok(s) => s,
                Err(err) => {
                    tracing::warn!(account_id = %account_id, error = %err, "failed to resolve secret for IDLE");
                    let now = time::OffsetDateTime::now_utc().unix_timestamp();
                    state.record_sync_backoff(&account_id, err, backoff_secs, now);
                    if !sleep_interruptible(backoff_secs, &mut cancel_rx, &mut shutdown_rx).await {
                        break;
                    }
                    backoff_secs = (backoff_secs * 2).min(60);
                    continue;
                }
            };

            let folders = state
                .store
                .list_folders(Some(account_id.clone()))
                .await
                .unwrap_or_default();
            let inbox = if folders.is_empty() {
                FolderPath::new("INBOX")
            } else {
                rpc::resolve_special_folder(&folders, SpecialUse::Inbox)
            };

            let imap = ImapBackend::new(cfg, secret);
            tracing::info!(account_id = %account_id, folder = %inbox, "entering IMAP IDLE wait");
            state.record_sync_idle(&account_id);
            match imap
                .idle_once_cancellable(&inbox, 240, cancel_rx.clone())
                .await
            {
                Ok(IdleEvent::NewData) => {
                    backoff_secs = 2;
                    tracing::info!(account_id = %account_id, folder = %inbox, "IMAP IDLE push received; syncing INBOX");
                    if let Err(err) = rpc::sync_inbox_silent(&state, &account_id).await {
                        tracing::warn!(account_id = %account_id, error = %err, "silent inbox sync after IDLE push failed");
                        state.record_sync_error(&account_id, err);
                    }
                }
                Ok(IdleEvent::Timeout) => {
                    backoff_secs = 2;
                    if let Err(err) = rpc::sync_inbox_silent(&state, &account_id).await {
                        tracing::debug!(account_id = %account_id, error = %err, "silent inbox sync after IDLE timeout failed");
                        state.record_sync_error(&account_id, err);
                    }
                    if last_secondary.elapsed() >= Duration::from_secs(600) {
                        rpc::sync_secondary_folders_silent(&state, &account_id).await;
                        last_secondary = Instant::now();
                    }
                }
                Ok(IdleEvent::Cancelled) => {
                    break;
                }
                Err(err) => {
                    let msg = err.to_string();
                    if msg.contains("imap idle init:") {
                        tracing::warn!(
                            account_id = %account_id,
                            error = %msg,
                            "IMAP server rejected IDLE; falling back to periodic polling"
                        );
                        idle_supported = false;
                        continue;
                    }
                    tracing::warn!(
                        account_id = %account_id,
                        error = %msg,
                        backoff_secs,
                        "IMAP IDLE error; backing off before reconnect"
                    );
                    let now = time::OffsetDateTime::now_utc().unix_timestamp();
                    state.record_sync_backoff(&account_id, msg, backoff_secs, now);
                    if !sleep_interruptible(backoff_secs, &mut cancel_rx, &mut shutdown_rx).await {
                        break;
                    }
                    backoff_secs = (backoff_secs * 2).min(30);
                    // After recovering from sleep/network drop, check for missed mail right away.
                    if let Err(sync_err) = rpc::sync_inbox_silent(&state, &account_id).await {
                        state.record_sync_error(&account_id, sync_err);
                    }
                }
            }
        } else if settings.background_sync_interval_secs > 0 {
            let interval = settings.background_sync_interval_secs.max(15);
            tracing::info!(
                account_id = %account_id,
                interval_secs = interval,
                imap_idle_enabled = settings.imap_idle_enabled,
                idle_supported,
                "using periodic background polling"
            );
            if !sleep_interruptible(interval, &mut cancel_rx, &mut shutdown_rx).await {
                break;
            }
            if let Err(err) = rpc::sync_inbox_silent(&state, &account_id).await {
                tracing::debug!(account_id = %account_id, error = %err, "periodic silent inbox sync failed");
                state.record_sync_error(&account_id, err);
            }
            if last_secondary.elapsed() >= Duration::from_secs(600) {
                rpc::sync_secondary_folders_silent(&state, &account_id).await;
                last_secondary = Instant::now();
            }
        } else {
            break;
        }
    }
}

async fn sleep_interruptible(
    secs: u64,
    cancel_rx: &mut watch::Receiver<bool>,
    shutdown_rx: &mut watch::Receiver<bool>,
) -> bool {
    tokio::select! {
        _ = sleep(Duration::from_secs(secs)) => true,
        _ = cancel_rx.changed() => !*cancel_rx.borrow(),
        _ = shutdown_rx.changed() => !*shutdown_rx.borrow(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use plume_core::{AccountColor, EmailAddress, ImapConfig, OAuthAccountConfig};

    fn sample_account_config() -> AccountConfig {
        AccountConfig {
            id: AccountId::new("acct-1"),
            display_name: "Work".to_owned(),
            email: EmailAddress::new(None, "alice@example.com"),
            color: AccountColor::Blue,
            protocol: AccountProtocol::ImapSmtp,
            enabled: true,
            proxy: None,
            sync_on_start: true,
            imap: Some(ImapConfig {
                host: "imap.example.com".to_owned(),
                port: 993,
                tls: true,
                starttls: false,
                username: Some("alice@example.com".to_owned()),
                use_xoauth2: false,
            }),
            smtp: None,
            jmap_session_url: Some("https://jmap.example.com/.well-known/jmap".to_owned()),
            oauth: Some(OAuthAccountConfig {
                provider: "google".to_owned(),
                client_id: "cid-1".to_owned(),
                client_secret_key: None,
                token_file: "/tmp/token.json".to_owned(),
            }),
            secret: None,
            signature: None,
        }
    }

    #[test]
    fn worker_signature_detects_tls_jmap_and_oauth_changes() {
        let base = sample_account_config();
        let base_sig = WorkerSignature::from_config(&base, true, 120);

        let mut tls_changed = base.clone();
        tls_changed.imap.as_mut().unwrap().tls = false;
        tls_changed.imap.as_mut().unwrap().starttls = true;
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&tls_changed, true, 120),
            "IMAP TLS/STARTTLS change must change WorkerSignature"
        );

        let mut xoauth_changed = base.clone();
        xoauth_changed.imap.as_mut().unwrap().use_xoauth2 = true;
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&xoauth_changed, true, 120),
            "IMAP use_xoauth2 change must change WorkerSignature"
        );

        let mut jmap_changed = base.clone();
        jmap_changed.jmap_session_url = Some("https://jmap2.example.com/session".to_owned());
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&jmap_changed, true, 120),
            "JMAP session URL change must change WorkerSignature"
        );

        let mut oauth_provider_changed = base.clone();
        oauth_provider_changed.oauth.as_mut().unwrap().provider = "microsoft".to_owned();
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&oauth_provider_changed, true, 120),
            "OAuth provider change must change WorkerSignature"
        );

        let mut oauth_secret_key_changed = base.clone();
        oauth_secret_key_changed
            .oauth
            .as_mut()
            .unwrap()
            .client_secret_key = Some("oauth-secret-key".to_owned());
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&oauth_secret_key_changed, true, 120),
            "OAuth client_secret_key change must change WorkerSignature"
        );

        let mut secret_changed = base.clone();
        secret_changed.secret = Some(SecretSource::Env {
            var: "PLUME_IMAP_PASSWORD".to_owned(),
        });
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&secret_changed, true, 120),
            "Account secret source change must change WorkerSignature"
        );

        let mut secret_variant_changed = secret_changed.clone();
        secret_variant_changed.secret = Some(SecretSource::Vault {
            key_id: "acct-1-password".to_owned(),
        });
        assert_ne!(
            WorkerSignature::from_config(&secret_changed, true, 120),
            WorkerSignature::from_config(&secret_variant_changed, true, 120),
            "Switching SecretSource variant must change WorkerSignature"
        );

        let mut email_changed = base.clone();
        email_changed.email = EmailAddress::new(None, "alice+new@example.com");
        assert_ne!(
            base_sig,
            WorkerSignature::from_config(&email_changed, true, 120),
            "Account email change must change WorkerSignature"
        );

        assert_eq!(
            base_sig,
            WorkerSignature::from_config(&base, true, 120),
            "identical config must produce identical WorkerSignature"
        );
    }
}
