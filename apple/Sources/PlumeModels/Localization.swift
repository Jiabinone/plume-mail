import Foundation

/// Extensible application language selection.
/// To add a new language in the future (e.g. Japanese or Traditional Chinese):
/// 1. Add `<locale>.lproj/Localizable.strings` under `Sources/PlumeModels/Resources/`.
/// 2. Add the case here and append its locale code to `supportedLocaleCodes`.
/// 3. Declare the locale code in `CFBundleLocalizations` in `scripts/build-macos-app.sh`.
public enum AppLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    public static let supportedLocaleCodes: [String] = ["en", "zh-Hans"]

    public var id: String { rawValue }

    public static func from(code: String) -> AppLanguage {
        let normalized = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized.isEmpty || normalized == "system" || normalized == "auto" {
            return .system
        }
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return .zhHans
        }
        if normalized == "en" || normalized.hasPrefix("en-") {
            return .en
        }
        return .system
    }

    public func resolveLocaleCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        if self != .system {
            return rawValue
        }

        for raw in preferredLanguages {
            let norm = raw
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "_", with: "-")
                .lowercased()
            if norm == "zh"
                || norm.hasPrefix("zh-hans")
                || norm.hasPrefix("zh-cn")
                || norm.hasPrefix("zh-sg")
            {
                return "zh-Hans"
            }
            if norm == "en" || norm.hasPrefix("en-") {
                return "en"
            }
            if let exact = Self.supportedLocaleCodes.first(where: { $0.lowercased() == norm }) {
                return exact
            }
            if let prefix = Self.supportedLocaleCodes.first(where: { norm.hasPrefix($0.lowercased() + "-") }) {
                return prefix
            }
        }

        if let matched = Bundle.preferredLocalizations(
            from: Self.supportedLocaleCodes,
            forPreferences: preferredLanguages
        ).first, Self.supportedLocaleCodes.contains(matched) {
            return matched
        }
        return "en"
    }

    public func pickerLabel(localeCode: String) -> String {
        switch self {
        case .system:
            return L10n.string("language.system", localeCode: localeCode)
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }

    public static func nativeDisplayName(forLocaleCode code: String) -> String {
        switch code {
        case "zh-Hans":
            return "简体中文"
        case "en":
            return "English"
        default:
            return code
        }
    }
}

public enum L10n {
    private static let missingSentinel = "\u{0000}__PLUME_MISSING_KEY__"

    private static func lprojBundle(for localeCode: String) -> Bundle? {
        // 1. Inside bundled Plume Mail.app: Contents/Resources/<localeCode>.lproj
        if let path = Bundle.main.path(forResource: localeCode, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }

        // 2. Inside bundled Plume Mail.app: Contents/Resources/PlumeApple_PlumeModels.bundle
        if let resURL = Bundle.main.resourceURL?
            .appendingPathComponent("PlumeApple_PlumeModels.bundle"),
           let spmBundle = Bundle(url: resURL),
           let path = spmBundle.path(forResource: localeCode, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }

        // 3. SwiftPM test / swift run context via Bundle.module
        if let path = Bundle.module.path(forResource: localeCode, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }

        return nil
    }

    public static func string(_ key: String, localeCode: String) -> String {
        if let bundle = lprojBundle(for: localeCode) {
            let value = bundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel {
                return value
            }
        }
        if localeCode != "en", let enBundle = lprojBundle(for: "en") {
            let value = enBundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel {
                return value
            }
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        format(key, localeCode: localeCode, arguments: args)
    }

    public static func format(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    /// Reads the raw `.strings` table for a locale (used in unit tests to verify key parity).
    public static func allStrings(for localeCode: String) -> [String: String]? {
        guard let bundle = lprojBundle(for: localeCode),
              let url = bundle.url(forResource: "Localizable", withExtension: "strings"),
              let dict = NSDictionary(contentsOf: url) as? [String: String] else {
            return nil
        }
        return dict
    }
}
