import Foundation
import Observation

/// Core decision dimensions used to evaluate competing proposals or options in an email thread.
public enum DecisionCriterionKey: String, CaseIterable, Codable, Identifiable, Sendable {
    case cost
    case timeline
    case scope
    case risk

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .cost: "dollarsign.circle"
        case .timeline: "clock"
        case .scope: "shippingbox"
        case .risk: "shield.lefthalf.filled"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderDecisionMatrixL10n.string("decision_matrix.criterion.\(rawValue)", localeCode: localeCode)
    }

    /// Normalizes free-form AI criterion identifiers into a canonical `DecisionCriterionKey`.
    public static func parse(_ raw: String?) -> DecisionCriterionKey {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "cost", "costvalue", "price", "pricing", "budget", "value", "fee", "tco":
            return .cost
        case "timeline", "timelinespeed", "speed", "schedule", "eta", "delivery", "leadtime":
            return .timeline
        case "scope", "scopecapability", "capability", "capabilities", "features", "deliverables", "quality":
            return .scope
        case "risk", "riskcompliance", "compliance", "security", "legal", "lockin", "sla":
            return .risk
        default:
            return .scope
        }
    }
}

/// Interactive priority weighting presets for instant local re-scoring.
public enum DecisionWeightPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case balanced
    case costFirst
    case speedFirst
    case lowRisk

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .balanced: "scale.3d"
        case .costFirst: "banknote"
        case .speedFirst: "hare"
        case .lowRisk: "checkmark.shield"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderDecisionMatrixL10n.string("decision_matrix.preset.\(rawValue)", localeCode: localeCode)
    }

    public var profile: DecisionWeightProfile {
        DecisionWeightProfile.preset(self)
    }
}

/// User-adjustable 0...100 priority weights across the four decision criteria.
public struct DecisionWeightProfile: Equatable, Codable, Sendable {
    public var costWeight: Double
    public var timelineWeight: Double
    public var scopeWeight: Double
    public var riskWeight: Double

    public init(
        costWeight: Double = 50,
        timelineWeight: Double = 50,
        scopeWeight: Double = 50,
        riskWeight: Double = 50
    ) {
        self.costWeight = Self.clampWeight(costWeight)
        self.timelineWeight = Self.clampWeight(timelineWeight)
        self.scopeWeight = Self.clampWeight(scopeWeight)
        self.riskWeight = Self.clampWeight(riskWeight)
    }

    public subscript(criterion: DecisionCriterionKey) -> Double {
        get {
            switch criterion {
            case .cost: costWeight
            case .timeline: timelineWeight
            case .scope: scopeWeight
            case .risk: riskWeight
            }
        }
        set {
            let clamped = Self.clampWeight(newValue)
            switch criterion {
            case .cost: costWeight = clamped
            case .timeline: timelineWeight = clamped
            case .scope: scopeWeight = clamped
            case .risk: riskWeight = clamped
            }
        }
    }

    public var totalWeight: Double {
        costWeight + timelineWeight + scopeWeight + riskWeight
    }

    /// Returns a normalized 0...1 weight ratio across all 4 criteria, defaulting to 0.25 if all are zero.
    public func normalizedRatio(for criterion: DecisionCriterionKey) -> Double {
        let total = totalWeight
        guard total > 0.0001 else { return 0.25 }
        return self[criterion] / total
    }

    /// Integer percentage (0...100) for compact slider badge display.
    public func normalizedPercent(for criterion: DecisionCriterionKey) -> Int {
        Int((normalizedRatio(for: criterion) * 100.0).rounded())
    }

    public func matchingPreset() -> DecisionWeightPreset? {
        DecisionWeightPreset.allCases.first { preset in
            let p = preset.profile
            return abs(p.costWeight - costWeight) < 0.5
                && abs(p.timelineWeight - timelineWeight) < 0.5
                && abs(p.scopeWeight - scopeWeight) < 0.5
                && abs(p.riskWeight - riskWeight) < 0.5
        }
    }

    public static func preset(_ preset: DecisionWeightPreset) -> DecisionWeightProfile {
        switch preset {
        case .balanced:
            DecisionWeightProfile(costWeight: 50, timelineWeight: 50, scopeWeight: 50, riskWeight: 50)
        case .costFirst:
            DecisionWeightProfile(costWeight: 90, timelineWeight: 45, scopeWeight: 50, riskWeight: 40)
        case .speedFirst:
            DecisionWeightProfile(costWeight: 45, timelineWeight: 95, scopeWeight: 50, riskWeight: 40)
        case .lowRisk:
            DecisionWeightProfile(costWeight: 40, timelineWeight: 45, scopeWeight: 55, riskWeight: 95)
        }
    }

    private static func clampWeight(_ value: Double) -> Double {
        min(100, max(0, value))
    }
}

/// Criterion-specific score and bilingual evidence excerpt for a single proposal option.
public struct DecisionCriterionCell: Identifiable, Equatable, Codable, Sendable {
    public var id: String { criterion.rawValue }
    public var criterion: DecisionCriterionKey
    public var score: Int
    public var originalExcerpt: String
    public var translatedDetail: String

    public init(
        criterion: DecisionCriterionKey,
        score: Int,
        originalExcerpt: String,
        translatedDetail: String
    ) {
        self.criterion = criterion
        self.score = min(100, max(0, score))
        self.originalExcerpt = originalExcerpt
        self.translatedDetail = translatedDetail
    }
}

