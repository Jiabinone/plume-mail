import Foundation
import PlumeModels

/// Deterministic credential scrubber, multi-protocol timeline fault clusterer,
/// Fact-Guard validator, and cross-language escalation ticket builder.
public enum SyncActivityAiEngine: Sendable {
    private static let maxSampleChars = 320

    private static let urlCredRegex = try! NSRegularExpression(pattern: #"([A-Za-z][A-Za-z0-9+.\-]*://)([^/\s:@?#]+):([^/\s@?#]+)@"#)
    private static let authHeaderRegex = try! NSRegularExpression(pattern: #"(?i)\b(authorization)\s*([:=])\s*(?:bearer|basic|digest|token|xoauth2)?\s*(?:"[^"]*"|'[^']*'|[^\s,;\"')\]}]+)"#)
    private static let bearerRegex = try! NSRegularExpression(pattern: #"(?i)\b(bearer|xoauth2|basic)\s+(?!\[REDACTED\])[A-Za-z0-9._~+/=\-]{4,}"#)
    private static let jwtRegex = try! NSRegularExpression(pattern: #"\beyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{6,}\b"#)
    private static let prefixedSecretRegex = try! NSRegularExpression(pattern: #"\b(?:ya29\.[A-Za-z0-9._\-]{8,}|sk-[A-Za-z0-9._\-]{8,}|AIza[A-Za-z0-9._\-]{12,}|ghp_[A-Za-z0-9]{10,}|xox[baprs]-[A-Za-z0-9\-]{10,})\b"#)
    private static let kvSecretRegex = try! NSRegularExpression(pattern: #"(?i)(["']?(?:password|passwd|pwd|access_token|refresh_token|id_token|auth_token|client_secret|api_key|apikey|secret|cookie|set-cookie|session_id|x-api-key|token)["']?\s*[:=]\s*)(?!\[REDACTED\])(?:"[^"]*"|'[^']*'|[^\s,;\"')\]}&]+)"#)
    private static let statusCodeRegex = try! NSRegularExpression(pattern: #"\b(401|403|421|429|500|502|503|535|550)\b"#)
    private static let imapKeywordRegex = try! NSRegularExpression(pattern: #"\b(UIDVALIDITY|BADCREDENTIALS|AUTH_EXPIRED|RATE_LIMIT|ECONNRESET|ETIMEDOUT|TIMEOUT|EOF|TLS|SSL|DNS|NXDOMAIN|NO|BAD)\b"#)

    // MARK: - Privacy Scrubbing & Code Extraction

    /// Deterministically strips credentials, Bearer/XOAUTH2 headers, JWTs, OAuth tokens,
    /// API keys, and passwords before any text enters AI prompts or exported tickets.
    public static func sanitizeLogMessage(_ raw: String?) -> (sanitized: String, redactedCount: Int) {
        guard let raw, !raw.isEmpty else { return ("", 0) }
        let (collapsed, count) = scrubCredentialsPreservingWhitespace(raw, collapseWhitespace: true)
        if collapsed.count <= maxSampleChars {
            return (collapsed, count)
        }
        return (String(collapsed.prefix(maxSampleChars - 1)) + "…", count)
    }

    /// Strips credentials from multi-line narratives and escalation tickets without truncating length.
    public static func sanitizeFullText(_ raw: String) -> (sanitized: String, redactedCount: Int) {
        guard !raw.isEmpty else { return ("", 0) }
        return scrubCredentialsPreservingWhitespace(raw, collapseWhitespace: false)
    }

    private static func scrubCredentialsPreservingWhitespace(
        _ raw: String,
        collapseWhitespace: Bool
    ) -> (sanitized: String, redactedCount: Int) {
        var text: String
        if collapseWhitespace {
            text = raw.unicodeScalars.map { scalar -> String in
                CharacterSet.controlCharacters.contains(scalar) ? " " : String(scalar)
            }.joined()
        } else {
            text = raw
        }

        var count = 0
        (text, count) = replaceAndCount(urlCredRegex, in: text, template: "$1[REDACTED]@", count: count)
        (text, count) = replaceAndCount(authHeaderRegex, in: text, template: "$1$2 [REDACTED]", count: count)
        (text, count) = replaceAndCount(bearerRegex, in: text, template: "$1 [REDACTED]", count: count)
        (text, count) = replaceAndCount(jwtRegex, in: text, template: "[REDACTED]", count: count)
        (text, count) = replaceAndCount(prefixedSecretRegex, in: text, template: "[REDACTED]", count: count)
        (text, count) = replaceAndCount(kvSecretRegex, in: text, template: "$1[REDACTED]", count: count)

        if collapseWhitespace {
            let collapsed = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            return (collapsed, count)
        }
        return (text, count)
    }

    private static func replaceAndCount(
        _ regex: NSRegularExpression,
        in text: String,
        template: String,
        count: Int
    ) -> (String, Int) {
        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.numberOfMatches(in: text, options: [], range: range)
        guard matches > 0 else { return (text, count) }
        let updated = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
        return (updated, count + matches)
    }

    /// Extracts canonical HTTP/SMTP/IMAP status codes and failure identifiers from log lines.
    public static func extractErrorCodes(from texts: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in texts {
            let ns = raw as NSString
            let range = NSRange(location: 0, length: ns.length)
            for match in statusCodeRegex.matches(in: raw, options: [], range: range) {
                let token = ns.substring(with: match.range)
                if seen.insert(token).inserted { result.append(token) }
            }
            for match in imapKeywordRegex.matches(in: raw, options: [], range: range) {
                let token = ns.substring(with: match.range)
                if seen.insert(token).inserted { result.append(token) }
            }
        }
        return result
    }

    // MARK: - Local Clustering & Forensic Analysis

    public static func analyzeLocally(
        report: SyncActivityReport,
        targetLanguage: SyncActivityAiLanguage,
        userLocaleCode: String,
        isDemo: Bool = false
    ) -> SyncActivityAiReport {
        let secondaryLang = SyncActivityAiLanguage.secondaryLanguage(
            for: targetLanguage,
            userLocaleCode: userLocaleCode
        )

        var groupedOrder: [String] = []
        var groupedEntries: [String: [SyncActivityEntry]] = [:]
        for entry in report.entries {
            let key = "\(entry.accountId)::\(entry.protocolName)"
            if groupedEntries[key] == nil {
                groupedOrder.append(key)
            }
            groupedEntries[key, default: []].append(entry)
        }

        var totalRedacted = 0
        var clusters: [SyncActivityCluster] = []
        var allCodesSet = Set<String>()
        var allCodesOrdered: [String] = []

        for key in groupedOrder {
            guard let items = groupedEntries[key], let first = items.first else { continue }
            var warnCount = 0
            var errorCount = 0
            var maxErrors: UInt32 = 0
            var maxBackoff: UInt64 = 0
            var durationSum: UInt64 = 0
            var durationCount: UInt64 = 0
            var idleCount = 0
            var startedCount = 0
            var sanitizedMessages: [String] = []
            var sampleError = ""

            for entry in items {
                if entry.level == .warn { warnCount += 1 }
                if entry.level == .error { errorCount += 1 }
                if entry.kind == .idleEntered { idleCount += 1 }
                if entry.kind == .started { startedCount += 1 }
                if entry.consecutiveErrors > maxErrors { maxErrors = entry.consecutiveErrors }
                if let backoff = entry.backoffSecs, backoff > maxBackoff { maxBackoff = backoff }
                if let ms = entry.durationMs {
                    durationSum = durationSum.addingReportingOverflow(ms).partialValue
                    durationCount += 1
                }
                if let msg = entry.message, !msg.isEmpty {
                    let (clean, redacted) = sanitizeLogMessage(msg)
                    totalRedacted += redacted
                    sanitizedMessages.append(clean)
                    if sampleError.isEmpty || entry.level == .error || (entry.level == .warn && sampleError.isEmpty) {
                        if entry.level != .info || sampleError.isEmpty {
                            sampleError = clean
                        }
                    }
                }
            }

            let avgMs = durationCount > 0 ? durationSum / durationCount : nil
            let codes = extractErrorCodes(from: sanitizedMessages)
            for code in codes where allCodesSet.insert(code).inserted {
                allCodesOrdered.append(code)
            }

            let pattern = classifyPattern(
                codes: codes,
                messages: sanitizedMessages,
                warnCount: warnCount,
                errorCount: errorCount,
                idleCount: idleCount,
                startedCount: startedCount,
                maxBackoffSecs: maxBackoff,
                avgDurationMs: avgMs
            )

            let safeToRetryNow = isClusterSafeToRetry(pattern: pattern, maxBackoffSecs: maxBackoff)
            let primarySummary = clusterSummaryText(displayName: first.displayName, protocolBadge: first.protocolBadge, pattern: pattern, codes: codes, errorCount: errorCount, warnCount: warnCount, maxBackoffSecs: maxBackoff, avgDurationMs: avgMs, language: targetLanguage)
            let secondarySummary = clusterSummaryText(displayName: first.displayName, protocolBadge: first.protocolBadge, pattern: pattern, codes: codes, errorCount: errorCount, warnCount: warnCount, maxBackoffSecs: maxBackoff, avgDurationMs: avgMs, language: secondaryLang)

            clusters.append(SyncActivityCluster(
                id: key,
                accountId: first.accountId,
                displayName: first.displayName,
                email: first.email,
                protocolName: first.protocolName,
                protocolBadge: first.protocolBadge,
                pattern: pattern,
                eventCount: items.count,
                warnCount: warnCount,
                errorCount: errorCount,
                maxConsecutiveErrors: maxErrors,
                maxBackoffSecs: maxBackoff,
                avgDurationMs: avgMs,
                extractedCodes: codes,
                redactedSampleError: sampleError,
                bilingualSummaryPrimary: primarySummary,
                bilingualSummarySecondary: secondarySummary,
                safeToRetryNow: safeToRetryNow
            ))
        }

        // Sort failing/warning clusters ahead of healthy steady-state clusters.
        clusters.sort { lhs, rhs in
            let lScore = severityRank(lhs.pattern)
            let rScore = severityRank(rhs.pattern)
            if lScore != rScore { return lScore > rScore }
            if lhs.errorCount != rhs.errorCount { return lhs.errorCount > rhs.errorCount }
            return lhs.maxBackoffSecs > rhs.maxBackoffSecs
        }

        let verdict = overallVerdict(clusters: clusters, summary: report.summary)
        let headlinePrimary = buildHeadline(verdict: verdict, clusters: clusters, language: targetLanguage)
        let headlineSecondary = buildHeadline(verdict: verdict, clusters: clusters, language: secondaryLang)
        let narrativePrimary = buildNarrative(verdict: verdict, clusters: clusters, summary: report.summary, language: targetLanguage)
        let narrativeSecondary = buildNarrative(verdict: verdict, clusters: clusters, summary: report.summary, language: secondaryLang)
        let steps = buildRemediationSteps(
            clusters: clusters,
            verdict: verdict,
            primaryLanguage: targetLanguage,
            secondaryLanguage: secondaryLang
        )

        let factGuard = evaluateFactGuard(
            narrative: "\(headlinePrimary)\n\(narrativePrimary)",
            clusters: clusters,
            summary: report.summary,
            redactedCount: totalRedacted,
            expectedCodes: allCodesOrdered
        )

        return SyncActivityAiReport(
            generatedAtTs: report.generatedAtTs,
            userLocaleCode: userLocaleCode,
            targetLanguage: targetLanguage,
            secondaryLanguage: secondaryLang,
            verdict: verdict,
            redactedSecretCount: totalRedacted,
            headlinePrimary: headlinePrimary,
            headlineSecondary: headlineSecondary,
            narrativePrimary: narrativePrimary,
            narrativeSecondary: narrativeSecondary,
            clusters: clusters,
            remediationSteps: steps,
            factGuard: factGuard,
            isHeuristicFallback: true,
            fromCache: false,
            isDemo: isDemo
        )
    }

    private static func classifyPattern(
        codes: [String],
        messages: [String],
        warnCount: Int,
        errorCount: Int,
        idleCount: Int,
        startedCount: Int,
        maxBackoffSecs: UInt64,
        avgDurationMs: UInt64?
    ) -> SyncActivityPatternKind {
        let joined = messages.joined(separator: " ").lowercased()
        let codeSet = Set(codes)

        if codeSet.contains("401") || codeSet.contains("535") || codeSet.contains("403")
            || codeSet.contains("BADCREDENTIALS") || codeSet.contains("AUTH_EXPIRED")
            || joined.contains("invalid_grant") || joined.contains("badcredentials")
            || joined.contains("token expired") || joined.contains("oauth") && joined.contains("expired")
            || joined.contains("login failed") || joined.contains("aadsts70008")
            || joined.contains("unauthorized") {
            return .authExpiryCascade
        }

        if codeSet.contains("429") || codeSet.contains("RATE_LIMIT") || maxBackoffSecs >= 60
            || joined.contains("rate limit") || joined.contains("ratelimit")
            || joined.contains("throttl") || joined.contains("quota")
            || joined.contains("too many requests") {
            return .providerRateLimit
        }

        if codeSet.contains("TLS") || codeSet.contains("SSL") || codeSet.contains("DNS")
            || codeSet.contains("NXDOMAIN") || codeSet.contains("ECONNRESET")
            || joined.contains("handshake") || joined.contains("certificate")
            || joined.contains("connection reset") || joined.contains("connection refused")
            || joined.contains("dns") {
            return .tlsOrDnsFailure
        }

        if (idleCount >= 2 && (warnCount + errorCount) >= 1)
            || (idleCount >= 1 && (warnCount + errorCount) >= 2)
            || ((errorCount + warnCount) >= 2 && startedCount >= 1)
            || codeSet.contains("EOF") || codeSet.contains("TIMEOUT") || codeSet.contains("ETIMEDOUT") {
            return .idleFlapping
        }

        if let avgDurationMs, avgDurationMs >= 3_000 {
            return .latencySpike
        }

        if errorCount > 0 || warnCount > 0 {
            return .idleFlapping
        }

        return .healthySteadyState
    }

    private static func isClusterSafeToRetry(pattern: SyncActivityPatternKind, maxBackoffSecs: UInt64) -> Bool {
        switch pattern {
        case .authExpiryCascade, .providerRateLimit: return false
        case .tlsOrDnsFailure: return maxBackoffSecs < 60
        case .idleFlapping, .latencySpike, .healthySteadyState: return true
        }
    }

    private static func severityRank(_ pattern: SyncActivityPatternKind) -> Int {
        switch pattern {
        case .authExpiryCascade: return 5
        case .providerRateLimit: return 4
        case .tlsOrDnsFailure: return 3
        case .idleFlapping: return 2
        case .latencySpike: return 1
        case .healthySteadyState: return 0
        }
    }

    private static func overallVerdict(clusters: [SyncActivityCluster], summary: SyncActivitySummary) -> SyncActivityForensicVerdict {
        if clusters.contains(where: { $0.pattern == .authExpiryCascade }) { return .authActionRequired }
        if clusters.contains(where: { $0.pattern == .providerRateLimit }) { return .rateLimited }
        if clusters.contains(where: { $0.pattern == .tlsOrDnsFailure }) { return .networkOrServerDegraded }
        if clusters.contains(where: { $0.pattern == .idleFlapping || $0.pattern == .latencySpike })
            || summary.errorCount > 0 || summary.warnCount > 0 { return .transientFlapping }
        return .healthy
    }

    // MARK: - Bilingual Narratives & Remediation Runbook

    private static func clusterSummaryText(
        displayName: String, protocolBadge: String, pattern: SyncActivityPatternKind, codes: [String],
        errorCount: Int, warnCount: Int, maxBackoffSecs: UInt64, avgDurationMs: UInt64?, language: SyncActivityAiLanguage
    ) -> String {
        let codeStr = codes.isEmpty ? "—" : codes.joined(separator: ", ")
        let durText = SyncActivityFormatter.duration(avgDurationMs)
        let isZh = language == .zhHans
        switch pattern {
        case .authExpiryCascade:
            return isZh
                ? "\(displayName)（\(protocolBadge)）出现认证/令牌拒绝（错误 \(errorCount) 次，状态码 \(codeStr)），需重新授权后再同步。"
                : "\(displayName) (\(protocolBadge)) hit auth/OAuth rejection (\(errorCount) err, codes \(codeStr)); re-authenticate before retrying."
        case .providerRateLimit:
            return isZh
                ? "\(displayName)（\(protocolBadge)）触发服务商限流（退避 \(maxBackoffSecs)s，状态码 \(codeStr)），请勿频繁触发手动同步。"
                : "\(displayName) (\(protocolBadge)) is rate-limited (backoff \(maxBackoffSecs)s, codes \(codeStr)); avoid repeated manual syncs."
        case .tlsOrDnsFailure:
            return isZh
                ? "\(displayName)（\(protocolBadge)）发生 TLS/DNS 或连接重置（错误 \(errorCount) / 警告 \(warnCount)，标识 \(codeStr)）。"
                : "\(displayName) (\(protocolBadge)) hit TLS/DNS or peer reset (\(errorCount) err / \(warnCount) warn, signals \(codeStr))."
        case .idleFlapping:
            return isZh
                ? "\(displayName)（\(protocolBadge)）出现 IDLE 断连重连震荡（警告 \(warnCount) / 错误 \(errorCount)，退避 \(maxBackoffSecs)s）。"
                : "\(displayName) (\(protocolBadge)) shows IDLE flapping (\(warnCount) warn / \(errorCount) err, backoff \(maxBackoffSecs)s)."
        case .latencySpike:
            return isZh
                ? "\(displayName)（\(protocolBadge)）平均同步耗时偏高（\(durText)），建议观察或排查网络链路。"
                : "\(displayName) (\(protocolBadge)) shows elevated sync latency (avg \(durText))."
        case .healthySteadyState:
            return isZh
                ? "\(displayName)（\(protocolBadge)）运行稳定，平均耗时 \(durText)。"
                : "\(displayName) (\(protocolBadge)) is healthy in steady state (avg \(durText))."
        }
    }

    private static func buildHeadline(verdict: SyncActivityForensicVerdict, clusters: [SyncActivityCluster], language: SyncActivityAiLanguage) -> String {
        let affected = clusters.filter { $0.pattern != .healthySteadyState }
        let isZh = language == .zhHans
        if affected.isEmpty {
            return isZh ? "所有 \(clusters.count) 个同步通道均处于健康稳态。" : "All \(clusters.count) monitored sync channels are healthy."
        }
        let names = affected.prefix(2).map { "\($0.displayName) (\($0.protocolBadge))" }.joined(separator: ", ")
        switch verdict {
        case .authActionRequired: return isZh ? "发现认证阻断：\(names) 需要重新登录或刷新 OAuth 授权。" : "Auth block detected: \(names) require re-authentication."
        case .rateLimited: return isZh ? "触发限流退避：\(names) 正在等待服务商限流窗口恢复。" : "Provider throttling active on \(names); wait for backoff window."
        case .networkOrServerDegraded: return isZh ? "网络/TLS 通道波动：\(names) 出现对端断连或握手异常。" : "Transport degradation on \(names): TLS/DNS or peer reset."
        case .transientFlapping: return isZh ? "检测到瞬时 IDLE 震荡或高延迟：\(names) 可安全观察或定向重同步。" : "Transient IDLE flapping or latency spike on \(names); safe to resync."
        case .healthy: return isZh ? "所有同步通道运行正常。" : "All sync channels healthy."
        }
    }

    private static func buildNarrative(
        verdict: SyncActivityForensicVerdict,
        clusters: [SyncActivityCluster],
        summary: SyncActivitySummary,
        language: SyncActivityAiLanguage
    ) -> String {
        let isZh = language == .zhHans
        let failing = clusters.filter { $0.pattern != .healthySteadyState }
        let safeCount = clusters.filter(\.safeToRetryNow).count
        let header = isZh
            ? "共扫描 \(summary.totalCount) 条同步事件（成功 \(summary.successCount)、警告 \(summary.warnCount)、错误 \(summary.errorCount)），聚类为 \(clusters.count) 个账号协议通道，其中 \(failing.count) 个存在异常、\(safeCount) 个可安全立即重同步。"
            : "Scanned \(summary.totalCount) sync events (\(summary.successCount) ok, \(summary.warnCount) warn, \(summary.errorCount) err) across \(clusters.count) account-protocol clusters; \(failing.count) need attention and \(safeCount) are safe for immediate retry."
        let details = failing.prefix(3).map { "• \($0.bilingualSummaryPrimary)" }
        if details.isEmpty {
            return header
        }
        return ([header] + details).joined(separator: "\n")
    }

    private static func buildRemediationSteps(
        clusters: [SyncActivityCluster],
        verdict: SyncActivityForensicVerdict,
        primaryLanguage: SyncActivityAiLanguage,
        secondaryLanguage: SyncActivityAiLanguage
    ) -> [SyncActivityRemediationStep] {
        var steps: [SyncActivityRemediationStep] = []

        func appendStep(
            id: String,
            zhTitle: String,
            enTitle: String,
            zhDetail: String,
            enDetail: String,
            safe: Bool,
            accountId: String?,
            action: SyncActivityRemediationActionKind
        ) {
            steps.append(SyncActivityRemediationStep(
                id: id,
                order: steps.count + 1,
                titlePrimary: primaryLanguage == .zhHans ? zhTitle : enTitle,
                titleSecondary: secondaryLanguage == .zhHans ? zhTitle : enTitle,
                instructionPrimary: primaryLanguage == .zhHans ? zhDetail : enDetail,
                instructionSecondary: secondaryLanguage == .zhHans ? zhDetail : enDetail,
                isImmediateSafeAction: safe,
                accountId: accountId,
                actionKind: action
            ))
        }

        if let auth = clusters.first(where: { $0.pattern == .authExpiryCascade }) {
            let codes = auth.extractedCodes.joined(separator: "/")
            appendStep(
                id: "step-reauth-\(auth.accountId)",
                zhTitle: "重新授权 \(auth.displayName)（\(auth.protocolBadge)）",
                enTitle: "Re-authenticate \(auth.displayName) (\(auth.protocolBadge))",
                zhDetail: "检测到状态码 \(codes)，请前往「账户设置」重新完成 OAuth 登录或更新应用专用密码，切勿盲目重复同步。",
                enDetail: "Codes \(codes) indicate rejected credentials. Open Accounts Settings to refresh OAuth or app password before syncing.",
                safe: false,
                accountId: auth.accountId,
                action: .openAccountsSettings
            )
        }

        if let rate = clusters.first(where: { $0.pattern == .providerRateLimit }) {
            let waitSecs = max(rate.maxBackoffSecs, 60)
            appendStep(
                id: "step-backoff-\(rate.accountId)",
                zhTitle: "等待 \(rate.displayName) 退避窗口（\(waitSecs)s）",
                enTitle: "Wait out \(rate.displayName) backoff window (\(waitSecs)s)",
                zhDetail: "服务商已返回 429/限流退避（最大退避 \(waitSecs)s）。建议暂停手动全量同步，避免并发请求触发更长封禁。",
                enDetail: "Provider enforced throttling (max backoff \(waitSecs)s). Hold manual retries until the backoff timer clears.",
                safe: false,
                accountId: rate.accountId,
                action: .waitBackoff
            )
        }

        if let tls = clusters.first(where: { $0.pattern == .tlsOrDnsFailure }) {
            appendStep(
                id: "step-tls-\(tls.accountId)",
                zhTitle: "核查 \(tls.displayName) 代理 / TLS 与主机端口",
                enTitle: "Verify proxy, TLS & host port for \(tls.displayName)",
                zhDetail: "日志显示连接重置或握手失败，请检查系统代理/VPN 节点稳定性或确认连接设置中的服务器端口。",
                enDetail: "Transport reset or handshake error detected. Check VPN/proxy stability or verify server port in Connection Settings.",
                safe: true,
                accountId: tls.accountId,
                action: .openConnectionSettings
            )
        }

        let safeAccounts = clusters.filter { $0.safeToRetryNow && $0.pattern != .healthySteadyState }
        if !safeAccounts.isEmpty || verdict == .healthy {
            let targetNames = safeAccounts.map(\.displayName).joined(separator: ", ")
            appendStep(
                id: "step-safe-resync",
                zhTitle: "安全重同步瞬时波动 / 健康通道",
                enTitle: "Safely resync transient / healthy accounts",
                zhDetail: safeAccounts.isEmpty
                    ? "所有通道均处于安全状态，可按需立即同步。"
                    : "已自动隔离 429/401 阻塞账号，可安全对 \(targetNames) 发起定向同步。",
                enDetail: safeAccounts.isEmpty
                    ? "All accounts are in safe state for standard sync."
                    : "With 429/401 accounts isolated, it is safe to resync \(targetNames) immediately.",
                safe: true,
                accountId: nil,
                action: .retrySafeSync
            )
        }

        return steps
    }

    // MARK: - Fact-Guard & Glossary

    public static func evaluateFactGuard(
        narrative: String,
        clusters: [SyncActivityCluster],
        summary: SyncActivitySummary,
        redactedCount: Int,
        expectedCodes: [String]
    ) -> SyncActivityFactGuardReport {
        var notes: [String] = []
        let (_, leakedSecrets) = sanitizeLogMessage(narrative)
        if leakedSecrets > 0 {
            notes.append("Scrubbed \(leakedSecrets) unredacted secret pattern(s) from narrative")
        }

        let protocols = Array(Set(clusters.map(\.protocolBadge))).sorted()
        let maxBackoff = clusters.map(\.maxBackoffSecs).max() ?? 0
        return SyncActivityFactGuardReport(
            passed: leakedSecrets == 0,
            verifiedAccountCount: clusters.count,
            verifiedProtocols: protocols,
            verifiedCodes: expectedCodes,
            verifiedErrorCount: summary.errorCount,
            verifiedMaxBackoffSecs: maxBackoff,
            redactedSecretCount: redactedCount,
            notes: notes
        )
    }

    public static func buildTranslationGlossary(from report: SyncActivityAiReport) -> [TranslationGlossaryParam] {
        var seen = Set<String>()
        var params: [TranslationGlossaryParam] = []
        func appendLocked(_ term: String, note: String) {
            let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return }
            params.append(TranslationGlossaryParam(source: trimmed, target: nil, preserveOriginal: true, note: note))
        }
        appendLocked("[REDACTED]", note: "Privacy redaction marker; never translate or alter")
        report.factGuard.verifiedProtocols.forEach { appendLocked($0, note: "Mail protocol identifier") }
        report.factGuard.verifiedCodes.forEach { appendLocked($0, note: "Protocol status or error code") }
        report.clusters.forEach { appendLocked($0.displayName, note: "User account label") }
        return params
    }

    // MARK: - Escalation Ticket Builder

    public static func buildHeuristicTicket(
        report: SyncActivityAiReport,
        audience: SyncActivityTicketAudience,
        targetLanguage: SyncActivityAiLanguage,
        userLocaleCode: String
    ) -> SyncActivityAiTicketDraft {
        let backLang = SyncActivityAiLanguage.from(code: userLocaleCode)
        let (subject, body) = renderTicketContent(report: report, audience: audience, language: targetLanguage)
        let (backSubject, backBody) = renderTicketContent(report: report, audience: audience, language: backLang)
        let fg = evaluateFactGuard(
            narrative: "\(subject)\n\(body)",
            clusters: report.clusters,
            summary: SyncActivitySummary(
                totalCount: report.clusters.reduce(0) { $0 + $1.eventCount },
                successCount: 0,
                warnCount: report.clusters.reduce(0) { $0 + $1.warnCount },
                errorCount: report.factGuard.verifiedErrorCount,
                avgDurationMs: nil
            ),
            redactedCount: report.redactedSecretCount,
            expectedCodes: report.factGuard.verifiedCodes
        )
        return SyncActivityAiTicketDraft(
            audience: audience,
            targetLanguage: targetLanguage,
            backTranslationLanguage: backLang,
            subject: subject,
            body: body,
            backTranslationSubject: backSubject,
            backTranslationBody: backBody,
            factGuard: fg,
            isHeuristicFallback: true,
            fromCache: false,
            generatedAtTs: report.generatedAtTs
        )
    }

    private static func renderTicketContent(
        report: SyncActivityAiReport,
        audience: SyncActivityTicketAudience,
        language: SyncActivityAiLanguage
    ) -> (subject: String, body: String) {
        let isZh = language == .zhHans
        let failing = report.clusters.filter { $0.pattern != .healthySteadyState }
        let focus = failing.isEmpty ? report.clusters : failing
        let codesLabel = report.factGuard.verifiedCodes.isEmpty
            ? "N/A"
            : report.factGuard.verifiedCodes.joined(separator: ", ")
        let protocolsLabel = report.factGuard.verifiedProtocols.joined(separator: " / ")
        let iso = SyncActivityFormatter.isoTimestamp(ts: report.generatedAtTs)

        let audienceTag: String = switch audience {
        case .providerSupport:
            isZh ? "【服务商支持工单】" : "[Provider Escalation]"
        case .corporateIt:
            isZh ? "【公司 IT 升级排查】" : "[Corporate IT Escalation]"
        case .selfOpsNote:
            isZh ? "【同步故障排障归档】" : "[Sync Forensics Note]"
        }

        let subject = isZh
            ? "\(audienceTag) Plume Mail 多协议同步异常排查（\(protocolsLabel) · 错误码: \(codesLabel)）"
            : "\(audienceTag) Plume Mail Sync Incident (\(protocolsLabel) · Codes: \(codesLabel))"

        var lines: [String] = []
        if isZh {
            lines.append("您好，")
            lines.append("")
            lines.append("以下为 Plume Mail 客户端采集并已完成凭据脱敏（已自动屏蔽 \(report.redactedSecretCount) 处敏感凭据）的同步时间线故障摘要：")
            lines.append("- **时间戳 (UTC)**: `\(iso)`")
            lines.append("- **总体裁决**: \(report.verdict.localizedTitle(localeCode: "zh-Hans"))")
            lines.append("- **涉及协议**: \(protocolsLabel)")
            lines.append("- **关键错误码**: \(codesLabel)")
            lines.append("- **错误总数 / 最大退避**: \(report.factGuard.verifiedErrorCount) 次 / \(report.factGuard.verifiedMaxBackoffSecs)s")
            lines.append("")
            lines.append("### 异常集群时间线")
            for cluster in focus {
                let sample = cluster.redactedSampleError.isEmpty ? "—" : cluster.redactedSampleError
                lines.append("- **\(cluster.displayName)** (`\(cluster.protocolBadge)`) · \(cluster.pattern.localizedTitle(localeCode: "zh-Hans")) · 错误 \(cluster.errorCount) / 警告 \(cluster.warnCount) · 连续错误 #\(cluster.maxConsecutiveErrors) · 最大退避 \(cluster.maxBackoffSecs)s")
                lines.append("  - 脱敏样本: `\(sample)`")
            }
            lines.append("")
            lines.append("### 期望排查支持")
            lines.append(audience == .corporateIt
                ? "请协助核查租户 OAuth 策略、出口代理/VPN TLS 拦截及 DNS 解析限制。"
                : "请协助核查服务端限流阈值、OAuth 刷新策略或当前节点连接稳定性。")
        } else {
            lines.append("Hello Support Team,")
            lines.append("")
            lines.append("Please find a credential-scrubbed (\(report.redactedSecretCount) sensitive token(s) redacted) sync incident timeline from Plume Mail:")
            lines.append("- **Timestamp (UTC)**: `\(iso)`")
            lines.append("- **Verdict**: \(report.verdict.localizedTitle(localeCode: "en"))")
            lines.append("- **Protocols**: \(protocolsLabel)")
            lines.append("- **Status / Error Codes**: \(codesLabel)")
            lines.append("- **Total Errors / Max Backoff**: \(report.factGuard.verifiedErrorCount) / \(report.factGuard.verifiedMaxBackoffSecs)s")
            lines.append("")
            lines.append("### Clustered Timeline Evidence")
            for cluster in focus {
                let sample = cluster.redactedSampleError.isEmpty ? "—" : cluster.redactedSampleError
                lines.append("- **\(cluster.displayName)** (`\(cluster.protocolBadge)`) · \(cluster.pattern.localizedTitle(localeCode: "en")) · \(cluster.errorCount) err / \(cluster.warnCount) warn · consecutive #\(cluster.maxConsecutiveErrors) · max backoff \(cluster.maxBackoffSecs)s")
                lines.append("  - Scrubbed excerpt: `\(sample)`")
            }
            lines.append("")
            lines.append("### Requested Assistance")
            lines.append(audience == .corporateIt
                ? "Please review tenant OAuth conditional-access policies, corporate proxy TLS inspection, and DNS egress rules."
                : "Please check upstream rate-limit buckets, OAuth token/endpoint health, and IMAP/Graph edge stability for the timestamps above.")
        }

        return (subject, lines.joined(separator: "\n"))
    }

    // MARK: - Cache & Export Helpers

    public static func cacheKey(
        report: SyncActivityReport,
        targetLanguage: SyncActivityAiLanguage,
        userLocaleCode: String
    ) -> String {
        let sig = report.entries.prefix(60).map { entry in
            "\(entry.seq)|\(entry.ts)|\(entry.accountId)|\(entry.protocolName)|\(entry.kind.rawValue)|\(entry.level.rawValue)|\(entry.backoffSecs ?? 0)|\(entry.consecutiveErrors)"
        }.joined(separator: ";")
        let hash = fnv1a64Hex("\(sig)#\(targetLanguage.rawValue)#\(userLocaleCode)")
        return "sync_activity_ai_v1_\(targetLanguage.rawValue)_\(hash)"
    }

    public static func ticketCacheKey(
        report: SyncActivityAiReport,
        audience: SyncActivityTicketAudience,
        targetLanguage: SyncActivityAiLanguage,
        userLocaleCode: String
    ) -> String {
        let sig = report.clusters.map { "\($0.id)|\($0.errorCount)|\($0.maxBackoffSecs)|\($0.extractedCodes.joined(separator: ","))" }
            .joined(separator: ";")
        let hash = fnv1a64Hex("\(sig)#\(audience.rawValue)#\(targetLanguage.rawValue)#\(userLocaleCode)")
        return "sync_activity_ticket_v1_\(audience.rawValue)_\(targetLanguage.rawValue)_\(hash)"
    }

    public static func encodeReportCache(_ report: SyncActivityAiReport) -> String? {
        encodeJson(SyncActivityAiReportCacheEnvelope(cachedAtTs: Int64(Date().timeIntervalSince1970), report: report))
    }

    public static func decodeReportCache(_ json: String?) -> SyncActivityAiReport? {
        guard let envelope: SyncActivityAiReportCacheEnvelope = decodeFreshJson(json, ttl: SyncActivityAiReportCacheEnvelope.ttlSeconds) else {
            return nil
        }
        var copy = envelope.report
        copy.fromCache = true
        return copy
    }

    public static func encodeTicketCache(_ draft: SyncActivityAiTicketDraft) -> String? {
        encodeJson(SyncActivityAiTicketCacheEnvelope(cachedAtTs: Int64(Date().timeIntervalSince1970), draft: draft))
    }

    public static func decodeTicketCache(_ json: String?) -> SyncActivityAiTicketDraft? {
        guard let envelope: SyncActivityAiTicketCacheEnvelope = decodeFreshJson(json, ttl: SyncActivityAiTicketCacheEnvelope.ttlSeconds) else {
            return nil
        }
        var copy = envelope.draft
        copy.fromCache = true
        return copy
    }

    private static func encodeJson<T: Encodable>(_ value: T) -> String? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func decodeFreshJson<T: Decodable>(_ json: String?, ttl: Int64) -> T? {
        guard let json, let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(T.self, from: data) else { return nil }
        let age: Int64
        if let reportEnv = envelope as? SyncActivityAiReportCacheEnvelope {
            age = Int64(Date().timeIntervalSince1970) - reportEnv.cachedAtTs
        } else if let ticketEnv = envelope as? SyncActivityAiTicketCacheEnvelope {
            age = Int64(Date().timeIntervalSince1970) - ticketEnv.cachedAtTs
        } else {
            age = 0
        }
        return age <= ttl ? envelope : nil
    }

    public static func buildMarkdownExport(
        report: SyncActivityAiReport,
        ticket: SyncActivityAiTicketDraft?,
        localeCode: String
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        var lines: [String] = []
        lines.append(isZh ? "# Plume Mail — AI 双语同步时间线法证报告（已脱敏）" : "# Plume Mail — AI Bilingual Sync Timeline Forensics (Scrubbed)")
        lines.append("")
        lines.append("- **\(isZh ? "总体裁决" : "Verdict")**: \(report.verdict.localizedTitle(localeCode: localeCode))")
        lines.append("- **\(isZh ? "已脱敏凭据" : "Scrubbed Secrets")**: \(report.redactedSecretCount)")
        lines.append("- **\(isZh ? "目标语言" : "Target Language")**: \(report.targetLanguage.nativeName)")
        lines.append("- **Fact-Guard**: \(report.factGuard.verifiedAccountCount) accounts · codes `\(report.factGuard.verifiedCodes.joined(separator: ", "))`")
        lines.append("")
        lines.append("## \(report.headlinePrimary)")
        lines.append(report.narrativePrimary)
        lines.append("")
        lines.append("### \(report.headlineSecondary)")
        lines.append(report.narrativeSecondary)
        lines.append("")
        lines.append(isZh ? "## 账号故障聚类" : "## Account Fault Clusters")
        for c in report.clusters {
            lines.append("- **\(c.displayName)** (`\(c.protocolBadge)`) — \(c.pattern.localizedTitle(localeCode: localeCode)) | \(c.bilingualSummaryPrimary)")
            if !c.redactedSampleError.isEmpty {
                lines.append("  - `\(c.redactedSampleError)`")
            }
        }
        if let ticket {
            lines.append("")
            lines.append(isZh ? "## 跨语言工单草稿" : "## Escalation Ticket Draft")
            lines.append("**\(ticket.subject)**")
            lines.append("")
            lines.append(ticket.body)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Fixtures

    /// Multi-account demo timeline showcasing Gmail 429 rate-limit, Graph 401 OAuth expiry,
    /// iCloud IMAP IDLE flapping, and Fastmail JMAP steady state (with synthetic secrets scrubbed).
    public static func makeDemoReport(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> SyncActivityReport {
        let entries: [SyncActivityEntry] = [
            SyncActivityEntry(seq: 108, ts: nowTs - 42, accountId: "gmail_corp", displayName: "Google Workspace", email: "ops@acme-studio.io", protocolName: "gmail_api", kind: .backoff, level: .warn, durationMs: 410, backoffSecs: 120, consecutiveErrors: 3, message: "HTTP 429 rateLimitExceeded on history.list; Authorization: Bearer ya29.a0AfH6SMDemoSecretToken9988"),
            SyncActivityEntry(seq: 107, ts: nowTs - 115, accountId: "m365_exec", displayName: "Microsoft 365", email: "founder@acme-studio.io", protocolName: "microsoft_graph", kind: .error, level: .error, durationMs: 1_240, consecutiveErrors: 2, message: "HTTP 401 Unauthorized (AADSTS700082 token expired); refresh_token=M.R3_DEMO_SECRET_9911"),
            SyncActivityEntry(seq: 106, ts: nowTs - 210, accountId: "icloud_personal", displayName: "iCloud Mail", email: "jiabin@icloud.com", protocolName: "imap_smtp", kind: .backoff, level: .warn, durationMs: 680, backoffSecs: 30, consecutiveErrors: 2, message: "IMAP IDLE connection reset by peer (ECONNRESET) on p99-imap.mail.me.com:993"),
            SyncActivityEntry(seq: 105, ts: nowTs - 255, accountId: "icloud_personal", displayName: "iCloud Mail", email: "jiabin@icloud.com", protocolName: "imap_smtp", kind: .idleEntered, level: .info, message: "IMAP IDLE entered INBOX on p99-imap.mail.me.com:993"),
            SyncActivityEntry(seq: 104, ts: nowTs - 320, accountId: "icloud_personal", displayName: "iCloud Mail", email: "jiabin@icloud.com", protocolName: "imap_smtp", kind: .idleEntered, level: .info, message: "IMAP IDLE entered INBOX after EOF reconnect"),
            SyncActivityEntry(seq: 103, ts: nowTs - 390, accountId: "fastmail_dev", displayName: "Fastmail JMAP", email: "dev@acme-studio.io", protocolName: "jmap", kind: .succeeded, level: .info, durationMs: 210, message: "JMAP Email/changes synced 4 new messages"),
        ]
        return SyncActivityReport(generatedAtTs: nowTs, summary: .from(entries: entries), entries: entries)
    }

    private static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }
}
