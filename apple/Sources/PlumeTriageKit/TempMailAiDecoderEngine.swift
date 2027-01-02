import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift TempMail AI Bilingual Decoder, Tracker/Phishing Forensic Pre-Scanner,
/// 6-hour SQLite Cache Codec, `[SEG N]` Translation Codec, and Cross-Language Opt-Out Engine.
public enum TempMailAiDecoderEngine: Sendable {

    // MARK: - Fingerprinting & 6-Hour Cache Codecs

    public static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return hash
    }

    public static func contentFingerprint(for message: TempMessage) -> String {
        let canonical = [message.id, message.fromAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                         message.subject, message.textBody, message.otpCode ?? ""].joined(separator: "|")
        return String(format: "%016llx", fnv1a64(canonical))
    }

    public static func decodeCacheKey(message: TempMessage, targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String {
        let fp = contentFingerprint(for: message)
        let gfp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        return "tempmail_ai_decode:\(fp):\(targetLanguage.rawValue):\(gfp.isEmpty ? "none" : gfp)"
    }

    public static func shieldCacheKey(alias: TempAlias, messages: [TempMessage], targetLanguage: TranslationTargetLanguage) -> String {
        let msgLines = messages.sorted { $0.receivedAtTs > $1.receivedAtTs }.prefix(24)
            .map { "\($0.id)|\($0.fromAddr.lowercased())|\($0.subject)|\($0.receivedAtTs)" }.joined(separator: "\n")
        let canonical = "\(alias.id)|\(alias.address.lowercased())|\(alias.note ?? "")|\(msgLines)"
        return "tempmail_ai_shield:\(String(format: "%016llx", fnv1a64(canonical))):\(targetLanguage.rawValue)"
    }

    public static func outreachCacheKey(
        alias: TempAlias, goal: TempMailOutreachGoal, targetLanguage: TranslationTargetLanguage,
        uiLanguage: TranslationTargetLanguage, customNote: String
    ) -> String {
        let noteNorm = customNote.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let noteFp = noteNorm.isEmpty ? "none" : String(format: "%016llx", fnv1a64(noteNorm))
        return "tempmail_ai_outreach:\(alias.id):\(goal.rawValue):\(targetLanguage.rawValue):\(uiLanguage.rawValue):\(noteFp)"
    }

    public static func encodeEnvelope<Payload: Codable & Sendable & Equatable>(_ payload: Payload, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(TempMailAiCacheEnvelope(cachedAtTs: nowTs, payload: payload))).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeEnvelope<Payload: Codable & Sendable & Equatable>(from json: String, as type: Payload.Type, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Payload? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(TempMailAiCacheEnvelope<Payload>.self, from: data),
              !envelope.isExpired(nowTs: nowTs) else { return nil }
        return envelope.payload
    }

    // MARK: - Language Detection & Paragraph Extraction

    public static func defaultTargetLanguage(for localeCode: String) -> TranslationTargetLanguage {
        localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
    }

    public static func detectLanguage(for text: String) -> TranslationTargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .en }

        var hasKana = false
        var hasHangul = false
        var hasHan = false
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) { hasKana = true }
            else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) { hasHangul = true }
            else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) { hasHan = true }
        }
        if hasKana { return .ja }
        if hasHangul { return .ko }
        if let id = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) {
            return TranslationTargetLanguage.from(code: id)
        }
        if hasHan { return .zhHans }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .japanese: return .ja
        case .korean: return .ko
        case .french: return .fr
        case .german: return .de
        case .spanish: return .es
        default: return .en
        }
    }

    public static func detectedVendorLanguage(from messages: [TempMessage]) -> TranslationTargetLanguage {
        guard let anchor = messages.sorted(by: { $0.receivedAtTs > $1.receivedAtTs }).first else { return .en }
        return detectLanguage(for: "\(anchor.subject)\n\(anchor.textBody)")
    }

    public static func extractParagraphs(from message: TempMessage) -> [String] {
        let extracted = EmailTranslationHelper.extractParagraphs(textBody: message.textBody, fallbackHTML: message.htmlBody)
        if !extracted.isEmpty { return extracted }
        let fallback = message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return fallback.isEmpty ? [] : [fallback]
    }

    // MARK: - [SEG N] Segment Codec

    public static func encodeSegments(_ paragraphs: [String]) -> String {
        paragraphs.enumerated().map { "[SEG \($0.offset)] \($0.element)" }.joined(separator: "\n\n")
    }

    public static func decodeSegments(_ rawBody: String, originals: [String]) -> [TempMailBilingualParagraph] {
        guard !originals.isEmpty else { return [] }
        let cleaned = rawBody
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let decoded = EmailHtmlTranslator.decodeAiSegmentPayload(cleaned, allowedIndices: Set(0..<originals.count))
        if !decoded.isEmpty {
            return originals.enumerated().map { idx, orig in
                let tr = decoded[idx]?.trimmingCharacters(in: .whitespacesAndNewlines)
                return TempMailBilingualParagraph(id: idx, original: orig, translated: (tr?.isEmpty == false) ? tr! : orig)
            }
        }

        let sep = cleaned.contains("\n\n") ? "\n\n" : "\n"
        let parts = cleaned.components(separatedBy: sep).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return originals.enumerated().map { idx, orig in
            TempMailBilingualParagraph(id: idx, original: orig, translated: idx < parts.count ? parts[idx] : orig)
        }
    }

    public static func matchedGlossaryTerms(in message: TempMessage, entries: [TranslationGlossaryEntry]) -> [String] {
        let haystack = "\(message.subject)\n\(message.textBody)"
        var seen: Set<String> = []
        var matched: [String] = []
        for entry in entries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, haystack.range(of: src, options: .caseInsensitive) != nil else { continue }
            if seen.insert(src.lowercased()).inserted { matched.append(src) }
        }
        return matched
    }

    // MARK: - Local Forensic Pre-Scanner & Heuristic Decoder

    public static func senderDomain(from address: String) -> String {
        let cleaned = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let atIdx = cleaned.lastIndex(of: "@") else { return "" }
        return cleaned[cleaned.index(after: atIdx)...].replacingOccurrences(of: ">", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func detectAliasLeakage(
        alias: TempAlias?,
        fromAddress: String
    ) -> (suspected: Bool, expectedKeywords: [String], actualDomain: String) {
        let domain = senderDomain(from: fromAddress)
        guard let alias, !domain.isEmpty,
              let rawNote = alias.note?.trimmingCharacters(in: .whitespacesAndNewlines), !rawNote.isEmpty else {
            return (false, [], domain)
        }
        let stopWords: Set<String> = [
            "temp", "mail", "trial", "beta", "test", "demo", "account", "signup",
            "login", "newsletter", "promo", "free", "work", "personal", "alias",
            "临时", "试用", "测试", "邮箱", "订阅", "账号",
        ]
        let tokens = rawNote.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) }
        guard !tokens.isEmpty else { return (false, [], domain) }

        let knownRelays = ["sendgrid.net", "mailgun.org", "postmarkapp.com", "amazonses.com", "sparkpostmail.com"]
        if knownRelays.contains(where: { domain.hasSuffix($0) }) { return (false, tokens, domain) }

        let compact = domain.replacingOccurrences(of: ".", with: "")
        let matches = tokens.contains { domain.contains($0) || compact.contains($0) }
        return (!matches, tokens, domain)
    }

    public static func analyzeHeuristically(
        message: TempMessage,
        alias: TempAlias?,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> TempMailAiDecodeResult {
        let isZh = targetLanguage == .zhHans
        let combined = "\(message.subject)\n\(message.textBody)"
        let lower = combined.lowercased()
        let detectedSource = detectLanguage(for: combined)
        let paragraphs = extractParagraphs(from: message)
        let matchedGlossary = matchedGlossaryTerms(in: message, entries: glossaryEntries)

        var signals: [TempMailRiskSignal] = []
        let phishingKeywords = [
            "account suspended", "verify immediately", "urgent action", "password expired",
            "unusual sign-in", "confirm your wallet", "seed phrase", "wire transfer",
            "bit.ly/", "tinyurl.com/", "xn--", "账号异常", "立即验证", "冻结",
        ]
        if let hit = phishingKeywords.first(where: { lower.contains($0) }) {
            signals.append(TempMailRiskSignal(
                id: "sig-phish-\(fnv1a64(hit))",
                severity: .high,
                title: isZh ? "高危诱导 / 疑似钓鱼特征" : "Urgency / Phishing Signal",
                explanation: isZh
                    ? "正文出现高危催促或可疑短链模式，请勿轻易点击登录或提交敏感凭据。"
                    : "Detected high-urgency credential lure or obfuscated short link; avoid entering credentials.",
                evidenceSnippet: snippetAround(keyword: hit, in: combined)
            ))
        }

        let billingKeywords = [
            "auto-renew", "autorenew", "automatically renew", "recurring", "after your free trial",
            "will be charged", "subscription fee", "billing cycle", "credit card", "cancel anytime",
            "自动续费", "自动扣费", "试用期结束", "收费", "renouvellement", "abonnement", "kündigen", "自動更新",
        ]
        if let hit = billingKeywords.first(where: { lower.contains($0) }) {
            signals.append(TempMailRiskSignal(
                id: "sig-billing-\(fnv1a64(hit))",
                severity: .medium,
                title: isZh ? "检测到自动续费 / 扣费条款" : "Auto-Renewal / Billing Clause",
                explanation: isZh
                    ? "邮件提及试用转付费或周期扣款，建议记录取消截止时间并在到期前退订。"
                    : "Message references recurring billing or post-trial conversion; track the cancellation deadline.",
                evidenceSnippet: snippetAround(keyword: hit, in: combined)
            ))
        }

        let leak = detectAliasLeakage(alias: alias, fromAddress: message.fromAddr)
        if leak.suspected {
            signals.append(TempMailRiskSignal(
                id: "sig-leak-\(fnv1a64(leak.actualDomain))",
                severity: .high,
                title: isZh ? "疑似第三方地址泄露" : "Suspected Vendor Alias Leakage",
                explanation: isZh
                    ? "别名备注（\(alias?.note ?? "")）与发件域名（\(leak.actualDomain)）不匹配，可能已被转售或共享。"
                    : "Sender domain (\(leak.actualDomain)) does not match alias note (\(alias?.note ?? "")); address may be shared.",
                evidenceSnippet: message.fromAddr
            ))
        }

        let hasOtp = !(message.otpCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || lower.contains("verification code") || lower.contains("验证码")
        let hasPhishing = signals.contains { $0.severity == .high && $0.id.hasPrefix("sig-phish") }
        let hasBilling = signals.contains { $0.id.hasPrefix("sig-billing") }

        let classification: TempMailMessageClassification = {
            if hasPhishing { return .phishingSuspicious }
            if hasBilling { return .billingAutoRenew }
            if hasOtp { return .verificationOtp }
            if lower.contains("security") || lower.contains("login") || lower.contains("安全") { return .securityAlert }
            if lower.contains("trial") || lower.contains("welcome") || lower.contains("beta") || lower.contains("queue") || lower.contains("试用") {
                return .trialOnboarding
            }
            if lower.contains("unsubscribe") || lower.contains("sale") || lower.contains("discount") || lower.contains("promo") {
                return .marketingPromo
            }
            return .supportReply
        }()

        var score = 92
        for sig in signals {
            score -= sig.severity == .high ? 34 : (sig.severity == .medium ? 18 : 8)
        }
        if classification == .marketingPromo { score -= 10 }
        score = min(100, max(5, score))

        let verdict: TempMailKeepOrBurnVerdict = {
            if hasPhishing || leak.suspected { return .burnImmediately }
            switch classification {
            case .billingAutoRenew: return .keepForReceipt
            case .trialOnboarding: return .keepForTrial
            case .verificationOtp, .marketingPromo: return .safeToBurn
            case .securityAlert, .supportReply: return score >= 75 ? .keepForTrial : .safeToBurn
            case .phishingSuspicious: return .burnImmediately
            }
        }()

        return TempMailAiDecodeResult(
            messageId: message.id, targetLanguage: targetLanguage, detectedSourceLanguage: detectedSource,
            classification: classification, trustScore: score, verdict: verdict,
            verdictReason: buildVerdictReason(verdict: verdict, signals: signals, targetLanguage: targetLanguage),
            translatedSubject: translateDemoLine(message.subject, targetLanguage: targetLanguage),
            bilingualSummary: buildHeuristicSummary(message: message, classification: classification, verdict: verdict, signals: signals, targetLanguage: targetLanguage),
            riskSignals: signals, extractedActions: extractActions(from: message, targetLanguage: targetLanguage),
            paragraphs: paragraphs.enumerated().map { idx, para in
                TempMailBilingualParagraph(id: idx, original: para, translated: translateDemoParagraph(para, targetLanguage: targetLanguage, glossaryEntries: glossaryEntries))
            },
            matchedGlossaryTerms: matchedGlossary, fromCache: false, usedFallback: true, latencyMs: 0
        )
    }

    public static func extractActions(from message: TempMessage, targetLanguage: TranslationTargetLanguage) -> [TempMailExtractedAction] {
        let isZh = targetLanguage == .zhHans
        var actions: [TempMailExtractedAction] = []
        let combined = "\(message.subject)\n\(message.textBody)"

        if let otp = message.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines), !otp.isEmpty {
            actions.append(TempMailExtractedAction(id: "act-otp-\(otp)", kind: .copyCode, label: isZh ? "验证码 \(otp)" : "Code \(otp)", value: otp))
        }
        if let urlRegex = try? NSRegularExpression(pattern: "https?://[^\\s\\)\\]>\"']+", options: [.caseInsensitive]) {
            let ns = combined as NSString
            var seen: Set<String> = []
            for m in urlRegex.matches(in: combined, range: NSRange(location: 0, length: ns.length)).prefix(4) {
                let rawUrl = ns.substring(with: m.range).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
                guard seen.insert(rawUrl.lowercased()).inserted else { continue }
                let low = rawUrl.lowercased()
                let (kind, label): (TempMailExtractedActionKind, String) = if low.contains("cancel") || low.contains("billing") || low.contains("subscription") {
                    (.cancelTrial, isZh ? "取消 / 管理订阅" : "Cancel / Billing")
                } else if low.contains("unsub") || low.contains("opt-out") || low.contains("optout") {
                    (.optOut, isZh ? "退订链接" : "Opt-Out Link")
                } else {
                    (.verifyLink, isZh ? "验证 / 激活链接" : "Verify Link")
                }
                actions.append(TempMailExtractedAction(id: "act-url-\(fnv1a64(rawUrl))", kind: kind, label: label, value: rawUrl))
            }
        }
        for pattern in ["(?i)within\\s+\\d+\\s+(?:minutes?|hours?|days?)", "\\b\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}\\b", "\\d+\\s*(?:分钟|小时|天)内"] {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let m = regex.firstMatch(in: combined, range: NSRange(location: 0, length: (combined as NSString).length)) {
                let val = (combined as NSString).substring(with: m.range)
                actions.append(TempMailExtractedAction(id: "act-deadline-\(fnv1a64(val))", kind: .deadline, label: isZh ? "时限：\(val)" : "Deadline: \(val)", value: val))
                break
            }
        }
        return actions
    }

    // MARK: - AI Decode Prompt & Parser

    public static func buildStructuredDecodePrompt(
        message: TempMessage,
        alias: TempAlias?,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let langDesc = "\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))"
        let aliasNote = alias?.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let glossaryLines = glossaryEntries.filter { $0.isEnabled }.prefix(20).map { entry -> String in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return (entry.preserveOriginal || tgt.isEmpty) ? "- \(src) => KEEP ORIGINAL" : "- \(src) => \(tgt)"
        }.joined(separator: "\n")

        return """
        TASK: Act as a security-focused bilingual TempMail analyst. Analyze this temporary-inbox message and return ONLY a single valid JSON object (no markdown fences) written in \(langDesc).
        Alias: \(alias?.address ?? "unknown") | Note: \(aliasNote.isEmpty ? "none" : aliasNote)
        From: \(message.fromAddr) | Subject: \(message.subject)
        Body:
        \(String(message.textBody.prefix(4000)))
        \(glossaryLines.isEmpty ? "" : "\nGlossary:\n\(glossaryLines)")

        JSON schema:
        {"detected_source_language":"en|zh-Hans|ja|ko|fr|de|es","classification":"verification_otp|trial_onboarding|billing_auto_renew|marketing_promo|security_alert|phishing_suspicious|support_reply","trust_score":0,"verdict":"keep_for_trial|keep_for_receipt|safe_to_burn|burn_immediately","verdict_reason":"1 concise sentence in \(langDesc)","translated_subject":"...","bilingual_summary":"2 concise sentences in \(langDesc)","risk_signals":[{"severity":"low|medium|high","title":"...","explanation":"...","evidence_snippet":"..."}]}
        """
    }

    public static func parseStructuredDecodeResponse(
        rawText: String,
        message: TempMessage,
        alias: TempAlias?,
        targetLanguage: TranslationTargetLanguage,
        translatedSubjectOverride: String?,
        translatedParagraphs: [TempMailBilingualParagraph],
        matchedGlossaryTerms: [String],
        latencyMs: Int
    ) -> TempMailAiDecodeResult {
        struct RawSignal: Decodable { let severity: String?; let title: String?; let explanation: String?; let evidence_snippet: String? }
        struct RawDecode: Decodable {
            let detected_source_language: String?; let classification: String?; let trust_score: Int?
            let verdict: String?; let verdict_reason: String?; let translated_subject: String?
            let bilingual_summary: String?; let risk_signals: [RawSignal]?
        }

        let baseline = analyzeHeuristically(message: message, alias: alias, targetLanguage: targetLanguage)
        let resolvedParagraphs = translatedParagraphs.isEmpty ? baseline.paragraphs : translatedParagraphs

        if let jsonStr = extractFirstJsonObject(from: rawText),
           let data = jsonStr.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(RawDecode.self, from: data) {
            var mergedSignals = baseline.riskSignals
            for (idx, item) in (parsed.risk_signals ?? []).enumerated() {
                guard let title = nonEmpty(item.title), let explanation = nonEmpty(item.explanation) else { continue }
                if !mergedSignals.contains(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
                    mergedSignals.append(TempMailRiskSignal(
                        id: "ai-sig-\(idx)-\(fnv1a64(title))",
                        severity: TempMailRiskSeverity.parse(item.severity),
                        title: title,
                        explanation: explanation,
                        evidenceSnippet: nonEmpty(item.evidence_snippet) ?? message.fromAddr
                    ))
                }
            }
            return TempMailAiDecodeResult(
                messageId: message.id,
                targetLanguage: targetLanguage,
                detectedSourceLanguage: parsed.detected_source_language.map { TranslationTargetLanguage.from(code: $0) } ?? baseline.detectedSourceLanguage,
                classification: TempMailMessageClassification.parse(parsed.classification) ?? baseline.classification,
                trustScore: parsed.trust_score.map { min(100, max(0, $0)) } ?? baseline.trustScore,
                verdict: TempMailKeepOrBurnVerdict.parse(parsed.verdict) ?? baseline.verdict,
                verdictReason: nonEmpty(parsed.verdict_reason) ?? baseline.verdictReason,
                translatedSubject: nonEmpty(translatedSubjectOverride) ?? nonEmpty(parsed.translated_subject) ?? baseline.translatedSubject,
                bilingualSummary: nonEmpty(parsed.bilingual_summary) ?? baseline.bilingualSummary,
                riskSignals: mergedSignals,
                extractedActions: baseline.extractedActions,
                paragraphs: resolvedParagraphs,
                matchedGlossaryTerms: matchedGlossaryTerms,
                fromCache: false,
                usedFallback: false,
                latencyMs: latencyMs
            )
        }

        return TempMailAiDecodeResult(
            messageId: message.id,
            targetLanguage: targetLanguage,
            detectedSourceLanguage: baseline.detectedSourceLanguage,
            classification: baseline.classification,
            trustScore: baseline.trustScore,
            verdict: baseline.verdict,
            verdictReason: baseline.verdictReason,
            translatedSubject: nonEmpty(translatedSubjectOverride) ?? baseline.translatedSubject,
            bilingualSummary: nonEmpty(rawText).map { String($0.prefix(320)) } ?? baseline.bilingualSummary,
            riskSignals: baseline.riskSignals,
            extractedActions: baseline.extractedActions,
            paragraphs: resolvedParagraphs,
            matchedGlossaryTerms: matchedGlossaryTerms,
            fromCache: false,
            usedFallback: translatedSubjectOverride == nil,
            latencyMs: latencyMs
        )
    }

    // MARK: - Alias-Wide Shield Audit

    public static func auditAliasHeuristically(
        alias: TempAlias,
        messages: [TempMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> TempMailAliasAuditResult {
        let isZh = targetLanguage == .zhHans
        var leakedDomains: [String] = []
        var allSignals: [TempMailRiskSignal] = []
        var seenSigIds: Set<String> = []
        var scoreSum = 0

        for msg in messages {
            let decoded = analyzeHeuristically(message: msg, alias: alias, targetLanguage: targetLanguage)
            scoreSum += decoded.trustScore
            let leak = detectAliasLeakage(alias: alias, fromAddress: msg.fromAddr)
            if leak.suspected && !leak.actualDomain.isEmpty && !leakedDomains.contains(leak.actualDomain) {
                leakedDomains.append(leak.actualDomain)
            }
            for sig in decoded.riskSignals where seenSigIds.insert(sig.id).inserted { allSignals.append(sig) }
        }

        let avgScore = messages.isEmpty ? 88 : (scoreSum / messages.count)
        let trustScore = min(100, max(5, avgScore - leakedDomains.count * 12))
        let leakSuspected = !leakedDomains.isEmpty
        let hasHigh = allSignals.contains { $0.severity == .high }

        let verdict: TempMailAliasVerdict = if leakSuspected || hasHigh || trustScore < 55 {
            .burnAndReplace
        } else if messages.contains(where: { $0.textBody.lowercased().contains("trial") || $0.textBody.lowercased().contains("beta") }) {
            .extend
        } else {
            .keep
        }

        let brief: String = if messages.isEmpty {
            isZh ? "该临时别名暂未收到邮件，当前结构健康，可放心用于一次性注册。" : "No incoming mail yet on this alias. Address hygiene is clean."
        } else if leakSuspected {
            isZh
                ? "检测到来自 \(leakedDomains.joined(separator: ", ")) 的非预期发件域名，与别名备注「\(alias.note ?? "")」不符，建议立即销毁并生成洁净替代地址。"
                : "Detected unexpected sender domains (\(leakedDomains.joined(separator: ", "))) mismatched with alias note \"\(alias.note ?? "")\". Burn and replace immediately."
        } else if hasHigh {
            isZh ? "审计 \(messages.count) 封邮件后发现高风险异常信号，建议避免继续用于重要试用。" : "Audited \(messages.count) messages and flagged high-risk anomalies; avoid keeping this alias."
        } else {
            isZh ? "已审计 \(messages.count) 封邮件：发件域与备注一致，暂未发现第三方转卖或恶意诱导。" : "Audited \(messages.count) messages: sender domains match your alias purpose with no leakage detected."
        }

        let baseNote = (alias.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let replacementNote = baseNote.isEmpty ? (isZh ? "洁净替代别名" : "Clean Replacement") : "\(baseNote) #2"

        return TempMailAliasAuditResult(
            aliasId: alias.id,
            targetLanguage: targetLanguage,
            trustScore: trustScore,
            verdict: verdict,
            executiveBrief: brief,
            leakSuspected: leakSuspected,
            leakedDomains: leakedDomains,
            keySignals: allSignals.sorted { $0.severity > $1.severity },
            recommendedReplacementNote: replacementNote,
            fromCache: false,
            usedFallback: true
        )
    }

    public static func buildAliasAuditPrompt(
        alias: TempAlias,
        messages: [TempMessage],
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let langDesc = "\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))"
        let msgDigest = messages.prefix(12).map { "- from=\($0.fromAddr) | subj=\($0.subject) | snippet=\(String($0.textBody.prefix(240)))" }.joined(separator: "\n")
        return """
        TASK: Audit this disposable TempMail alias and its messages for vendor leakage, auto-renewal traps, and phishing. Output ONLY one JSON object in \(langDesc).
        Alias: \(alias.address) | Note: \(alias.note ?? "none")
        Messages:
        \(msgDigest.isEmpty ? "(none)" : msgDigest)
        JSON schema: {"trust_score":0,"verdict":"keep|extend|burn_and_replace","executive_brief":"2 sentences in \(langDesc)","leak_suspected":false,"leaked_domains":[],"recommended_replacement_note":"short clean note"}
        """
    }

    public static func parseAliasAuditResponse(
        rawText: String,
        alias: TempAlias,
        messages: [TempMessage],
        targetLanguage: TranslationTargetLanguage
    ) -> TempMailAliasAuditResult {
        struct RawAudit: Decodable {
            let trust_score: Int?; let verdict: String?; let executive_brief: String?
            let leak_suspected: Bool?; let leaked_domains: [String]?; let recommended_replacement_note: String?
        }
        let baseline = auditAliasHeuristically(alias: alias, messages: messages, targetLanguage: targetLanguage)
        guard let jsonStr = extractFirstJsonObject(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(RawAudit.self, from: data) else { return baseline }

        let mergedLeaked = Array(Set(baseline.leakedDomains + (parsed.leaked_domains ?? []))).sorted()
        return TempMailAliasAuditResult(
            aliasId: alias.id,
            targetLanguage: targetLanguage,
            trustScore: parsed.trust_score.map { min(100, max(0, $0)) } ?? baseline.trustScore,
            verdict: TempMailAliasVerdict.parse(parsed.verdict) ?? baseline.verdict,
            executiveBrief: nonEmpty(parsed.executive_brief) ?? baseline.executiveBrief,
            leakSuspected: (parsed.leak_suspected ?? false) || baseline.leakSuspected,
            leakedDomains: mergedLeaked,
            keySignals: baseline.keySignals,
            recommendedReplacementNote: nonEmpty(parsed.recommended_replacement_note) ?? baseline.recommendedReplacementNote,
            fromCache: false,
            usedFallback: false
        )
    }

    // MARK: - Cross-Language Opt-Out / Delete Studio + Fact Guard

    public static func primaryOutreachRecipient(for messages: [TempMessage], alias: TempAlias) -> String {
        if let latest = messages.sorted(by: { $0.receivedAtTs > $1.receivedAtTs }).first {
            let domain = senderDomain(from: latest.fromAddr)
            if !domain.isEmpty {
                let low = latest.fromAddr.lowercased()
                return (low.contains("noreply") || low.contains("no-reply")) ? "privacy@\(domain)" : latest.fromAddr
            }
        }
        return "privacy@example.com"
    }

    public static func buildOutreachSeedDraft(
        alias: TempAlias,
        messages: [TempMessage],
        goal: TempMailOutreachGoal,
        customNote: String
    ) -> (recipient: String, subject: String, body: String) {
        let recipient = primaryOutreachRecipient(for: messages, alias: alias)
        let noteTrimmed = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let extra = noteTrimmed.isEmpty ? "" : "\n\nAdditional reference: \(noteTrimmed)"
        let serviceLabel = alias.note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? alias.note! : senderDomain(from: recipient)

        switch goal {
        case .cancelTrial:
            return (recipient, "Request to Cancel Trial & Prevent Auto-Renewal (\(alias.address))",
                    "Hello \(serviceLabel) Support,\n\nPlease cancel the active trial or subscription registered under email address \(alias.address) immediately, and ensure no automatic renewal or recurring charge is applied.\n\nPlease reply with written confirmation.\(extra)\n\nThank you.")
        case .deleteAccount:
            return (recipient, "Data Erasure & Account Deletion Request (\(alias.address))",
                    "Hello \(serviceLabel) Privacy Team,\n\nPlease permanently delete the account and erase all personal data associated with email address \(alias.address), and confirm once deletion is complete.\(extra)\n\nThank you.")
        case .optOutMarketing:
            return (recipient, "Unsubscribe & Marketing Opt-Out Request (\(alias.address))",
                    "Hello,\n\nPlease remove email address \(alias.address) from all marketing mailing lists, promotional campaigns, and third-party partner sharing immediately.\(extra)\n\nThank you.")
        case .reportAbuse:
            return (recipient, "Unauthorized Address Sharing / Abuse Report (\(alias.address))",
                    "Hello Abuse & Privacy Team,\n\nThe unique address \(alias.address) was dedicated exclusively to \(serviceLabel) and is now receiving unauthorized third-party messages. Please investigate this leakage and cease all further transmissions.\(extra)\n\nRegards.")
        }
    }

    public static func verifyOutreachFactGuard(alias: TempAlias, body: String, messages: [TempMessage]) -> [String] {
        var missing: [String] = []
        if !body.lowercased().contains(alias.address.lowercased()) { missing.append(alias.address) }
        return missing
    }

    public static func demoOutreachDraft(
        alias: TempAlias,
        messages: [TempMessage],
        goal: TempMailOutreachGoal,
        targetLanguage: TranslationTargetLanguage,
        uiLanguage: TranslationTargetLanguage,
        customNote: String
    ) -> TempMailOutreachDraft {
        let seed = buildOutreachSeedDraft(alias: alias, messages: messages, goal: goal, customNote: customNote)
        let localized = localizedOutreachPair(goal: goal, alias: alias, language: targetLanguage, customNote: customNote)
        let back = localizedOutreachPair(goal: goal, alias: alias, language: uiLanguage, customNote: customNote)
        return TempMailOutreachDraft(
            goal: goal,
            targetLanguage: targetLanguage,
            recipientAddress: seed.recipient,
            subject: localized.subject,
            body: localized.body,
            backTranslation: back.body,
            factGuardWarnings: verifyOutreachFactGuard(alias: alias, body: localized.body, messages: messages),
            fromCache: false,
            usedFallback: true
        )
    }

    // MARK: - Private Multilingual Demo & String Helpers

    private static func translateDemoLine(_ text: String, targetLanguage: TranslationTargetLanguage) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if targetLanguage == .zhHans {
            if trimmed == "Confirm your beta launch invite" { return "确认您的 Beta 测试邀请" }
            if trimmed == "Welcome to the Beta Queue" { return "欢迎加入 Beta 优先体验队列" }
            return detectLanguage(for: trimmed) == .zhHans ? trimmed : "[中文译文] \(trimmed)"
        }
        if targetLanguage == .en && detectLanguage(for: trimmed) == .en { return trimmed }
        return "[\(targetLanguage.rawValue)] \(trimmed)"
    }

    private static func translateDemoParagraph(
        _ paragraph: String,
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if targetLanguage == .zhHans {
            if trimmed.contains("482910") && trimmed.contains("6 minutes") {
                return "请在 6 分钟内使用验证码 482910 激活您的抢先体验工作区。"
            }
            if trimmed.contains("early access list") {
                return "您已进入抢先体验名单，验证邮件将在稍后送达。"
            }
            if detectLanguage(for: trimmed) == .zhHans { return trimmed }
            var output = "【AI 译文】\(trimmed)"
            for entry in glossaryEntries where entry.isEnabled && entry.preserveOriginal {
                if trimmed.contains(entry.source) && !output.contains(entry.source) { output += " [\(entry.source)]" }
            }
            return output
        }
        if targetLanguage == .en && detectLanguage(for: trimmed) == .en { return trimmed }
        return "[\(targetLanguage.nativeName)] \(trimmed)"
    }

    private static func buildHeuristicSummary(
        message: TempMessage,
        classification: TempMailMessageClassification,
        verdict: TempMailKeepOrBurnVerdict,
        signals: [TempMailRiskSignal],
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let isZh = targetLanguage == .zhHans
        let classTitle = classification.localizedTitle(localeCode: isZh ? "zh-Hans" : "en")
        let verdictTitle = verdict.localizedTitle(localeCode: isZh ? "zh-Hans" : "en")
        if isZh {
            return signals.first.map {
                "该邮件属于「\(classTitle)」，发件人 \(message.fromAddr)。检测到重点风险：\($0.title)，建议「\(verdictTitle)」。"
            } ?? "该邮件属于「\(classTitle)」，来自 \(message.fromAddr)，未发现异常扣费或钓鱼诱导，建议「\(verdictTitle)」。"
        }
        return signals.first.map {
            "Classified as \(classTitle) from \(message.fromAddr). Flagged \($0.title); recommended: \(verdictTitle)."
        } ?? "Classified as \(classTitle) from \(message.fromAddr) with no billing traps or phishing lures. Recommended: \(verdictTitle)."
    }

    private static func buildVerdictReason(verdict: TempMailKeepOrBurnVerdict, signals: [TempMailRiskSignal], targetLanguage: TranslationTargetLanguage) -> String {
        let isZh = targetLanguage == .zhHans
        switch verdict {
        case .keepForTrial:
            return isZh ? "包含试用开通或队列状态信息，建议在试用结束前保留该别名。" : "Contains active trial onboarding details; keep until trial completes."
        case .keepForReceipt:
            return isZh ? "涉及账单或续费周期，保留以便后续核对或退订。" : "Contains billing/renewal terms; retain for receipt or cancellation tracking."
        case .safeToBurn:
            return isZh ? "一次性验证或通知已完成使命，用完验证码即可安全销毁。" : "Single-use verification or promo completed; safe to burn once finished."
        case .burnImmediately:
            return isZh ? "命中 \(signals.count) 项高危泄露或钓鱼特征，建议立即销毁并更换别名。" : "Triggered \(signals.count) high-risk leakage/phishing flags; burn immediately."
        }
    }

    private static func localizedOutreachPair(
        goal: TempMailOutreachGoal,
        alias: TempAlias,
        language: TranslationTargetLanguage,
        customNote: String
    ) -> (subject: String, body: String) {
        let noteTrimmed = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        switch language {
        case .zhHans:
            let extra = noteTrimmed.isEmpty ? "" : "\n\n补充信息：\(noteTrimmed)"
            switch goal {
            case .cancelTrial:
                return ("申请立即取消试用并关闭自动续费（\(alias.address)）",
                        "您好：\n\n请立即取消邮箱 \(alias.address) 名下的当前试用或订阅服务，并确保不会产生任何自动续费或扣款。请在完成后回复确认。\(extra)\n\n谢谢。")
            case .deleteAccount:
                return ("申请注销账号并彻底删除个人数据（\(alias.address)）",
                        "隐私合规团队您好：\n\n请永久注销与邮箱 \(alias.address) 关联的账号，并删除全部相关个人数据，完成后请邮件确认。\(extra)\n\n谢谢。")
            case .optOutMarketing:
                return ("退订全部营销邮件及第三方共享（\(alias.address)）",
                        "您好：\n\n请立即将邮箱 \(alias.address) 从所有营销推广列表及第三方合作共享名单中永久移除。\(extra)\n\n谢谢。")
            case .reportAbuse:
                return ("举报临时邮箱地址泄露与未授权发信（\(alias.address)）",
                        "安全与合规团队您好：\n\n专用临时邮箱 \(alias.address) 近期收到了未经授权的第三方来信，请核查地址泄露原因并停止后续发送。\(extra)\n\n此致。")
            }
        case .ja:
            let extra = noteTrimmed.isEmpty ? "" : "\n\n補足：\(noteTrimmed)"
            switch goal {
            case .cancelTrial:
                return ("トライアル解約および自動更新停止のお願い（\(alias.address)）",
                        "ご担当者様\n\nメールアドレス \(alias.address) に紐づくトライアルおよび自動更新を直ちに停止・解約してください。完了後、確認メールをお送りいただけますと幸いです。\(extra)\n\nよろしくお願いいたします。")
            case .deleteAccount:
                return ("アカウント削除および個人情報消去のお願い（\(alias.address)）",
                        "プライバシーご担当者様\n\nメールアドレス \(alias.address) に登録されているアカウントおよび関連個人データの完全削除をお願いいたします。\(extra)\n\nよろしくお願いいたします。")
            case .optOutMarketing:
                return ("配信停止（オプトアウト）のお願い（\(alias.address)）",
                        "ご担当者様\n\nメールアドレス \(alias.address) へのマーケティング配信および第三者提供を直ちに停止してください。\(extra)\n\nよろしくお願いいたします。")
            case .reportAbuse:
                return ("メールアドレス流出・不正配信の報告（\(alias.address)）",
                        "セキュリティご担当者様\n\n専用アドレス \(alias.address) 宛に第三者からの不正な送信を確認いたしました。流出経路の調査と配信停止をお願いいたします。\(extra)\n\nよろしくお願いいたします。")
            }
        default:
            let seed = buildOutreachSeedDraft(alias: alias, messages: [], goal: goal, customNote: customNote)
            return (seed.subject, seed.body)
        }
    }

    private static func snippetAround(keyword: String, in text: String) -> String {
        guard let range = text.range(of: keyword, options: .caseInsensitive) else { return String(text.prefix(90)) }
        let start = text.index(range.lowerBound, offsetBy: -24, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: 48, limitedBy: text.endIndex) ?? text.endIndex
        return String(text[start..<end]).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractFirstJsonObject(from text: String) -> String? {
        let cleaned = text.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end else { return nil }
        return String(cleaned[start...end])
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
