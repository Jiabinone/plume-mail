import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

@Suite("Tracker Radar Presentation Tests")
struct TrackerRadarPresentationTests {
    @Test func exactPolicyProducesCompactBadgeNoTooltipAndDisablesMatchingAction() {
        let host = AttributedTrackerHost(
            host: "u48291.ct.sendgrid.net",
            vendorName: "SendGrid",
            category: .espDelivery,
            risk: .low,
            blockedCount: 34,
            messageCount: 19,
            shareRatio: 0.283,
            currentPolicyLevel: .blocked,
            matchedPolicyDomain: "u48291.ct.sendgrid.net"
        )

        let en = TrackerRadarRowPresentation(
            item: host,
            isBusy: false,
            hasDeleteHandler: true,
            localeCode: "en"
        )
        #expect(en.isExactMatch)
        #expect(!en.isInheritedPolicy)
        #expect(en.canRemoveExactPolicy)
        #expect(en.policyBadgeText == DomainTrustLevel.blocked.localizedTitle(localeCode: "en"))
        #expect(en.policyTooltip == nil)
        #expect(en.actions.map(\.level) == [.blocked, .suspicious, .trusted])
        #expect(en.actions[0].isActiveExact)
        #expect(!en.actions[0].isEnabled)
        #expect(!en.actions[1].isActiveExact)
        #expect(en.actions[1].isEnabled)
        #expect(!en.actions[2].isActiveExact)
        #expect(en.actions[2].isEnabled)

        let zh = TrackerRadarRowPresentation(
            item: host,
            isBusy: false,
            hasDeleteHandler: true,
            localeCode: "zh-Hans"
        )
        #expect(zh.policyBadgeText == DomainTrustLevel.blocked.localizedTitle(localeCode: "zh-Hans"))
        #expect(zh.actions.map(\.title) == [
            TrackerRadarL10n.string("tracker_radar.action.block", localeCode: "zh-Hans"),
            TrackerRadarL10n.string("tracker_radar.action.suspicious", localeCode: "zh-Hans"),
            TrackerRadarL10n.string("tracker_radar.action.trust", localeCode: "zh-Hans"),
        ])
    }

    @Test func inheritedLongDomainPolicyStaysCompactInBadgeAndPreservesFullTooltip() {
        let parentDomain = "sub.marketing-platform.example.com"
        let host = AttributedTrackerHost(
            host: "px.sub.marketing-platform.example.com",
            vendorName: "Unknown",
            category: .unknown,
            risk: .medium,
            blockedCount: 12,
            messageCount: 5,
            shareRatio: 0.25,
            currentPolicyLevel: .suspicious,
            matchedPolicyDomain: parentDomain
        )

        let en = TrackerRadarRowPresentation(
            item: host,
            isBusy: false,
            hasDeleteHandler: true,
            localeCode: "en"
        )
        #expect(!en.isExactMatch)
        #expect(en.isInheritedPolicy)
        #expect(!en.canRemoveExactPolicy)
        #expect(en.policyBadgeText == "\(DomainTrustLevel.suspicious.localizedTitle(localeCode: "en")) · Inherited")
        #expect(!(en.policyBadgeText?.contains(parentDomain) ?? true))
        #expect(en.policyTooltip?.contains(parentDomain) == true)
        #expect(en.policyTooltip?.contains("via \(parentDomain)") == true)
        #expect(en.actions.allSatisfy { !$0.isActiveExact && $0.isEnabled })

        let zh = TrackerRadarRowPresentation(
            item: host,
            isBusy: false,
            hasDeleteHandler: true,
            localeCode: "zh-Hans"
        )
        #expect(zh.policyBadgeText == "\(DomainTrustLevel.suspicious.localizedTitle(localeCode: "zh-Hans")) · 继承策略")
        #expect(zh.policyTooltip?.contains("继承自 \(parentDomain)") == true)
    }

    @Test func busyAndMissingDeleteHandlerAndNilPolicyConstrainActionStates() {
        let noPolicyHost = AttributedTrackerHost(
            host: "t.yesware.com",
            vendorName: "Yesware",
            category: .salesSpyPixel,
            risk: .high,
            blockedCount: 11,
            messageCount: 7,
            shareRatio: 0.1,
            currentPolicyLevel: nil,
            matchedPolicyDomain: nil
        )
        let nonePresentation = TrackerRadarRowPresentation(
            item: noPolicyHost,
            isBusy: false,
            hasDeleteHandler: true,
            localeCode: "en"
        )
        #expect(!nonePresentation.isExactMatch)
        #expect(!nonePresentation.isInheritedPolicy)
        #expect(!nonePresentation.canRemoveExactPolicy)
        #expect(nonePresentation.policyBadgeText == nil)
        #expect(nonePresentation.policyTooltip == nil)
        #expect(nonePresentation.actions.allSatisfy { !$0.isActiveExact && $0.isEnabled })

        let exactBusyNoDelete = TrackerRadarRowPresentation(
            host: "T.YESWARE.COM.",
            currentPolicyLevel: .trusted,
            matchedPolicyDomain: "t.yesware.com",
            isBusy: true,
            hasDeleteHandler: false,
            localeCode: "en"
        )
        #expect(exactBusyNoDelete.isExactMatch)
        #expect(!exactBusyNoDelete.canRemoveExactPolicy)
        #expect(exactBusyNoDelete.actions.allSatisfy { !$0.isEnabled })
        #expect(exactBusyNoDelete.actions[2].isActiveExact)
    }

    @Test func categoryLegendItemsSortByBlockedCountDescendingWithAccurateShare() {
        let report = TrackerRadarEngine.buildReport(
            stats: TrackerRadarEngine.demoShowcaseStats(),
            policies: [],
            isDemoSample: true
        )
        let items = TrackerRadarRowPresentation.categoryLegendItems(from: report)

        #expect(items.count == 5)
        // Marketing (22+18+15=55), ESP (34), Sales Spy (11+6=17), Analytics (9), Unknown (5)
        #expect(items.map(\.category) == [
            .marketingAutomation,
            .espDelivery,
            .salesSpyPixel,
            .analyticsAd,
            .unknown,
        ])
        #expect(items.map(\.count) == [55, 34, 17, 9, 5])
        #expect(abs(items[0].shareRatio - (55.0 / 120.0)) < 0.0001)
        #expect(items[0].sharePercentText == "46%")
        #expect(items[1].sharePercentText == "28%")
        #expect(items[4].sharePercentText == "4%")

        let emptyItems = TrackerRadarRowPresentation.categoryLegendItems(from: .empty)
        #expect(emptyItems.isEmpty)
    }

    @Test func smallNonZeroCategoryShareFormatsAsUnderOnePercent() {
        let report = TrackerRadarReport(
            totalTrackersBlocked: 1000,
            messagesScanned: 100,
            messagesWithTrackers: 50,
            exposureRate: 0.5,
            uniqueNetworks: 2,
            grade: .d,
            hosts: [],
            vendorRollups: [],
            categoryCounts: [
                .espDelivery: 998,
                .salesSpyPixel: 2,
                .unknown: 0,
            ]
        )

        let items = TrackerRadarRowPresentation.categoryLegendItems(from: report)
        #expect(items.map(\.category) == [.espDelivery, .salesSpyPixel])
        #expect(items[0].sharePercentText == "100%")
        #expect(items[1].sharePercentText == "<1%")
    }

    @Test func localizationTablesRetainFullParityWithNewPresentationKeys() {
        let enKeys = Set(TrackerRadarL10n.enTable.keys)
        let zhKeys = Set(TrackerRadarL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(enKeys.contains("tracker_radar.row.policy_inherited_short"))
        #expect(enKeys.contains("tracker_radar.distribution.reset_filter"))
        #expect(TrackerRadarL10n.string("tracker_radar.row.policy_inherited_short", localeCode: "en") == "Inherited")
        #expect(TrackerRadarL10n.string("tracker_radar.row.policy_inherited_short", localeCode: "zh-Hans") == "继承策略")
    }
}
