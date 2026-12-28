# Security Policy

## Security Architecture

Plume is built around strict defense-in-depth invariants for email credentials, message rendering, and AI agent access:

- **Memory Safety**: `#![forbid(unsafe_code)]` is enforced across the entire Rust workspace (`crates/*`), using pure-Rust TLS (`rustls`) and bundled SQLite.
- **Encrypted Credential Vault**: Passwords, App Passwords, and OAuth2 tokens are encrypted at rest with AES-256-GCM inside `plume-daemon` (`0600` file permissions).
- **Zero Credential Exposure to CLI & AI Agents**: The `plume` CLI and AI agent integrations never read credential files directly; they communicate only via `0600` Unix Domain Socket or constant-time Bearer Token HTTP RPC.
- **Dual-Layer Tracker & Script Blocking**: HTML emails are sanitized server-side with `ammonia` (rewriting remote `http(s)` images and CSS `url(...)`) and rendered in a sandboxed `WKWebView` with `WKContentRuleList` blocking external subresources and JavaScript disabled by default.

## Supported Versions

Security fixes are applied to the latest `main` branch and latest tagged release.

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for suspected security vulnerabilities.

Instead, report vulnerabilities privately through GitHub Security Advisories:

- https://github.com/Jiabinone/plume-mail/security/advisories/new

Include reproduction steps, affected component (`plume-daemon`, `plume-cli`, `Plume.app`, etc.), and potential impact. We aim to acknowledge reports within 72 hours.
