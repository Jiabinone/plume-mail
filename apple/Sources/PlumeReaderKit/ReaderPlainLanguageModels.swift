import Foundation
import Observation
import PlumeModels

/// Calibrated reading-complexity tiers for cross-language email simplification.
package enum ReaderReadingLevelTier: String, CaseIterable, Identifiable, Sendable, Codable {
    case executive30s
    case plainEveryday
    case languageLearner
    case structuredTechnical

    package var id: String { rawValue }

    package var sfSymbol: String {
        switch self {
        case .executive30s: "bolt.badge.clock"
        case .plainEveryday: "text.alignleft"
        case .languageLearner: "character.book.closed"
        case .structuredTechnical: "list.number"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        ReaderPlainLanguageL10n.string("plain.tier.\(rawValue).title", localeCode: localeCode)
    }

    package func localizedSubtitle(localeCode: String) -> String {
        ReaderPlainLanguageL10n.string("plain.tier.\(rawValue).subtitle", localeCode: localeCode)
    }

    package func badgeLabel(localeCode: String) -> String {
        ReaderPlainLanguageL10n.string("plain.tier.\(rawValue).badge", localeCode: localeCode)
    }

    package func promptInstruction(targetLanguage: TranslationTargetLanguage) -> String {
        let lang = targetLanguage.nativeName
        switch self {
        case .executive30s:
            return "30-Second Executive Brief in \(lang): Put the core Bottom Line Up Front (BLUF) in `headline`, distill 3-5 ultra-crisp action/fact bullets in `tldrBullets`, specify the exact owner/decision/deadline in `decisionCallout`, and rewrite paragraphs into compact executive prose."
        case .plainEveryday:
            return "Plain Everyday Clarity in \(lang): Eliminate bureaucratic jargon, legalistic hedging, and nested passive clauses. Use short, direct active-voice sentences easy for any non-specialist teammate to scan."
        case .languageLearner:
            return "Graded Bilingual Reader (CEFR B1-B2) in \(lang): Keep simplified prose clear and approachable for an intermediate language learner, include short bilingual glosses per paragraph, and populate 4-6 high-value `vocabItems` with pronunciation/register notes and native definitions."
        case .structuredTechnical:
            return "Structured Technical Clarity in \(lang): Preserve exact engineering, legal, and compliance terminology verbatim while untangling multi-clause sentences into numbered or clearly scoped statements."
        }
    }
}

/// Classification for deterministic numeric/date/currency anchors guarded against silent omission.
package enum ReaderFactAnchorCategory: String, Codable, Sendable, Equatable {
    case currency
    case percentage
    case date
    case number

    package var sfSymbol: String {
        switch self {
        case .currency: "banknote"
        case .percentage: "percent"
        case .date: "calendar"
        case .number: "number"
        }
    }

    package func localizedLabel(localeCode: String) -> String {
        ReaderPlainLanguageL10n.string("plain.fact.cat.\(rawValue)", localeCode: localeCode)
    }
}

/// Deterministic Zero-Fact-Loss verification outcome for a single extracted source anchor.
package struct ReaderFactAnchorCheck: Identifiable, Codable, Sendable, Equatable {
    package var id: String
    package var token: String
    package var category: ReaderFactAnchorCategory
    package var isPreserved: Bool

    package init(
        id: String? = nil,
        token: String,
        category: ReaderFactAnchorCategory,
        isPreserved: Bool
    ) {
        self.id = id ?? "\(category.rawValue)|\(token.lowercased())"
        self.token = token
        self.category = category
        self.isPreserved = isPreserved
    }
}

/// Quantitative readability and fact-preservation metrics comparing source vs simplified prose.
package struct ReaderComplexityMetrics: Codable, Sendable, Equatable {
    package var originalTokenCount: Int
    package var simplifiedTokenCount: Int
    package var originalAvgSentenceLength: Double
    package var simplifiedAvgSentenceLength: Double
    package var estimatedOriginalSeconds: Int
    package var estimatedSimplifiedSeconds: Int
    package var secondsSaved: Int
    package var complexityReductionPercent: Int
    package var preservedFactCount: Int
    package var totalFactCount: Int

    package init(
        originalTokenCount: Int,
        simplifiedTokenCount: Int,
        originalAvgSentenceLength: Double,
        simplifiedAvgSentenceLength: Double,
        estimatedOriginalSeconds: Int,
        estimatedSimplifiedSeconds: Int,
        secondsSaved: Int,
        complexityReductionPercent: Int,
        preservedFactCount: Int,
        totalFactCount: Int
    ) {
        self.originalTokenCount = max(0, originalTokenCount)
        self.simplifiedTokenCount = max(0, simplifiedTokenCount)
        self.originalAvgSentenceLength = max(0, originalAvgSentenceLength)
        self.simplifiedAvgSentenceLength = max(0, simplifiedAvgSentenceLength)
        self.estimatedOriginalSeconds = max(0, estimatedOriginalSeconds)
        self.estimatedSimplifiedSeconds = max(0, estimatedSimplifiedSeconds)
        self.secondsSaved = max(0, secondsSaved)
        self.complexityReductionPercent = max(0, min(95, complexityReductionPercent))
        self.preservedFactCount = max(0, preservedFactCount)
        self.totalFactCount = max(0, totalFactCount)
    }

    package var factPreservationPercent: Int {
        guard totalFactCount > 0 else { return 100 }
        return Int((Double(preservedFactCount) / Double(totalFactCount) * 100.0).rounded())
    }
}

/// Side-by-side original and simplified paragraph pair with optional bilingual gloss & note.
package struct ReaderPlainParagraphPair: Identifiable, Codable, Sendable, Equatable {
    package var index: Int
    package var originalText: String
    package var simplifiedText: String
    package var bilingualGloss: String
    package var clarificationNote: String?

    package var id: Int { index }

    package init(
        index: Int,
        originalText: String,
        simplifiedText: String,
        bilingualGloss: String = "",
        clarificationNote: String? = nil
    ) {
        self.index = index
        self.originalText = originalText
        self.simplifiedText = simplifiedText
        self.bilingualGloss = bilingualGloss
        self.clarificationNote = clarificationNote
    }
}

/// Graded vocabulary or domain term gloss card with one-click Glossary locking support.
package struct ReaderLearnerVocabItem: Identifiable, Codable, Sendable, Equatable {
    package var id: String
    package var term: String
    package var readingOrRegister: String
    package var plainMeaning: String
    package var nativeTranslation: String
    package var exampleContext: String

    package init(
        id: String? = nil,
        term: String,
        readingOrRegister: String,
        plainMeaning: String,
        nativeTranslation: String,
        exampleContext: String
    ) {
        let key = term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = id ?? (key.isEmpty ? UUID().uuidString : key)
        self.term = term
        self.readingOrRegister = readingOrRegister
        self.plainMeaning = plainMeaning
        self.nativeTranslation = nativeTranslation
        self.exampleContext = exampleContext
    }
}

/// Provenance of a plain-language studio report.
package enum ReaderPlainLanguageOrigin: String, Codable, Sendable, Equatable {
    case local
    case ai
    case demo
}

/// Complete Bilingual Plain-Language & Reading-Level Adapter Studio report.
package struct ReaderPlainLanguageReport: Codable, Sendable, Equatable {
    package var messageId: String
    package var tier: ReaderReadingLevelTier
    package var targetLanguage: TranslationTargetLanguage
    package var glossaryFingerprint: String
    package var origin: ReaderPlainLanguageOrigin
    package var modelLabel: String
    package var headline: String
    package var tldrBullets: [String]
    package var decisionCallout: String
    package var readabilitySummary: String
    package var paragraphs: [ReaderPlainParagraphPair]
    package var vocabItems: [ReaderLearnerVocabItem]
    package var factChecks: [ReaderFactAnchorCheck]
    package var metrics: ReaderComplexityMetrics
    package var generatedAt: Date

    package init(
        messageId: String,
        tier: ReaderReadingLevelTier,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String,
        origin: ReaderPlainLanguageOrigin,
        modelLabel: String,
        headline: String,
        tldrBullets: [String],
        decisionCallout: String,
        readabilitySummary: String,
        paragraphs: [ReaderPlainParagraphPair],
        vocabItems: [ReaderLearnerVocabItem],
        factChecks: [ReaderFactAnchorCheck],
        metrics: ReaderComplexityMetrics,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.tier = tier
        self.targetLanguage = targetLanguage
        self.glossaryFingerprint = glossaryFingerprint
        self.origin = origin
        self.modelLabel = modelLabel
        self.headline = headline
        self.tldrBullets = tldrBullets
        self.decisionCallout = decisionCallout
        self.readabilitySummary = readabilitySummary
        self.paragraphs = paragraphs
        self.vocabItems = vocabItems
        self.factChecks = factChecks
        self.metrics = metrics
        self.generatedAt = generatedAt
    }

    package var omittedFactCount: Int {
        factChecks.filter { !$0.isPreserved }.count
    }

    package var combinedSimplifiedText: String {
        let parts: [String] = [
            headline,
            tldrBullets.joined(separator: "\n"),
            decisionCallout,
            paragraphs.map(\.simplifiedText).joined(separator: "\n"),
            paragraphs.map(\.bilingualGloss).filter { !$0.isEmpty }.joined(separator: "\n"),
        ]
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }
}

/// Bounded in-memory LRU session cache keyed by `(messageId, targetLanguage, tier, glossaryFingerprint)`.
@Observable
@MainActor
package final class ReaderPlainLanguageCache {
    package static let shared = ReaderPlainLanguageCache()
    package static let maxEntries = 40

    private var reportsByKey: [String: ReaderPlainLanguageReport] = [:]
    private var lruKeys: [String] = []

    package init() {}

    package func cacheKey(
        messageId: String,
        targetLanguage: TranslationTargetLanguage,
        tier: ReaderReadingLevelTier,
        glossaryFingerprint: String
    ) -> String {
        "\(messageId)|\(targetLanguage.rawValue)|\(tier.rawValue)|\(glossaryFingerprint)"
    }

    package func report(
        forMessageId messageId: String,
        targetLanguage: TranslationTargetLanguage,
        tier: ReaderReadingLevelTier,
        glossaryFingerprint: String
    ) -> ReaderPlainLanguageReport? {
        let key = cacheKey(
            messageId: messageId,
            targetLanguage: targetLanguage,
            tier: tier,
            glossaryFingerprint: glossaryFingerprint
        )
        guard let existing = reportsByKey[key] else { return nil }
        touchKey(key)
        return existing
    }

    package func store(_ report: ReaderPlainLanguageReport) {
        let key = cacheKey(
            messageId: report.messageId,
            targetLanguage: report.targetLanguage,
            tier: report.tier,
            glossaryFingerprint: report.glossaryFingerprint
        )
        reportsByKey[key] = report
        touchKey(key)
        while lruKeys.count > Self.maxEntries {
            let evicted = lruKeys.removeFirst()
            reportsByKey.removeValue(forKey: evicted)
        }
    }

    package func removeAll(forMessageId messageId: String) {
        let prefix = "\(messageId)|"
        let doomed = reportsByKey.keys.filter { $0.hasPrefix(prefix) }
        for key in doomed {
            reportsByKey.removeValue(forKey: key)
        }
        lruKeys.removeAll { $0.hasPrefix(prefix) }
    }

    package func clear() {
        reportsByKey.removeAll()
        lruKeys.removeAll()
    }

    package var count: Int {
        reportsByKey.count
    }

    private func touchKey(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }
}
