import Foundation
import PlumeModels

/// Active streaming phase for a Compose Cross-Language Verify session.
public enum ComposeStreamingPhase: String, Codable, Sendable, Equatable {
    case idle
    case streamingForward
    case streamingBackTranslation
}

/// Live telemetry counters surfaced in the Compose Cross-Language Verify Studio.
public struct ComposeStreamingTelemetry: Sendable, Equatable {
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var glossaryInjectedCount: Int
    public var isDemo: Bool

    public static let empty = ComposeStreamingTelemetry()

    public var hasMetrics: Bool {
        ttftMs != nil || elapsedMs > 0 || glossaryInjectedCount > 0
    }

    public init(
        ttftMs: Int? = nil,
        elapsedMs: Int = 0,
        charsPerSecond: Double = 0,
        glossaryInjectedCount: Int = 0,
        isDemo: Bool = false
    ) {
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isDemo = isDemo
    }
}

/// Audit status for a matched SQLite / local glossary rule against the translated output.
public enum ComposeGlossaryComplianceStatus: String, Codable, Sendable, Equatable {
    case honored
    case drifted
    case lockedUntranslated
}

/// Individual glossary term audit result shown in the Compose Verify Studio.
public struct ComposeGlossaryComplianceItem: Identifiable, Sendable, Equatable {
    public var id: String
    public var sourceTerm: String
    public var expectedTarget: String
    public var status: ComposeGlossaryComplianceStatus

    public init(
        id: String? = nil,
        sourceTerm: String,
        expectedTarget: String,
        status: ComposeGlossaryComplianceStatus
    ) {
        self.id = id ?? "\(sourceTerm.lowercased())|\(expectedTarget.lowercased())"
        self.sourceTerm = sourceTerm
        self.expectedTarget = expectedTarget
        self.status = status
    }
}

/// Fidelity & fact-guard verdict computed after blind back-translation finishes.
public enum ComposeBackTranslationVerdict: String, Codable, Sendable, Equatable {
    case exact
    case minorNuance
    case riskyDrift
}

/// Per-session live snapshot managed by `ComposeStreamingTranslationController`.
public struct ComposeStreamingSessionSnapshot: Sendable, Equatable {
    public var phase: ComposeStreamingPhase
    public var liveTranslatedSubject: String?
    public var liveTranslatedBody: String
    public var forwardReasoning: String
    public var liveBackTranslatedSubject: String?
    public var liveBackTranslatedBody: String
    public var backReasoning: String
    public var telemetry: ComposeStreamingTelemetry
    public var glossaryCompliance: [ComposeGlossaryComplianceItem]
    public var backVerdict: ComposeBackTranslationVerdict?
    public var isReasoningActive: Bool
    public var wasCanceled: Bool
    public var glossarySaveFeedback: String?

    public static let empty = ComposeStreamingSessionSnapshot()

    public var isActive: Bool {
        phase != .idle
    }

    public var hasDriftedGlossaryTerms: Bool {
        glossaryCompliance.contains { $0.status == .drifted }
    }

    public var honoredGlossaryCount: Int {
        glossaryCompliance.filter { $0.status != .drifted }.count
    }

    public var driftedGlossaryCount: Int {
        glossaryCompliance.filter { $0.status == .drifted }.count
    }

    public init(
        phase: ComposeStreamingPhase = .idle,
        liveTranslatedSubject: String? = nil,
        liveTranslatedBody: String = "",
        forwardReasoning: String = "",
        liveBackTranslatedSubject: String? = nil,
        liveBackTranslatedBody: String = "",
        backReasoning: String = "",
        telemetry: ComposeStreamingTelemetry = .empty,
        glossaryCompliance: [ComposeGlossaryComplianceItem] = [],
        backVerdict: ComposeBackTranslationVerdict? = nil,
        isReasoningActive: Bool = false,
        wasCanceled: Bool = false,
        glossarySaveFeedback: String? = nil
    ) {
        self.phase = phase
        self.liveTranslatedSubject = liveTranslatedSubject
        self.liveTranslatedBody = liveTranslatedBody
        self.forwardReasoning = forwardReasoning
        self.liveBackTranslatedSubject = liveBackTranslatedSubject
        self.liveBackTranslatedBody = liveBackTranslatedBody
        self.backReasoning = backReasoning
        self.telemetry = telemetry
        self.glossaryCompliance = glossaryCompliance
        self.backVerdict = backVerdict
        self.isReasoningActive = isReasoningActive
        self.wasCanceled = wasCanceled
        self.glossarySaveFeedback = glossarySaveFeedback
    }
}
