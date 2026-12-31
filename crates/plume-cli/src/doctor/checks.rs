use super::DoctorCheck;
use plume_core::{
    AccountInfo, OfflineQueueSnapshot, StorageBreakdown, SyncHealthReport, SyncHealthState,
};
use std::path::Path;

const WAL_WARN_BYTES: u64 = 100 * 1024 * 1024;

#[cfg(unix)]
pub(super) fn unix_mode(meta: &std::fs::Metadata) -> u32 {
    use std::os::unix::fs::PermissionsExt;
    meta.permissions().mode() & 0o777
}

#[cfg(unix)]
pub(super) fn has_group_or_other_perms(mode: u32) -> bool {
    (mode & 0o077) != 0
}

/// Checks local Plume data directory existence and Unix `0700` permissions.
pub fn check_data_dir(data_dir: &Path) -> DoctorCheck {
    let meta = match std::fs::metadata(data_dir) {
        Ok(m) => m,
        Err(e) => {
            return DoctorCheck::fail(
                "env.data_dir",
                "environment",
                format!("data directory unavailable: {}", data_dir.display()),
            )
            .detail(e.to_string())
            .hint(format!(
                "create it with `mkdir -p \"{0}\" && chmod 700 \"{0}\"` or start `plume daemon`",
                data_dir.display()
            ));
        }
    };
    if !meta.is_dir() {
        return DoctorCheck::fail(
            "env.data_dir",
            "environment",
            format!("data path is not a directory: {}", data_dir.display()),
        )
        .hint("point --data-dir or PLUME_HOME to a directory");
    }

    #[cfg(unix)]
    {
        let mode = unix_mode(&meta);
        if has_group_or_other_perms(mode) {
            return DoctorCheck::warn(
                "env.data_dir",
                "environment",
                format!(
                    "data directory permissions {:04o} are broader than 0700",
                    mode
                ),
            )
            .detail(data_dir.display().to_string())
            .hint(format!("run `chmod 700 \"{}\"`", data_dir.display()));
        }
        DoctorCheck::pass(
            "env.data_dir",
            "environment",
            format!("data directory exists ({:04o})", mode),
        )
        .detail(data_dir.display().to_string())
    }
    #[cfg(not(unix))]
    DoctorCheck::pass("env.data_dir", "environment", "data directory exists")
        .detail(data_dir.display().to_string())
}

/// Checks vault & master key file permissions via `std::fs::metadata` only (never reads contents).
pub fn check_vault_permissions(data_dir: &Path) -> DoctorCheck {
    const VAULT_FILES: &[&str] = &["master.key", "vault.enc", "vault.json"];
    let (mut found, mut exposed, mut fix_cmds) = (Vec::new(), Vec::new(), Vec::new());

    for name in VAULT_FILES {
        let path = data_dir.join(name);
        let meta = match std::fs::metadata(&path) {
            Ok(m) => m,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
            Err(e) => {
                return DoctorCheck::fail(
                    "security.vault_permissions",
                    "security",
                    format!("cannot stat vault file {}", path.display()),
                )
                .detail(e.to_string())
                .hint("check filesystem ownership and permissions");
            }
        };
        #[cfg(unix)]
        {
            let mode = unix_mode(&meta);
            found.push(format!("{name} ({mode:04o})"));
            if has_group_or_other_perms(mode) {
                exposed.push(format!("{name} ({mode:04o})"));
                fix_cmds.push(format!("chmod 600 \"{}\"", path.display()));
            }
        }
        #[cfg(not(unix))]
        {
            let _ = meta;
            found.push((*name).to_owned());
        }
    }

    if found.is_empty() {
        return DoctorCheck::pass(
            "security.vault_permissions",
            "security",
            "no vault or master key files found yet",
        )
        .detail(data_dir.display().to_string());
    }
    if !exposed.is_empty() {
        return DoctorCheck::fail(
            "security.vault_permissions",
            "security",
            format!(
                "vault/key permissions too permissive: {}",
                exposed.join(", ")
            ),
        )
        .detail(format!("checked: {}", found.join(", ")))
        .hint(format!("run `{}`", fix_cmds.join(" && ")));
    }
    DoctorCheck::pass(
        "security.vault_permissions",
        "security",
        "vault/key file permissions restricted (0600)",
    )
    .detail(found.join(", "))
}

