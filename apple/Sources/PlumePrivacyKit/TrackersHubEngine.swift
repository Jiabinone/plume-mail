import Foundation
import PlumeModels
import os

/// Filter category tabs in the Cross-Inbox Packages, Trips & Bills Hub.
public enum TrackersHubCategory: String, CaseIterable, Identifiable, Sendable, Hashable {
    case all
    case parcel
    case travel
    case bill

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .parcel: return "shippingbox.fill"
        case .travel: return "airplane"
        case .bill: return "doc.text.fill"
        }
    }

    public var l10nKey: String {
        "trackers.category.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        TrackersHubL10n.string(l10nKey, localeCode: localeCode)
    }

    public var entityKind: StructuredEntityKind? {
        switch self {
        case .all: return nil
        case .parcel: return .parcel
        case .travel: return .travel
        case .bill: return .bill
        }
    }
}

/// Aggregated entity entry displayed inside the Trackers Hub.
public struct TrackerHubItem: Identifiable, Hashable, Sendable {
    public var id: String { dedupKey }
    public let dedupKey: String
    public let entity: StructuredEntity
    public let messageId: String
    public let accountId: String
    public let senderName: String
    public let senderAddress: String
    public let subject: String
    public let receivedAt: Int64
    public let isDismissed: Bool
    public let isDemoSample: Bool

    public var category: TrackersHubCategory {
        switch entity.kind {
        case .parcel: return .parcel
        case .travel: return .travel
        case .bill: return .bill
        }
    }

    public var primaryCopyValue: String {
        switch entity {
        case .parcel(let parcel):
            return parcel.trackingNumber
        case .travel(let travel):
            return travel.code
        case .bill(let bill):
            return bill.copyableAmount
        }
    }

    public var secondaryCopyField: (labelKey: StructuredEntityL10nKey, value: String)? {
        switch entity {
        case .parcel:
            return nil
        case .travel(let travel):
            guard let pnr = travel.pnr, !pnr.isEmpty else { return nil }
            return (.travelPnr, pnr)
        case .bill(let bill):
            guard let invoice = bill.invoiceNumber, !invoice.isEmpty else { return nil }
            return (.billInvoiceNumber, invoice)
        }
    }

    public var receivedDate: Date {
        Date(timeIntervalSince1970: TimeInterval(receivedAt))
    }

    public init(
        dedupKey: String,
        entity: StructuredEntity,
        messageId: String,
        accountId: String,
        senderName: String,
        senderAddress: String,
        subject: String,
        receivedAt: Int64,
        isDismissed: Bool = false,
        isDemoSample: Bool = false
    ) {
        self.dedupKey = dedupKey
        self.entity = entity
        self.messageId = messageId
        self.accountId = accountId
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.subject = subject
        self.receivedAt = receivedAt
        self.isDismissed = isDismissed
        self.isDemoSample = isDemoSample
    }

    public func withDismissed(_ dismissed: Bool) -> TrackerHubItem {
        TrackerHubItem(
            dedupKey: dedupKey,
            entity: entity,
            messageId: messageId,
            accountId: accountId,
            senderName: senderName,
            senderAddress: senderAddress,
            subject: subject,
            receivedAt: receivedAt,
            isDismissed: dismissed,
            isDemoSample: isDemoSample
        )
    }

    public func matches(query: String, localeCode: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }

        var haystack: [String] = [
            senderName,
            senderAddress,
            subject,
            primaryCopyValue,
        ]

