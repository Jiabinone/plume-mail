import Foundation
import PlumeModels

/// Semantic color tone for a badge pill inside `TrackersHubCardView`.
public enum TrackersHubBadgeTone: String, Sendable, Equatable, Hashable {
    case entityAccent
    case success
    case warning
    case otp
    case neutral
}

/// Deterministic ordered badge descriptor for a tracker card header.
public struct TrackersHubBadgeDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String?
    public let tone: TrackersHubBadgeTone

    public init(
        id: String,
        title: String,
        systemImage: String? = nil,
        tone: TrackersHubBadgeTone
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
    }
}

/// Ordered copy action descriptor for a tracker card footer.
public struct TrackersHubCopyActionDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { tokenId }
    public let tokenId: String
    public let value: String
    public let label: String
    public let isPrimary: Bool

    public init(
        tokenId: String,
        value: String,
        label: String,
        isPrimary: Bool
    ) {
        self.tokenId = tokenId
        self.value = value
        self.label = label
        self.isPrimary = isPrimary
    }
}

/// Normalized single-line source email summary and hover tooltip string.
public struct TrackersHubSourceSummary: Equatable, Hashable, Sendable {
    public let senderName: String
    public let subject: String
    public let inlineText: String
    public let tooltipText: String

    public init(
        senderName: String,
        subject: String,
        inlineText: String,
        tooltipText: String
    ) {
        self.senderName = senderName
        self.subject = subject
        self.inlineText = inlineText
        self.tooltipText = tooltipText
    }
}

/// Pure presentation model driving `TrackersHubCardView` badges, actions, and source metadata.
public struct TrackersHubCardPresentation: Equatable, Sendable {
    public let badges: [TrackersHubBadgeDescriptor]
    public let copyActions: [TrackersHubCopyActionDescriptor]
    public let openEmailLabel: String
    public let toggleVisibilityLabel: String
    public let sourceSummary: TrackersHubSourceSummary

    public init(item: TrackerHubItem, localeCode: String) {
        self.badges = Self.badges(for: item, localeCode: localeCode)
        self.copyActions = Self.copyActions(for: item, localeCode: localeCode)
        self.openEmailLabel = TrackersHubL10n.string("trackers.action.open_email", localeCode: localeCode)
        self.toggleVisibilityLabel = TrackersHubL10n.string(
            item.isDismissed ? "trackers.action.restore" : "trackers.action.hide",
            localeCode: localeCode
        )
        self.sourceSummary = Self.sourceSummary(senderName: item.senderName, subject: item.subject)
    }

    public static func badges(
        for item: TrackerHubItem,
        localeCode: String
    ) -> [TrackersHubBadgeDescriptor] {
        var result: [TrackersHubBadgeDescriptor] = []

        result.append(categoryBadge(for: item.entity, localeCode: localeCode))

        if let status = statusBadge(for: item.entity, localeCode: localeCode) {
            result.append(status)
        }

        if item.isDismissed {
            result.append(
                TrackersHubBadgeDescriptor(
                    id: "hidden",
                    title: TrackersHubL10n.string("trackers.badge.hidden", localeCode: localeCode),
                    systemImage: nil,
                    tone: .neutral
                )
            )
        }

        if item.isDemoSample {
            result.append(
                TrackersHubBadgeDescriptor(
                    id: "sample",
                    title: TrackersHubL10n.string("trackers.badge.sample", localeCode: localeCode),
                    systemImage: nil,
                    tone: .neutral
                )
            )
        }

        return result
    }

    public static func copyActions(
        for item: TrackerHubItem,
        localeCode: String
    ) -> [TrackersHubCopyActionDescriptor] {
        var actions: [TrackersHubCopyActionDescriptor] = [
            TrackersHubCopyActionDescriptor(
                tokenId: "\(item.id):primary",
                value: item.primaryCopyValue,
                label: TrackersHubL10n.string("trackers.action.copy", localeCode: localeCode),
                isPrimary: true
            )
        ]

        if let secondary = item.secondaryCopyField {
            actions.append(
                TrackersHubCopyActionDescriptor(
                    tokenId: "\(item.id):secondary",
                    value: secondary.value,
                    label: StructuredEntityL10n.string(secondary.labelKey, localeCode: localeCode),
                    isPrimary: false
                )
            )
        }

        return actions
    }

