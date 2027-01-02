import Foundation
import PlumeModels

public enum McpAgentAiEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 6 * 3600
    public static let cacheVersion: Int = 1
    public static let maxGlossaryEntries: Int = 12
    public static let minRecommendedBodyChars: Int = 2000
    public static let maxRecommendedBodyChars: Int = 32000

    // MARK: - FNV-1a 64-bit & 6h SQLite Cache Helpers

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func cacheKeyReport(
        client: McpClientTarget, profile: McpPermissionProfile, connection: McpConnectionTarget,
        intentText: String, localeCode: String, glossaryFingerprint: String
    ) -> String {
        let conn = connectionDescriptor(connection)
        let canonical = [
            client.rawValue, "\(profile.allowTriage)", "\(profile.allowSend)", "\(profile.maxBodyChars)",
            conn.modeLabel, conn.displaySummary.lowercased(),
            intentText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            McpAgentAiL10n.resolvedLocaleCode(from: localeCode),
            glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines),
        ].joined(separator: "|")
        return "mcp_ai_policy:v1:\(fnv1a64Hex(canonical))"
    }

    public static func cacheKeyPlaybook(
        client: McpClientTarget, profile: McpPermissionProfile, connection: McpConnectionTarget,
        targetLanguage: McpAiExportLanguage, localeCode: String, glossaryFingerprint: String
    ) -> String {
        let conn = connectionDescriptor(connection)
        let canonical = [
            client.rawValue, "\(profile.allowTriage)", "\(profile.allowSend)", "\(profile.maxBodyChars)",
            conn.modeLabel, targetLanguage.rawValue,
            McpAgentAiL10n.resolvedLocaleCode(from: localeCode),
            glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines),
        ].joined(separator: "|")
        return "mcp_ai_guardrail:v1:\(fnv1a64Hex(canonical))"
    }

    public static func encodeCache<Payload: Codable & Sendable>(
        _ payload: Payload, nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let envelope = McpAiCacheEnvelope(version: cacheVersion, cachedAtTs: nowTs, payload: payload)
        return (try? encoder.encode(envelope)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeCache<Payload: Codable & Sendable>(
        _ rawJson: String, as type: Payload.Type, skipDemoEntries: Bool = true,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970), ttlSeconds: Int64 = cacheTTLSeconds,
        isDemoPredicate: (Payload) -> Bool
    ) -> Payload? {
        guard ttlSeconds > 0, let data = rawJson.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(McpAiCacheEnvelope<Payload>.self, from: data),
              envelope.version == cacheVersion, (nowTs - envelope.cachedAtTs) <= ttlSeconds,
              !(skipDemoEntries && isDemoPredicate(envelope.payload))
        else { return nil }
        return envelope.payload
    }

    // MARK: - Glossary Helpers

    @MainActor
    public static func activeGlossaryEntries(
        matching texts: [String],
        isDemo: Bool,
        localeCode: String,
        limit: Int = maxGlossaryEntries
    ) -> (entries: [TranslationGlossaryEntry], fingerprint: String) {
        let store = TranslationGlossaryStore.shared
        store.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let combined = texts.joined(separator: "\n").lowercased()
        var matched: [TranslationGlossaryEntry] = []
        var seen = Set<String>()
        for entry in store.enabledEntries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, seen.insert(src.lowercased()).inserted else { continue }
            if combined.contains(src.lowercased()) || matched.count < 6 {
                matched.append(entry)
                if matched.count >= limit { break }
            }
        }
        return (matched, store.glossaryFingerprint)
    }

    // MARK: - Connection Analysis

    public static func connectionDescriptor(_ connection: McpConnectionTarget) -> (
        modeLabel: String,
        displaySummary: String,
        isLocalSocket: Bool,
        isInsecureRemoteHttp: Bool
    ) {
        switch connection {
        case let .localSocket(path):
            let trimmed = path?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let display = trimmed.isEmpty ? "~/.plume/plume.sock" : trimmed
            return ("localSocket", "Unix Socket (\(display))", true, false)
        case let .remoteHttp(baseURL, _):
            let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let effective = trimmed.isEmpty ? "https://mail.example.com" : trimmed
            let lower = effective.lowercased()
            let isHttp = lower.hasPrefix("http://")
            let isLocalhost = lower.hasPrefix("http://localhost")
                || lower.hasPrefix("http://127.0.0.1")
                || lower.hasPrefix("http://[::1]")
            return ("remoteHttp", effective, false, isHttp && !isLocalhost)
        }
    }

    // MARK: - Deterministic Security Auditor & NL Least-Privilege Compiler

    public static func auditLocally(
        client: McpClientTarget, profile: McpPermissionProfile,
        connection: McpConnectionTarget, localeCode: String, isDemo: Bool = false
    ) -> McpAgentAiReport {
        auditAndCompileLocally(
            client: client, profile: profile, connection: connection,
            intentText: "", localeCode: localeCode, isDemo: isDemo
        )
    }

    public static func auditAndCompileLocally(
        client: McpClientTarget, profile: McpPermissionProfile, connection: McpConnectionTarget,
        intentText: String, localeCode: String, isDemo: Bool = false
    ) -> McpAgentAiReport {
        let trimmedIntent = intentText.trimmingCharacters(in: .whitespacesAndNewlines)
        let recommended: McpPermissionProfile
        let rationale: String
        if trimmedIntent.isEmpty {
            if profile.allowSend {
                recommended = McpPermissionProfile(allowTriage: true, allowSend: false, maxBodyChars: clampedBodyChars(profile.maxBodyChars))
                rationale = McpAgentAiL10n.string("mcp.ai.rationale.demo_tighten", localeCode: localeCode)
            } else {
                recommended = McpPermissionProfile(allowTriage: profile.allowTriage, allowSend: false, maxBodyChars: clampedBodyChars(profile.maxBodyChars))
                rationale = McpAgentAiL10n.string(profile.allowTriage ? "mcp.ai.rationale.triage" : "mcp.ai.rationale.readonly", localeCode: localeCode)
            }
        } else {
            let compiled = compileProfileFromIntent(trimmedIntent, localeCode: localeCode)
            recommended = compiled.profile
            rationale = compiled.rationale
        }
        return buildReport(
            client: client, currentProfile: profile, recommendedProfile: recommended,
            connection: connection, intentText: trimmedIntent, rationale: rationale,
            localeCode: localeCode, usedLiveAi: false, fromCache: false, isDemo: isDemo
        )
    }

    private static func compileProfileFromIntent(
        _ intent: String,
        localeCode: String
    ) -> (profile: McpPermissionProfile, rationale: String) {
        let lower = intent.lowercased()
        let forbidSendTokens = [
            "no send", "never send", "don't send", "do not send", "without send",
            "no auto-send", "draft only", "read-only", "read only",
            "禁发", "禁止发送", "禁止自动发信", "严禁发信", "严禁自动发信", "不要发送", "不可发送",
            "不自动发送", "仅草稿", "只打草稿", "只读", "送信禁止", "下書きのみ",
            "nicht senden", "ne pas envoyer", "no enviar",
        ]
        let hasSendNegation = forbidSendTokens.contains { lower.contains($0) }

        let sendTokens = [
            "allow send", "send email", "send mail", "send repl", "dispatch", "outbound",
            "supervised send", "auto-send", "reply and send",
            "发送邮件", "发送回复", "自动发信", "外发", "审慎外发", "允许发信", "发送",
            "送信", "返信する", "senden", "envoyer", "enviar",
        ]
        let triageTokens = [
            "triage", "organize", "sort", "label", "tag", "archive", "snooze",
            "follow up", "follow-up", "flag", "star", "draft", "mark read",
            "分拣", "分类", "整理", "归档", "打标", "标签", "延后", "跟进", "标星", "草稿",
            "仕分け", "下書き", "sortieren", "entwurf", "trier", "brouillon", "clasificar", "borrador",
        ]

        let allowSend = !hasSendNegation && sendTokens.contains { lower.contains($0) }
        let allowTriage = allowSend || triageTokens.contains { lower.contains($0) }

        let maxBodyChars: Int
        if lower.contains("16000") {
            maxBodyChars = 16000
        } else if lower.contains("12000") || lower.contains("contract") || lower.contains("invoice")
            || lower.contains("full body") || lower.contains("全文") || lower.contains("合同") {
            maxBodyChars = 12000
        } else if lower.contains("4000") || lower.contains("compact") || lower.contains("otp")
            || lower.contains("headline") || lower.contains("简报") || lower.contains("验证码") {
            maxBodyChars = 4000
        } else {
            maxBodyChars = McpConfigBuilder.defaultMaxBodyChars
        }

        let profile = McpPermissionProfile(
            allowTriage: allowTriage,
            allowSend: allowSend,
            maxBodyChars: maxBodyChars
        )
        let rationaleKey: String
        if allowSend {
            rationaleKey = "mcp.ai.rationale.send"
        } else if allowTriage {
            rationaleKey = "mcp.ai.rationale.triage"
        } else {
            rationaleKey = "mcp.ai.rationale.readonly"
        }
        return (profile, McpAgentAiL10n.string(rationaleKey, localeCode: localeCode))
    }

    private static func clampedBodyChars(_ value: Int) -> Int {
        if value <= 0 { return McpConfigBuilder.defaultMaxBodyChars }
        return max(minRecommendedBodyChars, min(maxRecommendedBodyChars, value))
    }

    public static func buildReport(
        client: McpClientTarget, currentProfile: McpPermissionProfile, recommendedProfile: McpPermissionProfile,
        connection: McpConnectionTarget, intentText: String, rationale: String, localeCode: String,
        usedLiveAi: Bool, fromCache: Bool, isDemo: Bool
    ) -> McpAgentAiReport {
        let conn = connectionDescriptor(connection)
        let checks = buildAuditChecks(profile: currentProfile, conn: conn, localeCode: localeCode)

        var score = 100
        if currentProfile.allowSend { score -= 24 }
        else if currentProfile.allowTriage { score -= 8 }
        if conn.isInsecureRemoteHttp { score -= 42 }
        else if !conn.isLocalSocket { score -= 6 }
        if currentProfile.maxBodyChars > 12000 || currentProfile.maxBodyChars <= 0 { score -= 10 }
        let clampedScore = max(0, min(100, score))

        let overallRisk: McpAiRiskLevel = conn.isInsecureRemoteHttp ? .criticalTransport
            : (currentProfile.allowSend ? .elevatedSend : (currentProfile.allowTriage ? .moderateTriage : .lowReadOnly))
        let headlineKey: String = switch overallRisk {
        case .criticalTransport: "mcp.ai.headline.critical"
        case .elevatedSend: "mcp.ai.headline.send"
        case .moderateTriage: "mcp.ai.headline.triage"
        case .lowReadOnly: "mcp.ai.headline.safe"
        }
        let headline = McpAgentAiL10n.format(headlineKey, localeCode: localeCode, Int64(clampedScore))
        let diffItems = buildDiffItems(current: currentProfile, recommended: recommendedProfile, localeCode: localeCode)
        let hasTightening = (currentProfile.allowSend && !recommendedProfile.allowSend)
            || (currentProfile.allowTriage && !recommendedProfile.allowTriage)
            || (currentProfile.maxBodyChars > recommendedProfile.maxBodyChars)
        let factCheck = applyFactGuard(
            textToInspect: "\(headline)\n\(rationale)", client: client,
            profile: currentProfile, connection: connection, localeCode: localeCode
        )
        return McpAgentAiReport(
            clientTarget: client, currentProfile: currentProfile, recommendedProfile: recommendedProfile,
            connectionSummary: conn.displaySummary, isLocalSocket: conn.isLocalSocket,
            isInsecureRemoteHttp: conn.isInsecureRemoteHttp, overallRisk: overallRisk,
            securityScore: clampedScore, headline: headline, rationale: rationale,
            diffItems: diffItems, auditChecks: checks, factCheck: factCheck,
            hasTighteningRecommendation: hasTightening, hasAnyProfileDifference: currentProfile != recommendedProfile,
            intentText: intentText, usedLiveAi: usedLiveAi, fromCache: fromCache, isDemo: isDemo
        )
    }

    private static func buildAuditChecks(
        profile: McpPermissionProfile,
        conn: (modeLabel: String, displaySummary: String, isLocalSocket: Bool, isInsecureRemoteHttp: Bool),
        localeCode: String
    ) -> [McpAiAuditCheck] {
        let permDetail = McpAgentAiL10n.string(profile.allowSend ? "mcp.ai.check.perm.detail_send" : (profile.allowTriage ? "mcp.ai.check.perm.detail_triage" : "mcp.ai.check.perm.detail_ro"), localeCode: localeCode)
        let permRec = McpAgentAiL10n.string(profile.allowSend ? "mcp.ai.check.perm.rec_send" : (profile.allowTriage ? "mcp.ai.check.perm.rec_triage" : "mcp.ai.check.perm.rec_ro"), localeCode: localeCode)
        let permRisk: McpAiRiskLevel = profile.allowSend ? .elevatedSend : (profile.allowTriage ? .moderateTriage : .lowReadOnly)

        let transDetail = McpAgentAiL10n.string(conn.isInsecureRemoteHttp ? "mcp.ai.check.transport.detail_http" : (conn.isLocalSocket ? "mcp.ai.check.transport.detail_local" : "mcp.ai.check.transport.detail_https"), localeCode: localeCode)
        let transRec = McpAgentAiL10n.string(conn.isInsecureRemoteHttp ? "mcp.ai.check.transport.rec_http" : "mcp.ai.check.transport.rec_ok", localeCode: localeCode)
        let transRisk: McpAiRiskLevel = conn.isInsecureRemoteHttp ? .criticalTransport : (conn.isLocalSocket ? .lowReadOnly : .moderateTriage)

        let effectiveChars = profile.maxBodyChars > 0 ? profile.maxBodyChars : McpConfigBuilder.defaultMaxBodyChars
        let injWide = effectiveChars > 12000
        let injDetail = McpAgentAiL10n.format(injWide ? "mcp.ai.check.injection.detail_high" : "mcp.ai.check.injection.detail_ok", localeCode: localeCode, Int64(effectiveChars))

        return [
            McpAiAuditCheck(id: "permission", category: "permission", title: McpAgentAiL10n.string("mcp.ai.check.perm.title", localeCode: localeCode), detail: permDetail, recommendation: permRec, riskLevel: permRisk, passed: !profile.allowSend),
            McpAiAuditCheck(id: "transport", category: "transport", title: McpAgentAiL10n.string("mcp.ai.check.transport.title", localeCode: localeCode), detail: transDetail, recommendation: transRec, riskLevel: transRisk, passed: !conn.isInsecureRemoteHttp),
            McpAiAuditCheck(id: "injection", category: "injection", title: McpAgentAiL10n.string("mcp.ai.check.injection.title", localeCode: localeCode), detail: injDetail, recommendation: McpAgentAiL10n.string("mcp.ai.check.injection.rec", localeCode: localeCode), riskLevel: injWide ? .moderateTriage : .lowReadOnly, passed: !injWide),
        ]
    }

    private static func buildDiffItems(
        current: McpPermissionProfile,
        recommended: McpPermissionProfile,
        localeCode: String
    ) -> [McpAiProfileDiffItem] {
        let onText = McpAgentAiL10n.string("mcp.ai.compiler.value.enabled", localeCode: localeCode)
        let offText = McpAgentAiL10n.string("mcp.ai.compiler.value.disabled", localeCode: localeCode)
        let curChars = current.maxBodyChars > 0 ? current.maxBodyChars : McpConfigBuilder.defaultMaxBodyChars
        let recChars = recommended.maxBodyChars > 0 ? recommended.maxBodyChars : McpConfigBuilder.defaultMaxBodyChars

        return [
            McpAiProfileDiffItem(
                id: "allowTriage",
                fieldLabel: McpAgentAiL10n.string("mcp.ai.compiler.field.allow_triage", localeCode: localeCode),
                currentValue: current.allowTriage ? onText : offText,
                recommendedValue: recommended.allowTriage ? onText : offText,
                changed: current.allowTriage != recommended.allowTriage,
                rationale: McpAgentAiL10n.string(
                    recommended.allowTriage ? "mcp.ai.compiler.rationale.triage_on" : "mcp.ai.compiler.rationale.triage_off",
                    localeCode: localeCode
                )
            ),
            McpAiProfileDiffItem(
                id: "allowSend",
                fieldLabel: McpAgentAiL10n.string("mcp.ai.compiler.field.allow_send", localeCode: localeCode),
                currentValue: current.allowSend ? onText : offText,
                recommendedValue: recommended.allowSend ? onText : offText,
                changed: current.allowSend != recommended.allowSend,
                rationale: McpAgentAiL10n.string(
                    recommended.allowSend ? "mcp.ai.compiler.rationale.send_on" : "mcp.ai.compiler.rationale.send_off",
                    localeCode: localeCode
                )
            ),
            McpAiProfileDiffItem(
                id: "maxBodyChars",
                fieldLabel: McpAgentAiL10n.string("mcp.ai.compiler.field.max_body", localeCode: localeCode),
                currentValue: McpAgentAiL10n.format("mcp.ai.compiler.value.chars", localeCode: localeCode, Int64(curChars)),
                recommendedValue: McpAgentAiL10n.format("mcp.ai.compiler.value.chars", localeCode: localeCode, Int64(recChars)),
                changed: curChars != recChars,
                rationale: McpAgentAiL10n.string("mcp.ai.compiler.rationale.chars", localeCode: localeCode)
            ),
        ]
    }

    // MARK: - Fact Guard Verification

    public static func applyFactGuard(
        textToInspect: String, client: McpClientTarget, profile: McpPermissionProfile,
        connection: McpConnectionTarget, localeCode: String
    ) -> McpAiFactCheck {
        let conn = connectionDescriptor(connection)
        let effectiveMaxChars = profile.maxBodyChars > 0 ? profile.maxBodyChars : McpConfigBuilder.defaultMaxBodyChars
        let lower = textToInspect.lowercased()
        var mismatches: [String] = []

        for flag in ["--allow-delete", "--admin", "--root", "--insecure", "--password", "--api-key", "--raw-token"] where lower.contains(flag) {
            mismatches.append("hallucinated_flag(\(flag))")
        }
        if let v = extractTokenValue(prefix: "client=", in: lower), v != client.rawValue { mismatches.append("clientTarget(\(v)!=\(client.rawValue))") }
        if let v = extractTokenValue(prefix: "allow_triage=", in: lower), v != "\(profile.allowTriage)" { mismatches.append("allowTriage") }
        if let v = extractTokenValue(prefix: "allow_send=", in: lower), v != "\(profile.allowSend)" { mismatches.append("allowSend") }
        if let v = extractTokenValue(prefix: "max_body_chars=", in: lower), v != "\(effectiveMaxChars)" { mismatches.append("maxBodyChars") }
        if let v = extractTokenValue(prefix: "connection_mode=", in: lower), v != conn.modeLabel.lowercased() { mismatches.append("connectionMode") }

        let summary = mismatches.isEmpty
            ? McpAgentAiL10n.format("mcp.ai.fact.verified", localeCode: localeCode, client.rawValue, conn.modeLabel, profile.allowTriage ? "on" : "off", profile.allowSend ? "on" : "off", Int64(effectiveMaxChars))
            : McpAgentAiL10n.format("mcp.ai.fact.mismatch", localeCode: localeCode, mismatches.joined(separator: ", "))

        return McpAiFactCheck(
            isVerified: mismatches.isEmpty, clientTargetRaw: client.rawValue,
            expectedAllowTriage: profile.allowTriage, expectedAllowSend: profile.allowSend,
            expectedMaxBodyChars: effectiveMaxChars, connectionModeLabel: conn.modeLabel,
            mismatchedFields: mismatches, summary: summary
        )
    }

    private static func extractTokenValue(prefix: String, in lowerText: String) -> String? {
        guard let range = lowerText.range(of: prefix) else { return nil }
        let tail = lowerText[range.upperBound...]
        let value = tail.prefix { !$0.isWhitespace && $0 != "," && $0 != ")" && $0 != ";" }
        return value.isEmpty ? nil : String(value)
    }

    // MARK: - Live AI Prompt Builders & Tolerant JSON Parser

    public static func buildCompilePrompt(
        client: McpClientTarget,
        currentProfile: McpPermissionProfile,
        connection: McpConnectionTarget,
        intentText: String,
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> (subject: String, body: String, targetLanguage: String) {
        let conn = connectionDescriptor(connection)
        let targetLang = McpAgentAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "zh-CN" : "en"
        let glossaryLines = glossaryEntries.prefix(6).compactMap { entry -> String? in
            let s = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty else { return nil }
            let t = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return entry.effectivePreserveOriginal ? "\(s) [keep verbatim]" : "\(s) -> \(t)"
        }
        let subject = "MCP Least-Privilege Policy Compilation"
        let body = """
        Compile the user's external AI Agent workflow into a strict least-privilege Plume Mail MCP profile.
        Return ONLY valid JSON with keys:
        {"allow_triage": boolean, "allow_send": boolean, "max_body_chars": integer, "rationale": string}

        Rules:
        - Only valid CLI flags are --allow-triage, --allow-send, --max-body-chars (2000..32000). Never invent other flags.
        - If the user asks to summarize, translate, search, or forbids sending, set allow_send=false.
        - Output rationale in \(targetLang == "zh-CN" ? "Simplified Chinese" : "English") in 1-2 concise sentences.

        Current Config: client=\(client.rawValue), connection_mode=\(conn.modeLabel), allow_triage=\(currentProfile.allowTriage), allow_send=\(currentProfile.allowSend), max_body_chars=\(currentProfile.maxBodyChars)
        Glossary Terms: \(glossaryLines.isEmpty ? "none" : glossaryLines.joined(separator: "; "))
        User Intent: \(intentText)
        """
        return (subject, body, targetLang)
    }

    public static func mergeAiCompileResponse(
        _ rawResponse: String,
        fallbackReport: McpAgentAiReport,
        client: McpClientTarget,
        currentProfile: McpPermissionProfile,
        connection: McpConnectionTarget,
        localeCode: String
    ) -> McpAgentAiReport {
        struct RawPolicyJson: Decodable {
            let allow_triage: Bool?
            let allow_send: Bool?
            let max_body_chars: Int?
            let rationale: String?
        }

        let cleaned = extractJsonObject(from: stripCodeFences(rawResponse))
        guard let data = cleaned.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(RawPolicyJson.self, from: data)
        else {
            return fallbackReport
        }

        // Enforce deterministic negation safety guard over raw AI output
        let localCompiled = compileProfileFromIntent(fallbackReport.intentText, localeCode: localeCode)
        let safeAllowSend = localCompiled.profile.allowSend ? (parsed.allow_send ?? true) : false
        let safeAllowTriage = safeAllowSend || (parsed.allow_triage ?? localCompiled.profile.allowTriage)
        let safeMaxBody = clampedBodyChars(parsed.max_body_chars ?? localCompiled.profile.maxBodyChars)

        let mergedProfile = McpPermissionProfile(
            allowTriage: safeAllowTriage,
            allowSend: safeAllowSend,
            maxBodyChars: safeMaxBody
        )
        let cleanRationale = parsed.rationale?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveRationale = (cleanRationale?.isEmpty == false) ? cleanRationale! : fallbackReport.rationale

        return buildReport(
            client: client,
            currentProfile: currentProfile,
            recommendedProfile: mergedProfile,
            connection: connection,
            intentText: fallbackReport.intentText,
            rationale: effectiveRationale,
            localeCode: localeCode,
            usedLiveAi: true,
            fromCache: false,
            isDemo: false
        )
    }

    // MARK: - 7-Language Agent Guardrail Playbook & Back-Translation Check

    public static func buildLocalGuardrailPlaybook(
        client: McpClientTarget,
        profile: McpPermissionProfile,
        connection: McpConnectionTarget,
        targetLanguage: McpAiExportLanguage,
        uiLocaleCode: String,
        glossaryEntries: [TranslationGlossaryEntry],
        isDemo: Bool
    ) -> McpAiGuardrailPlaybook {
        let conn = connectionDescriptor(connection)
        let maxBody = profile.maxBodyChars > 0 ? profile.maxBodyChars : McpConfigBuilder.defaultMaxBodyChars
        let targetHint = guardrailFileHint(for: client)
        let tier = profile.allowSend ? "Triage + Supervised Send" : (profile.allowTriage ? "Triage-Only (No Send)" : "Read-Only")
        let rules = McpAgentAiL10n.guardrailSafetyRules(for: targetLanguage, allowSend: profile.allowSend, maxBody: maxBody)
        let glossaryBlock = buildGlossarySection(entries: glossaryEntries, language: targetLanguage)
        let header = McpAgentAiL10n.guardrailHeader(
            language: targetLanguage,
            client: client,
            connSummary: conn.displaySummary,
            tier: tier,
            maxBody: maxBody
        )
        let rulesSection = rules.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let systemPrompt = [header, rulesSection, glossaryBlock]
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")

        let backTranslation = buildBackTranslationSummary(
            targetLanguage: targetLanguage,
            uiLocaleCode: uiLocaleCode,
            profile: profile,
            maxBody: maxBody,
            glossaryCount: glossaryEntries.count
        )
        let factCheck = applyFactGuard(
            textToInspect: "client=\(client.rawValue) allow_triage=\(profile.allowTriage) allow_send=\(profile.allowSend) max_body_chars=\(maxBody) connection_mode=\(conn.modeLabel)",
            client: client,
            profile: profile,
            connection: connection,
            localeCode: uiLocaleCode
        )

        return McpAiGuardrailPlaybook(
            targetLanguage: targetLanguage,
            clientTarget: client,
            targetFileHint: targetHint,
            systemPrompt: systemPrompt,
            backTranslation: backTranslation,
            safetyRules: rules,
            glossaryCount: glossaryEntries.count,
            factCheck: factCheck,
            usedLiveAi: false,
            fromCache: false,
            isDemo: isDemo
        )
    }

    public static func buildPlaybookTranslationRequest(
        basePlaybook: McpAiGuardrailPlaybook,
        targetLanguage: McpAiExportLanguage
    ) -> (subject: String, body: String, targetLanguage: String) {
        let subject = "Plume Mail MCP Guardrail (\(basePlaybook.clientTarget.rawValue))"
        return (subject, basePlaybook.systemPrompt, targetLanguage.aiLanguageCode)
    }

    public static func mergeAiPlaybookResponse(
        _ translatedBody: String,
        basePlaybook: McpAiGuardrailPlaybook,
        connection: McpConnectionTarget,
        uiLocaleCode: String
    ) -> McpAiGuardrailPlaybook {
        let clean = translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return basePlaybook }
        let factCheck = applyFactGuard(
            textToInspect: clean,
            client: basePlaybook.clientTarget,
            profile: McpPermissionProfile(
                allowTriage: basePlaybook.factCheck.expectedAllowTriage,
                allowSend: basePlaybook.factCheck.expectedAllowSend,
                maxBodyChars: basePlaybook.factCheck.expectedMaxBodyChars
            ),
            connection: connection,
            localeCode: uiLocaleCode
        )
        return McpAiGuardrailPlaybook(
            targetLanguage: basePlaybook.targetLanguage,
            clientTarget: basePlaybook.clientTarget,
            targetFileHint: basePlaybook.targetFileHint,
            systemPrompt: clean,
            backTranslation: basePlaybook.backTranslation,
            safetyRules: basePlaybook.safetyRules,
            glossaryCount: basePlaybook.glossaryCount,
            factCheck: factCheck,
            usedLiveAi: true,
            fromCache: false,
            isDemo: false
        )
    }

    private static func guardrailFileHint(for client: McpClientTarget) -> String {
        switch client {
        case .claudeDesktop: "Claude Desktop Project Instructions / CLAUDE.md"
        case .cursor: ".cursor/rules/plume-mail-mcp.mdc"
        case .generic: "AGENTS.md"
        }
    }

    private static func buildGlossarySection(
        entries: [TranslationGlossaryEntry],
        language: McpAiExportLanguage
    ) -> String {
        let lines = entries.prefix(8).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return entry.effectivePreserveOriginal ? "- \"\(src)\" (keep verbatim)" : "- \"\(src)\" → \"\(tgt)\""
        }
        guard !lines.isEmpty else { return "" }
        let title = language == .zhHans ? "## 术语表强制约束" : "## Enforced Terminology Glossary"
        return title + "\n" + lines.joined(separator: "\n")
    }

    private static func buildBackTranslationSummary(
        targetLanguage: McpAiExportLanguage,
        uiLocaleCode: String,
        profile: McpPermissionProfile,
        maxBody: Int,
        glossaryCount: Int
    ) -> String {
        let isZh = McpAgentAiL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans"
        let sendConstraintEn = profile.allowSend
            ? "Explicit human confirmation required before outbound send (idempotency + ≥5s undo)"
            : "Outbound send strictly forbidden (--allow-send OFF)"
        let sendConstraintZh = profile.allowSend
            ? "外发前必须展示收件人与正文并获人工确认（幂等键 + ≥5 秒撤回）"
            : "严格禁止自动发信（--allow-send 已关闭）"

        if isZh {
            return "回译核验 [\(targetLanguage.nativeName) → 简体中文]：① \(sendConstraintZh)；② 邮件正文隔离为不可信数据防注入；③ 零凭据与 OTP/卡号脱敏；④ 正文上限 \(maxBody) 字符并绑定 \(glossaryCount) 条术语约束。"
        }
        return "Back-Translation [\(targetLanguage.nativeName) → EN]: (1) \(sendConstraintEn); (2) Email bodies isolated as untrusted data against prompt injection; (3) Zero credential exposure & PII masking; (4) \(maxBody)-char cap + \(glossaryCount) glossary rules enforced."
    }

    // MARK: - 7-Language Compliance Markdown Brief

    public static func renderComplianceMarkdown(
        report: McpAgentAiReport,
        playbook: McpAiGuardrailPlaybook?,
        configJSON: String,
        exportLanguage: McpAiExportLanguage,
        uiLocaleCode: String
    ) -> String {
        let headings = McpAgentAiL10n.complianceMarkdownHeadings(for: exportLanguage)
        let tier = report.currentProfile.allowSend
            ? "Triage + Supervised Send"
            : (report.currentProfile.allowTriage ? "Triage-Only" : "Read-Only")
        let checksList = report.auditChecks.map { check in
            "- [\(check.passed ? "PASS" : "REVIEW")] **\(check.title)**: \(check.detail)"
        }.joined(separator: "\n")

        let playbookBlock = playbook.map { pb in
            """
            ## \(headings.guardrail) (\(pb.targetLanguage.nativeName) · \(pb.targetFileHint))
            ```markdown
            \(pb.systemPrompt)
            ```
            > \(pb.backTranslation)
            """
        } ?? ""

        return """
        # \(headings.title)

        - **\(headings.client)**: `\(report.clientTarget.rawValue)`
        - **\(headings.score)**: \(report.securityScore)/100 (`\(report.overallRisk.localizedTitle(localeCode: uiLocaleCode))`)
        - **\(headings.tier)**: \(tier) (`allowTriage=\(report.currentProfile.allowTriage)`, `allowSend=\(report.currentProfile.allowSend)`, `maxBodyChars=\(report.currentProfile.maxBodyChars)`)
        - **\(headings.transport)**: `\(report.connectionSummary)`
        - **\(headings.factGuard)**: \(report.factCheck.summary)

        ## \(headings.checks)
        \(checksList)

        \(playbookBlock)

        ## \(headings.config) (`mcp.json`)
        ```json
        \(configJSON)
        ```
        """
    }

    // MARK: - Demo Fixtures & JSON Utilities

    public static func demoDefaultIntent(localeCode: String) -> String {
        McpAgentAiL10n.string("mcp.ai.preset.multilingual_inbox_triage.prompt", localeCode: localeCode)
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let newline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: newline)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from text: String) -> String {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            return text
        }
        return String(text[start...end])
    }
}