/// Checks remote bearer token file permissions via `std::fs::metadata` only (never reads contents).
pub fn check_remote_token_permissions(token_file: Option<&Path>) -> DoctorCheck {
    let Some(tf) = token_file else {
        return DoctorCheck::pass(
            "security.vault_permissions",
            "security",
            "remote HTTP mode without local bearer token file",
        );
    };
    let meta = match std::fs::metadata(tf) {
        Ok(m) => m,
        Err(e) => {
            return DoctorCheck::fail(
                "security.vault_permissions",
                "security",
                format!("cannot stat bearer token file: {}", tf.display()),
            )
            .detail(e.to_string())
            .hint("verify --token-file / PLUME_TOKEN_FILE path");
        }
    };
    #[cfg(unix)]
    {
        let mode = unix_mode(&meta);
        if has_group_or_other_perms(mode) {
            return DoctorCheck::fail(
                "security.vault_permissions",
                "security",
                format!(
                    "bearer token file permissions {:04o} are broader than 0600",
                    mode
                ),
            )
            .detail(tf.display().to_string())
            .hint(format!("run `chmod 600 \"{}\"`", tf.display()));
        }
        DoctorCheck::pass(
            "security.vault_permissions",
            "security",
            format!("bearer token file permissions restricted ({:04o})", mode),
        )
        .detail(tf.display().to_string())
    }
    #[cfg(not(unix))]
    {
        let _ = meta;
        DoctorCheck::pass(
            "security.vault_permissions",
            "security",
            "bearer token file exists",
        )
        .detail(tf.display().to_string())
    }
}

pub fn format_bytes(bytes: u64) -> String {
    const KIB: u64 = 1024;
    const MIB: u64 = 1024 * KIB;
    const GIB: u64 = 1024 * MIB;
    if bytes >= GIB {
        format!("{:.2} GiB", bytes as f64 / GIB as f64)
    } else if bytes >= MIB {
        format!("{:.2} MiB", bytes as f64 / MIB as f64)
    } else if bytes >= KIB {
        format!("{:.1} KiB", bytes as f64 / KIB as f64)
    } else {
        format!("{bytes} B")
    }
}

/// Evaluates `accounts.list` result.
pub fn evaluate_accounts(accounts: &[AccountInfo]) -> DoctorCheck {
    let total = accounts.len();
    let enabled = accounts.iter().filter(|a| a.enabled).count();
    if total == 0 {
        return DoctorCheck::warn(
            "accounts.configured",
            "accounts",
            "no mail accounts configured",
        )
        .hint("add an account in Plume Mail Settings -> Accounts or run daemon with --demo");
    }
    if enabled == 0 {
        return DoctorCheck::warn(
            "accounts.configured",
            "accounts",
            format!("{total} account(s) configured, 0 enabled"),
        )
        .hint("enable at least one account in Settings -> Accounts");
    }
    DoctorCheck::pass(
        "accounts.configured",
        "accounts",
        format!("{total} account(s) configured ({enabled} enabled)"),
    )
}

