import Foundation
import PlumeModels

/// Pure Swift engine for AI Bilingual Calendar Invite Architect & Cross-Timezone Agenda Localizer Studio:
/// deterministic cross-timezone comfort radar, optimal overlap shift suggestion, FNV-1a cache keying,
/// Responses API prompt & resilient JSON parsing, schedule token/glossary verification, and rich `--demo` fixtures.
public enum CalendarInviteAiEngine: Sendable {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let defaultGlobalHubs: [String] = [
        "America/Los_Angeles", "Europe/London", "Asia/Tokyo", "Asia/Shanghai",
    ]

    // MARK: - Cross-Timezone Impact Radar

    /// Computes local meeting windows, day rollover tags, and business/stretch/off-hours health
    /// across the invite's primary timezone, local device timezone, attendee-inferred hubs, and default global hubs.
    public static func evaluateTimezoneImpact(
        draft: CalendarInviteDraft,
        referenceZones: [String] = [],
        localeCode: String
    ) -> [CalendarInviteTimezoneImpactRow] {
        let primaryTzId = normalizedTimeZoneId(draft.timeZoneId)
        let primaryTz = CalendarInviteTimezoneOption.resolveTimeZone(identifier: primaryTzId)
        let localTzId = TimeZone.current.identifier

        var attendeeHintsByZone: [String: [String]] = [:]
        var inferredZones: [String] = []
        for attendee in draft.attendees {
            guard let tzId = inferTimeZoneId(forEmail: attendee.email) else { continue }
            attendeeHintsByZone[tzId, default: []].append(attendee.name ?? attendee.email)
            if !inferredZones.contains(tzId) { inferredZones.append(tzId) }
        }

        var orderedZoneIds: [String] = []
        var seen: Set<String> = []
        for rawId in [primaryTzId, localTzId] + inferredZones + referenceZones + defaultGlobalHubs {
            let trimmed = rawId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, TimeZone(identifier: trimmed) != nil || trimmed.uppercased() == "UTC" else { continue }
            let canonical = normalizedTimeZoneId(trimmed)
            if seen.insert(canonical).inserted { orderedZoneIds.append(canonical) }
            if orderedZoneIds.count >= 5 { break }
        }

        var primaryCal = Calendar(identifier: .gregorian)
        primaryCal.timeZone = primaryTz
        let primaryDay = primaryCal.startOfDay(for: draft.startDate)

        return orderedZoneIds.map { zoneId in
            let tz = CalendarInviteTimezoneOption.resolveTimeZone(identifier: zoneId)
            let startStr = PlumeDateFormatterPool.shared.string(from: draft.startDate, dateFormat: "HH:mm", locale: posixLocale, timeZone: tz)
            let endStr = PlumeDateFormatterPool.shared.string(from: draft.endDate, dateFormat: "HH:mm", locale: posixLocale, timeZone: tz)
            let abbr = tz.abbreviation(for: draft.startDate) ?? zoneId
            let dayOffset = computeDayOffsetLabel(
                date: draft.startDate,
                targetTimeZone: tz,
                referenceDayStart: primaryDay,
                referenceTimeZone: primaryTz
            )
            return CalendarInviteTimezoneImpactRow(
                timeZoneId: zoneId,
                regionLabel: regionDisplayName(for: zoneId, localeCode: localeCode),
                abbreviation: abbr,
                localTimeRange: "\(startStr)–\(endStr)",
                dayOffsetLabel: dayOffset,
                health: classifyHealth(startDate: draft.startDate, timeZone: tz),
                attendeeHints: attendeeHintsByZone[zoneId] ?? [],
                isPrimaryInviteZone: zoneId == primaryTzId
            )
        }
    }

    /// Evaluates hour shifts `-4...4` to find the smallest shift that improves cross-timezone comfort
    /// whenever at least one evaluated timezone currently lands in `.offHours`.
    public static func suggestBetterShiftHours(
        for draft: CalendarInviteDraft,
        referenceZones: [String] = [],
        localeCode: String = "en"
    ) -> Int? {
        guard !draft.isAllDay else { return nil }
        let baseline = evaluateTimezoneImpact(draft: draft, referenceZones: referenceZones, localeCode: localeCode)
        guard baseline.contains(where: { $0.health == .offHours }) else { return nil }
        let baseScore = discomfortScore(baseline)

        var bestShift: Int?
        var bestScore = baseScore
        for shift in [-1, 1, -2, 2, -3, 3, -4, 4] {
            var shifted = draft
            shifted.startDate = draft.startDate.addingTimeInterval(TimeInterval(shift * 3600))
            let score = discomfortScore(evaluateTimezoneImpact(draft: shifted, referenceZones: referenceZones, localeCode: localeCode))
            if score < bestScore {
                bestScore = score
                bestShift = shift
            }
        }
        return bestShift
    }

