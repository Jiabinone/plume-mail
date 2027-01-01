import Foundation

/// Action kinds displayed in the Speed-Triage Deck bottom bar.
public enum TriageSprintActionKind: String, CaseIterable, Identifiable, Sendable, Hashable {
    case archive
    case markRead = "mark_read"
    case snooze
    case toggleStar = "toggle_star"
    case reply
    case delete
    case skip
    case undo

    public var id: String { rawValue }
}

/// Visual/semantic tier grouping for the two-row Speed-Triage Deck action bar.
public enum TriageSprintActionTier: String, CaseIterable, Sendable, Hashable {
    case primaryTriage = "primary_triage"
    case deckControls = "deck_controls"
}

/// Immutable descriptor for a single action button in `TriageSprintActionBarView`.
public struct TriageSprintActionDescriptor: Identifiable, Sendable, Equatable {
    public let kind: TriageSprintActionKind
    public let tier: TriageSprintActionTier
    public let keycap: String
    public let icon: String
    public let label: String
    public let isProminent: Bool
    public let isDestructive: Bool
    public let isEnabled: Bool

    public var id: String { kind.rawValue }

    public init(
        kind: TriageSprintActionKind,
        tier: TriageSprintActionTier,
        keycap: String,
        icon: String,
        label: String,
        isProminent: Bool,
        isDestructive: Bool,
        isEnabled: Bool
    ) {
        self.kind = kind
        self.tier = tier
        self.keycap = keycap
        self.icon = icon
        self.label = label
        self.isProminent = isProminent
        self.isDestructive = isDestructive
        self.isEnabled = isEnabled
    }
}

/// Pure specification model separating primary triage actions from deck controls
/// and enforcing single-line keycap invariants.
public enum TriageSprintActionBarModel: Sendable {
    public static func descriptors(
        isStarred: Bool,
        canUndo: Bool,
        localeCode: String
    ) -> (primary: [TriageSprintActionDescriptor], secondary: [TriageSprintActionDescriptor]) {
        let primary: [TriageSprintActionDescriptor] = [
            TriageSprintActionDescriptor(
                kind: .archive,
                tier: .primaryTriage,
                keycap: "E",
                icon: "archivebox",
                label: TriageSprintL10n.string("sprint.action.archive", localeCode: localeCode),
                isProminent: true,
                isDestructive: false,
                isEnabled: true
            ),
            TriageSprintActionDescriptor(
                kind: .markRead,
                tier: .primaryTriage,
                keycap: "U",
                icon: "envelope.open",
                label: TriageSprintL10n.string("sprint.action.mark_read", localeCode: localeCode),
                isProminent: false,
                isDestructive: false,
                isEnabled: true
            ),
            TriageSprintActionDescriptor(
                kind: .snooze,
                tier: .primaryTriage,
                keycap: "H",
                icon: "clock",
                label: TriageSprintL10n.string("sprint.action.snooze", localeCode: localeCode),
                isProminent: false,
                isDestructive: false,
                isEnabled: true
            ),
            TriageSprintActionDescriptor(
                kind: .toggleStar,
                tier: .primaryTriage,
                keycap: "S",
                icon: isStarred ? "star.fill" : "star",
                label: TriageSprintL10n.string(
                    isStarred ? "sprint.action.unstar" : "sprint.action.star",
                    localeCode: localeCode
                ),
                isProminent: false,
                isDestructive: false,
                isEnabled: true
            ),
            TriageSprintActionDescriptor(
                kind: .reply,
                tier: .primaryTriage,
                keycap: "R",
                icon: "arrowshape.turn.up.left",
                label: TriageSprintL10n.string("sprint.action.reply", localeCode: localeCode),
                isProminent: false,
                isDestructive: false,
                isEnabled: true
            ),
            TriageSprintActionDescriptor(
                kind: .delete,
                tier: .primaryTriage,
                keycap: "D",
                icon: "trash",
                label: TriageSprintL10n.string("sprint.action.delete", localeCode: localeCode),
                isProminent: false,
                isDestructive: true,
                isEnabled: true
            ),
        ]

        let secondary: [TriageSprintActionDescriptor] = [
            TriageSprintActionDescriptor(
                kind: .skip,
                tier: .deckControls,
                keycap: "Space",
                icon: "forward.frame",
                label: TriageSprintL10n.string("sprint.action.skip", localeCode: localeCode),
                isProminent: false,
                isDestructive: false,
                isEnabled: true
            ),
            TriageSprintActionDescriptor(
                kind: .undo,
                tier: .deckControls,
                keycap: "Z",
                icon: "arrow.uturn.backward",
                label: TriageSprintL10n.string("sprint.action.undo", localeCode: localeCode),
                isProminent: false,
                isDestructive: false,
                isEnabled: canUndo
            ),
        ]

        return (primary: primary, secondary: secondary)
    }

    public static func isSingleLineKeycap(_ keycap: String) -> Bool {
        let trimmed = keycap.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed == keycap else { return false }
        return !keycap.contains(where: \.isNewline)
    }
}
