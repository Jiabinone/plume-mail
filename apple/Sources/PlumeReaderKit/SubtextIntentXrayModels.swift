import Foundation
import Observation

/// Overall pragmatic tone classification for an incoming email.
public enum SubtextToneCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case calmConstructive
    case warmCollaborative
    case guardedCautious
    case firmEscalating
    case politeDecline
    case urgentBlunt

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .calmConstructive: "checkmark.seal"
        case .warmCollaborative: "hands.sparkles"
        case .guardedCautious: "shield.lefthalf.filled"
        case .firmEscalating: "exclamationmark.triangle"
        case .politeDecline: "hand.raised"
        case .urgentBlunt: "bolt.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubtextIntentXrayL10n.string("xray.tone.\(rawValue)", localeCode: localeCode)
    }

    /// Parses snake_case, kebab-case, or camelCase AI output into a canonical tone category.
    public static func parse(_ raw: String?) -> SubtextToneCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "calmconstructive", "constructive", "calm", "neutralconstructive":
            return .calmConstructive
        case "warmcollaborative", "warm", "collaborative", "friendly":
            return .warmCollaborative
        case "guardedcautious", "guarded", "cautious", "hesitant", "tentative":
            return .guardedCautious
        case "firmescalating", "firm", "escalating", "assertive", "passiveaggressive":
            return .firmEscalating
        case "politedecline", "softno", "decline", "rejection", "softrejection":
            return .politeDecline
        case "urgentblunt", "urgent", "blunt", "directurgent", "critical":
            return .urgentBlunt
        default:
            return .guardedCautious
        }
    }
}

/// Cultural directness spectrum of the incoming message.
public enum SubtextDirectnessStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case highContextIndirect
    case balancedProfessional
    case lowContextDirect

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .highContextIndirect: "waveform.path.ecg"
        case .balancedProfessional: "scale.3d"
        case .lowContextDirect: "arrow.right.circle"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubtextIntentXrayL10n.string("xray.directness.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        SubtextIntentXrayL10n.string("xray.directness.\(rawValue).desc", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> SubtextDirectnessStyle {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "highcontextindirect", "highcontext", "indirect", "high":
            return .highContextIndirect
        case "lowcontextdirect", "lowcontext", "direct", "low":
            return .lowContextDirect
        case "balancedprofessional", "balanced", "moderate":
            return .balancedProfessional
        default:
            return .balancedProfessional
        }
    }
}

/// Pragmatic signal classification for an extracted phrase from the message body.
public enum SubtextSignalKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case softNo
    case hiddenUrgency
    case powerBoundary
    case politeHedge
    case sincerePraise
    case riskWarning
    case directNormal

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .softNo: "hand.raised.slash"
        case .hiddenUrgency: "clock.badge.exclamationmark"
        case .powerBoundary: "lock.shield"
        case .politeHedge: "cloud"
        case .sincerePraise: "sparkles"
        case .riskWarning: "exclamationmark.triangle"
        case .directNormal: "text.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SubtextIntentXrayL10n.string("xray.signal_kind.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> SubtextSignalKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch norm {
        case "softno", "decline", "rejection":
            return .softNo
        case "hiddenurgency", "urgency", "deadline", "implicitdeadline":
            return .hiddenUrgency
        case "powerboundary", "boundary", "hierarchy", "authority":
            return .powerBoundary
        case "politehedge", "hedge", "hedging", "cushion":
            return .politeHedge
        case "sincerepraise", "praise", "appreciation", "goodwill":
            return .sincerePraise
        case "riskwarning", "risk", "warning", "escalation":
            return .riskWarning
        case "directnormal", "direct", "normal", "factual":
            return .directNormal
        default:
            return .politeHedge
        }
    }
}

/// A single "Between the Lines" phrase-level pragmatic decoding card.
public struct SubtextSignalItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var quotedPhrase: String
    public var literalMeaning: String
    public var pragmaticSubtext: String
    public var signalKind: SubtextSignalKind

    public init(
        id: UUID = UUID(),
        quotedPhrase: String,
        literalMeaning: String,
        pragmaticSubtext: String,
        signalKind: SubtextSignalKind
    ) {
        self.id = id
        self.quotedPhrase = quotedPhrase
        self.literalMeaning = literalMeaning
        self.pragmaticSubtext = pragmaticSubtext
        self.signalKind = signalKind
    }
}

/// A cross-cultural misreading warning ("Don't Misread This").
public struct SubtextMisreadingTrap: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var trapTitle: String
    public var whyMisread: String
    public var realityCheck: String

    public init(
        id: UUID = UUID(),
        trapTitle: String,
        whyMisread: String,
        realityCheck: String
    ) {
        self.id = id
        self.trapTitle = trapTitle
        self.whyMisread = whyMisread
        self.realityCheck = realityCheck
    }
}