/// Evaluates `sync.health` result across Healthy/Idle/Syncing/Backoff/Error/Disabled states.
pub fn evaluate_sync_health(report: &SyncHealthReport) -> DoctorCheck {
    let (mut healthy, mut idle, mut syncing, mut backoff, mut error, mut disabled) =
        (0usize, 0usize, 0usize, 0usize, 0usize, 0usize);
    let mut affected = Vec::new();

    for acct in &report.accounts {
        match acct.state {
            SyncHealthState::Healthy => healthy += 1,
            SyncHealthState::Idle => idle += 1,
            SyncHealthState::Syncing => syncing += 1,
            SyncHealthState::Backoff => {
                backoff += 1;
                let err_msg = acct.last_error.as_deref().unwrap_or("retrying");
                let wait = acct
                    .backoff_secs
                    .map(|s| format!(" (backoff {s}s)"))
                    .unwrap_or_default();
                affected.push(format!("{} [backoff{wait}: {err_msg}]", acct.email));
            }
            SyncHealthState::Error => {
                error += 1;
                let err_msg = acct.last_error.as_deref().unwrap_or("sync error");
                affected.push(format!("{} [error: {err_msg}]", acct.email));
            }
            SyncHealthState::Disabled => disabled += 1,
        }
    }

    let counts = format!(
        "healthy={healthy}, idle={idle}, syncing={syncing}, backoff={backoff}, error={error}, disabled={disabled}"
    );
    if error > 0 {
        return DoctorCheck::fail(
            "sync.health",
            "sync",
            format!("{error} account(s) in sync error state ({counts})"),
        )
        .detail(affected.join("; "))
        .hint("verify account credentials/network in Settings -> Accounts or run `plume sync --account <id>`");
    }
    if backoff > 0 {
        return DoctorCheck::warn(
            "sync.health",
            "sync",
            format!("{backoff} account(s) in sync backoff ({counts})"),
        )
        .detail(affected.join("; "))
        .hint("check network/IMAP reachability or retry via `plume sync --account <id>`");
    }
    DoctorCheck::pass(
        "sync.health",
        "sync",
        format!("all enabled accounts healthy ({counts})"),
    )
}

/// Evaluates `offline_queue.list` snapshot for pending/retrying/failed backlog.
pub fn evaluate_offline_queue(snapshot: &OfflineQueueSnapshot) -> DoctorCheck {
    if snapshot.total_count == 0 && snapshot.pending_count == 0 && snapshot.failed_count == 0 {
        return DoctorCheck::pass(
            "offline_queue.backlog",
            "offline_queue",
            "no pending or failed offline mutations",
        );
    }
    let samples: Vec<String> = snapshot
        .items
        .iter()
        .take(5)
        .map(|item| {
            let err = item
                .last_error
                .as_deref()
                .map(|e| format!(" ({e})"))
                .unwrap_or_default();
            format!("{} [{}]{}", item.kind.as_str(), item.status.as_str(), err)
        })
        .collect();

    let mut chk = DoctorCheck::warn(
        "offline_queue.backlog",
        "offline_queue",
        format!(
            "{} queued offline mutation(s): {} pending, {} failed",
            snapshot.total_count, snapshot.pending_count, snapshot.failed_count
        ),
    )
    .hint("open Settings -> Connection or retry pending mutations once sync connectivity recovers");
    if !samples.is_empty() {
        chk = chk.detail(samples.join("; "));
    }
    chk
}

/// Evaluates `storage.stats` breakdown and detects SQLite WAL bloat.
pub fn evaluate_storage_health(stats: &StorageBreakdown) -> DoctorCheck {
    let metrics = format!(
        "db={}, wal={}, attachments={}, ai_cache={}, total={}",
        format_bytes(stats.db_bytes),
        format_bytes(stats.wal_bytes),
        format_bytes(stats.cached_attachment_bytes),
        format_bytes(stats.ai_cache_bytes),
        format_bytes(stats.total_disk_bytes),
    );
    let wal_too_large = stats.wal_bytes > WAL_WARN_BYTES;
    let wal_exceeds_db = stats.wal_bytes > stats.db_bytes;
    if wal_too_large || wal_exceeds_db {
        let reason = match (wal_too_large, wal_exceeds_db) {
            (true, true) => "WAL exceeds 100 MiB and is larger than main DB",
            (true, false) => "WAL exceeds 100 MiB",
            _ => "WAL is larger than main DB",
        };
        return DoctorCheck::warn(
            "storage.sqlite_health",
            "storage",
            format!("SQLite WAL bloat detected ({reason})"),
        )
        .detail(metrics)
        .hint("run VACUUM / checkpoint or prune attachment & AI caches in Settings -> Privacy & Storage");
    }
    DoctorCheck::pass(
        "storage.sqlite_health",
        "storage",
        format!("SQLite storage healthy ({metrics})"),
    )
    .detail(format!("messages={}", stats.message_count))
}
