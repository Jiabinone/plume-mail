import Foundation
import PlumeModels

/// Pure-Foundation engine for Daily Briefing 7-language `[SEG N]` batch translation,
/// deterministic Fact Guard verification, Cross-Language Team Handover synthesis,
/// FNV-1a 12h SQLite KV caching, Markdown export, and offline `--demo` fixtures.
public enum DailyBriefingAiBilingualEngine: Sendable {
    // MARK: - FNV-1a 64-bit Cache Keys & 12h TTL Codec

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func briefingFingerprint(briefing: AiDailyBriefingResult) -> String {
        var parts: [String] = [
            briefing.headline,
            String(briefing.windowHours),
            String(briefing.analyzedCount),
        ]
        for section in briefing.sections where !section.items.isEmpty {
            parts.append("S:\(section.kind.rawValue):\(section.title)")
            for item in section.items {
                parts.append("I:\(item.messageId)|\(item.urgency.rawValue)|\(item.subject)|\(item.summary)")
            }
        }
        return fnv1a64Hex(parts.joined(separator: "\n"))
    }

    public static func translationCacheKey(
        briefing: AiDailyBriefingResult,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String
    ) -> String {
        let canonical = "\(briefingFingerprint(briefing: briefing))|\(targetLanguage.rawValue)|\(glossaryFingerprint)"
        return "briefing_bi:\(fnv1a64Hex(canonical))"
    }

    public static func handoverCacheKey(
        briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        format: BriefingHandoverFormat,
        tone: BriefingHandoverTone,
        scope: BriefingHandoverScope,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        userGuidance: String,
        glossaryFingerprint: String
    ) -> String {
        let handledCanonical = handledIds.sorted().joined(separator: ",")
        let normGuidance = userGuidance.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonical = [
            briefingFingerprint(briefing: briefing),
            handledCanonical,
            format.rawValue,
            tone.rawValue,
            scope.rawValue,
            targetLanguage.rawValue,
            uiLocale.lowercased(),
            normGuidance,
            glossaryFingerprint,
        ].joined(separator: "|")
        return "briefing_ho:\(fnv1a64Hex(canonical))"
    }

    public static func encodeCache<T: Codable & Sendable>(
        _ payload: T,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard let data = try? JSONEncoder().encode(DailyBriefingAiCacheEnvelope(storedAtTs: nowTs, payload: payload)) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable & Sendable>(
        _ json: String,
        as type: T.Type,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> T? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(DailyBriefingAiCacheEnvelope<T>.self, from: data),
              !envelope.isExpired(nowTs: nowTs) else { return nil }
        return envelope.payload
    }

    // MARK: - Smart Language Suggestion

    public static func suggestedTargetLanguage(for briefing: AiDailyBriefingResult, uiLocaleCode: String) -> TranslationTargetLanguage {
        var sample = briefing.headline
        for section in briefing.sections {
            sample += " " + section.title + " " + section.items.prefix(3).map(\.summary).joined(separator: " ")
        }
        let hasCjk = sample.unicodeScalars.contains { s in
            (0x4E00...0x9FFF).contains(s.value) || (0x3040...0x30FF).contains(s.value) || (0xAC00...0xD7AF).contains(s.value)
        }
        return hasCjk ? .en : .zhHans
    }

    // MARK: - [SEG N] Batch Translation Codec

    public struct EncodedBriefingSegments: Sendable, Equatable {
        public let instructionSubject: String
        public let bodyPayload: String
        public let expectedCount: Int
        public let sectionSlots: [(sectionIndex: Int, titleSeg: Int, itemSegs: [(itemIndex: Int, summarySeg: Int)])]

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.instructionSubject == rhs.instructionSubject
                && lhs.bodyPayload == rhs.bodyPayload
                && lhs.expectedCount == rhs.expectedCount
                && lhs.sectionSlots.count == rhs.sectionSlots.count
                && zip(lhs.sectionSlots, rhs.sectionSlots).allSatisfy { l, r in
                    l.sectionIndex == r.sectionIndex
                        && l.titleSeg == r.titleSeg
                        && l.itemSegs.count == r.itemSegs.count
                        && zip(l.itemSegs, r.itemSegs).allSatisfy { $0.itemIndex == $1.itemIndex && $0.summarySeg == $1.summarySeg }
                }
        }
    }

