import Foundation
import PlumeModels

/// Action button specification for a tracker host row (`Block`, `Suspicious`, `Trust`).
public struct TrackerRadarPolicyActionSpec: Equatable, Hashable, Sendable, Identifiable {
    public var id: DomainTrustLevel { level }
    public let level: DomainTrustLevel
    public let title: String
    public let isActiveExact: Bool
    public let isEnabled: Bool

    public init(
        level: DomainTrustLevel,
        title: String,
        isActiveExact: Bool,
        isEnabled: Bool
    ) {
        self.level = level
        self.title = title
        self.isActiveExact = isActiveExact
        self.isEnabled = isEnabled
    }
}

/// Interactive category breakdown item sorted by intercepted tracker volume descending.
public struct TrackerRadarCategoryLegendItem: Equatable, Hashable, Sendable, Identifiable {
    public var id: TrackerVendorCategory { category }
    public let category: TrackerVendorCategory
    public let count: Int
    public let shareRatio: Double
    public let sharePercentText: String

    public init(
        category: TrackerVendorCategory,
        count: Int,
        shareRatio: Double,
        sharePercentText: String
    ) {
        self.category = category
        self.count = count
        self.shareRatio = shareRatio
        self.sharePercentText = sharePercentText
    }

    public func localizedShortTitle(localeCode: String) -> String {
        category.localizedShortTitle(localeCode: localeCode)
    }

    public func localizedTitle(localeCode: String) -> String {
        category.localizedTitle(localeCode: localeCode)
    }
}

/// Pure presentation model for a single tracker host row and category legend items.
public struct TrackerRadarRowPresentation: Equatable, Hashable, Sendable {
    public let host: String
    public let policyLevel: DomainTrustLevel?
    public let matchedPolicyDomain: String?
    public let isExactMatch: Bool
    public let isInheritedPolicy: Bool
    public let canRemoveExactPolicy: Bool
    public let policyBadgeText: String?
    public let policyTooltip: String?
    public let actions: [TrackerRadarPolicyActionSpec]

    private static let orderedActionLevels: [DomainTrustLevel] = [.blocked, .suspicious, .trusted]

    public init(
        host: String,
        currentPolicyLevel: DomainTrustLevel?,
        matchedPolicyDomain: String?,
        isBusy: Bool = false,
        hasDeleteHandler: Bool = true,
        localeCode: String = "en"
    ) {
        let normalizedHost = TrackerRadarEngine.normalizeHost(host)
        let normalizedMatched = matchedPolicyDomain
            .map(TrackerRadarEngine.normalizeHost)
            .flatMap { $0.isEmpty ? nil : $0 }

        self.host = normalizedHost.isEmpty ? host : normalizedHost
        self.policyLevel = currentPolicyLevel
        self.matchedPolicyDomain = normalizedMatched

        if let currentPolicyLevel {
            let exact = (normalizedMatched == self.host)
            let inherited = (normalizedMatched != nil && !exact)
            self.isExactMatch = exact
            self.isInheritedPolicy = inherited
            self.canRemoveExactPolicy = hasDeleteHandler && exact

            let levelTitle = currentPolicyLevel.localizedTitle(localeCode: localeCode)
            if inherited, let inheritedDomain = normalizedMatched {
                let shortTag = TrackerRadarL10n.string("tracker_radar.row.policy_inherited_short", localeCode: localeCode)
                self.policyBadgeText = "\(levelTitle) · \(shortTag)"
                let viaText = TrackerRadarL10n.format("tracker_radar.row.policy_inherited", localeCode: localeCode, inheritedDomain)
                self.policyTooltip = "\(levelTitle) (\(viaText))"
            } else {
                self.policyBadgeText = levelTitle
                self.policyTooltip = nil
            }
        } else {
            self.isExactMatch = false
            self.isInheritedPolicy = false
            self.canRemoveExactPolicy = false
            self.policyBadgeText = nil
            self.policyTooltip = nil
        }

        let exactMatch = self.isExactMatch
        self.actions = Self.orderedActionLevels.map { actionLevel in
            let isActiveExact = (currentPolicyLevel == actionLevel) && exactMatch
            return TrackerRadarPolicyActionSpec(
                level: actionLevel,
                title: Self.actionTitle(for: actionLevel, localeCode: localeCode),
                isActiveExact: isActiveExact,
                isEnabled: !isBusy && !isActiveExact
            )
        }
    }

    public init(
        item: AttributedTrackerHost,
        isBusy: Bool = false,
        hasDeleteHandler: Bool = true,
        localeCode: String = "en"
    ) {
        self.init(
            host: item.host,
            currentPolicyLevel: item.currentPolicyLevel,
            matchedPolicyDomain: item.matchedPolicyDomain,
            isBusy: isBusy,
            hasDeleteHandler: hasDeleteHandler,
            localeCode: localeCode
        )
    }

    /// Computes non-empty category legend items sorted by blocked count descending.
    public static func categoryLegendItems(from report: TrackerRadarReport) -> [TrackerRadarCategoryLegendItem] {
        let nonZero = TrackerVendorCategory.allCases.compactMap { category -> (TrackerVendorCategory, Int)? in
            let count = report.count(for: category)
            return count > 0 ? (category, count) : nil
        }
        guard !nonZero.isEmpty else { return [] }

        let total = max(1, nonZero.reduce(0) { $0 + $1.1 })
        let sorted = nonZero.sorted { lhs, rhs in
            if lhs.1 != rhs.1 {
                return lhs.1 > rhs.1
            }
            let lhsIndex = TrackerVendorCategory.allCases.firstIndex(of: lhs.0) ?? 0
            let rhsIndex = TrackerVendorCategory.allCases.firstIndex(of: rhs.0) ?? 0
            return lhsIndex < rhsIndex
        }

        return sorted.map { category, count in
            let ratio = min(1.0, max(0.0, Double(count) / Double(total)))
            let percentText = formatCompactSharePercent(ratio: ratio, count: count)
            return TrackerRadarCategoryLegendItem(
                category: category,
                count: count,
                shareRatio: ratio,
                sharePercentText: percentText
            )
        }
    }

    private static func formatCompactSharePercent(ratio: Double, count: Int) -> String {
        guard count > 0 else { return "0%" }
        if ratio < 0.005 {
            return "<1%"
        }
        return String(format: "%.0f%%", locale: Locale(identifier: "en_US_POSIX"), ratio * 100.0)
    }

    private static func actionTitle(for level: DomainTrustLevel, localeCode: String) -> String {
        switch level {
        case .blocked:
            return TrackerRadarL10n.string("tracker_radar.action.block", localeCode: localeCode)
        case .suspicious:
            return TrackerRadarL10n.string("tracker_radar.action.suspicious", localeCode: localeCode)
        case .trusted:
            return TrackerRadarL10n.string("tracker_radar.action.trust", localeCode: localeCode)
        }
    }
}
