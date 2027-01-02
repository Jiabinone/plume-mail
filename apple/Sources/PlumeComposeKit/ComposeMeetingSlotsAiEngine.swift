import Foundation
import PlumeModels

/// Pure Swift engine for the AI Cross-Timezone Meeting Slot Strategist & Bilingual Proposal Studio:
/// deterministic cross-timezone fairness scoring, recipient language detection, FNV-1a SQLite KV
/// cache keying, Responses API prompt builder + resilient JSON parser, strict Time/Date/Timezone
/// Fact Guard, and rich `--demo` multilingual proposal generator.
public enum ComposeMeetingSlotsAiEngine: Sendable {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    // MARK: - Cross-Timezone Fairness Scorer

    /// Evaluates every candidate slot across `primaryTimeZone` and `secondaryTimeZone`
    /// (falling back to the first distinct `inferredRecipientTimeZones` if `secondaryTimeZone` is nil),
    /// returning ranked slots ordered by fairness score descending, then chronological start ascending.
    public static func rankSlots(
        slots: [MeetingCandidateSlot],
        primaryTimeZone: TimeZone = .current,
        secondaryTimeZone: TimeZone? = nil,
        inferredRecipientTimeZones: [TimeZone] = [],
        localeCode: String = "en"
    ) -> [RankedMeetingSlot] {
        let comparisonZones = resolveComparisonZones(primary: primaryTimeZone, secondary: secondaryTimeZone, inferred: inferredRecipientTimeZones)
        let primaryComparisonSecondary = comparisonZones.first

        let ranked = slots.map { slot -> RankedMeetingSlot in
            let primaryEval = evaluateLocalComfort(for: slot.start, end: slot.end, in: primaryTimeZone)
            let primaryTzAbbr = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: primaryTimeZone, at: slot.start)
            let primaryFormatted = formatSlotLine(slot: slot, timeZone: primaryTimeZone, localeCode: localeCode)
            let secTzAbbr = primaryComparisonSecondary.map { ComposeMeetingTimesEngine.shortTimeZoneLabel(for: $0, at: slot.start) }
            let secFormatted = primaryComparisonSecondary.map { formatSlotLine(slot: slot, timeZone: $0, localeCode: localeCode) }

            let remoteEvals = comparisonZones.map { evaluateLocalComfort(for: slot.start, end: slot.end, in: $0) }
            let combinedScore: Int
            if let minRemote = remoteEvals.min(by: { $0.score < $1.score }) {
                let avgRemote = Double(remoteEvals.reduce(0) { $0 + $1.score }) / Double(remoteEvals.count)
                combinedScore = Int((0.35 * Double(primaryEval.score) + 0.65 * (0.70 * Double(minRemote.score) + 0.30 * avgRemote)).rounded())
            } else {
                combinedScore = primaryEval.score
            }

            let clampedScore = min(max(combinedScore, 0), 100)
            let anyWeekend = primaryEval.isWeekend || remoteEvals.contains(where: \.isWeekend)
            let grade: MeetingSlotFairnessGrade = switch clampedScore {
            case 85...100 where !anyWeekend: .goldenOverlap
            case 65...100: .balanced
            case 40..<65: .stretchForRemote
            default: .offHours
            }

            let primaryClock = "\(ComposeMeetingTimesEngine.formatTimeRange(slot, timeZone: primaryTimeZone)) \(primaryTzAbbr)"
            let secondaryClock = primaryComparisonSecondary.map {
                "\(ComposeMeetingTimesEngine.formatTimeRange(slot, timeZone: $0)) \(ComposeMeetingTimesEngine.shortTimeZoneLabel(for: $0, at: slot.start))"
            }
            let tradeOff = buildTradeOffNote(
                grade: grade, anyWeekend: anyWeekend, primaryTouchesLunch: primaryEval.touchesLunch,
                remoteEval: remoteEvals.min(by: { $0.score < $1.score }),
                primaryClock: primaryClock, secondaryClock: secondaryClock, localeCode: localeCode
            )

            return RankedMeetingSlot(
                slotId: slot.id, startDate: slot.start, endDate: slot.end,
                primaryFormatted: primaryFormatted, secondaryFormatted: secFormatted,
                primaryTimeZoneLabel: primaryTzAbbr, secondaryTimeZoneLabel: secTzAbbr,
                fairnessScore: clampedScore, grade: grade, tradeOffNoteBilingual: tradeOff
            )
        }

