import Foundation
import PlumeModels

/// Pure deterministic recipient timezone resolver and polite-send window advisor.
/// Performs zero network calls and relies solely on local IANA `TimeZone` data,
/// explicit user overrides, and conservative country/region TLD heuristics.
public enum RecipientTimezoneEngine: Sendable {
    /// Ordered longest-suffix-first so multi-label ccTLDs match before single-label ccTLDs.
    private static let ccTldTimeZoneMap: [(suffix: String, timeZoneId: String)] = [
        (".co.jp", "Asia/Tokyo"),
        (".co.uk", "Europe/London"),
        (".com.au", "Australia/Sydney"),
        (".co.kr", "Asia/Seoul"),
        (".jp", "Asia/Tokyo"),
        (".uk", "Europe/London"),
        (".de", "Europe/Berlin"),
        (".fr", "Europe/Paris"),
        (".au", "Australia/Sydney"),
        (".sg", "Asia/Singapore"),
        (".kr", "Asia/Seoul"),
        (".ca", "America/Toronto"),
        (".cn", "Asia/Shanghai"),
        (".hk", "Asia/Hong_Kong"),
        (".tw", "Asia/Taipei"),
        (".ch", "Europe/Zurich"),
        (".nl", "Europe/Amsterdam"),
    ]

    /// Parses and deduplicates valid RFC 5322 recipients across `To`, `Cc`, and `Bcc`.
    public static func parseRecipients(to: String, cc: String, bcc: String) -> [ParsedRecipientAddress] {
        var seenEmails: Set<String> = []
        var results: [ParsedRecipientAddress] = []

        for field in [to, cc, bcc] {
            let trimmedField = field.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedField.isEmpty else { continue }

            for parsed in AccountOnboardingHelper.parseRecipientAddresses(trimmedField) {
                let normalizedEmail = parsed.address
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                guard AccountOnboardingHelper.isValidEmail(normalizedEmail),
                      let domain = ComposeIdentityMatcher.extractDomain(from: normalizedEmail),
                      seenEmails.insert(normalizedEmail).inserted else {
                    continue
                }
                let cleanedName = parsed.name?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                results.append(
                    ParsedRecipientAddress(
                        email: normalizedEmail,
                        displayName: (cleanedName?.isEmpty == false) ? cleanedName : nil,
                        domain: domain
                    )
                )
            }
        }
        return results
    }

    /// Resolves a recipient's timezone following strict priority:
    /// 1. Exact lowercased email override -> `.confirmed`
    /// 2. Domain override -> `.confirmed`
    /// 3. Conservative ccTLD heuristic -> `.estimated`
    /// 4. Generic TLDs without override -> `nil`
    public static func resolveTimeZone(
        email: String,
        domain: String,
        overrides: [String: RecipientTimezoneOverride]
    ) -> ResolvedRecipientTimezone? {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedDomain = RecipientTimezoneOverride.normalizeScopeKey(domain, isDomainScope: true)

        if let emailOverride = overrides[normalizedEmail],
           let tz = TimeZone(identifier: emailOverride.timeZoneId) {
            return ResolvedRecipientTimezone(
                timeZone: tz,
                confidence: .confirmed,
                matchedOverrideKey: emailOverride.scopeKey
            )
        }

        if let domainOverride = overrides[normalizedDomain],
           domainOverride.isDomainScope,
           let tz = TimeZone(identifier: domainOverride.timeZoneId) {
            return ResolvedRecipientTimezone(
                timeZone: tz,
                confidence: .confirmed,
                matchedOverrideKey: domainOverride.scopeKey
            )
        }

        if let inferredId = inferTimeZoneIdFromCcTLD(domain: normalizedDomain),
           let tz = TimeZone(identifier: inferredId) {
            return ResolvedRecipientTimezone(
                timeZone: tz,
                confidence: .estimated,
                matchedOverrideKey: nil
            )
        }

        return nil
    }

