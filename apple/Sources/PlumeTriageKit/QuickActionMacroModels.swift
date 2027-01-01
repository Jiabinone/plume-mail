import Foundation
import PlumeModels

/// Semantic accent token for a quick action macro badge and card.
public enum QuickActionAccentToken: String, CaseIterable, Codable, Identifiable, Sendable {
    case primary
    case success
    case warning
    case ai
    case star
    case danger

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        QuickActionMacroL10n.string("macro.accent.\(rawValue)", localeCode: localeCode)
    }
}

/// Supported atomic triage step kinds inside a quick action macro.
public enum QuickActionStepKind: Codable, Hashable, Sendable {
    case markRead
    case markUnread
    case archive
    case moveToInbox
    case star
    case pin
    case muteThread
    case snoozeTomorrowMorning
    case snoozeHours(hours: Int)
    case followUpDays(days: Int)
    case applyLabel(labelName: String)
    case moveToTrash

    public static let snoozeHoursRange: ClosedRange<Int> = 1...168
    public static let followUpDaysRange: ClosedRange<Int> = 1...30

    private enum CodingKeys: String, CodingKey {
        case kind
        case hours
        case days
        case labelName = "label_name"
    }

    private enum RawKind: String, Codable {
        case markRead = "mark_read"
        case markUnread = "mark_unread"
        case archive
        case moveToInbox = "move_to_inbox"
        case star
        case pin
        case muteThread = "mute_thread"
        case snoozeTomorrowMorning = "snooze_tomorrow_morning"
        case snoozeHours = "snooze_hours"
        case followUpDays = "follow_up_days"
        case applyLabel = "apply_label"
        case moveToTrash = "move_to_trash"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawKind = try container.decode(RawKind.self, forKey: .kind)
        switch rawKind {
        case .markRead:
            self = .markRead
        case .markUnread:
            self = .markUnread
        case .archive:
            self = .archive
        case .moveToInbox:
            self = .moveToInbox
        case .star:
            self = .star
        case .pin:
            self = .pin
        case .muteThread:
            self = .muteThread
        case .snoozeTomorrowMorning:
            self = .snoozeTomorrowMorning
        case .snoozeHours:
            let hours = try container.decodeIfPresent(Int.self, forKey: .hours) ?? 4
            self = .snoozeHours(hours: Self.clamp(hours, to: Self.snoozeHoursRange))
        case .followUpDays:
            let days = try container.decodeIfPresent(Int.self, forKey: .days) ?? 3
            self = .followUpDays(days: Self.clamp(days, to: Self.followUpDaysRange))
        case .applyLabel:
            let labelName = try container.decodeIfPresent(String.self, forKey: .labelName) ?? ""
            self = .applyLabel(labelName: labelName)
        case .moveToTrash:
            self = .moveToTrash
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .markRead:
            try container.encode(RawKind.markRead, forKey: .kind)
        case .markUnread:
            try container.encode(RawKind.markUnread, forKey: .kind)
        case .archive:
            try container.encode(RawKind.archive, forKey: .kind)
        case .moveToInbox:
            try container.encode(RawKind.moveToInbox, forKey: .kind)
        case .star:
            try container.encode(RawKind.star, forKey: .kind)
        case .pin:
            try container.encode(RawKind.pin, forKey: .kind)
        case .muteThread:
            try container.encode(RawKind.muteThread, forKey: .kind)
        case .snoozeTomorrowMorning:
            try container.encode(RawKind.snoozeTomorrowMorning, forKey: .kind)
        case .snoozeHours(let hours):
            try container.encode(RawKind.snoozeHours, forKey: .kind)
            try container.encode(Self.clamp(hours, to: Self.snoozeHoursRange), forKey: .hours)
        case .followUpDays(let days):
            try container.encode(RawKind.followUpDays, forKey: .kind)
            try container.encode(Self.clamp(days, to: Self.followUpDaysRange), forKey: .days)
        case .applyLabel(let labelName):
            try container.encode(RawKind.applyLabel, forKey: .kind)
            try container.encode(labelName, forKey: .labelName)
        case .moveToTrash:
            try container.encode(RawKind.moveToTrash, forKey: .kind)
        }
    }

