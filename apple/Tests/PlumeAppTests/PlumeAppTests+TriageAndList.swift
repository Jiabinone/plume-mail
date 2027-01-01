import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func triageModelsDecodeLegacyDefaultsAndEncodeSenderCategory() throws {
    // 1. MailCategory & InboxTriageFilter contracts
    #expect(MailCategory.allCases == [.primary, .promotions, .newsletters, .updates])
    #expect(InboxTriageFilter.allCases == [.primary, .vip, .updates, .newsletters, .promotions, .all])
    #expect(InboxTriageFilter.primary.rpcCategoryFilter == "primary")
    #expect(InboxTriageFilter.vip.rpcCategoryFilter == "vip")
    #expect(InboxTriageFilter.updates.rpcCategoryFilter == "updates")
    #expect(InboxTriageFilter.newsletters.rpcCategoryFilter == "newsletters")
    #expect(InboxTriageFilter.promotions.rpcCategoryFilter == "promotions")
    #expect(InboxTriageFilter.all.rpcCategoryFilter == nil)
    #expect(InboxTriageFilter.from(raw: "vip") == .vip)
    #expect(InboxTriageFilter.from(raw: "focused") == .primary)
    #expect(InboxTriageFilter.from(raw: "noise") == .promotions)

    let parsedOpts = PlumeLaunchOptions.parse(arguments: ["--inbox-tab", "vip"], environment: [:])
    #expect(parsedOpts.inboxTab == .vip)

    let vipSearch = SearchQueryParser.parse("is:vip invoice")
    #expect(vipSearch.isVip == true)
    #expect(vipSearch.toQueryString() == "is:vip invoice")
    #expect(SearchQueryParser.extractChips(from: vipSearch).map(\.kind) == [.vip])

    // 2. MessageSummary legacy JSON (no category / category_source) defaults cleanly
    let legacySummaryJson = """
    {
      "id": "acc:INBOX:1",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 1,
      "thread_id": "t1",
      "subject": "Hello",
      "from": {"name": "Bob", "address": "bob@example.com"},
      "to": [],
      "date_ts": 1735276800,
      "snippet": "Hi",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false
    }
    """.data(using: .utf8)!
    let legacySummary = try JSONDecoder().decode(MessageSummary.self, from: legacySummaryJson)
    #expect(legacySummary.category == .primary)
    #expect(legacySummary.categorySource == nil)

    // Enriched MessageSummary decodes category and category_source
    let promoSummaryJson = """
    {
      "id": "acc:INBOX:2",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 2,
      "thread_id": "t2",
      "subject": "50% Off Flash Sale",
      "from": {"name": "Shop", "address": "deals@shop.example"},
      "to": [],
      "date_ts": 1735276800,
      "snippet": "Limited time offer",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "category": "promotions",
      "category_source": "ai"
    }
    """.data(using: .utf8)!
    let promoSummary = try JSONDecoder().decode(MessageSummary.self, from: promoSummaryJson)
    #expect(promoSummary.category == .promotions)
    #expect(promoSummary.categorySource == "ai")

    // 3. SmartFolderCounts legacy JSON defaults inbox_promotions & inbox_newsletters to 0
    let legacyCountsJson = """
    {
      "unified_inbox": 10,
      "needs_reply": 2,
      "follow_up": 1,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 3,
      "scheduled": 0,
      "drafts": 1,
      "temp_mail": 0
    }
    """.data(using: .utf8)!
    let legacyCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: legacyCountsJson)
    #expect(legacyCounts.inboxPromotions == 0)
    #expect(legacyCounts.inboxNewsletters == 0)
    #expect(legacyCounts.inboxNoiseCount == 0)

    let enrichedCountsJson = """
    {
      "unified_inbox": 10,
      "needs_reply": 2,
      "follow_up": 1,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 3,
      "scheduled": 0,
      "drafts": 1,
      "temp_mail": 0,
      "inbox_promotions": 4,
      "inbox_newsletters": 3
    }
    """.data(using: .utf8)!
    let enrichedCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: enrichedCountsJson)
    #expect(enrichedCounts.inboxPromotions == 4)
    #expect(enrichedCounts.inboxNewsletters == 3)
    #expect(enrichedCounts.inboxNoiseCount == 7)

    // 4. SenderPreference.defaultCategory explicit-null encoding and isEmpty
    let withCategory = SenderPreference(
        senderAddr: "deals@shop.example",
        defaultCategory: .promotions
    )
    #expect(!withCategory.isEmpty)
    let encodedWithCat = try JSONEncoder().encode(withCategory)
    let objWithCat = try #require(try JSONSerialization.jsonObject(with: encodedWithCat) as? [String: Any])
    #expect(objWithCat["default_category"] as? String == "promotions")
    let decodedWithCat = try JSONDecoder().decode(SenderPreference.self, from: encodedWithCat)
    #expect(decodedWithCat.defaultCategory == .promotions)

    let clearedCat = SenderPreference(senderAddr: "deals@shop.example")
    #expect(clearedCat.isEmpty)
    let encodedCleared = try JSONEncoder().encode(clearedCat)
    let objCleared = try #require(try JSONSerialization.jsonObject(with: encodedCleared) as? [String: Any])
    #expect(objCleared["default_category"] is NSNull)

    // 5. AiClassifyMessageResult decodes cleanly
    let classifyJson = """
    {
      "message": {
        "id": "acc:INBOX:2",
        "account_id": "acc",
        "folder_path": "INBOX",
        "uid": 2,
        "thread_id": "t2",
        "subject": "50% Off Flash Sale",
        "from": {"name": "Shop", "address": "deals@shop.example"},
        "to": [],
        "date_ts": 1735276800,
        "snippet": "Limited time offer",
        "is_read": false,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false,
        "category": "promotions",
        "category_source": "ai"
      },
      "category": "promotions",
      "reason": "Promotional discount campaign"
    }
    """.data(using: .utf8)!
    let classifyRes = try JSONDecoder().decode(AiClassifyMessageResult.self, from: classifyJson)
    #expect(classifyRes.category == .promotions)
    #expect(classifyRes.reason == "Promotional discount campaign")
    #expect(classifyRes.message.id == "acc:INBOX:2")
    #expect(classifyRes.message.category == .promotions)
}

