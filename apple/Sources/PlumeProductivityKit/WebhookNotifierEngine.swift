import CryptoKit
import Foundation
import PlumeModels

/// Pure deterministic SSRF validation, rule matching, privacy redaction,
/// HMAC-SHA256 signing, and multi-channel payload rendering engine.
public enum WebhookNotifierEngine {
    private static let metadataHosts: Set<String> = [
        "169.254.169.254",
        "metadata.google.internal",
        "metadata.goog",
        "metadata.azure.internal",
    ]

    // MARK: - SSRF & URL Safety Validation

    /// Validates an outbound webhook URL against strict SSRF guardrails.
    public static func validateEndpointUrl(
        _ raw: String,
        allowInsecureLocalHttp: Bool
    ) -> WebhookUrlValidationResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .invalid(reasonKey: "webhook.validation.empty_url")
        }

        guard let components = URLComponents(string: trimmed),
              let url = components.url else {
            return .invalid(reasonKey: "webhook.validation.invalid_url")
        }

        if components.user != nil || components.password != nil || url.user != nil || url.password != nil {
            return .invalid(reasonKey: "webhook.validation.userinfo_forbidden")
        }

        guard let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return .invalid(reasonKey: "webhook.validation.unsupported_scheme")
        }

        guard let rawHost = components.host?.lowercased(), !rawHost.isEmpty else {
            return .invalid(reasonKey: "webhook.validation.missing_host")
        }

        let cleanHost = normalizeHost(rawHost)
        if isForbiddenMetadataOrLinkLocalHost(cleanHost) {
            return .invalid(reasonKey: "webhook.validation.metadata_forbidden")
        }

        if scheme == "http" {
            guard isLocalOrPrivateHost(cleanHost) else {
                return .invalid(reasonKey: "webhook.validation.public_http_forbidden")
            }
            guard allowInsecureLocalHttp else {
                return .invalid(reasonKey: "webhook.validation.local_http_requires_opt_in")
            }
        }

        return .valid(url)
    }

    /// Returns only `host[:port]` for safe logging and UI telemetry without secrets, paths, or query tokens.
    public static func maskedEndpointHost(for rawUrl: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              let host = components.host, !host.isEmpty else {
            return "invalid-endpoint"
        }
        if let port = components.port {
            return "\(host):\(port)"
        }
        return host
    }

    // MARK: - Privacy Redaction

    /// Keeps only the first 2 characters of an OTP code and masks the rest with `•`.
    public static func maskOtpCode(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.count <= 2 {
            return String(repeating: "•", count: trimmed.count)
        }
        let prefix = trimmed.prefix(2)
        return String(prefix) + String(repeating: "•", count: trimmed.count - 2)
    }

    // MARK: - Rule Matching & Cooldown

    /// Filters enabled rules matching the event kind, scopes, sender/subject filters, and cooldown window.
    public static func matchingRules(
        rules: [WebhookRule],
        event: WebhookEventPayload,
        lastSentByRuleId: [String: Int64],
        nowTs: Int64
    ) -> [WebhookRule] {
        rules.filter { rule in
            guard rule.enabled else { return false }
            guard eventMatches(rule: rule, event: event) else { return false }
            if !rule.accountIds.isEmpty && !rule.accountIds.contains(event.accountId) {
                return false
            }
            if !rule.categories.isEmpty && !rule.categories.contains(event.category) {
                return false
            }
            if !matchesFilterList(
                rule.senderDomainFilter,
                against: [event.senderAddress, event.senderName],
                stripLeadingAt: true
            ) {
                return false
            }
            if !matchesFilterList(
                rule.subjectKeywordFilter,
                against: [event.subject],
                stripLeadingAt: false
            ) {
                return false
            }
            let cooldown = WebhookRule.clampedCooldown(rule.cooldownSeconds)
            if cooldown > 0, let lastSent = lastSentByRuleId[rule.id] {
                if (nowTs - lastSent) < Int64(cooldown) {
                    return false
                }
            }
            return true
        }
    }

    private static func eventMatches(rule: WebhookRule, event: WebhookEventPayload) -> Bool {
        if event.kind == .vipMessage || (event.kind == .newMessage && event.isVip) {
            return rule.events.contains(.vipMessage) || rule.events.contains(.newMessage)
        }
        return rule.events.contains(event.kind)
    }

    private static func matchesFilterList(
        _ rawFilter: String,
        against targets: [String],
        stripLeadingAt: Bool
    ) -> Bool {
        let tokens = rawFilter
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .map { token -> String in
                if stripLeadingAt && token.hasPrefix("@") {
                    return String(token.dropFirst())
                }
                return token
            }
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return true }
        let loweredTargets = targets.map { $0.lowercased() }
        return tokens.contains { token in
            loweredTargets.contains { $0.contains(token) }
        }
    }

    // MARK: - Payload Rendering & HMAC-SHA256 Signing

    /// Builds a validated, privacy-redacted, optionally HMAC-signed HTTP request for a given rule & event.
    public static func buildRequest(
        rule: WebhookRule,
        event: WebhookEventPayload,
        nowTs: Int64
    ) -> WebhookBuiltRequest? {
        guard case .valid(let url) = validateEndpointUrl(
            rule.endpointUrl,
            allowInsecureLocalHttp: rule.allowInsecureLocalHttp
        ) else {
            return nil
        }

        let hostLabel = maskedEndpointHost(for: rule.endpointUrl)
        let redactedOtp: String? = {
            guard let rawOtp = event.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawOtp.isEmpty else {
                return nil
            }
            return rule.maskOtpCode ? maskOtpCode(rawOtp) : rawOtp
        }()
        let redactedSnippet: String? = {
            guard rule.includeSnippet else { return nil }
            let trimmed = event.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }()

        switch rule.channel {
        case .genericJson:
            return buildGenericJsonRequest(
                url: url,
                hostLabel: hostLabel,
                rule: rule,
                event: event,
                redactedOtp: redactedOtp,
                redactedSnippet: redactedSnippet,
                nowTs: nowTs
            )
        case .slack:
            return buildTextEnvelopeJson(
                url: url,
                hostLabel: hostLabel,
                key: "text",
                value: formatMarkdownAlert(event: event, otp: redactedOtp, snippet: redactedSnippet, boldWrap: "*")
            )
        case .discord:
            return buildTextEnvelopeJson(
                url: url,
                hostLabel: hostLabel,
                key: "content",
                value: formatMarkdownAlert(event: event, otp: redactedOtp, snippet: redactedSnippet, boldWrap: "**")
            )
        case .bark:
            return buildBarkRequest(
                url: url,
                hostLabel: hostLabel,
                event: event,
                otp: redactedOtp,
                snippet: redactedSnippet
            )
        case .ntfy:
            return buildNtfyRequest(
                url: url,
                hostLabel: hostLabel,
                event: event,
                otp: redactedOtp,
                snippet: redactedSnippet
            )
        }
    }

    private struct GenericJsonMessage: Encodable {
        let id: String
        let accountId: String
        let senderName: String
        let senderAddress: String
        let subject: String
        let category: String
        let isVip: Bool
        let dateTs: Int64
        let snippet: String?
        let otpCode: String?
        let otpService: String?

        enum CodingKeys: String, CodingKey {
            case id, subject, category, snippet
            case accountId = "account_id"
            case senderName = "sender_name"
            case senderAddress = "sender_address"
            case isVip = "is_vip"
            case dateTs = "date_ts"
            case otpCode = "otp_code"
            case otpService = "otp_service"
        }
    }

    private struct GenericJsonPayload: Encodable {
        let event: String
        let timestamp: Int64
        let ruleId: String
        let message: GenericJsonMessage

        enum CodingKeys: String, CodingKey {
            case event, timestamp, message
            case ruleId = "rule_id"
        }
    }

    private static func buildGenericJsonRequest(
        url: URL,
        hostLabel: String,
        rule: WebhookRule,
        event: WebhookEventPayload,
        redactedOtp: String?,
        redactedSnippet: String?,
        nowTs: Int64
    ) -> WebhookBuiltRequest? {
        let envelope = GenericJsonPayload(
            event: event.kind.rawValue,
            timestamp: nowTs,
            ruleId: rule.id,
            message: GenericJsonMessage(
                id: event.messageId,
                accountId: event.accountId,
                senderName: event.senderName,
                senderAddress: event.senderAddress,
                subject: event.subject,
                category: event.category.rawValue,
                isVip: event.isVip,
                dateTs: event.timestamp,
                snippet: redactedSnippet,
                otpCode: redactedOtp,
                otpService: redactedOtp != nil ? event.otpService : nil
            )
        )

        let compactEncoder = JSONEncoder()
        compactEncoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let bodyData = try? compactEncoder.encode(envelope) else {
            return nil
        }

        let prettyEncoder = JSONEncoder()
        prettyEncoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let preview = (try? prettyEncoder.encode(envelope)).flatMap { String(data: $0, encoding: .utf8) }
            ?? String(data: bodyData, encoding: .utf8)
            ?? "{}"

        var headers: [String: String] = [
            "Content-Type": "application/json; charset=utf-8",
            "X-Plume-Timestamp": "\(nowTs)",
            "X-Plume-Event": event.kind.rawValue,
        ]

        let secret = rule.signingSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if !secret.isEmpty {
            let signedInput = Data("\(nowTs).".utf8) + bodyData
            let mac = HMAC<SHA256>.authenticationCode(
                for: signedInput,
                using: SymmetricKey(data: Data(secret.utf8))
            )
            let hex = mac.map { String(format: "%02x", $0) }.joined()
            headers["X-Plume-Signature-256"] = "sha256=\(hex)"
        }

        return WebhookBuiltRequest(
            url: url,
            headers: headers,
            bodyData: bodyData,
            bodyPreview: preview,
            maskedEndpointHost: hostLabel
        )
    }

    private static func buildTextEnvelopeJson(
        url: URL,
        hostLabel: String,
        key: String,
        value: String
    ) -> WebhookBuiltRequest? {
        let dict = [key: value]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
              let previewData = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]),
              let preview = String(data: previewData, encoding: .utf8) else {
            return nil
        }
        return WebhookBuiltRequest(
            url: url,
            headers: ["Content-Type": "application/json; charset=utf-8"],
            bodyData: bodyData,
            bodyPreview: preview,
            maskedEndpointHost: hostLabel
        )
    }

    private struct BarkPayload: Encodable {
        let title: String
        let body: String
        let group: String
        let url: String
    }

    private static func buildBarkRequest(
        url: URL,
        hostLabel: String,
        event: WebhookEventPayload,
        otp: String?,
        snippet: String?
    ) -> WebhookBuiltRequest? {
        let title = alertTitle(for: event)
        let body = formatPlainAlertBody(event: event, otp: otp, snippet: snippet)
        let payload = BarkPayload(
            title: title,
            body: body,
            group: "Plume Mail",
            url: "plume://message/\(event.messageId)"
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let bodyData = try? encoder.encode(payload) else { return nil }
        let prettyEncoder = JSONEncoder()
        prettyEncoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let preview = (try? prettyEncoder.encode(payload)).flatMap { String(data: $0, encoding: .utf8) } ?? body
        return WebhookBuiltRequest(
            url: url,
            headers: ["Content-Type": "application/json; charset=utf-8"],
            bodyData: bodyData,
            bodyPreview: preview,
            maskedEndpointHost: hostLabel
        )
    }

    private static func buildNtfyRequest(
        url: URL,
        hostLabel: String,
        event: WebhookEventPayload,
        otp: String?,
        snippet: String?
    ) -> WebhookBuiltRequest? {
        let title = sanitizeHeaderValue(alertTitle(for: event))
        let body = formatPlainAlertBody(event: event, otp: otp, snippet: snippet)
        let tags: String = switch event.kind {
        case .otpDetected: "key,shield"
        case .vipMessage: "crown,envelope"
        case .newMessage: "envelope"
        }
        let priority = (event.kind == .vipMessage || event.kind == .otpDetected || event.isVip) ? "4" : "3"
        let clickUrl = sanitizeHeaderValue("plume://message/\(event.messageId)")
        let headers: [String: String] = [
            "Content-Type": "text/plain; charset=utf-8",
            "Title": title,
            "Tags": tags,
            "Priority": priority,
            "Click": clickUrl,
        ]
        return WebhookBuiltRequest(
            url: url,
            headers: headers,
            bodyData: Data(body.utf8),
            bodyPreview: body,
            maskedEndpointHost: hostLabel
        )
    }

    private static func alertTitle(for event: WebhookEventPayload) -> String {
        switch event.kind {
        case .otpDetected:
            if let svc = event.otpService, !svc.isEmpty {
                return "Plume Mail · OTP (\(svc))"
            }
            return "Plume Mail · Verification Code"
        case .vipMessage:
            return "Plume Mail · VIP from \(event.senderName)"
        case .newMessage:
            return event.isVip
                ? "Plume Mail · VIP from \(event.senderName)"
                : "Plume Mail · \(event.senderName)"
        }
    }

    private static func formatMarkdownAlert(
        event: WebhookEventPayload,
        otp: String?,
        snippet: String?,
        boldWrap: String
    ) -> String {
        var lines: [String] = [
            "\(boldWrap)\(alertTitle(for: event))\(boldWrap)",
            "\(event.senderName) <\(event.senderAddress)>",
            event.subject,
        ]
        if let otp {
            lines.append("OTP: `\(otp)`")
        }
        if let snippet {
            lines.append(snippet)
        }
        return lines.joined(separator: "\n")
    }

    private static func formatPlainAlertBody(
        event: WebhookEventPayload,
        otp: String?,
        snippet: String?
    ) -> String {
        var lines: [String] = [
            "\(event.senderName) <\(event.senderAddress)>",
            event.subject,
        ]
        if let otp {
            lines.append("OTP: \(otp)")
        }
        if let snippet {
            lines.append(snippet)
        }
        return lines.joined(separator: "\n")
    }

    private static func sanitizeHeaderValue(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Demo & Preview Fixtures

    public static func demoShowcaseRules() -> [WebhookRule] {
        [
            WebhookRule(
                id: "demo-webhook-vip-bark",
                name: "VIP Senders → Bark iOS",
                enabled: true,
                channel: .bark,
                endpointUrl: "https://api.day.app/demo-device-key-redacted/Plume",
                events: [.vipMessage],
                includeSnippet: false,
                maskOtpCode: true,
                cooldownSeconds: 15
            ),
            WebhookRule(
                id: "demo-webhook-otp-ntfy",
                name: "OTP Relay → ntfy (Masked)",
                enabled: true,
                channel: .ntfy,
                endpointUrl: "https://ntfy.sh/plume-otp-demo",
                events: [.otpDetected],
                includeSnippet: false,
                maskOtpCode: true,
                cooldownSeconds: 5
            ),
            WebhookRule(
                id: "demo-webhook-p0-hmac",
                name: "P0 Incident → HMAC JSON",
                enabled: true,
                channel: .genericJson,
                endpointUrl: "https://automation.acme.example/webhooks/plume",
                signingSecret: "demo-hmac-secret-2026",
                events: [.newMessage, .vipMessage],
                subjectKeywordFilter: "P0, incident, alert",
                includeSnippet: true,
                maskOtpCode: true,
                cooldownSeconds: 30
            ),
        ]
    }

    public static func demoShowcaseLogs(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> [WebhookDeliveryRecord] {
        [
            WebhookDeliveryRecord(
                id: "demo-log-1",
                ruleId: "demo-webhook-vip-bark",
                ruleName: "VIP Senders → Bark iOS",
                channel: .bark,
                eventKind: .vipMessage,
                endpointHost: "api.day.app",
                statusCode: 200,
                latencyMs: 38,
                success: true,
                isSimulated: true,
                attemptedAtTs: nowTs - 120
            ),
            WebhookDeliveryRecord(
                id: "demo-log-2",
                ruleId: "demo-webhook-otp-ntfy",
                ruleName: "OTP Relay → ntfy (Masked)",
                channel: .ntfy,
                eventKind: .otpDetected,
                endpointHost: "ntfy.sh",
                statusCode: 200,
                latencyMs: 24,
                success: true,
                isSimulated: true,
                attemptedAtTs: nowTs - 420
            ),
            WebhookDeliveryRecord(
                id: "demo-log-3",
                ruleId: "demo-webhook-p0-hmac",
                ruleName: "P0 Incident → HMAC JSON",
                channel: .genericJson,
                eventKind: .newMessage,
                endpointHost: "automation.acme.example",
                statusCode: 200,
                latencyMs: 51,
                success: true,
                isSimulated: true,
                attemptedAtTs: nowTs - 1_800
            ),
            WebhookDeliveryRecord(
                id: "demo-log-4",
                ruleId: "demo-webhook-p0-hmac",
                ruleName: "P0 Incident → HMAC JSON",
                channel: .genericJson,
                eventKind: .vipMessage,
                endpointHost: "automation.acme.example",
                statusCode: 429,
                latencyMs: 92,
                success: false,
                isSimulated: true,
                errorSummary: "HTTP 429 Too Many Requests (simulated)",
                attemptedAtTs: nowTs - 3_600
            ),
        ]
    }

    public static func sampleEvent(
        for kind: WebhookEventKind,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> WebhookEventPayload {
        switch kind {
        case .otpDetected:
            WebhookEventPayload(
                kind: .otpDetected,
                messageId: "demo-msg-otp-101",
                accountId: "acc-work",
                senderName: "GitHub Security",
                senderAddress: "noreply@github.com",
                subject: "[GitHub] Please verify your device",
                snippet: "Your verification code is 482910 and expires in 10 minutes.",
                category: .primary,
                isVip: false,
                otpCode: "482910",
                otpService: "GitHub",
                timestamp: nowTs
            )
        case .vipMessage:
            WebhookEventPayload(
                kind: .vipMessage,
                messageId: "demo-msg-vip-202",
                accountId: "acc-work",
                senderName: "Elena Vance",
                senderAddress: "elena@acme.io",
                subject: "[P0] Board Deck Sign-Off Before 10:00",
                snippet: "Attached final numbers for tomorrow's Q4 review.",
                category: .primary,
                isVip: true,
                timestamp: nowTs
            )
        case .newMessage:
            WebhookEventPayload(
                kind: .newMessage,
                messageId: "demo-msg-new-303",
                accountId: "acc-personal",
                senderName: "Linear Alerts",
                senderAddress: "notifications@linear.app",
                subject: "[P0] Production API latency alert",
                snippet: "p99 response time exceeded 850ms on eu-west-1 gateway.",
                category: .updates,
                isVip: false,
                timestamp: nowTs
            )
        }
    }

    // MARK: - Host & IP Helpers

    private static func normalizeHost(_ rawHost: String) -> String {
        var host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if host.hasPrefix("[") && host.hasSuffix("]") && host.count >= 2 {
            host = String(host.dropFirst().dropLast())
        }
        while host.hasSuffix(".") {
            host.removeLast()
        }
        return host
    }

    private static func unwrapIpv4MappedIpv6(_ host: String) -> String? {
        let lower = host.lowercased()
        let prefixes = [
            "::ffff:",
            "0:0:0:0:0:ffff:",
            "0000:0000:0000:0000:0000:ffff:",
        ]
        guard let matchedPrefix = prefixes.first(where: { lower.hasPrefix($0) }) else {
            return nil
        }
        let tail = String(lower.dropFirst(matchedPrefix.count))
        if parseIpv4Octets(tail) != nil {
            return tail
        }
        // Handle hex-encoded IPv4-mapped tail, e.g. `::ffff:a9fe:a9fe` or `::ffff:0:0`.
        let hexParts = tail.split(separator: ":", omittingEmptySubsequences: false)
        if hexParts.count == 2,
           let hi = UInt16(hexParts[0], radix: 16),
           let lo = UInt16(hexParts[1], radix: 16)
        {
            return "\((hi >> 8) & 0xFF).\(hi & 0xFF).\((lo >> 8) & 0xFF).\(lo & 0xFF)"
        }
        return tail
    }

    private static func isForbiddenMetadataOrLinkLocalHost(_ host: String) -> Bool {
        let normalized = normalizeHost(host)
        if metadataHosts.contains(normalized) || normalized == "0.0.0.0" {
            return true
        }
        if let mapped = unwrapIpv4MappedIpv6(normalized) {
            return isForbiddenMetadataOrLinkLocalHost(mapped)
        }
        if let octets = parseIpv4Octets(normalized) {
            if octets.0 == 169 && octets.1 == 254 {
                return true
            }
            if octets.0 == 0 {
                return true
            }
        }
        if normalized == "::" || normalized == "0:0:0:0:0:0:0:0" {
            return true
        }
        if normalized.hasPrefix("fe8")
            || normalized.hasPrefix("fe9")
            || normalized.hasPrefix("fea")
            || normalized.hasPrefix("feb")
        {
            return true
        }
        return false
    }

    private static func isLocalOrPrivateHost(_ host: String) -> Bool {
        let normalized = normalizeHost(host)
        if normalized == "localhost" || normalized.hasSuffix(".localhost") || normalized.hasSuffix(".local") {
            return true
        }
        if normalized == "::1" || normalized == "0:0:0:0:0:0:0:1" {
            return true
        }
        if normalized.hasPrefix("fc") || normalized.hasPrefix("fd") {
            return true
        }
        if let mapped = unwrapIpv4MappedIpv6(normalized) {
            return isLocalOrPrivateHost(mapped)
        }
        if let (a, b, _, _) = parseIpv4Octets(normalized) {
            if a == 127 { return true }
            if a == 10 { return true }
            if a == 172 && (16...31).contains(b) { return true }
            if a == 192 && b == 168 { return true }
        }
        return false
    }

    private static func parseIpv4Octets(_ host: String) -> (Int, Int, Int, Int)? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var vals: [Int] = []
        vals.reserveCapacity(4)
        for p in parts {
            guard !p.isEmpty, let v = Int(p), (0...255).contains(v) else { return nil }
            vals.append(v)
        }
        return (vals[0], vals[1], vals[2], vals[3])
    }
}
