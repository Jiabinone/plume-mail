import Foundation
import PlumeModels

/// Deterministic multi-account auth posture analyzer, provider error decoder,
/// zero-secret-leakage guard, and JSON prompt/parser engine for `ai.complete_text`.
public enum AccountHealthAiEngine: Sendable {
    private struct SecretRule: Sendable {
        let label: String
        let pattern: String
        let replacement: String
    }

    private static let secretRules: [SecretRule] = [
        SecretRule(
            label: "Authorization Header",
            pattern: #"(?i)authorization\s*:\s*(?:bearer|basic)\s+(?!\[REDACTED\])[A-Za-z0-9\-._~+/]+=*"#,
            replacement: "Authorization: [REDACTED]"
        ),
        SecretRule(
            label: "Bearer Token",
            pattern: #"(?i)\bbearer\s+(?!\[REDACTED\])[A-Za-z0-9\-._~+/]{8,}=*"#,
            replacement: "Bearer [REDACTED]"
        ),
        SecretRule(
            label: "Credential Parameter",
            pattern: #"(?i)\b(access_token|refresh_token|oauth_token|id_token|client_secret|app_password|api_key|x-api-key|password|passwd|pwd|secret)\s*([:=])\s*(?!\[REDACTED\])(?:\"[^\"]+\"|'[^']+'|[^\s,;\r\n\"']+)"#,
            replacement: "$1$2[REDACTED]"
        ),
        SecretRule(
            label: "IMAP/POP3 Auth Command",
            pattern: #"(?i)\b(PASS|LOGIN)\s+(?!\[REDACTED\])[^\s\r\n]+(?:\s+[^\s\r\n]+)?"#,
            replacement: "$1 [REDACTED]"
        ),
        SecretRule(label: "API Key (sk-*)", pattern: #"\bsk-[A-Za-z0-9\-_]{12,}\b"#, replacement: "[REDACTED]"),
        SecretRule(label: "GitHub Token", pattern: #"\b(?:ghp|gho|ghu|ghs|github_pat)_[A-Za-z0-9_]{12,}\b"#, replacement: "[REDACTED]"),
        SecretRule(label: "Google Token / Key", pattern: #"\b(?:AIza[A-Za-z0-9\-_]{16,}|ya29\.[A-Za-z0-9._\-]{12,})"#, replacement: "[REDACTED]"),
        SecretRule(label: "JWT Token", pattern: #"\beyJ[A-Za-z0-9\-_]{8,}\.[A-Za-z0-9\-_]{8,}\.[A-Za-z0-9\-_]{6,}\b"#, replacement: "[REDACTED]"),
        SecretRule(label: "App-Specific Password", pattern: #"(?<![A-Za-z0-9])[a-z]{4}-[a-z]{4}-[a-z]{4}-[a-z]{4}(?![A-Za-z0-9])"#, replacement: "[REDACTED]"),
        SecretRule(label: "Auth Code (授权码)", pattern: #"(授权码\s*[:=：]\s*)(?!\[REDACTED\])[A-Za-z0-9\-_]{6,}"#, replacement: "$1[REDACTED]"),
    ]

    // MARK: - Protocol & Provider Formatting

    public static func humanizedProtocolLabel(_ protocolType: AccountProtocol, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch protocolType {
        case .imapSmtp: return "IMAP / SMTP"
        case .gmailApi: return isZh ? "Gmail API (OAuth 2.0)" : "Gmail API (OAuth)"
        case .microsoftGraph: return "Microsoft Graph"
        case .jmap: return "JMAP"
        }
    }

    public static func resolvedProviderLabel(for account: AccountInfo, presets: [ProviderPreset], localeCode: String) -> String {
        if let preset = AccountOnboardingHelper.detectPreset(forEmail: account.email.address, in: presets) {
            return preset.localizedName(localeCode: localeCode)
        }
        let domain = emailDomain(account.email.address)
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch account.protocolType {
        case .gmailApi: return "Google Gmail"
        case .microsoftGraph: return "Microsoft 365 / Outlook"
        case .jmap: return domain.contains("fastmail") ? "Fastmail" : "JMAP Mail"
        case .imapSmtp:
            if domain.contains("gmail") || domain.contains("googlemail") { return "Google Gmail" }
            if domain.contains("outlook") || domain.contains("hotmail") || domain.contains("live.com") { return "Outlook.com" }
            if domain.contains("icloud") || domain.contains("me.com") || domain.contains("mac.com") { return "Apple iCloud" }
            if domain.contains("exmail.qq") { return isZh ? "腾讯企业邮" : "Tencent Exmail" }
            if domain.contains("qq.com") || domain.contains("foxmail.com") { return isZh ? "QQ 邮箱" : "QQ Mail" }
            if domain.contains("163.com") || domain.contains("126.com") { return isZh ? "网易邮箱" : "NetEase Mail" }
            if domain.contains("aliyun") { return isZh ? "阿里企业邮" : "Alibaba Mail" }
            return domain.isEmpty ? (isZh ? "自定义服务器" : "Custom Server") : domain
        }
    }

    private static func emailDomain(_ address: String) -> String {
        let lower = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let idx = lower.lastIndex(of: "@") else { return "" }
        return String(lower[lower.index(after: idx)...])
    }

    // MARK: - Secret & Credential Leak Guard

    public static func evaluateSecretGuard(in text: String) -> AccountSecretLeakGuardResult {
        guard !text.isEmpty else { return AccountSecretLeakGuardResult(detectedPatterns: []) }
        var detected: [String] = []
        let nsRange = NSRange(location: 0, length: (text as NSString).length)
        for rule in secretRules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: []) else { continue }
            if regex.firstMatch(in: text, options: [], range: nsRange) != nil {
                detected.append(rule.label)
            }
        }
        return AccountSecretLeakGuardResult(detectedPatterns: detected)
    }

    public static func redactSecrets(in text: String) -> String {
        guard !text.isEmpty else { return "" }
        var output = text
        for rule in secretRules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: []) else { continue }
            let nsRange = NSRange(location: 0, length: (output as NSString).length)
            output = regex.stringByReplacingMatches(in: output, options: [], range: nsRange, withTemplate: rule.replacement)
        }
        return output
    }

    // MARK: - Demo & Deterministic Multi-Account Audit

    public static func effectiveAccounts(_ accounts: [AccountInfo], isDemo: Bool, localeCode: String) -> [AccountInfo] {
        if !accounts.isEmpty { return accounts }
        guard isDemo else { return [] }
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let now = Int64(Date().timeIntervalSince1970)
        return [
            AccountInfo(
                id: "demo-work-gmail", displayName: isZh ? "工作邮箱 (Gmail)" : "Work Gmail",
                email: EmailAddress(name: "Alex Chen", address: "alex.chen@gmail.com"),
                color: .blue, protocolType: .gmailApi, enabled: true, proxy: "socks5://127.0.0.1:7890",
                signature: "Alex Chen\nPrincipal Engineer", state: .connected, unreadCount: 12,
                lastSyncTs: now - 120, lastError: nil
            ),
            AccountInfo(
                id: "demo-m365-corp", displayName: "Microsoft 365",
                email: EmailAddress(name: "Alex Chen", address: "alex@contoso.com"),
                color: .indigo, protocolType: .microsoftGraph, enabled: true, proxy: nil,
                signature: nil, state: .error, unreadCount: 5, lastSyncTs: now - 4200,
                lastError: "AADSTS65001: Consent required for Mail.ReadWrite / Mail.Send"
            ),
            AccountInfo(
                id: "demo-qq-personal", displayName: isZh ? "QQ 私人邮箱" : "QQ Personal",
                email: EmailAddress(name: "Alex", address: "28491032@qq.com"),
                color: .teal, protocolType: .imapSmtp, enabled: true, proxy: nil,
                signature: "Sent from Plume Mail", state: .reconnecting, unreadCount: 3, lastSyncTs: now - 960,
                lastError: "535 Error: authentication failed (授权码失效)"
            ),
        ]
    }

    public static func buildDeterministicAudit(
        accounts: [AccountInfo],
        presets: [ProviderPreset],
        localeCode: String,
        isDemo: Bool
    ) -> AccountHealthAuditReport {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let targetAccounts = effectiveAccounts(accounts, isDemo: isDemo, localeCode: localeCode)
        guard !targetAccounts.isEmpty else {
            return AccountHealthAuditReport(
                overallScore: 100, healthyCount: 0, attentionCount: 0, findings: [],
                executiveSummary: isZh
                    ? "尚未连接任何邮箱账号，添加账号后将自动生成多厂商认证巡检报告。"
                    : "No connected accounts yet. Add an account to run multi-provider authentication hygiene checks.",
                source: .localFallback
            )
        }

        var findings: [AccountHealthFinding] = []
        var score = 100
        for acct in targetAccounts {
            let finding = evaluateAccountFinding(acct, presets: presets, localeCode: localeCode)
            findings.append(finding)
            switch finding.severity {
            case .critical: score -= 24
            case .warning: score -= 14
            case .advisory: score -= 5
            case .healthy: break
            }
        }
        findings.sort {
            $0.severity != $1.severity
                ? $0.severity > $1.severity
                : $0.accountDisplayName.localizedCaseInsensitiveCompare($1.accountDisplayName) == .orderedAscending
        }

        let healthyCount = findings.filter { $0.severity == .healthy }.count
        let attentionCount = findings.count - healthyCount
        let criticalCount = findings.filter { $0.severity == .critical }.count
        let summary: String
        if attentionCount == 0 {
            summary = isZh
                ? "已巡检 \(findings.count) 个邮箱账号，OAuth / IMAP / Graph 认证与签名配置均处于健康状态。"
                : "Audited \(findings.count) connected account(s); all authentication, proxy, and signature checks are healthy."
        } else {
            summary = isZh
                ? "已巡检 \(findings.count) 个账号：\(healthyCount) 个健康，\(attentionCount) 个需关注（含 \(criticalCount) 个严重认证/同步异常）。建议优先处理高风险条目。"
                : "Audited \(findings.count) account(s): \(healthyCount) healthy, \(attentionCount) needing attention (\(criticalCount) critical). Address critical auth failures first."
        }

        return AccountHealthAuditReport(
            overallScore: max(15, min(100, score)), healthyCount: healthyCount,
            attentionCount: attentionCount, findings: findings, executiveSummary: summary, source: .localFallback
        )
    }

    private static func evaluateAccountFinding(_ acct: AccountInfo, presets: [ProviderPreset], localeCode: String) -> AccountHealthFinding {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let proto = humanizedProtocolLabel(acct.protocolType, localeCode: localeCode)
        let provider = resolvedProviderLabel(for: acct, presets: presets, localeCode: localeCode)
        let domain = emailDomain(acct.email.address)
        let cleanError = redactSecrets(in: acct.lastError ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        func make(_ sev: AccountHealthRiskSeverity, _ title: String, _ summary: String, _ steps: [String]) -> AccountHealthFinding {
            AccountHealthFinding(
                id: "finding-\(acct.id)", accountId: acct.id, accountDisplayName: acct.displayName,
                emailAddress: acct.email.address, providerLabel: provider, protocolBadge: proto,
                severity: sev, title: title, summary: summary, recommendedSteps: steps
            )
        }

        if acct.state == .error || !cleanError.isEmpty {
            let diag = buildDeterministicErrorDiagnosis(rawError: cleanError, account: acct, localeCode: localeCode)
            return make(acct.state == .error ? .critical : .warning, diag.errorCategory, diag.plainExplanation, diag.providerPortalSteps)
        }
        if !acct.enabled || acct.state == .disabled {
            return make(
                .warning,
                isZh ? "账号同步已停用" : "Account Sync Disabled",
                isZh ? "该账号当前处于停用状态，不会拉取新邮件或刷新 OAuth 凭据。" : "This account is disabled and will not sync messages or refresh auth tokens.",
                isZh ? ["在「设置 → 账号」中重新启用账号开关。", "启用后执行连接测试确认凭据未过期。"]
                    : ["Re-enable the account in Settings → Accounts.", "Run Connection Test afterwards to confirm tokens remain valid."]
            )
        }
        if acct.state == .reconnecting {
            return make(
                .warning,
                isZh ? "连接重连中" : "Reconnecting Session",
                isZh ? "当前连接正在退避重连，若配置了代理或防火墙，建议核查链路连通性。" : "Session is reconnecting; verify proxy reachability or port/TLS settings if persistent.",
                isZh ? ["检查账号代理设置与本地网络出口是否稳定。", "确认 IMAP/SMTP 端口与 TLS 模式匹配厂商最新要求。"]
                    : ["Verify configured proxy/VPN connectivity and DNS resolution.", "Confirm IMAP/SMTP port and TLS/STARTTLS settings match provider requirements."]
            )
        }
        if acct.protocolType == .imapSmtp && (domain.contains("gmail") || domain.contains("outlook") || domain.contains("office365")) {
            return make(
                .advisory,
                isZh ? "建议升级至现代 OAuth 认证" : "Legacy IMAP Posture Advisory",
                isZh ? "\(provider) 正在收紧密码 IMAP 访问，建议改用原生 OAuth2（Gmail API / Microsoft Graph）。"
                    : "\(provider) deprecates password IMAP; consider native OAuth2 (Gmail API / Microsoft Graph).",
                isZh ? ["若保留 IMAP，请确认已开启两步验证 (2FA) 与应用专用密码。", "优先通过 OAuth2 向导重新授权以防断连。"]
                    : ["Ensure 2FA + App-Specific Password is active if keeping IMAP.", "Prefer native OAuth2 onboarding to prevent basic-auth blocks."]
            )
        }
        if ComposeSignatureHelper.normalize(acct.signature) == nil {
            return make(
                .advisory,
                isZh ? "缺少发信签名档" : "Outbound Signature Missing",
                isZh ? "认证与传输状态正常，但尚未为该账号配置发信签名档。" : "Auth posture is healthy, though no outbound email signature is configured.",
                isZh ? ["在账号编辑页或「签名工作室」中配置标准签名档。"] : ["Configure an outbound signature in Edit Account or Signature Studio."]
            )
        }
        var steps = [isZh ? "认证协议 (\(proto)) 与当前连接状态运行稳定。" : "Authentication (\(proto)) and connection state look healthy."]
        if let proxy = acct.proxy, !proxy.isEmpty {
            steps.append(isZh ? "已启用代理路由 (\(proxy))，如遇超时请先核查代理节点。" : "Routed via custom proxy (\(proxy)); verify proxy uptime if timeouts occur.")
        }
        return make(
            .healthy,
            isZh ? "认证与配置健康" : "Auth & Configuration Healthy",
            isZh ? "\(provider) 账号认证配置规范，签名与连接状态均无异常。" : "\(provider) auth posture, protocol config, and signature hygiene pass all checks.",
            steps
        )
    }

    // MARK: - Live AI Audit Prompt & Parser

    public static func buildAuditPrompt(accounts: [AccountInfo], localeCode: String) -> String {
        let langName = AppLanguage.from(code: localeCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English"
        let rows = accounts.map { acct in
            let proto = humanizedProtocolLabel(acct.protocolType, localeCode: localeCode)
            let sig = ComposeSignatureHelper.normalize(acct.signature) == nil ? "missing" : "configured"
            let net = (acct.proxy?.isEmpty == false) ? "custom_proxy" : "direct"
            let err = redactSecrets(in: acct.lastError ?? "none")
            return "- account_id: \"\(acct.id)\" | name: \"\(acct.displayName)\" | email: \"\(acct.email.address)\" | protocol: \"\(proto)\" | enabled: \(acct.enabled) | state: \"\(acct.state.rawValue)\" | signature: \"\(sig)\" | network: \"\(net)\" | sanitized_last_error: \"\(err)\""
        }.joined(separator: "\n")

        return """
        You are Plume Mail's Multi-Provider Email Authentication & Posture Auditor.
        Analyze the sanitized account inventory below and return ONLY valid JSON in \(langName).
        Never mention passwords, tokens, or raw snake_case protocol keys (keep humanized labels like "IMAP / SMTP", "Gmail API (OAuth)", "Microsoft Graph", "JMAP").

        Accounts:
        \(rows)

        Schema:
        {"overall_score": 0, "executive_summary": "...", "findings": [{"account_id": "...", "severity": "healthy|advisory|warning|critical", "title": "...", "summary": "...", "recommended_steps": ["..."]}]}
        """
    }

    public static func parseAuditResponse(rawText: String, fallback: AccountHealthAuditReport) -> AccountHealthAuditReport {
        struct RawFinding: Decodable {
            let accountId: String?, severity: String?, title: String?, summary: String?, recommendedSteps: [String]?
            enum CodingKeys: String, CodingKey { case severity, title, summary; case accountId = "account_id"; case recommendedSteps = "recommended_steps" }
        }
        struct RawReport: Decodable {
            let overallScore: Int?, executiveSummary: String?, findings: [RawFinding]?
            enum CodingKeys: String, CodingKey { case findings; case overallScore = "overall_score"; case executiveSummary = "executive_summary" }
        }
        guard let data = extractJsonObjectData(from: rawText),
              let decoded = try? JSONDecoder().decode(RawReport.self, from: data) else { return fallback }

        let aiById = Dictionary(
            (decoded.findings ?? []).compactMap { f in (f.accountId?.isEmpty == false) ? (f.accountId!, f) : nil },
            uniquingKeysWith: { first, _ in first }
        )
        var merged = fallback.findings.map { base -> AccountHealthFinding in
            guard let ai = aiById[base.accountId] else { return base }
            let sev = ai.severity.flatMap { AccountHealthRiskSeverity(rawValue: $0.lowercased()) } ?? base.severity
            let steps = (ai.recommendedSteps ?? []).map { redactSecrets(in: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            return AccountHealthFinding(
                id: base.id, accountId: base.accountId, accountDisplayName: base.accountDisplayName,
                emailAddress: base.emailAddress, providerLabel: base.providerLabel, protocolBadge: base.protocolBadge,
                severity: sev, title: sanitizeField(ai.title, fallback: base.title),
                summary: sanitizeField(ai.summary, fallback: base.summary),
                recommendedSteps: steps.isEmpty ? base.recommendedSteps : steps
            )
        }
        if merged.isEmpty { merged = fallback.findings }
        merged.sort { $0.severity > $1.severity }
        let healthy = merged.filter { $0.severity == .healthy }.count
        return AccountHealthAuditReport(
            overallScore: max(0, min(100, decoded.overallScore ?? fallback.overallScore)),
            healthyCount: healthy, attentionCount: merged.count - healthy, findings: merged,
            executiveSummary: sanitizeField(decoded.executiveSummary, fallback: fallback.executiveSummary), source: .ai
        )
    }

    // MARK: - Error Code Bilingual Doctor

    public static func buildDeterministicErrorDiagnosis(rawError: String, account: AccountInfo?, localeCode: String) -> AccountErrorDiagnosis {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let safeError = redactSecrets(in: rawError).trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = safeError.lowercased()

        if lower.contains("aadsts65001") || lower.contains("aadsts") || lower.contains("admin consent") {
            return AccountErrorDiagnosis(
                errorCategory: isZh ? "Microsoft 365 租户管理员授权受限 (AADSTS65001)" : "Microsoft 365 Admin Consent Required (AADSTS65001)",
                plainExplanation: isZh
                    ? "企业 Entra ID 租户策略阻止个人直接同意 Mail.ReadWrite / Mail.Send，需 IT 管理员授予租户级同意。"
                    : "Your Microsoft Entra ID tenant restricts user consent for Mail.ReadWrite / Mail.Send scopes; an M365 admin must grant consent.",
                providerPortalSteps: isZh
                    ? ["联系 IT 在 Entra ID → Enterprise Applications 点击「Grant admin consent」。", "确认授权范围包含 Mail.ReadWrite、Mail.Send、offline_access。", "批准后在 Plume Mail 中重新登录 Microsoft Graph。"]
                    : ["Ask IT Admin to open Entra admin center → Enterprise Applications → Consent and permissions.", "Approve Mail.ReadWrite, Mail.Send, and offline_access.", "Re-run Microsoft Graph sign-in in Plume Mail."],
                recommendedPortsAndTls: "Microsoft Graph HTTPS 443 (OAuth 2.0 + PKCE)",
                confidenceNote: isZh ? "规则命中：Microsoft Entra ID AADSTS 错误码" : "High confidence: Entra ID AADSTS consent pattern",
                source: .localFallback
            )
        }
        if lower.contains("授权码") || lower.contains("qq") || lower.contains("163") || lower.contains("126")
            || lower.contains("unsafe login") || (account?.email.address.lowercased().contains("qq.com") == true && lower.contains("535")) {
            return AccountErrorDiagnosis(
                errorCategory: isZh ? "QQ / 163 邮箱 IMAP 授权码失效或未开启服务" : "QQ / NetEase 163 IMAP Authorization Code Invalid",
                plainExplanation: isZh
                    ? "QQ/163/126 禁止客户端直接使用网页登录密码，必须开启 IMAP 服务并使用 16 位「授权码」（改密后旧授权码会作废）。"
                    : "QQ/163/126 block web login passwords on IMAP/SMTP; enable POP3/IMAP in webmail and use a 16-character Authorization Code (授权码).",
                providerPortalSteps: isZh
                    ? ["登录网页邮箱 → 设置 → 账户，确认「IMAP/SMTP 服务」已开启。", "点击「生成授权码」完成验证并复制新授权码。", "在 Plume Mail 编辑账号中更新「密码 / 授权码」并点击测试。"]
                    : ["Open QQ/163 webmail → Settings → Account → ensure IMAP/SMTP Service is ON.", "Generate a fresh 16-character Authorization Code (授权码).", "Paste the Authorization Code into Plume Mail → Edit Account."],
                recommendedPortsAndTls: "IMAP: 993 (SSL/TLS) · SMTP: 465 (SSL/TLS)",
                confidenceNote: isZh ? "规则命中：QQ/163 535 授权码特征" : "High confidence: QQ/163 authorization code failure",
                source: .localFallback
            )
        }
        if lower.contains("xoauth2") || lower.contains("invalid_grant") || lower.contains("token expired") || lower.contains("token has been expired") || lower.contains("401") {
            return AccountErrorDiagnosis(
                errorCategory: isZh ? "OAuth2 / XOAUTH2 访问令牌已过期或被撤销" : "OAuth2 / XOAUTH2 Token Expired or Revoked",
                plainExplanation: isZh
                    ? "Refresh Token 已失效（常见于改密或撤销授权），需要重新完成一次 OAuth2 浏览器授权。"
                    : "The OAuth refresh token was revoked or expired; re-authenticating via browser restores sync.",
                providerPortalSteps: isZh
                    ? ["核对是否近期修改密码或在安全中心移除了 Plume Mail 授权。", "在编辑账号中重新完成 OAuth2 登录获取新令牌。", "若使用代理，确认 oauth2.googleapis.com / login.microsoftonline.com 可达。"]
                    : ["Check provider security activity for password resets or revoked app access.", "Re-authorize OAuth2 in Edit Account.", "Verify token endpoints are reachable through any configured proxy."],
                recommendedPortsAndTls: "OAuth2 HTTPS 443 · IMAP XOAUTH2 993 (TLS)",
                confidenceNote: isZh ? "规则命中：XOAUTH2 / invalid_grant 令牌失效" : "High confidence: OAuth2 token revocation/expiry",
                source: .localFallback
            )
        }
        if lower.contains("starttls") || lower.contains("wrong version number") || lower.contains("handshake") || lower.contains("587") || lower.contains("465") || lower.contains("tls") || lower.contains("ssl") {
            return AccountErrorDiagnosis(
                errorCategory: isZh ? "TLS / STARTTLS 与端口模式冲突" : "TLS / STARTTLS Port Mode Mismatch",
                plainExplanation: isZh
                    ? "服务器端口与加密模式冲突（993/465 需隐式 TLS；143/587 需 STARTTLS 升级）。"
                    : "Encryption mode disagrees with port: 993/465 use implicit TLS; 143/587 require STARTTLS.",
                providerPortalSteps: isZh
                    ? ["IMAP 设为端口 993 + 开启「使用 TLS」。", "SMTP 用 465 时开启隐式 TLS；用 587 时关闭隐式 TLS 并改用 STARTTLS。", "企业网关自签证书报错时向 IT 确认 CA 信任链。"]
                    : ["Set IMAP to port 993 with implicit TLS ON.", "For SMTP: use port 465 (implicit TLS ON) or port 587 (STARTTLS, implicit TLS OFF).", "Verify corporate gateway CA certificates if using an internal relay."],
                recommendedPortsAndTls: "IMAP 993 (Implicit TLS) · SMTP 465 (Implicit TLS) or 587 (STARTTLS)",
                confidenceNote: isZh ? "规则命中：TLS 握手 / 端口模式特征" : "High confidence: TLS/STARTTLS handshake mismatch",
                source: .localFallback
            )
        }
        if lower.contains("timed out") || lower.contains("timeout") || lower.contains("socks") || lower.contains("proxy") || lower.contains("connection refused") || lower.contains("eof") {
            return AccountErrorDiagnosis(
                errorCategory: isZh ? "网络连接超时或代理隧道不可达" : "Network Timeout or Proxy Tunnel Unreachable",
                plainExplanation: isZh
                    ? "建连或代理转发超时，常见于本地 SOCKS5/HTTP 代理未监听、防火墙拦截 993/465 或 DNS 解析失败。"
                    : "Dialing timed out—often caused by an inactive SOCKS5/HTTP proxy, blocked 993/465 ports, or DNS drops.",
                providerPortalSteps: isZh
                    ? ["确认代理地址（如 socks5://127.0.0.1:7890）正在监听。", "临时切换直连或更换节点后点击「连接测试」对比。", "确认防火墙/VPN 未拦截出站 TCP 993 / 465 / 587。"]
                    : ["Verify the configured SOCKS5/HTTP proxy endpoint is running.", "Compare direct vs. proxy connectivity in Edit Account → Connection Test.", "Confirm firewall/VPN allows outbound TCP 993, 465, and 587."],
                recommendedPortsAndTls: "Verify SOCKS5/HTTP proxy or outbound TCP 443 / 993 / 465",
                confidenceNote: isZh ? "规则命中：网络超时 / 代理 EOF 特征" : "High confidence: proxy/network timeout pattern",
                source: .localFallback
            )
        }
        if lower.contains("authenticationfailed") || lower.contains("535") || lower.contains("invalid credentials") || lower.contains("auth") || lower.contains("login") {
            return AccountErrorDiagnosis(
                errorCategory: isZh ? "账号凭据或应用专用密码被拒绝 (AUTHENTICATIONFAILED)" : "Credentials / App Password Rejected (AUTHENTICATIONFAILED)",
                plainExplanation: isZh
                    ? "服务器拒绝当前用户名或密码。开启两步验证 (2FA) 后，Gmail / iCloud IMAP 必须填写「应用专用密码」。"
                    : "Server rejected username/password. With 2FA enabled on Gmail/iCloud IMAP, an App-Specific Password is required.",
                providerPortalSteps: isZh
                    ? ["确认完整邮箱地址已作为 IMAP/SMTP 用户名。", "前往厂商账户安全中心生成新的 16 位应用专用密码。", "在「设置 → 账号 → 编辑」中更新凭据并重新测试。"]
                    : ["Confirm full email address is used as IMAP/SMTP username.", "Generate a fresh 16-char App-Specific Password in provider security settings.", "Update the credential in Settings → Accounts → Edit and re-test."],
                recommendedPortsAndTls: "IMAP 993 (TLS) · SMTP 465 (TLS) or 587 (STARTTLS)",
                confidenceNote: isZh ? "规则命中：IMAP/SMTP 认证拒绝" : "High confidence: IMAP/SMTP authentication failure",
                source: .localFallback
            )
        }
        return AccountErrorDiagnosis(
            errorCategory: isZh ? "通用协议连接与认证异常" : "General Protocol & Auth Diagnostic",
            plainExplanation: safeError.isEmpty
                ? (isZh ? "尚未输入报错文本，可点击上方报错芯片演练或粘贴原始日志。" : "Paste a provider error log or pick a preset above to decode the root cause.")
                : (isZh ? "已脱敏分析报错片段，请核对用户名、OAuth 状态与端口/TLS 参数。" : "Analyzed sanitized error snippet; verify username format, token freshness, and port/TLS."),
            providerPortalSteps: isZh
                ? ["核对邮箱地址、主机名与端口（IMAP 993 / SMTP 465 或 587）。", "确认是否需要应用专用密码或 OAuth 重新授权。", "开启实时 AI 后点击「AI 解码报错」获取深度指引。"]
                : ["Verify server host, full email username, and port/TLS pairing.", "Check whether 2FA requires an App-Specific Password or OAuth re-consent.", "Enable Live AI in Settings for contextual decoding of custom errors."],
            recommendedPortsAndTls: "IMAP 993 (TLS) · SMTP 465 (TLS) / 587 (STARTTLS) · Graph/JMAP HTTPS 443",
            confidenceNote: isZh ? "通用确定性诊断" : "General deterministic checklist",
            source: .localFallback
        )
    }

    public static func buildErrorDiagnosisPrompt(rawError: String, account: AccountInfo?, localeCode: String) -> String {
        let langName = AppLanguage.from(code: localeCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English"
        let scrubbedError = redactSecrets(in: rawError)
        let acctCtx = account.map {
            "Account: \($0.displayName) <\($0.email.address)> · Protocol: \(humanizedProtocolLabel($0.protocolType, localeCode: localeCode)) · Proxy: \($0.proxy ?? "none")"
        } ?? "Account: Generic / Unspecified"
        return """
        You are Plume Mail's Multi-Provider Email Auth Troubleshooter.
        Decode the sanitized error below and reply with ONLY valid JSON in \(langName). Never echo secrets.
        \(acctCtx)
        Sanitized Error Log: \(scrubbedError)
        Schema: {"error_category": "...", "plain_explanation": "...", "provider_portal_steps": ["..."], "recommended_ports_and_tls": "...", "confidence_note": "..."}
        """
    }

    public static func parseErrorDiagnosisResponse(rawText: String, fallback: AccountErrorDiagnosis) -> AccountErrorDiagnosis {
        struct RawDiag: Decodable {
            let errorCategory: String?, plainExplanation: String?, providerPortalSteps: [String]?, recommendedPortsAndTls: String?, confidenceNote: String?
            enum CodingKeys: String, CodingKey {
                case errorCategory = "error_category", plainExplanation = "plain_explanation"
                case providerPortalSteps = "provider_portal_steps", recommendedPortsAndTls = "recommended_ports_and_tls", confidenceNote = "confidence_note"
            }
        }
        guard let data = extractJsonObjectData(from: rawText),
              let decoded = try? JSONDecoder().decode(RawDiag.self, from: data) else { return fallback }
        let steps = (decoded.providerPortalSteps ?? []).map { redactSecrets(in: $0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return AccountErrorDiagnosis(
            errorCategory: sanitizeField(decoded.errorCategory, fallback: fallback.errorCategory),
            plainExplanation: sanitizeField(decoded.plainExplanation, fallback: fallback.plainExplanation),
            providerPortalSteps: steps.isEmpty ? fallback.providerPortalSteps : steps,
            recommendedPortsAndTls: sanitizeField(decoded.recommendedPortsAndTls, fallback: fallback.recommendedPortsAndTls),
            confidenceNote: sanitizeField(decoded.confidenceNote, fallback: fallback.confidenceNote),
            source: .ai
        )
    }

    // MARK: - Zero-Secret IT Escalation Ticket Builder

    public static func buildDeterministicItTicket(
        report: AccountHealthAuditReport,
        diagnosis: AccountErrorDiagnosis?,
        targetLanguage: AccountItTicketLanguage,
        localeCode: String
    ) -> AccountItEscalationDraft {
        let flagged = report.findings.filter { $0.severity != .healthy }
        let primary = flagged.first ?? report.findings.first
        let acctEmail = primary?.emailAddress ?? "user@example.com"
        let proto = primary?.protocolBadge ?? "IMAP / SMTP"
        let title = redactSecrets(in: diagnosis?.errorCategory ?? primary?.title ?? "Email Authentication Failure")
        let detail = redactSecrets(in: diagnosis?.plainExplanation ?? primary?.summary ?? report.executiveSummary)
        let ports = redactSecrets(in: diagnosis?.recommendedPortsAndTls ?? "IMAP 993 (TLS) / SMTP 465 (TLS) / Graph 443")

        let lines = (flagged.isEmpty ? report.findings : flagged).prefix(5).map {
            "- \($0.accountDisplayName) <\($0.emailAddress)> | \($0.providerLabel) | \($0.protocolBadge) | \($0.severity.rawValue.uppercased()): \(redactSecrets(in: $0.title))"
        }.joined(separator: "\n")
        let table = lines.isEmpty ? "- \(acctEmail) | \(proto) | \(title)" : lines

        let (sub, body) = localizedTicketTemplate(
            language: targetLanguage, accountEmail: acctEmail, protocolLabel: proto,
            issueTitle: title, issueSummary: detail, portSpec: ports, redactedTable: table
        )
        let cleanSub = redactSecrets(in: sub)
        let cleanBody = redactSecrets(in: body)
        let cleanTable = redactSecrets(in: table)
        return AccountItEscalationDraft(
            language: targetLanguage, subject: cleanSub, body: cleanBody, redactedSummaryTable: cleanTable,
            secretGuard: evaluateSecretGuard(in: "\(cleanSub)\n\(cleanBody)\n\(cleanTable)"), source: .localFallback
        )
    }

    public static func buildItTicketPrompt(
        report: AccountHealthAuditReport,
        diagnosis: AccountErrorDiagnosis?,
        targetLanguage: AccountItTicketLanguage,
        localeCode: String
    ) -> String {
        let flagged = report.findings.filter { $0.severity != .healthy }
        let items = (flagged.isEmpty ? report.findings : flagged).prefix(5).map {
            "- \($0.accountDisplayName) <\($0.emailAddress)> | \($0.providerLabel) | \($0.protocolBadge) | \($0.severity.rawValue): \(redactSecrets(in: $0.title)) — \(redactSecrets(in: $0.summary))"
        }.joined(separator: "\n")
        let diagBlock = diagnosis.map {
            "Error: \(redactSecrets(in: $0.errorCategory)) | Detail: \(redactSecrets(in: $0.plainExplanation)) | Ports: \(redactSecrets(in: $0.recommendedPortsAndTls))"
        } ?? "Use audit findings above."

        return """
        Draft a zero-secret-leakage IT / Mail Admin escalation ticket in \(targetLanguage.nativeDisplayName) (\(targetLanguage.rawValue)).
        NEVER include passwords, tokens, cookies, API keys, or raw snake_case protocol keys.
        Audit Score: \(report.overallScore)/100 | Summary: \(redactSecrets(in: report.executiveSummary))
        Accounts:
        \(items)
        \(diagBlock)
        Return ONLY valid JSON: {"subject": "...", "body": "...", "redacted_summary_table": "..."}
        """
    }

    public static func parseItTicketResponse(rawText: String, fallback: AccountItEscalationDraft) -> AccountItEscalationDraft {
        struct RawTicket: Decodable {
            let subject: String?, body: String?, redactedSummaryTable: String?
            enum CodingKeys: String, CodingKey { case subject, body; case redactedSummaryTable = "redacted_summary_table" }
        }
        guard let data = extractJsonObjectData(from: rawText),
              let decoded = try? JSONDecoder().decode(RawTicket.self, from: data) else { return fallback }
        let sub = sanitizeField(decoded.subject, fallback: fallback.subject)
        let body = sanitizeField(decoded.body, fallback: fallback.body)
        let table = sanitizeField(decoded.redactedSummaryTable, fallback: fallback.redactedSummaryTable)
        return AccountItEscalationDraft(
            language: fallback.language, subject: sub, body: body, redactedSummaryTable: table,
            secretGuard: evaluateSecretGuard(in: "\(sub)\n\(body)\n\(table)"), source: .ai
        )
    }

    // MARK: - Helpers

    private static func localizedTicketTemplate(
        language: AccountItTicketLanguage, accountEmail: String, protocolLabel: String,
        issueTitle: String, issueSummary: String, portSpec: String, redactedTable: String
    ) -> (subject: String, body: String) {
        switch language {
        case .en:
            return (
                "[IT Support] Mail Auth & Connectivity Assistance: \(accountEmail) (\(issueTitle))",
                "Hello IT / Mail Admin Team,\n\nI am encountering an authentication/connectivity issue in Plume Mail and need assistance checking server or tenant permissions.\n\nAccount: \(accountEmail)\nProtocol: \(protocolLabel)\nIssue: \(issueTitle)\nDetails (redacted): \(issueSummary)\nPorts / TLS: \(portSpec)\n\nSanitized Diagnostics:\n\(redactedTable)\n\nPlease check OAuth consent, IMAP/SMTP policy, or firewall rules for this account. No passwords or tokens are included.\n\nThank you,"
            )
        case .zhHans:
            return (
                "[IT 支持] 邮箱认证与连接排障请求：\(accountEmail)（\(issueTitle)）",
                "您好 IT / 邮件管理员团队：\n\n我在 Plume Mail 中遇到邮箱认证/连接异常，请协助核查服务端或租户权限策略。\n\n受影响账号：\(accountEmail)\n接入协议：\(protocolLabel)\n问题归类：\(issueTitle)\n现象说明（已脱敏）：\(issueSummary)\n标准端口与加密：\(portSpec)\n\n脱敏诊断摘要：\n\(redactedTable)\n\n烦请协助确认 OAuth 租户授权、IMAP/SMTP 策略或防火墙规则。本工单已脱敏，不含任何密码或令牌。\n\n感谢支持！"
            )
        case .ja:
            return (
                "[ITサポート] メール認証・接続トラブル調査のお願い: \(accountEmail) (\(issueTitle))",
                "IT・メール管理者ご担当者様\n\nPlume Mail で認証・接続エラーが発生しており、サーバーまたはテナント権限の確認をお願いいたします。\n\n対象アカウント: \(accountEmail)\nプロトコル: \(protocolLabel)\n事象: \(issueTitle)\n詳細（マスク済み）: \(issueSummary)\n推奨ポート / TLS: \(portSpec)\n\n診断サマリー:\n\(redactedTable)\n\nOAuth 同意、IMAP/SMTP ポリシー、ファイアウォール設定をご確認ください。パスワードやトークンは含まれていません。\n\nよろしくお願いいたします。"
            )
        case .ko:
            return (
                "[IT 지원] 메일 인증 및 연결 오류 점검 요청: \(accountEmail) (\(issueTitle))",
                "IT / 메일 관리자님께,\n\nPlume Mail에서 메일 인증 및 연결 오류가 발생하여 서버 또는 테넌트 권한 확인을 요청드립니다.\n\n대상 계정: \(accountEmail)\n프로토콜: \(protocolLabel)\n문제 유형: \(issueTitle)\n세부 내용(마스킹됨): \(issueSummary)\n권장 포트 / TLS: \(portSpec)\n\n계정 진단 요약:\n\(redactedTable)\n\nOAuth 동의, IMAP/SMTP 정책 및 방화벽 규칙을 확인해 주시기 바랍니다. 비밀번호나 토큰은 포함되어 있지 않습니다.\n\n감사합니다."
            )
        case .fr:
            return (
                "[Support IT] Assistance authentification messagerie : \(accountEmail) (\(issueTitle))",
                "Bonjour l'équipe IT / Messagerie,\n\nJe rencontre une erreur d'authentification dans Plume Mail et sollicite votre aide pour vérifier les permissions serveur.\n\nCompte : \(accountEmail)\nProtocole : \(protocolLabel)\nAnomalie : \(issueTitle)\nDétails (masqués) : \(issueSummary)\nPorts / TLS : \(portSpec)\n\nRésumé anonymisé :\n\(redactedTable)\n\nMerci de vérifier le consentement OAuth, la politique IMAP/SMTP ou le pare-feu. Aucun mot de passe ni jeton n'est inclus.\n\nMerci d'avance,"
            )
        case .de:
            return (
                "[IT-Support] Mail-Authentifizierung & Verbindungshilfe: \(accountEmail) (\(issueTitle))",
                "Hallo IT- / Mail-Team,\n\nin Plume Mail tritt ein Authentifizierungsfehler auf. Bitte prüfen Sie die Server- oder Mandantenberechtigungen.\n\nKonto: \(accountEmail)\nProtokoll: \(protocolLabel)\nProblem: \(issueTitle)\nDetails (bereinigt): \(issueSummary)\nPorts / TLS: \(portSpec)\n\nDiagnoseübersicht:\n\(redactedTable)\n\nBitte prüfen Sie OAuth-Zustimmung, IMAP/SMTP-Richtlinien oder Firewall-Regeln. Keine Passwörter oder Token enthalten.\n\nVielen Dank,"
            )
        case .es:
            return (
                "[Soporte TI] Asistencia de autenticación de correo: \(accountEmail) (\(issueTitle))",
                "Hola equipo de TI / Correo:\n\nTengo un error de autenticación en Plume Mail y agradecería revisar los permisos del servidor o inquilino.\n\nCuenta: \(accountEmail)\nProtocolo: \(protocolLabel)\nIncidencia: \(issueTitle)\nDetalles (redactados): \(issueSummary)\nPuertos / TLS: \(portSpec)\n\nResumen redactado:\n\(redactedTable)\n\nPor favor verifiquen el consentimiento OAuth, políticas IMAP/SMTP o firewall. No se incluyen contraseñas ni tokens.\n\nMuchas gracias,"
            )
        }
    }

    private static func sanitizeField(_ raw: String?, fallback: String) -> String {
        guard let raw else { return fallback }
        let clean = redactSecrets(in: raw).trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? fallback : clean
    }

    private static func extractJsonObjectData(from raw: String) -> Data? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNl = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else { return nil }
        return String(text[start...end]).data(using: .utf8)
    }
}