    public static func encodeBriefingSegments(
        briefing: AiDailyBriefingResult,
        targetLanguage: TranslationTargetLanguage
    ) -> EncodedBriefingSegments {
        var lines: [String] = []
        let cleanHeadline = sanitizeSingleLine(briefing.headline)
        lines.append("[SEG 0] \(cleanHeadline.isEmpty ? "Daily Inbox Briefing" : cleanHeadline)")
        var nextIndex = 1
        var sectionSlots: [(sectionIndex: Int, titleSeg: Int, itemSegs: [(itemIndex: Int, summarySeg: Int)])] = []

        for (secIdx, section) in briefing.sections.enumerated() where !section.items.isEmpty {
            let titleIdx = nextIndex
            nextIndex += 1
            let cleanTitle = sanitizeSingleLine(section.title)
            lines.append("[SEG \(titleIdx)] \(cleanTitle.isEmpty ? section.kind.rawValue : cleanTitle)")

            var itemSlots: [(itemIndex: Int, summarySeg: Int)] = []
            for (itemIdx, item) in section.items.enumerated() {
                let segIdx = nextIndex
                nextIndex += 1
                let rawSummary = sanitizeSingleLine(item.summary)
                let fallbackText = sanitizeSingleLine(item.subject)
                let text = rawSummary.isEmpty ? (fallbackText.isEmpty ? item.senderName : fallbackText) : rawSummary
                lines.append("[SEG \(segIdx)] \(text)")
                itemSlots.append((itemIndex: itemIdx, summarySeg: segIdx))
            }
            sectionSlots.append((sectionIndex: secIdx, titleSeg: titleIdx, itemSegs: itemSlots))
        }

        let subjectInstruction = """
        Translate every [SEG N] line below into \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) for an executive daily email briefing.
        RULES:
        1. Output EVERY [SEG N] marker verbatim at the start of its line: [SEG N] <translated text>.
        2. Preserve ALL numbers, currency amounts, percentages, dates, times, and product/person names verbatim.
        3. Return only the [SEG N] lines without extra commentary or markdown fences.
        """

        return EncodedBriefingSegments(
            instructionSubject: subjectInstruction,
            bodyPayload: lines.joined(separator: "\n"),
            expectedCount: nextIndex,
            sectionSlots: sectionSlots
        )
    }

