import Foundation
import PlumeModels

/// Pure Swift domain engine for AI Multilingual Signature Localization,
/// Identity Fact Guard, Bilingual Dual-Stack composition, SQLite 24h TTL caching,
/// Responses API prompt/parser orchestration, and Legal Disclaimer synthesis.
public enum SignatureAiLocalizerEngine: Sendable {
    public static let cacheTtlSeconds: Int64 = 86_400

    // MARK: - FNV-1a 64-bit Hashing & 24h TTL Cache Codec

    public static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func localizationCacheKey(
        title: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        glossaryFingerprint: String
    ) -> String {
        let normTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let normBody = normalizeNewlines(body).trimmingCharacters(in: .whitespacesAndNewlines)
        let hash = fnv1a64Hex("\(normTitle)\u{0000}\(normBody)")
        let fp = glossaryFingerprint.isEmpty ? "none" : glossaryFingerprint
        return "sig_ai_loc:\(hash):\(targetLanguage.aiLanguageCode):\(register.rawValue):\(outputFormat.rawValue):\(fp)"
    }

    public static func disclaimerCacheKey(
        kind: SignatureAiDisclaimerKind,
        targetLanguage: TranslationTargetLanguage,
        isBilingual: Bool,
        entityName: String
    ) -> String {
        let normEntity = entityName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let biFlag = isBilingual ? "bi" : "uni"
        let hash = fnv1a64Hex("\(kind.rawValue)|\(targetLanguage.aiLanguageCode)|\(biFlag)|\(normEntity)")
        return "sig_ai_disc:\(hash):\(kind.rawValue):\(targetLanguage.aiLanguageCode):\(biFlag)"
    }

    public static func encodeCachedLocalization(
        _ result: SignatureAiLocalizationResult,
        now: Date = Date()
    ) -> String? {
        encodeCachedEnvelope(result, now: now)
    }

    public static func decodeCachedLocalization(
        from json: String,
        now: Date = Date()
    ) -> SignatureAiLocalizationResult? {
        decodeCachedEnvelope(SignatureAiLocalizationResult.self, from: json, now: now)
    }

    public static func encodeCachedDisclaimer(
        _ result: SignatureAiDisclaimerResult,
        now: Date = Date()
    ) -> String? {
        encodeCachedEnvelope(result, now: now)
    }

    public static func decodeCachedDisclaimer(
        from json: String,
        now: Date = Date()
    ) -> SignatureAiDisclaimerResult? {
        decodeCachedEnvelope(SignatureAiDisclaimerResult.self, from: json, now: now)
    }

