import Foundation
import PlumeModels

/// Density tier for the compose window's floating footer toolbar.
///
/// The footer progressively compacts secondary controls (`Templates`, `Polish`,
/// `Translate`, then `Schedule`) while always preserving the primary `Send`
/// label and icon.
public enum ComposeFooterDensityTier: String, CaseIterable, Equatable, Sendable {
    case regular
    case compactSecondary
    case compactAllSecondary

    /// Whether the Templates pill renders its text label alongside its icon.
    public var showsTemplatesLabel: Bool {
        self == .regular
    }

    /// Whether the Polish menu pill renders its text label alongside its icon.
    public var showsPolishLabel: Bool {
        self == .regular
    }

    /// Whether the Translate menu pill renders its text label alongside its icon.
    public var showsTranslateLabel: Bool {
        self == .regular
    }

    /// Whether the Schedule menu pill renders its text label alongside its icon.
    public var showsScheduleLabel: Bool {
        self != .compactAllSecondary
    }

    /// Keeps low-frequency compose tools reachable without competing with primary actions.
    public var usesOverflowPopover: Bool {
        self == .compactAllSecondary
    }

    /// Horizontal spacing between footer toolbar items for this tier.
    public var itemSpacing: Double {
        switch self {
        case .regular:
            return 6
        case .compactSecondary:
            return 5
        case .compactAllSecondary:
            return 4
        }
    }

    /// Minimum spacer length separating left follow-up controls from trailing action pills.
    public var spacerMinLength: Double {
        switch self {
        case .regular:
            return 10
        case .compactSecondary:
            return 6
        case .compactAllSecondary:
            return 4
        }
    }

    /// Estimates the appropriate density tier for a given footer width and active overlay state.
    public static func recommendedTier(
        availableWidth: Double,
        hasFollowUpPicker: Bool,
        hasSchedulePicker: Bool,
        isStreaming: Bool
    ) -> ComposeFooterDensityTier {
        guard !availableWidth.isNaN, availableWidth > 0 else {
            return .compactAllSecondary
        }

        let extraPressure =
            (hasFollowUpPicker ? 70.0 : 0.0) +
            (hasSchedulePicker ? 210.0 : 0.0) +
            (isStreaming ? 150.0 : 0.0)

        let regularThreshold = 700.0 + extraPressure
        if availableWidth >= regularThreshold {
            return .regular
        }

        let compactSecondaryThreshold = 600.0 + extraPressure
        if availableWidth >= compactSecondaryThreshold {
            return .compactSecondary
        }

        return .compactAllSecondary
    }
}
