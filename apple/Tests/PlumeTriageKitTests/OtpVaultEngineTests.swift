import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

private func makeOtpMessage(
    id: String,
    dateTs: Int64,
    isRead: Bool,
    otpCode: String? = "482910",
    otpService: String? = "GitHub",
    senderName: String = "GitHub",
    senderAddress: String = "noreply@github.com"
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "gmail",
        folderPath: "INBOX",
        uid: 101,
        messageIdHeader: "<\(id)@example.com>",
        threadId: "thread-\(id)",
        subject: "Verification code \(otpCode ?? "")",
        from: EmailAddress(name: senderName, address: senderAddress),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@gmail.com")],
        dateTs: dateTs,
        snippet: "Your verification code is \(otpCode ?? "")",
        isRead: isRead,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        otpCode: otpCode,
        otpService: otpService
    )
}

@Test func otpVaultL10nEnAndZhParity() {
    let enKeys = Set(OtpVaultL10n.enTable.keys)
    let zhKeys = Set(OtpVaultL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = OtpVaultL10n.enTable[key]!
        let zhVal = OtpVaultL10n.zhHansTable[key]!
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

    #expect(OtpVaultL10n.format("otp.vault.clean_expired", localeCode: "en", Int64(3)) == "Archive Older (3)")
    #expect(OtpVaultL10n.format("otp.vault.clean_expired", localeCode: "zh-Hans", Int64(3)) == "归档旧信 (3)")
}

@Test func classifyFreshRecentExpiredBoundariesAndFutureClamping() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    // Future timestamps clamp to age 0 -> fresh if unread, recent if read
    #expect(OtpVaultEngine.classify(dateTs: nowTs + 300, isRead: false, now: now) == .fresh)
    #expect(OtpVaultEngine.classify(dateTs: nowTs + 300, isRead: true, now: now) == .recent)
    #expect(OtpVaultEngine.remainingFreshProgress(dateTs: nowTs + 300, isRead: false, now: now) == 1.0)

    // Exact 15m (900s) boundary
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 900, isRead: false, now: now) == .fresh)
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 900, isRead: true, now: now) == .recent)
    #expect(OtpVaultEngine.remainingFreshProgress(dateTs: nowTs - 900, isRead: false, now: now) == 0.0)

    // 15m + 1s (901s): unread becomes recent, read becomes expired
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 901, isRead: false, now: now) == .recent)
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 901, isRead: true, now: now) == .expired)
    #expect(OtpVaultEngine.remainingFreshProgress(dateTs: nowTs - 901, isRead: false, now: now) == 0.0)

    // Exact 60m (3600s) boundary for unread -> recent; 3601s -> expired
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 3600, isRead: false, now: now) == .recent)
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 3601, isRead: false, now: now) == .expired)
    #expect(OtpVaultEngine.classify(dateTs: nowTs - 3600, isRead: true, now: now) == .expired)

    // Mid-window progress check (450s elapsed out of 900s -> 0.5)
    #expect(OtpVaultEngine.remainingFreshProgress(dateTs: nowTs - 450, isRead: false, now: now) == 0.5)
}

@Test func filterSortAndCountsMatchDemoScenarioDeterministically() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let github = makeOtpMessage(id: "gmail:INBOX:101", dateTs: nowTs - 120, isRead: false, otpCode: "482910", otpService: "GitHub")
    let aliyun = makeOtpMessage(id: "work:INBOX:202", dateTs: nowTs - 1800, isRead: false, otpCode: "739204", otpService: "阿里云")
    let apple = makeOtpMessage(id: "icloud:INBOX:301", dateTs: nowTs - 7200, isRead: true, otpCode: "839201", otpService: "Apple")
    let readFresh = makeOtpMessage(id: "gmail:INBOX:105", dateTs: nowTs - 60, isRead: true, otpCode: "112233", otpService: "Stripe")

    let input = [apple, aliyun, readFresh, github]
    let counts = OtpVaultEngine.counts(input, now: now)
    #expect(counts == OtpBucketCounts(total: 4, fresh: 1, recent: 2, expired: 1))
    #expect(counts.active == 3)
    #expect(counts.count(for: .all) == 4)
    #expect(counts.count(for: .active) == 3)
    #expect(counts.count(for: .expired) == 1)

    // activeFirst puts fresh (github) ahead of readFresh even though readFresh is 60s newer!
    let activeFirst = OtpVaultEngine.filterAndSort(input, filter: .all, sort: .activeFirst, now: now)
    #expect(activeFirst.map(\.id) == ["gmail:INBOX:101", "gmail:INBOX:105", "work:INBOX:202", "icloud:INBOX:301"])

    let activeOnly = OtpVaultEngine.filterAndSort(input, filter: .active, sort: .activeFirst, now: now)
    #expect(activeOnly.map(\.id) == ["gmail:INBOX:101", "gmail:INBOX:105", "work:INBOX:202"])

    let expiredOnly = OtpVaultEngine.filterAndSort(input, filter: .expired, sort: .activeFirst, now: now)
    #expect(expiredOnly.map(\.id) == ["icloud:INBOX:301"])

    let newest = OtpVaultEngine.filterAndSort(input, filter: .all, sort: .newest, now: now)
    #expect(newest.map(\.id) == ["gmail:INBOX:105", "gmail:INBOX:101", "work:INBOX:202", "icloud:INBOX:301"])
}

