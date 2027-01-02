import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift engine for cross-language reply-coverage auditing: parent email extraction,
/// deterministic question/ask detection, cross-language number/date/currency conflict checks,
/// structured Responses API prompt builders, resilient JSON parsing, 6h FNV-1a cache codec,
/// boundary-safe draft insertion, and rich `--demo` fixtures.
public enum ComposeReplyCoverageAiEngine: Sendable {
    private struct CurrencyToken {
        let currency: String
        let numeric: String
        let raw: String
    }

    // MARK: - Parent Email & Draft Extraction

    /// Resolves parent email context from `selectedDetail` (when replying/matching thread)
    /// or falls back cleanly to quoted `> ` / `On ... wrote:` blocks inside the compose draft.
    public static func extractParentContext(
        selectedDetail: MessageDetail?, draftBody: String, draftSubject: String
    ) -> (subject: String, body: String)? {
        let quotedParent = extractQuotedParentBody(from: draftBody)
        let normDraftSubj = normalizeBaseSubject(draftSubject)

        if let detail = selectedDetail {
            let cleaned = stripSignatureAndDeepQuotes(from: detail.textBody)
            if !cleaned.isEmpty {
                let normDetailSubj = normalizeBaseSubject(detail.summary.subject)
                let subjectsAlign = !normDraftSubj.isEmpty && !normDetailSubj.isEmpty
                    && (normDraftSubj == normDetailSubj || normDraftSubj.contains(normDetailSubj) || normDetailSubj.contains(normDraftSubj))
                if subjectsAlign || quotedParent == nil || isReplyStyleSubject(draftSubject) {
                    return (detail.summary.subject, cleaned)
                }
            }
        }
        if let quotedParent, !quotedParent.isEmpty {
            let subject = normDraftSubj.isEmpty ? draftSubject.trimmingCharacters(in: .whitespacesAndNewlines) : normDraftSubj
            return (subject, quotedParent)
        }
        return nil
    }

