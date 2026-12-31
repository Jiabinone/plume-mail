use crate::commands::{CliArgs, McpClientTarget};
use crate::mcp::tools::DEFAULT_MAX_BODY_CHARS;
use serde_json::{Value, json};
use std::path::PathBuf;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct McpConfigOptions {
    pub executable: String,
    pub socket: Option<PathBuf>,
    pub url: Option<String>,
    pub token_file: Option<PathBuf>,
    pub allow_triage: bool,
    pub allow_send: bool,
    pub max_body_chars: usize,
}

impl McpConfigOptions {
    pub fn from_cli_args(
        args: &CliArgs,
        allow_triage: bool,
        allow_send: bool,
        max_body_chars: usize,
    ) -> Self {
        let executable = std::env::current_exe()
            .ok()
            .map(|p| p.display().to_string())
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| "plume".to_owned());
        Self {
            executable,
            socket: args.socket.clone(),
            url: args.url.clone(),
            token_file: args.token_file.clone(),
            allow_triage,
            allow_send,
            max_body_chars: max_body_chars.max(1),
        }
    }
}

pub fn build_mcp_args(opts: &McpConfigOptions) -> Vec<String> {
    let mut args = Vec::new();
    if let Some(url) = opts.url.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        args.push("--url".to_owned());
        args.push(url.to_owned());
        if let Some(tf) = &opts.token_file {
            args.push("--token-file".to_owned());
            args.push(tf.display().to_string());
        }
    } else if let Some(sock) = &opts.socket {
        args.push("--socket".to_owned());
        args.push(sock.display().to_string());
    }

    args.push("mcp".to_owned());

    if opts.allow_triage {
        args.push("--allow-triage".to_owned());
    }
    if opts.allow_send {
        args.push("--allow-send".to_owned());
    }
    if opts.max_body_chars != DEFAULT_MAX_BODY_CHARS {
        args.push("--max-body-chars".to_owned());
        args.push(opts.max_body_chars.to_string());
    }
    args
}

pub fn render_client_config(target: McpClientTarget, opts: &McpConfigOptions) -> Value {
    let args = build_mcp_args(opts);
    match target {
        McpClientTarget::Claude | McpClientTarget::Cursor => json!({
            "mcpServers": {
                "plume-mail": {
                    "command": opts.executable,
                    "args": args
                }
            }
        }),
        McpClientTarget::Generic => json!({
            "mcpServers": {
                "plume-mail": {
                    "type": "stdio",
                    "command": opts.executable,
                    "args": args
                }
            }
        }),
    }
}
