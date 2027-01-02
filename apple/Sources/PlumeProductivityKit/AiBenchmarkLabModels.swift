import Foundation
import PlumeModels

/// Built-in cross-language email benchmark suites plus custom snippet mode.
public enum AiBenchmarkSuitePreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case saasContractEnZh = "saas_contract_en_zh"
    case execScheduleJaEn = "exec_schedule_ja_en"
    case euroInvoiceDeZh = "euro_invoice_de_zh"
    case custom = "custom"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .saasContractEnZh: "doc.text.magnifyingglass"
        case .execScheduleJaEn: "calendar.badge.clock"
        case .euroInvoiceDeZh: "eurosign.circle"
        case .custom: "square.and.pencil"
        }
    }

    public var languagePairBadge: String {
        switch self {
        case .saasContractEnZh: "EN → ZH"
        case .execScheduleJaEn: "JA → EN"
        case .euroInvoiceDeZh: "DE → ZH"
        case .custom: "CUSTOM"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiBenchmarkLabL10n.string("suite.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        AiBenchmarkLabL10n.string("suite.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Complete email fixture with locked terminology glossary and expected numeric/date facts.
public struct AiBenchmarkSuiteFixture: Sendable, Equatable {
    public let preset: AiBenchmarkSuitePreset
    public let targetLanguage: String
    public let tone: String
    public let subject: String
    public let body: String
    public let glossary: [TranslationGlossaryParam]
    public let expectedFacts: [String]

    public init(
        preset: AiBenchmarkSuitePreset,
        targetLanguage: String,
        tone: String,
        subject: String,
        body: String,
        glossary: [TranslationGlossaryParam],
        expectedFacts: [String]
    ) {
        self.preset = preset
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.subject = subject
        self.body = body
        self.glossary = glossary
        self.expectedFacts = expectedFacts
    }
}

/// Per-arm configuration pitted in the side-by-side A/B Benchmark Lab.
public struct AiBenchmarkArmConfig: Codable, Sendable, Equatable {
    public var apiProtocol: OpenAiProtocol
    public var model: String
    public var reasoningEffort: ReasoningEffort
    public var tone: String
    public var temperature: Double?

    public init(
        apiProtocol: OpenAiProtocol = .responses,
        model: String = "gpt-4.1-mini",
        reasoningEffort: ReasoningEffort = .low,
        tone: String = "formal",
        temperature: Double? = nil
    ) {
        self.apiProtocol = apiProtocol
        self.model = model
        self.reasoningEffort = reasoningEffort
        self.tone = tone
        self.temperature = temperature
    }

    public var compactLabel: String {
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelPart = m.isEmpty ? "default" : m
        return "\(apiProtocol.rawValue) · \(modelPart) · \(reasoningEffort.rawValue)"
    }
}

/// Domain-level probe outcome mirroring `ai.benchmark_probe` metrics without coupling `PlumeProductivityKit` to `PlumeClient`.
public struct AiBenchmarkProbeOutcome: Codable, Sendable, Equatable {
    public let ok: Bool
    public let error: String?
    public let isDemoSimulated: Bool
    public let protocolUsed: String
    public let modelUsed: String
    public let reasoningEffort: String
    public let ttftMs: UInt64
    public let totalLatencyMs: UInt64
    public let outputChars: UInt64
    public let charsPerSec: Double
    public let translatedSubject: String
    public let translatedBody: String
    public let glossaryTotal: UInt32
    public let glossaryMatched: UInt32
    public let glossaryScorePct: UInt8
    public let matchedTerms: [String]
    public let missedTerms: [String]
    public let factsTotal: UInt32
    public let factsPreserved: UInt32
    public let factsScorePct: UInt8
    public let missingFacts: [String]
    public let overallScore: UInt8

    public init(
        ok: Bool,
        error: String? = nil,
        isDemoSimulated: Bool = false,
        protocolUsed: String,
        modelUsed: String,
        reasoningEffort: String,
        ttftMs: UInt64,
        totalLatencyMs: UInt64,
        outputChars: UInt64,
        charsPerSec: Double,
        translatedSubject: String,
        translatedBody: String,
        glossaryTotal: UInt32,
        glossaryMatched: UInt32,
        glossaryScorePct: UInt8,
        matchedTerms: [String],
        missedTerms: [String],
        factsTotal: UInt32,
        factsPreserved: UInt32,
        factsScorePct: UInt8,
        missingFacts: [String],
        overallScore: UInt8
    ) {
        self.ok = ok
        self.error = error
        self.isDemoSimulated = isDemoSimulated
        self.protocolUsed = protocolUsed
        self.modelUsed = modelUsed
        self.reasoningEffort = reasoningEffort
        self.ttftMs = ttftMs
        self.totalLatencyMs = totalLatencyMs
        self.outputChars = outputChars
        self.charsPerSec = charsPerSec
        self.translatedSubject = translatedSubject
        self.translatedBody = translatedBody
        self.glossaryTotal = glossaryTotal
        self.glossaryMatched = glossaryMatched
        self.glossaryScorePct = glossaryScorePct
        self.matchedTerms = matchedTerms
        self.missedTerms = missedTerms
        self.factsTotal = factsTotal
        self.factsPreserved = factsPreserved
        self.factsScorePct = factsScorePct
        self.missingFacts = missingFacts
        self.overallScore = overallScore
    }
}

public enum AiBenchmarkWinner: String, Codable, Sendable, Equatable {
    case armA = "arm_a"
    case armB = "arm_b"
    case tie = "tie"
}

/// Side-by-side arbitration summary comparing Arm A vs Arm B.
public struct AiBenchmarkComparisonSummary: Codable, Sendable, Equatable {
    public let winner: AiBenchmarkWinner
    public let scoreDelta: Int
    public let ttftSavedMs: Int64
    public let fasterArm: AiBenchmarkWinner
    public let higherFidelityArm: AiBenchmarkWinner
    public let rationale: String

    public init(
        winner: AiBenchmarkWinner,
        scoreDelta: Int,
        ttftSavedMs: Int64,
        fasterArm: AiBenchmarkWinner,
        higherFidelityArm: AiBenchmarkWinner,
        rationale: String
    ) {
        self.winner = winner
        self.scoreDelta = scoreDelta
        self.ttftSavedMs = ttftSavedMs
        self.fasterArm = fasterArm
        self.higherFidelityArm = higherFidelityArm
        self.rationale = rationale
    }
}

/// Persisted lightweight KPI summary shown on the compact `Settings -> AI` card.
public struct AiBenchmarkLastRunSnapshot: Codable, Sendable, Equatable {
    public let timestampTs: Int64
    public let suiteId: String
    public let winner: AiBenchmarkWinner
    public let winnerProtocol: OpenAiProtocol
    public let winnerModel: String
    public let winnerReasoningEffort: ReasoningEffort
    public let winnerTtftMs: UInt64
    public let winnerTotalLatencyMs: UInt64
    public let winnerCharsPerSec: Double
    public let winnerGlossaryPct: UInt8
    public let winnerFactsPct: UInt8
    public let winnerOverallScore: UInt8
    public let runnerUpTtftMs: UInt64
    public let runnerUpOverallScore: UInt8
    public let isDemoSimulated: Bool

    public init(
        timestampTs: Int64,
        suiteId: String,
        winner: AiBenchmarkWinner,
        winnerProtocol: OpenAiProtocol,
        winnerModel: String,
        winnerReasoningEffort: ReasoningEffort,
        winnerTtftMs: UInt64,
        winnerTotalLatencyMs: UInt64,
        winnerCharsPerSec: Double,
        winnerGlossaryPct: UInt8,
        winnerFactsPct: UInt8,
        winnerOverallScore: UInt8,
        runnerUpTtftMs: UInt64,
        runnerUpOverallScore: UInt8,
        isDemoSimulated: Bool
    ) {
        self.timestampTs = timestampTs
        self.suiteId = suiteId
        self.winner = winner
        self.winnerProtocol = winnerProtocol
        self.winnerModel = winnerModel
        self.winnerReasoningEffort = winnerReasoningEffort
        self.winnerTtftMs = winnerTtftMs
        self.winnerTotalLatencyMs = winnerTotalLatencyMs
        self.winnerCharsPerSec = winnerCharsPerSec
        self.winnerGlossaryPct = winnerGlossaryPct
        self.winnerFactsPct = winnerFactsPct
        self.winnerOverallScore = winnerOverallScore
        self.runnerUpTtftMs = runnerUpTtftMs
        self.runnerUpOverallScore = runnerUpOverallScore
        self.isDemoSimulated = isDemoSimulated
    }
}

/// Lightweight local persistence for the latest benchmark summary.
/// Never touches `UserDefaults` when running in `--demo` mode.
public enum AiBenchmarkSnapshotStore: Sendable {
    private static let defaultsKey = "plume.ai.benchmark.last_snapshot.v1"

    public static func load(isDemo: Bool) -> AiBenchmarkLastRunSnapshot? {
        if isDemo {
            return AiBenchmarkLabEngine.demoSeededSnapshot()
        }
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else {
            return nil
        }
        return try? JSONDecoder().decode(AiBenchmarkLastRunSnapshot.self, from: data)
    }

    public static func save(_ snapshot: AiBenchmarkLastRunSnapshot, isDemo: Bool) {
        guard !isDemo else { return }
        if let encoded = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(encoded, forKey: defaultsKey)
        }
    }

    public static func clear(isDemo: Bool) {
        guard !isDemo else { return }
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
}
