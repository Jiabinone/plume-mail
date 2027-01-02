import Foundation
import PlumeModels

/// Target reader audience for AI root-cause diagnosis in the Code & Log Inspector.
public enum CodeAiAudience: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case engineerRootCause = "engineer_root_cause"
    case leadTriage = "lead_triage"
    case bilingualClientUpdate = "bilingual_client_update"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .engineerRootCause: "code_ai.audience.engineer"
        case .leadTriage: "code_ai.audience.lead"
        case .bilingualClientUpdate: "code_ai.audience.client"
        }
    }

    public var systemImage: String {
        switch self {
        case .engineerRootCause: "wrench.and.screwdriver"
        case .leadTriage: "gauge.with.dots.needle.33percent"
        case .bilingualClientUpdate: "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CodeInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Severity level assigned to an inspected code, diff, or log payload.
public enum CodeAiSeverity: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case critical
    case high
    case medium
    case info

    public var l10nKey: String {
        "code_ai.severity.\(rawValue)"
    }

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        case .medium: "exclamationmark.circle.fill"
        case .info: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CodeInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Failure category classification for a code/log snippet.
public enum CodeAiCategory: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case runtimeException = "runtime_exception"
    case buildCi = "build_ci"
    case sqlSchema = "sql_schema"
    case apiPayload = "api_payload"
    case gitDiff = "git_diff"
    case configSecret = "config_secret"

    public var l10nKey: String {
        switch self {
        case .runtimeException: "code_ai.category.runtime_exception"
        case .buildCi: "code_ai.category.build_ci"
        case .sqlSchema: "code_ai.category.sql_schema"
        case .apiPayload: "code_ai.category.api_payload"
        case .gitDiff: "code_ai.category.git_diff"
        case .configSecret: "code_ai.category.config_secret"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CodeInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Operational intent when drafting a bilingual incident reply from the Code Inspector.
public enum CodeAiReplyIntent: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case acknowledgeEta = "acknowledge_eta"
    case requestReproLogs = "request_repro_logs"
    case rootCauseFixHandoff = "root_cause_fix_handoff"
    case escalateVendorInfra = "escalate_vendor_infra"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .acknowledgeEta: "code_ai.reply.intent.acknowledge_eta"
        case .requestReproLogs: "code_ai.reply.intent.request_repro"
        case .rootCauseFixHandoff: "code_ai.reply.intent.root_cause_handoff"
        case .escalateVendorInfra: "code_ai.reply.intent.escalate_vendor"
        }
    }

    public var systemImage: String {
        switch self {
        case .acknowledgeEta: "clock.badge.checkmark"
        case .requestReproLogs: "doc.text.magnifyingglass"
        case .rootCauseFixHandoff: "hammer.fill"
        case .escalateVendorInfra: "arrow.up.forward.app"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CodeInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// Tone preset for incident replies.
public enum CodeAiReplyTone: String, CaseIterable, Codable, Equatable, Hashable, Identifiable, Sendable {
    case concise
    case collaborative
    case formal

    public var id: String { rawValue }

    public var l10nKey: String {
        "code_ai.reply.tone.\(rawValue)"
    }

    public func localizedTitle(localeCode: String) -> String {
        CodeInspectorAiL10n.string(l10nKey, localeCode: localeCode)
    }
}

/// A pinpointed 1-based line finding inside the active code/log block.
public struct CodeAiLineFinding: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let lineNumber: Int
    public let snippet: String
    public let whyItFails: String

    public init(
        id: String? = nil,
        lineNumber: Int,
        snippet: String,
        whyItFails: String
    ) {
        self.lineNumber = max(1, lineNumber)
        self.snippet = snippet
        self.whyItFails = whyItFails
        self.id = id ?? "line-\(max(1, lineNumber))-\(snippet.prefix(24))"
    }
}

/// A ranked remediation action with an optional copyable command or patch snippet.
public struct CodeAiFixStep: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let commandOrPatch: String?
    public let riskNote: String?

    public init(
        id: String? = nil,
        title: String,
        detail: String,
        commandOrPatch: String? = nil,
        riskNote: String? = nil
    ) {
        self.id = id ?? "fix-\(title.prefix(24))"
        self.title = title
        self.detail = detail
        self.commandOrPatch = commandOrPatch
        self.riskNote = riskNote
    }
}

/// A bilingual domain glossary pill explaining a technical term or error token.
public struct CodeAiGlossaryPill: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let term: String
    public let localizedMeaning: String

    public init(
        id: String? = nil,
        term: String,
        localizedMeaning: String
    ) {
        self.id = id ?? "glossary-\(term)"
        self.term = term
        self.localizedMeaning = localizedMeaning
    }
}

/// Structured bilingual root-cause diagnosis report for an `ExtractedCodeBlock`.
public struct CodeAiDiagnosisReport: Codable, Equatable, Hashable, Sendable {
    public let severity: CodeAiSeverity
    public let category: CodeAiCategory
    public let headline: String
    public let rootCauseSummary: String
    public let bilingualCounterpartSummary: String?
    public let bilingualCounterpartLanguageCode: String?
    public let lineFindings: [CodeAiLineFinding]
    public let fixSteps: [CodeAiFixStep]
    public let secretWarnings: [String]
    public let glossaryPills: [CodeAiGlossaryPill]
    public let targetLanguage: TranslationTargetLanguage
    public let audience: CodeAiAudience
    public var isFromCache: Bool
    public let isDemoFallback: Bool
    public let isHeuristicFallback: Bool
    public let generatedAtTs: Int64

    public init(
        severity: CodeAiSeverity,
        category: CodeAiCategory,
        headline: String,
        rootCauseSummary: String,
        bilingualCounterpartSummary: String? = nil,
        bilingualCounterpartLanguageCode: String? = nil,
        lineFindings: [CodeAiLineFinding] = [],
        fixSteps: [CodeAiFixStep] = [],
        secretWarnings: [String] = [],
        glossaryPills: [CodeAiGlossaryPill] = [],
        targetLanguage: TranslationTargetLanguage,
        audience: CodeAiAudience,
        isFromCache: Bool = false,
        isDemoFallback: Bool = false,
        isHeuristicFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.severity = severity
        self.category = category
        self.headline = headline
        self.rootCauseSummary = rootCauseSummary
        self.bilingualCounterpartSummary = bilingualCounterpartSummary
        self.bilingualCounterpartLanguageCode = bilingualCounterpartLanguageCode
        self.lineFindings = lineFindings
        self.fixSteps = fixSteps
        self.secretWarnings = secretWarnings
        self.glossaryPills = glossaryPills
        self.targetLanguage = targetLanguage
        self.audience = audience
        self.isFromCache = isFromCache
        self.isDemoFallback = isDemoFallback
        self.isHeuristicFallback = isHeuristicFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Deterministic verification confirming technical identifiers from the code block
/// appear verbatim in a drafted incident reply.
public struct CodeAiTechnicalFactCheck: Codable, Equatable, Hashable, Sendable {
    public let expectedTokens: [String]
    public let matchedTokens: [String]
    public let missingTokens: [String]

    public var isAllPreserved: Bool {
        missingTokens.isEmpty
    }

    public init(
        expectedTokens: [String],
        matchedTokens: [String],
        missingTokens: [String]
    ) {
        self.expectedTokens = expectedTokens
        self.matchedTokens = matchedTokens
        self.missingTokens = missingTokens
    }
}

/// Localized incident reply draft plus mother-tongue back-translation and technical fact check.
public struct CodeAiReplyDraft: Codable, Equatable, Hashable, Sendable {
    public let intent: CodeAiReplyIntent
    public let tone: CodeAiReplyTone
    public let targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslation: String
    public let bilingualAppendix: String
    public var factCheck: CodeAiTechnicalFactCheck
    public let isDemoFallback: Bool

    public init(
        intent: CodeAiReplyIntent,
        tone: CodeAiReplyTone = .concise,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslation: String,
        bilingualAppendix: String,
        factCheck: CodeAiTechnicalFactCheck,
        isDemoFallback: Bool = false
    ) {
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.bilingualAppendix = bilingualAppendix
        self.factCheck = factCheck
        self.isDemoFallback = isDemoFallback
    }
}

/// Versioned SQLite KV cache envelope for AI diagnosis reports (7-day TTL).
public struct CodeAiCacheEnvelope: Codable, Equatable, Sendable {
    public static let currentVersion: Int = 1
    public static let ttlSeconds: Int64 = 7 * 86_400

    public let version: Int
    public let cachedAtTs: Int64
    public let report: CodeAiDiagnosisReport

    public init(
        version: Int = CodeAiCacheEnvelope.currentVersion,
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        report: CodeAiDiagnosisReport
    ) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.report = report
    }

    public func isValid(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        version == Self.currentVersion && (nowTs - cachedAtTs) <= Self.ttlSeconds
    }
}
