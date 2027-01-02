import Foundation
import PlumeModels

// MARK: - Navigation Tabs

package enum WritingVoiceStudioTab: String, Sendable, CaseIterable, Identifiable {
    case dna
    case personas
    case sandbox

    package var id: String { rawValue }
}

// MARK: - Core Voice DNA Models

package struct WritingVoiceTraitScores: Codable, Sendable, Equatable {
    package var directness: Int
    package var warmth: Int
    package var conciseness: Int
    package var formality: Int

    package init(
        directness: Int = 82,
        warmth: Int = 64,
        conciseness: Int = 86,
        formality: Int = 68
    ) {
        self.directness = Self.clamp(directness)
        self.warmth = Self.clamp(warmth)
        self.conciseness = Self.clamp(conciseness)
        self.formality = Self.clamp(formality)
    }

    package func clamped() -> WritingVoiceTraitScores {
        WritingVoiceTraitScores(
            directness: directness,
            warmth: warmth,
            conciseness: conciseness,
            formality: formality
        )
    }

    private static func clamp(_ value: Int) -> Int {
        min(100, max(0, value))
    }
}

package struct WritingVoiceClicheRule: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var phrase: String
    package var languageCode: String
    package var replacementHint: String
    package var isEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case id, phrase
        case languageCode = "language_code"
        case replacementHint = "replacement_hint"
        case isEnabled = "is_enabled"
    }

    package init(
        id: String = UUID().uuidString.lowercased(),
        phrase: String,
        languageCode: String = "en",
        replacementHint: String = "",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.phrase = phrase
        self.languageCode = languageCode
        self.replacementHint = replacementHint
        self.isEnabled = isEnabled
    }
}

package struct WritingVoiceLanguagePersona: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var languageCode: String
    package var registerLabel: String
    package var preferredGreeting: String
    package var preferredClosing: String
    package var culturalRule: String

    enum CodingKeys: String, CodingKey {
        case id
        case languageCode = "language_code"
        case registerLabel = "register_label"
        case preferredGreeting = "preferred_greeting"
        case preferredClosing = "preferred_closing"
        case culturalRule = "cultural_rule"
    }

    package init(
        id: String,
        languageCode: String? = nil,
        registerLabel: String,
        preferredGreeting: String,
        preferredClosing: String,
        culturalRule: String
    ) {
        self.id = id
        self.languageCode = languageCode ?? id
        self.registerLabel = registerLabel
        self.preferredGreeting = preferredGreeting
        self.preferredClosing = preferredClosing
        self.culturalRule = culturalRule
    }

    package var targetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: id)
    }
}

package struct WritingVoiceProfile: Codable, Sendable, Equatable {
    package var isEnabled: Bool
    package var profileName: String
    package var summary: String
    package var traits: WritingVoiceTraitScores
    package var preferredOpenings: [String]
    package var preferredClosings: [String]
    package var structuralHabits: [String]
    package var bannedCliches: [WritingVoiceClicheRule]
    package var languagePersonas: [WritingVoiceLanguagePersona]
    package var extractedSampleCount: Int
    package var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case isEnabled = "is_enabled"
        case profileName = "profile_name"
        case summary
        case traits
        case preferredOpenings = "preferred_openings"
        case preferredClosings = "preferred_closings"
        case structuralHabits = "structural_habits"
        case bannedCliches = "banned_cliches"
        case languagePersonas = "language_personas"
        case extractedSampleCount = "extracted_sample_count"
        case updatedAtTs = "updated_at_ts"
    }

    package init(
        isEnabled: Bool = true,
        profileName: String,
        summary: String,
        traits: WritingVoiceTraitScores,
        preferredOpenings: [String],
        preferredClosings: [String],
        structuralHabits: [String],
        bannedCliches: [WritingVoiceClicheRule],
        languagePersonas: [WritingVoiceLanguagePersona],
        extractedSampleCount: Int = 0,
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.isEnabled = isEnabled
        self.profileName = profileName
        self.summary = summary
        self.traits = traits.clamped()
        self.preferredOpenings = preferredOpenings
        self.preferredClosings = preferredClosings
        self.structuralHabits = structuralHabits
        self.bannedCliches = bannedCliches
        self.languagePersonas = languagePersonas
        self.extractedSampleCount = max(0, extractedSampleCount)
        self.updatedAtTs = updatedAtTs
    }

    package var activeCliches: [WritingVoiceClicheRule] {
        bannedCliches.filter { $0.isEnabled && !$0.phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    package var activeClicheCount: Int {
        activeCliches.count
    }

    package func persona(for target: TranslationTargetLanguage) -> WritingVoiceLanguagePersona? {
        languagePersonas.first {
            TranslationTargetLanguage.from(code: $0.id) == target
                || TranslationTargetLanguage.from(code: $0.languageCode) == target
        }
    }
}

// MARK: - Extraction & Sandbox Models

package struct WritingVoiceExtractionSample: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var subject: String
    package var snippet: String
    package var recipientHint: String

    package init(
        id: String = UUID().uuidString.lowercased(),
        subject: String,
        snippet: String,
        recipientHint: String = ""
    ) {
        self.id = id
        self.subject = subject
        self.snippet = snippet
        self.recipientHint = recipientHint
    }
}

package struct WritingVoiceSandboxPreset: Sendable, Equatable, Identifiable {
    package let id: String
    package let titleEn: String
    package let titleZh: String
    package let sourceDraft: String
    package let defaultTarget: TranslationTargetLanguage

    package init(
        id: String,
        titleEn: String,
        titleZh: String,
        sourceDraft: String,
        defaultTarget: TranslationTargetLanguage
    ) {
        self.id = id
        self.titleEn = titleEn
        self.titleZh = titleZh
        self.sourceDraft = sourceDraft
        self.defaultTarget = defaultTarget
    }

    package func localizedTitle(localeCode: String) -> String {
        WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? titleZh : titleEn
    }
}

package struct WritingVoiceCalibrationResult: Codable, Sendable, Equatable {
    package var rewrittenSubject: String
    package var rewrittenBody: String
    package var backTranslation: String
    package var clichesEliminated: [String]
    package var styleSignalsApplied: [String]
    package var voiceMatchScore: Int
    package var rationale: String
    package var targetLanguage: TranslationTargetLanguage
    package var usedDemoFallback: Bool

    package init(
        rewrittenSubject: String,
        rewrittenBody: String,
        backTranslation: String,
        clichesEliminated: [String],
        styleSignalsApplied: [String],
        voiceMatchScore: Int,
        rationale: String,
        targetLanguage: TranslationTargetLanguage,
        usedDemoFallback: Bool = false
    ) {
        self.rewrittenSubject = rewrittenSubject
        self.rewrittenBody = rewrittenBody
        self.backTranslation = backTranslation
        self.clichesEliminated = clichesEliminated
        self.styleSignalsApplied = styleSignalsApplied
        self.voiceMatchScore = min(100, max(0, voiceMatchScore))
        self.rationale = rationale
        self.targetLanguage = targetLanguage
        self.usedDemoFallback = usedDemoFallback
    }
}

package enum WritingVoiceEngineError: Error, LocalizedError, Sendable {
    case emptyDraft
    case noSamples
    case aiDisabled
    case malformedPayload

    package var errorDescription: String? {
        switch self {
        case .emptyDraft:
            return "Please enter a draft to calibrate."
        case .noSamples:
            return "No outgoing email samples were found to extract voice DNA."
        case .aiDisabled:
            return "AI Assistant is disabled. Enable AI in Settings or use Demo mode."
        case .malformedPayload:
            return "AI returned an unexpected JSON payload."
        }
    }
}
