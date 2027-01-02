import Foundation
import PlumeModels

/// Identifies which reader AI stream a reasoning trace belongs to.
public enum ReaderAiReasoningKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case summary
    case draftReply = "draft_reply"

    public var id: String { rawValue }
}

/// Supported secondary languages for one-click parallel bilingual summary rendering.
public enum ReaderSummaryBilingualLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case de = "de"
    case fr = "fr"
    case ko = "ko"
    case es = "es"

    public var id: String { rawValue }

    public var shortBadge: String {
        switch self {
        case .en: "EN"
        case .zhHans: "中文"
        case .ja: "日本語"
        case .de: "DE"
        case .fr: "FR"
        case .ko: "한국어"
        case .es: "ES"
        }
    }

    public var nativeName: String {
        switch self {
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .de: "Deutsch"
        case .fr: "Français"
        case .ko: "한국어"
        case .es: "Español"
        }
    }

    public var promptLanguageDescription: String {
        switch self {
        case .en: "English"
        case .zhHans: "Simplified Chinese (简体中文)"
        case .ja: "Japanese (日本語)"
        case .de: "German (Deutsch)"
        case .fr: "French (Français)"
        case .ko: "Korean (한국어)"
        case .es: "Spanish (Español)"
        }
    }

    public func localizedDisplayName(localeCode: String) -> String {
        ReaderAiReasoningL10n.string("bilingual.lang.\(rawValue)", localeCode: localeCode)
    }

    /// Picks the most useful default secondary language that contrasts with the summary's current script.
    public static func smartDefault(
        for summary: AiSummaryResult,
        localeCode: String
    ) -> ReaderSummaryBilingualLanguage {
        let sample = summary.tldr + " " + summary.bulletPoints.joined(separator: " ")
        let hasHan = sample.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
        }
        let hasKana = sample.unicodeScalars.contains { scalar in
            (0x3040...0x30FF).contains(scalar.value)
        }
        let hasHangul = sample.unicodeScalars.contains { scalar in
            (0xAC00...0xD7AF).contains(scalar.value)
        }

        if hasKana || hasHangul {
            return localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
        }
        if hasHan {
            return .en
        }
        return .zhHans
    }
}

/// Translated parallel summary output paired with provenance and glossary-preservation telemetry.
public struct ReaderSummaryBilingualResult: Codable, Sendable, Equatable {
    public var targetLanguage: ReaderSummaryBilingualLanguage
    public var tldr: String
    public var bulletPoints: [String]
    public var usedLiveAi: Bool
    public var glossaryHits: [String]
    public var elapsedMs: Int

    public init(
        targetLanguage: ReaderSummaryBilingualLanguage,
        tldr: String,
        bulletPoints: [String],
        usedLiveAi: Bool,
        glossaryHits: [String] = [],
        elapsedMs: Int = 0
    ) {
        self.targetLanguage = targetLanguage
        self.tldr = tldr
        self.bulletPoints = bulletPoints
        self.usedLiveAi = usedLiveAi
        self.glossaryHits = glossaryHits
        self.elapsedMs = elapsedMs
    }
}

/// Typed errors emitted by `ReaderAiSummaryBilingualEngine` when live AI is disabled or fails.
public enum ReaderSummaryBilingualError: LocalizedError, Sendable, Equatable {
    case aiDisabled(String)
    case translationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .aiDisabled(let message): message
        case .translationFailed(let message): message
        }
    }
}
