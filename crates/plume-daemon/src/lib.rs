pub mod demo;
pub mod rpc;
pub mod scheduler;
pub mod server;

use plume_core::{SecretValue, Vault};
use plume_protocol::DaemonEvent;
use plume_store::Store;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Instant;
use tokio::sync::{broadcast, watch};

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

pub struct DaemonState {
    pub config: DaemonConfig,
    pub store: Store,
    pub vault: Vault,
    pub uploads_dir: PathBuf,
    pub events_tx: broadcast::Sender<DaemonEvent>,
    pub shutdown_tx: watch::Sender<bool>,
    pub started_at: Instant,
    pub api_token: Option<SecretValue>,
    pub webhook_secret: Option<SecretValue>,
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

pub async fn run_daemon(
    config: DaemonConfig,
) -> Result<(), Box<dyn std::error::Error + Send + Sync>> {
    std::fs::create_dir_all(&config.home_dir)?;
    let uploads_dir = config.home_dir.join("uploads");
    std::fs::create_dir_all(&uploads_dir)?;

    let db_path = if config.demo_mode {
        config.home_dir.join("plume-demo.db")
    } else {
        config.home_dir.join("plume.db")
    };
    let store = Store::open(&db_path)?;
    let vault = Vault::open_in_dir(&config.home_dir)?;

    if config.demo_mode {
        demo::seed_demo_data(&store).await?;
    }

    let (events_tx, _) = broadcast::channel(512);
    let (shutdown_tx, _) = watch::channel(false);

    let state = Arc::new(DaemonState {
        api_token: config.api_token.clone(),
        webhook_secret: config.webhook_secret.clone(),
        config: config.clone(),
        store,
        vault,
        uploads_dir,
        events_tx,
        shutdown_tx: shutdown_tx.clone(),
        started_at: Instant::now(),
    });

    scheduler::spawn_scheduler(Arc::clone(&state));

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

    for h in handles {
        let _ = h.await;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use plume_protocol::{RpcRequest, RpcResponse};
    use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

    #[tokio::test]
    async fn end_to_end_demo_daemon_socket_and_rpc() {
        let short = &uuid::Uuid::new_v4().simple().to_string()[..8];
        let dir = PathBuf::from(format!("/tmp/plume-dt-{short}"));
        let sock = dir.join("p.sock");
        let cfg = DaemonConfig {
            home_dir: dir.clone(),
            mode: ServeMode::Socket,
            socket_path: Some(sock.clone()),
            http_listen: None,
            api_token: None,
            webhook_secret: None,
            demo_mode: true,
        };

        let handle = tokio::spawn(async move {
            let _ = run_daemon(cfg).await;
        });

        // Wait briefly for socket creation
        for _ in 0..40 {
            if sock.exists() {
                break;
            }
            tokio::time::sleep(std::time::Duration::from_millis(25)).await;
        }
        assert!(sock.exists(), "socket should exist");

        let stream = tokio::net::UnixStream::connect(&sock).await.unwrap();
        let (r, mut w) = stream.into_split();
        let mut lines = BufReader::new(r).lines();

        // 1. status
        let req = RpcRequest::new("status", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req).unwrap()).as_bytes())
            .await
            .unwrap();
        let line = lines.next_line().await.unwrap().unwrap();
        let resp: RpcResponse = serde_json::from_str(&line).unwrap();
        assert!(resp.error.is_none());
        let st = resp.result.unwrap();
        assert_eq!(st["demo_mode"], true);
        assert_eq!(st["account_count"], 3);

        // 2. otp.list
        let req2 = RpcRequest::new("otp.list", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req2).unwrap()).as_bytes())
            .await
            .unwrap();
        let line2 = lines.next_line().await.unwrap().unwrap();
        let resp2: RpcResponse = serde_json::from_str(&line2).unwrap();
        let otps = resp2.result.unwrap();
        assert!(otps.as_array().unwrap().len() >= 3);

        // 3. shutdown
        let req3 = RpcRequest::new("shutdown", serde_json::json!({}));
        w.write_all(format!("{}\n", serde_json::to_string(&req3).unwrap()).as_bytes())
            .await
            .unwrap();
        let _ = lines.next_line().await;

        let _ = tokio::time::timeout(std::time::Duration::from_secs(3), handle).await;
        let _ = std::fs::remove_dir_all(&dir);
    }
}