@Test func triageDetailAndSettingsLocalizationContract() {
    let requiredKeys = [
        "triage.source.rule",
        "triage.source.ai",
        "triage.source.sender_pref",
        "triage.source.manual",
        "triage.banner.classified_by",
        "triage.banner.rescue_button",
        "triage.action.ai_reclassify",
        "triage.action.ai_classifying",
        "triage.menu.help",
        "triage.menu.section_move",
        "settings.sender_prefs.badge.route_category",
    ]

    for locale in AppLanguage.supportedLocaleCodes {
        for key in requiredKeys {
            let resolved = L10n.string(key, localeCode: locale)
            #expect(resolved != key, "Missing localization key \(key) for \(locale)")
            #expect(!resolved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        let promoTitle = MailCategory.promotions.localizedTitle(localeCode: locale)
        let ruleSource = L10n.string("triage.source.rule", localeCode: locale)
        let bannerText = L10n.format("triage.banner.classified_by", localeCode: locale, promoTitle, ruleSource)
        #expect(bannerText.contains(promoTitle))
        #expect(bannerText.contains(ruleSource))

        for category in MailCategory.allCases {
            let catTitle = category.localizedTitle(localeCode: locale)
            let badgeText = L10n.format("settings.sender_prefs.badge.route_category", localeCode: locale, catTitle)
            #expect(badgeText.contains(catTitle))
        }
    }

    // SenderPreference with only defaultCategory is active and clears cleanly on reset
    var pref = SenderPreference(senderAddr: "promo@brand.example", defaultCategory: .promotions)
    #expect(!pref.isEmpty)
    #expect(pref.defaultCategory == .promotions)
    pref.defaultCategory = nil
    #expect(pref.isEmpty)
}

@Test func plumeApiClientUnixSocketRoundTripsTriageContract() async throws {
    let sockPath = "/tmp/plume-triage-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<3 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            func makeSummary(category: String, source: String) -> [String: Any] {
                [
                    "id": "acc:INBOX:2",
                    "account_id": "acc",
                    "folder_path": "INBOX",
                    "uid": 2,
                    "thread_id": "t-2",
                    "subject": "Weekly Digest",
                    "from": ["name": "Digest", "address": "news@digest.example"],
                    "to": [["address": "me@example.com"]],
                    "date_ts": 1_735_276_800,
                    "snippet": "Top stories this week",
                    "is_read": false,
                    "is_starred": false,
                    "is_draft": false,
                    "has_attachments": false,
                    "needs_reply": false,
                    "category": category,
                    "category_source": source,
                ]
            }

            let resultObj: Any
            switch method {
            case "messages.list":
                resultObj = [makeSummary(category: "primary", source: "rule")]
            case "messages.set_category":
                let cat = params["category"] as? String ?? "primary"
                resultObj = makeSummary(category: cat, source: "manual")
            case "ai.classify_message":
                resultObj = [
                    "message": makeSummary(category: "newsletters", source: "ai"),
                    "category": "newsletters",
                    "reason": "Subscribed weekly digest",
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    let listed = try await client.listMessages(
        smartFolder: .unifiedInbox,
        unreadOnly: false,
        categoryFilter: "focused",
        limit: 50
    )
    #expect(listed.count == 1)
    #expect(listed[0].category == .primary)

    let updated = try await client.setMessageCategory(
        messageId: "acc:INBOX:2",
        category: .primary,
        applyToSender: true
    )
    #expect(updated.category == .primary)
    #expect(updated.categorySource == "manual")

    let classified = try await client.aiClassifyMessage(
        messageId: "acc:INBOX:2",
        outputLanguage: "zh-CN"
    )
    #expect(classified.category == .newsletters)
    #expect(classified.reason == "Subscribed weekly digest")
    #expect(classified.message.category == .newsletters)
    #expect(classified.message.categorySource == "ai")

    await serverTask.value
    #expect(box.requests.map { $0["method"] as? String } == [
        "messages.list",
        "messages.set_category",
        "ai.classify_message",
    ])
    let listParams = box.requests[0]["params"] as? [String: Any]
    #expect(listParams?["category_filter"] as? String == "focused")
    let setParams = box.requests[1]["params"] as? [String: Any]
    #expect(setParams?["message_id"] as? String == "acc:INBOX:2")
    #expect(setParams?["category"] as? String == "primary")
    #expect(setParams?["apply_to_sender"] as? Bool == true)
    let aiParams = box.requests[2]["params"] as? [String: Any]
    #expect(aiParams?["message_id"] as? String == "acc:INBOX:2")
    #expect(aiParams?["output_language"] as? String == "zh-CN")
}