        switch entity {
        case .parcel(let parcel):
            haystack.append(parcel.carrier.rawValue)
            haystack.append(StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "en"))
            haystack.append(StructuredEntityL10n.carrierName(parcel.carrier, localeCode: "zh-Hans"))
            haystack.append(StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: localeCode))
            if let eta = parcel.etaText { haystack.append(eta) }
        case .travel(let travel):
            haystack.append(travel.code)
            haystack.append(travel.mode.rawValue)
            haystack.append(StructuredEntityL10n.travelModeLabel(travel.mode, localeCode: "en"))
            haystack.append(StructuredEntityL10n.travelModeLabel(travel.mode, localeCode: "zh-Hans"))
            if let route = travel.route { haystack.append(route) }
            if let departure = travel.departureText { haystack.append(departure) }
            if let pnr = travel.pnr { haystack.append(pnr) }
        case .bill(let bill):
            haystack.append(bill.merchant)
            haystack.append(bill.formattedAmount)
            haystack.append(bill.copyableAmount)
            if let currency = bill.currency { haystack.append(currency) }
            if let invoice = bill.invoiceNumber { haystack.append(invoice) }
            if let dateText = bill.dateText { haystack.append(dateText) }
            if let statusLabel = StructuredEntityL10n.billStatusLabel(bill.status, localeCode: localeCode) {
                haystack.append(statusLabel)
            }
        }

        return haystack.contains { $0.localizedCaseInsensitiveContains(needle) }
    }
}

/// Summary KPI metrics for active & dismissed Trackers Hub items.
public struct TrackersHubSummary: Equatable, Sendable {
    public let totalCount: Int
    public let parcelCount: Int
    public let travelCount: Int
    public let billCount: Int
    public let inTransitParcelCount: Int
    public let upcomingTravelCount: Int
    public let dueBillCount: Int
    public let dismissedCount: Int

    public static let empty = TrackersHubSummary(
        totalCount: 0,
        parcelCount: 0,
        travelCount: 0,
        billCount: 0,
        inTransitParcelCount: 0,
        upcomingTravelCount: 0,
        dueBillCount: 0,
        dismissedCount: 0
    )

    public init(
        totalCount: Int,
        parcelCount: Int,
        travelCount: Int,
        billCount: Int,
        inTransitParcelCount: Int,
        upcomingTravelCount: Int,
        dueBillCount: Int,
        dismissedCount: Int
    ) {
        self.totalCount = totalCount
        self.parcelCount = parcelCount
        self.travelCount = travelCount
        self.billCount = billCount
        self.inTransitParcelCount = inTransitParcelCount
        self.upcomingTravelCount = upcomingTravelCount
        self.dueBillCount = dueBillCount
        self.dismissedCount = dismissedCount
    }

    public func count(for category: TrackersHubCategory) -> Int {
        switch category {
        case .all: return totalCount
        case .parcel: return parcelCount
        case .travel: return travelCount
        case .bill: return billCount
        }
    }
}

/// Persistence store for hidden/dismissed tracker IDs (`plume.trackers.dismissed_ids`),
/// keeping `--demo` sessions strictly in memory so real `UserDefaults` stay untouched.
public final class TrackersHubDismissalStore: @unchecked Sendable {
    public static let userDefaultsKey = "plume.trackers.dismissed_ids"

    private static let sharedDemoStorage = OSAllocatedUnfairLock<Set<String>>(initialState: [])

    private let userDefaults: UserDefaults
    private let key: String
    private let isDemo: Bool
    private let useSharedDemoStore: Bool
    private let localDemoStorage = OSAllocatedUnfairLock<Set<String>>(initialState: [])

    public init(
        isDemo: Bool = false,
        defaults: UserDefaults = .standard,
        key: String = TrackersHubDismissalStore.userDefaultsKey,
        useSharedDemoStore: Bool = true
    ) {
        self.isDemo = isDemo
        self.userDefaults = defaults
        self.key = key
        self.useSharedDemoStore = useSharedDemoStore
    }

    public func load() -> Set<String> {
        if isDemo {
            return useSharedDemoStore
                ? Self.sharedDemoStorage.withLock { $0 }
                : localDemoStorage.withLock { $0 }
        }
        let array = userDefaults.stringArray(forKey: key) ?? []
        return Set(array)
    }

