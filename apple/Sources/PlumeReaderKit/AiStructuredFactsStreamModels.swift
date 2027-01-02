import Foundation

/// Incremental fact-detection progress extracted from an in-flight streaming JSON response.
public struct AiStructuredFactsStreamProgress: Sendable, Equatable {
    public var commitmentsCount: Int
    public var deadlinesCount: Int
    public var amountsCount: Int
    public var clausesCount: Int
    public var trackingCount: Int
    public var partialExecutiveBrief: String
    public var receivedChars: Int

    public static let empty = AiStructuredFactsStreamProgress()

    public init(
        commitmentsCount: Int = 0,
        deadlinesCount: Int = 0,
        amountsCount: Int = 0,
        clausesCount: Int = 0,
        trackingCount: Int = 0,
        partialExecutiveBrief: String = "",
        receivedChars: Int = 0
    ) {
        self.commitmentsCount = commitmentsCount
        self.deadlinesCount = deadlinesCount
        self.amountsCount = amountsCount
        self.clausesCount = clausesCount
        self.trackingCount = trackingCount
        self.partialExecutiveBrief = partialExecutiveBrief
        self.receivedChars = receivedChars
    }

    public var totalDetectedCount: Int {
        commitmentsCount + deadlinesCount + amountsCount + clausesCount + trackingCount
    }
}

/// Live Responses API / streaming telemetry for structured fact extraction.
public struct AiStructuredFactsStreamTelemetry: Sendable, Equatable {
    public var ttftMs: Int?
    public var elapsedMs: Int
    public var charsPerSecond: Double
    public var glossaryInjectedCount: Int
    public var isDemo: Bool

    public static let zero = AiStructuredFactsStreamTelemetry()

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

/// Per-message live streaming state, reasoning trace, incremental counters, and telemetry.
public struct AiStructuredFactsLiveState: Sendable, Equatable {
    public var isStreaming: Bool
    public var isReasoningActive: Bool
    public var reasoningText: String
    public var progress: AiStructuredFactsStreamProgress
    public var telemetry: AiStructuredFactsStreamTelemetry
    public var wasCanceled: Bool

    public init(
        isStreaming: Bool = false,
        isReasoningActive: Bool = false,
        reasoningText: String = "",
        progress: AiStructuredFactsStreamProgress = .empty,
        telemetry: AiStructuredFactsStreamTelemetry = .zero,
        wasCanceled: Bool = false
    ) {
        self.isStreaming = isStreaming
        self.isReasoningActive = isReasoningActive
        self.reasoningText = reasoningText
        self.progress = progress
        self.telemetry = telemetry
        self.wasCanceled = wasCanceled
    }

    public var hasVisibleTraceOrTelemetry: Bool {
        isStreaming
            || wasCanceled
            || !reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || telemetry.ttftMs != nil
            || telemetry.elapsedMs > 0
            || telemetry.glossaryInjectedCount > 0
    }
}

/// Ready-to-compose bilingual or localized fact-confirmation email draft.
public struct AiStructuredFactsReplyDraft: Sendable, Equatable {
    public var to: String
    public var subject: String
    public var body: String

    public init(to: String, subject: String, body: String) {
        self.to = to
        self.subject = subject
        self.body = body
    }
}