/// One competing proposal, vendor quote, tier, or candidate extracted from the thread.
public struct DecisionOptionItem: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var name: String
    public var localizedName: String
    public var headlineMetric: String
    public var summaryBilingual: String
    public var sourceQuote: String
    public var pros: [String]
    public var cons: [String]
    public var hiddenRisk: String?
    public var cells: [DecisionCriterionCell]

    public init(
        id: String = UUID().uuidString,
        name: String,
        localizedName: String,
        headlineMetric: String,
        summaryBilingual: String,
        sourceQuote: String,
        pros: [String],
        cons: [String],
        hiddenRisk: String? = nil,
        cells: [DecisionCriterionCell]
    ) {
        self.id = id
        self.name = name
        self.localizedName = localizedName
        self.headlineMetric = headlineMetric
        self.summaryBilingual = summaryBilingual
        self.sourceQuote = sourceQuote
        self.pros = pros
        self.cons = cons
        self.hiddenRisk = hiddenRisk?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
            ? nil
            : hiddenRisk?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.cells = cells
    }

    public func cell(for criterion: DecisionCriterionKey) -> DecisionCriterionCell? {
        cells.first { $0.criterion == criterion }
    }
}

/// Missing term or blind spot omitted by an option that should be clarified before committing.
public struct DecisionMissingGap: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var optionName: String
    public var missingItem: String
    public var whyItMatters: String
    public var suggestedQuestionOriginal: String
    public var suggestedQuestionTranslated: String

    public init(
        id: String = UUID().uuidString,
        optionName: String,
        missingItem: String,
        whyItMatters: String,
        suggestedQuestionOriginal: String,
        suggestedQuestionTranslated: String
    ) {
        self.id = id
        self.optionName = optionName
        self.missingItem = missingItem
        self.whyItMatters = whyItMatters
        self.suggestedQuestionOriginal = suggestedQuestionOriginal
        self.suggestedQuestionTranslated = suggestedQuestionTranslated
    }
}

/// Outbound reply intent generated from the decision matrix.
public enum DecisionReplyMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case announceDecision
    case requestClarifications

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .announceDecision: "checkmark.seal"
        case .requestClarifications: "questionmark.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderDecisionMatrixL10n.string("decision_matrix.reply_mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Language format for Compose handoff drafts.
public enum DecisionReplyFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case recipientLanguage
    case bilingualParallel

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ReaderDecisionMatrixL10n.string("decision_matrix.reply_format.\(rawValue)", localeCode: localeCode)
    }
}

/// Origin of the generated decision matrix report.
public enum DecisionSourceMode: String, Codable, Equatable, Sendable {
    case liveAi
    case demoFallback

    public func localizedBadge(localeCode: String) -> String {
        ReaderDecisionMatrixL10n.string("decision_matrix.badge.\(rawValue)", localeCode: localeCode)
    }
}

/// Complete bilingual multi-option decision matrix report.
public struct ReaderDecisionMatrixReport: Equatable, Codable, Sendable {
    public var detectedSourceLanguage: String
    public var targetLanguage: String
    public var decisionHeadline: String
    public var executiveRecommendation: String
    public var options: [DecisionOptionItem]
    public var missingGaps: [DecisionMissingGap]
    public var sourceMode: DecisionSourceMode
    public var generatedAt: Date

    public init(
        detectedSourceLanguage: String,
        targetLanguage: String,
        decisionHeadline: String,
        executiveRecommendation: String,
        options: [DecisionOptionItem],
        missingGaps: [DecisionMissingGap],
        sourceMode: DecisionSourceMode,
        generatedAt: Date = Date()
    ) {
        self.detectedSourceLanguage = detectedSourceLanguage
        self.targetLanguage = targetLanguage
        self.decisionHeadline = decisionHeadline
        self.executiveRecommendation = executiveRecommendation
        self.options = options
        self.missingGaps = missingGaps
        self.sourceMode = sourceMode
        self.generatedAt = generatedAt
    }
}

/// Ranked option produced on-device when applying `DecisionWeightProfile`.
public struct DecisionRankedOption: Identifiable, Equatable, Sendable {
    public var id: String { option.id }
    public var option: DecisionOptionItem
    public var weightedScore: Double
    public var roundedScore: Int
    public var rank: Int
    public var isRecommended: Bool

    public init(
        option: DecisionOptionItem,
        weightedScore: Double,
        rank: Int,
        isRecommended: Bool
    ) {
        self.option = option
        self.weightedScore = weightedScore
        self.roundedScore = min(100, max(0, Int(weightedScore.rounded())))
        self.rank = rank
        self.isRecommended = isRecommended
    }
}

/// Bounded `@MainActor` LRU cache (max 24 reports) for Reader Decision Matrix reports.
@Observable
@MainActor
public final class ReaderDecisionMatrixCache {
    public static let shared = ReaderDecisionMatrixCache()
    public static let maxEntries = 24

    private var reportsByKey: [String: ReaderDecisionMatrixReport] = [:]
    private var lruKeys: [String] = []

    public init() {}

    public func cacheKey(
        messageId: String,
        threadCount: Int,
        targetLanguageCode: String,
        uiLocaleCode: String
    ) -> String {
        "\(messageId)|\(threadCount)|\(targetLanguageCode)|\(uiLocaleCode)"
    }

    public func report(forKey key: String) -> ReaderDecisionMatrixReport? {
        guard let existing = reportsByKey[key] else { return nil }
        touchKey(key)
        return existing
    }

    public func store(_ report: ReaderDecisionMatrixReport, forKey key: String) {
        reportsByKey[key] = report
        touchKey(key)
        while lruKeys.count > Self.maxEntries {
            let evicted = lruKeys.removeFirst()
            reportsByKey.removeValue(forKey: evicted)
        }
    }

    public func hasAnyReport(forMessageId messageId: String) -> Bool {
        let prefix = "\(messageId)|"
        return reportsByKey.keys.contains { $0.hasPrefix(prefix) }
    }

    public func clear() {
        reportsByKey.removeAll()
        lruKeys.removeAll()
    }

    private func touchKey(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }
}
