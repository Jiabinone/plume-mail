import Foundation
import PlumeModels

// MARK: - AI Outbox Failed-Delivery Bilingual Doctor & Safe-Retry Engine

public enum OutboxRecoveryAiEngine: Sendable {
    // MARK: - Credential & Token Sanitizer

    /// Redacts Bearer tokens, Authorization headers, OAuth/API secrets, and long Base64/random
    /// credential blobs before diagnostics leave the device or enter exported IT tickets.
    public static func sanitizeDiagnosticText(_ raw: String?) -> (sanitized: String, redactedCount: Int) {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return ("", 0)
        }
        var text = trimmed
        var totalRedactions = 0

        let patterns: [(String, String)] = [
            (#"(?i)(Authorization\s*:\s*(?:Bearer|Basic|Token|Digest|OAuth)\s+)([^\s,;]+)"#, "$1[REDACTED]"),
            (#"(?i)\b(Bearer\s+)([A-Za-z0-9\-._~+/]+=*)"#, "$1[REDACTED]"),
            (#"(?i)\b(AUTH\s+(?:PLAIN|LOGIN|XOAUTH2)\s+)([A-Za-z0-9+/=]{12,})"#, "$1[REDACTED]"),
            (#"\beyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}(?:\.[A-Za-z0-9_\-]+)?\b"#, "[REDACTED_JWT]"),
            (#"\b(?:ya29\.[A-Za-z0-9\-._]+|sk-[A-Za-z0-9_\-]{12,}|ghp_[A-Za-z0-9]{12,}|xox[baprs]-[A-Za-z0-9\-]+)\b"#, "[REDACTED_KEY]"),
            (#"(?i)\b(refresh_token|access_token|id_token|client_secret|api_key|apikey|password|passwd|secret)(\s*[=:]\s*)([^\s,;'"&]+)"#, "$1$2[REDACTED]"),
            (#"\b(?=[A-Za-z0-9+/=_-]{36,}\b)(?:[A-Za-z0-9+/]{36,}={0,2}|[0-9a-fA-F]{40,})\b"#, "[REDACTED_TOKEN]"),
        ]

        for (pattern, replacement) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            let matches = regex.numberOfMatches(in: text, options: [], range: nsRange)
            if matches > 0 {
                totalRedactions += matches
                text = regex.stringByReplacingMatches(in: text, options: [], range: nsRange, withTemplate: replacement)
            }
        }
        return (text, totalRedactions)
    }

    // MARK: - Safe-Retry Triage Filter

    /// Returns IDs of failed Outbox items safe to retry immediately without editing
    /// credentials, payload size, or recipient addresses.
    public static func safeRetryableItemIds(from items: [OutboxItem]) -> [String] {
        items.compactMap { item in
            guard item.status == .failed, item.attempts < 5 else { return nil }
            let (sanitized, _) = sanitizeDiagnosticText(item.lastError)
            let category = OutboxFailureCategory.classify(sanitized)
            let verdict = determineVerdict(for: item, category: category, sanitizedError: sanitized)
            return verdict.isSafeToRetryNow ? item.id : nil
        }
    }

    /// Extracts real 3-digit SMTP/HTTP status codes (e.g. 421, 535, 550, 552, 429, 401).
    public static func extractStatusCodes(from text: String) -> [String] {
        guard !text.isEmpty, let regex = try? NSRegularExpression(pattern: #"\b([45]\d{2})\b"#) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var codes: [String] = []
        for match in regex.matches(in: text, options: [], range: range) {
            if let r = Range(match.range(at: 1), in: text) {
                let code = String(text[r])
                if seen.insert(code).inserted { codes.append(code) }
            }
        }
        return codes
    }

    // MARK: - FNV-1a 6h SQLite KV Cache

    public static func cacheKey(
        item: OutboxItem,
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let langTag = OutboxAiExportLanguage.from(code: localeCode).rawValue
        let glossaryFp = TranslationGlossaryEntry.fingerprint(for: glossaryEntries)
        let (sanitizedErr, _) = sanitizeDiagnosticText(item.lastError)
        let recipients = item.to.map(\.address).joined(separator: ",")
        let raw = [
            "id=\(item.id)", "acct=\(item.accountId)", "attempts=\(item.attempts)",
            "subj=\(item.subject)", "to=\(recipients)", "err=\(sanitizedErr)",
            "lang=\(langTag)", "glossary=\(glossaryFp)",
        ].joined(separator: "\n")
        return "outbox_recovery_ai_v1_\(fnv1aHex(raw))"
    }

    public static func encodeCache(
        _ diagnosis: OutboxRecoveryAiDiagnosis,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard !diagnosis.isDemo else { return nil }
        let envelope = OutboxRecoveryAiCacheEnvelope(cachedAtTs: nowTs, diagnosis: diagnosis)
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(
        _ json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> OutboxRecoveryAiDiagnosis? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(OutboxRecoveryAiCacheEnvelope.self, from: data),
              !envelope.diagnosis.isDemo,
              nowTs - envelope.cachedAtTs <= OutboxRecoveryAiCacheEnvelope.ttlSeconds else {
            return nil
        }
        var result = envelope.diagnosis
        result.fromCache = true
        return result
    }

    // MARK: - Deterministic Verdict & Local Diagnosis

    public static func determineVerdict(
        for item: OutboxItem,
        category: OutboxFailureCategory,
        sanitizedError: String
    ) -> OutboxAiRecoveryVerdict {
        switch category {
        case .authentication: return .fixCredentialsFirst
        case .messageTooLarge: return .shrinkOrRewriteFirst
        case .recipientRejected:
            let lower = sanitizedError.lowercased()
            if containsAny(lower, ["spam", "policy", "blocked content", "suspicious", "554"]) &&
                !containsAny(lower, ["dmarc", "spf", "dkim", "user unknown", "no such user", "5.1.1"]) {
                return .shrinkOrRewriteFirst
            }
            return .verifyRecipientOrDns
        case .networkTimeout, .serverTemporary, .rateLimited:
            return item.attempts >= 5 ? .verifyRecipientOrDns : .safeImmediateRetry
        case .unknown:
            let lower = sanitizedError.lowercased()
            if containsAny(lower, ["401", "403", "invalid_grant", "token", "auth"]) { return .fixCredentialsFirst }
            if containsAny(lower, ["size", "attachment", "spam", "content"]) { return .shrinkOrRewriteFirst }
            return .verifyRecipientOrDns
        }
    }

    public static func analyzeLocally(
        item: OutboxItem,
        localeCode: String,
        isDemo: Bool = false
    ) -> OutboxRecoveryAiDiagnosis {
        let isZh = isChinese(localeCode)
        let (sanitizedErr, redactedCount) = sanitizeDiagnosticText(item.lastError)
        let category = OutboxFailureCategory.classify(sanitizedErr)
        let verdict = determineVerdict(for: item, category: category, sanitizedError: sanitizedErr)
        let codes = extractStatusCodes(from: sanitizedErr)
        let codeLabel = codes.first ?? category.rawValue.uppercased()

        let headline = localHeadline(verdict: verdict, category: category, codeLabel: codeLabel, attempts: item.attempts, isZh: isZh)
        let explanation = localExplanation(item: item, category: category, verdict: verdict, sanitizedErr: sanitizedErr, isZh: isZh)
        let gloss = localProtocolGloss(category: category, sanitizedErr: sanitizedErr, codes: codes, isZh: isZh)
        let checklist = localChecklist(verdict: verdict, accountId: item.accountId, isZh: isZh)

        let recipientLang = OutboxAiExportLanguage.from(code: localeCode)
        let defaultTone: OutboxAiTone = (verdict == .fixCredentialsFirst || verdict == .verifyRecipientOrDns) ? .formalPartner : .warmApology
        let draft = buildCourtesyDraftLocally(item: item, verdict: verdict, category: category, language: recipientLang, tone: defaultTone, uiLocaleCode: localeCode)

        let raw = OutboxRecoveryAiDiagnosis(
            itemId: item.id, accountId: item.accountId, subject: item.subject,
            failureCategory: category, localeCode: localeCode, verdict: verdict,
            headline: headline, plainExplanation: explanation, bilingualProtocolGloss: gloss,
            sanitizedErrorExcerpt: sanitizedErr.isEmpty ? (isZh ? "（未记录详细错误日志）" : "(No detailed error log recorded)") : sanitizedErr,
            redactedCredentialCount: redactedCount, checklist: checklist,
            factCheck: OutboxAiFactCheck(passed: true, verifiedStatusCodes: codes, verifiedAttempts: item.attempts, verifiedRecipientCount: item.to.count, redactedCredentialCount: redactedCount),
            defaultCourtesyDraft: draft, isHeuristicFallback: !isDemo, fromCache: false, isDemo: isDemo
        )
        return applyFactGuard(diagnosis: raw, item: item, localeCode: localeCode)
    }

    // MARK: - Responses API Prompt & Resilient JSON Parser

    public static func buildDiagnosisPrompt(
        item: OutboxItem,
        sanitizedError: String,
        redactedCount: Int,
        localBaseline: OutboxRecoveryAiDiagnosis,
        targetLanguage: OutboxAiExportLanguage,
        localeCode: String
    ) -> String {
        let recipients = item.to.map { addr in
            let domain = addr.address.split(separator: "@").last.map(String.init) ?? "unknown"
            return "\(addr.name ?? "") <***@\(domain)>"
        }.joined(separator: ", ")

        return """
        You are Plume Mail's AI Outbox Failed-Delivery Bilingual Doctor & Safe-Retry Guard.
        Write ALL human-facing explanations (`headline`, `plainExplanation`, `bilingualProtocolGloss`, `checklist`) in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)), keeping glossary terms verbatim.
        CRITICAL FACT GUARD:
        - Use ONLY status codes present in SANITIZED_ERROR (\(localBaseline.factCheck.verifiedStatusCodes.joined(separator: ", "))). Never invent SMTP/HTTP error codes.
        - Exact attempts = \(item.attempts). Exact recipientCount = \(item.to.count). Never restore redacted tokens.
        - Allowed verdicts: safe_immediate_retry | fix_credentials_first | shrink_or_rewrite_first | verify_recipient_or_dns.
        Return STRICT JSON ONLY (no markdown fences):
        {
          "verdict": "\(localBaseline.verdict.rawValue)",
          "headline": "1 concise sentence diagnosis",
          "plainExplanation": "2 short sentences explaining why sending failed and whether retry is safe",
          "bilingualProtocolGloss": "Clear bilingual/plain gloss of the SMTP or API error code",
          "checklist": [{ "title": "Step 1", "detail": "Concrete action", "actionHint": "none | retry_now | restore_draft | open_accounts_settings | open_studio" }],
          "courtesySubject": "Delay/reroute subject in \(targetLanguage.nativeName)",
          "courtesyBody": "Polite 2-3 sentence delay notice for the recipient",
          "backTranslation": "Back-translation into \(isChinese(localeCode) ? "Simplified Chinese" : "English")",
          "fidelitySummary": "1-sentence tone & accuracy check"
        }

        OUTBOX_CONTEXT:
        - itemId: \(item.id) | accountId: \(item.accountId) | subject: \(item.subject)
        - recipients (\(item.to.count)): \(recipients) | attempts: \(item.attempts) | redactedCredentials: \(redactedCount)
        - localCategory: \(localBaseline.failureCategory.rawValue)
        - SANITIZED_ERROR: \(sanitizedError)
        """
    }

    public static func parseDiagnosisResponse(
        _ rawText: String,
        item: OutboxItem,
        localBaseline: OutboxRecoveryAiDiagnosis,
        targetLanguage: OutboxAiExportLanguage,
        localeCode: String
    ) -> OutboxRecoveryAiDiagnosis? {
        let cleaned = extractJsonObjectString(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let parsedVerdict = str(json, ["verdict"]).flatMap(parseVerdict) ?? localBaseline.verdict
        let headline = str(json, ["headline"]) ?? localBaseline.headline
        let plainExplanation = str(json, ["plainExplanation", "plain_explanation"]) ?? localBaseline.plainExplanation
        let protocolGloss = str(json, ["bilingualProtocolGloss", "bilingual_protocol_gloss", "protocolGloss"]) ?? localBaseline.bilingualProtocolGloss

        var parsedSteps: [OutboxAiChecklistStep] = []
        for (idx, stepDict) in (arr(json, ["checklist"]) ?? []).prefix(4).enumerated() {
            guard let title = str(stepDict, ["title"]), let detail = str(stepDict, ["detail"]) else { continue }
            let hint = str(stepDict, ["actionHint", "action_hint"]).flatMap(OutboxAiStepActionHint.init(rawValue:)) ?? .none
            parsedSteps.append(OutboxAiChecklistStep(id: "ai-step-\(idx + 1)-\(item.id)", order: idx + 1, title: title, detail: detail, actionHint: hint))
        }

        let courtesyDraft = OutboxAiCourtesyDraft(
            targetLanguage: targetLanguage,
            tone: localBaseline.defaultCourtesyDraft.tone,
            subject: str(json, ["courtesySubject", "courtesy_subject"]) ?? localBaseline.defaultCourtesyDraft.subject,
            body: str(json, ["courtesyBody", "courtesy_body"]) ?? localBaseline.defaultCourtesyDraft.body,
            backTranslation: str(json, ["backTranslation", "back_translation"]) ?? localBaseline.defaultCourtesyDraft.backTranslation,
            fidelitySummary: str(json, ["fidelitySummary", "fidelity_summary"]) ?? localBaseline.defaultCourtesyDraft.fidelitySummary,
            isHeuristicFallback: false
        )

        let rawDiagnosis = OutboxRecoveryAiDiagnosis(
            itemId: item.id, accountId: item.accountId, subject: item.subject,
            failureCategory: localBaseline.failureCategory, localeCode: localeCode, verdict: parsedVerdict,
            headline: headline, plainExplanation: plainExplanation, bilingualProtocolGloss: protocolGloss,
            sanitizedErrorExcerpt: localBaseline.sanitizedErrorExcerpt,
            redactedCredentialCount: localBaseline.redactedCredentialCount,
            checklist: parsedSteps.isEmpty ? localBaseline.checklist : parsedSteps,
            factCheck: localBaseline.factCheck, defaultCourtesyDraft: courtesyDraft,
            isHeuristicFallback: false, fromCache: false, isDemo: false
        )
        return applyFactGuard(diagnosis: rawDiagnosis, item: item, localeCode: localeCode)
    }

    // MARK: - Fact Guard & Safe-Retry Override

    /// Ensures AI-generated diagnosis never invents unrecorded SMTP/HTTP codes, never leaks
    /// credentials, and never recommends immediate retry for hard credential/size/recipient blocks.
    public static func applyFactGuard(
        diagnosis: OutboxRecoveryAiDiagnosis,
        item: OutboxItem,
        localeCode: String
    ) -> OutboxRecoveryAiDiagnosis {
        let isZh = isChinese(localeCode)
        let (sanitizedErr, redactedCount) = sanitizeDiagnosticText(item.lastError)
        let realCodes = extractStatusCodes(from: sanitizedErr)
        let realCodeSet = Set(realCodes)
        let category = OutboxFailureCategory.classify(sanitizedErr)
        let deterministicVerdict = determineVerdict(for: item, category: category, sanitizedError: sanitizedErr)

        var notes: [String] = []
        var effectiveVerdict = diagnosis.verdict

        if effectiveVerdict == .safeImmediateRetry && deterministicVerdict != .safeImmediateRetry {
            effectiveVerdict = deterministicVerdict
            notes.append(
                isZh
                ? "安全护盾已拦截不安全重发建议，已锁定为「\(deterministicVerdict.localizedTitle(localeCode: localeCode))」。"
                : "Safe-Retry Guard overrode unsafe immediate retry to \"\(deterministicVerdict.localizedTitle(localeCode: localeCode))\"."
            )
        }

        let proseCodes = extractStatusCodes(from: "\(diagnosis.headline) \(diagnosis.plainExplanation) \(diagnosis.bilingualProtocolGloss)")
        let hallucinatedCodes = proseCodes.filter { !realCodeSet.contains($0) }
        if !hallucinatedCodes.isEmpty {
            notes.append(
                isZh
                ? "已标记未在原始日志中出现的状态码: \(hallucinatedCodes.joined(separator: ", "))"
                : "Flagged status code(s) absent from log: \(hallucinatedCodes.joined(separator: ", "))"
            )
        }

        let factCheck = OutboxAiFactCheck(
            passed: notes.isEmpty, verifiedStatusCodes: realCodes,
            verifiedAttempts: item.attempts, verifiedRecipientCount: item.to.count,
            redactedCredentialCount: redactedCount, notes: notes
        )

        return OutboxRecoveryAiDiagnosis(
            itemId: item.id, accountId: item.accountId, subject: item.subject,
            failureCategory: category, generatedAtTs: diagnosis.generatedAtTs, localeCode: localeCode,
            verdict: effectiveVerdict,
            headline: sanitizeDiagnosticText(diagnosis.headline).sanitized,
            plainExplanation: sanitizeDiagnosticText(diagnosis.plainExplanation).sanitized,
            bilingualProtocolGloss: sanitizeDiagnosticText(diagnosis.bilingualProtocolGloss).sanitized,
            sanitizedErrorExcerpt: sanitizedErr.isEmpty ? diagnosis.sanitizedErrorExcerpt : sanitizedErr,
            redactedCredentialCount: redactedCount, checklist: diagnosis.checklist,
            factCheck: factCheck, defaultCourtesyDraft: diagnosis.defaultCourtesyDraft,
            isHeuristicFallback: diagnosis.isHeuristicFallback, fromCache: diagnosis.fromCache, isDemo: diagnosis.isDemo
        )
    }

    // MARK: - 7-Language Courtesy Note + Back-Translation

    public static func buildCourtesyDraftLocally(
        item: OutboxItem,
        verdict: OutboxAiRecoveryVerdict,
        category: OutboxFailureCategory,
        language: OutboxAiExportLanguage,
        tone: OutboxAiTone,
        uiLocaleCode: String
    ) -> OutboxAiCourtesyDraft {
        let subj = item.subject.isEmpty ? "Message Update" : item.subject
        let rawName = item.to.first?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let greetingName = (rawName?.isEmpty == false) ? rawName! : ""
        let reasonClause = localizedDelayReason(verdict: verdict, category: category, language: language)
        let actionClause = localizedNextAction(verdict: verdict, language: language)

        let subject = courtesySubjectTemplate(originalSubject: subj, language: language, tone: tone)
        let body = courtesyBodyTemplate(greetingName: greetingName, originalSubject: subj, reasonClause: reasonClause, actionClause: actionClause, language: language, tone: tone)

        let uiLang = OutboxAiExportLanguage.from(code: uiLocaleCode)
        let backTranslation: String
        if uiLang == language {
            backTranslation = body
        } else {
            backTranslation = courtesyBodyTemplate(
                greetingName: greetingName, originalSubject: subj,
                reasonClause: localizedDelayReason(verdict: verdict, category: category, language: uiLang),
                actionClause: localizedNextAction(verdict: verdict, language: uiLang),
                language: uiLang, tone: tone
            )
        }

        let fidelity = isChinese(uiLocaleCode)
            ? "回译核验一致：已保留原邮件主题「\(subj)」，语气为「\(tone.localizedTitle(localeCode: uiLocaleCode))」，未泄露底层 SMTP 凭据。"
            : "Back-translation verified: preserves subject \"\(subj)\", uses \(tone.localizedTitle(localeCode: uiLocaleCode)) tone, and omits internal credentials."

        return OutboxAiCourtesyDraft(
            targetLanguage: language, tone: tone, subject: subject, body: body,
            backTranslation: backTranslation, fidelitySummary: fidelity, isHeuristicFallback: true
        )
    }

    public static func buildCourtesyPrompt(
        item: OutboxItem,
        diagnosis: OutboxRecoveryAiDiagnosis,
        language: OutboxAiExportLanguage,
        tone: OutboxAiTone,
        uiLocaleCode: String,
        userNote: String
    ) -> String {
        let recipient = item.to.first?.name ?? item.to.first?.address ?? "Recipient"
        let motherTongue = isChinese(uiLocaleCode) ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let noteSection = userNote.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        Draft a polite email delivery-delay / reroute courtesy note in \(language.nativeName) (\(language.rawValue)) with tone \(tone.rawValue) (\(tone.localizedTitle(localeCode: "en"))).
        CRITICAL: Never mention internal tokens, OAuth errors, or credentials. Provide accurate back-translation in \(motherTongue).
        Return STRICT JSON ONLY:
        {
          "subject": "Subject line in \(language.nativeName)",
          "body": "2-4 sentence polite message in \(language.nativeName)",
          "backTranslation": "Accurate translation of subject + body into \(motherTongue)",
          "fidelitySummary": "1-sentence verification note in \(motherTongue)"
        }
        Context: Original Subject=\(item.subject) | Primary Recipient=\(recipient) | Verdict=\(diagnosis.verdict.rawValue) | Note=\(noteSection.isEmpty ? "None" : noteSection)
        """
    }

    public static func parseCourtesyResponse(
        _ rawText: String,
        fallback: OutboxAiCourtesyDraft,
        uiLocaleCode: String
    ) -> OutboxAiCourtesyDraft {
        let cleaned = extractJsonObjectString(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = str(json, ["body"]), !body.isEmpty else {
            return fallback
        }
        return OutboxAiCourtesyDraft(
            targetLanguage: fallback.targetLanguage,
            tone: fallback.tone,
            subject: sanitizeDiagnosticText(str(json, ["subject"]) ?? fallback.subject).sanitized,
            body: sanitizeDiagnosticText(body).sanitized,
            backTranslation: sanitizeDiagnosticText(str(json, ["backTranslation", "back_translation"]) ?? fallback.backTranslation).sanitized,
            fidelitySummary: sanitizeDiagnosticText(str(json, ["fidelitySummary", "fidelity_summary"]) ?? fallback.fidelitySummary).sanitized,
            isHeuristicFallback: false
        )
    }

    // MARK: - 7-Language Sanitized IT Escalation Ticket

    public static func buildItEscalationTicket(
        item: OutboxItem,
        diagnosis: OutboxRecoveryAiDiagnosis,
        language: OutboxAiExportLanguage,
        uiLocaleCode: String
    ) -> String {
        let h = ticketHeadings(for: language)
        let domains = Array(Set(item.to.compactMap { $0.address.split(separator: "@").last.map(String.init) })).sorted()
        let domainLabel = domains.isEmpty ? "n/a" : domains.joined(separator: ", ")
        let codesLabel = diagnosis.factCheck.verifiedStatusCodes.isEmpty
            ? diagnosis.failureCategory.rawValue
            : diagnosis.factCheck.verifiedStatusCodes.joined(separator: ", ")
        let dateStr = Date(timeIntervalSince1970: TimeInterval(item.updatedAtTs)).formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: language.rawValue))
        )

        var lines: [String] = [
            "# \(h[0])", "",
            "- **\(h[1])**: `\(item.id)` (`\(item.accountId)`)",
            "- **\(h[2])**: \(item.subject.isEmpty ? "(No Subject)" : item.subject)",
            "- **\(h[3])**: \(item.to.count) (\(domainLabel))",
            "- **\(h[4])**: \(item.attempts) · \(dateStr)",
            "- **\(h[5])**: `\(codesLabel)` · `\(diagnosis.verdict.rawValue)`",
            "- **\(h[6])**: \(diagnosis.redactedCredentialCount)",
            "", "## \(h[7])", diagnosis.plainExplanation,
            "", "### \(h[8])", diagnosis.bilingualProtocolGloss,
            "", "## \(h[9])", "```text", diagnosis.sanitizedErrorExcerpt, "```",
            "", "## \(h[10])",
        ]
        for step in diagnosis.checklist {
            lines.append("\(step.order). **\(step.title)** — \(step.detail)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Dataset (--demo)

    public static func demoDiagnosis(for item: OutboxItem, localeCode: String) -> OutboxRecoveryAiDiagnosis {
        let isZh = isChinese(localeCode)
        let baseline = analyzeLocally(item: item, localeCode: localeCode, isDemo: true)
        let lowerErr = (item.lastError ?? "").lowercased()

        if lowerErr.contains("535") || lowerErr.contains("token expired") {
            let draft = buildCourtesyDraftLocally(item: item, verdict: .fixCredentialsFirst, category: .authentication, language: isZh ? .en : .ja, tone: .formalPartner, uiLocaleCode: localeCode)
            return OutboxRecoveryAiDiagnosis(
                itemId: item.id, accountId: item.accountId, subject: item.subject,
                failureCategory: .authentication, localeCode: localeCode, verdict: .fixCredentialsFirst,
                headline: isZh ? "账号 OAuth 凭据已过期（SMTP 535 5.7.8），禁止盲目重发。" : "Account OAuth token expired (SMTP 535 5.7.8) — re-authorize before retrying.",
                plainExplanation: isZh ? "远端服务器拒绝了当前授权令牌。继续点击重试只会被继续拒收，请先在「设置 → 账号」完成重新授权，再执行安全重发。" : "The mail provider rejected the expired OAuth credential. Blindly retrying will keep failing until you re-authorize this account in Settings → Accounts.",
                bilingualProtocolGloss: isZh ? "535 5.7.8 = 身份验证凭据无效或令牌已过期（Authentication Credentials Invalid / Token Expired）。" : "535 5.7.8 = Authentication credentials invalid or OAuth refresh token expired.",
                sanitizedErrorExcerpt: baseline.sanitizedErrorExcerpt, redactedCredentialCount: baseline.redactedCredentialCount,
                checklist: baseline.checklist, factCheck: baseline.factCheck, defaultCourtesyDraft: draft,
                isHeuristicFallback: false, fromCache: false, isDemo: true
            )
        }

        if lowerErr.contains("421") || lowerErr.contains("timed out") {
            let draft = buildCourtesyDraftLocally(item: item, verdict: .safeImmediateRetry, category: .networkTimeout, language: isZh ? .en : .zhHans, tone: .executiveConcise, uiLocaleCode: localeCode)
            return OutboxRecoveryAiDiagnosis(
                itemId: item.id, accountId: item.accountId, subject: item.subject,
                failureCategory: .networkTimeout, localeCode: localeCode, verdict: .safeImmediateRetry,
                headline: isZh ? "SMTP 421 连接超时属于瞬时网络抖动，可安全立即重发。" : "SMTP 421 connection timeout is transient — safe to retry immediately.",
                plainExplanation: isZh ? "发送端口 465 在建立 TLS 会话时短暂超时，邮件正文与收件人无误，无需恢复草稿，可直接安全重发。" : "The outbound connection to port 465 timed out transiently. Draft content and recipients are intact, so immediate retry is safe.",
                bilingualProtocolGloss: isZh ? "421 Connection timed out = 邮件网关临时连接超时或通道繁忙，属于可恢复瞬时故障。" : "421 Connection timed out = Transient SMTP relay timeout; safe for automated or manual retry.",
                sanitizedErrorExcerpt: baseline.sanitizedErrorExcerpt, redactedCredentialCount: baseline.redactedCredentialCount,
                checklist: baseline.checklist, factCheck: baseline.factCheck, defaultCourtesyDraft: draft,
                isHeuristicFallback: false, fromCache: false, isDemo: true
            )
        }

        return baseline
    }
}

// MARK: - Private Pure Helpers

private extension OutboxRecoveryAiEngine {
    static func isChinese(_ localeCode: String) -> Bool { localeCode.lowercased().hasPrefix("zh") }
    static func containsAny(_ text: String, _ needles: [String]) -> Bool { needles.contains { text.contains($0) } }

    static func fnv1aHex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in input.utf8 { hash ^= UInt64(byte); hash &*= 1_099_511_628_211 }
        return String(format: "%016llx", hash)
    }

    static func localHeadline(verdict: OutboxAiRecoveryVerdict, category: OutboxFailureCategory, codeLabel: String, attempts: UInt32, isZh: Bool) -> String {
        isZh ? "\(category.localizedTitle(localeCode: "zh-Hans"))（\(codeLabel) · 已尝试 \(attempts) 次）：\(verdict.localizedTitle(localeCode: "zh-Hans"))"
             : "\(category.localizedTitle(localeCode: "en")) (\(codeLabel) · \(attempts) attempt(s)): \(verdict.localizedTitle(localeCode: "en"))"
    }

    static func localExplanation(item: OutboxItem, category: OutboxFailureCategory, verdict: OutboxAiRecoveryVerdict, sanitizedErr: String, isZh: Bool) -> String {
        if verdict == .safeImmediateRetry {
            return isZh ? "本次投递因瞬时传输/限流受阻（已尝试 \(item.attempts) 次），原邮件与附件完好，可直接点击安全重发。"
                        : "Delivery paused due to a transient transport or throttling error (attempt \(item.attempts)). Message payload is intact and safe to retry."
        }
        if category == .authentication {
            return isZh ? "发送服务器拒绝了当前凭据或令牌。继续重试会重复报错，请先前往「设置 → 账号」重新授权后再重发。"
                        : "The outbound server rejected the account credentials or OAuth token. Re-authorize the account in Settings → Accounts before retrying."
        }
        if category == .messageTooLarge {
            return isZh ? "邮件正文或附件超出了服务器允许上限。请先恢复为草稿，压缩附件或改用云盘链接后重发。"
                        : "Message payload exceeds the server size ceiling. Restore to Draft, trim or link large attachments, and resend."
        }
        return isZh ? "投递遇到策略或收件地址阻断（\(sanitizedErr.prefix(80))）。请核验收件地址、SPF/DKIM/DMARC 状态或导出脱敏工单给 IT。"
                    : "Delivery hit a recipient or policy block (\(sanitizedErr.prefix(80))). Verify addresses, DNS/DMARC policy, or escalate to IT."
    }

    static func localProtocolGloss(category: OutboxFailureCategory, sanitizedErr: String, codes: [String], isZh: Bool) -> String {
        let codeStr = codes.isEmpty ? category.rawValue : codes.joined(separator: ", ")
        switch category {
        case .authentication: return isZh ? "协议状态 [\(codeStr)]：发信认证失败或 OAuth Refresh Token 失效。" : "Protocol [\(codeStr)]: Outbound SMTP/API authentication failed or OAuth token expired."
        case .networkTimeout: return isZh ? "协议状态 [\(codeStr)]：与远端发信服务器建立连接或 TLS 握手超时。" : "Protocol [\(codeStr)]: TCP or TLS handshake timed out reaching the outbound mail relay."
        case .rateLimited: return isZh ? "协议状态 [\(codeStr)]：短时发信频率或配额达到服务商临时上限。" : "Protocol [\(codeStr)]: Temporary provider sending-rate or quota throttle."
        case .messageTooLarge: return isZh ? "协议状态 [\(codeStr)]：MIME 编码后体积超出对端网关最大限制。" : "Protocol [\(codeStr)]: Encoded MIME message exceeds remote relay size limit."
        case .recipientRejected: return isZh ? "协议状态 [\(codeStr)]：收件箱不存在、域名拒收或 DMARC/SPF 策略未通过。" : "Protocol [\(codeStr)]: Unknown mailbox, relay policy denial, or SPF/DKIM/DMARC rejection."
        case .serverTemporary: return isZh ? "协议状态 [\(codeStr)]：远端服务器处于临时灰名单或繁忙状态，稍后可恢复。" : "Protocol [\(codeStr)]: Transient remote server busy/greylist status."
        case .unknown: return sanitizedErr.isEmpty ? (isZh ? "未附带标准 SMTP 状态码。" : "No standard SMTP status code attached.") : sanitizedErr
        }
    }

    static func localChecklist(verdict: OutboxAiRecoveryVerdict, accountId: String, isZh: Bool) -> [OutboxAiChecklistStep] {
        switch verdict {
        case .safeImmediateRetry:
            return [
                OutboxAiChecklistStep(id: "step-1", order: 1, title: isZh ? "确认网络稳定后安全重发" : "Retry once connection is steady", detail: isZh ? "本项属于瞬时故障，无需修改收件人或正文。" : "Transient failure — no draft edits required before retrying.", actionHint: .retryNow),
                OutboxAiChecklistStep(id: "step-2", order: 2, title: isZh ? "必要时先发跨语种进度说明" : "Send courtesy ETA note if time-sensitive", detail: isZh ? "若含合同/评审截点，可在工作室生成双语说明。" : "Use the studio to send a quick delay note if deadline-critical.", actionHint: .openStudio),
            ]
        case .fixCredentialsFirst:
            return [
                OutboxAiChecklistStep(id: "step-1", order: 1, title: isZh ? "重新授权账号（\(accountId)）" : "Re-authorize account (\(accountId))", detail: isZh ? "前往「设置 → 账号」刷新 OAuth 授权或更新应用专用密码。" : "Open Settings → Accounts to refresh OAuth consent or update App Password.", actionHint: .openAccountsSettings),
                OutboxAiChecklistStep(id: "step-2", order: 2, title: isZh ? "授权恢复后再点重试" : "Retry send after re-auth", detail: isZh ? "在账号状态显示在线后，回到此卡片重试发送。" : "Once the account reconnects cleanly, retry this queued message.", actionHint: .retryNow),
            ]
        case .shrinkOrRewriteFirst:
            return [
                OutboxAiChecklistStep(id: "step-1", order: 1, title: isZh ? "恢复至草稿箱编辑" : "Restore message to Drafts", detail: isZh ? "将失败邮件退回草稿箱以保留完整收件人与主题。" : "Moves the failed send back to Drafts while keeping recipients intact.", actionHint: .restoreDraft),
                OutboxAiChecklistStep(id: "step-2", order: 2, title: isZh ? "压缩附件或改用外部链接" : "Trim attachments or use a share link", detail: isZh ? "建议将单封邮件总附件控制在 18 MB 以内（含 Base64 膨胀）。" : "Keep raw attachments under ~18 MB to stay safely below 25 MB MIME limits.", actionHint: .none),
            ]
        case .verifyRecipientOrDns:
            return [
                OutboxAiChecklistStep(id: "step-1", order: 1, title: isZh ? "恢复草稿核对收件地址" : "Restore to Draft & verify addresses", detail: isZh ? "检查收件人拼写，剔除退信或已失效域名。" : "Check recipient spelling and remove invalid or deactivated addresses.", actionHint: .restoreDraft),
                OutboxAiChecklistStep(id: "step-2", order: 2, title: isZh ? "导出脱敏工单给 IT / 域名管理员" : "Escalate sanitized ticket to IT", detail: isZh ? "若提示 SPF/DKIM/DMARC 拒收，在工作室导出脱敏 Markdown 工单。" : "If SPF/DKIM/DMARC policy failed, export the sanitized IT ticket in Studio.", actionHint: .openStudio),
            ]
        }
    }

    static func localizedDelayReason(verdict: OutboxAiRecoveryVerdict, category: OutboxFailureCategory, language: OutboxAiExportLanguage) -> String {
        switch (language, verdict) {
        case (.zhHans, .safeImmediateRetry): return "邮件网关出现短暂传输波动"
        case (.zhHans, .fixCredentialsFirst): return "发信账号安全授权正在例行刷新"
        case (.zhHans, .shrinkOrRewriteFirst): return "附件体积触发了邮件网关传输限制"
        case (.zhHans, .verifyRecipientOrDns): return "跨网投递触发了例行域名安全校验"
        case (.en, .safeImmediateRetry): return "a brief mail relay timeout delayed delivery"
        case (.en, .fixCredentialsFirst): return "an account authentication refresh paused outbound delivery"
        case (.en, .shrinkOrRewriteFirst): return "attachment size limits held back the original dispatch"
        case (.en, .verifyRecipientOrDns): return "a domain routing check delayed delivery"
        case (.ja, .safeImmediateRetry): return "メール中継サーバーの一時的なタイムアウトにより送信が遅延しております"
        case (.ja, .fixCredentialsFirst): return "送信アカウントの認証更新に伴い、送信が一時保留となっております"
        case (.ja, .shrinkOrRewriteFirst): return "添付ファイル容量制限により元のメール送信が保留となりました"
        case (.ja, .verifyRecipientOrDns): return "宛先ドメインのセキュリティ確認により送信が保留となっております"
        case (.ko, _): return category == .messageTooLarge ? "첨부파일 용량 제한으로 발송이 일시 보류되었습니다" : "메일 서버의 일시적인 전송 지연으로 발송이 보류되었습니다"
        case (.de, _): return category == .messageTooLarge ? "aufgrund der Größenbeschränkung für Anhänge hat sich der Versand verzögert" : "aufgrund einer vorübergehenden Mailserver-Verzögerung wurde der Versand zurückgestellt"
        case (.fr, _): return category == .messageTooLarge ? "la limite de taille des pièces jointes a retardé l'envoi initial" : "un incident temporaire de passerelle a retardé l'acheminement"
        case (.es, _): return category == .messageTooLarge ? "el límite de tamaño de los archivos adjuntos retuvo el envío original" : "una incidencia temporal del servidor retrasó la entrega"
        }
    }

    static func localizedNextAction(verdict: OutboxAiRecoveryVerdict, language: OutboxAiExportLanguage) -> String {
        switch (language, verdict) {
        case (.zhHans, .safeImmediateRetry): return "我已触发安全重发，预计数分钟内送达；如未收到请随时告知。"
        case (.zhHans, _): return "我已调整附件/通道并正在重新发送，若您急需查看请告知，我可改用共享链接补发。"
        case (.en, .safeImmediateRetry): return "I have queued a safe retry and expect it to arrive within a few minutes."
        case (.en, _): return "I am updating the dispatch now and can also share a direct link if you need immediate access."
        case (.ja, .safeImmediateRetry): return "現在再送信を行っておりますので、数分以内に届く見込みです。"
        case (.ja, _): return "ただいま送信設定を調整して再送しております。お急ぎの場合は共有リンクにて別途お送りいたします。"
        case (.ko, _): return "현재 발송 설정을 점검해 재전송 중이며, 필요 시 공유 링크로 즉시 전달드리겠습니다."
        case (.de, _): return "Ich veranlasse gerade den erneuten Versand und stelle Ihnen bei Bedarf gern vorab einen Link bereit."
        case (.fr, _): return "Je procède immédiatement à un nouvel envoi et reste disponible pour partager un lien direct si nécessaire."
        case (.es, _): return "Estoy gestionando el reenvío de inmediato y puedo compartir un enlace directo si lo necesita con urgencia."
        }
    }

    static func courtesySubjectTemplate(originalSubject: String, language: OutboxAiExportLanguage, tone: OutboxAiTone) -> String {
        switch language {
        case .zhHans: return tone == .executiveConcise ? "跟进重发：\(originalSubject)" : "致歉与投递更新：\(originalSubject)"
        case .en: return tone == .executiveConcise ? "Delivery Update: \(originalSubject)" : "Apologies for Delay — Resending: \(originalSubject)"
        case .ja: return tone == .executiveConcise ? "再送のご案内：\(originalSubject)" : "送信遅延のお詫びと再送について：\(originalSubject)"
        case .ko: return "발송 지연 안내 및 재전송: \(originalSubject)"
        case .de: return "Hinweis zur Versandverzögerung: \(originalSubject)"
        case .fr: return "Suivi d'envoi différé : \(originalSubject)"
        case .es: return "Actualización de envío: \(originalSubject)"
        }
    }

    static func courtesyBodyTemplate(greetingName: String, originalSubject: String, reasonClause: String, actionClause: String, language: OutboxAiExportLanguage, tone: OutboxAiTone) -> String {
        let namePart = greetingName.isEmpty ? "" : " \(greetingName)"
        switch language {
        case .zhHans:
            let hello = greetingName.isEmpty ? "您好：" : "\(greetingName) 您好："
            let opener = tone == .formalPartner ? "谨就主题「\(originalSubject)」的邮件向您同步最新状态。" : "抱歉打扰，主题为「\(originalSubject)」的邮件因\(reasonClause)未能按时送达。"
            return "\(hello)\n\n\(opener)\(actionClause)\n\n给您带来不便敬请谅解。"
        case .en:
            let hello = "Hi\(namePart.isEmpty ? " there" : namePart),"
            let opener = tone == .executiveConcise ? "Quick note regarding \"\(originalSubject)\": \(reasonClause)." : "Apologies for the delay on \"\(originalSubject)\" — \(reasonClause)."
            return "\(hello)\n\n\(opener) \(actionClause)\n\nThank you for your patience."
        case .ja:
            let hello = greetingName.isEmpty ? "お世話になっております。" : "\(greetingName) 様\nいつもお世話になっております。"
            return "\(hello)\n\n件名「\(originalSubject)」につきまして、\(reasonClause)。\(actionClause)\n\nご不便をおかけし誠に恐れ入りますが、何卒よろしくお願い申し上げます。"
        case .ko:
            let hello = greetingName.isEmpty ? "안녕하세요." : "\(greetingName) 님, 안녕하세요."
            return "\(hello)\n\n\"\(originalSubject)\" 메일과 관련하여 \(reasonClause). \(actionClause)\n\n불편을 드려 대단히 죄송합니다."
        case .de:
            let hello = greetingName.isEmpty ? "Guten Tag," : "Guten Tag \(greetingName),"
            return "\(hello)\n\nbezüglich „\(originalSubject)“: \(reasonClause). \(actionClause)\n\nVielen Dank für Ihr Verständnis."
        case .fr:
            let hello = greetingName.isEmpty ? "Bonjour," : "Bonjour \(greetingName),"
            return "\(hello)\n\nConcernant « \(originalSubject) », \(reasonClause). \(actionClause)\n\nVeuillez nous excuser pour ce contretemps."
        case .es:
            let hello = greetingName.isEmpty ? "Hola," : "Hola \(greetingName),"
            return "\(hello)\n\nCon respecto a «\(originalSubject)», \(reasonClause). \(actionClause)\n\nDisculpe las molestias."
        }
    }

    static func ticketHeadings(for lang: OutboxAiExportLanguage) -> [String] {
        switch lang {
        case .zhHans: return ["Plume Mail — 脱敏发件故障 IT 升级工单", "发件箱与账号", "邮件主题", "收件域名汇总", "重试与时间", "错误码与安全护盾", "已脱敏凭据数", "AI 双语根因诊断", "协议双语译文", "已脱敏错误日志", "建议 IT / 管理员排查步骤"]
        case .en: return ["Plume Mail — Sanitized Outbox Escalation Ticket", "Outbox & Account", "Subject", "Recipient Domains", "Attempts & Timestamp", "Status Codes & Guard Verdict", "Redacted Secrets", "AI Root-Cause Diagnosis", "Protocol Gloss", "Sanitized Error Log", "Recommended IT Actions"]
        case .ja: return ["Plume Mail — 匿名化済み送信障害 IT エスカレーション", "送信トレイ / アカウント", "件名", "宛先ドメイン", "試行回数・時刻", "ステータスコード・判定", "マスク済み機密数", "AI 根本原因診断", "プロトコル解説", "匿名化エラーログ", "IT 管理者向け推奨対応"]
        case .ko: return ["Plume Mail — 비식별 발송 장애 IT 에스컬레이션 티켓", "발신함 및 계정", "제목", "수신 도메인", "시도 횟수 및 시각", "상태 코드 및 가드 판정", "마스킹된 자격 증명", "AI 원인 진단", "프로토콜 요약", "비식별 오류 로그", "권장 IT 조치"]
        case .de: return ["Plume Mail — Bereinigtes IT-Eskalationsticket", "Postausgang & Konto", "Betreff", "Empfänger-Domains", "Versuche & Zeitstempel", "Statuscodes & Bewertung", "Bereinigte Geheimnisse", "KI-Ursachenanalyse", "Protokoll-Erläuterung", "Bereinigtes Fehlerprotokoll", "Empfohlene IT-Schritte"]
        case .fr: return ["Plume Mail — Ticket d'Escalade IT Anonymisé", "Boîte d'envoi & Compte", "Objet", "Domaines destinataires", "Tentatives & Horodatage", "Codes & Verdict", "Secrets masqués", "Diagnostic IA", "Glossaire protocole", "Journal anonymisé", "Actions IT recommandées"]
        case .es: return ["Plume Mail — Ticket IT Saneado de Entrega Fallida", "Bandeja de salida y Cuenta", "Asunto", "Dominios destinatarios", "Intentos y Fecha", "Códigos y Veredicto", "Secretos redactados", "Diagnóstico de Causa Raíz", "Glosa de Protocolo", "Registro de Error Saneado", "Acciones Recomendadas de TI"]
        }
    }

    static func parseVerdict(_ raw: String) -> OutboxAiRecoveryVerdict? {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = OutboxAiRecoveryVerdict(rawValue: norm) { return exact }
        switch norm.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "") {
        case "safeimmediateretry", "saferetry": return .safeImmediateRetry
        case "fixcredentialsfirst", "fixauth": return .fixCredentialsFirst
        case "shrinkorrewritefirst", "shrinkpayload": return .shrinkOrRewriteFirst
        case "verifyrecipientordns", "verifydns": return .verifyRecipientOrDns
        default: return nil
        }
    }

    static func extractJsonObjectString(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let endFence = text.range(of: "```", options: .backwards) { text = String(text[..<endFence.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return text }
        return String(text[first...last])
    }

    static func str(_ dict: [String: Any], _ keys: [String]) -> String? {
        for key in keys { if let v = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { return v } }
        return nil
    }

    static func arr(_ dict: [String: Any], _ keys: [String]) -> [[String: Any]]? {
        for key in keys { if let items = dict[key] as? [[String: Any]] { return items } }
        return nil
    }
}