    /// Clamps parameterized numeric values and trims label whitespace.
    public func normalized() -> QuickActionStepKind {
        switch self {
        case .snoozeHours(let hours):
            .snoozeHours(hours: Self.clamp(hours, to: Self.snoozeHoursRange))
        case .followUpDays(let days):
            .followUpDays(days: Self.clamp(days, to: Self.followUpDaysRange))
        case .applyLabel(let labelName):
            .applyLabel(labelName: labelName.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            self
        }
    }

    public var isDestructive: Bool {
        self == .moveToTrash
    }

    /// Whether this step removes or moves the message out of the current list view.
    public var isFolderMoveOrHide: Bool {
        switch self {
        case .snoozeTomorrowMorning, .snoozeHours, .archive, .moveToInbox, .moveToTrash:
            true
        case .markRead, .markUnread, .star, .pin, .muteThread, .followUpDays, .applyLabel:
            false
        }
    }

    public var systemImage: String {
        switch self {
        case .markRead: "envelope.open"
        case .markUnread: "envelope.badge"
        case .archive: "archivebox"
        case .moveToInbox: "tray.and.arrow.down"
        case .star: "star.fill"
        case .pin: "pin.fill"
        case .muteThread: "bell.slash"
        case .snoozeTomorrowMorning: "sunrise"
        case .snoozeHours: "clock"
        case .followUpDays: "clock.badge.checkmark"
        case .applyLabel: "tag"
        case .moveToTrash: "trash"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .markRead:
            QuickActionMacroL10n.string("macro.step.mark_read", localeCode: localeCode)
        case .markUnread:
            QuickActionMacroL10n.string("macro.step.mark_unread", localeCode: localeCode)
        case .archive:
            QuickActionMacroL10n.string("macro.step.archive", localeCode: localeCode)
        case .moveToInbox:
            QuickActionMacroL10n.string("macro.step.move_to_inbox", localeCode: localeCode)
        case .star:
            QuickActionMacroL10n.string("macro.step.star", localeCode: localeCode)
        case .pin:
            QuickActionMacroL10n.string("macro.step.pin", localeCode: localeCode)
        case .muteThread:
            QuickActionMacroL10n.string("macro.step.mute_thread", localeCode: localeCode)
        case .snoozeTomorrowMorning:
            QuickActionMacroL10n.string("macro.step.snooze_tomorrow_morning", localeCode: localeCode)
        case .snoozeHours(let hours):
            QuickActionMacroL10n.format(
                "macro.step.snooze_hours",
                localeCode: localeCode,
                Int64(Self.clamp(hours, to: Self.snoozeHoursRange))
            )
        case .followUpDays(let days):
            QuickActionMacroL10n.format(
                "macro.step.follow_up_days",
                localeCode: localeCode,
                Int64(Self.clamp(days, to: Self.followUpDaysRange))
            )
        case .applyLabel(let labelName):
            QuickActionMacroL10n.format(
                "macro.step.apply_label",
                localeCode: localeCode,
                labelName.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        case .moveToTrash:
            QuickActionMacroL10n.string("macro.step.move_to_trash", localeCode: localeCode)
        }
    }

    /// Default picker presets for adding steps in the Macro Studio.
    public static var pickerTemplates: [QuickActionStepKind] {
        [
            .markRead,
            .markUnread,
            .star,
            .pin,
            .applyLabel(labelName: "Finance"),
            .muteThread,
            .followUpDays(days: 3),
            .snoozeTomorrowMorning,
            .snoozeHours(hours: 4),
            .archive,
            .moveToInbox,
            .moveToTrash,
        ]
    }

    public func pickerLabel(localeCode: String) -> String {
        switch self {
        case .snoozeHours:
            QuickActionMacroL10n.string("macro.step.snooze_hours_base", localeCode: localeCode)
        case .followUpDays:
            QuickActionMacroL10n.string("macro.step.follow_up_days_base", localeCode: localeCode)
        case .applyLabel:
            QuickActionMacroL10n.string("macro.step.apply_label_base", localeCode: localeCode)
        default:
            localizedTitle(localeCode: localeCode)
        }
    }

    private static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// A single step within a quick action macro.
public struct QuickActionStep: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var kind: QuickActionStepKind

    public init(id: String = UUID().uuidString, kind: QuickActionStepKind) {
        self.id = id
        self.kind = kind.normalized()
    }
}

/// Reusable multi-step triage macro definition.
public struct QuickActionMacro: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var systemImage: String
    public var accentToken: QuickActionAccentToken
    public var steps: [QuickActionStep]
    public var isBuiltIn: Bool
    public var createdAtTs: Int64

    public static let curatedIcons: [String] = [
        "bolt.fill",
        "archivebox.fill",
        "sunrise.fill",
        "clock.badge.checkmark",
        "bell.slash.fill",
        "star.fill",
        "tag.fill",
        "tray.and.arrow.down.fill",
        "checkmark.circle.fill",
        "pin.fill",
        "flag.fill",
        "trash.fill",
    ]

    public var hasDestructiveStep: Bool {
        steps.contains { $0.kind.isDestructive }
    }

    public init(
        id: String = UUID().uuidString,
        name: String,
        systemImage: String = "bolt.fill",
        accentToken: QuickActionAccentToken = .primary,
        steps: [QuickActionStep],
        isBuiltIn: Bool = false,
        createdAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.systemImage = systemImage
        self.accentToken = accentToken
        self.steps = steps
        self.isBuiltIn = isBuiltIn
        self.createdAtTs = createdAtTs
    }

    enum CodingKeys: String, CodingKey {
        case id, name, steps
        case systemImage = "system_image"
        case accentToken = "accent_token"
        case isBuiltIn = "is_built_in"
        case createdAtTs = "created_at_ts"
    }
}

/// Semantic conflict detected between incompatible steps in a single macro.
public enum QuickActionMacroConflict: Equatable, Hashable, Sendable {
    case readUnreadConflict
    case archiveTrashConflict
    case archiveInboxConflict
    case inboxTrashConflict

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .readUnreadConflict:
            QuickActionMacroL10n.string("macro.conflict.read_unread", localeCode: localeCode)
        case .archiveTrashConflict:
            QuickActionMacroL10n.string("macro.conflict.archive_trash", localeCode: localeCode)
        case .archiveInboxConflict:
            QuickActionMacroL10n.string("macro.conflict.archive_inbox", localeCode: localeCode)
        case .inboxTrashConflict:
            QuickActionMacroL10n.string("macro.conflict.inbox_trash", localeCode: localeCode)
        }
    }
}