/// A calibrated reply blueprint in the sender's language paired with a native back-translation.
public struct SubtextReplyBlueprint: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var strategyTitle: String
    public var toneTag: String
    public var targetLanguageCode: String
    public var targetReplyBody: String
    public var nativeBackTranslation: String
    public var whyItWorks: String

    public init(
        id: UUID = UUID(),
        strategyTitle: String,
        toneTag: String,
        targetLanguageCode: String,
        targetReplyBody: String,
        nativeBackTranslation: String,
        whyItWorks: String
    ) {
        self.id = id
        self.strategyTitle = strategyTitle
        self.toneTag = toneTag
        self.targetLanguageCode = targetLanguageCode
        self.targetReplyBody = targetReplyBody
        self.nativeBackTranslation = nativeBackTranslation
        self.whyItWorks = whyItWorks
    }
}

/// Complete 5-layer cross-language pragmatic X-Ray report for a single email.
public struct SubtextIntentXrayReport: Codable, Equatable, Sendable {
    public var messageId: String
    public var outputLocaleCode: String
    public var detectedSourceLanguage: String
    public var culturalNormLabel: String
    public var tone: SubtextToneCategory
    public var directness: SubtextDirectnessStyle
    public var urgencyScore: Int
    public var executiveVerdict: String
    public var signals: [SubtextSignalItem]
    public var hiddenAsks: [String]
    public var misreadingTraps: [SubtextMisreadingTrap]
    public var replyBlueprints: [SubtextReplyBlueprint]
    public var isAiGenerated: Bool
    public var generatedAt: Date

    public init(
        messageId: String,
        outputLocaleCode: String,
        detectedSourceLanguage: String,
        culturalNormLabel: String,
        tone: SubtextToneCategory,
        directness: SubtextDirectnessStyle,
        urgencyScore: Int,
        executiveVerdict: String,
        signals: [SubtextSignalItem],
        hiddenAsks: [String],
        misreadingTraps: [SubtextMisreadingTrap],
        replyBlueprints: [SubtextReplyBlueprint],
        isAiGenerated: Bool,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.outputLocaleCode = outputLocaleCode
        self.detectedSourceLanguage = detectedSourceLanguage
        self.culturalNormLabel = culturalNormLabel
        self.tone = tone
        self.directness = directness
        self.urgencyScore = min(max(urgencyScore, 0), 100)
        self.executiveVerdict = executiveVerdict
        self.signals = signals
        self.hiddenAsks = hiddenAsks
        self.misreadingTraps = misreadingTraps
        self.replyBlueprints = replyBlueprints
        self.isAiGenerated = isAiGenerated
        self.generatedAt = generatedAt
    }
}

/// Bounded in-memory LRU session cache (max 32 reports) keyed by `"\(messageId)|\(outputLocaleCode)"`.
@Observable
@MainActor
public final class SubtextIntentXrayCache {
    public static let shared = SubtextIntentXrayCache()
    public static let maxEntries = 32

    private var reportsByKey: [String: SubtextIntentXrayReport] = [:]
    private var lruKeys: [String] = []

    public init() {}

    public func cacheKey(messageId: String, outputLocaleCode: String) -> String {
        "\(messageId)|\(outputLocaleCode)"
    }

    public func report(forMessageId messageId: String, outputLocaleCode: String) -> SubtextIntentXrayReport? {
        let key = cacheKey(messageId: messageId, outputLocaleCode: outputLocaleCode)
        guard let existing = reportsByKey[key] else { return nil }
        touchKey(key)
        return existing
    }

    public func hasCachedReport(forMessageId messageId: String, outputLocaleCode: String) -> Bool {
        let key = cacheKey(messageId: messageId, outputLocaleCode: outputLocaleCode)
        return reportsByKey[key] != nil
    }

    public func hasAnyCachedReport(forMessageId messageId: String) -> Bool {
        let prefix = "\(messageId)|"
        return reportsByKey.keys.contains { $0.hasPrefix(prefix) }
    }

    public func store(_ report: SubtextIntentXrayReport) {
        let key = cacheKey(messageId: report.messageId, outputLocaleCode: report.outputLocaleCode)
        reportsByKey[key] = report
        touchKey(key)
        while lruKeys.count > Self.maxEntries {
            let evicted = lruKeys.removeFirst()
            reportsByKey.removeValue(forKey: evicted)
        }
    }

    public func remove(forMessageId messageId: String, outputLocaleCode: String) {
        let key = cacheKey(messageId: messageId, outputLocaleCode: outputLocaleCode)
        reportsByKey.removeValue(forKey: key)
        lruKeys.removeAll { $0 == key }
    }

    public func clear() {
        reportsByKey.removeAll()
        lruKeys.removeAll()
    }

    public var count: Int {
        reportsByKey.count
    }

    private func touchKey(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }
}
