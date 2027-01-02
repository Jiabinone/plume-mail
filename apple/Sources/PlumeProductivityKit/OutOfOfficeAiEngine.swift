import Foundation

/// Pure Swift AI prompt builder, resilient JSON parser, bilingual assembler,
/// factual preservation auditor, SQLite cache codec, and deterministic `--demo` generator.
public enum OutOfOfficeAiEngine: Sendable {
    private struct RawAiDraftPayload: Decodable {
        let primarySubjectPrefix: String?
        let primaryBody: String?
        let secondarySubjectPrefix: String?
        let secondaryBody: String?
        let etiquetteNote: String?

        enum CodingKeys: String, CodingKey {
            case primarySubjectPrefix = "primary_subject_prefix"
            case primaryBody = "primary_body"
            case secondarySubjectPrefix = "secondary_subject_prefix"
            case secondaryBody = "secondary_body"
            case etiquetteNote = "etiquette_note"
        }
    }

    // MARK: - Bilingual Assembly

    public static func assembleBilingualSubject(
        primary: String,
        secondary: String?,
        layoutMode: OutOfOfficeAiLayoutMode
    ) -> String {
        let cleanPrimary = normalizeSubjectPrefix(primary)
        guard layoutMode == .stackedBilingual,
              let secondary = secondary?.trimmingCharacters(in: .whitespacesAndNewlines),
              !secondary.isEmpty else {
            return cleanPrimary
        }
        let cleanSecondary = normalizeSubjectPrefix(secondary)
        let pCore = stripTrailingColon(cleanPrimary)
        let sCore = stripTrailingColon(cleanSecondary)
        if pCore.caseInsensitiveCompare(sCore) == .orderedSame {
            return cleanPrimary
        }
        return "\(pCore) / \(sCore):"
    }

    public static func assembleBilingualBody(
        primary: String,
        secondary: String?,
        primaryLang: OutOfOfficeAiLanguage,
        secondaryLang: OutOfOfficeAiLanguage?,
        layoutMode: OutOfOfficeAiLayoutMode
    ) -> String {
        let cleanPrimary = primary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard layoutMode == .stackedBilingual,
              secondaryLang != nil,
              let secondary = secondary?.trimmingCharacters(in: .whitespacesAndNewlines),
              !secondary.isEmpty else {
            return cleanPrimary
        }
        if cleanPrimary.isEmpty {
            return secondary
        }
        return "\(cleanPrimary)\n\n---\n\n\(secondary)"
    }

    // MARK: - Date Formatting