    public static func sourceSummary(
        senderName: String,
        subject: String
    ) -> TrackersHubSourceSummary {
        let normalizedSender = normalizeSingleLine(senderName)
        let normalizedSubject = normalizeSingleLine(subject)

        let combined: String
        switch (normalizedSender.isEmpty, normalizedSubject.isEmpty) {
        case (false, false):
            combined = "\(normalizedSender) · \(normalizedSubject)"
        case (false, true):
            combined = normalizedSender
        case (true, false):
            combined = normalizedSubject
        case (true, true):
            combined = ""
        }

        return TrackersHubSourceSummary(
            senderName: normalizedSender,
            subject: normalizedSubject,
            inlineText: combined,
            tooltipText: combined
        )
    }

    private static func categoryBadge(
        for entity: StructuredEntity,
        localeCode: String
    ) -> TrackersHubBadgeDescriptor {
        let title: String
        let systemImage: String

        switch entity {
        case .bill:
            title = StructuredEntityL10n.string(.billBadge, localeCode: localeCode)
            systemImage = "doc.text.fill"
        case .parcel:
            title = StructuredEntityL10n.string(.parcelBadge, localeCode: localeCode)
            systemImage = "shippingbox.fill"
        case .travel(let travel):
            title = StructuredEntityL10n.travelModeLabel(travel.mode, localeCode: localeCode)
            systemImage = travel.mode == .flight ? "airplane" : "tram.fill"
        }

        return TrackersHubBadgeDescriptor(
            id: "category",
            title: title,
            systemImage: systemImage,
            tone: .entityAccent
        )
    }

    private static func statusBadge(
        for entity: StructuredEntity,
        localeCode: String
    ) -> TrackersHubBadgeDescriptor? {
        switch entity {
        case .bill(let bill):
            guard let label = StructuredEntityL10n.billStatusLabel(bill.status, localeCode: localeCode) else {
                return nil
            }
            return TrackersHubBadgeDescriptor(
                id: "status",
                title: label,
                systemImage: nil,
                tone: bill.status == .paid ? .success : .warning
            )

        case .parcel(let parcel):
            let label = StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: localeCode)
            let tone: TrackersHubBadgeTone
            switch parcel.status {
            case .delivered:
                tone = .success
            case .outForDelivery:
                tone = .warning
            case .shipped, .inTransit:
                tone = .otp
            }
            return TrackersHubBadgeDescriptor(
                id: "status",
                title: label,
                systemImage: nil,
                tone: tone
            )

        case .travel:
            return nil
        }
    }

    private static func normalizeSingleLine(_ raw: String) -> String {
        raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

/// Pure presentation helpers driving `TrackersHubControlsBarView`.
public enum TrackersHubControlsPresentation: Sendable {
    public static func activeFilterCount(
        category: TrackersHubCategory,
        query: String,
        showHidden: Bool
    ) -> Int {
        var count = 0
        if category != .all { count += 1 }
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { count += 1 }
        if showHidden { count += 1 }
        return count
    }

    public static func hasActiveFilters(
        category: TrackersHubCategory,
        query: String,
        showHidden: Bool
    ) -> Bool {
        activeFilterCount(category: category, query: query, showHidden: showHidden) > 0
    }

    public static func activeFiltersSummary(
        category: TrackersHubCategory,
        query: String,
        showHidden: Bool,
        localeCode: String
    ) -> String? {
        let count = activeFilterCount(category: category, query: query, showHidden: showHidden)
        guard count > 0 else { return nil }
        return TrackersHubL10n.format("trackers.controls.active_filters", localeCode: localeCode, Int64(count))
    }

    public static func showHiddenLabel(
        dismissedCount: Int,
        localeCode: String
    ) -> String {
        if dismissedCount > 0 {
            return TrackersHubL10n.format("trackers.toggle.show_hidden", localeCode: localeCode, Int64(dismissedCount))
        }
        return TrackersHubL10n.string("trackers.toggle.show_hidden_none", localeCode: localeCode)
    }

    public static func clearFiltersLabel(localeCode: String) -> String {
        TrackersHubL10n.string("trackers.controls.clear_filters", localeCode: localeCode)
    }
}
