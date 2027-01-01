import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Test func tempMailLifecycleStateBoundaries() {
    let now: Int64 = 1_767_200_000
    let makeAlias: (Int64) -> TempAlias = { expiresAt in
        TempAlias(
            id: "a-\(expiresAt)",
            address: "user@temp.plume.local",
            domain: "temp.plume.local",
            note: nil,
            expiresAtTs: expiresAt,
            createdAtTs: now - 100,
            messageCount: 0
        )
    }

    #expect(TempMailHubOrganizer.lifecycleState(for: makeAlias(now + 601), nowTs: now) == .active)
    #expect(TempMailHubOrganizer.lifecycleState(for: makeAlias(now + 600), nowTs: now) == .expiringSoon)
    #expect(TempMailHubOrganizer.lifecycleState(for: makeAlias(now + 1), nowTs: now) == .expiringSoon)
    #expect(TempMailHubOrganizer.lifecycleState(for: makeAlias(now), nowTs: now) == .expired)
    #expect(TempMailHubOrganizer.lifecycleState(for: makeAlias(now - 5), nowTs: now) == .expired)
}

@Test func tempMailFilterMatchesAddressNoteAndSortsActiveFirst() {
    let now: Int64 = 1_767_200_000
    let aliases = [
        TempAlias(
            id: "expired-newer",
            address: "old-signup@temp.plume.local",
            domain: "temp.plume.local",
            note: "GitHub试用",
            expiresAtTs: now - 10,
            createdAtTs: now - 50,
            messageCount: 2
        ),
        TempAlias(
            id: "active-older",
            address: "alpha@temp.plume.local",
            domain: "temp.plume.local",
            note: "Acme Trial",
            expiresAtTs: now + 3600,
            createdAtTs: now - 200,
            messageCount: 1
        ),
        TempAlias(
            id: "expiring-newest",
            address: "Beta-Invite@temp.plume.local",
            domain: "temp.plume.local",
            note: "试用注册",
            expiresAtTs: now + 300,
            createdAtTs: now - 20,
            messageCount: 0
        ),
    ]

    let allSorted = TempMailHubOrganizer.filter(aliases, query: "", filter: .all, nowTs: now)
    #expect(allSorted.map(\.id) == ["expiring-newest", "active-older", "expired-newer"])

    let activeOnly = TempMailHubOrganizer.filter(aliases, query: "", filter: .active, nowTs: now)
    #expect(activeOnly.map(\.id) == ["active-older"])

    let expiringOnly = TempMailHubOrganizer.filter(aliases, query: "", filter: .expiringSoon, nowTs: now)
    #expect(expiringOnly.map(\.id) == ["expiring-newest"])

    let expiredOnly = TempMailHubOrganizer.filter(aliases, query: "", filter: .expired, nowTs: now)
    #expect(expiredOnly.map(\.id) == ["expired-newer"])

    // Case-insensitive address match
    let byAddress = TempMailHubOrganizer.filter(aliases, query: "beta-invite", filter: .all, nowTs: now)
    #expect(byAddress.map(\.id) == ["expiring-newest"])

    // Case-insensitive ASCII note match
    let byAsciiNote = TempMailHubOrganizer.filter(aliases, query: "acme", filter: .active, nowTs: now)
    #expect(byAsciiNote.map(\.id) == ["active-older"])

    // CJK note match across active + expired
    let byCjkNote = TempMailHubOrganizer.filter(aliases, query: "试用", filter: .all, nowTs: now)
    #expect(byCjkNote.map(\.id) == ["expiring-newest", "expired-newer"])
}

@Test func tempMailCountsAndExpiredAliasesAggregation() {
    let now: Int64 = 1_767_200_000
    let aliases = [
        TempAlias(id: "1", address: "a@t.dev", domain: "t.dev", note: nil, expiresAtTs: now + 1800, createdAtTs: now - 10, messageCount: 0),
        TempAlias(id: "2", address: "b@t.dev", domain: "t.dev", note: nil, expiresAtTs: now + 600, createdAtTs: now - 20, messageCount: 1),
        TempAlias(id: "3", address: "c@t.dev", domain: "t.dev", note: nil, expiresAtTs: now, createdAtTs: now - 30, messageCount: 0),
        TempAlias(id: "4", address: "d@t.dev", domain: "t.dev", note: nil, expiresAtTs: now - 90, createdAtTs: now - 15, messageCount: 2),
    ]

    let counts = TempMailHubOrganizer.counts(for: aliases, nowTs: now)
    #expect(counts == TempAliasLifecycleCounts(total: 4, active: 1, expiringSoon: 1, expired: 2))
    #expect(counts.count(for: .all) == 4)
    #expect(counts.count(for: .active) == 1)
    #expect(counts.count(for: .expiringSoon) == 1)
    #expect(counts.count(for: .expired) == 2)

    let expired = TempMailHubOrganizer.expiredAliases(in: aliases, nowTs: now)
    #expect(expired.map(\.id) == ["4", "3"])
}

