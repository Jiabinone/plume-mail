import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

private func makePresentationItem(
    dedupKey: String = "test:key",
    entity: StructuredEntity,
    senderName: String = "Sender",
    subject: String = "Subject",
    isDismissed: Bool = false,
    isDemoSample: Bool = false
) -> TrackerHubItem {
    TrackerHubItem(
        dedupKey: dedupKey,
        entity: entity,
        messageId: "msg-1",
        accountId: "acct-1",
        senderName: senderName,
        senderAddress: "sender@example.com",
        subject: subject,
        receivedAt: 1_760_000_000,
        isDismissed: isDismissed,
        isDemoSample: isDemoSample
    )
}

@Test func trackersHubPresentationBadgesForParcelTravelAndBill() {
    let deliveredParcel = makePresentationItem(
        entity: .parcel(ParcelEntity(carrier: .sfExpress, trackingNumber: "SF123", status: .delivered))
    )
    let parcelPresentationEn = TrackersHubCardPresentation(item: deliveredParcel, localeCode: "en")
    #expect(parcelPresentationEn.badges.map(\.id) == ["category", "status"])
    #expect(parcelPresentationEn.badges[0].title == "Package Tracking")
    #expect(parcelPresentationEn.badges[0].systemImage == "shippingbox.fill")
    #expect(parcelPresentationEn.badges[0].tone == .entityAccent)
    #expect(parcelPresentationEn.badges[1].title == "Delivered")
    #expect(parcelPresentationEn.badges[1].tone == .success)

    let outForDeliveryParcel = makePresentationItem(
        entity: .parcel(ParcelEntity(carrier: .ups, trackingNumber: "1Z999", status: .outForDelivery))
    )
    let parcelPresentationZh = TrackersHubCardPresentation(item: outForDeliveryParcel, localeCode: "zh-Hans")
    #expect(parcelPresentationZh.badges[0].title == "物流追踪")
    #expect(parcelPresentationZh.badges[1].title == "派送中")
    #expect(parcelPresentationZh.badges[1].tone == .warning)

    let inTransitParcel = makePresentationItem(
        entity: .parcel(ParcelEntity(carrier: .dhl, trackingNumber: "DHL1", status: .inTransit))
    )
    #expect(TrackersHubCardPresentation(item: inTransitParcel, localeCode: "en").badges[1].tone == .otp)

    let flight = makePresentationItem(
        entity: .travel(TravelEntity(mode: .flight, code: "CA1831", route: "PEK → SHA"))
    )
    let flightPresentation = TrackersHubCardPresentation(item: flight, localeCode: "en")
    #expect(flightPresentation.badges.count == 1)
    #expect(flightPresentation.badges[0].id == "category")
    #expect(flightPresentation.badges[0].title == "Flight Itinerary")
    #expect(flightPresentation.badges[0].systemImage == "airplane")

    let train = makePresentationItem(
        entity: .travel(TravelEntity(mode: .train, code: "G1"))
    )
    let trainPresentationZh = TrackersHubCardPresentation(item: train, localeCode: "zh-Hans")
    #expect(trainPresentationZh.badges.count == 1)
    #expect(trainPresentationZh.badges[0].title == "列车行程")
    #expect(trainPresentationZh.badges[0].systemImage == "tram.fill")

    let dueBill = makePresentationItem(
        entity: .bill(BillEntity(merchant: "AWS", formattedAmount: "$148.50", status: .due))
    )
    let dueBillPresentation = TrackersHubCardPresentation(item: dueBill, localeCode: "en")
    #expect(dueBillPresentation.badges.map(\.id) == ["category", "status"])
    #expect(dueBillPresentation.badges[0].title == "Bill Summary")
    #expect(dueBillPresentation.badges[0].systemImage == "doc.text.fill")
    #expect(dueBillPresentation.badges[1].title == "Due")
    #expect(dueBillPresentation.badges[1].tone == .warning)

    let unknownBill = makePresentationItem(
        entity: .bill(BillEntity(merchant: "Acme", formattedAmount: "$10.00", status: .unknown))
    )
    #expect(TrackersHubCardPresentation(item: unknownBill, localeCode: "en").badges.map(\.id) == ["category"])
}