@Test func formatCodeForDisplayAndHeroSelectionPriority() {
    #expect(OtpVaultEngine.formatCodeForDisplay("482910") == "482 910")
    #expect(OtpVaultEngine.formatCodeForDisplay(" 482910 \n") == "482 910")
    #expect(OtpVaultEngine.formatCodeForDisplay("12345678") == "1234 5678")
    #expect(OtpVaultEngine.formatCodeForDisplay("1234") == "1234")
    #expect(OtpVaultEngine.formatCodeForDisplay("12345") == "12345")
    #expect(OtpVaultEngine.formatCodeForDisplay("AB12CD") == "AB12CD")
    #expect(OtpVaultEngine.formatCodeForDisplay("G-482910") == "G-482910")

    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let emptyFresh = makeOtpMessage(id: "empty", dateTs: nowTs - 10, isRead: false, otpCode: "   ", otpService: "Empty")
    let recentRead = makeOtpMessage(id: "recent", dateTs: nowTs - 30, isRead: true, otpCode: "998877", otpService: "Linear")
    let freshGitHub = makeOtpMessage(id: "fresh", dateTs: nowTs - 120, isRead: false, otpCode: "482910", otpService: nil, senderName: "GitHub Security")
    let expiredApple = makeOtpMessage(id: "expired", dateTs: nowTs - 7200, isRead: true, otpCode: "839201", otpService: "Apple")

    let hero = OtpVaultEngine.heroItem(in: [emptyFresh, recentRead, expiredApple, freshGitHub], now: now)
    #expect(hero?.message.id == "fresh")
    #expect(hero?.code == "482910")
    #expect(hero?.formattedCode == "482 910")
    #expect(hero?.serviceName == "GitHub Security")
    #expect(hero?.bucket == .fresh)
    #expect(hero?.freshnessProgress ?? 0 > 0.85)

    // When only expired messages remain, heroItem returns nil
    #expect(OtpVaultEngine.heroItem(in: [expiredApple, emptyFresh], now: now) == nil)
}

@Test func expiredSweepTargetsAndFreshnessBadges() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let nowTs = Int64(now.timeIntervalSince1970)

    let fresh = makeOtpMessage(id: "m1", dateTs: nowTs - 120, isRead: false, otpCode: "482910")
    let recent = makeOtpMessage(id: "m2", dateTs: nowTs - 1800, isRead: false, otpCode: "739204")
    let expiredRead = makeOtpMessage(id: "m3", dateTs: nowTs - 1200, isRead: true, otpCode: "111222")
    let expiredOld = makeOtpMessage(id: "m4", dateTs: nowTs - 7200, isRead: false, otpCode: "839201")

    #expect(OtpVaultEngine.freshnessBadgeLabel(dateTs: nowTs + 10, isRead: false, now: now, localeCode: "en") == "Just now")
    #expect(OtpVaultEngine.freshnessBadgeLabel(dateTs: nowTs - 120, isRead: true, now: now, localeCode: "en") == "2m ago")

    let sweepIds = OtpVaultEngine.expiredSweepMessageIds(in: [fresh, recent, expiredRead, expiredOld], now: now)
    #expect(sweepIds == ["m3", "m4"])
    #expect(OtpVaultEngine.expiredSweepIds(in: [fresh, recent, expiredRead, expiredOld], now: now) == ["m3", "m4"])

    #expect(OtpVaultEngine.freshnessBadgeLabel(for: fresh, now: now, localeCode: "en") == "2m ago")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: fresh, now: now, localeCode: "zh-Hans") == "2 分钟前")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: recent, now: now, localeCode: "en") == "30m ago")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: recent, now: now, localeCode: "zh-Hans") == "30 分钟前")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: expiredOld, now: now, localeCode: "en") == "Older")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: expiredOld, now: now, localeCode: "zh-Hans") == "较早")

    let nearlyFifteenMinutes = makeOtpMessage(id: "m5", dateTs: nowTs - 870, isRead: false, otpCode: "555666")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: nearlyFifteenMinutes, now: now, localeCode: "en") == "14m ago")
    #expect(OtpVaultEngine.freshnessBadgeLabel(for: nearlyFifteenMinutes, now: now, localeCode: "zh-Hans") == "14 分钟前")
}

@Test func demoModePreferenceIsolationFromUserDefaults() {
    let suiteName = "plume.otpVaultTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let demoScope = "test-scope-\(UUID().uuidString)"
    let normalStore = OtpVaultPreferencesStore(defaults: defaults, isDemoMode: false, demoScope: demoScope)
    let demoStore = OtpVaultPreferencesStore(defaults: defaults, isDemoMode: true, demoScope: demoScope)

    #expect(normalStore.autoArchiveAfterCopy == false)
    #expect(demoStore.autoArchiveAfterCopy == false)

    // Mutating demo store must not write to UserDefaults
    demoStore.autoArchiveAfterCopy = true
    #expect(demoStore.autoArchiveAfterCopy == true)
    #expect(normalStore.autoArchiveAfterCopy == false)
    #expect(defaults.object(forKey: OtpVaultPreferencesStore.autoArchiveAfterCopyKey) == nil)

    // Mutating normal store persists to UserDefaults without disturbing demo store
    normalStore.autoArchiveAfterCopy = true
    let reloadedNormal = OtpVaultPreferencesStore(defaults: defaults, isDemoMode: false, demoScope: demoScope)
    #expect(reloadedNormal.autoArchiveAfterCopy == true)

    demoStore.autoArchiveAfterCopy = false
    #expect(reloadedNormal.autoArchiveAfterCopy == true)

    normalStore.reset()
    #expect(normalStore.autoArchiveAfterCopy == false)
}
