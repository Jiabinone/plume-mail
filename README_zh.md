<div align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="Plume App Icon" />
  <h1>Plume</h1>
  <p>
    <strong>超轻量原生 macOS 邮件客户端（SwiftUI + Rust 常驻引擎）· 多协议同步 · 验证码自动提取复制 · 按账号独立代理 · 离线双语翻译 · Docker 自托管 · AI Agent CLI</strong>
  </p>
  <p>
    <a href="README.md">English</a> · <strong>简体中文</strong>
  </p>
  <p>
    <a href="https://github.com/Jiabinone/plume-mail/actions/workflows/ci.yml">
      <img src="https://github.com/Jiabinone/plume-mail/actions/workflows/ci.yml/badge.svg" alt="CI" />
    </a>
    <a href="https://github.com/Jiabinone/plume-mail/releases">
      <img src="https://img.shields.io/github/v/release/Jiabinone/plume-mail?include_prereleases&amp;label=release" alt="Release" />
    </a>
    <img src="https://img.shields.io/badge/platform-macOS%2015%2B-0071E3?logo=apple&amp;logoColor=white" alt="macOS 15+" />
    <img src="https://img.shields.io/badge/Rust-2024%20%7C%20forbid(unsafe)-DEA584?logo=rust&amp;logoColor=white" alt="Rust" />
    <img src="https://img.shields.io/badge/UI-SwiftUI%20(零第三方依赖)-F05138?logo=swift&amp;logoColor=white" alt="SwiftUI" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/license-MIT-22C55E" alt="MIT License" />
    </a>
  </p>
</div>

<p align="center">
  <img src="docs/assets/screenshot-zh.png" alt="Plume macOS 原生邮件客户端中文界面" width="100%" />
</p>

---

## 为什么选择 Plume？

Plume 致力于打造一款**替代 Electron 的 macOS 原生邮件客户端**：底层采用内存安全的 **Rust 常驻引擎**，前端采用**零第三方依赖的纯 SwiftUI 原生界面**，并内置 **AI Agent 友好的 `--json` CLI 与 Skill**。

| 能力维度 | **Plume** | 传统 Electron 邮件客户端 | 网页邮箱 |
| --- | --- | --- | --- |
| **原生体验与内存占用** | 纯 SwiftUI + Rust 引擎，极致轻量 | Chromium 内核占用高 | 依赖浏览器标签页 |
| **多协议同步** | IMAP/SMTP、Gmail API、Microsoft Graph、JMAP | 多为单一 IMAP | 仅限单一服务商 |
| **按账号独立代理** | 支持单账号配置 `http://`、`socks5://`、`socks5h://` | 全局或不支持 | 仅浏览器级代理 |
| **验证码自动提取** | 高精度中英文 OTP 识别 + 一键/自动复制 | 无或依赖插件 | 需手动翻找复制 |
| **离线双语对照翻译** | 接入 macOS 原生离线翻译框架，支持原文/译文/双语对照 | 仅云端 API | 仅云端 |
| **AI Agent 自动化** | 原生 `--json` CLI + `SKILL.md`，凭据零暴露 | 无 | 需抓 Cookie/OAuth |
| **Docker 自托管远程节点** | 远程 `HTTP JSON-RPC + SSE` + Mac 客户端无缝直连 | 仅本地 | 仅 SaaS |

---

## 核心特性

### macOS 原生 SwiftUI 客户端 (`apple/`)
- **纯 Apple SDK（零第三方 Swift 依赖）**，专为 macOS 15+ 打造。
- **原生三栏 `NavigationSplitView`** 与智能视图（*统一收件箱、待回复、跟进提醒、验证码、稍后提醒、已加星标、定时发送、草稿箱、已发送、临时邮箱*）。
- **键盘效率流**：`⌘K` 命令面板、`j`/`k` 快速切信、独立写信窗口与 2.5 秒草稿自动保存、`⌘R` 回复、`⌘E` 归档。
- **菜单栏常驻与 Dock 角标**：`MenuBarExtra` 随时查看未读邮件与最新验证码一键复制，Dock 实时同步未读数。
- **原生离线双语对照翻译**：集成 macOS 系统级离线翻译框架，支持原文 / 译文 / 双语对照阅读。
- **多国语言国际化（i18n）**：采用标准 Apple `.lproj/Localizable.strings` 架构，默认跟随 macOS 系统语言，首批内置 **简体中文** 与 **English**，可在 **设置 → 通用** 免重启即时切换。

### 超轻量 Rust 常驻引擎 (`crates/*`)
- 全工作区 **`#![forbid(unsafe_code)]`**，纯 `rustls` + 内嵌 SQLite WAL & FTS5 `trigram` 全文检索（零 CGO、零 OpenSSL，支持毫秒级中文子串搜索）。
- **Actor-per-Account 并发模型与多协议支持**：
  - **IMAP/SMTP**：隐式 TLS / STARTTLS、`IMAP IDLE` 实时推送、RFC 6154 `SPECIAL-USE`、Modified `UTF-7` 中文文件夹解码。
  - **OAuth2 PKCE (`XOAUTH2`)**：Google 与 Microsoft 安全授权。
  - **现代协议**：Gmail REST API v1、Microsoft Graph API v1.0、JMAP (RFC 8620/8621)。
- **本地/远程双模通信**：本机 `Unix Domain Socket (0600)` NDJSON RPC/事件流 + 远程 `HTTP JSON-RPC + SSE`（常量时间 Bearer Token 鉴权）。

