import Foundation
import PlumeModels

/// Classification of an email tracking pixel / link-tracking infrastructure network.
public enum TrackerVendorCategory: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable, Identifiable, Hashable {
    case espDelivery = "esp_delivery"
    case marketingAutomation = "marketing_automation"
    case salesSpyPixel = "sales_spy_pixel"
    case analyticsAd = "analytics_ad"
    case unknown = "unknown"

    public var id: String { rawValue }

    public var l10nKey: String {
        "tracker_radar.category.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        TrackerRadarL10n.string(l10nKey, localeCode: localeCode)
    }

    public func localizedShortTitle(localeCode: String) -> String {
        TrackerRadarL10n.string("tracker_radar.category_short.\(rawValue)", localeCode: localeCode)
    }

    public var systemImage: String {
        switch self {
        case .espDelivery: return "paperplane.fill"
        case .marketingAutomation: return "megaphone.fill"
        case .salesSpyPixel: return "eye.trianglebadge.exclamationmark.fill"
        case .analyticsAd: return "chart.xyaxis.line"
        case .unknown: return "questionmark.diamond.fill"
        }
    }

    public var defaultRisk: TrackerVendorRisk {
        switch self {
        case .espDelivery: return .low
        case .marketingAutomation: return .medium
        case .salesSpyPixel: return .high
        case .analyticsAd: return .high
        case .unknown: return .medium
        }
    }
}

/// Privacy surveillance risk severity of a tracker vendor network.
public enum TrackerVendorRisk: String, CaseIterable, Codable, Sendable, Comparable, Hashable, Identifiable {
    case low
    case medium
    case high

    public var id: String { rawValue }

    private var rank: Int {
        switch self {
        case .low: return 0
        case .medium: return 1
        case .high: return 2
        }
    }

    public static func < (lhs: TrackerVendorRisk, rhs: TrackerVendorRisk) -> Bool {
        lhs.rank < rhs.rank
    }

    public func localizedTitle(localeCode: String) -> String {
        TrackerRadarL10n.string("tracker_radar.risk.\(rawValue)", localeCode: localeCode)
    }
}

/// Overall A–F privacy surveillance exposure letter grade.
public enum TrackerExposureGrade: String, CaseIterable, Codable, Sendable, Hashable, Identifiable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case f = "F"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        TrackerRadarL10n.string("tracker_radar.grade.\(rawValue.lowercased()).title", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        TrackerRadarL10n.string("tracker_radar.grade.\(rawValue.lowercased()).desc", localeCode: localeCode)
    }
}

/// Attribution result for a single raw tracker hostname.
public struct TrackerVendorAttribution: Equatable, Hashable, Sendable {
    public let vendorName: String
    public let matchedSuffix: String?
    public let category: TrackerVendorCategory
    public let risk: TrackerVendorRisk

    public init(
        vendorName: String,
        matchedSuffix: String?,
        category: TrackerVendorCategory,
        risk: TrackerVendorRisk
    ) {
        self.vendorName = vendorName
        self.matchedSuffix = matchedSuffix
        self.category = category
        self.risk = risk
    }

    public func displayVendorName(localeCode: String) -> String {
        if category == .unknown {
            return TrackerRadarL10n.string("tracker_radar.vendor.unknown", localeCode: localeCode)
        }
        return vendorName
    }
}

/// An individual blocked tracker host enriched with vendor attribution and local policy state.
public struct AttributedTrackerHost: Identifiable, Codable, Sendable, Hashable {
    public var id: String { host }
    public let host: String
    public let vendorName: String
    public let category: TrackerVendorCategory
    public let risk: TrackerVendorRisk
    public let blockedCount: Int
    public let messageCount: Int
    public let shareRatio: Double
    public let currentPolicyLevel: DomainTrustLevel?
    public let matchedPolicyDomain: String?