    /// Evaluates recipient clocks, courtesy windows, compact domain groups, and polite-send advice.
    /// Only recipients whose UTC offset differs from `localTimeZone` at `now` or who carry an
    /// explicit user override are included in `entries`.
    public static func evaluate(
        to: String,
        cc: String,
        bcc: String,
        overrides: [String: RecipientTimezoneOverride],
        now: Date = Date(),
        localTimeZone: TimeZone = .current
    ) -> RecipientTimezoneEvaluation {
        let parsed = parseRecipients(to: to, cc: cc, bcc: bcc)
        return evaluateRecipients(parsed, overrides: overrides, now: now, localTimeZone: localTimeZone)
    }

    public static func evaluateRecipients(
        _ recipients: [ParsedRecipientAddress],
        overrides: [String: RecipientTimezoneOverride],
        now: Date = Date(),
        localTimeZone: TimeZone = .current
    ) -> RecipientTimezoneEvaluation {
        let localOffsetSeconds = localTimeZone.secondsFromGMT(for: now)
        var entries: [RecipientTimezoneEntry] = []

        for recipient in recipients {
            guard let resolved = resolveTimeZone(
                email: recipient.email,
                domain: recipient.domain,
                overrides: overrides
            ) else {
                continue
            }

            let targetOffsetSeconds = resolved.timeZone.secondsFromGMT(for: now)
            let hasExplicitOverride = resolved.matchedOverrideKey != nil
            guard targetOffsetSeconds != localOffsetSeconds || hasExplicitOverride else {
                continue
            }

            let clock = courtesyStatus(at: now, in: resolved.timeZone)
            let dayOffset = computeDayOffset(at: now, in: resolved.timeZone, comparedTo: localTimeZone)
            let formattedTime = formatLocalTime(now, in: resolved.timeZone)
            let offsetMinutes = (targetOffsetSeconds - localOffsetSeconds) / 60

            entries.append(
                RecipientTimezoneEntry(
                    email: recipient.email,
                    displayName: recipient.displayName,
                    domain: recipient.domain,
                    timeZone: resolved.timeZone,
                    confidence: resolved.confidence,
                    localTimeFormatted: formattedTime,
                    offsetMinutesFromLocal: offsetMinutes,
                    courtesyStatus: clock.status,
                    dayOffset: dayOffset,
                    localWeekdayIndex: clock.weekdayIndex,
                    needsHint: clock.status.needsCourtesyHint,
                    matchedOverrideKey: resolved.matchedOverrideKey
                )
            )
        }

        let groups = aggregateStripGroups(from: entries)
        let suggestion = suggestNextPoliteSendTime(for: entries, now: now)
        return RecipientTimezoneEvaluation(entries: entries, groups: groups, suggestion: suggestion)
    }