@Test func noiseArchiveTargetsOnlyAllowsNoiseInCleanUnifiedInboxState() throws {
    func makeSummary(id: String, category: String) throws -> MessageSummary {
        let json = """
        {
          "id": "\(id)",
          "account_id": "acc",
          "folder_path": "INBOX",
          "uid": 1,
          "thread_id": "t-\(id)",
          "subject": "Subject \(id)",
          "from": {"name": "Sender", "address": "sender@example.com"},
          "to": [{"address": "me@example.com"}],
          "date_ts": 1735276800,
          "snippet": "",
          "is_read": false,
          "is_starred": false,
          "is_draft": false,
          "has_attachments": false,
          "needs_reply": false,
          "category": "\(category)"
        }
        """
        return try JSONDecoder().decode(MessageSummary.self, from: Data(json.utf8))
    }

    let mixed = try [
        makeSummary(id: "m-primary", category: "primary"),
        makeSummary(id: "m-promo", category: "promotions"),
        makeSummary(id: "m-update", category: "updates"),
        makeSummary(id: "m-news", category: "newsletters"),
    ]
    let focusedOnly = try [
        makeSummary(id: "m-primary", category: "primary"),
        makeSummary(id: "m-update", category: "updates"),
    ]

    // Clean Unified Inbox + Promotions filter: returns ONLY promotions (never newsletters)
    let allowed = InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: false,
        searchText: "   "
    )
    #expect(allowed.map(\.id) == ["m-promo"])

    // Updates & Newsletters expose unread targets for Mark All Read
    let unreadUpdates = InboxTriageFilter.markAllReadTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .updates,
        isLoading: false,
        searchText: ""
    )
    #expect(unreadUpdates.map(\.id) == ["m-update"])

    // Guard blocks when not in Unified Inbox
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: false,
        activeFilter: .promotions,
        isLoading: false,
        searchText: ""
    ).isEmpty)

    // Guard blocks when filter is .primary, .newsletters, or .all
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .primary,
        isLoading: false,
        searchText: ""
    ).isEmpty)
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .newsletters,
        isLoading: false,
        searchText: ""
    ).isEmpty)
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .all,
        isLoading: false,
        searchText: ""
    ).isEmpty)

    // Guard blocks while messages are still loading
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: true,
        searchText: ""
    ).isEmpty)

    // Guard blocks when a search query is active
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: mixed,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: false,
        searchText: "invoice"
    ).isEmpty)

    // Guard returns empty when no promotional items are present
    #expect(InboxTriageFilter.noiseArchiveTargets(
        in: focusedOnly,
        isUnifiedInbox: true,
        activeFilter: .promotions,
        isLoading: false,
        searchText: ""
    ).isEmpty)
}