    public func save(_ ids: Set<String>) {
        if isDemo {
            if useSharedDemoStore {
                Self.sharedDemoStorage.withLock { $0 = ids }
            } else {
                localDemoStorage.withLock { $0 = ids }
            }
            return
        }
        userDefaults.set(ids.sorted(), forKey: key)
    }

    public func isDismissed(_ id: String) -> Bool {
        load().contains(id)
    }

    public func dismiss(_ id: String) {
        var current = load()
        current.insert(id)
        save(current)
    }

    public func restore(_ id: String) {
        var current = load()
        current.remove(id)
        save(current)
    }

    public func clearAll() {
        if isDemo {
            if useSharedDemoStore {
                Self.sharedDemoStorage.withLock { $0 = [] }
            } else {
                localDemoStorage.withLock { $0 = [] }
            }
            return
        }
        userDefaults.removeObject(forKey: key)
    }
}

/// Pure-Swift, zero-token deterministic aggregation engine for the Trackers Hub.
public enum TrackersHubEngine {
    public static func canonicalDedupKey(for entity: StructuredEntity) -> String {
        switch entity {
        case .parcel(let parcel):
            let tracking = parcel.trackingNumber
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            return "parcel:\(parcel.carrier.rawValue):\(tracking)"
        case .travel(let travel):
            let code = travel.code
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            let departure = (travel.departureText ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            return "travel:\(travel.mode.rawValue):\(code):\(departure)"
        case .bill(let bill):
            let merchant = bill.merchant
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let invoiceOrAmount = (bill.invoiceNumber ?? bill.copyableAmount)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            return "bill:\(merchant):\(invoiceOrAmount)"
        }
    }

    public static func aggregate(
        messages: [MessageSummary],
        cachedBodies: [String: String] = [:],
        dismissedIds: Set<String> = [],
        includeDismissed: Bool = false
    ) -> [TrackerHubItem] {
        var byKey: [String: TrackerHubItem] = [:]

        for msg in messages {
            guard !msg.id.isEmpty, !msg.isDraft else { continue }
            let lowerFolder = msg.folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lowerFolder == "trash" || lowerFolder == "spam" || lowerFolder == "junk" {
                continue
            }

            let bodyText = combinedTextBody(snippet: msg.snippet, cachedBody: cachedBodies[msg.id])
            let entities = StructuredEntityExtractor.extract(
                subject: msg.subject,
                senderName: msg.from.name,
                senderAddress: msg.from.address,
                textBody: bodyText,
                htmlBody: nil
            )
            guard !entities.isEmpty else { continue }

            let resolvedSenderName: String = {
                let name = msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return name.isEmpty ? msg.from.address : name
            }()

            for entity in entities {
                let key = canonicalDedupKey(for: entity)
                let candidate = TrackerHubItem(
                    dedupKey: key,
                    entity: entity,
                    messageId: msg.id,
                    accountId: msg.accountId,
                    senderName: resolvedSenderName,
                    senderAddress: msg.from.address,
                    subject: msg.subject,
                    receivedAt: msg.dateTs,
                    isDismissed: dismissedIds.contains(key),
                    isDemoSample: false
                )

                if let existing = byKey[key] {
                    if candidate.receivedAt > existing.receivedAt
                        || (candidate.receivedAt == existing.receivedAt && candidate.messageId < existing.messageId) {
                        byKey[key] = candidate
                    }
                } else {
                    byKey[key] = candidate
                }
            }
        }

        let sorted = byKey.values.sorted { lhs, rhs in
            if lhs.receivedAt != rhs.receivedAt {
                return lhs.receivedAt > rhs.receivedAt
            }
            return lhs.dedupKey < rhs.dedupKey
        }

        if includeDismissed {
            return sorted
        }
        return sorted.filter { !$0.isDismissed }
    }

    public static func mergeDemoShowcase(
        extracted: [TrackerHubItem],
        localeCode: String,
        dismissedIds: Set<String> = [],
        includeDismissed: Bool = true
    ) -> [TrackerHubItem] {
        var byKey: [String: TrackerHubItem] = [:]
        var coveredCategories: Set<TrackersHubCategory> = []

        for item in extracted {
            let updated = item.withDismissed(dismissedIds.contains(item.dedupKey))
            byKey[updated.dedupKey] = updated
            coveredCategories.insert(updated.category)
        }

        if coveredCategories.count < 3 {
            for sample in demoShowcaseItems(localeCode: localeCode) where !coveredCategories.contains(sample.category) {
                let updated = sample.withDismissed(dismissedIds.contains(sample.dedupKey))
                if byKey[updated.dedupKey] == nil {
                    byKey[updated.dedupKey] = updated
                }
            }
        }

        let sorted = byKey.values.sorted { lhs, rhs in
            if lhs.receivedAt != rhs.receivedAt {
                return lhs.receivedAt > rhs.receivedAt
            }
            return lhs.dedupKey < rhs.dedupKey
        }

        if includeDismissed {
            return sorted
        }
        return sorted.filter { !$0.isDismissed }
    }

    public static func summarize(items: [TrackerHubItem]) -> TrackersHubSummary {
        var parcelCount = 0
        var travelCount = 0
        var billCount = 0
        var inTransitParcelCount = 0
        var dueBillCount = 0
        var dismissedCount = 0

        for item in items {
            if item.isDismissed {
                dismissedCount += 1
                continue
            }
            switch item.entity {
            case .parcel(let parcel):
                parcelCount += 1
                if parcel.status != .delivered {
                    inTransitParcelCount += 1
                }
            case .travel:
                travelCount += 1
            case .bill(let bill):
                billCount += 1
                if bill.status == .due {
                    dueBillCount += 1
                }
            }
        }

        return TrackersHubSummary(
            totalCount: parcelCount + travelCount + billCount,
            parcelCount: parcelCount,
            travelCount: travelCount,
            billCount: billCount,
            inTransitParcelCount: inTransitParcelCount,
            upcomingTravelCount: travelCount,
            dueBillCount: dueBillCount,
            dismissedCount: dismissedCount
        )
    }

    public static func filter(
        items: [TrackerHubItem],
        category: TrackersHubCategory,
        query: String,
        localeCode: String = "en"
    ) -> [TrackerHubItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            if let kind = category.entityKind, item.entity.kind != kind {
                return false
            }
            if !trimmed.isEmpty && !item.matches(query: trimmed, localeCode: localeCode) {
                return false
            }
            return true
        }
    }

