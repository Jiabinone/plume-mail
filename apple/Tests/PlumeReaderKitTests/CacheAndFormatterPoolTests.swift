import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

// MARK: - BoundedCache Tests

@Test func boundedCacheEvictsLeastRecentlyUsedAndUpdatesRecencyOnAccessAndWrite() {
    var cache = BoundedCache<String, Int>(capacity: 3)
    #expect(cache.capacity == 3)
    #expect(cache.count == 0)
    #expect(cache.isEmpty)
    #expect(cache.values.isEmpty)

    cache.setValue(1, forKey: "a")
    cache.setValue(2, forKey: "b")
    cache.setValue(3, forKey: "c")
    #expect(cache.count == 3)
    #expect(!cache.isEmpty)

    // Promote "a" via value(forKey:), making "b" the LRU entry.
    #expect(cache.value(forKey: "a") == 1)
    #expect(cache.value(forKey: "missing") == nil)

    // Inserting "d" must evict "b", keeping "a", "c", "d".
    cache.setValue(4, forKey: "d")
    #expect(cache.count == 3)
    #expect(cache["b"] == nil)
    #expect(cache["a"] == 1)
    #expect(cache["c"] == 3)
    #expect(cache["d"] == 4)

    // Updating existing key "c" via subscript promotes it to MRU so "a" becomes LRU.
    cache["c"] = 30
    cache.setValue(5, forKey: "e")
    #expect(cache["a"] == nil)
    #expect(cache["c"] == 30)
    #expect(cache["d"] == 4)
    #expect(cache["e"] == 5)
    #expect(Set(cache.values) == Set([30, 4, 5]))
}

@Test func boundedCacheSubscriptReadDoesNotMutateAndSupportsNilRemoval() {
    var cache = BoundedCache<String, String>(capacity: 2)
    cache["k1"] = "v1"
    cache["k2"] = "v2"

    // Non-mutating subscript read on a let copy preserves LRU order ("k1" stays LRU).
    let snapshot = cache
    #expect(snapshot["k1"] == "v1")
    #expect(cache["k1"] == "v1")

    cache["k3"] = "v3"
    #expect(cache["k1"] == nil)
    #expect(cache["k2"] == "v2")
    #expect(cache["k3"] == "v3")

    // Assigning nil via subscript removes the entry.
    cache["k2"] = nil
    #expect(cache["k2"] == nil)
    #expect(cache.count == 1)

    let removed = cache.removeValue(forKey: "k3")
    #expect(removed == "v3")
    #expect(cache.removeValue(forKey: "k3") == nil)
    #expect(cache.isEmpty)
}

@Test func boundedCacheHandlesCapacityZeroAndCapacityOneEdgeCases() {
    var zero = BoundedCache<String, Int>(capacity: 0)
    #expect(zero.capacity == 0)
    zero.setValue(1, forKey: "a")
    zero["b"] = 2
    #expect(zero.count == 0)
    #expect(zero.value(forKey: "a") == nil)
    #expect(zero["b"] == nil)
    #expect(zero.values.isEmpty)

    var negative = BoundedCache<String, Int>(capacity: -5)
    #expect(negative.capacity == 0)
    negative.setValue(1, forKey: "x")
    #expect(negative.isEmpty)

    var one = BoundedCache<String, Int>(capacity: 1)
    #expect(one.capacity == 1)
    one.setValue(10, forKey: "first")
    #expect(one.value(forKey: "first") == 10)
    one.setValue(20, forKey: "first")
    #expect(one.count == 1)
    #expect(one["first"] == 20)
    one.setValue(30, forKey: "second")
    #expect(one.count == 1)
    #expect(one["first"] == nil)
    #expect(one["second"] == 30)
}

@Test func boundedCacheRemoveAllWhereAndRemoveAllKeepIntegrity() {
    var cache = BoundedCache<String, (accountId: String, val: Int)>(capacity: 5)
    cache.setValue(("acct-1", 1), forKey: "m1")
    cache.setValue(("acct-2", 2), forKey: "m2")
    cache.setValue(("acct-1", 3), forKey: "m3")
    cache.setValue(("acct-3", 4), forKey: "m4")

    cache.removeAll { $0.value.accountId == "acct-1" }
    #expect(cache.count == 2)
    #expect(cache["m1"] == nil)
    #expect(cache["m3"] == nil)
    #expect(cache["m2"]?.val == 2)
    #expect(cache["m4"]?.val == 4)

    // Ensure further insertions & evictions remain sound after partial removal.
    cache.setValue(("acct-4", 5), forKey: "m5")
    cache.setValue(("acct-5", 6), forKey: "m6")
    cache.setValue(("acct-6", 7), forKey: "m7")
    cache.setValue(("acct-7", 8), forKey: "m8")
    #expect(cache.count == 5)
    #expect(cache["m2"] == nil) // m2 was oldest surviving entry

    cache.removeAll()
    #expect(cache.isEmpty)
    #expect(cache.count == 0)
    #expect(cache.values.isEmpty)
}

