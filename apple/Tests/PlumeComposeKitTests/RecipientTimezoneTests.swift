import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("RecipientTimezoneAdvisor")
struct RecipientTimezoneTests {
    private static func makeUTCDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0
    ) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return cal.date(from: comps)!
    }

    private static func extractFormatSpecifiers(_ template: String) -> [String] {
        var result: [String] = []
        var i = template.startIndex
        while i < template.endIndex {
            if template[i] == "%" {
                let next = template.index(after: i)
                if next < template.endIndex {
                    if template[next] == "%" {
                        i = template.index(after: next)
                        continue
                    }
                    var cursor = next
                    var token = "%"
                    while cursor < template.endIndex,
                          template[cursor].isNumber || template[cursor] == "$" || template[cursor] == "l" {
                        token.append(template[cursor])
                        cursor = template.index(after: cursor)
                    }
                    if cursor < template.endIndex {
                        token.append(template[cursor])
                        result.append(token)
                        i = template.index(after: cursor)
                        continue
                    }
                }
            }
            i = template.index(after: i)
        }
        return result
    }

    // MARK: - Slice 1: Parsing & Resolution Priority

    @Test("Parses RFC 5322 recipients across To/Cc/Bcc with deduplication and invalid filtering")
    func parsesAndDeduplicatesRecipients() {
        let parsed = RecipientTimezoneEngine.parseRecipients(
            to: "\"Sato, Kenji\" <Kenji@Studio.JP>, claire@partner.co.uk; invalid-email",
            cc: "KENJI@studio.jp, Maya Lin <maya@bayarea-labs.com>",
            bcc: "hans@berlin.de; \"\" <bad@>"
        )

        #expect(parsed.count == 4)
        #expect(parsed.map(\.email) == [
            "kenji@studio.jp",
            "claire@partner.co.uk",
            "maya@bayarea-labs.com",
            "hans@berlin.de",
        ])
        #expect(parsed[0].displayName == "Sato, Kenji")
        #expect(parsed[0].domain == "studio.jp")
        #expect(parsed[2].displayName == "Maya Lin")
    }

    @Test("Applies priority matrix: email override > domain override > conservative ccTLD > ignore generic")
    func resolvesTimezoneWithStrictPriorityAndNoGenericGuessing() {
        let overrides: [String: RecipientTimezoneOverride] = [
            "kenji@studio.jp": RecipientTimezoneOverride(
                scopeKey: "kenji@studio.jp",
                isDomainScope: false,
                timeZoneId: "America/New_York"
            ),
            "studio.jp": RecipientTimezoneOverride(
                scopeKey: "studio.jp",
                isDomainScope: true,
                timeZoneId: "Europe/London"
            ),
            "acme.com": RecipientTimezoneOverride(
                scopeKey: "acme.com",
                isDomainScope: true,
                timeZoneId: "America/Los_Angeles"
            ),
        ]

        let emailOverride = RecipientTimezoneEngine.resolveTimeZone(
            email: "kenji@studio.jp",
            domain: "studio.jp",
            overrides: overrides
        )
        #expect(emailOverride?.timeZone.identifier == "America/New_York")
        #expect(emailOverride?.confidence == .confirmed)

        let domainOverride = RecipientTimezoneEngine.resolveTimeZone(
            email: "yumi@studio.jp",
            domain: "studio.jp",
            overrides: overrides
        )
        #expect(domainOverride?.timeZone.identifier == "Europe/London")
        #expect(domainOverride?.confidence == .confirmed)

        let acmeOverride = RecipientTimezoneEngine.resolveTimeZone(
            email: "alex@acme.com",
            domain: "acme.com",
            overrides: overrides
        )
        #expect(acmeOverride?.timeZone.identifier == "America/Los_Angeles")
        #expect(acmeOverride?.confidence == .confirmed)

        let uk = RecipientTimezoneEngine.resolveTimeZone(email: "a@firm.co.uk", domain: "firm.co.uk", overrides: [:])
        #expect(uk?.timeZone.identifier == "Europe/London")
        #expect(uk?.confidence == .estimated)

        let au = RecipientTimezoneEngine.resolveTimeZone(email: "b@firm.com.au", domain: "firm.com.au", overrides: [:])
        #expect(au?.timeZone.identifier == "Australia/Sydney")
        #expect(au?.confidence == .estimated)

        #expect(RecipientTimezoneEngine.resolveTimeZone(email: "x@startup.io", domain: "startup.io", overrides: [:]) == nil)
        #expect(RecipientTimezoneEngine.resolveTimeZone(email: "y@gmail.com", domain: "gmail.com", overrides: [:]) == nil)
        #expect(RecipientTimezoneEngine.resolveTimeZone(email: "z@example.org", domain: "example.org", overrides: [:]) == nil)
    }

    // MARK: - Slice 2: Clock, Courtesy Status, Day Offset, Grouping & Polite Send Solver

    @Test("Evaluates HH:mm, dayOffset, DST offset, courtesy statuses, filtering, and domain grouping")
    func evaluatesClocksCourtesyStatusesDayOffsetsAndGrouping() {
        // 2027-07-06 (Tuesday in summer DST): 14:30 UTC
        // Shanghai (UTC+8): 22:30 Tue -> quietHours
        // London (BST UTC+1): 15:30 Tue -> workingHours
        // New York (EDT UTC-4): 10:30 Tue -> workingHours
        // Tokyo (UTC+9): 23:30 Tue -> quietHours
        // If sender local is Asia/Shanghai (22:30 Tue 2027-07-06):
        //   - San Francisco (PDT UTC-7): 07:30 Tue -> same day (.today), offset -15h, quietHours
        //   - Sydney (AEST UTC+10): 00:30 Wed -> next day (.tomorrow), offset +2h, quietHours
        //   - Shanghai (.cn) un-overridden -> same UTC offset as sender, filtered out!
        //   - Explicit override on local@local.cn -> included because explicitly overridden!
        let now = Self.makeUTCDate(year: 2027, month: 7, day: 6, hour: 14, minute: 30)
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        let overrides: [String: RecipientTimezoneOverride] = [
            "maya@bayarea.com": RecipientTimezoneOverride(
                scopeKey: "maya@bayarea.com",
                isDomainScope: false,
                timeZoneId: "America/Los_Angeles"
            ),
            "local@local.cn": RecipientTimezoneOverride(
                scopeKey: "local@local.cn",
                isDomainScope: false,
                timeZoneId: "Asia/Shanghai"
            ),
        ]

        let evaluation = RecipientTimezoneEngine.evaluate(
            to: "Claire <claire@firm.co.uk>, Arthur <arthur@firm.co.uk>, Maya <maya@bayarea.com>",
            cc: "liam@sydney.com.au, ignored@local.cn, local@local.cn",
            bcc: "",
            overrides: overrides,
            now: now,
            localTimeZone: shanghai
        )

        #expect(evaluation.entries.count == 5)
        #expect(!evaluation.entries.contains(where: { $0.email == "ignored@local.cn" }))
        #expect(evaluation.entries.contains(where: { $0.email == "local@local.cn" }))

        let claire = evaluation.entries.first { $0.email == "claire@firm.co.uk" }!
        #expect(claire.localTimeFormatted == "15:30")
        #expect(claire.courtesyStatus == .workingHours)
        #expect(claire.dayOffset == .today)
        #expect(claire.offsetMinutesFromLocal == -420) // BST +1 vs Shanghai +8 = -7h
        #expect(claire.needsHint == false)

        let sydney = evaluation.entries.first { $0.email == "liam@sydney.com.au" }!
        #expect(sydney.localTimeFormatted == "00:30")
        #expect(sydney.dayOffset == .tomorrow)
        #expect(sydney.courtesyStatus == .quietHours)
        #expect(sydney.offsetMinutesFromLocal == 120)
        #expect(sydney.needsHint == true)

        // Two @firm.co.uk recipients aggregate into one strip group with count == 2
        let ukGroup = evaluation.groups.first { $0.domain == "firm.co.uk" }
        #expect(ukGroup?.count == 2)
    }

    @Test("Classifies all four courtesy statuses including earlyEvening and weekend boundaries")
    func classifiesAllFourCourtesyStatusesAndYesterdayOffset() {
        // 2027-01-05 (Tuesday): 01:00 UTC ->
        //   Tokyo (UTC+9): 10:00 Tue (workingHours)
        //   San Francisco (PST UTC-8): 17:00 Mon 2027-01-04 (workingHours, yesterday vs Tokyo)
        //   New York (EST UTC-5): 20:00 Mon 2027-01-04 (earlyEvening, yesterday vs Tokyo)
        let tuesdayEarlyUTC = Self.makeUTCDate(year: 2027, month: 1, day: 5, hour: 1, minute: 0)
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        let overrides: [String: RecipientTimezoneOverride] = [
            "ny@example.com": RecipientTimezoneOverride(scopeKey: "ny@example.com", isDomainScope: false, timeZoneId: "America/New_York"),
            "sf@example.com": RecipientTimezoneOverride(scopeKey: "sf@example.com", isDomainScope: false, timeZoneId: "America/Los_Angeles"),
        ]
        let eval = RecipientTimezoneEngine.evaluate(
            to: "ny@example.com, sf@example.com",
            cc: "",
            bcc: "",
            overrides: overrides,
            now: tuesdayEarlyUTC,
            localTimeZone: tokyo
        )
        let ny = eval.entries.first { $0.email == "ny@example.com" }!
        #expect(ny.localTimeFormatted == "20:00")
        #expect(ny.courtesyStatus == .earlyEvening)
        #expect(ny.dayOffset == .yesterday)
        #expect(ny.needsHint == false)
        // Early evening alone does NOT trigger polite send suggestion
        #expect(eval.suggestion == nil)

        // Weekend check: 2027-01-09 is Saturday 12:00 UTC -> London 12:00 Sat -> .weekend
        let saturdayUTC = Self.makeUTCDate(year: 2027, month: 1, day: 9, hour: 12, minute: 0)
        let weekendEval = RecipientTimezoneEngine.evaluate(
            to: "claire@firm.co.uk",
            cc: "",
            bcc: "",
            overrides: [:],
            now: saturdayUTC,
            localTimeZone: tokyo
        )
        #expect(weekendEval.entries.first?.courtesyStatus == .weekend)
        #expect(weekendEval.entries.first?.localWeekdayIndex == 7)
        #expect(weekendEval.entries.first?.needsHint == true)
    }

    @Test("Suggests next weekday 09:00 for single quietHours recipient and Monday 09:00 across weekend")
    func suggestsNextPoliteSendTimeForNightAndWeekend() {
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!

        // Monday 2027-01-04 22:15 Tokyo = 13:15 UTC -> next workday morning is Tue 2027-01-05 09:00 Tokyo = 00:00 UTC
        let mondayNightTokyoUTC = Self.makeUTCDate(year: 2027, month: 1, day: 4, hour: 13, minute: 15)
        let nightEval = RecipientTimezoneEngine.evaluate(
            to: "kenji@studio.jp",
            cc: "",
            bcc: "",
            overrides: [:],
            now: mondayNightTokyoUTC,
            localTimeZone: shanghai
        )
        let expectedTueMorningUTC = Self.makeUTCDate(year: 2027, month: 1, day: 5, hour: 0, minute: 0)
        #expect(nightEval.suggestion?.targetDate == expectedTueMorningUTC)
        #expect(nightEval.suggestion?.allRecipientsInWorkingHours == true)
        #expect(nightEval.suggestion?.impactedCount == 1)

        // Friday 2027-01-08 22:00 London = 22:00 UTC -> next workday morning is Mon 2027-01-11 09:00 UTC
        let fridayNightLondonUTC = Self.makeUTCDate(year: 2027, month: 1, day: 8, hour: 22, minute: 0)
        let weekendEval = RecipientTimezoneEngine.evaluate(
            to: "claire@firm.co.uk",
            cc: "",
            bcc: "",
            overrides: [:],
            now: fridayNightLondonUTC,
            localTimeZone: shanghai
        )
        let expectedMonMorningUTC = Self.makeUTCDate(year: 2027, month: 1, day: 11, hour: 9, minute: 0)
        #expect(weekendEval.suggestion?.targetDate == expectedMonMorningUTC)
        #expect(weekendEval.suggestion?.allRecipientsInWorkingHours == true)
    }

    @Test("Handles simultaneous multi-recipient overlap and global-span fallback")
    func handlesMultiRecipientOverlapAndGlobalSpanFallback() {
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        // Tue 2027-01-05 19:00 UTC:
        //   London (UTC+0): 19:00 Tue (earlyEvening)
        //   New York (UTC-5): 14:00 Tue (workingHours)
        //   Wait -> make both quiet/working with overlap:
        //   At 05:00 UTC Wed 2027-01-06: London = 05:00 (quiet), Berlin (UTC+1) = 06:00 (quiet), New York (UTC-5) = 00:00 (quiet).
        //   Simultaneous working hours: London 14:00 / Berlin 15:00 / New York 09:00 = 14:00 UTC!
        let fiveAmUTC = Self.makeUTCDate(year: 2027, month: 1, day: 6, hour: 5, minute: 0)
        let overrides: [String: RecipientTimezoneOverride] = [
            "ny@example.com": RecipientTimezoneOverride(scopeKey: "ny@example.com", isDomainScope: false, timeZoneId: "America/New_York"),
        ]
        let overlapEval = RecipientTimezoneEngine.evaluate(
            to: "claire@firm.co.uk, hans@firm.de, ny@example.com",
            cc: "",
            bcc: "",
            overrides: overrides,
            now: fiveAmUTC,
            localTimeZone: shanghai
        )
        let expectedOverlapUTC = Self.makeUTCDate(year: 2027, month: 1, day: 6, hour: 14, minute: 0)
        #expect(overlapEval.suggestion?.allRecipientsInWorkingHours == true)
        #expect(overlapEval.suggestion?.targetDate == expectedOverlapUTC)

        // Global impossible span: Tokyo (UTC+9) + London (UTC+0) + San Francisco (PST UTC-8)
        // At 05:00 UTC Wed 2027-01-06:
        //   Tokyo = 14:00 Wed (working), London = 05:00 Wed (quiet), SF = 21:00 Tue (quiet)
        //   Earliest impacted morning >= now+30m: London enters 09:00 Wed at 09:00 UTC
        let globalOverrides: [String: RecipientTimezoneOverride] = [
            "maya@sf.com": RecipientTimezoneOverride(scopeKey: "maya@sf.com", isDomainScope: false, timeZoneId: "America/Los_Angeles"),
        ]
        let globalEval = RecipientTimezoneEngine.evaluate(
            to: "kenji@studio.jp, claire@firm.co.uk, maya@sf.com",
            cc: "",
            bcc: "",
            overrides: globalOverrides,
            now: fiveAmUTC,
            localTimeZone: shanghai
        )
        let expectedLondonMorningUTC = Self.makeUTCDate(year: 2027, month: 1, day: 6, hour: 9, minute: 0)
        #expect(globalEval.suggestion?.allRecipientsInWorkingHours == false)
        #expect(globalEval.suggestion?.targetDate == expectedLondonMorningUTC)
        #expect((globalEval.suggestion?.targetDate.timeIntervalSince(fiveAmUTC) ?? 0) >= 1800)
    }

    // MARK: - Slice 3: RecipientTimezoneStore Persistence & Demo Isolation

    @Test("Persists overrides in UserDefaults and keeps --demo mode strictly memory-isolated")
    func storePersistsOverridesAndIsolatesDemoMode() {
        let suiteName = "plume.test.recipientTimezone.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = RecipientTimezoneStore(userDefaults: defaults, isDemoMode: false, commandLineArguments: [])
        store.setOverride(emailOrDomain: "Maya@BayArea-Labs.com", isDomain: false, timeZoneId: "America/Los_Angeles")
        store.setOverride(emailOrDomain: "@Acme.com", isDomain: true, timeZoneId: "America/New_York")

        let reloaded = RecipientTimezoneStore(userDefaults: defaults, isDemoMode: false, commandLineArguments: [])
        let map = reloaded.overridesMap()
        #expect(map["maya@bayarea-labs.com"]?.timeZoneId == "America/Los_Angeles")
        #expect(map["maya@bayarea-labs.com"]?.isDomainScope == false)
        #expect(map["acme.com"]?.timeZoneId == "America/New_York")
        #expect(map["acme.com"]?.isDomainScope == true)

        // Demo store must NOT read or write UserDefaults
        let demoStore = RecipientTimezoneStore(userDefaults: defaults, isDemoMode: true, commandLineArguments: [])
        #expect(demoStore.allOverrides().isEmpty)
        demoStore.setOverride(emailOrDomain: "demo@example.com", isDomain: false, timeZoneId: "Europe/Paris")
        #expect(demoStore.overridesMap()["demo@example.com"]?.timeZoneId == "Europe/Paris")
        #expect(reloaded.overridesMap()["demo@example.com"] == nil)

        reloaded.removeOverride(scopeKey: "maya@bayarea-labs.com")
        #expect(reloaded.overridesMap()["maya@bayarea-labs.com"] == nil)
        #expect(reloaded.overridesMap()["acme.com"] != nil)

        reloaded.clearAll()
        #expect(reloaded.allOverrides().isEmpty)
    }

    // MARK: - Slice 4: Bilingual L10n Parity & Demo Seed

    @Test("RecipientTimezoneL10n has 100% EN and ZH-Hans key and placeholder parity, plus demo seed")
    func l10nParityAndDemoSeed() {
        let enKeys = Set(RecipientTimezoneL10n.enTable.keys)
        let zhKeys = Set(RecipientTimezoneL10n.zhHansTable.keys)

        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)
        #expect(RecipientTimezoneL10n.allKeys == enKeys)

        for key in enKeys.sorted() {
            let enVal = RecipientTimezoneL10n.enTable[key] ?? ""
            let zhVal = RecipientTimezoneL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(Self.extractFormatSpecifiers(enVal) == Self.extractFormatSpecifiers(zhVal))
        }

        for preset in RecipientTimezonePreset.curated {
            #expect(enKeys.contains(preset.l10nKey))
            #expect(TimeZone(identifier: preset.timeZoneId) != nil)
        }

        let demoLine = RecipientTimezoneEngine.demoRecipientLine(localeCode: "en")
        let demoEntries = RecipientTimezoneEngine.demoSeedEntries(
            now: Self.makeUTCDate(year: 2027, month: 1, day: 5, hour: 14, minute: 0),
            localTimeZone: TimeZone(identifier: "Asia/Shanghai")!
        )
        #expect(!demoLine.isEmpty)
        #expect(demoEntries.count == 3)
        #expect(Set(demoEntries.map(\.timeZoneId)) == ["Asia/Tokyo", "Europe/London", "America/Los_Angeles"])
    }
}
