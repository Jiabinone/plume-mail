import Foundation
import NaturalLanguage
import PlumeModels

/// Pure deterministic engine for webhook privacy/secret-leak auditing,
/// natural-language rule compilation, PII scrubbing, bilingual multi-channel JSON rendering,
/// SQLite cache keying, and offline `--demo` fixtures.
public enum WebhookAiArchitectEngine {

    // MARK: - PII & Secret Scrubbing

    /// Scans text for OTP codes, API tokens (`sk-`, `ghp_`, `Bearer`), IBANs, and card/bank numbers,
    /// returning redacted text and total count of redacted tokens.
    public static func redactSensitivePii(in rawText: String) -> (redactedText: String, count: Int) {
        var text = rawText
        var totalCount = 0

        // 1. API tokens / Bearer secrets
        let tokenPatterns = [
            "Bearer\\s+[A-Za-z0-9\\-._~+/]+=*",
            "\\bsk-[A-Za-z0-9_\\-]{10,}\\b",
            "\\bghp_[A-Za-z0-9]{10,}\\b",
            "\\bxox[baprs]-[A-Za-z0-9\\-]{10,}\\b",
        ]
        for pattern in tokenPatterns {
            let result = replaceRegexMatches(in: text, pattern: pattern) { _ in "[REDACTED_TOKEN]" }
            text = result.text
            totalCount += result.count
        }

        // 2. IBANs (e.g. DE89370400440532013000)
        let ibanResult = replaceRegexMatches(in: text, pattern: "\\b[A-Z]{2}\\d{2}[A-Z0-9]{10,28}\\b") { _ in
            "[REDACTED_IBAN]"
        }
        text = ibanResult.text
        totalCount += ibanResult.count

        // 3. Payment card / long bank account numbers (13-19 digits, optionally space/dash separated)
        let cardResult = replaceRegexMatches(in: text, pattern: "\\b(?:\\d[ -]?){13,18}\\d\\b") { _ in
            "[REDACTED_ACCOUNT]"
        }
        text = cardResult.text
        totalCount += cardResult.count

        // 4. Contextual OTP codes (4-8 digits near OTP/code/verification keywords)
        let otpPattern = "(?i)((?:otp|code|verification|passcode|pin|验证码|動態碼|認証コード)[^0-9\\n]{0,18})(\\d{4,8})\\b"
        if let regex = try? NSRegularExpression(pattern: otpPattern) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            if !matches.isEmpty {
                var mutable = text
                for match in matches.reversed() {
                    guard match.numberOfRanges >= 3,
                          let codeRange = Range(match.range(at: 2), in: mutable) else { continue }
                    let rawCode = String(mutable[codeRange])
                    let masked = WebhookNotifierEngine.maskOtpCode(rawCode)
                    mutable.replaceSubrange(codeRange, with: masked)
                    totalCount += 1
                }
                text = mutable
            }
        }