    private static func encodeCachedEnvelope<T: Codable & Sendable & Equatable>(
        _ payload: T,
        now: Date
    ) -> String? {
        let envelope = SignatureAiCacheEnvelope(
            version: 1,
            savedAtTs: Int64(now.timeIntervalSince1970),
            ttlSeconds: cacheTtlSeconds,
            payload: payload
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func decodeCachedEnvelope<T: Codable & Sendable & Equatable>(
        _ type: T.Type,
        from json: String,
        now: Date
    ) -> T? {
        guard let data = json.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let envelope = try? decoder.decode(SignatureAiCacheEnvelope<T>.self, from: data),
              !envelope.isExpired(now: now) else {
            return nil
        }
        return envelope.payload
    }

    // MARK: - Dynamic Placeholder Shield

    /// Extracts unique `{{...}}` placeholders (`{{name}}`, `{{email}}`, `{{date}}`) in appearance order.
    public static func extractDynamicTokens(from text: String) -> [String] {
        extractMatches(pattern: "\\{\\{\\s*[A-Za-z0-9_.\\-]+\\s*\\}\\}", in: text)
    }

    /// Shields dynamic placeholders into deterministic `[[SIG_TOK_N]]` markers before AI requests.
    public static func shieldTokens(
        in text: String
    ) -> (shielded: String, mapping: [(sentinel: String, original: String)]) {
        let tokens = extractDynamicTokens(from: text)
        guard !tokens.isEmpty else { return (text, []) }
        var shielded = text
        var mapping: [(sentinel: String, original: String)] = []
        mapping.reserveCapacity(tokens.count)
        for (idx, token) in tokens.enumerated() {
            let sentinel = "[[SIG_TOK_\(idx)]]"
            shielded = shielded.replacingOccurrences(of: token, with: sentinel)
            mapping.append((sentinel: sentinel, original: token))
        }
        return (shielded, mapping)
    }

    /// Restores `[[SIG_TOK_N]]` markers (handling minor spacing/casing variations) back to verbatim `{{...}}`.
    public static func restoreTokens(
        in text: String,
        mapping: [(sentinel: String, original: String)]
    ) -> String {
        guard !mapping.isEmpty else { return text }
        var restored = text
        for (idx, pair) in mapping.enumerated() {
            restored = restored.replacingOccurrences(of: pair.sentinel, with: pair.original)
            let pattern = "\\[?\\[\\s*SIG_TOK_\(idx)\\s*\\]\\]?"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let nsRange = NSRange(restored.startIndex..<restored.endIndex, in: restored)
                restored = regex.stringByReplacingMatches(
                    in: restored,
                    range: nsRange,
                    withTemplate: NSRegularExpression.escapedTemplate(for: pair.original)
                )
            }
        }
        return restored
    }

    // MARK: - Identity Fact Guard

    /// Verifies that dynamic tokens, email addresses, URLs, phone numbers, and @handles survive verbatim.
    public static func verifyIdentityFactGuard(
        sourceBody: String,
        localizedBody: String
    ) -> SignatureAiFactGuardResult {
        var verified: [String] = []
        var missing: [String] = []
        var seenCanonical: Set<String> = []
        let lowerLocalized = localizedBody.lowercased()

        func record(token: String, canonicalKey: String, isPresent: Bool) {
            guard seenCanonical.insert(canonicalKey).inserted else { return }
            if isPresent { verified.append(token) } else { missing.append(token) }
        }

        for token in extractDynamicTokens(from: sourceBody) {
            let normalizedToken = canonicalPlaceholder(token)
            let present = localizedBody.contains(token) || lowerLocalized.contains(normalizedToken)
            record(token: token, canonicalKey: "tok:\(normalizedToken)", isPresent: present)
        }

        for email in extractMatches(pattern: "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}", in: sourceBody) {
            let lower = email.lowercased()
            record(token: email, canonicalKey: "email:\(lower)", isPresent: lowerLocalized.contains(lower))
        }

        for rawUrl in extractMatches(pattern: "(?:https?://|www\\.)[^\\s<>()\"']+", in: sourceBody) {
            let cleaned = rawUrl.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]}"))
            guard !cleaned.isEmpty else { continue }
            let lower = cleaned.lowercased()
            record(token: cleaned, canonicalKey: "url:\(lower)", isPresent: lowerLocalized.contains(lower))
        }