    public init(
        host: String,
        vendorName: String,
        category: TrackerVendorCategory,
        risk: TrackerVendorRisk,
        blockedCount: Int,
        messageCount: Int,
        shareRatio: Double,
        currentPolicyLevel: DomainTrustLevel? = nil,
        matchedPolicyDomain: String? = nil
    ) {
        self.host = host
        self.vendorName = vendorName
        self.category = category
        self.risk = risk
        self.blockedCount = blockedCount
        self.messageCount = messageCount
        self.shareRatio = shareRatio
        self.currentPolicyLevel = currentPolicyLevel
        self.matchedPolicyDomain = matchedPolicyDomain
    }

    public func displayVendorName(localeCode: String) -> String {
        if category == .unknown {
            return TrackerRadarL10n.string("tracker_radar.vendor.unknown", localeCode: localeCode)
        }
        return vendorName
    }

    public var sharePercentText: String {
        String(format: "%.1f%%", locale: Locale(identifier: "en_US_POSIX"), shareRatio * 100.0)
    }
}

/// Aggregated leaderboard entry grouped by attributed tracker vendor network.
public struct TrackerVendorRollup: Identifiable, Codable, Sendable, Hashable {
    public var id: String { "\(category.rawValue)::\(vendorName)" }
    public let vendorName: String
    public let category: TrackerVendorCategory
    public let risk: TrackerVendorRisk
    public let blockedCount: Int
    public let hostCount: Int
    public let messageCount: Int
    public let shareRatio: Double

    public init(
        vendorName: String,
        category: TrackerVendorCategory,
        risk: TrackerVendorRisk,
        blockedCount: Int,
        hostCount: Int,
        messageCount: Int,
        shareRatio: Double
    ) {
        self.vendorName = vendorName
        self.category = category
        self.risk = risk
        self.blockedCount = blockedCount
        self.hostCount = hostCount
        self.messageCount = messageCount
        self.shareRatio = shareRatio
    }

    public func displayVendorName(localeCode: String) -> String {
        if category == .unknown {
            return TrackerRadarL10n.string("tracker_radar.vendor.unknown", localeCode: localeCode)
        }
        return vendorName
    }

    public var sharePercentText: String {
        String(format: "%.1f%%", locale: Locale(identifier: "en_US_POSIX"), shareRatio * 100.0)
    }
}

/// Complete privacy surveillance radar report built from `PrivacyShieldStats` and local policies.
public struct TrackerRadarReport: Codable, Sendable, Hashable {
    public let totalTrackersBlocked: Int
    public let messagesScanned: Int
    public let messagesWithTrackers: Int
    public let exposureRate: Double
    public let uniqueNetworks: Int
    public let grade: TrackerExposureGrade
    public let hosts: [AttributedTrackerHost]
    public let vendorRollups: [TrackerVendorRollup]
    public let categoryCounts: [TrackerVendorCategory: Int]
    public let isDemoSample: Bool

    public static let empty = TrackerRadarReport(
        totalTrackersBlocked: 0,
        messagesScanned: 0,
        messagesWithTrackers: 0,
        exposureRate: 0.0,
        uniqueNetworks: 0,
        grade: .a,
        hosts: [],
        vendorRollups: [],
        categoryCounts: [:],
        isDemoSample: false
    )

    public init(
        totalTrackersBlocked: Int,
        messagesScanned: Int,
        messagesWithTrackers: Int,
        exposureRate: Double,
        uniqueNetworks: Int,
        grade: TrackerExposureGrade,
        hosts: [AttributedTrackerHost],
        vendorRollups: [TrackerVendorRollup],
        categoryCounts: [TrackerVendorCategory: Int],
        isDemoSample: Bool = false
    ) {
        self.totalTrackersBlocked = totalTrackersBlocked
        self.messagesScanned = messagesScanned
        self.messagesWithTrackers = messagesWithTrackers
        self.exposureRate = exposureRate
        self.uniqueNetworks = uniqueNetworks
        self.grade = grade
        self.hosts = hosts
        self.vendorRollups = vendorRollups
        self.categoryCounts = categoryCounts
        self.isDemoSample = isDemoSample
    }

    public var exposurePercentText: String {
        String(format: "%.1f%%", locale: Locale(identifier: "en_US_POSIX"), exposureRate * 100.0)
    }

    public func count(for category: TrackerVendorCategory) -> Int {
        categoryCounts[category] ?? 0
    }
}