@Test func tempMailLatestOtpMessageIgnoresBlankAndPicksNewest() {
    let now: Int64 = 1_767_200_000
    let messages = [
        TempMessage(
            id: "m1",
            aliasId: "a1",
            fromAddr: "auth@one.dev",
            subject: "Older code",
            textBody: "Code 111222",
            htmlBody: nil,
            otpCode: "111222",
            receivedAtTs: now - 300
        ),
        TempMessage(
            id: "m2",
            aliasId: "a1",
            fromAddr: "news@two.dev",
            subject: "No code",
            textBody: "Welcome",
            htmlBody: nil,
            otpCode: "   \n ",
            receivedAtTs: now - 10
        ),
        TempMessage(
            id: "m3",
            aliasId: "a1",
            fromAddr: "auth@three.dev",
            subject: "Newest code",
            textBody: "Code 619402",
            htmlBody: nil,
            otpCode: " 619402 ",
            receivedAtTs: now - 60
        ),
        TempMessage(
            id: "m4",
            aliasId: "a1",
            fromAddr: "digest@four.dev",
            subject: "Nil code",
            textBody: "Hello",
            htmlBody: nil,
            otpCode: nil,
            receivedAtTs: now - 5
        ),
    ]

    let latest = TempMailHubOrganizer.latestOtpMessage(in: messages)
    #expect(latest?.id == "m3")
    #expect(latest.flatMap(TempMailHubOrganizer.normalizedOtpCode(for:)) == "619402")
    #expect(TempMailHubOrganizer.latestOtpMessage(in: [messages[1], messages[3]]) == nil)
}

@Test func tempMailCountdownTextFormatsEnAndZh() {
    let now: Int64 = 1_767_200_000
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now, nowTs: now, localeCode: "en") == "Expired")
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now, nowTs: now, localeCode: "zh-Hans") == "已过期")

    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 45, nowTs: now, localeCode: "en") == "<1m left")
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 45, nowTs: now, localeCode: "zh-Hans") == "不足 1 分钟")

    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 180, nowTs: now, localeCode: "en") == "3m left")
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 180, nowTs: now, localeCode: "zh-Hans") == "剩 3 分钟")

    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 2520, nowTs: now, localeCode: "en") == "42m left")
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 2520, nowTs: now, localeCode: "zh-Hans") == "剩 42 分钟")

    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 5400, nowTs: now, localeCode: "en") == "1h 30m left")
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 5400, nowTs: now, localeCode: "zh-Hans") == "剩 1 小时 30 分钟")

    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 86_400, nowTs: now, localeCode: "en") == "1d left")
    #expect(TempMailHubOrganizer.countdownText(expiresAtTs: now + 86_400, nowTs: now, localeCode: "zh-Hans") == "剩 1 天")
}

@Test func tempMailHubPreferencesStorePersistsAndIsolatesDemoMode() {
    let suiteName = "plume.tests.tempmail.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    // Default value is true
    let storeA = TempMailHubPreferencesStore(defaults: defaults, demoMode: false)
    #expect(storeA.autoCopyOnCreate == true)

    // Persists false across instances when not in demo mode
    storeA.autoCopyOnCreate = false
    let storeB = TempMailHubPreferencesStore(defaults: defaults, demoMode: false)
    #expect(storeB.autoCopyOnCreate == false)

    // Demo mode starts from current default (or true) and never mutates underlying UserDefaults
    let demoStore = TempMailHubPreferencesStore(defaults: defaults, demoMode: true)
    demoStore.autoCopyOnCreate = true
    #expect(demoStore.autoCopyOnCreate == true)

    let storeC = TempMailHubPreferencesStore(defaults: defaults, demoMode: false)
    #expect(storeC.autoCopyOnCreate == false)
}

@Test func tempMailHubL10nEnAndZhParity() {
    let enKeys = Set(TempMailHubL10n.enTable.keys)
    let zhKeys = Set(TempMailHubL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = TempMailHubL10n.enTable[key]!
        let zhVal = TempMailHubL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    for filter in TempAliasFilter.allCases {
        #expect(!filter.localizedTitle(localeCode: "en").isEmpty)
        #expect(!filter.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}

@Test func tempMailDemoShowcaseCoversLifecycleStatesAndOtp() {
    let now: Int64 = 1_767_200_000
    let demoAliases = TempMailHubOrganizer.demoShowcaseAliases(nowTs: now)
    let counts = TempMailHubOrganizer.counts(for: demoAliases, nowTs: now)
    #expect(counts.expiringSoon >= 1)
    #expect(counts.expired >= 1)

    let expiring = demoAliases.first { TempMailHubOrganizer.lifecycleState(for: $0, nowTs: now) == .expiringSoon }
    #expect(expiring != nil)
    if let expiring {
        let msgs = TempMailHubOrganizer.demoShowcaseMessages(for: expiring.id, nowTs: now)
        #expect(TempMailHubOrganizer.latestOtpMessage(in: msgs) != nil)
    }
}