### 效率工作流、隐私保护与国内/国际邮箱预设
- **验证码智能助手**：自动识别中英文验证码，支持一键复制、自动复制与系统通知快捷操作。
- **双阶段幂等 Outbox**：所有发信携带 `idempotency_key`，支持**撤销发送（Undo Send）**与**定时发送（Scheduled Send）**，重试绝不重复投递。
- **稍后提醒（Snooze）与待回复跟进（Follow-up）**：重要邮件到期自动唤醒，发出邮件自动追踪对方是否回复。
- **双层追踪像素拦截**：引擎层 `ammonia` HTML 清洗 + 客户端沙箱 `WKWebView` 与 `WKContentRuleList` 硬件级屏蔽外链图片、追踪像素与脚本。
- **临时邮箱网关**：内置 Cloudflare Email Worker Webhook（`deploy/cloudflare-worker/worker.js`），随时生成一次性别名收信与提码。
- **AI 助手**：支持 OpenAI 兼容接口进行邮件摘要、翻译与待办提取。
- **按账号独立代理 & 10+ 邮箱开箱预设**：内置 **Gmail / Google Workspace**、**Outlook / Microsoft 365**、**苹果邮箱 (iCloud)**、**Fastmail (JMAP/IMAP)**、**QQ / Foxmail 邮箱**、**腾讯企业邮箱**、**网易 163 / 126 邮箱**、**阿里企业邮箱**、**LINUX DO 邮箱** 与自定义服务器预设，国内邮箱直连、海外邮箱单独挂代理互不干扰。

---

## AI Agent 优先设计（`plume --json` 与 Agent Skill）

Plume 让 AI Agent（Claude Code、Gemini、OpenClaw、Codex 等）能够安全读写、检索邮件、提取验证码并代发邮件，同时**绝不接触你的邮箱密码或 OAuth 凭据**：

- **零凭据暴露**：密码与 Token 全部加密隔离在 `plume-daemon` 的 AES-256-GCM Vault（`0600`）中，Agent 仅通过 Socket/RPC 调用受控接口。
- **幂等发信与撤回窗口**：`plume send` 强制 `--idempotency-key` 并支持 `--undo-secs` 撤回保护，防止 Agent 重试导致重复发信。
- **结构化 JSON 与实时事件流**：全部命令支持 `--json`，`plume watch` 持续输出 NDJSON 实时事件。

```bash
# 查看状态与未读统计
plume --json status

# 查看智能视图、本地 FTS5 中文检索或远端检索、提取验证码
plume --json list --smart unified_inbox --limit 20
plume --json search "验证码"
plume --json otp

# 带幂等键与 5 秒撤销窗口的安全发信
plume --json send --account work --idempotency-key "req-2026-001" \
  --to bob@example.com --subject "Hello" --body "Hi!" --undo-secs 5
plume --json cancel-send <outbox_id>

# 监听实时邮件与验证码事件流（NDJSON）
plume watch
```

一键安装内置 Agent Skill（[`skills/plume/SKILL.md`](skills/plume/SKILL.md)）：

```bash
ln -sfn "$PWD/skills/plume" ~/.gemini/config/skills/plume
```

---

## 快速开始

### 1. 构建并运行 macOS 客户端（推荐，含内置 Demo 预览模式）

```bash
# 一键编译 Rust Release 引擎 + SwiftUI 原生客户端，打包 dist/Plume Mail.app 并自动安装到 /Applications/Plume Mail.app
bash scripts/build-macos-app.sh
# 常用参数：--no-install（仅打包到 dist/）、--install-dir <路径>、--open（完成后自动启动）

# 可选：首次创建 10 年期本地代码签名证书（固定 com.plume.mail 签名身份，避免重编重置系统权限）
bash scripts/create-local-signing-cert.sh

# 方式 A：使用内置 Demo 数据立即体验全部界面与效率功能
PLUME_DEMO=1 open "/Applications/Plume Mail.app"

# 方式 B：正式运行（在 设置 -> 账户 中添加真实邮箱）
open "/Applications/Plume Mail.app"
```

### 2. 独立运行 Daemon 与 CLI

```bash
# 启动本机常驻 Daemon（支持 --demo 预览模式）
cargo run --release --bin plume -- daemon --mode both --listen 127.0.0.1:7878 --demo
```

### 3. Docker 自托管（远程节点 + Mac 客户端远程连接）

```bash
cp .env.example .env
# 在 .env 中填入 PLUME_MASTER_KEY (openssl rand -base64 32)
docker compose up -d --build
```

随后在 `Plume Mail.app` 的 **设置 → 连接** 中切换为 **远程自托管节点**，填入节点地址与 Bearer Token 即可远程同步。

---

## 文档导航

- [架构设计](docs/architecture.md) — 引擎分层、安全不变量与双阶段 Outbox 状态机
- [邮箱服务商配置指南](docs/provider-setup.md) — 常见国内外邮箱的 IMAP/SMTP/JMAP/OAuth2 配置
- [AI Agent Skill 文档](skills/plume/SKILL.md) — Agent 安全护栏、CLI 命令与 HTTP JSON-RPC 示例
- [安全策略](SECURITY.md) — 安全模型与漏洞反馈通道
- [贡献指南](CONTRIBUTING.md) — 本地开发、新增多语言 `.lproj` 翻译与邮箱预设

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