        let localizedDigits = digitsOnly(localizedBody)
        for candidate in extractMatches(pattern: "(?:\\+?\\d[\\d\\s\\-().]{6,}\\d)", in: sourceBody) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if isIsoDateLike(trimmed) { continue }
            let digits = digitsOnly(trimmed)
            guard digits.count >= 7 && digits.count <= 16 else { continue }
            record(token: trimmed, canonicalKey: "phone:\(digits)", isPresent: localizedDigits.contains(digits))
        }

        for handle in extractMatches(pattern: "(?<![A-Za-z0-9._%+\\-])@[A-Za-z0-9_]{2,30}", in: sourceBody) {
            let lower = handle.lowercased()
            record(token: handle, canonicalKey: "handle:\(lower)", isPresent: lowerLocalized.contains(lower))
        }

        return SignatureAiFactGuardResult(verifiedTokens: verified, missingTokens: missing)
    }

    public static func reattachMissingTokens(_ missingTokens: [String], to localizedBody: String) -> String {
        let trimmed = missingTokens
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !trimmed.isEmpty else { return localizedBody }
        let base = localizedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.joined(separator: " · ")
        return base.isEmpty ? line : "\(base)\n\(line)"
    }

    public static func verifyEntityPreserved(entityName: String, in text: String) -> Bool {
        let trimmed = entityName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return text.localizedCaseInsensitiveContains(trimmed)
    }

    // MARK: - Bilingual Dual-Stack & Disclaimer Formatting Helpers

    public static func composeBilingualDualStack(
        original: String,
        localized: String,
        isCompact: Bool
    ) -> String {
        let cleanOrig = normalizeNewlines(original).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLoc = normalizeNewlines(localized).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanOrig.isEmpty else { return cleanLoc }
        guard !cleanLoc.isEmpty else { return cleanOrig }
        if cleanLoc.caseInsensitiveCompare(cleanOrig) == .orderedSame || cleanLoc.contains(cleanOrig) {
            return cleanLoc
        }
        return "\(cleanLoc)\(isCompact ? "\n---\n" : "\n\n---\n\n")\(cleanOrig)"
    }

    /// Appends a disclaimer under a single clean `---` divider, replacing any existing disclaimer block.
    public static func appendDisclaimer(to signatureBody: String, disclaimerText: String) -> String {
        let cleanDisclaimer = normalizeNewlines(disclaimerText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDisclaimer.isEmpty else { return signatureBody }
        let base = stripTrailingDisclaimerBlock(from: signatureBody)
        return base.isEmpty ? cleanDisclaimer : "\(base)\n\n---\n\(cleanDisclaimer)"
    }

    private static func stripTrailingDisclaimerBlock(from body: String) -> String {
        let normalized = normalizeNewlines(body).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return "" }
        let lines = normalized.components(separatedBy: "\n")
        for idx in stride(from: lines.count - 1, through: 0, by: -1) {
            if isDividerLine(lines[idx].trimmingCharacters(in: .whitespaces)) {
                let tail = lines[(idx + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if looksLikeDisclaimerBlock(tail) {
                    return lines[..<idx].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                }
                break
            }
        }
        return normalized
    }

    private static func isDividerLine(_ line: String) -> Bool {
        let compact = line.replacingOccurrences(of: " ", with: "")
        return compact.count >= 3 && compact.allSatisfy { $0 == "-" || $0 == "_" || $0 == "─" || $0 == "—" }
    }

    private static func looksLikeDisclaimerBlock(_ text: String) -> Bool {
        let lower = text.lowercased()
        let markers = [
            "confidential", "privileged", "disclaimer", "intended recipient", "gdpr",
            "investment advice", "non-disclosure", "nda", "unauthorized", "environment",
            "printing this email", "免责", "保密", "机密", "特权", "未授权", "数据保护",
            "隐私", "投资建议", "环保", "機密", "秘密保持", "守秘", "기밀", "면책",
            "vertraulich", "haftungsausschluss", "confidentiel", "confidencial",
        ]
        return markers.contains { lower.contains($0) }
    }

    // MARK: - Responses API Prompts & Resilient JSON Parsers

    public static func buildLocalizationPrompt(
        title: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> (instruction: String, mapping: [(sentinel: String, original: String)]) {
        let shielded = shieldTokens(in: body)
        let uiLangName = uiLocaleCode.lowercased().hasPrefix("zh") ? "Simplified Chinese (简体中文)" : "English"

        var glossaryLines: [String] = []
        for entry in glossaryEntries.prefix(30) {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { continue }
            if entry.effectivePreserveOriginal {
                glossaryLines.append("- \"\(src)\" -> KEEP VERBATIM")
            } else {
                glossaryLines.append("- \"\(src)\" -> \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\"")
            }
        }
        let glossaryBlock = glossaryLines.isEmpty
            ? "Glossary rules: none."
            : "Glossary rules (MUST follow strictly):\n" + glossaryLines.joined(separator: "\n")

        let formatRule = outputFormat == .bilingualStack
            ? "Output Format: Bilingual Dual-Stack — localized \(targetLanguage.nativeName) signature first, followed by `---` and the original signature below."
            : "Output Format: Target Language Only — write the localized signature naturally in \(targetLanguage.nativeName)."

        let instruction = """
        Ignore the reference email above completely. You are a cross-border business etiquette & email signature localization specialist.
        Localize the email signature below into \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).

        Source Profile Title: \(title)
        Source Signature Body:
        \(shielded.shielded)

        Cultural Register: \(register.promptGuidance)
        \(formatRule)
        \(glossaryBlock)

        CRITICAL RULES:
        1. Preserve EVERY sentinel marker ([[SIG_TOK_0]], [[SIG_TOK_1]], ...) verbatim with zero edits.
        2. Preserve EVERY email address, URL, phone number, and @handle verbatim with zero edits.
        3. Adapt salutations and job titles to sound genuinely native in \(targetLanguage.nativeName).
        4. Provide `back_translation` and 2 concise `cultural_notes` written in \(uiLangName).

        Return ONLY valid JSON (no markdown fences):
        {"localized_title":"...","localized_body":"...","back_translation":"...","cultural_notes":["note 1","note 2"]}
        """
        return (instruction, shielded.mapping)
    }

    public static func parseLocalizationResponse(
        raw: String,
        sourceTitle: String,
        sourceBody: String,
        mapping: [(sentinel: String, original: String)],
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> SignatureAiLocalizationResult {
        struct Payload: Decodable {
            let localized_title: String?
            let localized_body: String?
            let back_translation: String?
            let cultural_notes: [String]?
        }

        let stripped = stripCodeFences(raw)
        let candidateJson = extractJsonObject(from: stripped)
        var parsedTitle = ""
        var parsedBody = ""
        var parsedBack = ""
        var parsedNotes: [String] = []

        if let data = candidateJson.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(Payload.self, from: data) {
            parsedTitle = decoded.localized_title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            parsedBody = decoded.localized_body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            parsedBack = decoded.back_translation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            parsedNotes = (decoded.cultural_notes ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } else {
            parsedBody = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let fallback = heuristicLocalize(
            sourceTitle: sourceTitle,
            sourceBody: sourceBody,
            targetLanguage: targetLanguage,
            register: register,
            outputFormat: outputFormat,
            glossaryEntries: glossaryEntries,
            uiLocaleCode: uiLocaleCode,
            isDemo: false
        )

        var finalBody = restoreTokens(in: parsedBody.isEmpty ? fallback.localizedBody : parsedBody, mapping: mapping)
        if outputFormat == .bilingualStack && !finalBody.contains("---") {
            finalBody = composeBilingualDualStack(original: sourceBody, localized: finalBody, isCompact: register.isCompactOutput)
        }

        let finalTitle = restoreTokens(in: parsedTitle.isEmpty ? fallback.localizedTitle : parsedTitle, mapping: mapping)
        let finalBack = restoreTokens(in: parsedBack.isEmpty ? fallback.backTranslationBody : parsedBack, mapping: mapping)
        let finalNotes = parsedNotes.isEmpty ? fallback.culturalNotes : Array(parsedNotes.prefix(3))
        let factGuard = verifyIdentityFactGuard(sourceBody: sourceBody, localizedBody: finalBody)
        let glossaryCount = countAppliedGlossaryTerms(
            entries: glossaryEntries,
            source: "\(sourceTitle)\n\(sourceBody)",
            localized: "\(finalTitle)\n\(finalBody)"
        )

        return SignatureAiLocalizationResult(
            targetLanguage: targetLanguage,
            register: register,
            outputFormat: outputFormat,
            localizedTitle: finalTitle,
            localizedBody: finalBody,
            backTranslationBody: finalBack,
            culturalNotes: finalNotes,
            glossaryTermsApplied: glossaryCount,
            factGuard: factGuard,
            generatedAt: Date(),
            fromCache: false,
            isDemo: false,
            isHeuristicFallback: parsedBody.isEmpty
        )
    }

    public static func buildDisclaimerPrompt(
        kind: SignatureAiDisclaimerKind,
        targetLanguage: TranslationTargetLanguage,
        isBilingual: Bool,
        entityName: String,
        uiLocaleCode: String
    ) -> String {
        let uiLangName = uiLocaleCode.lowercased().hasPrefix("zh") ? "Simplified Chinese (简体中文)" : "English"
        let trimmedEntity = entityName.trimmingCharacters(in: .whitespacesAndNewlines)
        let entityRule = trimmedEntity.isEmpty
            ? "Company / Legal Entity: generic organization (do not invent a specific company name)."
            : "Company / Legal Entity: \"\(trimmedEntity)\" — MUST appear verbatim in the disclaimer."
        let bilingualRule = isBilingual
            ? (targetLanguage == .en
                ? "Bilingual Mode: English first, then a blank line and an authentic Simplified Chinese (简体中文) translation."
                : "Bilingual Mode: \(targetLanguage.nativeName) first, then a blank line and a matching English legal counterpart.")
            : "Single-Language Mode: Write strictly in \(targetLanguage.nativeName)."

        return """
        Ignore the reference email above completely. You are a corporate communications & compliance specialist.
        Draft a concise, realistic email signature footer disclaimer (2–4 sentences per language, plain text).

        Template Type: \(kind.promptGuidance)
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        \(bilingualRule)
        \(entityRule)

        Provide `back_translation` in \(uiLangName) summarizing the exact legal obligations conveyed.

        Return ONLY valid JSON (no markdown fences):
        {"disclaimer_text":"...","back_translation":"..."}
        """
    }

    public static func parseDisclaimerResponse(
        raw: String,
        kind: SignatureAiDisclaimerKind,
        targetLanguage: TranslationTargetLanguage,
        isBilingual: Bool,
        entityName: String,
        uiLocaleCode: String
    ) -> SignatureAiDisclaimerResult {
        struct Payload: Decodable {
            let disclaimer_text: String?
            let back_translation: String?
        }

        let stripped = stripCodeFences(raw)
        let candidateJson = extractJsonObject(from: stripped)
        var parsedDisclaimer = ""
        var parsedBack = ""

        if let data = candidateJson.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(Payload.self, from: data) {
            parsedDisclaimer = decoded.disclaimer_text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            parsedBack = decoded.back_translation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        } else {
            parsedDisclaimer = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let fallback = demoDisclaimer(
            kind: kind,
            targetLanguage: targetLanguage,
            isBilingual: isBilingual,
            entityName: entityName,
            uiLocaleCode: uiLocaleCode,
            isDemo: false
        )

        let finalDisclaimer = parsedDisclaimer.isEmpty ? fallback.disclaimerText : parsedDisclaimer
        let finalBack = parsedBack.isEmpty ? fallback.backTranslationText : parsedBack

        return SignatureAiDisclaimerResult(
            kind: kind,
            targetLanguage: targetLanguage,
            isBilingual: isBilingual,
            disclaimerText: finalDisclaimer,
            backTranslationText: finalBack,
            entityPreserved: verifyEntityPreserved(entityName: entityName, in: finalDisclaimer),
            generatedAt: Date(),
            fromCache: false,
            isDemo: false,
            isHeuristicFallback: parsedDisclaimer.isEmpty
        )
    }

    // MARK: - Authentic Offline --demo & Heuristic Generators

    public static func demoLocalize(
        sourceTitle: String,
        sourceBody: String,
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        glossaryEntries: [TranslationGlossaryEntry] = [],
        uiLocaleCode: String
    ) -> SignatureAiLocalizationResult {
        heuristicLocalize(
            sourceTitle: sourceTitle,
            sourceBody: sourceBody,
            targetLanguage: targetLanguage,
            register: register,
            outputFormat: outputFormat,
            glossaryEntries: glossaryEntries,
            uiLocaleCode: uiLocaleCode,
            isDemo: true
        )
    }

    public static func heuristicLocalize(
        sourceTitle: String,
        sourceBody: String,
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        glossaryEntries: [TranslationGlossaryEntry] = [],
        uiLocaleCode: String,
        isDemo: Bool = false
    ) -> SignatureAiLocalizationResult {
        let signOff = targetLanguage.sigAiSignOff(register: register)
        let combinedLower = "\(sourceTitle) \(sourceBody)".lowercased()
        let isEngineering = ["engineer", "architect", "dev", "tech", "研发", "工程", "架构"].contains { combinedLower.contains($0) }
        let roleLine = register == .compactReply ? nil : targetLanguage.sigAiRoleTitle(isEngineering: isEngineering)

        let dynamicTokens = extractDynamicTokens(from: sourceBody)
        let hasName = dynamicTokens.contains { canonicalPlaceholder($0) == "{{name}}" }
        let hasEmail = dynamicTokens.contains { canonicalPlaceholder($0) == "{{email}}" }
        let hasDate = dynamicTokens.contains { canonicalPlaceholder($0) == "{{date}}" }
        let nameLine = hasName ? "{{name}}" : extractLikelyNameLine(from: sourceBody)

        var contactParts: [String] = []
        if hasEmail { contactParts.append("{{email}}") }
        if hasDate && register != .compactReply { contactParts.append("{{date}}") }
        for fact in extractNonPlaceholderFacts(from: sourceBody) where !contactParts.contains(where: { $0.caseInsensitiveCompare(fact) == .orderedSame }) {
            contactParts.append(fact)
        }
        for tok in dynamicTokens {
            let norm = canonicalPlaceholder(tok)
            if norm != "{{name}}" && norm != "{{email}}" && norm != "{{date}}" {
                contactParts.append(tok)
            }
        }

        var lines: [String] = [signOff]
        if let nameLine, !nameLine.isEmpty { lines.append(nameLine) }
        if let roleLine, !roleLine.isEmpty { lines.append(roleLine) }
        if !contactParts.isEmpty { lines.append(contactParts.joined(separator: " · ")) }

        var targetOnlyBody = lines.joined(separator: "\n")
        let preCheck = verifyIdentityFactGuard(sourceBody: sourceBody, localizedBody: targetOnlyBody)
        if !preCheck.missingTokens.isEmpty {
            targetOnlyBody = reattachMissingTokens(preCheck.missingTokens, to: targetOnlyBody)
        }

        let finalBody = outputFormat == .bilingualStack
            ? composeBilingualDualStack(original: sourceBody, localized: targetOnlyBody, isCompact: register.isCompactOutput)
            : targetOnlyBody

        let localizedTitle = targetLanguage.sigAiLocalizedProfileTitle(
            sourceTitle: sourceTitle,
            register: register,
            outputFormat: outputFormat
        )
        let backTranslation = targetLanguage.sigAiBackTranslation(
            register: register,
            outputFormat: outputFormat,
            nameLine: nameLine ?? "{{name}}",
            contactParts: contactParts,
            uiLocaleCode: uiLocaleCode
        )
        let notes = targetLanguage.sigAiCulturalNotes(
            register: register,
            outputFormat: outputFormat,
            uiLocaleCode: uiLocaleCode
        )
        let factGuard = verifyIdentityFactGuard(sourceBody: sourceBody, localizedBody: finalBody)
        let glossaryCount = countAppliedGlossaryTerms(
            entries: glossaryEntries,
            source: "\(sourceTitle)\n\(sourceBody)",
            localized: "\(localizedTitle)\n\(finalBody)"
        )

        return SignatureAiLocalizationResult(
            targetLanguage: targetLanguage,
            register: register,
            outputFormat: outputFormat,
            localizedTitle: localizedTitle,
            localizedBody: finalBody,
            backTranslationBody: backTranslation,
            culturalNotes: notes,
            glossaryTermsApplied: glossaryCount,
            factGuard: factGuard,
            generatedAt: Date(),
            fromCache: false,
            isDemo: isDemo,
            isHeuristicFallback: !isDemo
        )
    }

    public static func demoDisclaimer(
        kind: SignatureAiDisclaimerKind,
        targetLanguage: TranslationTargetLanguage,
        isBilingual: Bool,
        entityName: String,
        uiLocaleCode: String,
        isDemo: Bool = true
    ) -> SignatureAiDisclaimerResult {
        let trimmedEntity = entityName.trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryText = targetLanguage.sigAiDisclaimerCopy(kind: kind, entityName: trimmedEntity)
        let combinedText: String
        if isBilingual {
            let secondaryLang: TranslationTargetLanguage = (targetLanguage == .en) ? .zhHans : .en
            let secondaryText = secondaryLang.sigAiDisclaimerCopy(kind: kind, entityName: trimmedEntity)
            combinedText = "\(primaryText)\n\n\(secondaryText)"
        } else {
            combinedText = primaryText
        }

        let backLang: TranslationTargetLanguage = uiLocaleCode.lowercased().hasPrefix("zh") ? .zhHans : .en
        let backTranslation = backLang.sigAiDisclaimerCopy(kind: kind, entityName: trimmedEntity)

        return SignatureAiDisclaimerResult(
            kind: kind,
            targetLanguage: targetLanguage,
            isBilingual: isBilingual,
            disclaimerText: combinedText,
            backTranslationText: backTranslation,
            entityPreserved: verifyEntityPreserved(entityName: trimmedEntity, in: combinedText),
            generatedAt: Date(),
            fromCache: false,
            isDemo: isDemo,
            isHeuristicFallback: !isDemo
        )
    }

    public static func suggestedLocalizedProfile(
        forText text: String,
        profiles: [SignatureProfile],
        activeSignatureText: String?
    ) -> (profile: SignatureProfile, language: TranslationTargetLanguage)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 8, !profiles.isEmpty,
              let detectedId = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) else { return nil }
        let targetLang = TranslationTargetLanguage.from(code: detectedId)
        let activeNorm = ComposeSignatureHelper.normalize(activeSignatureText)
        if let activeNorm, detectSignatureLanguage(title: "", body: activeNorm) == targetLang { return nil }
        let candidates = profiles.filter { profile in
            guard let norm = ComposeSignatureHelper.normalize(profile.body), norm != activeNorm else { return false }
            return detectSignatureLanguage(title: profile.title, body: norm) == targetLang
        }
        guard let best = candidates.sorted(by: { lhs, rhs in
            let lBi = lhs.body.contains("\n---\n"), rBi = rhs.body.contains("\n---\n")
            return lBi != rBi ? !lBi : lhs.updatedAtTs > rhs.updatedAtTs
        }).first else { return nil }
        return (best, targetLang)
    }

    private static func detectSignatureLanguage(title: String, body: String) -> TranslationTargetLanguage? {
        let lowerTitle = title.lowercased()
        let markers: [(TranslationTargetLanguage, [String])] = [
            (.ja, ["日本語", "japanese", "日语", "(ja)", "· ja"]), (.ko, ["한국어", "korean", "韩语", "(ko)", "· ko"]),
            (.fr, ["français", "french", "法语", "(fr)", "· fr"]), (.de, ["deutsch", "german", "德语", "(de)", "· de"]),
            (.es, ["español", "spanish", "西语", "西班牙语", "(es)", "· es"]),
            (.zhHans, ["简体中文", "中文", "chinese", "(zh)", "zh-hans"]), (.en, ["english", "英文", "英语", "(en)", "· en"]),
        ]
        if let hit = markers.first(where: { pair in pair.1.contains(where: { lowerTitle.contains($0) }) }) { return hit.0 }
        let cleaned = body.replacingOccurrences(of: "\\{\\{[^}]+\\}\\}", with: "", options: .regularExpression)
        if cleaned.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) { return .ja }
        if cleaned.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) { return .ko }
        return EmailTranslationHelper.detectSourceLanguageIdentifier(for: cleaned).map { TranslationTargetLanguage.from(code: $0) }
    }

    // MARK: - Private Utilities

    private static func normalizeNewlines(_ input: String) -> String {
        input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    private static func canonicalPlaceholder(_ token: String) -> String {
        let inner = token
            .replacingOccurrences(of: "{", with: "")
            .replacingOccurrences(of: "}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return "{{\(inner)}}"
    }

    private static func extractMatches(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen: Set<String> = []
        var matches: [String] = []
        for match in regex.matches(in: text, range: range) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let value = String(text[swiftRange])
            if seen.insert(value).inserted { matches.append(value) }
        }
        return matches
    }

    private static func extractNonPlaceholderFacts(from text: String) -> [String] {
        var facts: [String] = []
        facts.append(contentsOf: extractMatches(pattern: "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}", in: text))
        let urls = extractMatches(pattern: "(?:https?://|www\\.)[^\\s<>()\"']+", in: text)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]}")) }
            .filter { !$0.isEmpty }
        facts.append(contentsOf: urls)
        let phones = extractMatches(pattern: "(?:\\+?\\d[\\d\\s\\-().]{6,}\\d)", in: text)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !isIsoDateLike($0) && digitsOnly($0).count >= 7 }
        facts.append(contentsOf: phones)
        facts.append(contentsOf: extractMatches(pattern: "(?<![A-Za-z0-9._%+\\-])@[A-Za-z0-9_]{2,30}", in: text))
        return facts
    }

    private static func extractLikelyNameLine(from body: String) -> String? {
        let lines = normalizeNewlines(body)
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.count >= 2 ? lines[1] : lines.first
    }

    private static func digitsOnly(_ input: String) -> String {
        String(input.filter(\.isNumber))
    }

    private static func isIsoDateLike(_ candidate: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: "^\\d{4}[-/.]\\d{1,2}[-/.]\\d{1,2}$") else {
            return false
        }
        return regex.firstMatch(in: candidate, range: NSRange(candidate.startIndex..<candidate.endIndex, in: candidate)) != nil
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from text: String) -> String {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else {
            return text
        }
        return String(text[start...end])
    }

    private static func countAppliedGlossaryTerms(
        entries: [TranslationGlossaryEntry],
        source: String,
        localized: String
    ) -> Int {
        var count = 0
        for entry in entries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, source.localizedCaseInsensitiveContains(src) else { continue }
            let expected = entry.effectivePreserveOriginal
                ? src
                : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if !expected.isEmpty && localized.localizedCaseInsensitiveContains(expected) {
                count += 1
            }
        }
        return count
    }
}
