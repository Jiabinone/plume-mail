use clap::{Parser, Subcommand};
use plume_cli::{CliArgs, CliCommand};
use plume_core::SecretValue;
use plume_daemon::{DaemonConfig, ServeMode, default_plume_home};
use std::path::PathBuf;

#[derive(Debug, Parser)]
#[command(
    name = "plume",
    version,
    about = "Plume — Lightweight Rust mail daemon & CLI"
)]
struct RootCli {
    /// Output machine-readable JSON
    #[arg(long, global = true)]
    json: bool,

    /// Unix socket path (local mode)
    #[arg(long, global = true, env = "PLUME_SOCKET")]
    socket: Option<PathBuf>,

    /// Remote HTTP base URL (e.g. http://127.0.0.1:7878)
    #[arg(long, global = true, env = "PLUME_URL")]
    url: Option<String>,

    /// Bearer token file for remote HTTP mode
    #[arg(long, global = true, env = "PLUME_TOKEN_FILE")]
    token_file: Option<PathBuf>,

    #[command(subcommand)]
    command: RootCommand,
}

#[derive(Debug, Subcommand)]
enum RootCommand {
    /// Run the background mail daemon
    Daemon {
        /// Transport mode: socket | http | both
        #[arg(long, default_value = "socket", env = "PLUME_MODE")]
        mode: String,

        /// Home directory for database, vault, and socket
        #[arg(long, env = "PLUME_HOME")]
        home: Option<PathBuf>,

        /// HTTP listen address (used when mode is http or both)
        #[arg(long, default_value = "127.0.0.1:7878", env = "PLUME_LISTEN")]
        listen: String,

        /// Path to 0600 API bearer token file for HTTP mode
        #[arg(long, env = "PLUME_API_TOKEN_FILE")]
        api_token_file: Option<PathBuf>,

        /// Optional webhook secret for Temp Mail inbound endpoint
        #[arg(long, env = "PLUME_WEBHOOK_SECRET")]
        webhook_secret: Option<String>,

        /// Seed realistic sandbox demo accounts & messages for testing/preview
        #[arg(long)]
        demo: bool,
    },
    #[command(flatten)]
    Client(CliCommand),
}

#[tokio::main]
async fn main() {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info")),
        )
        .with_target(false)
        .init();

    let root = RootCli::parse();
    match root.command {
        RootCommand::Daemon {
            mode,
            home,
            listen,
            api_token_file,
            webhook_secret,
            demo,
        } => {
            let serve_mode = match mode.to_ascii_lowercase().as_str() {
                "socket" => ServeMode::Socket,
                "http" => ServeMode::Http,
                "both" => ServeMode::Both,
                other => {
                    eprintln!("invalid --mode '{other}' (expected socket, http, or both)");
                    std::process::exit(2);
                }
            };
            let home_dir = home.unwrap_or_else(default_plume_home);
            let socket_path = root.socket.unwrap_or_else(|| home_dir.join("plume.sock"));
            let api_token = api_token_file.and_then(|p| {
                std::fs::read_to_string(&p)
                    .ok()
                    .map(|s| SecretValue::new(s.trim()))
            });
            let cfg = DaemonConfig {
                home_dir,
                mode: serve_mode,
                socket_path: matches!(serve_mode, ServeMode::Socket | ServeMode::Both)
                    .then_some(socket_path),
                http_listen: matches!(serve_mode, ServeMode::Http | ServeMode::Both)
                    .then_some(listen),
                api_token,
                webhook_secret: webhook_secret.map(SecretValue::new),
                demo_mode: demo,
            };
            if let Err(e) = plume_daemon::run_daemon(cfg).await {
                eprintln!("daemon error: {e}");
                std::process::exit(1);
            }
        }
        RootCommand::Client(cmd) => {
            let args = CliArgs {
                json: root.json,
                socket: root.socket,
                url: root.url,
                token_file: root.token_file,
                command: cmd,
            };
            let code = plume_cli::run_cli(args).await;
            std::process::exit(code);
        }
    }
}