@Test func listDensityAndMessageDateGroupingWorkCleanly() {
    #expect(ListDensity.from(code: "compact") == .compact)
    #expect(ListDensity.from(code: "COMPACT") == .compact)
    #expect(ListDensity.from(code: "comfortable") == .comfortable)
    #expect(ListDensity.from(code: "unknown") == .comfortable)

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!

    func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    let now = utcDate(2026, 6, 15, 14) // Monday 14:00 UTC
    let futureSkew = utcDate(2026, 6, 15, 16)
    let todayMorning = utcDate(2026, 6, 15, 8)
    let yesterdayEvening = utcDate(2026, 6, 14, 21)
    let threeDaysAgo = utcDate(2026, 6, 12, 10)
    let sixDaysAgo = utcDate(2026, 6, 9, 0)
    let sevenDaysAgo = utcDate(2026, 6, 8, 23)
    let lastMonth = utcDate(2026, 5, 1, 9)

    #expect(MessageDateGroup.bucket(for: futureSkew, now: now, calendar: calendar) == .today)
    #expect(MessageDateGroup.bucket(for: todayMorning, now: now, calendar: calendar) == .today)
    #expect(MessageDateGroup.bucket(for: yesterdayEvening, now: now, calendar: calendar) == .yesterday)
    #expect(MessageDateGroup.bucket(for: threeDaysAgo, now: now, calendar: calendar) == .thisWeek)
    #expect(MessageDateGroup.bucket(for: sixDaysAgo, now: now, calendar: calendar) == .thisWeek)
    #expect(MessageDateGroup.bucket(for: sevenDaysAgo, now: now, calendar: calendar) == .earlier)
    #expect(MessageDateGroup.bucket(for: lastMonth, now: now, calendar: calendar) == .earlier)

    struct StubMsg: Sendable, Equatable {
        let id: String
        let date: Date
    }

    let items = [
        StubMsg(id: "a", date: todayMorning),
        StubMsg(id: "b", date: futureSkew),
        StubMsg(id: "c", date: threeDaysAgo),
        StubMsg(id: "d", date: lastMonth),
        StubMsg(id: "e", date: sevenDaysAgo),
    ]
    let sections = MessageDateGroup.groupItems(items, date: \.date, now: now, calendar: calendar)
    // Yesterday has no items, so it must be omitted; order preserved within sections
    #expect(sections.map(\.group) == [.today, .thisWeek, .earlier])
    #expect(sections[0].items.map(\.id) == ["a", "b"])
    #expect(sections[1].items.map(\.id) == ["c"])
    #expect(sections[2].items.map(\.id) == ["d", "e"])
}