/// Validation failure or conflict discovered when validating a macro draft.
public enum QuickActionMacroValidationIssue: Equatable, Hashable, Sendable {
    case emptyName
    case noSteps
    case tooManySteps(max: Int)
    case emptyLabelName
    case macroLimitReached(max: Int)
    case conflict(QuickActionMacroConflict)

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .emptyName:
            QuickActionMacroL10n.string("macro.validation.empty_name", localeCode: localeCode)
        case .noSteps:
            QuickActionMacroL10n.string("macro.validation.no_steps", localeCode: localeCode)
        case .tooManySteps(let max):
            QuickActionMacroL10n.format("macro.validation.too_many_steps", localeCode: localeCode, Int64(max))
        case .emptyLabelName:
            QuickActionMacroL10n.string("macro.validation.empty_label", localeCode: localeCode)
        case .macroLimitReached(let max):
            QuickActionMacroL10n.format("macro.validation.limit_reached", localeCode: localeCode, Int64(max))
        case .conflict(let conflict):
            conflict.localizedMessage(localeCode: localeCode)
        }
    }
}

/// Aggregate validation report for a macro draft.
public struct QuickActionMacroValidationResult: Equatable, Sendable {
    public let isValid: Bool
    public let issues: [QuickActionMacroValidationIssue]
    public let conflicts: [QuickActionMacroConflict]
    public let hasDestructiveStep: Bool

    public init(
        issues: [QuickActionMacroValidationIssue],
        conflicts: [QuickActionMacroConflict],
        hasDestructiveStep: Bool
    ) {
        self.issues = issues
        self.conflicts = conflicts
        self.hasDestructiveStep = hasDestructiveStep
        self.isValid = issues.isEmpty
    }
}
