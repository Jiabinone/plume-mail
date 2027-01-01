import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

private func makeTrackerTestMessage(
    id: String,
    accountId: String = "acct-1",
    folderPath: String = "INBOX",
    subject: String,
    fromName: String? = nil,
    fromAddr: String,
    dateTs: Int64 = 1_760_000_000,
    snippet: String,
    isDraft: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: folderPath,
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: [EmailAddress(name: "User", address: "user@example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: false,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false,
        category: .updates
    )
}

@Test func extractsParcelsTripsAndBillsAcrossMessages() {
    let messages = [
        makeTrackerTestMessage(
            id: "m-sf",
            accountId: "acct-personal",
            subject: "顺丰速运派件通知",
            fromName: "顺丰速运",
            fromAddr: "notify@sf-express.com",
            dateTs: 1_760_000_300,
            snippet: "您的快件运单号 SF123456789012 正在派送中，预计送达: 今日 18:00"
        ),
        makeTrackerTestMessage(
            id: "m-ups",
            accountId: "acct-work",
            subject: "UPS Shipment Shipped",
            fromName: "UPS",
            fromAddr: "pkginfo@ups.com",
            dateTs: 1_760_000_250,
            snippet: "Tracking Number: 1Z999AA10123456784. Status: Delivered."
        ),
        makeTrackerTestMessage(
            id: "m-flight",
            accountId: "acct-work",
            subject: "Flight Itinerary CA1831",
            fromName: "Air China",
            fromAddr: "booking@airchina.com",
            dateTs: 1_760_000_400,
            snippet: "Flight: CA1831 PEK -> SHA\nDeparture: 2026-06-12 08:30\nConfirmation Code: K8X9M2"
        ),
        makeTrackerTestMessage(
            id: "m-train",
            accountId: "acct-personal",
            subject: "12306 购票成功通知",
            fromName: "铁路12306",
            fromAddr: "12306@rails.cn",
            dateTs: 1_760_000_350,
            snippet: "车次: G1\n区间: 北京南 -> 上海虹桥\n出发时间: 2026-06-15 09:00\n订单号: E928174"
        ),
        makeTrackerTestMessage(
            id: "m-bill-usd",
            accountId: "acct-work",
            subject: "AWS Billing Statement",
            fromName: "Amazon Web Services",
            fromAddr: "billing@aws.amazon.com",
            dateTs: 1_760_000_500,
            snippet: "Invoice Number: INV-90812. Amount Due: $249.99. Due Date: 2026-06-20"
        ),
        makeTrackerTestMessage(
            id: "m-bill-cny",
            accountId: "acct-personal",
            subject: "电子发票与付款成功通知",
            fromName: "中国电信",
            fromAddr: "bill@chinatelecom.cn",
            dateTs: 1_760_000_100,
            snippet: "账单号: CT-202606 实付金额: ¥168.00 付款成功"
        ),
        makeTrackerTestMessage(
            id: "m-draft",
            subject: "Draft Flight CA9999",
            fromAddr: "me@example.com",
            dateTs: 1_760_000_999,
            snippet: "Flight: CA9999 PEK -> SFO",
            isDraft: true
        ),
        makeTrackerTestMessage(
            id: "m-trash",
            folderPath: "Trash",
            subject: "Deleted UPS Tracking",
            fromName: "UPS",
            fromAddr: "pkginfo@ups.com",
            dateTs: 1_760_000_999,
            snippet: "Tracking Number: 1Z000AA10123456789 shipped"
        ),
    ]

    let items = TrackersHubEngine.aggregate(messages: messages)
    #expect(items.count == 6)
    #expect(items.map(\.messageId) == ["m-bill-usd", "m-flight", "m-train", "m-sf", "m-ups", "m-bill-cny"])

    let summary = TrackersHubEngine.summarize(items: items)
    #expect(summary.totalCount == 6)
    #expect(summary.parcelCount == 2)
    #expect(summary.travelCount == 2)
    #expect(summary.billCount == 2)
    #expect(summary.inTransitParcelCount == 1) // SF is outForDelivery, UPS is delivered
    #expect(summary.upcomingTravelCount == 2)
    #expect(summary.dueBillCount == 1)
    #expect(summary.dismissedCount == 0)
}

@Test func deduplicatesSameTrackingAndFlightRetainingNewestMessage() {
    let olderParcel = makeTrackerTestMessage(
        id: "msg-old-parcel",
        subject: "SF Express Shipped",
        fromName: "SF Express",
        fromAddr: "service@sf-express.com",
        dateTs: 1_760_000_100,
        snippet: "SF Express shipment shipped. Tracking Number: SF888877776666."
    )
    let newerParcel = makeTrackerTestMessage(
        id: "msg-new-parcel",
        subject: "SF Express Delivered",
        fromName: "SF Express",
        fromAddr: "service@sf-express.com",
        dateTs: 1_760_000_500,
        snippet: "Your SF Express parcel Tracking Number: SF888877776666 has been delivered."
    )

    let olderFlight = makeTrackerTestMessage(
        id: "msg-old-flight",
        subject: "Booking Confirmed CA1831",
        fromName: "Air China",
        fromAddr: "booking@airchina.com",
        dateTs: 1_760_000_200,
        snippet: "Flight: CA1831 PEK -> SHA\nDeparture: 2026-07-01 08:30\nConfirmation Code: ABC123"
    )
    let newerFlight = makeTrackerTestMessage(
        id: "msg-new-flight",
        subject: "Check-in Open CA1831",
        fromName: "Air China",
        fromAddr: "checkin@airchina.com",
        dateTs: 1_760_000_700,
        snippet: "Flight: CA1831 PEK -> SHA\nDeparture: 2026-07-01 08:30\nConfirmation Code: ABC123"
    )

    let items = TrackersHubEngine.aggregate(messages: [olderParcel, olderFlight, newerParcel, newerFlight])
    #expect(items.count == 2)
    #expect(items[0].messageId == "msg-new-flight")
    #expect(items[0].dedupKey == "travel:flight:CA1831:2026-07-01 08:30")
    #expect(items[1].messageId == "msg-new-parcel")
    #expect(items[1].dedupKey == "parcel:sf_express:SF888877776666")
    if case .parcel(let parcel) = items[1].entity {
        #expect(parcel.status == .delivered)
    } else {
        Issue.record("Expected parcel entity")
    }
}

@Test func cachedBodySupplementsShortSnippet() {
    let msg = makeTrackerTestMessage(
        id: "msg-short-snippet",
        subject: "Order Receipt",
        fromName: "Linear",
        fromAddr: "billing@linear.app",
        dateTs: 1_760_000_123,
        snippet: "Thanks for your subscription."
    )

    let withoutBody = TrackersHubEngine.aggregate(messages: [msg])
    #expect(withoutBody.isEmpty)

    let withBody = TrackersHubEngine.aggregate(
        messages: [msg],
        cachedBodies: ["msg-short-snippet": "Invoice #LIN-404\nAmount Paid: $32.00\nDate Paid: 2026-06-01"]
    )
    #expect(withBody.count == 1)
    #expect(withBody.first?.primaryCopyValue == "$32.00")
    #expect(withBody.first?.secondaryCopyField?.value == "LIN-404")
}

@Test func categoryAndCaseInsensitiveSearchFiltering() {
    let items = TrackersHubEngine.demoShowcaseItems(localeCode: "en")
    #expect(items.count == 6)

    let parcels = TrackersHubEngine.filter(items: items, category: .parcel, query: "")
    #expect(parcels.count == 2)
    #expect(parcels.allSatisfy { $0.category == .parcel })

    let trips = TrackersHubEngine.filter(items: items, category: .travel, query: "")
    #expect(trips.count == 2)
    #expect(trips.allSatisfy { $0.category == .travel })

    let bills = TrackersHubEngine.filter(items: items, category: .bill, query: "")
    #expect(bills.count == 2)
    #expect(bills.allSatisfy { $0.category == .bill })

    // Search by flight route / PNR / Chinese carrier name / invoice
    let byFlightCode = TrackersHubEngine.filter(items: items, category: .all, query: "ca1831")
    #expect(byFlightCode.count == 1)

    let byPnr = TrackersHubEngine.filter(items: items, category: .travel, query: "k8x9m2")
    #expect(byPnr.count == 1)

    let byZhCarrier = TrackersHubEngine.filter(items: items, category: .parcel, query: "顺丰", localeCode: "en")
    #expect(byZhCarrier.count == 1)

    let byInvoice = TrackersHubEngine.filter(items: items, category: .bill, query: "inv-2026-8841")
    #expect(byInvoice.count == 1)
}

@Test func dismissalStorePersistenceAndDemoIsolation() throws {
    let suiteName = "plume.tests.trackers.dismissal.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    // Non-demo mode persists to UserDefaults
    let store = TrackersHubDismissalStore(isDemo: false, defaults: defaults)
    #expect(store.load().isEmpty)

    store.dismiss("parcel:ups:1Z999AA10123456784")
    store.dismiss("bill:aws:inv-1")

    let reloaded = TrackersHubDismissalStore(isDemo: false, defaults: defaults)
    #expect(reloaded.isDismissed("parcel:ups:1Z999AA10123456784"))
    #expect(reloaded.isDismissed("bill:aws:inv-1"))

    reloaded.restore("bill:aws:inv-1")
    #expect(!reloaded.isDismissed("bill:aws:inv-1"))
    #expect(reloaded.load() == ["parcel:ups:1Z999AA10123456784"])

    // Demo mode must stay strictly in memory and never mutate UserDefaults
    let demoStore = TrackersHubDismissalStore(
        isDemo: true,
        defaults: defaults,
        useSharedDemoStore: false
    )
    #expect(demoStore.load().isEmpty)
    demoStore.dismiss("travel:flight:CA1831:jan 03 · 08:30")
    #expect(demoStore.isDismissed("travel:flight:CA1831:jan 03 · 08:30"))
    #expect(!reloaded.isDismissed("travel:flight:CA1831:jan 03 · 08:30"))
    #expect(reloaded.load() == ["parcel:ups:1Z999AA10123456784"])

    demoStore.clearAll()
    #expect(demoStore.load().isEmpty)
    #expect(reloaded.load() == ["parcel:ups:1Z999AA10123456784"])
}

@Test func mergeDemoShowcaseSupplementsMissingCategoriesOnly() {
    let parcelOnlyMsg = makeTrackerTestMessage(
        id: "real-parcel-1",
        subject: "SF Express Shipped",
        fromName: "SF Express",
        fromAddr: "notify@sf-express.com",
        dateTs: 1_760_000_800,
        snippet: "Tracking Number: SF555544443333 shipped."
    )
    let extracted = TrackersHubEngine.aggregate(messages: [parcelOnlyMsg], includeDismissed: true)
    #expect(extracted.count == 1)

    let merged = TrackersHubEngine.mergeDemoShowcase(
        extracted: extracted,
        localeCode: "zh-Hans",
        dismissedIds: ["travel:flight:CA1831:01-03 08:30"],
        includeDismissed: true
    )

    // Parcel category already covered by extracted, so only travel (2) + bill (2) showcase items are added
    #expect(merged.count == 5)
    #expect(merged.filter { $0.category == .parcel }.map(\.messageId) == ["real-parcel-1"])
    #expect(merged.filter { $0.category == .travel }.count == 2)
    #expect(merged.filter { $0.category == .bill }.count == 2)

    let summary = TrackersHubEngine.summarize(items: merged)
    #expect(summary.dismissedCount == 1)
    #expect(summary.totalCount == 4)
}

@Test func trackersHubL10nParityAndPlaceholders() {
    let enKeys = Set(TrackersHubL10n.enTable.keys)
    let zhKeys = Set(TrackersHubL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(Set(TrackersHubL10n.allKeys) == enKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = TrackersHubL10n.string(key, localeCode: "en")
        let zh = TrackersHubL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en != key)
        #expect(zh != key)

        let enIntCount = en.components(separatedBy: "%lld").count - 1
        let zhIntCount = zh.components(separatedBy: "%lld").count - 1
        #expect(enIntCount == zhIntCount)

        let enStrCount = en.components(separatedBy: "%@").count - 1
        let zhStrCount = zh.components(separatedBy: "%@").count - 1
        #expect(enStrCount == zhStrCount)
    }

    for category in TrackersHubCategory.allCases {
        #expect(!category.localizedTitle(localeCode: "en").isEmpty)
        #expect(!category.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}
