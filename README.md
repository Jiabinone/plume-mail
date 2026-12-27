# Plume

**超轻量原生 Rust 邮件引擎 + macOS 原生 SwiftUI 客户端 + AI Agent CLI**

Plume 融合了轻量常驻引擎（Actor-per-Account、SQLite WAL + FTS5 中文全文检索、双阶段幂等 Outbox、多协议与按账号独立代理、AI Agent `--json` CLI）与现代效率工作流（验证码智能提取一键复制、撤销发送、定时发送、稍后提醒 Snooze、待回复/跟进、远程追踪像素拦截、AI 摘要/翻译/待办提取、临时邮箱网关、macOS 菜单栏常驻与 Dock 未读角标）。

---

## 核心架构

- **Rust 常驻邮件引擎 (`crates/*`)**
  - `#![forbid(unsafe_code)]`，纯 `rustls` + 内嵌 SQLite WAL & FTS5 `trigram`（零 CGO、零 OpenSSL）
  - **协议支持**：IMAP/SMTP（隐式 TLS / STARTTLS / RFC 6154 `SPECIAL-USE` / Modified `UTF-7` 中文目录 / `IMAP IDLE`）、Google & Microsoft OAuth2 PKCE (`XOAUTH2`)、Gmail REST API v1、Microsoft Graph API v1.0、JMAP (RFC 8620/8621)
  - **按账号独立代理**：支持 `http://`、`socks5://`、`socks5h://`（远端 DNS 解析）
  - **双模通信**：本机 `Unix Domain Socket (0600)` NDJSON RPC/事件流 + 远程 `HTTP JSON-RPC + SSE`（常量时间 Bearer Token 鉴权）
  - **效率内核**：双阶段幂等 Outbox（Undo Send 撤回窗口 + Scheduled Send）、Snooze 定时唤醒、Follow-up 跟进提醒、高精度中英文 OTP 验证码提取、AES-256-GCM 凭据 Vault、OpenAI-compatible AI 插件、Cloudflare Email Worker 临时邮箱 Webhook
- **macOS 原生 SwiftUI 客户端 (`apple/`)**
  - 纯 Apple SDK（零第三方 Swift 依赖），macOS 15+ 原生三栏 `NavigationSplitView`、沙箱 `WKWebView` + `WKContentRuleList` 硬件级外链拦截、独立写信窗口、2.5 秒自动保存草稿、`⌘K` 命令面板、`MenuBarExtra` 菜单栏常驻与验证码快捷复制、Dock 未读红点、本地/远程双模无缝切换
  - **多国语言国际化（i18n）**：采用标准 Apple `.lproj/Localizable.strings` 架构，默认跟随 macOS 系统语言，首批内置 **简体中文** 与 **English**，支持在 **设置 → 通用（Settings → General）** 中免重启即时切换并与引擎配置同步，后续扩展其他语言只需新增对应 `.lproj` 目录

---

## 快速开始

### 1. 构建并运行 macOS 客户端（推荐，含内置 Demo 预览模式）

```bash
# 一键编译 Rust Release 引擎 + SwiftUI 原生客户端，打包 dist/Plume.app 并自动安装到 /Applications/Plume.app
bash scripts/build-macos-app.sh
# 常用参数：--no-install（仅打包到 dist/）、--install-dir <路径>、--open（完成后自动启动）

# 可选：首次创建 10 年期本地代码签名证书（固定 com.plume.mail 签名身份，避免重编重置系统权限）
bash scripts/create-local-signing-cert.sh
# 之后打包脚本会自动使用 "Plume Local Dev" 签名；也可用环境变量指定其他证书：
# PLUME_SIGN_IDENTITY="Apple Development: ..." bash scripts/build-macos-app.sh

# 方式 A：使用内置 Demo 数据立即体验全部界面与效率功能
PLUME_DEMO=1 open /Applications/Plume.app

# 方式 B：正式运行（在 设置 -> 账户 中添加真实邮箱）
open /Applications/Plume.app
```

### 2. CLI 与 AI Agent 使用

```bash
# 启动本机常驻 Daemon（支持 --demo 预览模式）
cargo run --release --bin plume -- daemon --mode both --listen 127.0.0.1:7878 --demo

# 任意命令支持 --json 结构化输出
plume --json status
plume --json list --smart unified_inbox --limit 20
plume --json search "验证码"
plume --json otp
plume --json send --account work --idempotency-key "req-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>
plume watch
```

安装标准 Agent Skill：

```bash
ln -sfn "$PWD/skills/plume" ~/.gemini/config/skills/plume
```

### 3. Docker 自托管（远程节点 + Mac 客户端远程连接）

```bash
cp .env.example .env
# 在 .env 中填入 PLUME_MASTER_KEY (openssl rand -base64 32)
docker compose up -d --build
```

随后在 `Plume.app` 的 **Settings → Connection** 中切换为 **Remote Self-Hosted Node**，填入节点地址与 Bearer Token 即可远程同步。

---

## 开发与验证

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
swift test --package-path apple
```

## 开源协议

[MIT License](LICENSE)