@Test func messageDateGroupedKeyboardNavigationFollowsVisualOrder() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!

    func utcTs(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Int64 {
        let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        return Int64(date.timeIntervalSince1970)
    }

    func makeSummary(id: String, dateTs: Int64) throws -> MessageSummary {
        let json = """
        {
          "id": "\(id)",
          "account_id": "acc",
          "folder_path": "INBOX",
          "uid": 1,
          "thread_id": "t-\(id)",
          "subject": "Subject \(id)",
          "from": {"name": "Sender", "address": "sender@example.com"},
          "to": [{"address": "me@example.com"}],
          "date_ts": \(dateTs),
          "snippet": "",
          "is_read": true,
          "is_starred": false,
          "is_draft": false,
          "has_attachments": false,
          "needs_reply": false
        }
        """
        return try JSONDecoder().decode(MessageSummary.self, from: Data(json.utf8))
    }

    let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 14))!
    // Intentionally out-of-bucket-order raw array: earlier, today-1, yesterday, today-2
    let messages = try [
        makeSummary(id: "earlier-1", dateTs: utcTs(2026, 5, 1, 9)),
        makeSummary(id: "today-1", dateTs: utcTs(2026, 6, 15, 10)),
        makeSummary(id: "yesterday-1", dateTs: utcTs(2026, 6, 14, 18)),
        makeSummary(id: "today-2", dateTs: utcTs(2026, 6, 15, 8)),
    ]

    // Visual order must be: today-1 -> today-2 -> yesterday-1 -> earlier-1
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: nil, delta: 1, now: now, calendar: calendar) == "today-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "today-1", delta: 1, now: now, calendar: calendar) == "today-2")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "today-2", delta: 1, now: now, calendar: calendar) == "yesterday-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "yesterday-1", delta: 1, now: now, calendar: calendar) == "earlier-1")
    // Clamps at bounds
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "earlier-1", delta: 1, now: now, calendar: calendar) == "earlier-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "earlier-1", delta: -1, now: now, calendar: calendar) == "yesterday-1")
    #expect(MessageDateGroup.steppedMessageId(in: messages, currentId: "today-1", delta: -1, now: now, calendar: calendar) == "today-1")
    #expect(MessageDateGroup.steppedMessageId(in: [], currentId: nil, delta: 1, now: now, calendar: calendar) == nil)
}

@Test func searchResultsRespectUnreadOnlyFilter() throws {
    func makeSummary(id: String, isRead: Bool) throws -> MessageSummary {
        let json = """
        {
          "id": "\(id)",
          "account_id": "acc",
          "folder_path": "INBOX",
          "uid": 1,
          "thread_id": "t-\(id)",
          "subject": "Subject \(id)",
          "from": {"name": "Sender", "address": "sender@example.com"},
          "to": [{"address": "me@example.com"}],
          "date_ts": 1735276800,
          "snippet": "",
          "is_read": \(isRead ? "true" : "false"),
          "is_starred": false,
          "is_draft": false,
          "has_attachments": false,
          "needs_reply": false
        }
        """
        return try JSONDecoder().decode(MessageSummary.self, from: Data(json.utf8))
    }

    let results = try [
        makeSummary(id: "m1-read", isRead: true),
        makeSummary(id: "m2-unread", isRead: false),
        makeSummary(id: "m3-read", isRead: true),
        makeSummary(id: "m4-unread", isRead: false),
    ]

    // When unreadOnly is false, preserve all search results in original order
    #expect(MessageDateGroup.filterMessages(results, unreadOnly: false).map(\.id) == [
        "m1-read", "m2-unread", "m3-read", "m4-unread",
    ])
    // When unreadOnly is true, keep only unread messages in original order
    #expect(MessageDateGroup.filterMessages(results, unreadOnly: true).map(\.id) == [
        "m2-unread", "m4-unread",
    ])
    #expect(MessageDateGroup.filterMessages([], unreadOnly: true).isEmpty)
}

