import CoreGraphics
import Foundation

/// Reading zoom bounds, stepping, formatting, and strict parsing for email content.
public enum ReaderZoom: Sendable {
    public static let min: Double = 0.85
    public static let max: Double = 1.40
    public static let defaultValue: Double = 1.0
    public static let step: Double = 0.10
    public static let stops: [Double] = [0.85, 0.90, 1.00, 1.10, 1.20, 1.30, 1.40]
    public static let userDefaultsKey: String = "plume.readerZoom"

    private static let minPercent: Int = 85
    private static let maxPercent: Int = 140

    /// Clamps a zoom factor to `[min, max]`, mapping non-finite values to `defaultValue`
    /// and rounding to 2 decimal places to avoid IEEE-754 drift.
    public static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return defaultValue }
        let bounded = Swift.min(Swift.max(value, min), max)
        return (bounded * 100.0).rounded() / 100.0
    }

    public static func stepUp(_ value: Double) -> Double {
        let current = clamp(value)
        let epsilon = 1e-6
        if let next = stops.first(where: { $0 > current + epsilon }) {
            return next
        }
        return max
    }

    public static func stepDown(_ value: Double) -> Double {
        let current = clamp(value)
        let epsilon = 1e-6
        if let prev = stops.last(where: { $0 < current - epsilon }) {
            return prev
        }
        return min
    }

    public static func canStepUp(_ value: Double) -> Bool {
        Int((clamp(value) * 100.0).rounded()) < maxPercent
    }

    public static func canStepDown(_ value: Double) -> Bool {
        Int((clamp(value) * 100.0).rounded()) > minPercent
    }

    public static func percentageLabel(_ value: Double) -> String {
        let percent = Int((clamp(value) * 100.0).rounded())
        return "\(percent)%"
    }

    /// Strictly parses a zoom string such as `"1.15"`, `"115%"`, or `"115"` within
    /// `[0.85, 1.40]` / `[85%, 140%]`. Rejects out-of-range, empty, non-numeric, `NaN`, and infinity.
    public static func parseStrict(code: String) -> Double? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let epsilon = 1e-9

        if trimmed.hasSuffix("%") {
            let numericPart = trimmed.dropLast().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !numericPart.isEmpty, let rawPercent = Double(numericPart), rawPercent.isFinite else {
                return nil
            }
            let factor = rawPercent / 100.0
            guard factor >= min - epsilon && factor <= max + epsilon else {
                return nil
            }
            return clamp(factor)
        }

        guard let raw = Double(trimmed), raw.isFinite else { return nil }

        if raw >= min - epsilon && raw <= max + epsilon {
            return clamp(raw)
        }

        if raw >= min * 100.0 - epsilon && raw <= max * 100.0 + epsilon {
            return clamp(raw / 100.0)
        }

        return nil
    }
}

/// Preferred horizontal content width for the message reader.
public enum ReaderWidthMode: String, CaseIterable, Identifiable, Sendable, Codable {
    case standard = "standard"
    case wide = "wide"

    public var id: String { rawValue }

    public static let userDefaultsKey: String = "plume.readerWidthMode"

    public var maxContentWidth: CGFloat? {
        switch self {
        case .standard: 780
        case .wide: nil
        }
    }

    public static func parseStrict(code: String) -> ReaderWidthMode? {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "standard": .standard
        case "wide": .wide
        default: nil
        }
    }

    public static func resolve(code: String?) -> ReaderWidthMode {
        guard let code, let parsed = parseStrict(code: code) else {
            return .standard
        }
        return parsed
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("reader.width.\(rawValue)", localeCode: localeCode)
    }
}

/// Delay before automatically marking a selected message as read.
public enum MarkAsReadDelay: String, CaseIterable, Identifiable, Sendable, Codable {
    case immediate = "immediate"
    case short = "short"
    case medium = "medium"
    case manual = "manual"

    public var id: String { rawValue }

    public static let userDefaultsKey: String = "plume.markAsReadDelay"

    public var delaySeconds: Double? {
        switch self {
        case .immediate: 0.0
        case .short: 1.5
        case .medium: 3.0
        case .manual: nil
        }
    }

    public var nanoseconds: UInt64? {
        switch self {
        case .immediate: 0
        case .short: 1_500_000_000
        case .medium: 3_000_000_000
        case .manual: nil
        }
    }

    public static func parseStrict(code: String) -> MarkAsReadDelay? {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "immediate": .immediate
        case "short": .short
        case "medium": .medium
        case "manual": .manual
        default: nil
        }
    }

    public static func resolve(code: String?) -> MarkAsReadDelay {
        guard let code, let parsed = parseStrict(code: code) else {
            return .immediate
        }
        return parsed
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("reader.mark_read.\(rawValue)", localeCode: localeCode)
    }
}