@Test func trackersHubPresentationBadgesIncludeHiddenAndSampleDeterministically() {
    let bill = BillEntity(merchant: "AWS", formattedAmount: "$148.50", status: .paid)

    let dismissedOnly = makePresentationItem(entity: .bill(bill), isDismissed: true, isDemoSample: false)
    let dismissedBadges = TrackersHubCardPresentation(item: dismissedOnly, localeCode: "en").badges
    #expect(dismissedBadges.map(\.id) == ["category", "status", "hidden"])
    #expect(dismissedBadges[2].title == "Hidden")
    #expect(dismissedBadges[2].tone == .neutral)

    let sampleOnly = makePresentationItem(entity: .bill(bill), isDismissed: false, isDemoSample: true)
    let sampleBadges = TrackersHubCardPresentation(item: sampleOnly, localeCode: "zh-Hans").badges
    #expect(sampleBadges.map(\.id) == ["category", "status", "sample"])
    #expect(sampleBadges[2].title == "示例")
    #expect(sampleBadges[2].tone == .neutral)

    let both = makePresentationItem(entity: .bill(bill), isDismissed: true, isDemoSample: true)
    let bothBadges = TrackersHubCardPresentation(item: both, localeCode: "zh-Hans").badges
    #expect(bothBadges.map(\.id) == ["category", "status", "hidden", "sample"])
    #expect(bothBadges[2].title == "已隐藏")
    #expect(bothBadges[3].title == "示例")
}

@Test func trackersHubPresentationCopyAndActionLabels() {
    let parcel = makePresentationItem(
        dedupKey: "parcel:sf:SF123",
        entity: .parcel(ParcelEntity(carrier: .sfExpress, trackingNumber: "SF123", status: .inTransit))
    )
    let parcelPresentation = TrackersHubCardPresentation(item: parcel, localeCode: "en")
    #expect(parcelPresentation.copyActions.count == 1)
    #expect(parcelPresentation.copyActions[0].tokenId == "parcel:sf:SF123:primary")
    #expect(parcelPresentation.copyActions[0].value == "SF123")
    #expect(parcelPresentation.copyActions[0].label == "Copy")
    #expect(parcelPresentation.copyActions[0].isPrimary)
    #expect(parcelPresentation.openEmailLabel == "Open Email")
    #expect(parcelPresentation.toggleVisibilityLabel == "Hide")

    let travelWithPnr = makePresentationItem(
        dedupKey: "travel:flight:CA1831",
        entity: .travel(TravelEntity(mode: .flight, code: "CA1831", pnr: "K8X9M2")),
        isDismissed: true
    )
    let travelPresentationZh = TrackersHubCardPresentation(item: travelWithPnr, localeCode: "zh-Hans")
    #expect(travelPresentationZh.copyActions.count == 2)
    #expect(travelPresentationZh.copyActions[0].value == "CA1831")
    #expect(travelPresentationZh.copyActions[0].label == "复制")
    #expect(travelPresentationZh.copyActions[0].isPrimary)
    #expect(travelPresentationZh.copyActions[1].tokenId == "travel:flight:CA1831:secondary")
    #expect(travelPresentationZh.copyActions[1].value == "K8X9M2")
    #expect(travelPresentationZh.copyActions[1].label == "确认码")
    #expect(!travelPresentationZh.copyActions[1].isPrimary)
    #expect(travelPresentationZh.openEmailLabel == "查看原邮件")
    #expect(travelPresentationZh.toggleVisibilityLabel == "恢复")

    let billWithInvoice = makePresentationItem(
        dedupKey: "bill:aws:inv1",
        entity: .bill(BillEntity(merchant: "AWS", formattedAmount: "$148.50", copyableAmount: "$148.50", invoiceNumber: "INV-2026"))
    )
    let billPresentationEn = TrackersHubCardPresentation(item: billWithInvoice, localeCode: "en")
    #expect(billPresentationEn.copyActions.count == 2)
    #expect(billPresentationEn.copyActions[0].value == "$148.50")
    #expect(billPresentationEn.copyActions[1].value == "INV-2026")
    #expect(billPresentationEn.copyActions[1].label == "Invoice #")
}