    /// Extracts only the user's fresh reply text (excluding quoted reply tail and trailing signature).
    public static func extractFreshDraftBody(from draftBody: String, signature: String? = nil) -> String {
        let lines = draftBody.components(separatedBy: "\n")
        let freshBeforeQuote = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines)
            .map { lines[0..<$0].joined(separator: "\n") } ?? draftBody
        return ComposeSignatureHelper.splitBodyAndSignature(freshBeforeQuote, signature: signature)
            .editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Inserts an answer or deferral snippet cleanly before both the trailing signature and any quoted tail.
    public static func insertAnswerIntoDraft(_ snippet: String, draftBody: String, signature: String? = nil) -> String {
        let trimmed = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return draftBody }
        let lines = draftBody.components(separatedBy: "\n")
        let boundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines)
        let freshSection = boundary.map { lines[0..<$0].joined(separator: "\n") } ?? draftBody
        let quotedTail: String? = boundary.flatMap { $0 < lines.count ? lines[$0..<lines.count].joined(separator: "\n") : nil }

        let split = ComposeSignatureHelper.splitBodyAndSignature(freshSection, signature: signature)
        var editable = split.editableBody
        while editable.hasSuffix("\n") { editable.removeLast() }
        let updatedEditable = editable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trimmed : editable + "\n\n" + trimmed
        let rebuiltFresh = ComposeSignatureHelper.rejoin(editableBody: updatedEditable, trailingSignatureBlock: split.trailingSignatureBlock)
        guard let quotedTail, !quotedTail.isEmpty else { return rebuiltFresh }
        var prefix = rebuiltFresh
        while prefix.hasSuffix("\n\n\n") { prefix.removeLast() }
        let sep = prefix.hasSuffix("\n\n") ? "" : (prefix.hasSuffix("\n") ? "\n" : "\n\n")
        return prefix + sep + quotedTail
    }

    // MARK: - Language & Deterministic Fact Conflict Checks

    public static func detectLanguageLabel(for text: String, fallbackLocale: String = "en") -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return AppLanguage.from(code: fallbackLocale) == .zhHans ? "ZH" : "EN" }
        let hasKana = trimmed.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x31F0...0x31FF).contains($0.value) }
        let hasHangul = trimmed.unicodeScalars.contains { (0xAC00...0xD7AF).contains($0.value) }
        let hasCjk = trimmed.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        let asciiLetters = trimmed.unicodeScalars.filter { (65...90).contains($0.value) || (97...122).contains($0.value) }.count

        var codes: [String] = []
        if hasKana { codes.append("JA") } else if hasHangul { codes.append("KO") } else if hasCjk { codes.append("ZH") }
        if asciiLetters >= 14 || codes.isEmpty {
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(trimmed)
            let mapped = recognizer.dominantLanguage.flatMap { $0 == .undetermined ? nil : shortCode(for: TranslationTargetLanguage.from(code: $0.rawValue)) } ?? "EN"
            if !codes.contains(mapped) { codes.append(mapped) }
        }
        return codes.isEmpty ? "EN" : codes.prefix(2).joined(separator: "·")
    }

    public static func shortCode(for lang: TranslationTargetLanguage) -> String {
        switch lang { case .zhHans: "ZH"; case .en: "EN"; case .ja: "JA"; case .ko: "KO"; case .fr: "FR"; case .de: "DE"; case .es: "ES" }
    }

    /// Deterministic detector for cross-language numerical, currency, date, Net-XX term, and ID contradictions.
    public static func detectDeterministicFactMismatches(parentText: String, draftText: String, localeCode: String) -> [ReplyFactMismatch] {
        guard !parentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var mismatches: [ReplyFactMismatch] = []
        var seenIds: Set<String> = []
        func add(_ kind: ReplyFactMismatchKind, _ pVal: String, _ dVal: String, _ key: String) {
            let m = ReplyFactMismatch(kind: kind, parentValue: pVal, draftValue: dVal, explanation: ComposeReplyCoverageAiL10n.string(key, localeCode: localeCode))
            if seenIds.insert(m.id).inserted { mismatches.append(m) }
        }

        // 1. ISO/slash dates
        let pDates = extractMatches(in: parentText, pattern: #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b"#)
        let dDates = extractMatches(in: draftText, pattern: #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b"#)
        let normD = Set(dDates.map(normalizeDateToken))
        for pDate in pDates where !dDates.isEmpty && !normD.contains(normalizeDateToken(pDate)) {
            if let conflict = dDates.first(where: { sharesYearMonth(normalizeDateToken(pDate), normalizeDateToken($0)) }) {
                add(.date, pDate, conflict, "reply_cov.mismatch.date_exp")
            }
        }
        // 2. Currency amounts grouped by currency family
        let dAmts = extractCurrencyTokens(in: draftText)
        for pAmt in extractCurrencyTokens(in: parentText) {
            let same = dAmts.filter { $0.currency == pAmt.currency }
            if !same.isEmpty && !same.contains(where: { $0.numeric == pAmt.numeric }), let other = same.first {
                add(.amount, pAmt.raw, other.raw, "reply_cov.mismatch.amount_exp")
            }
        }
        // 3. Net-XX payment terms & percentages
        if let pNet = extractMatches(in: parentText, pattern: #"(?i)\bnet[\s\-]?\d{1,3}\b"#).first,
           let dNet = extractMatches(in: draftText, pattern: #"(?i)\bnet[\s\-]?\d{1,3}\b"#).first,
           digitsOnly(pNet) != digitsOnly(dNet) {
            add(.quantity, pNet, dNet, "reply_cov.mismatch.quantity_exp")
        }
        let dPct = extractMatches(in: draftText, pattern: #"\b\d{1,3}(?:\.\d+)?%"#)
        let normDPct = Set(dPct.map(digitsOnly))
        for pVal in extractMatches(in: parentText, pattern: #"\b\d{1,3}(?:\.\d+)?%"#) where !dPct.isEmpty && !normDPct.contains(digitsOnly(pVal)) {
            if let dVal = dPct.first(where: { abs((Double(digitsOnly(pVal)) ?? 0) - (Double(digitsOnly($0)) ?? 0)) <= 15 }) {
                add(.quantity, pVal, dVal, "reply_cov.mismatch.quantity_exp")
            }
        }
        // 4. Structured reference IDs (PO/INV/REQ/etc.)
        let idPat = #"\b(?:PO|INV|PR|CASE|TICKET|REQ|RFQ|SOW)-[A-Z0-9]{2,}(?:-[A-Z0-9]+)*\b"#
        let dIds = extractMatches(in: draftText, pattern: idPat)
        for pId in extractMatches(in: parentText, pattern: idPat) {
            let prefix = pId.split(separator: "-").first.map(String.init) ?? ""
            let same = dIds.filter { $0.hasPrefix(prefix + "-") }
            if !same.isEmpty && !same.contains(where: { $0.caseInsensitiveCompare(pId) == .orderedSame }), let dId = same.first {
                add(.identifier, pId, dId, "reply_cov.mismatch.identifier_exp")
            }
        }
        return mismatches
    }

    // MARK: - Local Heuristic Offline Audit

    /// Instant offline question/request extractor + deterministic fact conflict auditor.
    public static func localHeuristicAudit(
        parentBody: String, draftBody: String, targetLanguage: TranslationTargetLanguage, localeCode: String
    ) -> ReplyCoverageAuditReport {
        let freshDraft = extractFreshDraftBody(from: draftBody)
        let parentLang = detectLanguageLabel(for: parentBody, fallbackLocale: localeCode)
        let draftLang = detectLanguageLabel(for: freshDraft.isEmpty ? draftBody : freshDraft, fallbackLocale: localeCode)
        let mismatches = detectDeterministicFactMismatches(parentText: parentBody, draftText: freshDraft, localeCode: localeCode)
        let rawAsks = extractHeuristicAskClauses(from: parentBody)
        let draftTokens = meaningfulTokens(from: freshDraft)
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en

        var items: [ReplyCoverageItem] = rawAsks.prefix(8).enumerated().map { idx, ask in
            let related = mismatches.filter { ask.localizedCaseInsensitiveContains($0.parentValue) }
            let askTokens = meaningfulTokens(from: ask)
            let overlap = askTokens.isEmpty ? 0.0 : Double(askTokens.intersection(draftTokens).count) / Double(askTokens.count)
            let (status, gapKey): (ReplyCoverageStatus, String) = if !related.isEmpty { (.conflict, "reply_cov.local.gap_conflict") }
                else if freshDraft.isEmpty || overlap < 0.14 { (.missing, "reply_cov.local.gap_missing") }
                else if overlap < 0.42 { (.partial, "reply_cov.local.gap_partial") }
                else { (.covered, "reply_cov.local.gap_covered") }
            return ReplyCoverageItem(
                id: "local-ask-\(idx + 1)", index: idx + 1, category: classifyCategory(for: ask), status: status,
                parentOriginalQuote: ask, parentTranslatedAsk: ask,
                draftEvidenceExcerpt: findBestDraftEvidence(for: askTokens, in: freshDraft),
                gapExplanation: ComposeReplyCoverageAiL10n.string(gapKey, localeCode: localeCode),
                factMismatches: related,
                suggestedAnswerTarget: status.isActionable ? synthesizeLocalSuggestedAnswer(ask: ask, targetLanguage: targetLanguage) : nil,
                suggestedAnswerBackTranslation: status.isActionable ? synthesizeLocalSuggestedAnswer(ask: ask, targetLanguage: uiLang) : nil
            )
        }

        let attachedIds = Set(items.flatMap { $0.factMismatches.map(\.id) })
        let unattached = mismatches.filter { !attachedIds.contains($0.id) }
        if !unattached.isEmpty {
            let summary = unattached.map { "\($0.parentValue) vs \($0.draftValue)" }.joined(separator: "; ")
            items.append(ReplyCoverageItem(
                id: "local-conflict-\(items.count + 1)", index: items.count + 1, category: .pricingOrTerms, status: .conflict,
                parentOriginalQuote: summary, parentTranslatedAsk: summary, draftEvidenceExcerpt: unattached.first?.draftValue,
                gapExplanation: ComposeReplyCoverageAiL10n.string("reply_cov.local.gap_conflict", localeCode: localeCode),
                factMismatches: unattached
            ))
        }

        let score: Int
        let verdict: String
        if items.isEmpty {
            score = 100
            verdict = ComposeReplyCoverageAiL10n.string("reply_cov.local.verdict_no_asks", localeCode: localeCode)
        } else {
            let avg = items.reduce(0.0) { $0 + $1.status.scoreWeight } / Double(items.count)
            score = min(100, max(0, Int((avg * 100.0).rounded())))
            let gaps = items.filter { $0.status.isGap }.count
            let conflicts = items.filter { $0.status == .conflict }.count
            verdict = (gaps == 0 && conflicts == 0)
                ? ComposeReplyCoverageAiL10n.string("reply_cov.local.verdict_ready", localeCode: localeCode)
                : ComposeReplyCoverageAiL10n.format("reply_cov.local.verdict_gaps_fmt", localeCode: localeCode, Int64(gaps), Int64(conflicts), Int64(items.count))
        }

        return ReplyCoverageAuditReport(
            coverageScore: score, parentLanguage: parentLang, draftLanguage: draftLang,
            targetReplyLanguage: targetLanguage, executiveVerdict: verdict, items: items,
            deterministicMismatchCount: mismatches.count, source: .localHeuristic
        )
    }

    // MARK: - Structured Prompt Builders

    public static func buildAuditPrompt(
        parentSubject: String, parentBody: String, draftSubject: String, draftBody: String,
        userLocaleCode: String, targetReplyLanguage: TranslationTargetLanguage, glossary: [TranslationGlossaryEntry] = []
    ) -> (system: String, user: String) {
        let userLang = AppLanguage.from(code: userLocaleCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let freshDraft = extractFreshDraftBody(from: draftBody)
        let system = """
        You are a meticulous bilingual executive email auditor inside Plume Mail.
        Analyze EVERY distinct question, request, condition, deadline, pricing term, or confirmation ask in the parent email, then audit whether the user's reply draft covers each item accurately—even across different languages.
        Output ONLY a single valid JSON object with no markdown fences and no surrounding commentary.
        """
        let user = """
        User UI language (for parent_translated_ask, executive_verdict, gap_explanation, suggested_answer_back_translation, mismatch explanation): \(userLang)
        Target reply language (for suggested_answer_target): \(targetReplyLanguage.nativeName) (\(targetReplyLanguage.rawValue))
        Active glossary locks:
        \(formatGlossarySummary(glossary))

        Strict Audit Rules:
        1. Decompose all distinct questions/asks from the parent email (up to 8 items, in order).
        2. Cross-language matching: if parent and draft use different languages, still mark "covered" when semantically answered.
        3. status: "covered" | "partial" | "missing" | "conflict"; category: "question" | "action_request" | "deadline_or_schedule" | "pricing_or_terms" | "confirmation".
        4. Flag contradictory dates, currency amounts, percentages, Net-XX terms, or reference IDs in "fact_mismatches" (kind: "date"|"amount"|"quantity"|"identifier").
        5. For every partial/missing/conflict item, supply a crisp "suggested_answer_target" in \(targetReplyLanguage.nativeName) AND "suggested_answer_back_translation" in \(userLang).

        Required JSON Schema:
        {"coverage_score":0,"parent_language":"EN·JA","draft_language":"ZH","executive_verdict":"1-sentence summary in \(userLang)","items":[{"index":1,"category":"question","status":"missing","parent_original_quote":"verbatim quote","parent_translated_ask":"concise translation in \(userLang)","draft_evidence_excerpt":"matching draft snippet or null","gap_explanation":"auditor note in \(userLang)","fact_mismatches":[{"kind":"date","parent_value":"2027-01-15","draft_value":"2027-01-22","explanation":"brief note"}],"suggested_answer_target":"polite sentence in \(targetReplyLanguage.nativeName) or null","suggested_answer_back_translation":"back-translation in \(userLang) or null"}]}

        Parent Subject: \(parentSubject)
        Parent Email Body:
        \(parentBody.prefix(4000))

        Draft Subject: \(draftSubject)
        Current Draft Reply Body:
        \(freshDraft.isEmpty ? "(Draft is currently empty)" : String(freshDraft.prefix(3500)))
        """
        return (system, user)
    }

    public static func buildMissingAnswerPrompt(
        items: [ReplyCoverageItem], draftBody: String, targetLanguage: TranslationTargetLanguage,
        register: ComposeCulturalRegister, userLocaleCode: String,
        glossary: [TranslationGlossaryEntry] = [], isDeferral: Bool = false
    ) -> (system: String, user: String) {
        let userLang = AppLanguage.from(code: userLocaleCode) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let freshDraft = extractFreshDraftBody(from: draftBody)
        let asksBlock = items.map { item in
            let mm = item.factMismatches.isEmpty ? "" : " | Conflicts: " + item.factMismatches.map { "\($0.parentValue) vs \($0.draftValue)" }.joined(separator: "; ")
            return "[\(item.id)] (#\(item.index), \(item.status.rawValue), \(item.category.rawValue)) Original: \(item.parentOriginalQuote) | Meaning: \(item.parentTranslatedAsk)\(mm)"
        }.joined(separator: "\n")
        let modeDirective = isDeferral
            ? "Write a polite, transparent DEFERRAL paragraph acknowledging these items and promising a specific follow-up timeline without fabricating unconfirmed numbers."
            : "Write a crisp, natural, ready-to-insert reply paragraph (or concise bullets for 2+ items) answering these asks directly and resolving any flagged conflicts."
        let system = """
        You are an expert cross-language business correspondence writer in Plume Mail.
        Generate a ready-to-insert email snippet matching the user's draft tone and cultural register, plus a faithful back-translation for nuance verification.
        Output ONLY a single valid JSON object with no markdown fences.
        """
        let user = """
        Task Mode: \(modeDirective)
        Target Reply Language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Cultural Register: \(register.rawValue) (\(register.localizedTitle(localeCode: "en")))
        Back-Translation Language: \(userLang)
        Active Glossary Locks:
        \(formatGlossarySummary(glossary))

        Asks to Address:
        \(asksBlock)

        Existing Draft Excerpt (match tone, do not repeat greeting/sign-off):
        \(freshDraft.prefix(1600))

        Required JSON Schema:
        {"target_language_text":"ready-to-insert snippet in \(targetLanguage.nativeName)","back_translation_text":"faithful back-translation in \(userLang)","register_note":"1-line etiquette note in \(userLang)","preserved_facts":["verbatim numbers, dates, currencies, IDs"],"covered_item_ids":[\(items.map { "\"\($0.id)\"" }.joined(separator: ", "))]}
        """
        return (system, user)
    }

    // MARK: - Resilient Response Parsers

    public static func parseAuditResponse(
        rawText: String, parentBody: String, draftBody: String,
        targetReplyLanguage: TranslationTargetLanguage, localeCode: String, glossaryCount: Int = 0
    ) -> ReplyCoverageAuditReport {
        struct RawMismatch: Decodable { let kind, parent_value, draft_value, explanation: String? }
        struct RawItem: Decodable {
            let id, category, status, parent_original_quote, parent_translated_ask, draft_evidence_excerpt, gap_explanation, suggested_answer_target, suggested_answer_back_translation: String?
            let index: Int?
            let fact_mismatches: [RawMismatch]?
        }
        struct RawReport: Decodable {
            let coverage_score: Int?
            let parent_language, draft_language, executive_verdict: String?
            let items: [RawItem]?
        }

        let freshDraft = extractFreshDraftBody(from: draftBody)
        let detMismatches = detectDeterministicFactMismatches(parentText: parentBody, draftText: freshDraft, localeCode: localeCode)

        guard let jsonStr = extractJsonObjectString(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawReport.self, from: data),
              let rawItems = decoded.items, !rawItems.isEmpty else {
            return localHeuristicAudit(parentBody: parentBody, draftBody: draftBody, targetLanguage: targetReplyLanguage, localeCode: localeCode)
        }

        var mergedItems: [ReplyCoverageItem] = []
        var usedDetIds: Set<String> = []
        for (offset, raw) in rawItems.enumerated() {
            let idx = raw.index ?? (offset + 1)
            let quote = nonEmptyOrNil(raw.parent_original_quote) ?? nonEmptyOrNil(raw.parent_translated_ask) ?? "Ask #\(idx)"
            let translated = nonEmptyOrNil(raw.parent_translated_ask) ?? quote
            var status = parseStatus(raw.status)
            var itemMismatches: [ReplyFactMismatch] = (raw.fact_mismatches ?? []).compactMap { m in
                guard let pv = nonEmptyOrNil(m.parent_value), let dv = nonEmptyOrNil(m.draft_value) else { return nil }
                return ReplyFactMismatch(kind: parseMismatchKind(m.kind), parentValue: pv, draftValue: dv, explanation: nonEmptyOrNil(m.explanation) ?? "")
            }
            for dm in detMismatches where quote.localizedCaseInsensitiveContains(dm.parentValue) || translated.localizedCaseInsensitiveContains(dm.parentValue) {
                if !itemMismatches.contains(where: { $0.parentValue.caseInsensitiveCompare(dm.parentValue) == .orderedSame }) {
                    itemMismatches.append(dm)
                }
                usedDetIds.insert(dm.id)
            }
            if !itemMismatches.isEmpty && status != .deferred { status = .conflict }
            mergedItems.append(ReplyCoverageItem(
                id: nonEmptyOrNil(raw.id) ?? "ask-\(idx)", index: idx, category: parseCategory(raw.category), status: status,
                parentOriginalQuote: quote, parentTranslatedAsk: translated,
                draftEvidenceExcerpt: nonEmptyOrNil(raw.draft_evidence_excerpt),
                gapExplanation: nonEmptyOrNil(raw.gap_explanation) ?? "", factMismatches: itemMismatches,
                suggestedAnswerTarget: nonEmptyOrNil(raw.suggested_answer_target),
                suggestedAnswerBackTranslation: nonEmptyOrNil(raw.suggested_answer_back_translation)
            ))
        }

        let leftoverDet = detMismatches.filter { !usedDetIds.contains($0.id) }
        if !leftoverDet.isEmpty {
            let summary = leftoverDet.map { "\($0.parentValue) vs \($0.draftValue)" }.joined(separator: "; ")
            mergedItems.append(ReplyCoverageItem(
                id: "det-conflict-\(mergedItems.count + 1)", index: mergedItems.count + 1, category: .pricingOrTerms, status: .conflict,
                parentOriginalQuote: summary, parentTranslatedAsk: summary, draftEvidenceExcerpt: leftoverDet.first?.draftValue,
                gapExplanation: ComposeReplyCoverageAiL10n.string("reply_cov.local.gap_conflict", localeCode: localeCode),
                factMismatches: leftoverDet
            ))
        }

        let score: Int = if let modelScore = decoded.coverage_score, leftoverDet.isEmpty { min(100, max(0, modelScore)) } else {
            min(100, max(0, Int(((mergedItems.reduce(0.0) { $0 + $1.status.scoreWeight } / Double(max(1, mergedItems.count))) * 100.0).rounded())))
        }
        let verdict = nonEmptyOrNil(decoded.executive_verdict) ?? ComposeReplyCoverageAiL10n.format(
            "reply_cov.local.verdict_gaps_fmt", localeCode: localeCode,
            Int64(mergedItems.filter { $0.status.isGap }.count), Int64(mergedItems.filter { $0.status == .conflict }.count), Int64(mergedItems.count)
        )
        return ReplyCoverageAuditReport(
            coverageScore: score,
            parentLanguage: nonEmptyOrNil(decoded.parent_language) ?? detectLanguageLabel(for: parentBody, fallbackLocale: localeCode),
            draftLanguage: nonEmptyOrNil(decoded.draft_language) ?? detectLanguageLabel(for: freshDraft, fallbackLocale: localeCode),
            targetReplyLanguage: targetReplyLanguage, executiveVerdict: verdict, items: mergedItems,
            deterministicMismatchCount: detMismatches.count, source: .ai, cached: false, glossaryTermCount: glossaryCount
        )
    }

    public static func parseMissingAnswerResponse(
        rawText: String, items: [ReplyCoverageItem], targetLanguage: TranslationTargetLanguage,
        register: ComposeCulturalRegister, localeCode: String, isDeferral: Bool, usedLiveAi: Bool
    ) -> ReplyMissingAnswerDraft {
        struct RawDraft: Decodable {
            let target_language_text, back_translation_text, register_note: String?
            let preserved_facts, covered_item_ids: [String]?
        }
        if let jsonStr = extractJsonObjectString(from: rawText),
           let data = jsonStr.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawDraft.self, from: data),
           let targetText = nonEmptyOrNil(decoded.target_language_text) {
            return ReplyMissingAnswerDraft(
                targetLanguageText: targetText,
                backTranslationText: nonEmptyOrNil(decoded.back_translation_text) ?? targetText,
                registerNote: nonEmptyOrNil(decoded.register_note) ?? register.localizedTitle(localeCode: localeCode),
                preservedFacts: (decoded.preserved_facts ?? []).compactMap(nonEmptyOrNil),
                coveredItemIds: (decoded.covered_item_ids ?? items.map(\.id)).compactMap(nonEmptyOrNil),
                isDeferral: isDeferral, targetLanguage: targetLanguage, register: register, usedLiveAi: usedLiveAi
            )
        }
        let plain = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plain.isEmpty else {
            return demoMissingAnswerDraft(items: items, targetLanguage: targetLanguage, register: register, localeCode: localeCode, isDeferral: isDeferral)
        }
        return ReplyMissingAnswerDraft(
            targetLanguageText: plain, backTranslationText: plain,
            registerNote: register.localizedTitle(localeCode: localeCode), preservedFacts: [],
            coveredItemIds: items.map(\.id), isDeferral: isDeferral, targetLanguage: targetLanguage, register: register, usedLiveAi: usedLiveAi
        )
    }

    // MARK: - 6h FNV-1a Cache Codec

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        parentBody: String, draftBody: String, targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String, uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [normUi, targetLanguage.rawValue, glossaryFingerprint, parentBody, extractFreshDraftBody(from: draftBody)].joined(separator: "\u{0000}")
        return "reply_cov_audit_v1:\(fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ report: ReplyCoverageAuditReport) -> String? {
        guard report.source == .ai else { return nil }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ReplyCoverageAuditCacheEnvelope(report: report)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> ReplyCoverageAuditReport? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(ReplyCoverageAuditCacheEnvelope.self, from: data),
              !env.isExpired(now: now) else { return nil }
        var report = env.report; report.cached = true; return report
    }

    // MARK: - Rich Cross-Language Demo Fixtures

    public static func demoSampleReplyDraft(localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let draftPart = isZh
            ? "Hi Kenji & Claire，\n\n感谢跟进！关于 99.95% SLA 和亚太双区容灾，我们技术团队已经确认完全达标。\n上线时间我们暂定在 2027-01-22 进行切换，日本侧预算按 JPY 1,380,000 推进（北美侧 $48,500 USD 保持不变）。\n\n祝好，\n嘉彬"
            : "Hi Kenji & Claire,\n\nThanks for the detailed note! Our infrastructure team confirms the 99.95% SLA and APAC dual-zone failover are fully ready.\nWe are planning to cut over on 2027-01-22 with the Japan allocation at JPY 1,380,000 (North America remains $48,500 USD).\n\nBest,\nJiabin"
        let quotedParent = """


        On Thu, Jan 1, 2027 at 10:15 AM Kenji Sato <kenji@tokyo-partner.example> wrote:
        > 1) Can your team confirm the 99.95% SLA and APAC dual-zone failover readiness?
        > 2) Please confirm the production cutover by 2027-01-15 within our agreed Japan cap of JPY 1,280,000 (PO-2027-019).
        > 3) Could you verify Net-30 invoicing terms and whether the JPY 1,280,000 quote is tax-exclusive?
        > 4) 併せて、法務承認のため最新の SOC 2 Type II サマリー添付と東京側 DPO 連絡先のご共有をお願いします。
        """
        return draftPart + quotedParent
    }

    public static func demoAuditReport(targetLanguage: TranslationTargetLanguage, localeCode: String, glossaryCount: Int = 0) -> ReplyCoverageAuditReport {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let uiLang: TranslationTargetLanguage = isZh ? .zhHans : .en
        let items: [ReplyCoverageItem] = [
            ReplyCoverageItem(
                id: "demo-ask-1", index: 1, category: .confirmation, status: .covered,
                parentOriginalQuote: "Can your team confirm the 99.95% SLA and APAC dual-zone failover readiness?",
                parentTranslatedAsk: isZh ? "确认 99.95% SLA 保障及亚太双区容灾是否已就绪" : "Confirm 99.95% SLA commitment and APAC dual-zone failover readiness",
                draftEvidenceExcerpt: isZh ? "关于 99.95% SLA 和亚太双区容灾，我们技术团队已经确认完全达标。" : "Our infrastructure team confirms the 99.95% SLA and APAC dual-zone failover are fully ready.",
                gapExplanation: isZh ? "草稿已明确确认 99.95% SLA 与亚太容灾就绪状态，无遗漏。" : "Clearly confirmed in your draft with exact 99.95% SLA figure preserved."
            ),
            ReplyCoverageItem(
                id: "demo-ask-2", index: 2, category: .deadlineOrSchedule, status: .conflict,
                parentOriginalQuote: "Please confirm the production cutover by 2027-01-15 within our agreed Japan cap of JPY 1,280,000 (PO-2027-019).",
                parentTranslatedAsk: isZh ? "确认 PO-2027-019 于 2027-01-15 前切换生产环境，且日本侧费用控制在 JPY 1,280,000 以内" : "Confirm PO-2027-019 cutover by 2027-01-15 within the agreed JPY 1,280,000 Japan cap",
                draftEvidenceExcerpt: isZh ? "上线时间我们暂定在 2027-01-22 进行切换，日本侧预算按 JPY 1,380,000 推进" : "We are planning to cut over on 2027-01-22 with the Japan allocation at JPY 1,380,000",
                gapExplanation: isZh ? "检测到日期与金额双项冲突：来信要求 2027-01-15 与 JPY 1,280,000，而草稿写成了 2027-01-22 与 JPY 1,380,000。" : "Date and amount conflict: parent specifies 2027-01-15 and JPY 1,280,000, while your draft says 2027-01-22 and JPY 1,380,000.",
                factMismatches: [
                    ReplyFactMismatch(kind: .date, parentValue: "2027-01-15", draftValue: "2027-01-22", explanation: isZh ? "切换日期比来信截止日晚 7 天" : "Cutover date is 7 days later than parent's 2027-01-15 deadline"),
                    ReplyFactMismatch(kind: .amount, parentValue: "JPY 1,280,000", draftValue: "JPY 1,380,000", explanation: isZh ? "日本侧报价超出已达成上限 JPY 100,000" : "Japan cap exceeds agreed JPY 1,280,000 figure by JPY 100,000"),
                ],
                suggestedAnswerTarget: demoSingleItemSnippet(itemId: "demo-ask-2", language: targetLanguage),
                suggestedAnswerBackTranslation: demoSingleItemSnippet(itemId: "demo-ask-2", language: uiLang)
            ),
            ReplyCoverageItem(
                id: "demo-ask-3", index: 3, category: .pricingOrTerms, status: .partial,
                parentOriginalQuote: "Could you verify Net-30 invoicing terms and whether the JPY 1,280,000 quote is tax-exclusive?",
                parentTranslatedAsk: isZh ? "确认是否适用 Net-30 账期开票，以及 JPY 1,280,000 报价是否不含消费税" : "Verify Net-30 payment terms and whether JPY 1,280,000 is tax-exclusive",
                draftEvidenceExcerpt: isZh ? "日本侧预算按 JPY 1,380,000 推进（北美侧 $48,500 USD 保持不变）" : "Japan allocation at JPY 1,380,000 (North America remains $48,500 USD)",
                gapExplanation: isZh ? "草稿仅提及总预算，未回复 Net-30 付款账期与税前/税后口径。" : "Draft mentions budget totals but omits Net-30 invoicing terms and tax-exclusive confirmation.",
                suggestedAnswerTarget: demoSingleItemSnippet(itemId: "demo-ask-3", language: targetLanguage),
                suggestedAnswerBackTranslation: demoSingleItemSnippet(itemId: "demo-ask-3", language: uiLang)
            ),
            ReplyCoverageItem(
                id: "demo-ask-4", index: 4, category: .actionRequest, status: .missing,
                parentOriginalQuote: "併せて、法務承認のため最新の SOC 2 Type II サマリー添付と東京側 DPO 連絡先のご共有をお願いします。",
                parentTranslatedAsk: isZh ? "日文附加要求：为配合法务审批，请随信附上最新版 SOC 2 Type II 摘要，并同步东京侧 DPO 联系人" : "Japanese ask: attach the latest SOC 2 Type II summary and share our Tokyo DPO contact for legal sign-off",
                draftEvidenceExcerpt: nil,
                gapExplanation: isZh ? "完全漏答：来信末尾的日文段落要求提供 SOC 2 Type II 摘要附件与东京 DPO 联系方式，草稿未提及。" : "Completely missed: the Japanese closing ask for the SOC 2 Type II summary and Tokyo DPO contact is absent from your draft.",
                suggestedAnswerTarget: demoSingleItemSnippet(itemId: "demo-ask-4", language: targetLanguage),
                suggestedAnswerBackTranslation: demoSingleItemSnippet(itemId: "demo-ask-4", language: uiLang)
            ),
        ]
        return ReplyCoverageAuditReport(
            coverageScore: 43, parentLanguage: "EN·JA", draftLanguage: isZh ? "ZH" : "EN",
            targetReplyLanguage: targetLanguage,
            executiveVerdict: isZh ? "来信 4 项诉求中：1 项已覆盖、1 项存在日期/金额冲突、1 项遗漏账期条款、1 项日文合规要求完全漏答。" : "4 parent asks audited: 1 covered, 1 date/amount conflict, 1 partial terms gap, and 1 missed Japanese compliance ask.",
            items: items, deterministicMismatchCount: 2, source: .demo, cached: false, glossaryTermCount: glossaryCount
        )
    }

    public static func demoMissingAnswerDraft(
        items: [ReplyCoverageItem], targetLanguage: TranslationTargetLanguage,
        register: ComposeCulturalRegister, localeCode: String, isDeferral: Bool
    ) -> ReplyMissingAnswerDraft {
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
        let effective = items.isEmpty ? demoAuditReport(targetLanguage: targetLanguage, localeCode: localeCode).items.filter { $0.status.isActionable } : items

        let targetLines = effective.map { item -> String in
            if isDeferral { return demoDeferralLine(for: item, language: targetLanguage) }
            if !item.id.hasPrefix("demo-"), let existing = item.suggestedAnswerTarget, !existing.isEmpty { return existing }
            return demoSingleItemSnippet(itemId: item.id, language: targetLanguage, fallbackAsk: item.parentOriginalQuote)
        }
        let backLines = effective.map { item -> String in
            isDeferral
                ? demoDeferralLine(for: item, language: uiLang)
                : demoSingleItemSnippet(itemId: item.id, language: uiLang, fallbackAsk: item.parentTranslatedAsk)
        }

        let introT = snippetLeadIn(language: targetLanguage, register: register, isDeferral: isDeferral, count: effective.count)
        let introB = snippetLeadIn(language: uiLang, register: register, isDeferral: isDeferral, count: effective.count)
        let targetBody = effective.count == 1 ? targetLines[0] : ([introT] + targetLines.map { "• \($0)" }).joined(separator: "\n")
        let backBody = effective.count == 1 ? backLines[0] : ([introB] + backLines.map { "• \($0)" }).joined(separator: "\n")

        var facts: [String] = []
        for item in effective {
            for m in item.factMismatches where !facts.contains(m.parentValue) { facts.append(m.parentValue) }
        }
        if effective.contains(where: { $0.id == "demo-ask-2" }) && !facts.contains("PO-2027-019") { facts.append("PO-2027-019") }
        if effective.contains(where: { $0.id == "demo-ask-3" }) && !facts.contains("Net-30") { facts.append("Net-30") }
        if effective.contains(where: { $0.id == "demo-ask-4" }) && !facts.contains("SOC 2 Type II") { facts.append("SOC 2 Type II") }

        let regNote = [register.localizedTitle(localeCode: localeCode), register.localizedEtiquetteTag(for: targetLanguage, localeCode: localeCode)]
            .compactMap { $0 }.joined(separator: " · ")

        return ReplyMissingAnswerDraft(
            targetLanguageText: targetBody, backTranslationText: backBody, registerNote: regNote,
            preservedFacts: facts, coveredItemIds: effective.map(\.id), isDeferral: isDeferral,
            targetLanguage: targetLanguage, register: register, usedLiveAi: false
        )
    }

    // MARK: - Private Helpers

    private static func extractQuotedParentBody(from draftBody: String) -> String? {
        let lines = draftBody.components(separatedBy: "\n")
        guard let boundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines), boundary < lines.count else { return nil }
        let cleaned = lines[boundary..<lines.count]
            .map { ComposeQuoteCleanerEngine.strippingQuotePrefix(from: $0) }
            .filter { let l = $0.lowercased(); return !(l.hasPrefix("on ") && l.hasSuffix("wrote:")) }
            .joined(separator: "\n")
        let stripped = stripSignatureAndDeepQuotes(from: cleaned)
        return stripped.isEmpty ? nil : stripped
    }

    private static func stripSignatureAndDeepQuotes(from text: String) -> String {
        var kept: [String] = []
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "--" || trimmed == "-- " || trimmed.lowercased().hasPrefix("sent from my") { break }
            if trimmed.hasPrefix(">>") || trimmed.hasPrefix("> >") { continue }
            kept.append(line)
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeBaseSubject(_ subject: String) -> String {
        var res = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let prefixes = ["re:", "fwd:", "fw:", "回复:", "回复：", "转发:", "转发：", "答复:", "答复："]
        var changed = true
        while changed {
            changed = false
            for p in prefixes where res.hasPrefix(p) {
                res = String(res.dropFirst(p.count)).trimmingCharacters(in: .whitespacesAndNewlines); changed = true
            }
        }
        return res
    }

    private static func isReplyStyleSubject(_ subject: String) -> Bool {
        let lower = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("re:") || lower.hasPrefix("回复:") || lower.hasPrefix("回复：")
    }

    private static func extractHeuristicAskClauses(from text: String) -> [String] {
        let cues = [
            "please confirm", "could you", "can you", "would you", "let us know", "let me know",
            "please share", "please send", "please verify", "attach", "by ", "deadline", "net-", "net ",
            "请确认", "请问", "能否", "是否", "请提供", "请附上", "请告知", "截止", "报价",
            "ご確認ください", "お願いします", "お知らせください", "でしょうか", "添付",
        ]
        var clauses: [String] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = ComposeQuoteCleanerEngine.strippingQuotePrefix(from: rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.count >= 10 else { continue }
            for s in line.replacingOccurrences(of: "？", with: "？\n").replacingOccurrences(of: "? ", with: "?\n").components(separatedBy: .newlines) {
                let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
                guard clean.count >= 10 else { continue }
                let lower = clean.lowercased()
                if clean.hasSuffix("?") || clean.hasSuffix("？") || cues.contains(where: { lower.contains($0) }) {
                    if !clauses.contains(clean) { clauses.append(clean) }
                }
            }
        }
        return clauses
    }

    private static func classifyCategory(for clause: String) -> ReplyParentAskCategory {
        let l = clause.lowercased()
        if ["$", "jpy", "usd", "eur", "net-", "net ", "quote", "price", "tax", "报价", "账期", "見積"].contains(where: { l.contains($0) }) { return .pricingOrTerms }
        if ["deadline", "schedule", "cutover", "202", "by ", "截止", "排期"].contains(where: { l.contains($0) }) { return .deadlineOrSchedule }
        if ["confirm", "verify", "sla", "确认", "核实", "ご確認"].contains(where: { l.contains($0) }) { return .confirmation }
        if ["attach", "send", "share", "附上", "提供", "添付", "ご共有"].contains(where: { l.contains($0) }) { return .actionRequest }
        return .question
    }

    private static func meaningfulTokens(from text: String) -> Set<String> {
        let stop: Set<String> = ["the", "and", "for", "with", "that", "this", "your", "from", "have", "will", "please", "could", "would", "can", "you", "our", "are", "was", "were", "about", "into"]
        var tokens = Set(extractMatches(in: text.lowercased(), pattern: #"[a-z0-9][a-z0-9\-\.%]{1,}"#).filter { !stop.contains($0) })
        let cjk = Array(text.filter { $0.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3040...0x30FF).contains($0.value) } })
        if cjk.count >= 2 { for i in 0..<(cjk.count - 1) { tokens.insert(String(cjk[i...i + 1])) } }
        return tokens
    }

    private static func findBestDraftEvidence(for askTokens: Set<String>, in freshDraft: String) -> String? {
        guard !freshDraft.isEmpty, !askTokens.isEmpty else { return nil }
        var best: (line: String, hits: Int)? = nil
        for line in freshDraft.components(separatedBy: .newlines).map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }).filter({ !$0.isEmpty }) {
            let hits = askTokens.intersection(meaningfulTokens(from: line)).count
            if hits > (best?.hits ?? 0) { best = (line, hits) }
        }
        return best?.line
    }

    private static func synthesizeLocalSuggestedAnswer(ask: String, targetLanguage: TranslationTargetLanguage) -> String {
        let b = String(ask.prefix(72))
        let map: [TranslationTargetLanguage: String] = [
            .zhHans: "关于「\(b)」，我们确认将按要求落实并在此补充说明具体安排。",
            .ja: "「\(b)」の件につきまして、ご要望に沿って対応・確認いたします。",
            .ko: "'\(b)' 건과 관련하여 요청하신 기준에 맞춰 확인 및 반영하겠습니다.",
            .fr: "Concernant « \(b) », nous confirmons la prise en compte et reviendrons avec les détails.",
            .de: "Bezüglich „\(b)“ bestätigen wir die Umsetzung gemäß Ihrer Anfrage.",
            .es: "Respecto a «\(b)», confirmamos que lo atenderemos conforme a lo solicitado.",
            .en: "Regarding \"\(b)\", we confirm this is aligned and have included the requested details below.",
        ]
        return map[targetLanguage] ?? map[.en] ?? b
    }

    private static func demoSingleItemSnippet(itemId: String, language: TranslationTargetLanguage, fallbackAsk: String = "") -> String {
        let map: [String: [TranslationTargetLanguage: String]] = [
            "demo-ask-2": [
                .zhHans: "针对 PO-2027-019 的上线节点与预算：我们确认维持原定 2027-01-15 生产切换计划，并严格控制在已对齐的日本侧上限 JPY 1,280,000 以内。",
                .ja: "PO-2027-019 の本番切替および予算について、合意済みの 2027-01-15 までの切替と日本側上限 JPY 1,280,000 以内での進行を確定いたします。",
                .ko: "PO-2027-019 전환 일정 및 예산은 합의된 2027-01-15 완료 및 일본 상한 JPY 1,280,000 이내로 확정합니다.",
                .fr: "Pour PO-2027-019, nous confirmons la bascule au 2027-01-15 dans la limite convenue de JPY 1,280,000 pour le Japon.",
                .de: "Für PO-2027-019 bestätigen wir den Cutover bis 2027-01-15 innerhalb der vereinbarten Obergrenze von JPY 1,280,000.",
                .es: "Para PO-2027-019, confirmamos el corte al 2027-01-15 dentro del tope acordado de JPY 1,280,000.",
                .en: "To align on PO-2027-019, we confirm the production cutover for 2027-01-15 within the agreed JPY 1,280,000 Japan cap.",
            ],
            "demo-ask-3": [
                .zhHans: "开票与税务口径：确认按 Net-30 账期结算，且 JPY 1,280,000 为不含税报价（消费税按日本当地法规另行计列）。",
                .ja: "請求条件について、Net-30（請求書発行後30日以内）および JPY 1,280,000 は税別金額であることを確認いたします。",
                .ko: "결제 조건은 Net-30 기준이며, JPY 1,280,000 견적은 부가세 별도 금액임을 확인드립니다.",
                .fr: "Nous confirmons la facturation Net-30 et précisons que le montant de JPY 1,280,000 s'entend hors taxes.",
                .de: "Wir bestätigen die Zahlungsbedingung Net-30 sowie, dass JPY 1,280,000 netto zzgl. gesetzlicher Steuer gilt.",
                .es: "Confirmamos condiciones de facturación Net-30 y que el importe de JPY 1,280,000 es antes de impuestos.",
                .en: "We confirm Net-30 invoicing terms and that the JPY 1,280,000 quotation is tax-exclusive.",
            ],
            "demo-ask-4": [
                .zhHans: "法务与合规材料：最新版 SOC 2 Type II 摘要已随信附上，东京侧 DPO 联系人为佐藤美咲（dpo-tokyo@northstar.example），欢迎法务团队直接对接。",
                .ja: "法務承認用の最新 SOC 2 Type II サマリーを本メールに添付いたしました。東京側 DPO 連絡先は佐藤美咲（dpo-tokyo@northstar.example）でございます。",
                .ko: "법무 승인을 위한 최신 SOC 2 Type II 요약본을 첨부하였으며, 도쿄 측 DPO 담당자는 Misaki Sato(dpo-tokyo@northstar.example)입니다.",
                .fr: "Vous trouverez ci-joint notre dernier résumé SOC 2 Type II ; notre contact DPO à Tokyo est Misaki Sato (dpo-tokyo@northstar.example).",
                .de: "Die aktuelle SOC 2 Type II-Zusammenfassung liegt bei; Ihre DPO-Ansprechpartnerin in Tokio ist Misaki Sato (dpo-tokyo@northstar.example).",
                .es: "Adjuntamos el resumen actualizado SOC 2 Type II; nuestro contacto DPO en Tokio es Misaki Sato (dpo-tokyo@northstar.example).",
                .en: "For legal sign-off, I have attached our latest SOC 2 Type II summary; our Tokyo DPO contact is Misaki Sato (dpo-tokyo@northstar.example).",
            ],
        ]
        return map[itemId]?[language] ?? synthesizeLocalSuggestedAnswer(ask: fallbackAsk, targetLanguage: language)
    }

    private static func demoDeferralLine(for item: ReplyCoverageItem, language: TranslationTargetLanguage) -> String {
        let t = String(item.parentTranslatedAsk.prefix(56))
        switch language {
        case .zhHans: return "关于「\(t)」，我们正在与内部团队做最终复核，将于明天 15:00（JST）前单独回复确认。"
        case .ja: return "「\(t)」につきましては現在社内で最終確認を進めており、明日 15:00（JST）までにあらためてご回答いたします。"
        case .ko: return "'\(t)' 건은 현재 내부 최종 확인 중이며, 내일 15:00(JST) 전까지 별도 회신드리겠습니다."
        case .fr: return "Concernant « \(t) », nous finalisons la vérification en interne et reviendrons vers vous d'ici demain 15h00 JST."
        case .de: return "Zu „\(t)“ läuft derzeit die interne Endprüfung; wir melden uns bis morgen 15:00 Uhr JST verbindlich zurück."
        case .es: return "Sobre «\(t)», estamos completando la validación interna y responderemos antes de mañana a las 15:00 JST."
        case .en: return "Regarding \"\(t)\", we are completing our internal verification and will follow up with a firm confirmation by 15:00 JST tomorrow."
        }
    }

    private static func snippetLeadIn(language: TranslationTargetLanguage, register: ComposeCulturalRegister, isDeferral: Bool, count: Int) -> String {
        switch language {
        case .zhHans: return isDeferral ? "以下 \(count) 项事宜我们正在最终核对，稍后将第一时间同步确认：" : (register == .concise ? "补充确认以下 \(count) 项要点：" : "为确保全部细节对齐，特补充确认以下 \(count) 项：")
        case .ja: return isDeferral ? "以下の \(count) 点につきましては確認完了次第、追ってご連絡申し上げます：" : "いただいたご質問の補足として、以下の \(count) 点をご確認申し上げます："
        case .ko: return isDeferral ? "아래 \(count)건은 내부 확인 후 신속히 별도 회신드리겠습니다:" : "누락 없는 회신을 위해 아래 \(count)가지 사항을 함께 확인드립니다:"
        case .fr: return isDeferral ? "Nous reviendrons rapidement vers vous sur les \(count) points suivants :" : "Pour compléter notre réponse, voici les précisions sur les \(count) points suivants :"
        case .de: return isDeferral ? "Zu den folgenden \(count) Punkten melden wir uns kurzfristig zurück:" : "Ergänzend bestätigen wir gerne die folgenden \(count) Punkte:"
        case .es: return isDeferral ? "Confirmaremos a la brevedad los siguientes \(count) puntos:" : "Para completar nuestra respuesta, confirmamos los siguientes \(count) puntos:"
        case .en: return isDeferral ? "We are finalizing internal checks on the following \(count) items and will follow up shortly:" : (register == .concise ? "Quick confirmations on the remaining \(count) items:" : "To make sure every point from your note is addressed:")
        }
    }

    private static func extractCurrencyTokens(in text: String) -> [CurrencyToken] {
        let pat = #"(?:(\$|€|£|¥)\s?(\d[\d,]*(?:\.\d+)?)|\b(USD|EUR|GBP|JPY|CNY|RMB)\s?(\d[\d,]*(?:\.\d+)?)\b)"#
        guard let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap { m in
            guard let fullR = Range(m.range, in: text) else { return nil }
            let sym = Range(m.range(at: 1), in: text).map { String(text[$0]) } ?? Range(m.range(at: 3), in: text).map { String(text[$0]) } ?? ""
            let num = (Range(m.range(at: 2), in: text).map { String(text[$0]) } ?? Range(m.range(at: 4), in: text).map { String(text[$0]) } ?? "").replacingOccurrences(of: ",", with: "")
            let fam = canonicalCurrency(sym)
            return (!fam.isEmpty && !num.isEmpty) ? CurrencyToken(currency: fam, numeric: num, raw: String(text[fullR])) : nil
        }
    }

    private static func canonicalCurrency(_ raw: String) -> String {
        switch raw.uppercased() { case "$", "USD": "USD"; case "€", "EUR": "EUR"; case "£", "GBP": "GBP"; case "¥", "JPY": "JPY"; case "CNY", "RMB": "CNY"; default: raw.uppercased() }
    }
    private static func normalizeDateToken(_ token: String) -> String {
        let p = token.replacingOccurrences(of: "/", with: "-").split(separator: "-")
        guard p.count == 3 else { return token }
        return "\(p[0])-\(p[1].count == 1 ? "0\(p[1])" : String(p[1]))-\(p[2].count == 1 ? "0\(p[2])" : String(p[2]))"
    }
    private static func sharesYearMonth(_ a: String, _ b: String) -> Bool { a.prefix(7) == b.prefix(7) && a != b }
    private static func digitsOnly(_ s: String) -> String { s.filter { $0.isNumber || $0 == "." } }
    private static func extractMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        var unique: [String] = []
        for m in regex.matches(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text)) {
            if let r = Range(m.range, in: text) { let tok = String(text[r]); if !unique.contains(tok) { unique.append(tok) } }
        }
        return unique
    }
    private static func formatGlossarySummary(_ entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !active.isEmpty else { return "None" }
        return active.prefix(20).map { $0.effectivePreserveOriginal ? "- Keep \"\($0.source)\" verbatim" : "- \"\($0.source)\" -> \"\($0.target)\"" }.joined(separator: "\n")
    }
    private static func parseStatus(_ raw: String?) -> ReplyCoverageStatus {
        switch (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "covered": .covered; case "partial": .partial; case "conflict", "contradiction": .conflict; case "deferred": .deferred; default: .missing
        }
    }
    private static func parseCategory(_ raw: String?) -> ReplyParentAskCategory {
        switch (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "action_request", "action": .actionRequest; case "deadline_or_schedule", "deadline", "schedule": .deadlineOrSchedule
        case "pricing_or_terms", "pricing", "terms": .pricingOrTerms; case "confirmation", "confirm": .confirmation; default: .question
        }
    }
    private static func parseMismatchKind(_ raw: String?) -> ReplyFactMismatchKind {
        switch (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "date": .date; case "amount", "currency", "price": .amount; case "identifier", "id", "reference": .identifier; default: .quantity
        }
    }
    private static func extractJsonObjectString(from rawText: String) -> String? {
        let stripped = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = stripped.firstIndex(of: "{"), let end = stripped.lastIndex(of: "}"), start < end else { return nil }
        return String(stripped[start...end])
    }
    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") { text = text.firstIndex(of: "\n").map { String(text[text.index(after: $0)...]) } ?? String(text.dropFirst(3)) }
        if text.hasSuffix("```") { text = String(text.dropLast(3)) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private static func nonEmptyOrNil(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