    public static func demoShowcaseItems(localeCode: String) -> [TrackerHubItem] {
        let zh = AppLanguage.from(code: localeCode) == .zhHans
        let baseTs = Int64(Date().timeIntervalSince1970)

        let sfParcel = ParcelEntity(
            carrier: .sfExpress,
            trackingNumber: "SF1628890412378",
            status: .inTransit,
            etaText: zh ? "明日 14:00 前送达" : "Tomorrow by 14:00"
        )
        let upsParcel = ParcelEntity(
            carrier: .ups,
            trackingNumber: "1Z999AA10123456784",
            status: .outForDelivery,
            etaText: zh ? "今日派送中" : "Today by 18:00"
        )
        let flightTravel = TravelEntity(
            mode: .flight,
            code: "CA1831",
            route: "PEK → SHA",
            departureText: zh ? "01-03 08:30" : "Jan 03 · 08:30",
            pnr: "K8X9M2"
        )
        let trainTravel = TravelEntity(
            mode: .train,
            code: "G1",
            route: zh ? "北京南 → 上海虹桥" : "Beijing South → Shanghai Hongqiao",
            departureText: zh ? "01-05 09:00" : "Jan 05 · 09:00",
            pnr: "E928174"
        )
        let cloudBill = BillEntity(
            merchant: zh ? "AWS 云服务" : "Amazon Web Services",
            formattedAmount: "$148.50",
            copyableAmount: "$148.50",
            currency: "USD",
            invoiceNumber: "INV-2026-8841",
            dateText: zh ? "到期日 01-10" : "Due Jan 10",
            status: .due
        )
        let telecomBill = BillEntity(
            merchant: zh ? "中国联通" : "Apple One Premier",
            formattedAmount: zh ? "¥129.00" : "$37.95",
            copyableAmount: zh ? "¥129.00" : "$37.95",
            currency: zh ? "CNY" : "USD",
            invoiceNumber: zh ? "BILL-202612" : "APL-904218",
            dateText: zh ? "12-28 已扣款" : "Paid Dec 28",
            status: .paid
        )

        let raw: [(StructuredEntity, String, String, String, String, Int64)] = [
            (
                .parcel(upsParcel),
                "demo-tracker-parcel-ups",
                zh ? "UPS 物流" : "UPS Delivery",
                "notify@ups.com",
                zh ? "您的 UPS 包裹 1Z999AA10123456784 正在派送中" : "UPS Update: Package 1Z999AA10123456784 Out for Delivery",
                baseTs - 1_200
            ),
            (
                .travel(flightTravel),
                "demo-tracker-travel-flight",
                zh ? "中国国际航空" : "Air China",
                "booking@airchina.com",
                zh ? "行程单确认：CA1831 北京首都 → 上海虹桥" : "Flight Itinerary Confirmed: CA1831 PEK → SHA",
                baseTs - 3_600
            ),
            (
                .bill(cloudBill),
                "demo-tracker-bill-cloud",
                zh ? "AWS 账单中心" : "AWS Billing",
                "billing@amazonaws.com",
                zh ? "账单提醒：AWS 12 月账单 $148.50 待支付" : "AWS Invoice #INV-2026-8841 — $148.50 Due",
                baseTs - 7_200
            ),
            (
                .parcel(sfParcel),
                "demo-tracker-parcel-sf",
                zh ? "顺丰速运" : "SF Express",
                "service@sf-express.com",
                zh ? "顺丰速运快件 SF1628890412378 运输中" : "SF Express Shipment SF1628890412378 In Transit",
                baseTs - 14_400
            ),
            (
                .travel(trainTravel),
                "demo-tracker-travel-train",
                zh ? "铁路 12306" : "China Railway 12306",
                "ticket@12306.cn",
                zh ? "电子客票：G1 次 北京南 → 上海虹桥" : "High-Speed Rail E-Ticket: G1 Beijing South → Shanghai",
                baseTs - 21_600
            ),
            (
                .bill(telecomBill),
                "demo-tracker-bill-paid",
                zh ? "中国联通账单" : "Apple Services",
                zh ? "bill@chinaunicom.cn" : "no_reply@email.apple.com",
                zh ? "电子发票：12 月话费 ¥129.00 已支付" : "Your Receipt from Apple — $37.95 Paid",
                baseTs - 36_000
            ),
        ]

        return raw.map { entity, msgId, senderName, senderAddr, subject, ts in
            TrackerHubItem(
                dedupKey: canonicalDedupKey(for: entity),
                entity: entity,
                messageId: msgId,
                accountId: "demo-account",
                senderName: senderName,
                senderAddress: senderAddr,
                subject: subject,
                receivedAt: ts,
                isDismissed: false,
                isDemoSample: true
            )
        }
    }

    private static func combinedTextBody(snippet: String, cachedBody: String?) -> String {
        let trimmedSnippet = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = cachedBody?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmedBody.isEmpty {
            return trimmedSnippet
        }
        if trimmedSnippet.isEmpty || trimmedBody.contains(trimmedSnippet) {
            return trimmedBody
        }
        return "\(trimmedSnippet)\n\(trimmedBody)"
    }
}