@Test func trackersHubPresentationSourceSummaryNormalizesAndAvoidsDanglingSeparator() {
    let normal = TrackersHubCardPresentation.sourceSummary(
        senderName: "  Air China \n",
        subject: "Flight Itinerary\nConfirmed: CA1831  "
    )
    #expect(normal.senderName == "Air China")
    #expect(normal.subject == "Flight Itinerary Confirmed: CA1831")
    #expect(normal.inlineText == "Air China · Flight Itinerary Confirmed: CA1831")
    #expect(normal.tooltipText == "Air China · Flight Itinerary Confirmed: CA1831")

    let missingSender = TrackersHubCardPresentation.sourceSummary(senderName: "   ", subject: "Package Shipped")
    #expect(missingSender.inlineText == "Package Shipped")
    #expect(missingSender.tooltipText == "Package Shipped")

    let missingSubject = TrackersHubCardPresentation.sourceSummary(senderName: "SF Express", subject: "")
    #expect(missingSubject.inlineText == "SF Express")
    #expect(missingSubject.tooltipText == "SF Express")

    let bothEmpty = TrackersHubCardPresentation.sourceSummary(senderName: " ", subject: "\n")
    #expect(bothEmpty.inlineText.isEmpty)
    #expect(bothEmpty.tooltipText.isEmpty)
}

@Test func trackersHubControlsPresentationFiltersAndLabels() {
    #expect(!TrackersHubControlsPresentation.hasActiveFilters(category: .all, query: "", showHidden: false))
    #expect(!TrackersHubControlsPresentation.hasActiveFilters(category: .all, query: "   \n ", showHidden: false))
    #expect(TrackersHubControlsPresentation.activeFilterCount(category: .all, query: " ", showHidden: false) == 0)
    #expect(TrackersHubControlsPresentation.activeFiltersSummary(category: .all, query: "", showHidden: false, localeCode: "en") == nil)

    #expect(TrackersHubControlsPresentation.hasActiveFilters(category: .parcel, query: "", showHidden: false))
    #expect(TrackersHubControlsPresentation.activeFilterCount(category: .parcel, query: "SF", showHidden: true) == 3)
    #expect(
        TrackersHubControlsPresentation.activeFiltersSummary(
            category: .travel,
            query: "CA1831",
            showHidden: false,
            localeCode: "en"
        ) == "2 active"
    )
    #expect(
        TrackersHubControlsPresentation.activeFiltersSummary(
            category: .travel,
            query: "CA1831",
            showHidden: false,
            localeCode: "zh-Hans"
        ) == "2 项筛选"
    )

    #expect(TrackersHubControlsPresentation.showHiddenLabel(dismissedCount: 0, localeCode: "en") == "Show Hidden")
    #expect(TrackersHubControlsPresentation.showHiddenLabel(dismissedCount: 3, localeCode: "en") == "Show Hidden (3)")
    #expect(TrackersHubControlsPresentation.showHiddenLabel(dismissedCount: 0, localeCode: "zh-Hans") == "显示已隐藏")
    #expect(TrackersHubControlsPresentation.showHiddenLabel(dismissedCount: 2, localeCode: "zh-Hans") == "显示已隐藏 (2)")

    #expect(TrackersHubControlsPresentation.clearFiltersLabel(localeCode: "en") == "Clear Filters")
    #expect(TrackersHubControlsPresentation.clearFiltersLabel(localeCode: "zh-Hans") == "重置条件")
}

@Test func trackersHubL10nContainsSymmetricControlsKeys() {
    #expect(Set(TrackersHubL10n.enTable.keys) == Set(TrackersHubL10n.zhHansTable.keys))
    #expect(TrackersHubL10n.string("trackers.controls.clear_filters", localeCode: "en") == "Clear Filters")
    #expect(TrackersHubL10n.string("trackers.controls.clear_filters", localeCode: "zh-Hans") == "重置条件")
    #expect(TrackersHubL10n.format("trackers.controls.active_filters", localeCode: "en", Int64(2)) == "2 active")
    #expect(TrackersHubL10n.format("trackers.controls.active_filters", localeCode: "zh-Hans", Int64(2)) == "2 项筛选")
}