@Test func messageSidebarRouterRoutesSnoozedAndCustomFolderEmails() throws {
    let foldersJson = """
    [
      {"account_id":"gmail","path":"INBOX","display_name":"Inbox","special_use":"inbox","unread_count":0,"total_count":10},
      {"account_id":"gmail","path":"Work/Invoices","display_name":"Invoices","special_use":"custom","unread_count":0,"total_count":5},
      {"account_id":"gmail","path":"[Gmail]/All Mail","display_name":"All Mail","special_use":"all","unread_count":0,"total_count":20},
      {"account_id":"gmail","path":"[Gmail]/Sent Mail","display_name":"Sent","special_use":"sent","unread_count":0,"total_count":8}
    ]
    """
    let folders = try JSONDecoder().decode([FolderInfo].self, from: Data(foldersJson.utf8))

    func makeSummary(
        folderPath: String,
        isDraft: Bool = false,
        snoozeUntilTs: Int64? = nil
    ) -> MessageSummary {
        MessageSummary(
            id: "gmail:\(folderPath):1",
            accountId: "gmail",
            folderPath: folderPath,
            uid: 1,
            threadId: "t1",
            subject: "Test",
            from: EmailAddress(name: "Alice", address: "alice@example.com"),
            to: [],
            dateTs: 1_798_550_000,
            snippet: "snippet",
            isRead: true,
            isStarred: false,
            isDraft: isDraft,
            hasAttachments: true,
            needsReply: false,
            snoozeUntilTs: snoozeUntilTs
        )
    }

    // 1. Snoozed email in INBOX MUST route to .smart(.snoozed) instead of unifiedInbox
    #expect(
        MessageSidebarRouter.destination(for: makeSummary(folderPath: "INBOX", snoozeUntilTs: 1_800_000_000), folders: folders)
            == .smart(.snoozed)
    )

    // 2. Custom folder with FolderInfo metadata routes to .folder using displayName
    #expect(
        MessageSidebarRouter.destination(for: makeSummary(folderPath: "Work/Invoices"), folders: folders)
            == .folder(accountId: "gmail", path: "Work/Invoices", displayName: "Invoices")
    )

    // 3. Custom folder without FolderInfo metadata falls back to folderPath as displayName
    #expect(
        MessageSidebarRouter.destination(for: makeSummary(folderPath: "Projects/2026"), folders: folders)
            == .folder(accountId: "gmail", path: "Projects/2026", displayName: "Projects/2026")
    )

    // 4. Drafts, Archive, Sent, and Inbox route cleanly
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "Drafts", isDraft: true), folders: folders) == .smart(.drafts))
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "[Gmail]/All Mail"), folders: folders) == .smart(.archive))
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "[Gmail]/Sent Mail"), folders: folders) == .smart(.sent))
    #expect(MessageSidebarRouter.destination(for: makeSummary(folderPath: "INBOX"), folders: folders) == .smart(.unifiedInbox))
    #expect(MessageSidebarRouter.destination(for: nil, folders: folders) == .smart(.unifiedInbox))
}

@Test func pinnedMessagesGroupBeforeTodayAndParseSearchOperator() {
    let now = Date(timeIntervalSince1970: 1_767_000_000)
    let regularToday = MessageSummary(
        id: "m-today",
        accountId: "gmail",
        folderPath: "INBOX",
        uid: 1,
        threadId: "t1",
        subject: "Recent",
        from: EmailAddress(name: "A", address: "a@example.com"),
        to: [],
        dateTs: Int64(now.timeIntervalSince1970) - 60,
        snippet: "",
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        isPinned: false
    )
    let pinnedOlder = MessageSummary(
        id: "m-pinned",
        accountId: "work",
        folderPath: "INBOX",
        uid: 2,
        threadId: "t2",
        subject: "Pinned Spec",
        from: EmailAddress(name: "Lin", address: "lin@example.com"),
        to: [],
        dateTs: Int64(now.timeIntervalSince1970) - 86_400 * 3,
        snippet: "",
        isRead: true,
        isStarred: true,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        isVip: true,
        isPinned: true
    )

    let sections = MessageDateGroup.groupMessages([regularToday, pinnedOlder], now: now)
    #expect(sections.map(\.group) == [.pinned, .today])
    #expect(sections[0].items.map(\.id) == ["m-pinned"])
    #expect(sections[1].items.map(\.id) == ["m-today"])

    let parsed = SearchQueryParser.parse("is:pinned is:vip spec")
    #expect(parsed.isPinned == true)
    #expect(parsed.isVip == true)
    #expect(parsed.toQueryString() == "is:vip is:pinned spec")
    #expect(SearchQueryParser.extractChips(from: parsed).map(\.kind) == [.vip, .pinned])
}
