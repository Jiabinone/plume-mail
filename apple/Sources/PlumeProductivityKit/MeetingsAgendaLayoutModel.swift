import Foundation
import PlumeModels

/// Semantic category for status pills rendered in a meeting card header.
public enum MeetingAgendaBadgeKind: String, Equatable, Hashable, Sendable {
    case platform
    case rsvp
    case conflict
    case ics
    case hidden
    case sample
}

/// Pure presentation descriptor for a single badge pill in a meeting card header.
public struct MeetingAgendaBadgeDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: MeetingAgendaBadgeKind
    public let text: String
    public let systemImage: String?
    public let isMonospaced: Bool
    public let tooltip: String?

    public init(
        id: String? = nil,
        kind: MeetingAgendaBadgeKind,
        text: String,
        systemImage: String? = nil,
        isMonospaced: Bool = false,
        tooltip: String? = nil
    ) {
        self.id = id ?? kind.rawValue
        self.kind = kind
        self.text = text
        self.systemImage = systemImage
        self.isMonospaced = isMonospaced
        self.tooltip = tooltip
    }
}

/// Semantic category for metadata chips shown inside a meeting card.
public enum MeetingAgendaMetadataKind: String, Equatable, Hashable, Sendable {
    case organizer
    case location
    case meetingCode
    case passcode
}

/// Pure presentation descriptor for a single metadata chip in a meeting card.
public struct MeetingAgendaMetadataDescriptor: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: MeetingAgendaMetadataKind
    public let text: String
    public let systemImage: String?
    public let isMonospaced: Bool
    public let isCopyableText: Bool

    public init(
        id: String? = nil,
        kind: MeetingAgendaMetadataKind,
        text: String,
        systemImage: String? = nil,
        isMonospaced: Bool = false,
        isCopyableText: Bool = false
    ) {
        self.id = id ?? kind.rawValue
        self.kind = kind
        self.text = text
        self.systemImage = systemImage
        self.isMonospaced = isMonospaced
        self.isCopyableText = isCopyableText
    }
}

/// Ordered primary actions displayed in the leading section of a card action bar.
public enum MeetingAgendaPrimaryAction: Equatable, Hashable, Sendable {
    case join(url: URL)
    case copyCredentials(value: String, label: String)
    case rsvp(label: String)
}

/// Ordered secondary actions displayed in the trailing section of a card action bar.
public enum MeetingAgendaSecondaryAction: Equatable, Hashable, Sendable {
    case exportIcs(label: String)
    case openEmail(label: String)
    case toggleHidden(isDismissed: Bool, label: String, systemImage: String)
}

/// Summarizes active filter controls for `MeetingsAgendaControlsBarView`.
public struct MeetingAgendaFilterStateSummary: Equatable, Sendable {
    public let showsConflictsOnlyChip: Bool
    public let conflictsOnlyLabel: String
    public let showHiddenLabel: String
    public let hasActiveFilters: Bool

    public init(
        selectedBucket: MeetingAgendaBucket,
        conflictsOnly: Bool,
        searchQuery: String,
        showHidden: Bool,
        hiddenCount: Int,
        localeCode: String
    ) {
        self.showsConflictsOnlyChip = conflictsOnly
        self.conflictsOnlyLabel = MeetingsAgendaL10n.string(
            "meetings.filter.conflicts_only",
            localeCode: localeCode
        )
        self.showHiddenLabel = hiddenCount > 0
            ? MeetingsAgendaL10n.format("meetings.toggle.show_hidden", localeCode: localeCode, Int64(hiddenCount))
            : MeetingsAgendaL10n.string("meetings.toggle.show_hidden_none", localeCode: localeCode)
        let hasQuery = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        self.hasActiveFilters = selectedBucket != .all || conflictsOnly || hasQuery || showHidden
    }
}

/// Pure, SwiftUI-free presentation model for a `MeetingAgendaItem` card.
public struct MeetingsAgendaCardPresentation: Equatable, Sendable {
    private static let singleConflictTitleCharLimit = 36
    /// Maximum width for the top-right account label so long display names/emails
    /// truncate cleanly without squeezing the wrapping header badge flow strip.
    public static let accountLabelMaxWidth: Double = 180

    public let badges: [MeetingAgendaBadgeDescriptor]
    public let metadataItems: [MeetingAgendaMetadataDescriptor]
    public let primaryActions: [MeetingAgendaPrimaryAction]
    public let secondaryActions: [MeetingAgendaSecondaryAction]
    public let isCancelled: Bool
    public let isDismissed: Bool

    public init(item: MeetingAgendaItem, localeCode: String) {
        self.badges = Self.makeBadges(for: item, localeCode: localeCode)
        self.metadataItems = Self.makeMetadataItems(for: item, localeCode: localeCode)
        self.primaryActions = Self.makePrimaryActions(for: item, localeCode: localeCode)
        self.secondaryActions = Self.makeSecondaryActions(for: item, localeCode: localeCode)
        self.isCancelled = item.rsvpState == .cancelled
        self.isDismissed = item.isDismissed
    }