@Test func boundedCacheConformsToSendableWhenKeyAndValueAreSendable() async {
    var cache = BoundedCache<String, Int>(capacity: 4)
    cache.setValue(42, forKey: "answer")
    let sent = await Task.detached { [cache] in
        cache["answer"]
    }.value
    #expect(sent == 42)
}

// MARK: - PlumeDateFormatterPool Tests

@Test func formatterPoolRespectsMaxEntriesBoundsAndClear() {
    let pool = PlumeDateFormatterPool(maxEntries: 3)
    #expect(pool.maxEntries == 3)
    #expect(pool.count == 0)

    let date = Date(timeIntervalSince1970: 1_798_624_800) // 2026-12-30T10:00:00Z
    let zones = ["UTC", "Asia/Shanghai", "America/New_York", "Europe/London", "Asia/Tokyo"]
    for tzId in zones {
        let tz = TimeZone(identifier: tzId)!
        _ = pool.string(
            from: date,
            dateFormat: "yyyy-MM-dd HH:mm",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: tz
        )
        #expect(pool.count <= 3)
    }
    #expect(pool.count == 3)

    pool.removeAll()
    #expect(pool.count == 0)
}

@Test func formatterPoolProducesIdenticalOutputAcrossLocalesTimeZonesAndStyles() {
    let pool = PlumeDateFormatterPool(maxEntries: 16)
    let date = Date(timeIntervalSince1970: 1_798_624_800) // 2026-12-30T10:00:00Z

    let enLocale = Locale(identifier: "en_US")
    let zhLocale = Locale(identifier: "zh_Hans")
    let shanghaiTZ = TimeZone(identifier: "Asia/Shanghai")!
    let nyTZ = TimeZone(identifier: "America/New_York")!
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = shanghaiTZ

    // 1. dateFormat string + round-trip date(from:)
    let iso = pool.string(
        from: date,
        dateFormat: "yyyy-MM-dd'T'HH:mm:ss'Z'",
        locale: Locale(identifier: "en_US_POSIX"),
        timeZone: TimeZone(secondsFromGMT: 0)!
    )
    #expect(iso == "2026-12-30T10:00:00Z")

    let parsed = pool.date(
        from: "20260515T140000",
        dateFormat: "yyyyMMdd'T'HHmmss",
        locale: Locale(identifier: "en_US_POSIX"),
        timeZone: shanghaiTZ,
        calendar: gregorian
    )
    #expect(parsed == Date(timeIntervalSince1970: 1_778_824_800))

    // 2. localizedTemplate parity (EN vs ZH-Hans)
    let directEnMonth = DateFormatter()
    directEnMonth.locale = enLocale
    directEnMonth.calendar = gregorian
    directEnMonth.timeZone = shanghaiTZ
    directEnMonth.setLocalizedDateFormatFromTemplate("MMM")

    let directZhMonth = DateFormatter()
    directZhMonth.locale = zhLocale
    directZhMonth.calendar = gregorian
    directZhMonth.timeZone = shanghaiTZ
    directZhMonth.setLocalizedDateFormatFromTemplate("MMM")

    #expect(
        pool.string(from: date, localizedTemplate: "MMM", locale: enLocale, timeZone: shanghaiTZ, calendar: gregorian)
            == directEnMonth.string(from: date)
    )
    #expect(
        pool.string(from: date, localizedTemplate: "MMM", locale: zhLocale, timeZone: shanghaiTZ, calendar: gregorian)
            == directZhMonth.string(from: date)
    )

    // 3. dateStyle / timeStyle parity
    let directStyle = DateFormatter()
    directStyle.locale = zhLocale
    directStyle.timeZone = nyTZ
    directStyle.dateStyle = .medium
    directStyle.timeStyle = .short

    #expect(
        pool.string(from: date, dateStyle: .medium, timeStyle: .short, locale: zhLocale, timeZone: nyTZ)
            == directStyle.string(from: date)
    )
}