    public static func parseBriefingTranslation(
        rawBody: String,
        briefing: AiDailyBriefingResult,
        encoded: EncodedBriefingSegments,
        targetLanguage: TranslationTargetLanguage,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BriefingBilingualTranslation {
        let segMap = parseSegLines(from: rawBody, expectedCount: encoded.expectedCount)
        let translatedHeadline = segMap[0]?.nilIfEmpty ?? briefing.headline

        var translatedSections: [BriefingTranslatedSection] = []
        var combinedTranslatedLines: [String] = [translatedHeadline]

        for slot in encoded.sectionSlots {
            let sourceSection = briefing.sections[slot.sectionIndex]
            let translatedTitle = segMap[slot.titleSeg]?.nilIfEmpty ?? sourceSection.title
            combinedTranslatedLines.append(translatedTitle)

            var translatedItems: [BriefingTranslatedItem] = []
            for itemSlot in slot.itemSegs {
                let sourceItem = sourceSection.items[itemSlot.itemIndex]
                let translatedSummary = segMap[itemSlot.summarySeg]?.nilIfEmpty ?? sourceItem.summary
                combinedTranslatedLines.append("\(sourceItem.senderName) \(sourceItem.subject) \(translatedSummary)")
                translatedItems.append(BriefingTranslatedItem(
                    id: sourceItem.id, messageId: sourceItem.messageId, senderName: sourceItem.senderName,
                    originalSubject: sourceItem.subject, originalSummary: sourceItem.summary,
                    translatedSummary: translatedSummary, urgency: sourceItem.urgency
                ))
            }
            translatedSections.append(BriefingTranslatedSection(
                id: sourceSection.id, kind: sourceSection.kind, originalTitle: sourceSection.title,
                translatedTitle: translatedTitle, items: translatedItems
            ))
        }

        let guardReport = evaluateBriefingFactGuard(
            sourceBriefing: briefing,
            outputText: combinedTranslatedLines.joined(separator: "\n")
        )
        return BriefingBilingualTranslation(
            targetLanguage: targetLanguage, originalHeadline: briefing.headline,
            translatedHeadline: translatedHeadline, sections: translatedSections,
            factGuard: guardReport, generatedAtTs: nowTs, fromCache: false, isDemo: false
        )
    }

    // MARK: - Deterministic Briefing Fact Guard

    public static func extractFactTokens(
        from briefing: AiDailyBriefingResult,
        handledIds: Set<String>? = nil,
        scope: BriefingHandoverScope = .allItems
    ) -> [String] {
        var sourceChunks: [String] = [briefing.headline]
        for section in briefing.sections where !section.items.isEmpty {
            for item in section.items where !(scope == .remainingOnly && (handledIds?.contains(item.messageId) ?? false)) {
                sourceChunks.append(item.subject)
                sourceChunks.append(item.summary)
            }
        }
        let corpus = sourceChunks.joined(separator: "\n")
        guard !corpus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        let currencies = extractMatches(pattern: #"(?:[$€£¥₩₹]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|EUR|GBP|CNY|RMB|JPY)\s?\d[\d,]*(?:\.\d+)?\b)"#, in: corpus, caseInsensitive: true)
        let datesAndTimes = extractMatches(pattern: #"\b(?:\d{4}-\d{2}-\d{2}|\d{1,2}/\d{1,2}(?:/\d{2,4})?|\d{1,2}:\d{2}(?:\s?[AP]M)?|\d+\s?(?:h|hr|hrs|days?|d))\b"#, in: corpus, caseInsensitive: true)
        let percentages = extractMatches(pattern: #"\b\d+(?:\.\d+)?%"#, in: corpus, caseInsensitive: false)
        let refIds = extractMatches(pattern: #"\b(?:[A-Z]{2,5}-\d{2,}|Q[1-4](?:\s?20\d{2})?)\b|#[A-Za-z0-9_-]{2,}"#, in: corpus, caseInsensitive: false)
        let standaloneNums = extractMatches(pattern: #"\b\d[\d,]*(?:\.\d+)?\b"#, in: corpus, caseInsensitive: false)

        let priority = uniquedPreservingOrder(currencies + datesAndTimes + percentages + refIds)
        var combined = priority
        for num in standaloneNums where !priority.contains(where: { $0.contains(num) }) {
            combined.append(num)
        }
        return Array(uniquedPreservingOrder(combined).prefix(20))
    }

    public static func evaluateBriefingFactGuard(
        sourceBriefing: AiDailyBriefingResult,
        outputText: String,
        handledIds: Set<String>? = nil,
        scope: BriefingHandoverScope = .allItems
    ) -> BriefingFactGuardReport {
        let tokens = extractFactTokens(from: sourceBriefing, handledIds: handledIds, scope: scope)
        guard !tokens.isEmpty else { return BriefingFactGuardReport(checkedTokens: [], missingTokens: [], isClean: true) }
        let normalizedOutput = normalizeForFactMatch(outputText)
        let compactOutput = normalizedOutput.replacingOccurrences(of: ",", with: "")
        let missing = tokens.filter { token in
            let normToken = normalizeForFactMatch(token)
            let compactToken = normToken.replacingOccurrences(of: ",", with: "")
            return !normalizedOutput.contains(normToken) && !compactOutput.contains(compactToken)
        }
        return BriefingFactGuardReport(checkedTokens: tokens, missingTokens: missing, isClean: missing.isEmpty)
    }

    // MARK: - Handover Prompt Builder & Tolerant JSON Parser

    public static func scopedItems(
        for briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        scope: BriefingHandoverScope
    ) -> [(section: BriefingSection, item: BriefingItem, isHandled: Bool)] {
        var rows: [(section: BriefingSection, item: BriefingItem, isHandled: Bool)] = []
        for section in briefing.sections where !section.items.isEmpty {
            for item in section.items {
                let isHandled = handledIds.contains(item.messageId)
                if scope == .remainingOnly && isHandled { continue }
                rows.append((section: section, item: item, isHandled: isHandled))
            }
        }
        return rows
    }

    public static func buildHandoverPrompt(
        briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        format: BriefingHandoverFormat,
        tone: BriefingHandoverTone,
        scope: BriefingHandoverScope,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        userGuidance: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let uiLang = TranslationTargetLanguage.from(code: uiLocale)
        let scoped = scopedItems(for: briefing, handledIds: handledIds, scope: scope)
        var itemLines: [String] = []
        for (idx, row) in scoped.enumerated() {
            let statusTag = row.isHandled ? "[HANDLED]" : "[OPEN]"
            let urgencyTag = row.item.urgency == .high ? "[URGENT]" : ""
            itemLines.append(
                "\(idx + 1). \(statusTag)\(urgencyTag) [\(row.section.title)] \(row.item.senderName) — \(row.item.subject): \(row.item.summary)"
            )
        }
        let itemsBlock = itemLines.isEmpty
            ? "(No open items in selected scope)"
            : itemLines.joined(separator: "\n")

        let glossaryLines = glossaryEntries.filter(\.isEnabled).prefix(12).map { entry -> String in
            if entry.effectivePreserveOriginal {
                return "- Keep \"\(entry.source)\" verbatim"
            }
            return "- Render \"\(entry.source)\" as \"\(entry.target)\""
        }
        let glossarySection = glossaryLines.isEmpty
            ? ""
            : "\nTERMINOLOGY GLOSSARY:\n\(glossaryLines.joined(separator: "\n"))"
        let trimmedGuidance = userGuidance.trimmingCharacters(in: .whitespacesAndNewlines)
        let guidanceSection = trimmedGuidance.isEmpty ? "" : "\nUSER FOCUS NOTE:\n\(trimmedGuidance)"

        return """
        You are Plume Mail's Cross-Language Executive Briefing Assistant.
        Synthesize the Daily Inbox Briefing below into a ready-to-send email update.

        FORMAT: \(format.promptDirective)
        CULTURAL TONE: \(tone.promptDirective)
        SCOPE: \(scope == .remainingOnly ? "Focus ONLY on remaining open items." : "Cover all briefing items, distinguishing [HANDLED] vs [OPEN].")
        TARGET EMAIL LANGUAGE: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        BACK-TRANSLATION LANGUAGE: \(uiLang.nativeName) (\(uiLang.rawValue))\(glossarySection)\(guidanceSection)

        SOURCE BRIEFING HEADLINE: \(briefing.headline)
        SOURCE BRIEFING ITEMS:
        \(itemsBlock)

        CRITICAL RULES:
        - Preserve EVERY numeric figure, currency amount, percentage, date, time, and sender/project name accurately.
        - Output STRICTLY one JSON object with keys:
          "subject": string (in \(targetLanguage.nativeName)),
          "body": string (in \(targetLanguage.nativeName), cleanly formatted plain-text email),
          "back_translation": string (faithful summary/back-translation of the email in \(uiLang.nativeName)),
          "key_callouts": [string] (2 to 4 concise callout bullets in \(uiLang.nativeName))
        - Do not wrap JSON in commentary.
        """
    }

    public static func parseHandoverResponse(
        _ rawText: String,
        fallbackSubject: String = "",
        briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        format: BriefingHandoverFormat,
        tone: BriefingHandoverTone,
        scope: BriefingHandoverScope,
        targetLanguage: TranslationTargetLanguage,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BriefingHandoverDraft? {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var subject = ""
        var body = ""
        var backTranslation = ""
        var callouts: [String] = []

        if let jsonString = extractFirstJsonObject(from: trimmed),
           let data = jsonString.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            subject = (obj["subject"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            body = (obj["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            backTranslation = ((obj["back_translation"] as? String)
                ?? (obj["backTranslation"] as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let arr = (obj["key_callouts"] as? [Any]) ?? (obj["keyCallouts"] as? [Any]) {
                callouts = arr.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        }

        if body.isEmpty {
            body = trimmed
        }
        if subject.isEmpty {
            subject = fallbackSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if subject.isEmpty {
            subject = "\(format.title(localeCode: targetLanguage.rawValue)) — \(briefing.headline.prefix(48))"
        }
        if backTranslation.isEmpty {
            backTranslation = body
        }

        let guardReport = evaluateBriefingFactGuard(
            sourceBriefing: briefing,
            outputText: "\(subject)\n\(body)",
            handledIds: handledIds,
            scope: scope
        )

        return BriefingHandoverDraft(
            format: format, tone: tone, scope: scope, targetLanguage: targetLanguage,
            subject: subject, body: body, backTranslation: backTranslation,
            keyCallouts: Array(callouts.prefix(5)), factGuard: guardReport,
            generatedAtTs: nowTs, fromCache: false, isDemo: false
        )
    }

    // MARK: - Markdown Exporters

    public static func exportBilingualMarkdown(
        briefing: AiDailyBriefingResult,
        translation: BriefingBilingualTranslation,
        handledIds: Set<String>,
        localeCode: String
    ) -> String {
        let title = DailyBriefingAiBilingualL10n.format(
            "briefing.bilingual.md.title",
            localeCode: localeCode,
            translation.targetLanguage.nativeName
        )
        let origLabel = DailyBriefingAiBilingualL10n.string("briefing.bilingual.md.original", localeCode: localeCode)
        let transLabel = DailyBriefingAiBilingualL10n.string("briefing.bilingual.md.translated", localeCode: localeCode)
        let handledTag = DailyBriefingAiBilingualL10n.string("briefing.bilingual.md.handled", localeCode: localeCode)
        let openLabel = DailyBriefingAiBilingualL10n.string("briefing.bilingual.md.open", localeCode: localeCode)

        var lines: [String] = ["# \(title)", ""]
        lines.append("> **\(transLabel):** \(sanitizeSingleLine(translation.translatedHeadline))")
        lines.append("> **\(origLabel):** \(sanitizeSingleLine(translation.originalHeadline))")

        for section in translation.sections where !section.items.isEmpty {
            lines.append("")
            lines.append("## \(sanitizeSingleLine(section.translatedTitle)) / \(sanitizeSingleLine(section.originalTitle))")
            lines.append("")
            for item in section.items {
                let isHandled = handledIds.contains(item.messageId)
                let box = isHandled ? "[x]" : "[ ]"
                let suffix = isHandled ? " · _\(handledTag)_" : ""
                let deepLink = PlumeDeepLinkBuilder.messageURLString(id: item.messageId)
                lines.append("- \(box) **\(sanitizeSingleLine(item.senderName))** — \(sanitizeSingleLine(item.originalSubject))\(suffix) ([\(openLabel)](\(deepLink)))")
                lines.append("  - **\(transLabel):** \(sanitizeSingleLine(item.translatedSummary))")
                lines.append("  - **\(origLabel):** \(sanitizeSingleLine(item.originalSummary))")
            }
        }
        return lines.joined(separator: "\n")
    }

    public static func exportHandoverMarkdown(
        draft: BriefingHandoverDraft,
        localeCode: String
    ) -> String {
        var lines: [String] = [
            "### \(draft.subject)",
            "",
            draft.body,
        ]
        if !draft.keyCallouts.isEmpty {
            lines.append("")
            lines.append("**\(DailyBriefingAiBilingualL10n.string("briefing.bilingual.handover.callouts_title", localeCode: localeCode)):**")
            for bullet in draft.keyCallouts {
                lines.append("- \(bullet)")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Offline --demo Fixtures

    public static func demoBilingualTranslation(
        for briefing: AiDailyBriefingResult,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BriefingBilingualTranslation {
        let headline = demoHeadline(original: briefing.headline, targetLanguage: targetLanguage)
        let sections = briefing.sections.filter { !$0.items.isEmpty }.map { section in
            let transTitle = demoSectionTitle(kind: section.kind, original: section.title, targetLanguage: targetLanguage)
            let items = section.items.map { item in
                BriefingTranslatedItem(
                    id: item.id, messageId: item.messageId, senderName: item.senderName,
                    originalSubject: item.subject, originalSummary: item.summary,
                    translatedSummary: demoItemSummary(item: item, targetLanguage: targetLanguage), urgency: item.urgency
                )
            }
            return BriefingTranslatedSection(
                id: section.id, kind: section.kind, originalTitle: section.title,
                translatedTitle: transTitle, items: items
            )
        }
        let allTranslated = ([headline] + sections.flatMap { [$0.translatedTitle] + $0.items.map(\.translatedSummary) }).joined(separator: "\n")
        return BriefingBilingualTranslation(
            targetLanguage: targetLanguage, originalHeadline: briefing.headline, translatedHeadline: headline,
            sections: sections, factGuard: evaluateBriefingFactGuard(sourceBriefing: briefing, outputText: allTranslated),
            generatedAtTs: nowTs, fromCache: false, isDemo: true
        )
    }

    public static func demoHandoverDraft(
        for briefing: AiDailyBriefingResult,
        handledIds: Set<String>,
        format: BriefingHandoverFormat,
        tone: BriefingHandoverTone,
        scope: BriefingHandoverScope,
        targetLanguage: TranslationTargetLanguage,
        userGuidance: String,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BriefingHandoverDraft {
        let scoped = scopedItems(for: briefing, handledIds: handledIds, scope: scope)
        let openRows = scoped.filter { !$0.isHandled }
        let doneRows = scoped.filter(\.isHandled)
        let urgentCount = openRows.filter { $0.item.urgency == .high }.count

        let subject = demoHandoverSubject(format: format, targetLanguage: targetLanguage, openCount: openRows.count, urgentCount: urgentCount)
        let body = demoHandoverBody(format: format, tone: tone, targetLanguage: targetLanguage, openRows: openRows, doneRows: doneRows, userGuidance: userGuidance)
        let backTranslation = demoBackTranslation(format: format, uiLocale: localeCode, openRows: openRows, doneRows: doneRows, userGuidance: userGuidance)
        let callouts = demoCallouts(uiLocale: localeCode, openCount: openRows.count, doneCount: doneRows.count, urgentCount: urgentCount, targetLanguage: targetLanguage)
        let guardReport = evaluateBriefingFactGuard(sourceBriefing: briefing, outputText: "\(subject)\n\(body)", handledIds: handledIds, scope: scope)
        return BriefingHandoverDraft(
            format: format, tone: tone, scope: scope, targetLanguage: targetLanguage,
            subject: subject, body: body, backTranslation: backTranslation, keyCallouts: callouts,
            factGuard: guardReport, generatedAtTs: nowTs, fromCache: false, isDemo: true
        )
    }

    // MARK: - Private Helpers & Demo Localization

    private static let demoHeadlineMap: [TranslationTargetLanguage: String] = [
        .zhHans: "今日执行摘要：关键回复、账单与跟进事项已按优先级梳理",
        .en: "Executive Digest: Priority replies, billing items, and follow-ups consolidated",
        .ja: "本日のエグゼクティブ要約：至急返信・請求・フォローアップを整理",
        .ko: "오늘의 경영진 브리핑: 긴급 회신·청구·후속 조치 요약",
        .fr: "Synthèse exécutive : réponses prioritaires, factures et suivis consolidés",
        .de: "Executive Briefing: Prioritäre Antworten, Abrechnungen & Follow-ups",
        .es: "Resumen ejecutivo: respuestas prioritarias, facturas y seguimientos",
    ]

    private static let demoSectionTitleMap: [BriefingSectionKind: [TranslationTargetLanguage: String]] = [
        .urgentReplies: [
            .zhHans: "急需回复", .en: "Urgent Replies", .ja: "至急返信が必要",
            .ko: "긴급 회신 필요", .fr: "Réponses urgentes", .de: "Dringende Antworten", .es: "Respuestas urgentes",
        ],
        .billsAndDeliveries: [
            .zhHans: "账单与物流", .en: "Bills & Deliveries", .ja: "請求書と配送",
            .ko: "청구서 및 배송", .fr: "Factures et livraisons", .de: "Rechnungen & Lieferungen", .es: "Facturas y envíos",
        ],
        .followUps: [
            .zhHans: "待跟进提醒", .en: "Follow-ups", .ja: "フォローアップ",
            .ko: "후속 조치", .fr: "Suivis", .de: "Nachfassaktionen", .es: "Seguimientos",
        ],
        .highlights: [
            .zhHans: "精选摘要", .en: "Highlights", .ja: "ハイライト",
            .ko: "주요 하이라이트", .fr: "Points clés", .de: "Highlights", .es: "Destacados",
        ],
    ]

    private static func demoHeadline(original: String, targetLanguage: TranslationTargetLanguage) -> String {
        let tokens = extractMatches(pattern: #"\b\d+(?:\.\d+)?%?\b"#, in: original, caseInsensitive: false)
        let suffix = tokens.isEmpty ? "" : " (\(tokens.prefix(3).joined(separator: " / ")))"
        return (demoHeadlineMap[targetLanguage] ?? demoHeadlineMap[.en]!) + suffix
    }

    private static func demoSectionTitle(
        kind: BriefingSectionKind,
        original: String,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        demoSectionTitleMap[kind]?[targetLanguage] ?? original
    }

    private static func demoItemSummary(item: BriefingItem, targetLanguage: TranslationTargetLanguage) -> String {
        let base = sanitizeSingleLine(item.summary.isEmpty ? item.subject : item.summary)
        let sender = sanitizeSingleLine(item.senderName)
        return (targetLanguage == .zhHans || targetLanguage == .ja) ? "【\(sender)】\(base)" : "[\(sender)] \(base)"
    }

    private static func demoHandoverSubject(
        format: BriefingHandoverFormat,
        targetLanguage: TranslationTargetLanguage,
        openCount: Int,
        urgentCount: Int
    ) -> String {
        switch targetLanguage {
        case .zhHans: return "[\(format.title(localeCode: "zh-Hans"))] 今日邮件交接：待处理 \(openCount) 项（加急 \(urgentCount) 项）"
        case .en: return "[\(format.title(localeCode: "en"))] Inbox Handover: \(openCount) open (\(urgentCount) urgent)"
        case .ja: return "[チーム引き継ぎ] 本日の対応状況：未対応 \(openCount) 件（至急 \(urgentCount) 件）"
        case .ko: return "[팀 인수인계] 오늘의 메일 현황: 미처리 \(openCount)건 (긴급 \(urgentCount)건)"
        case .fr: return "[Passation d'équipe] Point boîte de réception : \(openCount) ouverts (\(urgentCount) urgents)"
        case .de: return "[Team-Übergabe] Posteingang-Status: \(openCount) offen (\(urgentCount) dringend)"
        case .es: return "[Relevo de equipo] Estado de bandeja: \(openCount) pendientes (\(urgentCount) urgentes)"
        }
    }

    private static func demoHandoverBody(
        format: BriefingHandoverFormat,
        tone: BriefingHandoverTone,
        targetLanguage: TranslationTargetLanguage,
        openRows: [(section: BriefingSection, item: BriefingItem, isHandled: Bool)],
        doneRows: [(section: BriefingSection, item: BriefingItem, isHandled: Bool)],
        userGuidance: String
    ) -> String {
        let templates: [TranslationTargetLanguage: (intro: String, open: String, done: String, closing: String)] = [
            .zhHans: (
                "团队成员好，以下为今日简报交接（\(format.title(localeCode: "zh-Hans")) · \(tone.title(localeCode: "zh-Hans"))）：",
                "待推进事项（\(openRows.count)）：",
                "已闭环事项（\(doneRows.count)）：",
                "如需原信上下文，请直接在 Plume Mail 中查看对应主题。感谢协作！"
            ),
            .ja: ("チームの皆様、本日の受信トレイ引き継ぎを共有します：", "未対応事項（\(openRows.count)件）：", "対応済み（\(doneRows.count)件）：", "詳細は Plume Mail の各スレッドをご確認ください。"),
            .ko: ("팀 여러분, 오늘의 받은편지함 인수인계 요약을 공유드립니다:", "진행 필요 (\(openRows.count)건):", "처리 완료 (\(doneRows.count)건):", "세부 스레드는 Plume Mail에서 확인 부탁드립니다."),
            .fr: ("Bonjour à l'équipe, voici la synthèse de passation du jour :", "Éléments ouverts (\(openRows.count)) :", "Traités (\(doneRows.count)) :", "Consultez les fils dans Plume Mail pour le détail."),
            .de: ("Hallo zusammen, hier ist die heutige Posteingangs-Übergabe:", "Offene Punkte (\(openRows.count)):", "Erledigt (\(doneRows.count)):", "Details finden Sie direkt in Plume Mail. Vielen Dank!"),
            .es: ("Hola equipo, comparto el relevo ejecutivo de hoy:", "Pendientes (\(openRows.count)):", "Completados (\(doneRows.count)):", "Pueden revisar el hilo completo en Plume Mail. ¡Gracias!"),
            .en: (
                "Hi team, here is today's briefing update (\(format.title(localeCode: "en")) · \(tone.title(localeCode: "en"))):",
                "Open / Pending Items (\(openRows.count)):",
                "Completed Today (\(doneRows.count)):",
                "Please reach out or open the referenced threads in Plume Mail if you need any context."
            ),
        ]
        let copy = templates[targetLanguage] ?? templates[.en]!

        var lines: [String] = [copy.intro, ""]
        let trimmedFocus = userGuidance.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedFocus.isEmpty {
            lines.append("Focus: \(trimmedFocus)")
            lines.append("")
        }
        lines.append(copy.open)
        if openRows.isEmpty {
            lines.append("- None")
        } else {
            for row in openRows.prefix(6) {
                let tag = row.item.urgency == .high ? "[URGENT] " : ""
                lines.append("- \(tag)\(row.item.senderName) — \(row.item.subject): \(row.item.summary)")
            }
        }
        if !doneRows.isEmpty {
            lines.append("")
            lines.append(copy.done)
            for row in doneRows.prefix(4) {
                lines.append("- [Done] \(row.item.senderName) — \(row.item.subject)")
            }
        }
        lines.append("")
        lines.append(copy.closing)
        return lines.joined(separator: "\n")
    }

    private static func demoBackTranslation(
        format: BriefingHandoverFormat,
        uiLocale: String,
        openRows: [(section: BriefingSection, item: BriefingItem, isHandled: Bool)],
        doneRows: [(section: BriefingSection, item: BriefingItem, isHandled: Bool)],
        userGuidance: String
    ) -> String {
        let isZh = uiLocale.lowercased().hasPrefix("zh")
        let focus = userGuidance.trimmingCharacters(in: .whitespacesAndNewlines)
        if isZh {
            var lines = [
                "【回译确认】该封\(format.title(localeCode: uiLocale))邮件向团队同步了 \(openRows.count) 项待推进事务与 \(doneRows.count) 项已处理记录。",
            ]
            if !focus.isEmpty {
                lines.append("重点提示：\(focus)")
            }
            for row in openRows.prefix(4) {
                lines.append("• \(row.item.senderName)：\(row.item.subject)（\(row.item.summary)）")
            }
            return lines.joined(separator: "\n")
        }
        var lines = [
            "[Back-Translation] This \(format.title(localeCode: uiLocale)) email briefs the team on \(openRows.count) open item(s) and \(doneRows.count) completed item(s).",
        ]
        if !focus.isEmpty {
            lines.append("Focus included: \(focus)")
        }
        for row in openRows.prefix(4) {
            lines.append("• \(row.item.senderName): \(row.item.subject) — \(row.item.summary)")
        }
        return lines.joined(separator: "\n")
    }

    private static func demoCallouts(
        uiLocale: String,
        openCount: Int,
        doneCount: Int,
        urgentCount: Int,
        targetLanguage: TranslationTargetLanguage
    ) -> [String] {
        let isZh = uiLocale.lowercased().hasPrefix("zh")
        if isZh {
            return [
                "待处理 \(openCount) 项（含 \(urgentCount) 项加急），已闭环 \(doneCount) 项",
                "已按目标语言 \(targetLanguage.nativeName) 调整商务敬语与结构",
                "所有金额、日期与发件人事实已通过 Fact Guard 校验",
            ]
        }
        return [
            "\(openCount) open item(s) (\(urgentCount) urgent), \(doneCount) already handled",
            "Formatted in \(targetLanguage.nativeName) with culturally calibrated register",
            "All dates, amounts, and sender details verified by Fact Guard",
        ]
    }

    private static func parseSegLines(from rawText: String, expectedCount: Int) -> [Int: String] {
        let pattern = #"(?m)^\s*(?:\[SEG\s*(\d+)\]|【SEG\s*(\d+)】|SEG\s*(\d+)\s*:)\s*:?[ \t]*"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [:] }
        let matches = regex.matches(in: rawText, options: [], range: NSRange(rawText.startIndex..<rawText.endIndex, in: rawText))
        var map: [Int: String] = [:]
        if !matches.isEmpty {
            for (idx, match) in matches.enumerated() {
                let segNum = (1...3).compactMap { group -> Int? in
                    let r = match.range(at: group)
                    guard r.location != NSNotFound, let sr = Range(r, in: rawText) else { return nil }
                    return Int(rawText[sr])
                }.first
                guard let segIndex = segNum, let matchRange = Range(match.range, in: rawText) else { continue }
                let start = matchRange.upperBound
                let end = (idx + 1 < matches.count ? Range(matches[idx + 1].range, in: rawText)?.lowerBound : nil) ?? rawText.endIndex
                let slice = String(rawText[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !slice.isEmpty { map[segIndex] = sanitizeSingleLine(slice) }
            }
            return map
        }
        let plain = rawText.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        for idx in 0..<min(expectedCount, plain.count) { map[idx] = plain[idx] }
        return map
    }

    private static func extractFirstJsonObject(from text: String) -> String? {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            if lines.count >= 3 { cleaned = lines.dropFirst().dropLast().joined(separator: "\n") }
        }
        guard let start = cleaned.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < cleaned.endIndex {
            let ch = cleaned[idx]
            if escaped { escaped = false }
            else if ch == "\\" && inString { escaped = true }
            else if ch == "\"" { inString.toggle() }
            else if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(cleaned[start...idx]) } }
            }
            idx = cleaned.index(after: idx)
        }
        return nil
    }

    private static func extractMatches(pattern: String, in text: String, caseInsensitive: Bool) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : []) else { return [] }
        return regex.matches(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
        }
    }

    private static func uniquedPreservingOrder(_ items: [String]) -> [String] {
        var seen: Set<String> = []
        return items.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    private static func normalizeForFactMatch(_ text: String) -> String {
        text.applyingTransform(.fullwidthToHalfwidth, reverse: false)?.lowercased() ?? text.lowercased()
    }

    private static func sanitizeSingleLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