        return (text, totalCount)
    }

    private static func replaceRegexMatches(
        in input: String,
        pattern: String,
        replacement: (String) -> String
    ) -> (text: String, count: Int) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return (input, 0)
        }
        let ns = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (input, 0) }
        var output = input
        for match in matches.reversed() {
            guard let range = Range(match.range, in: output) else { continue }
            let token = String(output[range])
            output.replaceSubrange(range, with: replacement(token))
        }
        return (output, matches.count)
    }

    // MARK: - Privacy & Secret-Leak Auditor

    /// Audits a `WebhookRule` and optional sample text for secret/PII leakage, transport safety,
    /// HMAC integrity, and rate-limit flood risks.
    public static func auditRule(
        _ rule: WebhookRule,
        sampleText: String = "",
        localeCode: String = "en",
        isDemo: Bool = false
    ) -> WebhookAiRuleAuditReport {
        var score = 100
        var findings: [WebhookAiPrivacyFinding] = []
        let trimmedSample = sampleText.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveSample = trimmedSample.isEmpty && isDemo
            ? demoSampleEmails(localeCode: localeCode).first?.snippet ?? ""
            : trimmedSample

        // 1. OTP masking checks
        if !rule.maskOtpCode && rule.events.contains(.otpDetected) {
            score -= 38
            findings.append(makeFinding("unmasked_otp_critical", severity: .critical, canAutoFix: true, localeCode: localeCode))
        } else if rule.includeSnippet && !rule.maskOtpCode {
            score -= 26
            findings.append(makeFinding("unmasked_otp_high", severity: .high, canAutoFix: true, localeCode: localeCode))
        }

        // 2. Transport / HTTP checks
        let lowerUrl = rule.endpointUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isLocalHost = isLocalHttpEndpoint(lowerUrl)
        if lowerUrl.hasPrefix("http://") || rule.allowInsecureLocalHttp {
            if !isLocalHost || (lowerUrl.hasPrefix("http://") && !rule.allowInsecureLocalHttp) {
                score -= 30
                findings.append(makeFinding("insecure_http_critical", severity: .critical, canAutoFix: true, localeCode: localeCode))
            } else {
                score -= 10
                findings.append(makeFinding("insecure_http_local", severity: .medium, canAutoFix: false, localeCode: localeCode))
            }
        }

        // 3. HMAC signing secret on Generic JSON
        if rule.channel == .genericJson && rule.signingSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            score -= 20
            findings.append(makeFinding("missing_hmac", severity: .high, canAutoFix: false, localeCode: localeCode))
        }

        // 4. Zero cooldown flood risk
        if rule.cooldownSeconds == 0 && rule.events.contains(.newMessage) {
            score -= 15
            findings.append(makeFinding("zero_cooldown", severity: .medium, canAutoFix: true, localeCode: localeCode))
        }

        // 5. Unfiltered raw snippet exfiltration
        let hasDomain = !rule.senderDomainFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasKeyword = !rule.subjectKeywordFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if rule.events.contains(.newMessage) && rule.includeSnippet && !hasDomain && !hasKeyword {
            score -= 22
            findings.append(makeFinding("broad_snippet", severity: .high, canAutoFix: true, localeCode: localeCode))
        }

        // 6. Sample text PII/secret scanning
        let (redactedSample, piiCount) = redactSensitivePii(in: effectiveSample)
        if piiCount > 0 {
            let piiSeverity: WebhookAiRiskSeverity = rule.includeSnippet ? .high : .medium
            if rule.includeSnippet {
                score -= min(18, piiCount * 6)
            }
            findings.append(WebhookAiPrivacyFinding(
                severity: piiSeverity,
                code: "sample_pii",
                title: WebhookAiArchitectL10n.string("webhook.ai.finding.sample_pii.title", localeCode: localeCode),
                detail: WebhookAiArchitectL10n.format("webhook.ai.finding.sample_pii.detail", localeCode: localeCode, Int64(piiCount)),
                recommendedAction: WebhookAiArchitectL10n.string("webhook.ai.finding.sample_pii.action", localeCode: localeCode),
                canAutoFix: rule.includeSnippet && !rule.maskOtpCode
            ))
        }

        findings.sort { $0.severity > $1.severity }
        let clampedScore = max(0, min(100, score))
        let overall = findings.map(\.severity).max() ?? .low
        let recommendedCooldown = rule.events.contains(.newMessage)
            ? max(15, rule.cooldownSeconds)
            : max(5, rule.cooldownSeconds)

        let headline: String
        if findings.isEmpty {
            headline = WebhookAiArchitectL10n.format("webhook.ai.audit.headline_safe", localeCode: localeCode, Int64(clampedScore))
        } else if overall >= .high {
            let highCount = findings.filter { $0.severity >= .high }.count
            headline = WebhookAiArchitectL10n.format("webhook.ai.audit.headline_danger", localeCode: localeCode, Int64(clampedScore), Int64(highCount))
        } else {
            headline = WebhookAiArchitectL10n.format("webhook.ai.audit.headline_warn", localeCode: localeCode, Int64(clampedScore), Int64(findings.count))
        }

        return WebhookAiRuleAuditReport(
            ruleId: rule.id, score: clampedScore, overallSeverity: overall, headline: headline,
            findings: findings, safeRedactedSampleSnippet: redactedSample, redactedPiiCount: piiCount,
            recommendedCooldownSeconds: recommendedCooldown, isDemo: isDemo
        )
    }

    private static func makeFinding(
        _ key: String,
        severity: WebhookAiRiskSeverity,
        canAutoFix: Bool,
        localeCode: String
    ) -> WebhookAiPrivacyFinding {
        WebhookAiPrivacyFinding(
            severity: severity, code: key,
            title: WebhookAiArchitectL10n.string("webhook.ai.finding.\(key).title", localeCode: localeCode),
            detail: WebhookAiArchitectL10n.string("webhook.ai.finding.\(key).detail", localeCode: localeCode),
            recommendedAction: WebhookAiArchitectL10n.string("webhook.ai.finding.\(key).action", localeCode: localeCode),
            canAutoFix: canAutoFix
        )
    }

    /// Applies deterministic privacy hardening mitigations to a `WebhookRule`.
    public static func applyPrivacyHardening(to rule: WebhookRule) -> WebhookRule {
        var hardened = rule
        hardened.maskOtpCode = true

        let trimmedUrl = hardened.endpointUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerUrl = trimmedUrl.lowercased()
        if !isLocalHttpEndpoint(lowerUrl) {
            hardened.allowInsecureLocalHttp = false
            if lowerUrl.hasPrefix("http://") {
                hardened.endpointUrl = "https://" + trimmedUrl.dropFirst("http://".count)
            }
        }

        if hardened.events.contains(.newMessage) && hardened.cooldownSeconds < 15 {
            hardened.cooldownSeconds = 15
        } else if hardened.cooldownSeconds == 0 {
            hardened.cooldownSeconds = 5
        }

        let hasDomain = !hardened.senderDomainFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasKeyword = !hardened.subjectKeywordFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hardened.events == [.otpDetected] || (hardened.events.contains(.newMessage) && !hasDomain && !hasKeyword) {
            hardened.includeSnippet = false
        }
        hardened.cooldownSeconds = WebhookRule.clampedCooldown(hardened.cooldownSeconds)
        return hardened
    }

    private static func isLocalHttpEndpoint(_ lowerUrl: String) -> Bool {
        guard let components = URLComponents(string: lowerUrl),
              let host = components.host?.lowercased() else {
            return false
        }
        return host == "localhost"
            || host == "127.0.0.1"
            || host == "::1"
            || host.hasSuffix(".local")
            || host.hasSuffix(".localhost")
    }

    // MARK: - Natural-Language Rule Compiler

    /// Deterministically compiles an English or Chinese natural-language policy description
    /// into a structured `WebhookAiCompiledRuleDraft`.
    public static func compileDraftLocally(
        prompt: String,
        localeCode: String = "en",
        isDemo: Bool = false
    ) -> WebhookAiCompiledRuleDraft {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let isZh = WebhookAiArchitectL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"

        // 1. Channel inference
        let channel: WebhookChannelKind = {
            if lower.contains("slack") { return .slack }
            if lower.contains("discord") { return .discord }
            if lower.contains("bark") || lower.contains("ios") { return .bark }
            if lower.contains("ntfy") { return .ntfy }
            if lower.contains("json") || lower.contains("hmac") || lower.contains("n8n") || lower.contains("zapier") {
                return .genericJson
            }
            return .slack
        }()

        // 2. Event triggers inference
        var events: Set<WebhookEventKind> = []
        if lower.contains("vip") || lower.contains("supplier") || lower.contains("供应商") || lower.contains("重要") || lower.contains("客户") || lower.contains("老板") {
            events.insert(.vipMessage)
        }
        if lower.contains("otp") || lower.contains("verification") || lower.contains("2fa") || lower.contains("验证码") || lower.contains("动态码") {
            events.insert(.otpDetected)
        }
        if lower.contains("new message") || lower.contains("all mail") || lower.contains("every email") || lower.contains("新邮件") || lower.contains("所有邮件") {
            events.insert(.newMessage)
        }
        if events.isEmpty {
            events = [.vipMessage]
        }

        // 3. Domain filter extraction
        var domains: [String] = []
        if let domainRegex = try? NSRegularExpression(pattern: "(?:@|\\.)?[A-Za-z0-9\\-]+\\.[A-Za-z]{2,}(?:\\.[A-Za-z]{2,})?") {
            let ns = lower as NSString
            for match in domainRegex.matches(in: lower, range: NSRange(location: 0, length: ns.length)) {
                var token = ns.substring(with: match.range)
                if token.hasPrefix("@") { token.removeFirst() }
                if !token.isEmpty && !domains.contains(token) && !token.contains("example.com") {
                    domains.append(token)
                }
            }
        }
        if (lower.contains("japan") || lower.contains("日本") || lower.contains("tokyo") || lower.contains(".jp")) && !domains.contains(".jp") {
            domains.append(".jp")
        }
        if (lower.contains("german") || lower.contains("德国") || lower.contains(".de")) && !domains.contains(".de") {
            domains.append(".de")
        }

        // 4. Keyword filter extraction
        let knownKeywordPairs: [(needle: String, token: String)] = [
            ("customs", "customs"),
            ("delay", "delay"),
            ("invoice", "invoice"),
            ("contract", "contract"),
            ("nda", "NDA"),
            ("renewal", "renewal"),
            ("urgent", "urgent"),
            ("incident", "incident"),
            ("p0", "P0"),
            ("alert", "alert"),
            ("10k", "10k"),
            ("海关", "customs, 海关"),
            ("清关", "清关, customs"),
            ("延迟", "delay, 延迟"),
            ("发票", "invoice, 发票"),
            ("合同", "contract, 合同"),
            ("续签", "renewal, 续签"),
            ("故障", "incident, 故障"),
            ("紧急", "urgent, 紧急"),
        ]
        var keywords: [String] = []
        for pair in knownKeywordPairs where lower.contains(pair.needle) {
            for part in pair.token.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                if !keywords.contains(where: { $0.caseInsensitiveCompare(part) == .orderedSame }) {
                    keywords.append(part)
                }
            }
        }

        // 5. Privacy & cooldown inference
        let explicitNoSnippet = lower.contains("no snippet") || lower.contains("never leak") || lower.contains("不带正文") || lower.contains("绝不附带") || lower.contains("仅标题")
        let explicitIncludeSnippet = !explicitNoSnippet && (lower.contains("snippet") || lower.contains("summary") || lower.contains("摘要"))
        let includeSnippet = events == [.otpDetected] ? false : explicitIncludeSnippet
        let maskOtpCode = !(lower.contains("unmasked otp") || lower.contains("raw otp"))

        var cooldown = events.contains(.newMessage) ? 30 : (events == [.otpDetected] ? 5 : 15)
        if let cdRegex = try? NSRegularExpression(pattern: "(\\d{1,3})\\s*(?:s|sec|seconds|秒)"),
           let match = cdRegex.firstMatch(in: lower, range: NSRange(location: 0, length: (lower as NSString).length)),
           let numRange = Range(match.range(at: 1), in: lower),
           let parsed = Int(lower[numRange]) {
            cooldown = WebhookRule.clampedCooldown(parsed)
        }

        // 6. Rule name & rationale synthesis
        let domainStr = domains.joined(separator: ", ")
        let keywordStr = keywords.joined(separator: ", ")
        let ruleName: String = {
            if events == [.otpDetected] {
                return isZh ? "高危验证码脱敏 → \(channel.localizedTitle(localeCode: localeCode))" : "Masked OTP Guard → \(channel.localizedTitle(localeCode: localeCode))"
            }
            if !domains.isEmpty {
                return isZh ? "\(domains[0]) 重点告警 → \(channel.localizedTitle(localeCode: localeCode))" : "\(domains[0]) Alert → \(channel.localizedTitle(localeCode: localeCode))"
            }
            if !keywords.isEmpty {
                return isZh ? "\(keywords[0]) 告警规则 → \(channel.localizedTitle(localeCode: localeCode))" : "\(keywords[0].capitalized) Alert → \(channel.localizedTitle(localeCode: localeCode))"
            }
            return isZh ? "AI 双语告警 → \(channel.localizedTitle(localeCode: localeCode))" : "AI Bilingual Alert → \(channel.localizedTitle(localeCode: localeCode))"
        }()

        let rationale = isZh
            ? "已编译为 \(channel.localizedTitle(localeCode: localeCode)) 规则，默认开启 OTP 脱敏与 \(cooldown) 秒防洪冷却。"
            : "Compiled for \(channel.localizedTitle(localeCode: localeCode)) with OTP masking enforced and \(cooldown)s flood cooldown."

        let bilingualSummary = isZh
            ? "通道: \(channel.localizedTitle(localeCode: localeCode)) · 事件: \(events.count) 项 · 脱敏 OTP: \(maskOtpCode ? "开启" : "关闭")"
            : "Channel: \(channel.localizedTitle(localeCode: localeCode)) · Events: \(events.count) · Mask OTP: \(maskOtpCode ? "On" : "Off")"

        return WebhookAiCompiledRuleDraft(
            ruleName: ruleName,
            channel: channel,
            events: events,
            senderDomainFilter: domainStr,
            subjectKeywordFilter: keywordStr,
            includeSnippet: includeSnippet,
            maskOtpCode: maskOtpCode,
            cooldownSeconds: cooldown,
            suggestedEndpointUrl: channel.endpointPlaceholder,
            bilingualSummary: bilingualSummary,
            rationale: rationale,
            appliedPresetHint: trimmed.isEmpty ? "default" : String(trimmed.prefix(48)),
            usedLiveAi: false,
            isDemo: isDemo
        )
    }

    /// Merges live AI-translated summary/rationale onto a compiled rule draft.
    public static func mergeAiCompiledDraft(
        _ localDraft: WebhookAiCompiledRuleDraft,
        aiTranslatedSubject: String,
        aiTranslatedBody: String,
        localeCode: String
    ) -> WebhookAiCompiledRuleDraft {
        var updated = localDraft
        let cleanName = aiTranslatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = aiTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanName.isEmpty {
            updated.ruleName = String(cleanName.prefix(64))
        }
        if !cleanBody.isEmpty {
            updated.bilingualSummary = cleanBody
        }
        updated.usedLiveAi = true
        updated.isDemo = false
        return updated
    }

    /// Converts a compiled draft into a ready-to-persist `WebhookRule`, preserving existing endpoint/secret if updating.
    public static func applyCompiledDraft(
        _ draft: WebhookAiCompiledRuleDraft,
        to existingRule: WebhookRule?
    ) -> WebhookRule {
        if var existing = existingRule {
            existing.name = draft.ruleName
            existing.channel = draft.channel
            existing.events = draft.events
            existing.senderDomainFilter = draft.senderDomainFilter
            existing.subjectKeywordFilter = draft.subjectKeywordFilter
            existing.includeSnippet = draft.includeSnippet
            existing.maskOtpCode = draft.maskOtpCode
            existing.cooldownSeconds = WebhookRule.clampedCooldown(draft.cooldownSeconds)
            if existing.endpointUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                existing.endpointUrl = draft.suggestedEndpointUrl.isEmpty
                    ? draft.channel.endpointPlaceholder
                    : draft.suggestedEndpointUrl
            }
            return existing
        }
        return WebhookRule(
            name: draft.ruleName,
            enabled: true,
            channel: draft.channel,
            endpointUrl: draft.suggestedEndpointUrl.isEmpty
                ? draft.channel.endpointPlaceholder
                : draft.suggestedEndpointUrl,
            events: draft.events,
            senderDomainFilter: draft.senderDomainFilter,
            subjectKeywordFilter: draft.subjectKeywordFilter,
            includeSnippet: draft.includeSnippet,
            maskOtpCode: draft.maskOtpCode,
            cooldownSeconds: draft.cooldownSeconds
        )
    }

    // MARK: - Bilingual Channel Payload Renderer

    /// Renders a valid, formatted JSON payload tailored to each `WebhookChannelKind`.
    public static func renderChannelPayloadJson(
        channel: WebhookChannelKind,
        headline: String,
        body: String,
        originalSubject: String,
        sender: String,
        redactedPiiCount: Int,
        format: WebhookAiAlertFormat,
        targetLanguage: WebhookAiAlertLanguage = .en
    ) -> String {
        let stackedBody: String = {
            if format == .bilingualStacked && !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "\(body)\nOriginal Subject: \(originalSubject)"
            }
            return body
        }()

        let piiNote = redactedPiiCount > 0
            ? "PII Shield: \(redactedPiiCount) token(s) redacted"
            : "PII Shield: Verified Clean"

        let object: [String: Any]
        switch channel {
        case .slack:
            object = [
                "text": "\(headline) — \(stackedBody)",
                "blocks": [
                    ["type": "header", "text": ["type": "plain_text", "text": String(headline.prefix(140))]],
                    ["type": "section", "text": ["type": "mrkdwn", "text": "*From:* \(sender)\n\(stackedBody)"]],
                    ["type": "context", "elements": [["type": "mrkdwn", "text": "Plume Mail · \(targetLanguage.shortCode) · \(piiNote)"]]],
                ],
            ]
        case .discord:
            object = [
                "content": headline,
                "embeds": [[
                    "title": headline,
                    "description": stackedBody,
                    "color": 3_890_139,
                    "fields": [["name": "Sender", "value": sender, "inline": true], ["name": "Privacy", "value": piiNote, "inline": true]],
                    "footer": ["text": "Plume Mail AI Bilingual Webhook · \(targetLanguage.shortCode)"],
                ]],
            ]
        case .bark:
            object = ["title": headline, "body": "\(sender)\n\(stackedBody)", "group": "Plume Mail", "level": "timeSensitive"]
        case .ntfy:
            object = ["topic": "plume-alerts", "title": headline, "message": "\(sender)\n\(stackedBody)", "priority": 4, "tags": ["envelope", "shield"]]
        case .genericJson:
            var payload: [String: Any] = [
                "event": "ai_bilingual_alert", "channel": channel.rawValue, "target_language": targetLanguage.rawValue,
                "format": format.rawValue, "sender": sender, "localized_headline": headline,
                "localized_summary": body, "redacted_pii_count": redactedPiiCount, "hmac_ready": true,
            ]
            if format == .bilingualStacked { payload["source_subject"] = originalSubject }
            object = payload
        }

        if let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
           let json = String(data: data, encoding: .utf8) {
            return json
        }
        return "{}"
    }

    // MARK: - SQLite KV Cache Helpers

    public static func cacheKey(
        ruleId: String, sampleId: String, sampleText: String,
        targetLanguage: WebhookAiAlertLanguage, format: WebhookAiAlertFormat,
        channel: WebhookChannelKind, glossaryFingerprint: String
    ) -> String {
        let material = [ruleId, sampleId, sampleText, targetLanguage.rawValue, format.rawValue, channel.rawValue, glossaryFingerprint].joined(separator: "|")
        return "webhook_ai_architect:v1:\(fnv1a64Hex(material))"
    }

    public static func encodePreview(_ preview: WebhookAiLocalizedAlertPreview) -> String? {
        guard !preview.isDemo else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(preview) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodePreview(from json: String) -> WebhookAiLocalizedAlertPreview? {
        guard let data = json.data(using: .utf8),
              var decoded = try? JSONDecoder().decode(WebhookAiLocalizedAlertPreview.self, from: data),
              !decoded.isDemo else {
            return nil
        }
        decoded.fromCache = true
        return decoded
    }

    private static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    // MARK: - Language Detection Helper

    public static func detectedSourceLanguageLabel(for text: String, localeCode: String) -> String {
        if let code = EmailTranslationHelper.detectSourceLanguageIdentifier(for: text) {
            return TranslationTargetLanguage.from(code: code).nativeName
        }
        return WebhookAiArchitectL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "自动识别" : "Auto"
    }

    // MARK: - Demo Fixtures

    public static func demoSampleEmails(localeCode: String = "en") -> [WebhookAiSampleEmail] {
        [
            WebhookAiSampleEmail(
                id: "demo-sample-tokyo-customs",
                senderName: "Kenji Takahashi (Tokyo Logistics)",
                senderAddress: "k.takahashi@nikko-freight.jp",
                subject: "【至急】横浜港 通関保留・請求書 #INV-2027-884 ($18,400)",
                snippet: "横浜港で通関保留が発生しました。確認コード 482910 を入力し、振込先 DE89370400440532013000 へ本日中にご対応ください。API Token: sk-demo998877665544.",
                isVip: true,
                otpCode: "482910",
                isDemo: true
            ),
            WebhookAiSampleEmail(
                id: "demo-sample-munich-nda",
                senderName: "Clara Weber (Munich Legal)",
                senderAddress: "c.weber@alpen-tech.de",
                subject: "Dringend: Vertragsnachtrag & NDA-Unterzeichnung bis 17:00 Uhr",
                snippet: "Bitte prüfen Sie die aktualisierte NDA-Klausel und bestätigen Sie den Freigabecode 739204 vor 17:00 MEZ.",
                isVip: true,
                otpCode: "739204",
                isDemo: true
            ),
            WebhookAiSampleEmail(
                id: "demo-sample-github-otp",
                senderName: "GitHub Security",
                senderAddress: "noreply@github.com",
                subject: "[GitHub] Sudo verification code & PAT rotation notice",
                snippet: "Your verification code is 619420. Token ghp_demoAbCdEf1234567890 was flagged for rotation.",
                isVip: false,
                otpCode: "619420",
                isDemo: true
            ),
        ]
    }

    public static func demoLocalizedPreview(
        sample: WebhookAiSampleEmail,
        channel: WebhookChannelKind,
        targetLanguage: WebhookAiAlertLanguage,
        format: WebhookAiAlertFormat,
        glossaryCount: Int = 3,
        localeCode: String = "en"
    ) -> WebhookAiLocalizedAlertPreview {
        let (redactedSnippet, piiCount) = redactSensitivePii(in: sample.snippet)
        let sourceLang = detectedSourceLanguageLabel(for: "\(sample.subject)\n\(sample.snippet)", localeCode: localeCode)

        let (headline, body) = demoLocalizedCopy(
            sampleId: sample.id,
            fallbackSubject: sample.subject,
            fallbackBody: redactedSnippet,
            targetLanguage: targetLanguage
        )

        let json = renderChannelPayloadJson(
            channel: channel,
            headline: headline,
            body: body,
            originalSubject: sample.subject,
            sender: "\(sample.senderName) <\(sample.senderAddress)>",
            redactedPiiCount: piiCount,
            format: format,
            targetLanguage: targetLanguage
        )

        return WebhookAiLocalizedAlertPreview(
            channel: channel,
            targetLanguage: targetLanguage,
            format: format,
            sourceLanguage: sourceLang,
            localizedHeadline: headline,
            localizedBody: body,
            originalSubject: sample.subject,
            senderLabel: "\(sample.senderName) <\(sample.senderAddress)>",
            redactedPiiCount: piiCount,
            renderedPayloadJson: json,
            glossaryAppliedCount: glossaryCount,
            usedLiveAi: false,
            fromCache: false,
            isDemo: true
        )
    }

    private static func demoLocalizedCopy(
        sampleId: String,
        fallbackSubject: String,
        fallbackBody: String,
        targetLanguage: WebhookAiAlertLanguage
    ) -> (headline: String, body: String) {
        if sampleId == "demo-sample-tokyo-customs" {
            switch targetLanguage {
            case .zhHans:
                return (
                    "🚨 VIP 紧急告警：横滨港清关扣留 · 发票 #INV-2027-884 ($18,400)",
                    "日本供应商来信：横滨港发生清关扣留，请于今日处理。敏感凭据已脱敏（验证码 48•••• · [REDACTED_IBAN] · [REDACTED_TOKEN]）。"
                )
            case .en:
                return (
                    "🚨 VIP Urgent: Yokohama Customs Hold · Invoice #INV-2027-884 ($18,400)",
                    "Tokyo Logistics reports a customs hold at Yokohama Port requiring action today. Sensitive data scrubbed (Code 48•••• · [REDACTED_IBAN] · [REDACTED_TOKEN])."
                )
            case .ja:
                return (
                    "🚨 VIP 緊急通知：横浜港 通関保留・請求書 #INV-2027-884 ($18,400)",
                    "横浜港にて通関保留が発生しました。機密情報（48••••・[REDACTED_IBAN]・[REDACTED_TOKEN]）は自動マスク済みです。"
                )
            case .ko:
                return (
                    "🚨 VIP 긴급 알림: 요코하마항 통관 보류 · 인보이스 #INV-2027-884 ($18,400)",
                    "도쿄 물류팀에서 요코하마항 통관 보류를 보고했습니다. 민감 정보(48•••• · [REDACTED_IBAN])는 마스킹되었습니다."
                )
            case .de:
                return (
                    "🚨 VIP Eilig: Zollstopp Yokohama · Rechnung #INV-2027-884 ($18,400)",
                    "Tokyo Logistics meldet einen Zollstopp im Hafen Yokohama. Sensible Daten wurden geschwärzt (48•••• · [REDACTED_IBAN])."
                )
            case .fr:
                return (
                    "🚨 VIP Urgent : Blocage douanier Yokohama · Facture #INV-2027-884 ($18,400)",
                    "Tokyo Logistics signale un blocage en douane à Yokohama. Données sensibles masquées (48•••• · [REDACTED_IBAN])."
                )
            case .es:
                return (
                    "🚨 VIP Urgente: Retención aduanera Yokohama · Factura #INV-2027-884 ($18,400)",
                    "Tokyo Logistics informa una retención en aduana en Yokohama. Datos sensibles ocultos (48•••• · [REDACTED_IBAN])."
                )
            }
        }

        if sampleId == "demo-sample-munich-nda" {
            switch targetLanguage {
            case .zhHans:
                return (
                    "⚠️ 德语合同告警：NDA 与合同补充条款需今日 17:00 前签署",
                    "慕尼黑法务团队要求审阅最新 NDA 条款并确认授权（验证码已脱敏 73••••）。"
                )
            case .en:
                return (
                    "⚠️ Legal Alert: Contract Addendum & NDA Signature Due 17:00 CET",
                    "Munich Legal requests review of the updated NDA clause before 17:00 CET (Code redacted: 73••••)."
                )
            default:
                return (fallbackSubject, fallbackBody)
            }
        }

        if sampleId == "demo-sample-github-otp" {
            switch targetLanguage {
            case .zhHans:
                return (
                    "🔐 安全告警：GitHub 二次验证与 PAT 令牌轮换通知",
                    "检测到安全验证码（已脱敏 61••••）及令牌轮换提醒（[REDACTED_TOKEN]）。"
                )
            case .en:
                return (
                    "🔐 Security Alert: GitHub Verification & PAT Rotation",
                    "Verification code detected (masked 61••••) alongside token rotation notice ([REDACTED_TOKEN])."
                )
            default:
                return (fallbackSubject, fallbackBody)
            }
        }

        return (fallbackSubject, fallbackBody)
    }

    public static func demoCompiledDraft(
        prompt: String,
        localeCode: String = "en"
    ) -> WebhookAiCompiledRuleDraft {
        var draft = compileDraftLocally(prompt: prompt, localeCode: localeCode, isDemo: true)
        draft.isDemo = true
        return draft
    }

    public static func demoAuditReport(
        for rule: WebhookRule,
        sampleText: String = "",
        localeCode: String = "en"
    ) -> WebhookAiRuleAuditReport {
        auditRule(rule, sampleText: sampleText, localeCode: localeCode, isDemo: true)
    }
}