@Test func formatterPoolIsThreadSafeUnderConcurrentMultiLocaleWorkload() async {
    let pool = PlumeDateFormatterPool(maxEntries: 8)
    let date = Date(timeIntervalSince1970: 1_798_624_800) // 2026-12-30T10:00:00Z
    let gmt = TimeZone(secondsFromGMT: 0)!
    let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    let posix = Locale(identifier: "en_US_POSIX")

    await withTaskGroup(of: Bool.self) { group in
        for idx in 0..<64 {
            group.addTask {
                for iter in 0..<40 {
                    let choice = (idx + iter) % 4
                    switch choice {
                    case 0:
                        let rfc = pool.string(
                            from: date,
                            dateFormat: "EEE, dd MMM yyyy HH:mm:ss Z",
                            locale: posix,
                            timeZone: gmt
                        )
                        if rfc != "Wed, 30 Dec 2026 10:00:00 +0000" { return false }
                    case 1:
                        let iso = pool.string(
                            from: date,
                            dateFormat: "yyyy-MM-dd'T'HH:mm:ss'Z'",
                            locale: posix,
                            timeZone: gmt
                        )
                        if iso != "2026-12-30T10:00:00Z" { return false }
                    case 2:
                        let parsed = pool.date(
                            from: "20261230",
                            dateFormat: "yyyyMMdd",
                            locale: posix,
                            timeZone: shanghai
                        )
                        if parsed == nil { return false }
                    default:
                        let zh = pool.string(
                            from: date,
                            dateStyle: .medium,
                            timeStyle: .none,
                            locale: Locale(identifier: "zh_Hans"),
                            timeZone: shanghai
                        )
                        if zh.isEmpty { return false }
                    }
                }
                return true
            }
        }
        for await ok in group {
            #expect(ok)
        }
    }
    #expect(pool.count <= 8)
}

@Test func pooledModelHelpersPreserveOutputParityAcrossEnAndZhHans() {
    let fixedDate = Date(timeIntervalSince1970: 1_798_624_800) // 2026-12-30T10:00:00Z

    // MessageExportHelper RFC2822 & ISO8601
    #expect(MessageExportHelper.formatRFC2822Date(timestamp: 1_798_624_800) == "Wed, 30 Dec 2026 10:00:00 +0000")
    let summary = MessageSummary(
        id: "m-1",
        accountId: "a-1",
        folderPath: "INBOX",
        uid: 1,
        threadId: "t-1",
        subject: "Parity",
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [EmailAddress(address: "bob@example.com")],
        dateTs: 1_798_624_800,
        snippet: "Hi",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    let detail = MessageDetail(summary: summary, cc: [], textBody: "Body")
    let md = MessageExportHelper.renderMarkdown(detail: detail)
    #expect(md.contains("date: \"2026-12-30T10:00:00Z\""))

    // ComposeAttachment clipboard image filename
    #expect(ComposeAttachment.clipboardImageFilename(date: fixedDate) == "screenshot-20261230-100000.png")

    // ReplyTemplateRenderer date token
    let rendered = ReplyTemplateRenderer.render(
        body: "Date: {{date}}",
        context: ReplyTemplateRenderer.Context(date: fixedDate)
    )
    let expectedLocalDate: String = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: fixedDate)
    }()
    #expect(rendered == "Date: \(expectedLocalDate)")

    // CalendarInviteHelper EN & ZH-Hans
    let invite = CalendarInvite(
        uid: "cal-parity-1",
        summary: "Sync",
        startRaw: "20260515T140000",
        endRaw: "20260515T150000",
        timezone: "Asia/Shanghai",
        isAllDay: false
    )
    let enLocale = Locale(identifier: "en_US")
    let zhLocale = Locale(identifier: "zh_Hans")
    let shanghaiTZ = TimeZone(identifier: "Asia/Shanghai")!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = shanghaiTZ

    let enTile = CalendarInviteHelper.dateTileParts(for: invite, locale: enLocale, calendar: cal)
    let zhTile = CalendarInviteHelper.dateTileParts(for: invite, locale: zhLocale, calendar: cal)
    #expect(enTile.day == "15")
    #expect(zhTile.day == "15")
    #expect(!enTile.month.isEmpty)
    #expect(!zhTile.month.isEmpty)

    let enRange = CalendarInviteHelper.formattedTimeRange(for: invite, locale: enLocale, timeZone: shanghaiTZ)
    let zhRange = CalendarInviteHelper.formattedTimeRange(for: invite, locale: zhLocale, timeZone: shanghaiTZ)
    #expect(enRange.contains("May 15, 2026"))
    #expect(zhRange.contains("2026"))
}