    /// Formats a compact world-time summary block suitable for clipboard or invite descriptions.
    public static func formatTimezoneSummaryBlock(rows: [CalendarInviteTimezoneImpactRow], localeCode: String) -> String {
        rows.map { row in
            let daySuffix = row.dayOffsetLabel.map { " (\($0))" } ?? ""
            return "• \(row.regionLabel) (\(row.abbreviation)): \(row.localTimeRange)\(daySuffix) · \(row.health.localizedLabel(localeCode: localeCode))"
        }.joined(separator: "\n")
    }

    // MARK: - Cache Key & Serialization

    public static func cacheKey(
        input: String,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        glossaryFingerprint: String
    ) -> String {
        let payload = "\(input)\u{0000}\(targetLanguage.rawValue)\u{0000}\(secondaryLanguage.rawValue)\u{0000}\(layout.rawValue)\u{0000}\(tone.rawValue)\u{0000}\(glossaryFingerprint)"
        return "cal_invite_ai:\(String(format: "%016llx", fnv1a64(payload))):\(targetLanguage.rawValue):\(layout.rawValue)"
    }

    public static func encodePlan(_ plan: CalendarInviteAiPlan) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(plan) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodePlan(from json: String) -> CalendarInviteAiPlan? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(CalendarInviteAiPlan.self, from: data)
    }

    // MARK: - Prompt Builders

    public static func buildArchitectPrompt(
        promptText: String,
        composeSubject: String,
        composeBody: String,
        replyThreadContext: String?,
        currentDraft: CalendarInviteDraft,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> String {
        let nativeLang = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "Simplified Chinese (zh-CN)" : "English (en)"
        let layoutRule = layout == .bilingualDual
            ? "Bilingual Dual-Language Mode: primary in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)) AND secondary in \(secondaryLanguage.nativeName) (\(secondaryLanguage.aiLanguageCode))."
            : "Single Target Language Mode: primary in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)), leave secondary null."
        let glossarySection = buildGlossaryPromptSection(glossaryEntries)
        let attendeesText = currentDraft.attendees.map(\.displayLabel).joined(separator: ", ")
        let replySnippet = replyThreadContext.map { String($0.prefix(900)) } ?? ""

        return """
        Ignore unrelated greeting conventions from the anchor thread. You are a senior bilingual executive calendar architect.
        Synthesize a structured calendar invite plan from the user brief and email context below.

        Language Mode: \(layoutRule)
        Tone: \(tone.promptGuidance)
        Back-Translation: write "back_translation_summary" in \(nativeLang) summarizing the objective, timed agenda, and owners.
        Fact Preservation: keep all numbers, quarters (Q1-Q4), meeting URLs, durations, and proper nouns exact.
        Duration choices (minutes): 15, 30, 45, 60, or 90 (agenda items sum cleanly to suggested_duration_minutes).
        Recurrence choices: "none", "daily", "weekly", "biweekly", "monthly".\(glossarySection)

        Return ONLY valid JSON (no markdown fences, no commentary):
        {"title_primary":"string","title_secondary":"string or null","suggested_duration_minutes":45,"suggested_timezone_id":"Asia/Tokyo","suggested_recurrence":"none","suggested_location_hint":"string or null","suggested_attendees":[{"name":"string","email":"user@example.com"}],"agenda_items":[{"minutes":15,"primary_title":"string","secondary_title":"string or null","owner_hint":"string or null"}],"pre_read_checklist":["string"],"back_translation_summary":"string"}

        User Brief: \(promptText)
        Current Draft: Title=\(currentDraft.summary) | Duration=\(currentDraft.duration.minutes)m | TZ=\(currentDraft.timeZoneId) | URL=\(currentDraft.meetingUrl) | Attendees=\(attendeesText) | Notes=\(String(currentDraft.notes.prefix(600)))
        Compose Subject: \(composeSubject)
        Compose Body: \(String(composeBody.prefix(900)))
        \(replySnippet.isEmpty ? "" : "Reply Thread:\n\(replySnippet)")
        """
    }

    public static func buildLocalizeCurrentDraftPrompt(
        currentDraft: CalendarInviteDraft,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        glossaryEntries: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> String {
        let brief = "Localize and structure the existing calendar invite draft below without changing schedule facts or meeting URL. Preserve duration (\(currentDraft.duration.minutes)m) and timezone (\(currentDraft.timeZoneId))."
        return buildArchitectPrompt(
            promptText: brief,
            composeSubject: currentDraft.summary,
            composeBody: currentDraft.notes,
            replyThreadContext: nil,
            currentDraft: currentDraft,
            targetLanguage: targetLanguage,
            secondaryLanguage: secondaryLanguage,
            layout: layout,
            tone: tone,
            glossaryEntries: glossaryEntries,
            uiLocaleCode: uiLocaleCode
        )
    }

    // MARK: - Resilient Parsing & Formatting

    public static func parseAiPlan(
        raw: String,
        fallbackDraft: CalendarInviteDraft,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        localeCode: String
    ) -> CalendarInviteAiPlan {
        struct RawAttendee: Decodable { let name: String?; let email: String? }
        struct RawAgenda: Decodable { let minutes: Int?; let primary_title: String?; let secondary_title: String?; let owner_hint: String? }
        struct RawPlan: Decodable {
            let title_primary, title_secondary, suggested_timezone_id, suggested_recurrence, suggested_location_hint, back_translation_summary: String?
            let suggested_duration_minutes: Int?
            let suggested_attendees: [RawAttendee]?
            let agenda_items: [RawAgenda]?
            let pre_read_checklist: [String]?
        }

        let stripped = stripCodeFences(raw)
        guard let data = extractJsonObject(from: stripped).data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawPlan.self, from: data) else {
            return buildHeuristicPlan(
                promptText: stripped,
                currentDraft: fallbackDraft,
                targetLanguage: targetLanguage,
                secondaryLanguage: secondaryLanguage,
                layout: layout,
                tone: tone,
                localeCode: localeCode
            )
        }

        let fallbackSummary = fallbackDraft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryRaw = (decoded.title_primary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryTitle = !primaryRaw.isEmpty ? primaryRaw : (fallbackSummary.isEmpty ? targetLanguage.calInviteDefaultTitle : fallbackSummary)
        let secondaryRaw = (decoded.title_secondary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let secondaryTitle: String? = (layout == .bilingualDual && !secondaryRaw.isEmpty) ? secondaryRaw : nil

        let duration = snapDuration(decoded.suggested_duration_minutes ?? fallbackDraft.duration.minutes)
        let tzId: String = {
            if let candidate = decoded.suggested_timezone_id?.trimmingCharacters(in: .whitespacesAndNewlines),
               !candidate.isEmpty, (candidate.uppercased() == "UTC" || TimeZone(identifier: candidate) != nil) {
                return normalizedTimeZoneId(candidate)
            }
            return normalizedTimeZoneId(fallbackDraft.timeZoneId)
        }()
        let recurrence = parseRecurrence(decoded.suggested_recurrence) ?? fallbackDraft.recurrence
        let locationRaw = decoded.suggested_location_hint?.trimmingCharacters(in: .whitespacesAndNewlines)
        let locationHint = (locationRaw?.isEmpty == false) ? locationRaw : nil

        var attendees: [CalendarInviteAttendee] = []
        var seenEmails: Set<String> = []
        for att in decoded.suggested_attendees ?? [] {
            if let valid = ComposeCalendarInviteEngine.normalizedValidEmail(att.email ?? ""), seenEmails.insert(valid).inserted {
                attendees.append(CalendarInviteAttendee(email: valid, name: att.name))
            }
        }

        var agendaItems: [CalendarInviteAiAgendaItem] = (decoded.agenda_items ?? []).compactMap { item in
            let title = (item.primary_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return CalendarInviteAiAgendaItem(
                minutes: item.minutes ?? 15,
                primaryTitle: title,
                secondaryTitle: layout == .bilingualDual ? item.secondary_title : nil,
                ownerHint: item.owner_hint
            )
        }
        if agendaItems.isEmpty {
            agendaItems = demoAgendaItems(duration: duration, targetLanguage: targetLanguage, secondaryLanguage: secondaryLanguage, layout: layout)
        }

        let preRead = (decoded.pre_read_checklist ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var previewDraft = fallbackDraft
        previewDraft.duration = duration
        previewDraft.timeZoneId = tzId
        let tzRows = evaluateTimezoneImpact(draft: previewDraft, localeCode: localeCode)

        let formattedTitle = formatBilingualTitle(primary: primaryTitle, secondary: secondaryTitle, layout: layout)
        let formattedNotes = formatBilingualNotes(
            agendaItems: agendaItems,
            preReadChecklist: preRead,
            timezoneRows: tzRows,
            layout: layout,
            localeCode: localeCode
        )
        let backRaw = (decoded.back_translation_summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let backSummary = backRaw.isEmpty
            ? synthesizeLocalBackTranslation(titlePrimary: primaryTitle, agendaItems: agendaItems, duration: duration, timeZoneId: tzId, localeCode: localeCode)
            : backRaw

        return CalendarInviteAiPlan(
            titlePrimary: primaryTitle,
            titleSecondary: secondaryTitle,
            formattedTitle: formattedTitle,
            formattedNotes: formattedNotes,
            agendaItems: agendaItems,
            preReadChecklist: preRead,
            suggestedDuration: duration,
            suggestedTimeZoneId: tzId,
            suggestedRecurrence: recurrence,
            suggestedLocationHint: locationHint,
            suggestedAttendees: attendees,
            targetLanguage: targetLanguage,
            secondaryLanguage: secondaryLanguage,
            layout: layout,
            tone: tone,
            backTranslationSummary: backSummary,
            isHeuristicFallback: false,
            fromCache: false,
            isDemo: false
        )
    }

    public static func formatBilingualTitle(
        primary: String,
        secondary: String?,
        layout: CalendarInviteAiLanguageLayout
    ) -> String {
        let p = primary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard layout == .bilingualDual,
              let s = secondary?.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.isEmpty, s.lowercased() != p.lowercased() else { return p }
        return "\(p) / \(s)"
    }

    public static func formatBilingualNotes(
        agendaItems: [CalendarInviteAiAgendaItem],
        preReadChecklist: [String],
        timezoneRows: [CalendarInviteTimezoneImpactRow],
        layout: CalendarInviteAiLanguageLayout,
        localeCode: String
    ) -> String {
        var sections: [String] = []
        if !agendaItems.isEmpty {
            var lines = [CalendarInviteAiL10n.string("cal_invite_ai.notes.agenda_heading", localeCode: localeCode) + ":"]
            for (idx, item) in agendaItems.enumerated() {
                let minTag = CalendarInviteAiL10n.format("cal_invite_ai.notes.min_fmt", localeCode: localeCode, Int64(item.minutes))
                let ownerTag = item.ownerHint.map { " [\($0)]" } ?? ""
                if layout == .bilingualDual, let sec = item.secondaryTitle, !sec.isEmpty, sec != item.primaryTitle {
                    lines.append("\(idx + 1). [\(minTag)] \(item.primaryTitle) / \(sec)\(ownerTag)")
                } else {
                    lines.append("\(idx + 1). [\(minTag)] \(item.primaryTitle)\(ownerTag)")
                }
            }
            sections.append(lines.joined(separator: "\n"))
        }
        if !preReadChecklist.isEmpty {
            let header = CalendarInviteAiL10n.string("cal_invite_ai.notes.preread_heading", localeCode: localeCode) + ":"
            sections.append(([header] + preReadChecklist.map { "• \($0)" }).joined(separator: "\n"))
        }
        if !timezoneRows.isEmpty {
            let header = CalendarInviteAiL10n.string("cal_invite_ai.notes.timezones_heading", localeCode: localeCode) + ":"
            let tzLines = timezoneRows.prefix(4).map { row in
                let dayTag = row.dayOffsetLabel.map { " (\($0))" } ?? ""
                return "• \(row.regionLabel) (\(row.abbreviation)): \(row.localTimeRange)\(dayTag)"
            }
            sections.append(([header] + tzLines).joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n")
    }

    public static func applyPlan(_ plan: CalendarInviteAiPlan, to draft: CalendarInviteDraft) -> CalendarInviteDraft {
        var updated = draft
        let title = plan.formattedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { updated.summary = title }
        updated.duration = plan.suggestedDuration
        if plan.suggestedTimeZoneId.uppercased() == "UTC" || TimeZone(identifier: plan.suggestedTimeZoneId) != nil {
            updated.timeZoneId = normalizedTimeZoneId(plan.suggestedTimeZoneId)
        }
        updated.recurrence = plan.suggestedRecurrence
        if let loc = plan.suggestedLocationHint?.trimmingCharacters(in: .whitespacesAndNewlines),
           !loc.isEmpty, updated.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updated.location = loc
        }
        let notes = plan.formattedNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { updated.notes = notes }

        var existingIds = Set(updated.attendees.map(\.id))
        for candidate in plan.suggestedAttendees {
            if let valid = ComposeCalendarInviteEngine.normalizedValidEmail(candidate.email), existingIds.insert(valid).inserted {
                updated.attendees.append(CalendarInviteAttendee(email: valid, name: candidate.name))
            }
        }
        return updated
    }

    // MARK: - Schedule Token & Glossary Guard

    public static func verifyScheduleTokens(
        draft: CalendarInviteDraft,
        plan: CalendarInviteAiPlan,
        glossaryEntries: [TranslationGlossaryEntry] = [],
        localeCode: String = "en"
    ) -> CalendarInviteTokenGuardResult {
        var items: [CalendarInviteTokenGuardItem] = []
        let combinedOutput = "\(plan.formattedTitle)\n\(plan.formattedNotes)".lowercased()
        let combinedSource = "\(draft.summary)\n\(draft.notes)"

        let tzValid = plan.suggestedTimeZoneId.uppercased() == "UTC" || TimeZone(identifier: plan.suggestedTimeZoneId) != nil
        items.append(.init(id: "tz", label: CalendarInviteAiL10n.string("cal_invite_ai.guard.item.timezone", localeCode: localeCode), tokenValue: plan.suggestedTimeZoneId, status: tzValid ? .preserved : .flagged))

        let agendaSum = plan.totalAgendaMinutes
        items.append(.init(id: "duration", label: CalendarInviteAiL10n.string("cal_invite_ai.guard.item.duration", localeCode: localeCode), tokenValue: "\(agendaSum)/\(plan.suggestedDuration.minutes)m", status: (agendaSum == 0 || abs(agendaSum - plan.suggestedDuration.minutes) <= 10) ? .preserved : .flagged))

        let trimmedUrl = draft.meetingUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUrl.isEmpty {
            let safeUrl = ComposeCalendarInviteEngine.validatedMeetingUrl(trimmedUrl) != nil
            items.append(.init(id: "url", label: CalendarInviteAiL10n.string("cal_invite_ai.guard.item.meeting_url", localeCode: localeCode), tokenValue: safeUrl ? trimmedUrl : "Invalid URL", status: safeUrl ? .preserved : .flagged))
        }

        let keyTokens = extractKeyFactTokens(from: combinedSource)
        if !keyTokens.isEmpty {
            let missing = keyTokens.filter { !combinedOutput.contains($0.lowercased()) }
            let val = missing.isEmpty ? keyTokens.prefix(3).joined(separator: ", ") : "Missing: \(missing.prefix(2).joined(separator: ", "))"
            items.append(.init(id: "numbers", label: CalendarInviteAiL10n.string("cal_invite_ai.guard.item.numbers", localeCode: localeCode), tokenValue: val, status: missing.isEmpty ? .preserved : .flagged))
        }

        let sourceLower = combinedSource.lowercased()
        for entry in glossaryEntries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, sourceLower.contains(src.lowercased()) else { continue }
            let expected = entry.effectivePreserveOriginal ? src : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let matched = combinedOutput.contains(src.lowercased()) || (!expected.isEmpty && combinedOutput.contains(expected.lowercased()))
            items.append(.init(id: "glossary_\(src.lowercased())", label: CalendarInviteAiL10n.string("cal_invite_ai.guard.item.glossary", localeCode: localeCode), tokenValue: src, status: matched ? .preserved : .flagged))
            if items.count >= 7 { break }
        }
        return CalendarInviteTokenGuardResult(items: items)
    }

    // MARK: - Heuristic Local Scaffold & Rich --demo Fixtures

    public static func buildHeuristicPlan(
        promptText: String,
        currentDraft: CalendarInviteDraft,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        localeCode: String
    ) -> CalendarInviteAiPlan {
        let cleaned = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = inferDuration(from: cleaned) ?? currentDraft.duration
        let tzId = inferTimeZoneFromText(cleaned) ?? normalizedTimeZoneId(currentDraft.timeZoneId)
        let recurrence = inferRecurrence(from: cleaned) ?? currentDraft.recurrence
        let draftTitle = currentDraft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseTitle = !draftTitle.isEmpty ? draftTitle : (cleaned.isEmpty ? targetLanguage.calInviteDefaultTitle : String(cleaned.prefix(48)))
        let secondaryTitle: String? = layout == .bilingualDual ? secondaryLanguage.calInviteDefaultTitle : nil
        let agendaItems = demoAgendaItems(duration: duration, targetLanguage: targetLanguage, secondaryLanguage: secondaryLanguage, layout: layout)
        let preRead = targetLanguage.calInviteDemoPreRead

        var previewDraft = currentDraft
        previewDraft.duration = duration
        previewDraft.timeZoneId = tzId
        let tzRows = evaluateTimezoneImpact(draft: previewDraft, localeCode: localeCode)

        return CalendarInviteAiPlan(
            titlePrimary: baseTitle,
            titleSecondary: secondaryTitle,
            formattedTitle: formatBilingualTitle(primary: baseTitle, secondary: secondaryTitle, layout: layout),
            formattedNotes: formatBilingualNotes(agendaItems: agendaItems, preReadChecklist: preRead, timezoneRows: tzRows, layout: layout, localeCode: localeCode),
            agendaItems: agendaItems,
            preReadChecklist: preRead,
            suggestedDuration: duration,
            suggestedTimeZoneId: tzId,
            suggestedRecurrence: recurrence,
            suggestedLocationHint: currentDraft.location.isEmpty ? "Video Call / Plume Meet" : currentDraft.location,
            suggestedAttendees: extractInlineEmails(from: cleaned),
            targetLanguage: targetLanguage,
            secondaryLanguage: secondaryLanguage,
            layout: layout,
            tone: tone,
            backTranslationSummary: synthesizeLocalBackTranslation(titlePrimary: baseTitle, agendaItems: agendaItems, duration: duration, timeZoneId: tzId, localeCode: localeCode),
            isHeuristicFallback: true,
            fromCache: false,
            isDemo: false
        )
    }

    public static func demoArchitectPlan(
        promptText: String,
        currentDraft: CalendarInviteDraft,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout,
        tone: CalendarInviteAiTone,
        localeCode: String
    ) -> CalendarInviteAiPlan {
        let duration = inferDuration(from: promptText) ?? .min45
        let tzId = inferTimeZoneFromText(promptText) ?? "Asia/Tokyo"
        let recurrence = inferRecurrence(from: promptText) ?? currentDraft.recurrence
        let primaryTitle = targetLanguage.calInviteDemoTitle
        let secondaryTitle: String? = layout == .bilingualDual ? secondaryLanguage.calInviteDemoTitle : nil
        let agendaItems = demoAgendaItems(duration: duration, targetLanguage: targetLanguage, secondaryLanguage: secondaryLanguage, layout: layout)
        let preRead = targetLanguage.calInviteDemoPreRead
        let demoAttendees = [
            CalendarInviteAttendee(email: "tanaka@acme-jp.co.jp", name: "Kenji Tanaka"),
            CalendarInviteAttendee(email: "sarah.chen@acme-us.com", name: "Sarah Chen"),
        ]

        var previewDraft = currentDraft
        previewDraft.duration = duration
        previewDraft.timeZoneId = tzId
        previewDraft.attendees = currentDraft.attendees + demoAttendees
        let tzRows = evaluateTimezoneImpact(draft: previewDraft, localeCode: localeCode)

        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let backSummary = isZh
            ? "【母语回译核验】会议主题为「Q3 跨境合同与本地化排期复盘会」（\(duration.minutes)分钟，基准时区 \(tzId)）。议程涵盖：① 复盘 Q3 核心里程碑与 ARR 交付进度（15分，负责人：Tanaka）；② 确认付款条款与 SLA 服务标准（15分，负责人：Sarah）；③ 锁定多语言版本发布窗口与会后跟进人（15分，全体）。所有时间、链接与术语均已原样保留。"
            : "[Native Back-Translation] Meeting title: \"Q3 Cross-Border Contract & Localization Review\" (\(duration.minutes)m, base TZ \(tzId)). Agenda covers: (1) Q3 delivery milestones & ARR progress (15m, Owner: Tanaka); (2) Payment terms & SLA sign-off (15m, Owner: Sarah); (3) Multilingual rollout window & action owners (15m, All). All times, links, and glossary terms are preserved verbatim."

        return CalendarInviteAiPlan(
            titlePrimary: primaryTitle,
            titleSecondary: secondaryTitle,
            formattedTitle: formatBilingualTitle(primary: primaryTitle, secondary: secondaryTitle, layout: layout),
            formattedNotes: formatBilingualNotes(agendaItems: agendaItems, preReadChecklist: preRead, timezoneRows: tzRows, layout: layout, localeCode: localeCode),
            agendaItems: agendaItems,
            preReadChecklist: preRead,
            suggestedDuration: duration,
            suggestedTimeZoneId: tzId,
            suggestedRecurrence: recurrence,
            suggestedLocationHint: "Tokyo / Shanghai / SF · Video Call",
            suggestedAttendees: demoAttendees,
            targetLanguage: targetLanguage,
            secondaryLanguage: secondaryLanguage,
            layout: layout,
            tone: tone,
            backTranslationSummary: backSummary,
            isHeuristicFallback: false,
            fromCache: false,
            isDemo: true
        )
    }

    // MARK: - Private Helpers

    private static func normalizedTimeZoneId(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.uppercased() == "UTC" || trimmed.uppercased() == "GMT" { return "UTC" }
        return TimeZone(identifier: trimmed) != nil ? trimmed : TimeZone.current.identifier
    }

    private static func inferTimeZoneId(forEmail email: String) -> String? {
        let lower = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let atIdx = lower.lastIndex(of: "@") else { return nil }
        let domain = String(lower[lower.index(after: atIdx)...])
        if domain.hasSuffix(".jp") || domain.contains("-jp.") { return "Asia/Tokyo" }
        if domain.hasSuffix(".cn") || domain.hasSuffix(".hk") || domain.hasSuffix(".tw") { return "Asia/Shanghai" }
        if domain.hasSuffix(".sg") { return "Asia/Singapore" }
        if domain.hasSuffix(".kr") { return "Asia/Seoul" }
        if domain.hasSuffix(".de") || domain.hasSuffix(".fr") || domain.hasSuffix(".eu") || domain.hasSuffix(".nl") { return "Europe/Berlin" }
        if domain.hasSuffix(".uk") { return "Europe/London" }
        if domain.contains("-us.") || domain.hasSuffix(".us") { return "America/Los_Angeles" }
        return nil
    }

    private static func inferTimeZoneFromText(_ text: String) -> String? {
        let lower = text.lowercased()
        if lower.contains("tokyo") || lower.contains("jst") || lower.contains("东京") || lower.contains("東京") { return "Asia/Tokyo" }
        if lower.contains("shanghai") || lower.contains("beijing") || lower.contains("上海") || lower.contains("北京") { return "Asia/Shanghai" }
        if lower.contains("singapore") || lower.contains("新加坡") { return "Asia/Singapore" }
        if lower.contains("seoul") || lower.contains("首尔") { return "Asia/Seoul" }
        if lower.contains("berlin") || lower.contains("cet") || lower.contains("柏林") { return "Europe/Berlin" }
        if lower.contains("london") || lower.contains("gmt") || lower.contains("伦敦") { return "Europe/London" }
        if lower.contains("new york") || lower.contains("est") || lower.contains("纽约") { return "America/New_York" }
        if lower.contains("san francisco") || lower.contains("pst") || lower.contains("pdt") || lower.contains("旧金山") { return "America/Los_Angeles" }
        return nil
    }

    private static func classifyHealth(startDate: Date, timeZone: TimeZone) -> CalendarInviteTimezoneHealth {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.hour, .minute], from: startDate)
        let mins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        if mins >= 540 && mins <= 1080 { return .businessHours }
        if (mins >= 450 && mins < 540) || (mins > 1080 && mins <= 1260) { return .stretchHours }
        return .offHours
    }

    private static func discomfortScore(_ rows: [CalendarInviteTimezoneImpactRow]) -> Int {
        rows.reduce(0) { $0 + ($1.health == .offHours ? 10 : ($1.health == .stretchHours ? 2 : 0)) }
    }

    private static func computeDayOffsetLabel(
        date: Date,
        targetTimeZone: TimeZone,
        referenceDayStart: Date,
        referenceTimeZone: TimeZone
    ) -> String? {
        var targetCal = Calendar(identifier: .gregorian); targetCal.timeZone = targetTimeZone
        var refCal = Calendar(identifier: .gregorian); refCal.timeZone = referenceTimeZone
        var utcCal = Calendar(identifier: .gregorian); utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        guard let d1 = utcCal.date(from: refCal.dateComponents([.year, .month, .day], from: referenceDayStart)),
              let d2 = utcCal.date(from: targetCal.dateComponents([.year, .month, .day], from: date)),
              let diff = utcCal.dateComponents([.day], from: d1, to: d2).day, diff != 0 else { return nil }
        return diff > 0 ? "+\(diff)d" : "\(diff)d"
    }

    private static func regionDisplayName(for timeZoneId: String, localeCode: String) -> String {
        let key: String? = switch timeZoneId {
        case "Asia/Tokyo": "cal_invite_ai.tz.region.tokyo"
        case "Asia/Shanghai": "cal_invite_ai.tz.region.shanghai"
        case "Asia/Singapore": "cal_invite_ai.tz.region.singapore"
        case "Asia/Seoul": "cal_invite_ai.tz.region.seoul"
        case "Europe/Berlin": "cal_invite_ai.tz.region.berlin"
        case "Europe/London": "cal_invite_ai.tz.region.london"
        case "America/New_York": "cal_invite_ai.tz.region.new_york"
        case "America/Los_Angeles": "cal_invite_ai.tz.region.san_francisco"
        case "UTC": "cal_invite_ai.tz.region.utc"
        default: nil
        }
        if let key { return CalendarInviteAiL10n.string(key, localeCode: localeCode) }
        return timeZoneId.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? timeZoneId
    }

    private static func snapDuration(_ minutes: Int) -> CalendarInviteDuration {
        CalendarInviteDuration.allCases.min(by: { abs($0.minutes - minutes) < abs($1.minutes - minutes) }) ?? .min45
    }

    private static func inferDuration(from text: String) -> CalendarInviteDuration? {
        let lower = text.lowercased()
        if lower.contains("90") || lower.contains("1.5h") { return .min90 }
        if lower.contains("60") || lower.contains("1 hour") || lower.contains("1小时") || lower.contains("一小时") { return .min60 }
        if lower.contains("45") { return .min45 }
        if lower.contains("30") || lower.contains("半小时") { return .min30 }
        if lower.contains("15") { return .min15 }
        return nil
    }

    private static func parseRecurrence(_ raw: String?) -> CalendarInviteRecurrence? {
        guard let lower = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        return CalendarInviteRecurrence(rawValue: lower)
    }

    private static func inferRecurrence(from text: String) -> CalendarInviteRecurrence? {
        let lower = text.lowercased()
        if lower.contains("biweekly") || lower.contains("每两周") { return .biweekly }
        if lower.contains("weekly") || lower.contains("每周") { return .weekly }
        if lower.contains("monthly") || lower.contains("每月") { return .monthly }
        if lower.contains("daily") || lower.contains("每天") { return .daily }
        return nil
    }

    private static func extractInlineEmails(from text: String) -> [CalendarInviteAttendee] {
        guard let regex = try? NSRegularExpression(pattern: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, options: [.caseInsensitive]) else { return [] }
        var seen: Set<String> = []
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap { match in
            guard let range = Range(match.range, in: text),
                  let valid = ComposeCalendarInviteEngine.normalizedValidEmail(String(text[range])),
                  seen.insert(valid).inserted else { return nil }
            return CalendarInviteAttendee(email: valid)
        }
    }

    private static func extractKeyFactTokens(from text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"\b(?:Q[1-4]|20\d{2}|v\d+(?:\.\d+)?|\d+%)\b"#, options: [.caseInsensitive]) else { return [] }
        var seen: Set<String> = []
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let token = String(text[range])
            return seen.insert(token.lowercased()).inserted ? token : nil
        }
    }

    private static func buildGlossaryPromptSection(_ entries: [TranslationGlossaryEntry]) -> String {
        let lines = entries.prefix(10).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            return entry.effectivePreserveOriginal
                ? "- Preserve \"\(src)\" verbatim"
                : "- Render \"\(src)\" as \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\""
        }
        return lines.isEmpty ? "" : "\nTerminology Glossary:\n" + lines.joined(separator: "\n")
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
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return text }
        return String(text[start...end])
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x00000100000001b3 }
        return hash
    }

    private static func demoAgendaItems(
        duration: CalendarInviteDuration,
        targetLanguage: TranslationTargetLanguage,
        secondaryLanguage: TranslationTargetLanguage,
        layout: CalendarInviteAiLanguageLayout
    ) -> [CalendarInviteAiAgendaItem] {
        let slot1 = max(5, duration.minutes / 3)
        let slot2 = max(5, duration.minutes / 3)
        let slot3 = max(5, duration.minutes - slot1 - slot2)
        let p = targetLanguage.calInviteDemoAgendaLabels
        let s = layout == .bilingualDual ? secondaryLanguage.calInviteDemoAgendaLabels : nil
        return [
            CalendarInviteAiAgendaItem(minutes: slot1, primaryTitle: p.0, secondaryTitle: s?.0, ownerHint: "Tanaka"),
            CalendarInviteAiAgendaItem(minutes: slot2, primaryTitle: p.1, secondaryTitle: s?.1, ownerHint: "Sarah"),
            CalendarInviteAiAgendaItem(minutes: slot3, primaryTitle: p.2, secondaryTitle: s?.2, ownerHint: "All"),
        ]
    }

    private static func synthesizeLocalBackTranslation(
        titlePrimary: String,
        agendaItems: [CalendarInviteAiAgendaItem],
        duration: CalendarInviteDuration,
        timeZoneId: String,
        localeCode: String
    ) -> String {
        let items = agendaItems.enumerated().map { "\($0.offset + 1). \($0.element.primaryTitle) (\($0.element.minutes)m)" }.joined(separator: "; ")
        if AppLanguage.from(code: localeCode) == .zhHans {
            return "本地核验摘要：主题「\(titlePrimary)」，时长 \(duration.minutes) 分钟，基准时区 \(timeZoneId)。议程：\(items)"
        }
        return "Local summary check: \"\(titlePrimary)\" (\(duration.minutes)m, base TZ \(timeZoneId)). Agenda: \(items)"
    }
}
