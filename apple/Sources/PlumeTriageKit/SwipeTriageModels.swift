import Foundation
import PlumeModels
import os

/// Edge of a message row that triggers a trackpad swipe action.

/// Edge of a message row that triggers a trackpad swipe action.
public enum SwipeTriageEdge: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Swiping right across a message row (leading edge).
    case leading
    /// Swiping left across a message row (trailing edge).
    case trailing

    public var id: String { rawValue }
}

/// Semantic color tone associated with a swipe triage action.
public enum SwipeTriageActionTone: String, Equatable, Sendable {
    case neutral
    case primary
    case ai
    case star
    case warning
    case secondary
    case danger
}

/// Available triage actions assignable to trackpad swipe gestures.
public enum SwipeTriageAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case archive
    case delete
    case toggleRead = "toggle_read"
    case toggleStar = "toggle_star"
    case togglePin = "toggle_pin"
    case snooze
    case toggleNeedsReply = "toggle_needs_reply"
    case muteThread = "mute_thread"
    case none

    public var id: String { rawValue }

    public var isActionable: Bool {
        self != .none
    }

    public var isDestructive: Bool {
        self == .delete
    }

    public var systemImage: String {
        switch self {
        case .archive: "archivebox"
        case .delete: "trash"
        case .toggleRead: "envelope.open"
        case .toggleStar: "star.fill"
        case .togglePin: "pin.fill"
        case .snooze: "clock"
        case .toggleNeedsReply: "arrowshape.turn.up.left.circle"
        case .muteThread: "bell.slash"
        case .none: "minus.circle"
        }
    }

    public var tone: SwipeTriageActionTone {
        switch self {
        case .archive: .ai
        case .delete: .danger
        case .toggleRead: .primary
        case .toggleStar: .star
        case .togglePin: .primary
        case .snooze: .warning
        case .toggleNeedsReply: .warning
        case .muteThread: .secondary
        case .none: .neutral
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SwipeTriageL10n.string("swipe.action.\(rawValue)", localeCode: localeCode)
    }
}

/// User configuration for customizable trackpad swipe actions and accidental-swipe protection.
public struct SwipeTriageConfiguration: Equatable, Codable, Sendable {
    public var leadingPrimary: SwipeTriageAction
    public var leadingSecondary: SwipeTriageAction
    public var trailingPrimary: SwipeTriageAction
    public var trailingSecondary: SwipeTriageAction
    public var allowsFullSwipe: Bool

    public static let `default` = SwipeTriageConfiguration(
        leadingPrimary: .toggleRead,
        leadingSecondary: .none,
        trailingPrimary: .archive,
        trailingSecondary: .delete,
        allowsFullSwipe: true
    )

    public init(
        leadingPrimary: SwipeTriageAction = .toggleRead,
        leadingSecondary: SwipeTriageAction = .none,
        trailingPrimary: SwipeTriageAction = .archive,
        trailingSecondary: SwipeTriageAction = .delete,
        allowsFullSwipe: Bool = true
    ) {
        self.leadingPrimary = leadingPrimary
        self.leadingSecondary = leadingSecondary
        self.trailingPrimary = trailingPrimary
        self.trailingSecondary = trailingSecondary
        self.allowsFullSwipe = allowsFullSwipe
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = Self.default
        self.leadingPrimary = try container.decodeIfPresent(SwipeTriageAction.self, forKey: .leadingPrimary)
            ?? fallback.leadingPrimary
        self.leadingSecondary = try container.decodeIfPresent(SwipeTriageAction.self, forKey: .leadingSecondary)
            ?? fallback.leadingSecondary
        self.trailingPrimary = try container.decodeIfPresent(SwipeTriageAction.self, forKey: .trailingPrimary)
            ?? fallback.trailingPrimary
        self.trailingSecondary = try container.decodeIfPresent(SwipeTriageAction.self, forKey: .trailingSecondary)
            ?? fallback.trailingSecondary
        self.allowsFullSwipe = try container.decodeIfPresent(Bool.self, forKey: .allowsFullSwipe)
            ?? fallback.allowsFullSwipe
    }

    /// Returns ordered, deduplicated, actionable swipe actions for the given row edge.
    public func resolvedActions(for edge: SwipeTriageEdge) -> [SwipeTriageAction] {
        let candidates: [SwipeTriageAction] = switch edge {
        case .leading: [leadingPrimary, leadingSecondary]
        case .trailing: [trailingPrimary, trailingSecondary]
        }

        var result: [SwipeTriageAction] = []
        for action in candidates where action.isActionable {
            if !result.contains(action) {
                result.append(action)
            }
        }
        return result
    }

    /// Whether the given edge currently has at least one active swipe action.
    public func hasAnyAction(for edge: SwipeTriageEdge) -> Bool {
        !resolvedActions(for: edge).isEmpty
    }
}

public extension Notification.Name {
    static let plumeSwipeTriageConfigDidChange = Notification.Name("plume.swipeTriageConfigDidChange")
}

/// Persists customizable swipe triage configuration with strict `--demo` in-memory isolation.
public enum SwipeTriagePreferences {
    public static let defaultsKey = "plume.swipeTriageConfig.v1"

    private static let demoConfiguration = OSAllocatedUnfairLock<SwipeTriageConfiguration>(
        initialState: .default
    )

    /// Loads the active swipe configuration, isolating `--demo` mode in memory without
    /// reading from `UserDefaults`.
    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> SwipeTriageConfiguration {
        if isDemoMode {
            return demoConfiguration.withLock { $0 }
        }
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(SwipeTriageConfiguration.self, from: data) else {
            return .default
        }
        return decoded
    }

    /// Saves the swipe configuration to `UserDefaults` (or in-memory demo storage when `--demo`
    /// is active) and posts `.plumeSwipeTriageConfigDidChange`.
    public static func save(
        _ config: SwipeTriageConfiguration,
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        postNotification: Bool = true
    ) {
        if isDemoMode {
            demoConfiguration.withLock { $0 = config }
        } else if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: defaultsKey)
        }
        if postNotification {
            NotificationCenter.default.post(name: .plumeSwipeTriageConfigDidChange, object: nil)
        }
    }

    /// Restores the default swipe configuration and posts `.plumeSwipeTriageConfigDidChange`.
    public static func resetToDefault(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        postNotification: Bool = true
    ) {
        if isDemoMode {
            demoConfiguration.withLock { $0 = .default }
        } else {
            defaults.removeObject(forKey: defaultsKey)
        }
        if postNotification {
            NotificationCenter.default.post(name: .plumeSwipeTriageConfigDidChange, object: nil)
        }
    }
}