        return ranked.sorted { $0.fairnessScore == $1.fairnessScore ? ($0.startDate < $1.startDate) : ($0.fairnessScore > $1.fairnessScore) }
    }

    /// Selects up to `maxCount` highest-fairness slots while encouraging distinct days first.
    public static func pickGoldenSlots(
        from rankedSlots: [RankedMeetingSlot],
        maxCount: Int = 3,
        primaryTimeZone: TimeZone = .current
    ) -> [RankedMeetingSlot] {
        guard maxCount > 0, !rankedSlots.isEmpty else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = primaryTimeZone

        var picked: [RankedMeetingSlot] = []
        var usedDays = Set<Date>()
        var usedIds = Set<String>()

        for slot in rankedSlots where picked.count < maxCount {
            let day = cal.startOfDay(for: slot.startDate)
            if usedDays.insert(day).inserted {
                picked.append(slot)
                usedIds.insert(slot.slotId)
            }
        }
        for slot in rankedSlots where picked.count < maxCount && !usedIds.contains(slot.slotId) {
            picked.append(slot)
            usedIds.insert(slot.slotId)
        }
        return picked.sorted { $0.startDate < $1.startDate }
    }

    public static func inferRecipientTimeZones(
        to: String, cc: String, bcc: String,
        overrides: [String: RecipientTimezoneOverride], localTimeZone: TimeZone = .current
    ) -> [TimeZone] {
        let eval = RecipientTimezoneEngine.evaluate(to: to, cc: cc, bcc: bcc, overrides: overrides, localTimeZone: localTimeZone)
        var seen = Set<String>([localTimeZone.identifier])
        return eval.entries.compactMap { entry in
            seen.insert(entry.timeZone.identifier).inserted ? entry.timeZone : nil
        }
    }

    // MARK: - Recipient Language Auto-Detection

    public static func inferTargetLanguage(
        to: String, cc: String, subject: String, body: String, replyContext: String?,
        uiLocaleCode: String, suggestedLanguage: TranslationTargetLanguage? = nil
    ) -> TranslationTargetLanguage {
        if let suggestedLanguage { return suggestedLanguage }

        let recipientField = "\(to) \(cc)".lowercased()
        let tldRules: [(String, TranslationTargetLanguage)] = [
            (".co.jp", .ja), (".jp", .ja), (".co.kr", .ko), (".kr", .ko),
            (".de", .de), (".at", .de), (".fr", .fr), (".es", .es), (".mx", .es),
            (".cn", .zhHans), (".hk", .zhHans), (".tw", .zhHans),
        ]
        if let match = tldRules.first(where: { recipientField.contains($0.0) }) { return match.1 }

        let combined = [replyContext ?? "", subject, body]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combined) {
            return TranslationTargetLanguage.from(code: detected)
        }
        return .en
    }

    // MARK: - Cache Key & Envelope

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x00000100000001b3 }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        slots: [MeetingCandidateSlot], primaryTimeZone: TimeZone, secondaryTimeZone: TimeZone?,
        targetLanguage: TranslationTargetLanguage, register: MeetingProposalRegister,
        layout: MeetingProposalLayout, glossaryFingerprint: String, uiLocale: String
    ) -> String {
        let slotIds = slots.sorted { $0.start < $1.start }.map(\.id).joined(separator: ",")
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [slotIds, primaryTimeZone.identifier, secondaryTimeZone?.identifier ?? "none", targetLanguage.rawValue, register.rawValue, layout.rawValue, glossaryFingerprint, normUi].joined(separator: "\u{0000}")
        return "meeting_slots_ai_v1:\(fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ result: MeetingSlotsAiProposalResult) -> String? {
        guard result.usedLiveAi else { return nil }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(MeetingSlotsAiCacheEnvelope(payload: result)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> MeetingSlotsAiProposalResult? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(MeetingSlotsAiCacheEnvelope<MeetingSlotsAiProposalResult>.self, from: data),
              !envelope.isExpired(now: now) else { return nil }
        return envelope.payload
    }

    // MARK: - Prompt Builder & Resilient Parser

    public static func buildProposalPrompt(
        rankedSlots: [RankedMeetingSlot],
        primaryTimeZone: TimeZone,
        secondaryTimeZone: TimeZone?,
        targetLanguage: TranslationTargetLanguage,
        register: MeetingProposalRegister,
        layout: MeetingProposalLayout,
        composeSubject: String,
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let uiLangName = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let slotAnchors = rankedSlots.enumerated().map { idx, slot in
            let secPart = slot.secondaryFormatted.map { " | Remote: \($0)" } ?? ""
            return "\(idx + 1). Local: \(slot.primaryFormatted)\(secPart) [Fairness \(slot.fairnessScore)/100 \(slot.grade.rawValue)]"
        }.joined(separator: "\n")

        let glossaryRules = glossaryEntries
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(20)
            .map { entry in
                entry.effectivePreserveOriginal
                    ? "- Preserve \"\(entry.source)\" verbatim"
                    : "- Translate \"\(entry.source)\" as \"\(entry.target)\""
            }
            .joined(separator: "\n")

        let layoutRule: String = switch layout {
        case .targetLanguageOnly:
            "Format \"formatted_proposal_block\" as clean bullet points strictly in \(targetLanguage.nativeName)."
        case .bilingualParallel:
            "Format \"formatted_proposal_block\" with each slot pairing \(targetLanguage.nativeName) and \(uiLangName) cleanly on parallel/grouped lines."
        case .markdownTable:
            "Format \"formatted_proposal_block\" as a clean Markdown table with columns for Date/Option, Local Time, and Remote Time (when secondary timezone exists)."
        }

        let secTzName = secondaryTimeZone.map { ComposeMeetingTimesEngine.shortTimeZoneLabel(for: $0, at: rankedSlots.first?.startDate ?? Date()) } ?? "none"
        let primaryTzName = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: primaryTimeZone, at: rankedSlots.first?.startDate ?? Date())

        return """
        You are an executive cross-timezone meeting strategist. Craft a ready-to-insert meeting availability proposal.
        Return ONLY one valid JSON object inside translated_body (no markdown fences or extra commentary).

        Target language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Cultural register: \(register.rawValue) — \(register.promptGuidance)
        Layout mode: \(layout.rawValue) — \(layoutRule)
        Back-translation & etiquette tip language: \(uiLangName)
        Subject context: \(composeSubject.isEmpty ? "(Meeting scheduling)" : composeSubject)

        CRITICAL TIMESTAMP ACCURACY RULES:
        - Never alter any date day number, 24h clock time (HH:mm), AM/PM, or timezone abbreviation (\(primaryTzName)\(secTzName == "none" ? "" : ", \(secTzName)")).
        - Include every anchored slot below verbatim in "formatted_proposal_block".
        \(glossaryRules.isEmpty ? "" : "\nActive Glossary Rules:\n\(glossaryRules)")

        Anchored Canonical Slots:
        \(slotAnchors)

        Required JSON Schema:
        {
          "intro_line": "1 polite opening sentence in target language",
          "formatted_proposal_block": "bullet list or markdown table containing all anchored slots",
          "closing_line": "1 polite closing sentence inviting confirmation or alternative times",
          "back_translation_text": "faithful translation of the full proposal into \(uiLangName)",
          "etiquette_tip": "1 concise cultural etiquette micro-tip in \(uiLangName)"
        }
        """
    }

    private struct RawProposalPayload: Decodable {
        let intro_line: String?
        let formatted_proposal_block: String?
        let closing_line: String?
        let back_translation_text: String?
        let etiquette_tip: String?
        let translated_body: String?
    }

    public static func parseAiProposalResponse(
        rawText: String,
        rankedSlots: [RankedMeetingSlot],
        primaryTimeZone: TimeZone,
        secondaryTimeZone: TimeZone?,
        targetLanguage: TranslationTargetLanguage,
        register: MeetingProposalRegister,
        layout: MeetingProposalLayout,
        uiLocaleCode: String,
        glossaryCount: Int,
        usedLiveAi: Bool
    ) -> MeetingSlotsAiProposalResult {
        let fallback = buildDemoOrLocalProposal(
            rankedSlots: rankedSlots, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone,
            targetLanguage: targetLanguage, register: register, layout: layout,
            uiLocaleCode: uiLocaleCode, glossaryCount: glossaryCount, isDemo: false
        )

        if let jsonString = unwrapJsonObject(from: rawText),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawProposalPayload.self, from: data) {
            let resolvedPayload: RawProposalPayload = if let nested = decoded.translated_body,
               let nestedJson = unwrapJsonObject(from: nested),
               let nestedData = nestedJson.data(using: .utf8),
               let inner = try? JSONDecoder().decode(RawProposalPayload.self, from: nestedData) {
                inner
            } else {
                decoded
            }
            return finalizeParsed(
                resolvedPayload, fallback: fallback, rankedSlots: rankedSlots,
                primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone,
                targetLanguage: targetLanguage, register: register, layout: layout,
                glossaryCount: glossaryCount, usedLiveAi: usedLiveAi
            )
        }

        let stripped = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        if !stripped.isEmpty {
            let guardReport = verifyFactGuard(proposalText: stripped, selectedSlots: rankedSlots, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone)
            if guardReport.isClean {
                return MeetingSlotsAiProposalResult(
                    targetLanguage: targetLanguage, register: register, layout: layout, rankedSlots: rankedSlots,
                    introLine: "", formattedProposalBlock: stripped, closingLine: "", fullInsertableText: stripped,
                    backTranslationText: fallback.backTranslationText, etiquetteTipBilingual: fallback.etiquetteTipBilingual,
                    factGuard: guardReport, appliedGlossaryCount: glossaryCount, usedLiveAi: usedLiveAi, isDemo: false
                )
            }
        }
        return fallback
    }

    // MARK: - Strict Time/Date/Timezone Fact Guard

    /// Verifies that every selected slot's numeric day, clock start/end time (24h or matching AM/PM 12h),
    /// and timezone abbreviations are faithfully preserved inside `proposalText`.
    public static func verifyFactGuard(
        proposalText: String,
        selectedSlots: [RankedMeetingSlot],
        primaryTimeZone: TimeZone,
        secondaryTimeZone: TimeZone?
    ) -> MeetingSlotsFactGuardReport {
        guard !selectedSlots.isEmpty else {
            return MeetingSlotsFactGuardReport(expectedTokens: [], matchedCount: 0, missingTokens: [], isClean: true)
        }

        let normalizedText = normalizeForFactComparison(proposalText)
        var expectedTokens: [String] = []
        var missingTokens: [String] = []
        var matchedCount = 0

        let effectiveSecondary: TimeZone? = {
            guard let sec = secondaryTimeZone, sec != primaryTimeZone else { return nil }
            return sec
        }()

        func checkToken(_ label: String, candidates: [String]) {
            expectedTokens.append(label)
            if candidates.contains(where: { normalizedText.contains(normalizeForFactComparison($0)) }) {
                matchedCount += 1
            } else {
                missingTokens.append(label)
            }
        }

        for slot in selectedSlots {
            let pStart24 = ComposeMeetingTimesEngine.formatTimeRange(slot.candidateSlot, timeZone: primaryTimeZone)
                .components(separatedBy: "–").first ?? ""
            let pEnd24 = ComposeMeetingTimesEngine.formatTimeRange(slot.candidateSlot, timeZone: primaryTimeZone)
                .components(separatedBy: "–").last ?? ""
            let pDay = dayNumberString(slot.startDate, in: primaryTimeZone)
            let pTz = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: primaryTimeZone, at: slot.startDate)

            checkToken("\(pDay) (\(pTz))", candidates: dayCandidates(slot.startDate, in: primaryTimeZone))
            checkToken(pStart24, candidates: clockCandidates(date: slot.startDate, in: primaryTimeZone))
            checkToken(pEnd24, candidates: clockCandidates(date: slot.endDate, in: primaryTimeZone))
            checkToken(pTz, candidates: timeZoneCandidates(primaryTimeZone, at: slot.startDate))

            if let secTz = effectiveSecondary {
                let sRange = ComposeMeetingTimesEngine.formatTimeRange(slot.candidateSlot, timeZone: secTz)
                let sStart24 = sRange.components(separatedBy: "–").first ?? ""
                let sEnd24 = sRange.components(separatedBy: "–").last ?? ""
                let sDay = dayNumberString(slot.startDate, in: secTz)
                let sTz = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: secTz, at: slot.startDate)

                if sDay != pDay {
                    checkToken("\(sDay) (\(sTz))", candidates: dayCandidates(slot.startDate, in: secTz))
                }
                checkToken("\(sStart24) \(sTz)", candidates: clockCandidates(date: slot.startDate, in: secTz))
                checkToken("\(sEnd24) \(sTz)", candidates: clockCandidates(date: slot.endDate, in: secTz))
                checkToken(sTz, candidates: timeZoneCandidates(secTz, at: slot.startDate))
            }
        }

        return MeetingSlotsFactGuardReport(
            expectedTokens: expectedTokens,
            matchedCount: matchedCount,
            missingTokens: missingTokens,
            isClean: missingTokens.isEmpty
        )
    }

    // MARK: - Rich Demo & Local Deterministic Proposal Generator

    public static func buildDemoOrLocalProposal(
        rankedSlots: [RankedMeetingSlot], primaryTimeZone: TimeZone, secondaryTimeZone: TimeZone?,
        targetLanguage: TranslationTargetLanguage, register: MeetingProposalRegister,
        layout: MeetingProposalLayout, uiLocaleCode: String, glossaryCount: Int, isDemo: Bool
    ) -> MeetingSlotsAiProposalResult {
        let ordered = rankedSlots.sorted { $0.startDate < $1.startDate }
        let (intro, closing) = localizedFraming(targetLanguage: targetLanguage, register: register)
        let block = buildDeterministicSlotBlock(
            rankedSlots: ordered, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone,
            targetLanguage: targetLanguage, layout: layout, uiLocaleCode: uiLocaleCode
        )

        let fullText: String
        if ordered.isEmpty {
            fullText = ""
        } else if layout == .bilingualParallel, targetLanguage != TranslationTargetLanguage.from(code: uiLocaleCode) {
            let uiFrame = localizedFraming(targetLanguage: TranslationTargetLanguage.from(code: uiLocaleCode), register: register)
            fullText = "\(intro)\n\(uiFrame.intro)\n\n\(block)\n\n\(closing)\n\(uiFrame.closing)"
        } else {
            fullText = "\(intro)\n\n\(block)\n\n\(closing)"
        }

        let backTranslation = buildBackTranslationSummary(
            rankedSlots: ordered, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone,
            targetLanguage: targetLanguage, register: register, uiLocaleCode: uiLocaleCode
        )
        let tip = culturalEtiquetteTip(targetLanguage: targetLanguage, register: register, uiLocaleCode: uiLocaleCode)
        let factGuard = verifyFactGuard(
            proposalText: fullText, selectedSlots: ordered, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone
        )

        return MeetingSlotsAiProposalResult(
            targetLanguage: targetLanguage, register: register, layout: layout, rankedSlots: ordered,
            introLine: intro, formattedProposalBlock: block, closingLine: closing, fullInsertableText: fullText,
            backTranslationText: backTranslation, etiquetteTipBilingual: tip, factGuard: factGuard,
            appliedGlossaryCount: glossaryCount, usedLiveAi: false, isDemo: isDemo, fromCache: false
        )
    }

    // MARK: - Private Scoring & Formatting Helpers

    private struct LocalComfortEval {
        let score: Int
        let touchesLunch: Bool
        let isWeekend: Bool
    }

    private static func evaluateLocalComfort(for start: Date, end: Date, in timeZone: TimeZone) -> LocalComfortEval {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.weekday, .hour, .minute], from: start)
        let weekday = comps.weekday ?? 2
        let isWeekend = (weekday == 1 || weekday == 7)
        let startMins = (comps.hour ?? 9) * 60 + (comps.minute ?? 0)
        let endComps = cal.dateComponents([.hour, .minute], from: end)
        let endMins = (endComps.hour ?? 10) * 60 + (endComps.minute ?? 0)

        let touchesLunch = startMins < 13 * 60 && endMins > 12 * 60

        var baseScore: Int
        switch startMins {
        case 570...690, 810...1020: // 09:30-11:30, 13:30-17:00
            baseScore = 96
        case 540..<570, 690..<810, 1020...1080: // 09:00-09:30, 11:30-13:30, 17:00-18:00
            baseScore = touchesLunch ? 82 : 90
        case 450..<540, 1081...1230: // 07:30-09:00, 18:01-20:30
            baseScore = 58
        case 390..<450, 1231...1320: // 06:30-07:30, 20:31-22:00
            baseScore = 34
        default: // 22:01-06:29
            baseScore = 12
        }

        if isWeekend {
            baseScore = max(0, baseScore - 22)
        }
        return LocalComfortEval(score: baseScore, touchesLunch: touchesLunch, isWeekend: isWeekend)
    }

    private static func resolveComparisonZones(
        primary: TimeZone,
        secondary: TimeZone?,
        inferred: [TimeZone]
    ) -> [TimeZone] {
        var zones: [TimeZone] = []
        var seen = Set<String>([primary.identifier])
        if let sec = secondary, seen.insert(sec.identifier).inserted {
            zones.append(sec)
        }
        for tz in inferred where seen.insert(tz.identifier).inserted {
            zones.append(tz)
        }
        return zones
    }

    private static func buildTradeOffNote(
        grade: MeetingSlotFairnessGrade,
        anyWeekend: Bool,
        primaryTouchesLunch: Bool,
        remoteEval: LocalComfortEval?,
        primaryClock: String,
        secondaryClock: String?,
        localeCode: String
    ) -> String {
        if anyWeekend {
            return ComposeMeetingSlotsAiL10n.string("meeting_slots_ai.tradeoff.weekend", localeCode: localeCode)
        }
        switch grade {
        case .goldenOverlap:
            if let sec = secondaryClock {
                return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.golden_dual", localeCode: localeCode, primaryClock, sec)
            }
            return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.golden_single", localeCode: localeCode, primaryClock)
        case .balanced:
            if primaryTouchesLunch || (remoteEval?.touchesLunch == true) {
                return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.balanced_lunch", localeCode: localeCode, secondaryClock ?? primaryClock)
            }
            if let sec = secondaryClock {
                return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.balanced_dual", localeCode: localeCode, primaryClock, sec)
            }
            return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.golden_single", localeCode: localeCode, primaryClock)
        case .stretchForRemote:
            if let sec = secondaryClock, (remoteEval?.score ?? 100) < 70 {
                return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.stretch_remote", localeCode: localeCode, sec)
            }
            return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.stretch_local", localeCode: localeCode, primaryClock)
        case .offHours:
            return ComposeMeetingSlotsAiL10n.format("meeting_slots_ai.tradeoff.off_hours_remote", localeCode: localeCode, secondaryClock ?? primaryClock)
        }
    }

    private static func formatSlotLine(slot: MeetingCandidateSlot, timeZone: TimeZone, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let day = ComposeMeetingTimesEngine.formatDayLabel(slot.start, timeZone: timeZone, isZh: isZh)
        let range = ComposeMeetingTimesEngine.formatTimeRange(slot, timeZone: timeZone)
        let abbr = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: timeZone, at: slot.start)
        return "\(day) · \(range) \(abbr)"
    }

    private static func formatSlotForLanguage(slot: RankedMeetingSlot, timeZone: TimeZone, language: TranslationTargetLanguage) -> String {
        let (localeId, format): (String, String) = switch language {
        case .zhHans: ("zh_Hans", "M月d日 (EEE)")
        case .ja: ("ja_JP", "M月d日 (EEE)")
        case .ko: ("ko_KR", "M월 d일 (EEE)")
        case .de: ("de_DE", "EEE d MMM")
        case .fr: ("fr_FR", "EEE d MMM")
        case .es: ("es_ES", "EEE d MMM")
        case .en: ("en_US_POSIX", "EEE, MMM d")
        }
        let day = PlumeDateFormatterPool.shared.string(from: slot.startDate, dateFormat: format, locale: Locale(identifier: localeId), timeZone: timeZone)
        let range = ComposeMeetingTimesEngine.formatTimeRange(slot.candidateSlot, timeZone: timeZone)
        let abbr = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: timeZone, at: slot.startDate)
        return "\(day) \(range) \(abbr)"
    }

    private static func buildDeterministicSlotBlock(
        rankedSlots: [RankedMeetingSlot],
        primaryTimeZone: TimeZone,
        secondaryTimeZone: TimeZone?,
        targetLanguage: TranslationTargetLanguage,
        layout: MeetingProposalLayout,
        uiLocaleCode: String
    ) -> String {
        let effectiveSec: TimeZone? = (secondaryTimeZone != nil && secondaryTimeZone != primaryTimeZone) ? secondaryTimeZone : nil
        let uiTarget = TranslationTargetLanguage.from(code: uiLocaleCode)

        if layout == .markdownTable {
            let colOpt = targetLanguage == .zhHans ? "备选方案" : "Option"
            let refDate = rankedSlots.first?.startDate ?? Date()
            let colLocal = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: primaryTimeZone, at: refDate)
            if let sec = effectiveSec {
                let colSec = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: sec, at: refDate)
                let header = ["| \(colOpt) | \(colLocal) | \(colSec) |", "| :--- | :--- | :--- |"]
                let body = rankedSlots.enumerated().map { idx, slot in
                    "| #\(idx + 1) | \(formatSlotForLanguage(slot: slot, timeZone: primaryTimeZone, language: targetLanguage)) | \(formatSlotForLanguage(slot: slot, timeZone: sec, language: targetLanguage)) |"
                }
                return (header + body).joined(separator: "\n")
            }
            let header = ["| \(colOpt) | \(colLocal) |", "| :--- | :--- |"]
            let body = rankedSlots.enumerated().map { idx, slot in
                "| #\(idx + 1) | \(formatSlotForLanguage(slot: slot, timeZone: primaryTimeZone, language: targetLanguage)) |"
            }
            return (header + body).joined(separator: "\n")
        }

        return rankedSlots.map { slot in
            let primaryPart = formatSlotForLanguage(slot: slot, timeZone: primaryTimeZone, language: targetLanguage)
            let secondaryPart = effectiveSec.map { formatSlotForLanguage(slot: slot, timeZone: $0, language: targetLanguage) }
            let targetLine = secondaryPart.map { "• \(primaryPart) (\($0))" } ?? "• \(primaryPart)"
            guard layout == .bilingualParallel, targetLanguage != uiTarget else { return targetLine }
            let uiPrimary = formatSlotForLanguage(slot: slot, timeZone: primaryTimeZone, language: uiTarget)
            let uiSec = effectiveSec.map { formatSlotForLanguage(slot: slot, timeZone: $0, language: uiTarget) }
            return "\(targetLine)\n  ↳ \(uiSec.map { "\(uiPrimary) (\($0))" } ?? uiPrimary)"
        }.joined(separator: "\n")
    }

    private static func localizedFraming(targetLanguage: TranslationTargetLanguage, register: MeetingProposalRegister) -> (intro: String, closing: String) {
        switch (targetLanguage, register) {
        case (.en, .executiveConcise): return ("Could we align on one of the following slots?", "Happy to send the calendar invite once confirmed.")
        case (.en, .warmCollaborative): return ("I'd love to find a time that works comfortably for both of our schedules — here are a few options:", "If none of these fit smoothly, please feel free to share a couple of times that work better for you!")
        case (.en, .formalDiplomatic): return ("I would be grateful if you could let me know which of the following meeting windows suits your schedule best:", "Should none of these windows be convenient, I would be happy to accommodate an alternative at your earliest convenience.")
        case (.zhHans, .executiveConcise): return ("以下是我近期方便安排会议的时段，请确认最适合您的时间：", "确认后我将立即发送日历邀请。")
        case (.zhHans, .warmCollaborative): return ("为了照顾双方时区，我挑了几个比较舒适的沟通窗口供您参考：", "如果以上时间都不太顺手，也欢迎随时发我几个您方便的时间窗口！")
        case (.zhHans, .formalDiplomatic): return ("谨此附上以下几组建议会议时段，敬请您查阅并告知最方便的时间：", "如上述时段均不便安排，烦请不吝告知您的备选时间，我将尽快协调。")
        case (.ja, .executiveConcise): return ("下記の日時よりご都合の良いお時間をご教示いただけますでしょうか。", "確定次第、カレンダー招待をお送りいたします。")
        case (.ja, .warmCollaborative): return ("双方のタイムゾーンを考慮し、以下の候補日時をご提案いたします。ご都合に合うものはございますでしょうか。", "もしご都合が合わない場合は、別のご希望日時をお気軽にお知らせください。")
        case (.ja, .formalDiplomatic): return ("お忙しいところ恐れ入りますが、下記候補日時の中よりご都合のよろしい時間帯をお選びいただけますと幸いです。", "万一ご都合がつかない場合は、誠に恐縮ですがご希望の日時をご教示くださいますようお願い申し上げます。")
        case (.de, .executiveConcise): return ("Bitte teilen Sie mir mit, welches der folgenden Zeitfenster für Sie passt:", "Nach Ihrer Bestätigung sende ich Ihnen umgehend die Kalendereinladung.")
        case (.de, .warmCollaborative): return ("Damit es für beide Zeitzonen angenehm passt, schlage ich folgende Termine vor:", "Falls keiner dieser Termine passt, schicken Sie mir gern ein paar Gegenvorschläge.")
        case (.de, .formalDiplomatic): return ("Ich möchte Ihnen höflich folgende Terminvorschläge unterbreiten und freue mich auf Ihre Rückmeldung:", "Sollte keiner der genannten Termine passend sein, richte ich mich selbstverständlich gern nach Ihren Alternativvorschlägen.")
        case (.fr, .executiveConcise): return ("Pourriez-vous m'indiquer lequel de ces créneaux vous convient ?", "Je vous enverrai l'invitation calendrier dès votre confirmation.")
        case (.fr, .warmCollaborative): return ("Afin de trouver un horaire confortable pour nos deux fuseaux, voici quelques propositions :", "Si aucun créneau ne convient, n'hésitez pas à me proposer d'autres disponibilités.")
        case (.fr, .formalDiplomatic): return ("Je me permets de vous soumettre les créneaux suivants, en vous remerciant par avance de votre retour :", "Dans le cas où aucun de ces horaires ne conviendrait, je reste à votre entière disposition pour convenir d'un autre créneau.")
        case (.es, .executiveConcise): return ("¿Podría confirmarme cuál de los siguientes horarios le viene mejor?", "En cuanto lo confirme, le enviaré la invitación de calendario.")
        case (.es, .warmCollaborative): return ("Para adaptarnos a ambos husos horarios, le comparto estas opciones de reunión:", "Si ninguno de estos horarios le encaja, por favor compártame otras opciones que le funcionen.")
        case (.es, .formalDiplomatic): return ("Le agradecería mucho que me indicara cuál de las siguientes franjas horarias resulta más conveniente para usted:", "En caso de que ninguna opción sea conveniente, quedaré a su disposición para ajustarme a otro horario.")
        case (.ko, .executiveConcise): return ("아래 일정 중 가능하신 시간대를 회신해 주시기 바랍니다.", "확정해 주시면 바로 캘린더 초대를 보내드리겠습니다.")
        case (.ko, .warmCollaborative): return ("양측 시차를 고려하여 편하신 미팅 후보 시간을 몇 가지 제안드립니다.", "혹시 맞는 시간이 없다면 편하신 다른 일정을 자유롭게 알려주세요.")
        case (.ko, .formalDiplomatic): return ("바쁘신 와중에 죄송합니다만, 아래 후보 일정 중 편하신 시간대를 알려주시면 감사하겠습니다.", "위 일정이 모두 어려우실 경우, 편하신 대체 일정을 말씀해 주시면 맞춰서 조율하겠습니다.")
        }
    }

    private static func localizedIntro(targetLanguage: TranslationTargetLanguage, register: MeetingProposalRegister) -> String {
        localizedFraming(targetLanguage: targetLanguage, register: register).intro
    }

    private static func localizedClosing(targetLanguage: TranslationTargetLanguage, register: MeetingProposalRegister) -> String {
        localizedFraming(targetLanguage: targetLanguage, register: register).closing
    }

    private static func buildBackTranslationSummary(
        rankedSlots: [RankedMeetingSlot],
        primaryTimeZone: TimeZone,
        secondaryTimeZone: TimeZone?,
        targetLanguage: TranslationTargetLanguage,
        register: MeetingProposalRegister,
        uiLocaleCode: String
    ) -> String {
        let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let uiLang = TranslationTargetLanguage.from(code: uiLocaleCode)
        let uiIntro = localizedIntro(targetLanguage: uiLang, register: register)
        let uiClosing = localizedClosing(targetLanguage: uiLang, register: register)
        let slotList = rankedSlots.map { slot in
            let p = formatSlotForLanguage(slot: slot, timeZone: primaryTimeZone, language: uiLang)
            if let sec = secondaryTimeZone, sec != primaryTimeZone {
                let s = formatSlotForLanguage(slot: slot, timeZone: sec, language: uiLang)
                return "• \(p) (\(s))"
            }
            return "• \(p)"
        }.joined(separator: "\n")

        let header = isZh
            ? "【回译核验 · 目标语：\(targetLanguage.nativeName)（\(register.localizedLabel(localeCode: uiLocaleCode))）】"
            : "[Back-Translation Check · \(targetLanguage.nativeName) (\(register.localizedLabel(localeCode: uiLocaleCode)))]"
        return "\(header)\n\(uiIntro)\n\(slotList)\n\(uiClosing)"
    }

    private static func culturalEtiquetteTip(
        targetLanguage: TranslationTargetLanguage,
        register: MeetingProposalRegister,
        uiLocaleCode: String
    ) -> String {
        let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
        switch targetLanguage {
        case .ja:
            return isZh ? "日式商务礼仪：使用敬语与缓冲词（恐れ入りますが），并同时标明 JST 与己方时区可减少对方二次换算。" : "Japanese etiquette: Cushion phrasing (恐れ入りますが) and explicit JST dual-times reduce friction for Tokyo recipients."
        case .de:
            return isZh ? "德式商务礼仪：保持礼貌称谓（Sie）与清晰时间段，避免模糊寒暄，明确确认即发日历邀请。" : "German etiquette: Use polite 'Sie' with crisp time windows and a clear next-step confirmation."
        case .fr:
            return isZh ? "法式商务礼仪：使用敬称 Vous 与得体开场白，在表达日程灵活度时保留充足礼貌缓冲。" : "French etiquette: Use formal 'Vous' with courteous framing before presenting your 24h time slots."
        case .ko:
            return isZh ? "韩式商务礼仪：采用敬语体（-습니다/요）并先表示对双方时差的体谅，能显著提升回复速度。" : "Korean etiquette: Honorific endings (-습니다/요) paired with explicit timezone courtesy build prompt rapport."
        case .es:
            return isZh ? "西语商务礼仪：采用礼貌您称（Usted）并明确标注 24 小时制及双时区缩写，避免跨洲误解。" : "Spanish etiquette: Polite 'Usted' with explicit 24h clocks and timezone codes prevents cross-region ambiguity."
        case .zhHans:
            return isZh ? "中文商务沟通：用「双方时区并列 + 备选编号」可让多方收件人一眼选出最优时段。" : "Chinese business etiquette: Listing paired timezones with clear option bullets helps busy teams confirm in one reply."
        case .en:
            let regNote = register == .executiveConcise ? (isZh ? "高管精炼风格" : "Executive BLUF") : (isZh ? "协作礼貌风格" : "Collaborative tone")
            return isZh ? "英文商务沟通（\(regNote)）：明确列出对方本地时间与时区缩写，可避免 AM/PM 或跨日混淆。" : "English etiquette (\(regNote)): Showing the recipient's local clock and timezone abbreviation avoids AM/PM and date-line confusion."
        }
    }

    // MARK: - Fact Guard & JSON Helpers

    private static func dayNumberString(_ date: Date, in timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        return String(cal.component(.day, from: date))
    }

    private static func dayCandidates(_ date: Date, in timeZone: TimeZone) -> [String] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let day = cal.component(.day, from: date)
        return ["\(day)", String(format: "%02d", day)]
    }

    private static func clockCandidates(date: Date, in timeZone: TimeZone) -> [String] {
        let t24 = PlumeDateFormatterPool.shared.string(from: date, dateFormat: "HH:mm", locale: posixLocale, timeZone: timeZone)
        let t24Short = PlumeDateFormatterPool.shared.string(from: date, dateFormat: "H:mm", locale: posixLocale, timeZone: timeZone)
        let t12 = PlumeDateFormatterPool.shared.string(from: date, dateFormat: "h:mm a", locale: posixLocale, timeZone: timeZone)
        return Array(Set([t24, t24Short, t12, t12.replacingOccurrences(of: " ", with: "")]))
    }

    private static func timeZoneCandidates(_ timeZone: TimeZone, at date: Date) -> [String] {
        let short = ComposeMeetingTimesEngine.shortTimeZoneLabel(for: timeZone, at: date)
        let abbr = timeZone.abbreviation(for: date) ?? short
        var list = [short, abbr, timeZone.identifier]
        if let city = timeZone.identifier.split(separator: "/").last {
            list.append(String(city).replacingOccurrences(of: "_", with: " "))
        }
        return Array(Set(list.filter { !$0.isEmpty }))
    }

    private static func normalizeForFactComparison(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "：", with: ":").replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "—", with: "-")
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func unwrapJsonObject(from raw: String) -> String? {
        let cleaned = stripCodeFences(raw)
        guard let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end else { return nil }
        return String(cleaned[start...end])
    }

    private static func finalizeParsed(
        _ raw: RawProposalPayload, fallback: MeetingSlotsAiProposalResult, rankedSlots: [RankedMeetingSlot],
        primaryTimeZone: TimeZone, secondaryTimeZone: TimeZone?, targetLanguage: TranslationTargetLanguage,
        register: MeetingProposalRegister, layout: MeetingProposalLayout, glossaryCount: Int, usedLiveAi: Bool
    ) -> MeetingSlotsAiProposalResult {
        let intro = nonEmpty(raw.intro_line) ?? fallback.introLine
        let block = nonEmpty(raw.formatted_proposal_block) ?? fallback.formattedProposalBlock
        let closing = nonEmpty(raw.closing_line) ?? fallback.closingLine
        let backTr = nonEmpty(raw.back_translation_text) ?? fallback.backTranslationText
        let tip = nonEmpty(raw.etiquette_tip) ?? fallback.etiquetteTipBilingual
        let fullText = [intro, block, closing].filter { !$0.isEmpty }.joined(separator: "\n\n")
        let guardReport = verifyFactGuard(proposalText: fullText, selectedSlots: rankedSlots, primaryTimeZone: primaryTimeZone, secondaryTimeZone: secondaryTimeZone)

        return MeetingSlotsAiProposalResult(
            targetLanguage: targetLanguage, register: register, layout: layout, rankedSlots: rankedSlots,
            introLine: intro, formattedProposalBlock: block, closingLine: closing, fullInsertableText: fullText,
            backTranslationText: backTr, etiquetteTipBilingual: tip, factGuard: guardReport,
            appliedGlossaryCount: glossaryCount, usedLiveAi: usedLiveAi, isDemo: false, fromCache: false
        )
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