    private static func makeBadges(
        for item: MeetingAgendaItem,
        localeCode: String
    ) -> [MeetingAgendaBadgeDescriptor] {
        var result: [MeetingAgendaBadgeDescriptor] = [
            MeetingAgendaBadgeDescriptor(
                kind: .platform,
                text: item.platform.displayName(localeCode: localeCode),
                systemImage: item.platform.systemImage
            ),
            MeetingAgendaBadgeDescriptor(
                kind: .rsvp,
                text: item.rsvpState.localizedTitle(localeCode: localeCode)
            ),
        ]

        if item.hasConflict {
            let cleanTitles = item.conflictingTitles
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let resolvedTitles = cleanTitles.isEmpty ? item.conflictingTitles : cleanTitles

            if resolvedTitles.count == 1 {
                let title = resolvedTitles[0]
                let fullText = MeetingsAgendaL10n.format("meetings.badge.conflict", localeCode: localeCode, title)
                let displayTitle = truncateTitle(title, maxChars: singleConflictTitleCharLimit)
                let badgeText = MeetingsAgendaL10n.format("meetings.badge.conflict", localeCode: localeCode, displayTitle)
                result.append(
                    MeetingAgendaBadgeDescriptor(
                        kind: .conflict,
                        text: badgeText,
                        systemImage: "exclamationmark.triangle.fill",
                        tooltip: fullText
                    )
                )
            } else {
                let joined = resolvedTitles.joined(separator: ", ")
                let count = Int64(resolvedTitles.count)
                result.append(
                    MeetingAgendaBadgeDescriptor(
                        kind: .conflict,
                        text: MeetingsAgendaL10n.format("meetings.badge.conflict_count", localeCode: localeCode, count),
                        systemImage: "exclamationmark.triangle.fill",
                        tooltip: MeetingsAgendaL10n.format("meetings.badge.conflict_multi", localeCode: localeCode, count, joined)
                    )
                )
            }
        }

        if item.hasIcsInvite {
            result.append(
                MeetingAgendaBadgeDescriptor(
                    kind: .ics,
                    text: MeetingsAgendaL10n.string("meetings.badge.ics", localeCode: localeCode),
                    isMonospaced: true
                )
            )
        }

        if item.isDismissed {
            result.append(
                MeetingAgendaBadgeDescriptor(
                    kind: .hidden,
                    text: MeetingsAgendaL10n.string("meetings.badge.hidden", localeCode: localeCode)
                )
            )
        } else if item.isSample {
            result.append(
                MeetingAgendaBadgeDescriptor(
                    kind: .sample,
                    text: MeetingsAgendaL10n.string("meetings.badge.sample", localeCode: localeCode)
                )
            )
        }

        return result
    }

    private static func makeMetadataItems(
        for item: MeetingAgendaItem,
        localeCode: String
    ) -> [MeetingAgendaMetadataDescriptor] {
        var result: [MeetingAgendaMetadataDescriptor] = []

        if let organizer = nonEmptyTrimmed(item.organizer) {
            result.append(
                MeetingAgendaMetadataDescriptor(
                    kind: .organizer,
                    text: MeetingsAgendaL10n.format("meetings.meta.organizer", localeCode: localeCode, organizer),
                    systemImage: "person.crop.circle"
                )
            )
        }

        if let location = nonEmptyTrimmed(item.location) {
            result.append(
                MeetingAgendaMetadataDescriptor(
                    kind: .location,
                    text: location,
                    systemImage: "mappin.and.ellipse"
                )
            )
        }

        if let code = nonEmptyTrimmed(item.meetingCode) {
            result.append(
                MeetingAgendaMetadataDescriptor(
                    kind: .meetingCode,
                    text: MeetingsAgendaL10n.format("meetings.meta.meeting_id", localeCode: localeCode, code),
                    isMonospaced: true,
                    isCopyableText: true
                )
            )
        }

        if let passcode = nonEmptyTrimmed(item.passcode) {
            result.append(
                MeetingAgendaMetadataDescriptor(
                    kind: .passcode,
                    text: MeetingsAgendaL10n.format("meetings.meta.passcode", localeCode: localeCode, passcode),
                    isMonospaced: true,
                    isCopyableText: true
                )
            )
        }

        return result
    }

    private static func makePrimaryActions(
        for item: MeetingAgendaItem,
        localeCode: String
    ) -> [MeetingAgendaPrimaryAction] {
        var result: [MeetingAgendaPrimaryAction] = []

        if let joinUrl = item.verifiedJoinUrl {
            result.append(.join(url: joinUrl))
        }

        if let credentials = item.copyableCredentials {
            let hasCode = nonEmptyTrimmed(item.meetingCode) != nil
            let hasPass = nonEmptyTrimmed(item.passcode) != nil
            let key = (hasCode && hasPass)
                ? "meetings.action.copy_id_passcode"
                : "meetings.action.copy_credentials"
            result.append(
                .copyCredentials(
                    value: credentials,
                    label: MeetingsAgendaL10n.string(key, localeCode: localeCode)
                )
            )
        }

        if item.rsvpState != .cancelled {
            result.append(
                .rsvp(label: MeetingsAgendaL10n.string("meetings.action.rsvp", localeCode: localeCode))
            )
        }

        return result
    }

    private static func makeSecondaryActions(
        for item: MeetingAgendaItem,
        localeCode: String
    ) -> [MeetingAgendaSecondaryAction] {
        let hideKey = item.isDismissed ? "meetings.action.restore" : "meetings.action.hide"
        let hideIcon = item.isDismissed ? "arrow.uturn.backward" : "eye.slash"
        return [
            .exportIcs(label: MeetingsAgendaL10n.string("meetings.action.export_ics", localeCode: localeCode)),
            .openEmail(label: MeetingsAgendaL10n.string("meetings.action.open_email", localeCode: localeCode)),
            .toggleHidden(
                isDismissed: item.isDismissed,
                label: MeetingsAgendaL10n.string(hideKey, localeCode: localeCode),
                systemImage: hideIcon
            ),
        ]
    }

    private static func nonEmptyTrimmed(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func truncateTitle(_ title: String, maxChars: Int) -> String {
        guard title.count > maxChars, maxChars > 1 else { return title }
        return String(title.prefix(maxChars - 1)) + "…"
    }
}
