import Foundation
import Testing
@testable import PlumeModels

@Test func recurringScheduleCodableRoundTripMatchesRustSnakeCase() throws {
    let original = RecurringSchedule(
        id: "sched-1",
        accountId: "work",
        title: "Weekly Standup",
        to: [EmailAddress(name: "Team", address: "team@example.com")],
        cc: [EmailAddress(name: nil, address: "lead@example.com")],
        bcc: [],
        subject: "Monday Agenda",
        textBody: "Please share updates.",
        cadence: .biweekly,
        hour: 9,
        minute: 30,
        tzOffsetMinutes: 480,
        weekday: 1,
        dayOfMonth: nil,
        enabled: true,
        nextRunTs: 1_700_000_000,
        endAtTs: 1_800_000_000,
        maxRuns: 10,
        runCount: 2,
        lastRunTs: 1_699_000_000,
        lastOutboxId: "outbox-99",
        createdAtTs: 1_698_000_000,
        updatedAtTs: 1_699_000_000
    )

    let data = try JSONEncoder().encode(original)
    let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    #expect(json?["account_id"] as? String == "work")
    #expect(json?["text_body"] as? String == "Please share updates.")
    #expect(json?["tz_offset_minutes"] as? Int == 480)
    #expect(json?["max_runs"] as? Int == 10)
    #expect(json?["last_outbox_id"] as? String == "outbox-99")

    let decoded = try JSONDecoder().decode(RecurringSchedule.self, from: data)
    #expect(decoded == original)
}

@Test func recurringRunEntryCodableRoundTrip() throws {
    let entry = RecurringRunEntry(
        id: "run-1",
        scheduleId: "sched-1",
        scheduledForTs: 1_700_000_000,
        outboxId: "outbox-1",
        status: .enqueued,
        createdAtTs: 1_700_000_005
    )

    let data = try JSONEncoder().encode(entry)
    let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    #expect(json?["schedule_id"] as? String == "sched-1")
    #expect(json?["outbox_id"] as? String == "outbox-1")
    #expect(json?["status"] as? String == "enqueued")

    let decoded = try JSONDecoder().decode(RecurringRunEntry.self, from: data)
    #expect(decoded == entry)
}

@Test func recurringValidationEmailParsingAndFormatting() {
    let parsed = RecurringSchedule.parseEmailList("Alice <alice@a.com>, bob@b.com; \"Carol\" <carol@c.com>")
    #expect(parsed.count == 3)
    #expect(parsed[0].name == "Alice")
    #expect(parsed[0].address == "alice@a.com")
    #expect(parsed[1].name == nil)
    #expect(parsed[1].address == "bob@b.com")
    #expect(parsed[2].name == "Carol")
    #expect(RecurringSchedule.formatEmailList(parsed) == "alice@a.com, bob@b.com, carol@c.com")

    var sched = RecurringSchedule(
        accountId: "work",
        title: "Valid",
        to: parsed,
        subject: "Subject",
        cadence: .weekly,
        hour: 9,
        minute: 5,
        tzOffsetMinutes: 480,
        weekday: 1
    )
    #expect(sched.validationError(localeCode: "en") == nil)
    #expect(sched.formattedTime == "09:05")
    #expect(sched.formattedTimezoneOffset == "UTC+08:00")

    sched.to = []
    #expect(sched.validationError(localeCode: "en") != nil)
    sched.to = [EmailAddress(address: "bad-address")]
    #expect(sched.validationError(localeCode: "zh-Hans") != nil)
    sched.to = parsed
    sched.hour = 25
    #expect(sched.validationError(localeCode: "en") != nil)
    sched.hour = 9
    sched.tzOffsetMinutes = 999
    #expect(sched.validationError(localeCode: "en") != nil)
    sched.tzOffsetMinutes = -300
    #expect(sched.formattedTimezoneOffset == "UTC-05:00")

    // Countdown labels
    sched.enabled = true
    sched.nextRunTs = 1_000 + 45 * 60
    #expect(sched.countdownLabel(nowTs: 1_000, localeCode: "en").contains("45"))
    sched.nextRunTs = 1_000 + 26 * 3_600
    #expect(sched.countdownLabel(nowTs: 1_000, localeCode: "zh-Hans").contains("1"))
    sched.enabled = false
    #expect(!sched.countdownLabel(nowTs: 1_000, localeCode: "en").isEmpty)
}

@Test func recurringEmailL10nHas100PercentEnZhKeyAndFormatParity() throws {
    let enKeys = Set(RecurringEmailL10n.enTable.keys)
    let zhKeys = Set(RecurringEmailL10n.zhHansTable.keys)

    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let formatRegex = try NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|ld|d|@|f|\\.\\d+f)")

    for key in enKeys.sorted() {
        let enVal = try #require(RecurringEmailL10n.enTable[key])
        let zhVal = try #require(RecurringEmailL10n.zhHansTable[key])
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enSpecs = formatRegex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal)).map {
            String(enVal[Range($0.range, in: enVal)!])
        }
        let zhSpecs = formatRegex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal)).map {
            String(zhVal[Range($0.range, in: zhVal)!])
        }
        #expect(enSpecs == zhSpecs, "Format specifier mismatch for key \(key): EN=\(enSpecs) ZH=\(zhSpecs)")
    }

    for cadence in RecurrenceCadence.allCases {
        #expect(!cadence.localizedTitle(localeCode: "en").hasPrefix("rec."))
        #expect(!cadence.localizedTitle(localeCode: "zh-Hans").hasPrefix("rec."))
    }
    for status in RecurringRunStatus.allCases {
        #expect(!status.localizedTitle(localeCode: "en").hasPrefix("rec."))
        #expect(!status.localizedTitle(localeCode: "zh-Hans").hasPrefix("rec."))
    }
}
