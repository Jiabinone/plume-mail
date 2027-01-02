import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift OTP Security Decoder, Burst-Anomaly Radar, Fact Guard & Zero-Leak
/// Escalation Engine for `PlumeTriageKit`.
public enum OtpVaultAiDecoderEngine: Sendable {
    public static let maxRadarItems = 24
    public static let burstWindowSeconds: TimeInterval = 15 * 60
    public static let redactedOtpPlaceholder = "[REDACTED OTP]"

    // MARK: - Language Detection & Helpers

    public static func detectLanguage(subject: String, snippet: String, body: String = "") -> String {
        let sample = "\(subject)\n\(snippet)\n\(String(body.prefix(1500)))"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return "en" }

        var hasKana = false, hasHangul = false, hasHan = false
        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v) {
                hasKana = true
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v) {
                hasHangul = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                hasHan = true
            }
        }
        if hasKana { return "ja" }
        if hasHangul { return "ko" }
        if hasHan { return "zh-Hans" }

        let lower = sample.lowercased()
        if lower.contains("ß") || lower.contains("bestätigungscode") || lower.contains("sicherheitscode")
            || lower.contains("überweisung") || lower.contains("auszahlung") || lower.contains("passwort")
            || lower.contains("anmeldung") || lower.contains("minuten") { return "de" }
        if lower.contains("code de vérification") || lower.contains("mot de passe")
            || lower.contains("virement") || lower.contains("connexion") || lower.contains("veuillez") { return "fr" }
        if lower.contains("código de verificación") || lower.contains("contraseña")
            || lower.contains("transferencia") || lower.contains("inicio de sesión") || lower.contains("¿") { return "es" }
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            return TranslationTargetLanguage.from(code: detected).rawValue
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return "zh-Hans"
        case .japanese: return "ja"
        case .korean: return "ko"
        case .french: return "fr"
        case .german: return "de"
        case .spanish: return "es"
        default: return "en"
        }
    }

    public static func defaultIncidentLanguage(for message: MessageSummary, body: String? = nil) -> TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: detectLanguage(subject: message.subject, snippet: message.snippet, body: body ?? ""))
    }

    public static func nativeUiLanguage(for localeCode: String) -> TranslationTargetLanguage {
        OtpVaultAiDecoderL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? .zhHans : .en
    }

    public static func languageShortTag(_ code: String) -> String {
        switch TranslationTargetLanguage.from(code: code) {
        case .zhHans: "ZH"
        case .en: "EN"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }

    // MARK: - Burst Anomaly Radar

    public static func analyzeBurstAnomalies(
        messages: [MessageSummary],
        now: Date = Date(),
        localeCode: String
    ) -> OtpBurstAnomalyReport {
        let nowTs = now.timeIntervalSince1970
        let scoped = Array(messages.prefix(maxRadarItems))
        let recentMessages = scoped.filter { max(0, nowTs - TimeInterval($0.dateTs)) <= burstWindowSeconds }
        let distinctServices = Set(recentMessages.map { resolvedServiceName(for: $0).lowercased() })
        let highRiskRecent = recentMessages.filter {
            localPreAssess(message: $0, body: $0.snippet, code: $0.otpCode, localeCode: localeCode).riskLevel == .highRisk
        }

        let isAnomalous = recentMessages.count >= 3
            || (recentMessages.count >= 2 && distinctServices.count >= 2 && !highRiskRecent.isEmpty)

        var flagged = Set<String>()
        if isAnomalous { recentMessages.forEach { flagged.insert($0.id) } }
        highRiskRecent.forEach { flagged.insert($0.id) }

        let headline = isAnomalous
            ? OtpVaultAiDecoderL10n.format("otp_ai.studio.radar_anomalous", localeCode: localeCode, Int64(recentMessages.count), Int64(max(1, distinctServices.count)), Int64(15))
            : OtpVaultAiDecoderL10n.format("otp_ai.studio.radar_normal", localeCode: localeCode, Int64(recentMessages.count), Int64(15))

        return OtpBurstAnomalyReport(
            recentBurstCount: recentMessages.count,
            distinctServicesCount: distinctServices.count,
            isAnomalous: isAnomalous,
            summaryHeadline: headline,
            flaggedMessageIds: scoped.map(\.id).filter { flagged.contains($0) },
            windowMinutes: 15
        )
    }

    public static func buildQueueItems(
        messages: [MessageSummary],
        burstReport: OtpBurstAnomalyReport,
        localeCode: String
    ) -> [OtpQueueSecurityItem] {
        let flaggedSet = Set(burstReport.flaggedMessageIds)
        return messages.prefix(maxRadarItems).map { msg in
            let pre = localPreAssess(message: msg, body: msg.snippet, code: msg.otpCode, localeCode: localeCode)
            return OtpQueueSecurityItem(
                message: msg,
                serviceName: pre.facts.serviceName,
                maskedCode: maskedCodePreview(msg.otpCode),
                detectedLanguage: pre.facts.detectedLanguage,
                actionCategory: pre.actionCategory,
                riskLevel: pre.riskLevel,
                isBurstFlagged: flaggedSet.contains(msg.id)
            )
        }
    }

    public static func maskedCodePreview(_ code: String?) -> String {
        let trimmed = code?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return "••••" }
        if trimmed.count <= 3 { return String(repeating: "•", count: trimmed.count) }
        return "••• \(trimmed.suffix(3))"
    }

    // MARK: - Hard OTP Redaction Guard (Zero-Leak Defense)

    public static func collectedOtpCandidates(for message: MessageSummary, body: String = "") -> [String] {
        var candidates: [String] = []
        if let raw = message.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            candidates.append(raw)
        }
        let corpus = "\(message.subject)\n\(message.snippet)\n\(body)"
        let pattern = "(?:code|otp|pin|passcode|token|認証コード|確認コード|コード|验证码|校验码|动态码|bestätigungscode|sicherheitscode|código)[^\\n]{0,24}?\\b([A-Z0-9]{4,8}|\\d{3}[\\s-]\\d{3}|\\d{4}[\\s-]\\d{4})\\b"
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
            let ns = corpus as NSString
            for match in regex.matches(in: corpus, range: NSRange(location: 0, length: ns.length)) where match.numberOfRanges > 1 {
                let r = match.range(at: 1)
                if r.location != NSNotFound, r.length > 0 { candidates.append(ns.substring(with: r)) }
            }
        }
        return Array(Set(candidates.filter { $0.count >= 4 }))
    }

    public static func redactOtpCodes(in text: String, codes: [String]) -> (sanitized: String, redactedCount: Int) {
        var working = text
        var totalRedacted = 0
        var variants: [String] = []

        for raw in codes {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 4 else { continue }
            variants.append(trimmed)
            let compact = trimmed.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
            if compact.count >= 4 { variants.append(compact) }
            if (compact.count == 6 || compact.count == 8) && compact.allSatisfy(\.isNumber) {
                let mid = compact.index(compact.startIndex, offsetBy: compact.count / 2)
                variants.append("\(compact[..<mid]) \(compact[mid...])")
                variants.append("\(compact[..<mid])-\(compact[mid...])")
            }
        }

        for variant in Array(Set(variants)).sorted(by: { $0.count > $1.count }) {
            let escaped = NSRegularExpression.escapedPattern(for: variant)
            let pattern = "(?<![A-Za-z0-9])\(escaped)(?![A-Za-z0-9])"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let ns = working as NSString
                let matches = regex.matches(in: working, range: NSRange(location: 0, length: ns.length))
                if !matches.isEmpty {
                    totalRedacted += matches.count
                    working = regex.stringByReplacingMatches(
                        in: working,
                        range: NSRange(location: 0, length: ns.length),
                        withTemplate: NSRegularExpression.escapedTemplate(for: redactedOtpPlaceholder)
                    )
                }
            }
        }
        return (working, totalRedacted)
    }

    public static func containsAnyOtpCode(in text: String, codes: [String]) -> Bool {
        redactOtpCodes(in: text, codes: codes).redactedCount > 0
    }

    // MARK: - Local Deterministic Pre-Assessment & Fact Extraction

    public static func localPreAssess(
        message: MessageSummary,
        body: String,
        code: String?,
        localeCode: String,
        targetLanguage: TranslationTargetLanguage? = nil,
        glossaryCount: Int = 0,
        isDemo: Bool = false
    ) -> OtpVaultAiDecodeResult {
        let effectiveBody = body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? message.snippet : body
        let corpus = "\(message.subject)\n\(message.snippet)\n\(effectiveBody)"
        let lower = corpus.lowercased()
        let serviceName = resolvedServiceName(for: message)
        let senderDomain = extractedDomain(from: message.from.address)
        let detectedLang = detectLanguage(subject: message.subject, snippet: message.snippet, body: effectiveBody)

        let ip = firstRegexMatch(in: corpus, pattern: "\\b(?:(?:25[0-5]|2[0-4]\\d|[01]?\\d\\d?)\\.){3}(?:25[0-5]|2[0-4]\\d|[01]?\\d\\d?)\\b")
        let amount = extractAmountDisplay(from: corpus)
        let expiry = extractExpiryDisplay(from: corpus)
        let location = extractLocationDisplay(from: corpus)
        let device = extractDeviceDisplay(from: corpus)
        let domainOk = isDomainConsistent(serviceName: serviceName, senderDomain: senderDomain, lowerCorpus: lower)
        let category = classifyActionCategory(lowerCorpus: lower, amountDisplay: amount, domainConsistent: domainOk)

        let risk: OtpSecurityRiskLevel = {
            if category == .suspiciousPhishing || category == .paymentOrTransfer || category == .passwordReset { return .highRisk }
            if category == .securityChange || ip != nil || !domainOk { return .elevated }
            return category.baselineRisk
        }()

        let facts = OtpExtractedSecurityFacts(
            serviceName: serviceName,
            senderDomain: senderDomain,
            detectedLanguage: detectedLang,
            ipAddress: ip,
            location: location,
            deviceInfo: device,
            amountDisplay: amount,
            expiryDisplay: expiry,
            domainConsistent: domainOk
        )

        let uiLang = targetLanguage ?? nativeUiLanguage(for: localeCode)
        let isZh = uiLang == .zhHans
        let warning = buildPlainLanguageWarning(category: category, risk: risk, facts: facts, isZh: isZh)
        let summary = buildLocalBilingualSummary(category: category, facts: facts, isZh: isZh)
        let excerpt = String(effectiveBody.trimmingCharacters(in: .whitespacesAndNewlines).prefix(420))
        let translated = buildLocalTranslatedExcerpt(message: message, excerpt: excerpt, facts: facts, category: category, isZh: isZh)
        let checklist = buildSafetyChecklist(category: category, facts: facts, isZh: isZh)
        let codes = collectedOtpCandidates(for: message, body: effectiveBody)
        let guardReport = verifySecurityFacts(facts: facts, against: "\(warning)\n\(summary)\n\(translated)", protectedCodes: codes)

        return OtpVaultAiDecodeResult(
            messageId: message.id,
            actionCategory: category,
            riskLevel: risk,
            plainLanguageWarning: warning,
            bilingualActionSummary: summary,
            originalExcerpt: excerpt.isEmpty ? message.subject : excerpt,
            translatedExcerpt: translated,
            facts: facts,
            safetyChecklist: checklist,
            factGuard: guardReport,
            glossaryTermCount: glossaryCount,
            usedLiveAi: false,
            isDemo: isDemo,
            cached: false
        )
    }

    // MARK: - Fact Guard & Cache Codecs

    public static func verifySecurityFacts(
        facts: OtpExtractedSecurityFacts,
        against outputText: String,
        protectedCodes: [String],
        redactedAttemptCount: Int = 0
    ) -> OtpSecurityFactGuard {
        let normalizedOutput = outputText.lowercased()
        var candidates: [(label: String, needle: String)] = []
        if !facts.serviceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            candidates.append((facts.serviceName, facts.serviceName.lowercased()))
        }
        if let ip = facts.ipAddress, !ip.isEmpty { candidates.append((ip, ip.lowercased())) }
        if let amount = facts.amountDisplay, !amount.isEmpty { candidates.append((amount, amount.lowercased())) }

        var missing: [String] = []
        var preserved = 0
        for item in candidates {
            if normalizedOutput.contains(item.needle) { preserved += 1 } else { missing.append(item.label) }
        }

        let leaked = containsAnyOtpCode(in: outputText, codes: protectedCodes)
        return OtpSecurityFactGuard(
            checkedFactCount: candidates.count,
            preservedFactCount: preserved,
            missingFacts: missing,
            otpLeakBlocked: !leaked,
            redactedAttemptCount: redactedAttemptCount,
            passed: missing.isEmpty && !leaked
        )
    }

    public static func formatGlossaryPromptBlock(_ entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.prefix(20)
        guard !active.isEmpty else { return "" }
        let lines = active.map { entry in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return (entry.preserveOriginal || tgt.isEmpty) ? "- Preserve `\(src)` verbatim" : "- Map `\(src)` -> `\(tgt)`"
        }.joined(separator: "\n")
        return "GLOSSARY RULES:\n\(lines)"
    }

    public static func glossaryParams(from entries: [TranslationGlossaryEntry]) -> [TranslationGlossaryParam] {
        entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.compactMap { $0.toRpcParam() }
    }

    public static func decodeCacheKey(messageId: String, contentHash: String, targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String {
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        return "otp_ai_decode_v1:\(String(format: "%016llx", fnv1a64("\(messageId)|\(contentHash)|\(fp.isEmpty ? "none" : fp)"))):\(targetLanguage.rawValue)"
    }

    public static func incidentCacheKey(messageId: String, mode: OtpIncidentResponseMode, targetLanguage: TranslationTargetLanguage, localeCode: String, glossaryFingerprint: String) -> String {
        let normLocale = OtpVaultAiDecoderL10n.resolvedLocaleCode(from: localeCode)
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        return "otp_ai_incident_v1:\(String(format: "%016llx", fnv1a64("\(messageId)|\(mode.rawValue)|\(normLocale)|\(fp.isEmpty ? "none" : fp)"))):\(targetLanguage.rawValue)"
    }

    public static func contentHash(subject: String, body: String) -> String {
        String(format: "%016llx", fnv1a64("\(subject)\n\(body)"))
    }

    public static func encodeEnvelope<Payload: Codable & Sendable>(_ payload: Payload, now: Date = Date()) -> String? {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(OtpVaultAiCacheEnvelope(payload: payload, cachedAtTs: Int64(now.timeIntervalSince1970)))).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeEnvelope<Payload: Codable & Sendable>(_ json: String, as type: Payload.Type, now: Date = Date()) -> Payload? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(OtpVaultAiCacheEnvelope<Payload>.self, from: data),
              !envelope.isExpired(now: now) else { return nil }
        return envelope.payload
    }

    public static func fnv1a64(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 { hash ^= UInt64(byte); hash &*= 0x0000_0100_0000_01b3 }
        return hash
    }

    // MARK: - Live AI Prompt Builders & Resilient JSON Parsers

    public static func buildDecodePrompt(
        message: MessageSummary,
        body: String,
        localFallback: OtpVaultAiDecodeResult,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let glossaryBlock = formatGlossaryPromptBlock(glossaryEntries)
        let redactedBody = redactOtpCodes(in: String(body.prefix(2400)), codes: collectedOtpCandidates(for: message, body: body)).sanitized
        return """
        You are a senior email security analyst. Decode this verification / OTP email into \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) and classify the exact authorization action.
        Return ONLY valid JSON (no markdown fences):
        {
          "action_category": "sign_in | password_reset | payment_or_transfer | security_change | suspicious_phishing",
          "risk_level": "routine | elevated | high_risk",
          "plain_language_warning": "One sentence in \(targetLanguage.nativeName) explaining what entering this OTP immediately authorizes.",
          "bilingual_action_summary": "2-3 sentence summary in \(targetLanguage.nativeName) preserving exact service name, IP, location, amount, and expiry.",
          "translated_excerpt": "Accurate translation of the key email excerpt in \(targetLanguage.nativeName).",
          "facts": { "service_name": "...", "ip_address": "... or null", "location": "... or null", "device_info": "... or null", "amount_display": "... or null", "expiry_display": "... or null", "domain_consistent": true },
          "safety_checklist": ["Check 1 in \(targetLanguage.nativeName)", "Check 2", "Check 3"]
        }
        \(glossaryBlock)
        Sender: \(message.from.displayLabel) <\(message.from.address)> | Subject: \(message.subject)
        Baseline: service=\(localFallback.facts.serviceName), domain=\(localFallback.facts.senderDomain), ip=\(localFallback.facts.ipAddress ?? "none"), amount=\(localFallback.facts.amountDisplay ?? "none")
        Body:
        \(redactedBody)
        """
    }

    public static func parseDecodeResponse(
        rawText: String,
        message: MessageSummary,
        body: String,
        localFallback: OtpVaultAiDecodeResult,
        targetLanguage: TranslationTargetLanguage,
        glossaryCount: Int
    ) -> OtpVaultAiDecodeResult {
        guard let json = extractJsonDictionary(from: rawText) else { return localFallback }
        let category = OtpAuthActionCategory(rawValue: (json["action_category"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? localFallback.actionCategory
        let risk = OtpSecurityRiskLevel(rawValue: (json["risk_level"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? localFallback.riskLevel
        let warning = nonEmpty(json["plain_language_warning"] as? String) ?? localFallback.plainLanguageWarning
        let summary = nonEmpty(json["bilingual_action_summary"] as? String) ?? localFallback.bilingualActionSummary
        let translated = nonEmpty(json["translated_excerpt"] as? String) ?? localFallback.translatedExcerpt

        let rawFacts = json["facts"] as? [String: Any]
        let facts = OtpExtractedSecurityFacts(
            serviceName: nonEmpty(rawFacts?["service_name"] as? String) ?? localFallback.facts.serviceName,
            senderDomain: localFallback.facts.senderDomain,
            detectedLanguage: localFallback.facts.detectedLanguage,
            ipAddress: nonEmpty(rawFacts?["ip_address"] as? String) ?? localFallback.facts.ipAddress,
            location: nonEmpty(rawFacts?["location"] as? String) ?? localFallback.facts.location,
            deviceInfo: nonEmpty(rawFacts?["device_info"] as? String) ?? localFallback.facts.deviceInfo,
            amountDisplay: nonEmpty(rawFacts?["amount_display"] as? String) ?? localFallback.facts.amountDisplay,
            expiryDisplay: nonEmpty(rawFacts?["expiry_display"] as? String) ?? localFallback.facts.expiryDisplay,
            domainConsistent: (rawFacts?["domain_consistent"] as? Bool) ?? localFallback.facts.domainConsistent
        )
        let checklist = (json["safety_checklist"] as? [String])?
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let resolvedChecklist = (checklist?.isEmpty == false) ? Array(checklist!.prefix(4)) : localFallback.safetyChecklist
        let codes = collectedOtpCandidates(for: message, body: body)
        let guardReport = verifySecurityFacts(facts: facts, against: "\(warning)\n\(summary)\n\(translated)", protectedCodes: codes)

        return OtpVaultAiDecodeResult(
            messageId: message.id,
            actionCategory: category,
            riskLevel: risk,
            plainLanguageWarning: warning,
            bilingualActionSummary: summary,
            originalExcerpt: localFallback.originalExcerpt,
            translatedExcerpt: translated,
            facts: facts,
            safetyChecklist: resolvedChecklist,
            factGuard: guardReport,
            glossaryTermCount: glossaryCount,
            usedLiveAi: true,
            isDemo: false,
            cached: false
        )
    }

    public static func buildIncidentDraftPrompt(
        message: MessageSummary,
        body: String,
        decodeResult: OtpVaultAiDecodeResult,
        mode: OtpIncidentResponseMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let uiLang = nativeUiLanguage(for: uiLocale)
        let facts = decodeResult.facts
        return """
        Draft a security escalation email in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) for mode: \(mode.rawValue).
        CRITICAL SECURITY RULE: NEVER include raw OTP code digits in subject, body, or back-translation; use "\(redactedOtpPlaceholder)".
        Preserve facts: service=\(facts.serviceName), domain=\(facts.senderDomain), ip=\(facts.ipAddress ?? "not stated"), location=\(facts.location ?? "not stated"), device=\(facts.deviceInfo ?? "not stated"), amount=\(facts.amountDisplay ?? "none").
        Return ONLY valid JSON:
        { "recipient_address": "...", "subject": "...", "body": "...", "back_translation_subject": "in \(uiLang.nativeName)", "back_translation": "in \(uiLang.nativeName)" }
        \(formatGlossaryPromptBlock(glossaryEntries))
        From: \(message.from.address) | Subject: \(message.subject) | Action: \(decodeResult.actionCategory.rawValue) (\(decodeResult.riskLevel.rawValue))
        """
    }

    public static func parseIncidentDraftResponse(
        rawText: String,
        message: MessageSummary,
        body: String,
        decodeResult: OtpVaultAiDecodeResult,
        mode: OtpIncidentResponseMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String
    ) -> OtpVaultAiIncidentDraft {
        let fallback = localIncidentDraft(message: message, body: body, decodeResult: decodeResult, mode: mode, targetLanguage: targetLanguage, uiLocale: uiLocale, isDemo: false)
        guard let json = extractJsonDictionary(from: rawText) else { return fallback }

        let codes = collectedOtpCandidates(for: message, body: body)
        let subjRed = redactOtpCodes(in: nonEmpty(json["subject"] as? String) ?? fallback.subject, codes: codes)
        let bodyRed = redactOtpCodes(in: nonEmpty(json["body"] as? String) ?? fallback.body, codes: codes)
        let btSubjRed = redactOtpCodes(in: nonEmpty(json["back_translation_subject"] as? String) ?? fallback.backTranslationSubject, codes: codes)
        let btBodyRed = redactOtpCodes(in: nonEmpty(json["back_translation"] as? String) ?? fallback.backTranslation, codes: codes)
        let stripped = subjRed.redactedCount + bodyRed.redactedCount + btSubjRed.redactedCount + btBodyRed.redactedCount

        return OtpVaultAiIncidentDraft(
            messageId: message.id,
            mode: mode,
            recipientAddress: nonEmpty(json["recipient_address"] as? String) ?? fallback.recipientAddress,
            subject: subjRed.sanitized,
            body: bodyRed.sanitized,
            targetLanguage: targetLanguage,
            backTranslationSubject: btSubjRed.sanitized,
            backTranslation: btBodyRed.sanitized,
            factGuard: verifySecurityFacts(facts: decodeResult.facts, against: "\(subjRed.sanitized)\n\(bodyRed.sanitized)", protectedCodes: codes, redactedAttemptCount: stripped),
            usedLiveAi: true,
            isDemo: false
        )
    }

    // MARK: - Local / Demo Multilingual Fixtures & Export

    public static func localIncidentDraft(
        message: MessageSummary,
        body: String,
        decodeResult: OtpVaultAiDecodeResult,
        mode: OtpIncidentResponseMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        isDemo: Bool
    ) -> OtpVaultAiIncidentDraft {
        let facts = decodeResult.facts
        let recipient = defaultEscalationRecipient(for: message, facts: facts, mode: mode)
        let codes = collectedOtpCandidates(for: message, body: body)
        let tsLabel = Date(timeIntervalSince1970: TimeInterval(message.dateTs)).formatted(date: .abbreviated, time: .shortened)
        let ipNote = facts.ipAddress ?? "unknown IP"
        let locNote = facts.location ?? "unknown location"
        let deviceNote = facts.deviceInfo ?? "unrecognized client"

        let (subject, draftBody) = mode.localizedTemplateDraft(
            language: targetLanguage, facts: facts, timestamp: tsLabel,
            ipNote: ipNote, locNote: locNote, deviceNote: deviceNote,
            originalSubject: message.subject, redactedPlaceholder: redactedOtpPlaceholder
        )
        let uiLang = nativeUiLanguage(for: uiLocale)
        let (btSubj, btBody) = uiLang == targetLanguage ? (subject, draftBody) : mode.localizedTemplateDraft(
            language: uiLang, facts: facts, timestamp: tsLabel,
            ipNote: ipNote, locNote: locNote, deviceNote: deviceNote,
            originalSubject: message.subject, redactedPlaceholder: redactedOtpPlaceholder
        )

        let subjRed = redactOtpCodes(in: subject, codes: codes)
        let bodyRed = redactOtpCodes(in: draftBody, codes: codes)
        let btSubjRed = redactOtpCodes(in: btSubj, codes: codes)
        let btBodyRed = redactOtpCodes(in: btBody, codes: codes)
        let stripped = subjRed.redactedCount + bodyRed.redactedCount

        return OtpVaultAiIncidentDraft(
            messageId: message.id,
            mode: mode,
            recipientAddress: recipient,
            subject: subjRed.sanitized,
            body: bodyRed.sanitized,
            targetLanguage: targetLanguage,
            backTranslationSubject: btSubjRed.sanitized,
            backTranslation: btBodyRed.sanitized,
            factGuard: verifySecurityFacts(facts: facts, against: "\(subjRed.sanitized)\n\(bodyRed.sanitized)", protectedCodes: codes, redactedAttemptCount: stripped),
            usedLiveAi: false,
            isDemo: isDemo
        )
    }

    public static func exportBilingualMarkdown(
        decode: OtpVaultAiDecodeResult?,
        draft: OtpVaultAiIncidentDraft?,
        subject: String,
        body: String,
        backTranslation: String,
        codesToRedact: [String],
        localeCode: String
    ) -> String {
        let isZh = OtpVaultAiDecoderL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        var lines: [String] = [isZh ? "## OTP 安全解码与申诉记录（验证码已脱敏）" : "## OTP Security Decode & Escalation Record (OTP Redacted)"]
        if let decode {
            lines.append("- \(isZh ? "服务商" : "Service"): \(decode.facts.serviceName) (\(decode.facts.senderDomain))")
            lines.append("- \(isZh ? "授权类别" : "Action"): \(decode.actionCategory.localizedTitle(localeCode: localeCode)) [\(decode.riskLevel.localizedTitle(localeCode: localeCode))]")
            lines.append("- \(isZh ? "白话提示" : "Warning"): \(decode.plainLanguageWarning)")
            lines.append("- \(isZh ? "译文摘要" : "Summary"): \(decode.bilingualActionSummary)")
        }
        let cleanSubject = redactOtpCodes(in: subject, codes: codesToRedact).sanitized
        let cleanBody = redactOtpCodes(in: body, codes: codesToRedact).sanitized
        let cleanBt = redactOtpCodes(in: backTranslation, codes: codesToRedact).sanitized
        if !cleanBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("\n### \(isZh ? "安全申诉草稿" : "Escalation Draft") (\(draft?.targetLanguage.nativeName ?? ""))\n**\(cleanSubject)**\n\(cleanBody)")
            if !cleanBt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("\n### \(isZh ? "回译核验" : "Back-Translation")\n\(cleanBt)")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Classification & Parsing Helpers

    private static func resolvedServiceName(for message: MessageSummary) -> String {
        let service = message.otpService?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return service.isEmpty ? message.from.displayLabel : service
    }

    private static func extractedDomain(from address: String) -> String {
        let parts = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().split(separator: "@")
        return parts.count == 2 ? String(parts[1]) : "unknown"
    }

    private static func isDomainConsistent(serviceName: String, senderDomain: String, lowerCorpus: String) -> Bool {
        if senderDomain.contains("paypa1") || senderDomain.contains("amaz0n") || senderDomain.contains("micros0ft")
            || senderDomain.contains("-verify-") || senderDomain.contains("secure-alert") || lowerCorpus.contains("bit.ly/") {
            return false
        }
        let token = serviceName.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).first(where: { $0.count >= 3 }) ?? ""
        if token.isEmpty || senderDomain == "unknown" { return true }
        return senderDomain.contains(token) || !lowerCorpus.contains("suspended immediately")
    }

    private static func classifyActionCategory(lowerCorpus: String, amountDisplay: String?, domainConsistent: Bool) -> OtpAuthActionCategory {
        if !domainConsistent || lowerCorpus.contains("account will be suspended") || lowerCorpus.contains("urgent verification required") || lowerCorpus.contains("アカウントが停止") {
            return .suspiciousPhishing
        }
        if amountDisplay != nil || ["transfer", "payout", "withdrawal", "wire", "振込", "出金", "送金", "überweisung", "auszahlung", "virement"].contains(where: { lowerCorpus.contains($0) }) {
            return .paymentOrTransfer
        }
        if ["password reset", "reset your password", "forgot password", "パスワード再設定", "パスワードリセット", "passwort zurücksetzen", "mot de passe"].contains(where: { lowerCorpus.contains($0) }) {
            return .passwordReset
        }
        if ["api key", "ssh key", "mfa", "2fa", "new device", "passkey", "端末", "セキュリティ", "sicherheitsschlüssel", "gerät"].contains(where: { lowerCorpus.contains($0) }) {
            return .securityChange
        }
        return .signIn
    }

    private static func extractAmountDisplay(from text: String) -> String? {
        firstRegexMatch(in: text, pattern: "(?:[$€£¥]\\s?\\d[\\d,]*(?:\\.\\d{1,2})?|\\b(?:USD|EUR|JPY|GBP|CNY|RMB)\\s?\\d[\\d,]*(?:\\.\\d{1,2})?)")
    }

    private static func extractExpiryDisplay(from text: String) -> String? {
        firstRegexMatch(in: text, pattern: "\\b\\d{1,2}\\s?(?:minutes?|mins?|min|hours?|hrs?|分|分間|分钟|Minuten|heures)\\b")
    }

    private static func extractLocationDisplay(from text: String) -> String? {
        if let labeled = firstRegexGroup(in: text, pattern: "(?:Location|Region|Standort|Lieu|Ubicación|所在地|地点|場所)\\s*[:：]\\s*([^\\n,;]{2,42})") {
            return labeled
        }
        return ["Tokyo, Japan", "Frankfurt, Germany", "Singapore", "London, UK", "New York, US", "San Francisco", "東京", "大阪", "フランクフルト"]
            .first { text.localizedCaseInsensitiveContains($0) }
    }

    private static func extractDeviceDisplay(from text: String) -> String? {
        if let labeled = firstRegexGroup(in: text, pattern: "(?:Device|Browser|Client|Gerät|Appareil|端末|デバイス|设备)\\s*[:：]\\s*([^\\n;]{2,48})") {
            return labeled
        }
        return ["Chrome on macOS", "Chrome on Windows", "Safari on macOS", "Firefox on Linux", "iPhone", "Android", "macOS", "Windows"]
            .first { text.localizedCaseInsensitiveContains($0) }
    }

    private static func buildPlainLanguageWarning(category: OtpAuthActionCategory, risk: OtpSecurityRiskLevel, facts: OtpExtractedSecurityFacts, isZh: Bool) -> String {
        let amt = facts.amountDisplay.map { isZh ? "（涉及金额：\($0)）" : " (Amount: \($0))" } ?? ""
        switch (category, isZh) {
        case (.paymentOrTransfer, true): return "高危资金确认：输入该验证码将放行 \(facts.serviceName) 的付款或转账操作\(amt)。若非本人发起，请立即停手并申诉。"
        case (.paymentOrTransfer, false): return "High-risk financial action: entering this code authorizes a \(facts.serviceName) payment or transfer\(amt). Stop if you did not initiate it."
        case (.passwordReset, true): return "高危凭据变更：输入该验证码将授权重置 \(facts.serviceName) 账户密码，可能导致现有登录态与控制权被接管。"
        case (.passwordReset, false): return "High-risk credential action: entering this code resets your \(facts.serviceName) password and can hand over account access."
        case (.securityChange, true): return "安全设置变更：输入该验证码将在 \(facts.serviceName) 绑定新设备、二次验证器或 API 密钥，请先核对来源 IP 与设备。"
        case (.securityChange, false): return "Security configuration change: entering this code registers a new device, MFA method, or API key on \(facts.serviceName)."
        case (.suspiciousPhishing, true): return "疑似仿冒钓鱼：发件域名（\(facts.senderDomain)）或诱导话术存在异常，切勿输入或转发验证码！"
        case (.suspiciousPhishing, false): return "Suspected phishing lure: sender domain (\(facts.senderDomain)) or urgency framing is suspicious. Never enter or share this code."
        case (.signIn, true): return risk == .routine ? "常规登录验证：输入该验证码将确认一次 \(facts.serviceName) 登录请求。" : "登录上下文需核对：输入该验证码将放行来自 \(facts.location ?? facts.ipAddress ?? "未知环境") 的 \(facts.serviceName) 登录。"
        case (.signIn, false): return risk == .routine ? "Routine sign-in check: entering this code verifies a \(facts.serviceName) login session." : "Verify sign-in context: entering this code approves a \(facts.serviceName) login from \(facts.location ?? facts.ipAddress ?? "an unfamiliar context")."
        }
    }

    private static func buildLocalBilingualSummary(category: OtpAuthActionCategory, facts: OtpExtractedSecurityFacts, isZh: Bool) -> String {
        let ipPart = facts.ipAddress.map { isZh ? "请求 IP \($0)" : "source IP \($0)" } ?? (isZh ? "未附带 IP" : "IP omitted")
        let locPart = facts.location.map { " (\($0))" } ?? ""
        let amtPart = facts.amountDisplay.map { isZh ? "，涉及金额 \($0)" : ", amount \($0)" } ?? ""
        let expPart = facts.expiryDisplay.map { isZh ? "，有效期 \($0)" : ", expires in \($0)" } ?? ""
        if isZh {
            return "该邮件来自 \(facts.serviceName)（\(facts.senderDomain)），原文语种为 \(languageShortTag(facts.detectedLanguage))，性质判定为「\(category.localizedTitle(localeCode: "zh-Hans"))」。上下文提取：\(ipPart)\(locPart)\(amtPart)\(expPart)。"
        }
        return "Sent by \(facts.serviceName) (\(facts.senderDomain)) in \(languageShortTag(facts.detectedLanguage)); classified as \(category.localizedTitle(localeCode: "en")). Extracted signals: \(ipPart)\(locPart)\(amtPart)\(expPart)."
    }

    private static func buildLocalTranslatedExcerpt(message: MessageSummary, excerpt: String, facts: OtpExtractedSecurityFacts, category: OtpAuthActionCategory, isZh: Bool) -> String {
        let base = excerpt.isEmpty ? message.subject : excerpt
        if (isZh && facts.detectedLanguage == "zh-Hans") || (!isZh && facts.detectedLanguage == "en") { return base }
        let details = [
            facts.amountDisplay.map { isZh ? "金额 \($0)" : "amount \($0)" },
            facts.ipAddress.map { isZh ? "来源 IP \($0)" : "IP \($0)" },
            facts.location.map { isZh ? "地区 \($0)" : "location \($0)" },
            facts.expiryDisplay.map { isZh ? "有效期 \($0)" : "valid for \($0)" },
        ].compactMap { $0 }.joined(separator: isZh ? "，" : ", ")
        if isZh {
            return "【译文要点】\(facts.serviceName) 请求执行「\(category.localizedTitle(localeCode: "zh-Hans"))」\(details.isEmpty ? "" : "（\(details)）")。原文主题：\(message.subject)。请在确认操作确实由本人发起后再使用验证码。"
        }
        return "[Translated Summary] \(facts.serviceName) requests authorization for \(category.localizedTitle(localeCode: "en"))\(details.isEmpty ? "" : " (\(details))"). Original subject: \(message.subject). Confirm you initiated this action before using the code."
    }

    private static func buildSafetyChecklist(category: OtpAuthActionCategory, facts: OtpExtractedSecurityFacts, isZh: Bool) -> [String] {
        if isZh {
            return [
                facts.domainConsistent ? "核对发件域名 \(facts.senderDomain) 与官方服务 \(facts.serviceName) 一致" : "警告：发件域名 \(facts.senderDomain) 与 \(facts.serviceName) 存在异常偏差",
                facts.ipAddress.map { "确认请求来源 IP（\($0)\(facts.location.map { " · \($0)" } ?? "")）确为本人当前网络" } ?? "确认当前浏览器/App 确实正等待本次验证",
                (category == .paymentOrTransfer && facts.amountDisplay != nil) ? "逐位核对收款方与交易金额 \(facts.amountDisplay!) 无误后再授权" : "切勿将验证码截图或转发给任何客服、同事或外部链接",
            ]
        }
        return [
            facts.domainConsistent ? "Verify sender domain \(facts.senderDomain) matches official \(facts.serviceName)" : "Warning: sender domain \(facts.senderDomain) looks inconsistent with \(facts.serviceName)",
            facts.ipAddress.map { "Confirm source IP \($0)\(facts.location.map { " (\($0))" } ?? "") matches your active session" } ?? "Confirm you actively triggered this request in your browser or app",
            (category == .paymentOrTransfer && facts.amountDisplay != nil) ? "Double-check recipient and exact amount \(facts.amountDisplay!) before entering the code" : "Never share or forward this verification code to support agents or third parties",
        ]
    }

    private static func defaultEscalationRecipient(for message: MessageSummary, facts: OtpExtractedSecurityFacts, mode: OtpIncidentResponseMode) -> String {
        switch mode {
        case .teamSecurityAlert: "secops@company.internal"
        case .phishingSpoofReport: facts.senderDomain == "unknown" ? message.from.address : "abuse@\(facts.senderDomain)"
        case .unauthorizedAttemptReport: facts.senderDomain == "unknown" ? message.from.address : "security@\(facts.senderDomain)"
        }
    }

    private static func extractJsonDictionary(from raw: String) -> [String: Any]? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end,
              let data = String(text[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty, trimmed.lowercased() != "null" else { return nil }
        return trimmed
    }

    private static func firstRegexMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)), match.range.location != NSNotFound else { return nil }
        return ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstRegexGroup(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1, match.range(at: 1).location != NSNotFound else { return nil }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
