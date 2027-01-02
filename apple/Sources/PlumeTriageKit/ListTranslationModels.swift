import Foundation
import PlumeModels

/// Display presentation mode for inline translated message rows.
public enum ListTranslationDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case translated
    case bilingual

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ListTranslationL10n.string("list_translation.mode.\(rawValue)", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ListTranslationL10n.string("list_translation.mode.\(rawValue)_desc", localeCode: localeCode)
    }

    public func compactBadgeTitle(localeCode: String) -> String {
        ListTranslationL10n.string("list_translation.button.active_\(rawValue)", localeCode: localeCode)
    }
}

/// Persisted translation result for a single message row in the inbox list.
public struct ListRowTranslation: Codable, Sendable, Equatable {
    public let messageId: String
    public let targetLanguage: TranslationTargetLanguage
    public let sourceLanguageCode: String?
    public let translatedSubject: String
    public let translatedSnippet: String

    public init(
        messageId: String,
        targetLanguage: TranslationTargetLanguage,
        sourceLanguageCode: String?,
        translatedSubject: String,
        translatedSnippet: String
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.sourceLanguageCode = sourceLanguageCode
        self.translatedSubject = translatedSubject
        self.translatedSnippet = translatedSnippet
    }

    /// Canonical cache key shared by in-memory lookup and daemon SQLite persistence (`translation.cache_*`).
    public static func cacheKey(messageId: String, target: TranslationTargetLanguage) -> String {
        "list_row|\(messageId)|\(target.rawValue)"
    }
}

/// Normalized subject/snippet payload item prepared for `[SEG N]` batch encoding.
public struct ListTranslationBatchItem: Sendable, Equatable {
    public let messageId: String
    public let subject: String
    public let snippet: String
    public let sourceLanguageCode: String?

    public init(
        messageId: String,
        subject: String,
        snippet: String,
        sourceLanguageCode: String? = nil
    ) {
        self.messageId = messageId
        self.subject = subject
        self.snippet = snippet
        self.sourceLanguageCode = sourceLanguageCode
    }
}

/// Lightweight preference snapshot for inbox list inline translation.
/// Never touches `UserDefaults` when `isDemoMode` is active.
public struct ListTranslationPreferences: Sendable, Equatable {
    public var isEnabled: Bool
    public var displayMode: ListTranslationDisplayMode
    public var followsAppLanguage: Bool
    public var explicitTargetLanguage: TranslationTargetLanguage

    private enum Keys {
        static let enabled = "plume.listTranslation.enabled"
        static let displayMode = "plume.listTranslation.displayMode"
        static let targetLanguage = "plume.listTranslation.targetLanguage"
    }

    public init(
        isEnabled: Bool = false,
        displayMode: ListTranslationDisplayMode = .bilingual,
        followsAppLanguage: Bool = true,
        explicitTargetLanguage: TranslationTargetLanguage = .zhHans
    ) {
        self.isEnabled = isEnabled
        self.displayMode = displayMode
        self.followsAppLanguage = followsAppLanguage
        self.explicitTargetLanguage = explicitTargetLanguage
    }

    public func resolvedTargetLanguage(appLocaleCode: String) -> TranslationTargetLanguage {
        if followsAppLanguage {
            return TranslationTargetLanguage.from(code: appLocaleCode)
        }
        return explicitTargetLanguage
    }

    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false,
        appLocaleCode: String = AppLanguage.system.resolveLocaleCode()
    ) -> ListTranslationPreferences {
        let defaultTarget = TranslationTargetLanguage.from(code: appLocaleCode)
        guard !isDemoMode else {
            return ListTranslationPreferences(
                isEnabled: false,
                displayMode: .bilingual,
                followsAppLanguage: true,
                explicitTargetLanguage: defaultTarget
            )
        }
        let enabled = defaults.bool(forKey: Keys.enabled)
        let mode = defaults.string(forKey: Keys.displayMode)
            .flatMap(ListTranslationDisplayMode.init(rawValue:)) ?? .bilingual
        let rawTarget = defaults.string(forKey: Keys.targetLanguage)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "auto"
        if rawTarget.isEmpty || rawTarget == "auto" {
            return ListTranslationPreferences(
                isEnabled: enabled,
                displayMode: mode,
                followsAppLanguage: true,
                explicitTargetLanguage: defaultTarget
            )
        }
        return ListTranslationPreferences(
            isEnabled: enabled,
            displayMode: mode,
            followsAppLanguage: false,
            explicitTargetLanguage: TranslationTargetLanguage.from(code: rawTarget)
        )
    }

    public func save(to defaults: UserDefaults = .standard, isDemoMode: Bool = false) {
        guard !isDemoMode else { return }
        defaults.set(isEnabled, forKey: Keys.enabled)
        defaults.set(displayMode.rawValue, forKey: Keys.displayMode)
        defaults.set(followsAppLanguage ? "auto" : explicitTargetLanguage.rawValue, forKey: Keys.targetLanguage)
    }
}
