import Foundation
import PlumeModels

/// Risk categories flagged for an outbound URL in an email draft.
public enum OutboundComposeLinkRisk: String, Codable, Sendable, CaseIterable, Hashable {
    case trackingParams
    case insecureHttp
    case punycodeHost
    case excessiveLength
}

/// A unique flagged outbound URL discovered in a compose draft body.
public struct OutboundComposeLinkItem: Identifiable, Equatable, Sendable, Hashable {
    public let id: String
    public let rawUrl: String
    public let cleanUrl: String
    public let host: String
    public let strippedParams: [String]
    public let risks: [OutboundComposeLinkRisk]
    public let occurrenceCount: Int

    public init(
        id: String? = nil,
        rawUrl: String,
        cleanUrl: String,
        host: String,
        strippedParams: [String],
        risks: [OutboundComposeLinkRisk],
        occurrenceCount: Int = 1
    ) {
        self.id = id ?? rawUrl
        self.rawUrl = rawUrl
        self.cleanUrl = cleanUrl
        self.host = host
        self.strippedParams = strippedParams
        self.risks = risks
        self.occurrenceCount = max(1, occurrenceCount)
    }

    public var hasTrackingParams: Bool {
        !strippedParams.isEmpty
    }
}

/// Summary of flagged outbound URLs in an in-progress compose draft.
public struct OutboundLinkAuditReport: Equatable, Sendable {
    public static let empty = OutboundLinkAuditReport(items: [])

    public let items: [OutboundComposeLinkItem]
    public let trackedCount: Int
    public let totalStrippedParams: Int
    public let insecureCount: Int
    public let punycodeCount: Int
    public let excessiveLengthCount: Int
    public let shouldDisplay: Bool

    public init(items: [OutboundComposeLinkItem]) {
        self.items = items
        self.trackedCount = items.filter { !$0.strippedParams.isEmpty }.count
        self.totalStrippedParams = items.reduce(0) { $0 + $1.strippedParams.count }
        self.insecureCount = items.filter { $0.risks.contains(.insecureHttp) }.count
        self.punycodeCount = items.filter { $0.risks.contains(.punycodeHost) }.count
        self.excessiveLengthCount = items.filter { $0.risks.contains(.excessiveLength) }.count
        self.shouldDisplay = !items.isEmpty
    }
}

/// Persistence helper for the "auto-clean tracking params on send" preference,
/// strictly isolated in memory when `--demo` mode is active.
public struct OutboundLinkSanitizerPreferences: Equatable, Sendable {
    public static let autoCleanOnSendKey = "plume.compose.link_sanitizer.auto_clean"

    public var autoCleanOnSend: Bool

    public init(autoCleanOnSend: Bool = false) {
        self.autoCleanOnSend = autoCleanOnSend
    }

    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> OutboundLinkSanitizerPreferences {
        guard !isDemoMode else {
            return OutboundLinkSanitizerPreferences(autoCleanOnSend: false)
        }
        let stored = defaults.object(forKey: autoCleanOnSendKey) as? Bool ?? false
        return OutboundLinkSanitizerPreferences(autoCleanOnSend: stored)
    }

    public func save(
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode else { return }
        defaults.set(autoCleanOnSend, forKey: Self.autoCleanOnSendKey)
    }
}