    /// Classifies a timestamp in `timeZone` into workingHours / earlyEvening / quietHours / weekend.
    public static func courtesyStatus(
        at date: Date,
        in timeZone: TimeZone
    ) -> (status: RecipientCourtesyStatus, weekdayIndex: Int, hour: Int, minute: Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.weekday, .hour, .minute], from: date)
        let weekday = comps.weekday ?? 2
        let hour = comps.hour ?? 9
        let minute = comps.minute ?? 0

        let status: RecipientCourtesyStatus
        if weekday == 1 || weekday == 7 {
            status = .weekend
        } else if hour >= 9 && hour < 18 {
            status = .workingHours
        } else if hour >= 18 && hour < 21 {
            status = .earlyEvening
        } else {
            status = .quietHours
        }
        return (status, weekday, hour, minute)
    }

    /// Determines whether the recipient's local calendar date is yesterday, today, or tomorrow vs `localTimeZone`.
    public static func computeDayOffset(
        at date: Date,
        in targetTimeZone: TimeZone,
        comparedTo localTimeZone: TimeZone
    ) -> RecipientDayOffset {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0)!

        var targetCal = Calendar(identifier: .gregorian)
        targetCal.timeZone = targetTimeZone
        var localCal = Calendar(identifier: .gregorian)
        localCal.timeZone = localTimeZone

        let targetComps = targetCal.dateComponents([.year, .month, .day], from: date)
        let localComps = localCal.dateComponents([.year, .month, .day], from: date)

        guard let targetDay = utcCal.date(from: targetComps),
              let localDay = utcCal.date(from: localComps) else {
            return .today
        }
        let deltaDays = utcCal.dateComponents([.day], from: localDay, to: targetDay).day ?? 0
        if deltaDays < 0 { return .yesterday }
        if deltaDays > 0 { return .tomorrow }
        return .today
    }

    public static func formatLocalTime(_ date: Date, in timeZone: TimeZone) -> String {
        PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "HH:mm",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: timeZone
        )
    }

    public static func formatRelativeOffset(minutes: Int, localeCode: String) -> String {
        if minutes == 0 {
            return RecipientTimezoneL10n.string("tz.offset.same", localeCode: localeCode)
        }
        let sign = minutes > 0 ? "+" : "-"
        let absMinutes = abs(minutes)
        if absMinutes % 60 == 0 {
            return "\(sign)\(absMinutes / 60)h"
        }
        let hours = Double(absMinutes) / 60.0
        return String(format: "%@%.1fh", locale: Locale(identifier: "en_US_POSIX"), sign, hours)
    }

    /// Searches the next 72 hours in 30-minute steps (>= now + 30 minutes) for the earliest polite send time:
    /// 1. Earliest slot where ALL resolved recipients are simultaneously in `.workingHours`.
    /// 2. If global span prevents simultaneous workday overlap, falls back to the earliest slot
    ///    where at least one currently impacted (`.quietHours` or `.weekend`) recipient enters `.workingHours`.
    public static func suggestNextPoliteSendTime(
        for entries: [RecipientTimezoneEntry],
        now: Date = Date()
    ) -> PoliteSendSuggestion? {
        let impacted = entries.filter { $0.courtesyStatus.needsCourtesyHint }
        guard !impacted.isEmpty else { return nil }

        let stepSeconds: TimeInterval = 1800
        let minStart = ceilToHalfHour(now.addingTimeInterval(stepSeconds))
        let horizon = now.addingTimeInterval(72 * 3600)

        var candidate = minStart
        while candidate <= horizon {
            if entries.allSatisfy({ courtesyStatus(at: candidate, in: $0.timeZone).status == .workingHours }) {
                return PoliteSendSuggestion(
                    targetDate: candidate,
                    reasonKey: "tz.suggest.reason.all_working",
                    impactedCount: impacted.count,
                    coveredRecipientNames: entries.map(\.displayLabel),
                    allRecipientsInWorkingHours: true
                )
            }
            candidate = candidate.addingTimeInterval(stepSeconds)
        }

        candidate = minStart
        while candidate <= horizon {
            let workingImpacted = impacted.filter {
                courtesyStatus(at: candidate, in: $0.timeZone).status == .workingHours
            }
            if !workingImpacted.isEmpty {
                return PoliteSendSuggestion(
                    targetDate: candidate,
                    reasonKey: "tz.suggest.reason.earliest_morning",
                    impactedCount: impacted.count,
                    coveredRecipientNames: workingImpacted.map(\.displayLabel),
                    allRecipientsInWorkingHours: false
                )
            }
            candidate = candidate.addingTimeInterval(stepSeconds)
        }

        return nil
    }

    /// Formats a short city/region label for a timezone using curated presets first, then IANA fallback.
    public static func shortCityName(for timeZone: TimeZone, localeCode: String) -> String {
        if let preset = RecipientTimezonePreset.preset(for: timeZone.identifier) {
            return RecipientTimezoneL10n.string(preset.l10nKey, localeCode: localeCode)
        }
        let parts = timeZone.identifier.split(separator: "/")
        if let last = parts.last {
            return String(last).replacingOccurrences(of: "_", with: " ")
        }
        return timeZone.identifier
    }

    // MARK: - Demo Seed Helpers

    public static func demoRecipientLine(localeCode: String) -> String {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return "佐藤健二 <kenji.sato@tokyo-design.jp>, Claire Bennett <claire@oxford-press.co.uk>, Maya Lin <maya.lin@bayarea-labs.com>"
        }
        return "Kenji Sato <kenji.sato@tokyo-design.jp>, Claire Bennett <claire@oxford-press.co.uk>, Maya Lin <maya.lin@bayarea-labs.com>"
    }

    public static func demoSeedOverrides(now: Date = Date()) -> [String: RecipientTimezoneOverride] {
        let sf = RecipientTimezoneOverride(
            scopeKey: "bayarea-labs.com",
            isDomainScope: true,
            timeZoneId: "America/Los_Angeles",
            updatedAt: now
        )
        return [sf.scopeKey: sf]
    }

    public static func demoSeedEntries(
        now: Date = Date(),
        localTimeZone: TimeZone = .current,
        localeCode: String = "en"
    ) -> [RecipientTimezoneEntry] {
        let line = demoRecipientLine(localeCode: localeCode)
        let overrides = demoSeedOverrides(now: now)
        let parsed = parseRecipients(to: line, cc: "", bcc: "")
        var entries: [RecipientTimezoneEntry] = []
        let localOffset = localTimeZone.secondsFromGMT(for: now)

        for recipient in parsed {
            guard let resolved = resolveTimeZone(
                email: recipient.email,
                domain: recipient.domain,
                overrides: overrides
            ) else { continue }
            let clock = courtesyStatus(at: now, in: resolved.timeZone)
            let dayOffset = computeDayOffset(at: now, in: resolved.timeZone, comparedTo: localTimeZone)
            let formatted = formatLocalTime(now, in: resolved.timeZone)
            let offsetMin = (resolved.timeZone.secondsFromGMT(for: now) - localOffset) / 60
            entries.append(
                RecipientTimezoneEntry(
                    email: recipient.email,
                    displayName: recipient.displayName,
                    domain: recipient.domain,
                    timeZone: resolved.timeZone,
                    confidence: resolved.confidence,
                    localTimeFormatted: formatted,
                    offsetMinutesFromLocal: offsetMin,
                    courtesyStatus: clock.status,
                    dayOffset: dayOffset,
                    localWeekdayIndex: clock.weekdayIndex,
                    needsHint: clock.status.needsCourtesyHint,
                    matchedOverrideKey: resolved.matchedOverrideKey
                )
            )
        }
        return entries
    }

    // MARK: - Private Helpers

    private static func inferTimeZoneIdFromCcTLD(domain: String) -> String? {
        for mapping in ccTldTimeZoneMap where domain.hasSuffix(mapping.suffix) {
            return mapping.timeZoneId
        }
        return nil
    }

    private static func ceilToHalfHour(_ date: Date) -> Date {
        let step: TimeInterval = 1800
        let ceiled = ceil(date.timeIntervalSince1970 / step) * step
        return Date(timeIntervalSince1970: ceiled)
    }

    private static func aggregateStripGroups(from entries: [RecipientTimezoneEntry]) -> [RecipientTimezoneStripGroup] {
        var order: [String] = []
        var grouped: [String: [RecipientTimezoneEntry]] = [:]

        for entry in entries {
            let key = "\(entry.domain)|\(entry.timeZone.identifier)"
            if grouped[key] == nil {
                order.append(key)
                grouped[key] = []
            }
            grouped[key]?.append(entry)
        }

        return order.compactMap { key in
            guard let items = grouped[key], let first = items.first else { return nil }
            let resolvedConfidence: RecipientTimezoneConfidence = items.contains(where: { $0.confidence == .confirmed })
                ? .confirmed
                : .estimated
            return RecipientTimezoneStripGroup(
                domain: first.domain,
                timeZone: first.timeZone,
                confidence: resolvedConfidence,
                localTimeFormatted: first.localTimeFormatted,
                offsetMinutesFromLocal: first.offsetMinutesFromLocal,
                courtesyStatus: first.courtesyStatus,
                dayOffset: first.dayOffset,
                entries: items
            )
        }
    }
}