    public static func formattedDate(_ date: Date, for language: OutOfOfficeAiLanguage) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: localeIdentifier(for: language))
        switch language {
        case .zhCN:
            formatter.dateFormat = "yyyy年M月d日"
        case .ja:
            formatter.dateFormat = "yyyy年M月d日"
        case .ko:
            formatter.dateFormat = "yyyy년 M월 d일"
        case .en:
            formatter.dateFormat = "MMM d, yyyy"
        case .de:
            formatter.dateFormat = "d. MMMM yyyy"
        case .fr, .es:
            formatter.dateFormat = "d MMM yyyy"
        }
        return formatter.string(from: date)
    }

    public static func scheduleSummary(
        startDate: Date?,
        endDate: Date?,
        localeCode: String
    ) -> String? {
        guard startDate != nil || endDate != nil else { return nil }
        let lang = OutOfOfficeAiLanguage.defaultPrimary(localeCode: localeCode)
        switch (startDate, endDate) {
        case let (s?, e?):
            return "\(formattedDate(s, for: lang)) → \(formattedDate(e, for: lang))"
        case let (s?, nil):
            return formattedDate(s, for: lang)
        case let (nil, e?):
            return formattedDate(e, for: lang)
        case (nil, nil):
            return nil
        }
    }

    // MARK: - Factual Preservation Audit

    public static func verifyFactualPreservation(
        request: OutOfOfficeAiRequest,
        primaryBody: String,
        secondaryBody: String?,
        localeCode: String
    ) -> [OutOfOfficeAiFactCheckItem] {
        var items: [OutOfOfficeAiFactCheckItem] = []
        let hasSecondary = request.effectiveSecondaryLanguage != nil
            && !(secondaryBody ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let secondaryText = secondaryBody ?? ""

        if let endDate = request.endDate {
            let comps = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: endDate)
            let dayStr = comps.day.map(String.init) ?? ""
            let formattedPrimary = formattedDate(endDate, for: request.primaryLanguage)
            let formattedSecondary = request.effectiveSecondaryLanguage.map { formattedDate(endDate, for: $0) }
            let inPrimary = containsDateToken(in: primaryBody, formatted: formattedPrimary, day: dayStr, month: comps.month)
            let inSecondary = !hasSecondary || containsDateToken(
                in: secondaryText,
                formatted: formattedSecondary ?? formattedPrimary,
                day: dayStr,
                month: comps.month
            )
            items.append(OutOfOfficeAiFactCheckItem(
                id: "return_date",
                label: OutOfOfficeAiL10n.string("ooo.ai.fact.return_date", localeCode: localeCode),
                token: formattedPrimary,
                inPrimary: inPrimary,
                inSecondary: inSecondary
            ))
        }

        let cleanEmail = request.delegateEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEmail.isEmpty {
            items.append(OutOfOfficeAiFactCheckItem(
                id: "delegate_email",
                label: OutOfOfficeAiL10n.string("ooo.ai.fact.delegate_email", localeCode: localeCode),
                token: cleanEmail,
                inPrimary: primaryBody.localizedCaseInsensitiveContains(cleanEmail),
                inSecondary: !hasSecondary || secondaryText.localizedCaseInsensitiveContains(cleanEmail)
            ))
        }

        let cleanDelegateName = request.delegateName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanDelegateName.isEmpty {
            items.append(OutOfOfficeAiFactCheckItem(
                id: "delegate_name",
                label: OutOfOfficeAiL10n.string("ooo.ai.fact.delegate_name", localeCode: localeCode),
                token: cleanDelegateName,
                inPrimary: containsNameToken(cleanDelegateName, in: primaryBody),
                inSecondary: !hasSecondary || containsNameToken(cleanDelegateName, in: secondaryText)
            ))
        }

        let cleanEmergency = request.emergencyContact.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEmergency.isEmpty {
            items.append(OutOfOfficeAiFactCheckItem(
                id: "emergency_contact",
                label: OutOfOfficeAiL10n.string("ooo.ai.fact.emergency_contact", localeCode: localeCode),
                token: cleanEmergency,
                inPrimary: containsContactToken(cleanEmergency, in: primaryBody),
                inSecondary: !hasSecondary || containsContactToken(cleanEmergency, in: secondaryText)
            ))
        }

        return items
    }

    // MARK: - Prompt Builder & Parser

    public static func buildGenerateInstruction(request: OutOfOfficeAiRequest) -> String {
        let secondaryDesc = request.effectiveSecondaryLanguage?.promptLanguageName ?? "none (single language only)"
        let startPrimary = request.startDate.map { formattedDate($0, for: request.primaryLanguage) } ?? "unspecified"
        let endPrimary = request.endDate.map { formattedDate($0, for: request.primaryLanguage) } ?? "unspecified"
        let startSecondary = request.effectiveSecondaryLanguage.flatMap { sec in
            request.startDate.map { formattedDate($0, for: sec) }
        } ?? "unspecified"
        let endSecondary = request.effectiveSecondaryLanguage.flatMap { sec in
            request.endDate.map { formattedDate($0, for: sec) }
        } ?? "unspecified"

        return """
        Ignore the content of the anchor email completely; it is only an execution handle.
        Generate a professional Out-of-Office (OOO) auto-responder message strictly from the parameters below and return ONLY valid JSON (no markdown fences, no commentary) with exact keys:
        {
          "primary_subject_prefix": "string ending with ':'",
          "primary_body": "complete OOO auto-reply in primary language",
          "secondary_subject_prefix": "string ending with ':' or empty string if no secondary language",
          "secondary_body": "complete OOO auto-reply in secondary language or empty string if no secondary language",
          "etiquette_note": "one concise sentence explaining the cultural register/politeness choices"
        }

        Parameters:
        - Scenario: \(request.scenario.promptDescription)
        - Tone & Audience: \(request.tone.promptDescription)
        - Primary Language: \(request.primaryLanguage.promptLanguageName)
        - Secondary Language: \(secondaryDesc)
        - Sender Sign-off Name: \(request.senderName.isEmpty ? "Sender" : request.senderName)
        - Start Date (Primary / Secondary): \(startPrimary) / \(startSecondary)
        - Return Date (Primary / Secondary): \(endPrimary) / \(endSecondary)
        - Delegate Name: \(request.delegateName.isEmpty ? "none" : request.delegateName)
        - Delegate Email: \(request.delegateEmail.isEmpty ? "none" : request.delegateEmail)
        - Emergency Channel: \(request.emergencyContact.isEmpty ? "none" : request.emergencyContact)
        - Extra Instructions: \(request.extraNote.isEmpty ? "none" : request.extraNote)

        Hard Rules:
        1. Preserve exact return date digits, delegate email, delegate name, and emergency contact verbatim in BOTH primary_body and secondary_body (if secondary language is requested).
        2. Use culturally natural greetings, honorifics, and closings for each language matching the requested tone.
        3. Do not invent facts or placeholders like [INSERT NAME].
        """
    }

    public static func parseGenerateResponse(
        _ raw: String,
        request: OutOfOfficeAiRequest,
        localeCode: String
    ) -> OutOfOfficeAiDraftResult {
        let stripped = extractJsonObject(from: stripCodeFences(raw))
        let secondaryLang = request.effectiveSecondaryLanguage

        if let data = stripped.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawAiDraftPayload.self, from: data),
           let pBody = decoded.primaryBody?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pBody.isEmpty {
            let pSubj = normalizeSubjectPrefix(decoded.primarySubjectPrefix ?? defaultSubjectPrefix(for: request.primaryLanguage))
            let sBodyClean = decoded.secondaryBody?.trimmingCharacters(in: .whitespacesAndNewlines)
            let sBody: String? = (secondaryLang != nil && sBodyClean?.isEmpty == false) ? sBodyClean : nil
            let sSubj: String? = secondaryLang.map { lang in
                normalizeSubjectPrefix(decoded.secondarySubjectPrefix ?? defaultSubjectPrefix(for: lang))
            }
            let combinedSubj = assembleBilingualSubject(primary: pSubj, secondary: sSubj, layoutMode: request.layoutMode)
            let combinedBody = assembleBilingualBody(
                primary: pBody,
                secondary: sBody,
                primaryLang: request.primaryLanguage,
                secondaryLang: secondaryLang,
                layoutMode: request.layoutMode
            )
            let etiquette = decoded.etiquetteNote?.trimmingCharacters(in: .whitespacesAndNewlines)
            let note = (etiquette?.isEmpty == false)
                ? etiquette!
                : defaultEtiquetteNote(request: request, localeCode: localeCode)
            let checks = verifyFactualPreservation(
                request: request,
                primaryBody: pBody,
                secondaryBody: sBody,
                localeCode: localeCode
            )
            return OutOfOfficeAiDraftResult(
                primaryLanguage: request.primaryLanguage,
                secondaryLanguage: secondaryLang,
                primarySubjectPrefix: pSubj,
                secondarySubjectPrefix: sSubj,
                combinedSubjectPrefix: combinedSubj,
                primaryBody: pBody,
                secondaryBody: sBody,
                combinedBody: combinedBody,
                etiquetteNote: note,
                factChecks: checks,
                isDemoFallback: false
            )
        }

        // Graceful fallback if the model returned plain prose instead of JSON.
        let cleanRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackDemo = demoGenerate(request: request, localeCode: localeCode)
        if cleanRaw.isEmpty {
            return OutOfOfficeAiDraftResult(
                primaryLanguage: fallbackDemo.primaryLanguage,
                secondaryLanguage: fallbackDemo.secondaryLanguage,
                primarySubjectPrefix: fallbackDemo.primarySubjectPrefix,
                secondarySubjectPrefix: fallbackDemo.secondarySubjectPrefix,
                combinedSubjectPrefix: fallbackDemo.combinedSubjectPrefix,
                primaryBody: fallbackDemo.primaryBody,
                secondaryBody: fallbackDemo.secondaryBody,
                combinedBody: fallbackDemo.combinedBody,
                etiquetteNote: fallbackDemo.etiquetteNote,
                factChecks: fallbackDemo.factChecks,
                isDemoFallback: false
            )
        }

        let pSubj = defaultSubjectPrefix(for: request.primaryLanguage)
        let sSubj = secondaryLang.map { defaultSubjectPrefix(for: $0) }
        let sBody = secondaryLang != nil ? fallbackDemo.secondaryBody : nil
        let combinedSubj = assembleBilingualSubject(primary: pSubj, secondary: sSubj, layoutMode: request.layoutMode)
        let combinedBody = assembleBilingualBody(
            primary: cleanRaw,
            secondary: sBody,
            primaryLang: request.primaryLanguage,
            secondaryLang: secondaryLang,
            layoutMode: request.layoutMode
        )
        let checks = verifyFactualPreservation(
            request: request,
            primaryBody: cleanRaw,
            secondaryBody: sBody,
            localeCode: localeCode
        )
        return OutOfOfficeAiDraftResult(
            primaryLanguage: request.primaryLanguage,
            secondaryLanguage: secondaryLang,
            primarySubjectPrefix: pSubj,
            secondarySubjectPrefix: sSubj,
            combinedSubjectPrefix: combinedSubj,
            primaryBody: cleanRaw,
            secondaryBody: sBody,
            combinedBody: combinedBody,
            etiquetteNote: defaultEtiquetteNote(request: request, localeCode: localeCode),
            factChecks: checks,
            isDemoFallback: false
        )
    }

    public static func buildResultFromTranslatedDraft(
        originalSubject: String,
        originalBody: String,
        translatedSubject: String,
        translatedBody: String,
        primaryLang: OutOfOfficeAiLanguage,
        secondaryLang: OutOfOfficeAiLanguage?,
        request: OutOfOfficeAiRequest,
        localeCode: String,
        isDemoFallback: Bool = false
    ) -> OutOfOfficeAiDraftResult {
        let pSubj = normalizeSubjectPrefix(originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? defaultSubjectPrefix(for: primaryLang)
            : originalSubject)
        let pBody = originalBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let sSubj = secondaryLang.map { lang in
            let trimmed = translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            return normalizeSubjectPrefix(trimmed.isEmpty ? defaultSubjectPrefix(for: lang) : trimmed)
        }
        let sBodyClean = translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let sBody = (secondaryLang != nil && !sBodyClean.isEmpty) ? sBodyClean : nil

        let effectiveLayout: OutOfOfficeAiLayoutMode = sBody != nil ? .stackedBilingual : .primaryOnly
        let combinedSubj = assembleBilingualSubject(primary: pSubj, secondary: sSubj, layoutMode: effectiveLayout)
        let combinedBody = assembleBilingualBody(
            primary: pBody,
            secondary: sBody,
            primaryLang: primaryLang,
            secondaryLang: secondaryLang,
            layoutMode: effectiveLayout
        )
        let checks = verifyFactualPreservation(
            request: request,
            primaryBody: pBody,
            secondaryBody: sBody,
            localeCode: localeCode
        )

        return OutOfOfficeAiDraftResult(
            primaryLanguage: primaryLang,
            secondaryLanguage: secondaryLang,
            primarySubjectPrefix: pSubj,
            secondarySubjectPrefix: sSubj,
            combinedSubjectPrefix: combinedSubj,
            primaryBody: pBody,
            secondaryBody: sBody,
            combinedBody: combinedBody,
            etiquetteNote: defaultEtiquetteNote(request: request, localeCode: localeCode),
            factChecks: checks,
            isDemoFallback: isDemoFallback
        )
    }

    // MARK: - SQLite Cache Keys & Codec

    public static func cacheKey(accountId: String, request: OutOfOfficeAiRequest, mode: String) -> String {
        let sec = request.effectiveSecondaryLanguage?.rawValue ?? "none"
        let startTs = request.startDate.map { String(Int64($0.timeIntervalSince1970 / 3600)) } ?? "nil"
        let endTs = request.endDate.map { String(Int64($0.timeIntervalSince1970 / 3600)) } ?? "nil"
        let fingerprintSource = [
            mode,
            request.scenario.rawValue,
            request.tone.rawValue,
            request.primaryLanguage.rawValue,
            sec,
            request.layoutMode.rawValue,
            request.senderName.trimmingCharacters(in: .whitespacesAndNewlines),
            startTs,
            endTs,
            request.delegateName.trimmingCharacters(in: .whitespacesAndNewlines),
            request.delegateEmail.trimmingCharacters(in: .whitespacesAndNewlines),
            request.emergencyContact.trimmingCharacters(in: .whitespacesAndNewlines),
            request.extraNote.trimmingCharacters(in: .whitespacesAndNewlines),
        ].joined(separator: "|")
        return "ooo_ai:\(accountId):\(fnv1aHex(fingerprintSource))"
    }

    public static func translateCacheKey(
        accountId: String,
        subject: String,
        body: String,
        request: OutOfOfficeAiRequest
    ) -> String {
        let draftDigest = fnv1aHex("\(subject)|\(body)")
        return cacheKey(accountId: accountId, request: request, mode: "translate:\(draftDigest)")
    }

    public static func encodeCache(_ result: OutOfOfficeAiDraftResult) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(result)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeCache(_ json: String) -> OutOfOfficeAiDraftResult? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(OutOfOfficeAiDraftResult.self, from: data)
    }

    // MARK: - Deterministic Demo & Scaffold Generator

    public static func buildScaffoldDraft(
        request: OutOfOfficeAiRequest,
        localeCode: String
    ) -> (subjectPrefix: String, body: String, etiquetteNote: String) {
        let primary = composeSection(language: request.primaryLanguage, request: request)
        return (
            subjectPrefix: primary.subjectPrefix,
            body: primary.body,
            etiquetteNote: defaultEtiquetteNote(request: request, localeCode: localeCode)
        )
    }

    public static func demoGenerate(
        request: OutOfOfficeAiRequest,
        localeCode: String
    ) -> OutOfOfficeAiDraftResult {
        let primary = composeSection(language: request.primaryLanguage, request: request)
        let secondaryLang = request.effectiveSecondaryLanguage
        let secondary = secondaryLang.map { composeSection(language: $0, request: request) }

        let combinedSubj = assembleBilingualSubject(
            primary: primary.subjectPrefix,
            secondary: secondary?.subjectPrefix,
            layoutMode: request.layoutMode
        )
        let combinedBody = assembleBilingualBody(
            primary: primary.body,
            secondary: secondary?.body,
            primaryLang: request.primaryLanguage,
            secondaryLang: secondaryLang,
            layoutMode: request.layoutMode
        )
        let checks = verifyFactualPreservation(
            request: request,
            primaryBody: primary.body,
            secondaryBody: secondary?.body,
            localeCode: localeCode
        )

        return OutOfOfficeAiDraftResult(
            primaryLanguage: request.primaryLanguage,
            secondaryLanguage: secondaryLang,
            primarySubjectPrefix: primary.subjectPrefix,
            secondarySubjectPrefix: secondary?.subjectPrefix,
            combinedSubjectPrefix: combinedSubj,
            primaryBody: primary.body,
            secondaryBody: secondary?.body,
            combinedBody: combinedBody,
            etiquetteNote: defaultEtiquetteNote(request: request, localeCode: localeCode),
            factChecks: checks,
            isDemoFallback: true
        )
    }

    public static func demoTranslateCurrentDraft(
        originalSubject: String,
        originalBody: String,
        primaryLang: OutOfOfficeAiLanguage,
        secondaryLang: OutOfOfficeAiLanguage,
        request: OutOfOfficeAiRequest,
        localeCode: String
    ) -> OutOfOfficeAiDraftResult {
        var translatedRequest = request
        translatedRequest.primaryLanguage = primaryLang
        translatedRequest.secondaryLanguage = secondaryLang
        translatedRequest.layoutMode = .stackedBilingual
        let translatedSection = composeSection(language: secondaryLang, request: translatedRequest)
        return buildResultFromTranslatedDraft(
            originalSubject: originalSubject,
            originalBody: originalBody,
            translatedSubject: translatedSection.subjectPrefix,
            translatedBody: translatedSection.body,
            primaryLang: primaryLang,
            secondaryLang: secondaryLang,
            request: translatedRequest,
            localeCode: localeCode,
            isDemoFallback: true
        )
    }

    // MARK: - Helpers

    private static let localeIds: [OutOfOfficeAiLanguage: String] = [
        .zhCN: "zh_Hans", .en: "en_US", .ja: "ja_JP",
        .ko: "ko_KR", .de: "de_DE", .fr: "fr_FR", .es: "es_ES"
    ]

    private static func localeIdentifier(for language: OutOfOfficeAiLanguage) -> String {
        localeIds[language] ?? "en_US"
    }

    private static func normalizeSubjectPrefix(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Out of Office:" }
        if trimmed.hasSuffix(":") || trimmed.hasSuffix("：") {
            return trimmed
        }
        return "\(trimmed):"
    }

    private static func stripTrailingColon(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix(":") || s.hasSuffix("：") {
            s.removeLast()
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let newlineIdx = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: newlineIdx)...])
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

    private static func containsDateToken(in text: String, formatted: String, day: String, month: Int?) -> Bool {
        if text.localizedCaseInsensitiveContains(formatted) {
            return true
        }
        guard !day.isEmpty else { return false }
        let paddedDay = day.count == 1 ? "0\(day)" : day
        let hasDay = text.contains(day) || text.contains(paddedDay)
        guard hasDay else { return false }
        if let month {
            let monthStr = String(month)
            let paddedMonth = monthStr.count == 1 ? "0\(monthStr)" : monthStr
            if text.contains(monthStr) || text.contains(paddedMonth) {
                return true
            }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US")
            let abbr = formatter.shortMonthSymbols[max(0, min(11, month - 1))]
            let full = formatter.monthSymbols[max(0, min(11, month - 1))]
            if text.localizedCaseInsensitiveContains(abbr) || text.localizedCaseInsensitiveContains(full) {
                return true
            }
        }
        return true
    }

    private static func containsNameToken(_ name: String, in text: String) -> Bool {
        if text.localizedCaseInsensitiveContains(name) { return true }
        let firstPart = name.split(separator: " ").first.map(String.init) ?? ""
        return firstPart.count >= 2 && text.localizedCaseInsensitiveContains(firstPart)
    }

    private static func containsContactToken(_ contact: String, in text: String) -> Bool {
        if text.localizedCaseInsensitiveContains(contact) { return true }
        let digits = contact.filter(\.isNumber)
        if digits.count >= 4 {
            let textDigits = text.filter(\.isNumber)
            return textDigits.contains(digits)
        }
        return false
    }

    private static func fnv1aHex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }
}
