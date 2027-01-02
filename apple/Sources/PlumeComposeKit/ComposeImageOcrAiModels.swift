import Foundation
import PlumeModels

/// Visual privacy clearance verdict for text extracted from an outgoing image attachment.
public enum ComposeImageLeakSeverity: String, Codable, Sendable, Comparable, CaseIterable, Identifiable, Hashable {
    case safe
    case caution
    case highRisk = "high_risk"

    public var id: String { rawValue }

    private var rank: Int {
        switch self {
        case .safe: return 0
        case .caution: return 1
        case .highRisk: return 2
        }
    }

    public static func < (lhs: ComposeImageLeakSeverity, rhs: ComposeImageLeakSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public var sfSymbol: String {
        switch self {
        case .safe: return "checkmark.shield.fill"
        case .caution: return "exclamationmark.triangle.fill"
        case .highRisk: return "xmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeImageOcrAiL10n.string("ocr_ai.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ComposeImageLeakSeverity {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "high_risk", "highrisk", "high", "danger", "critical", "blocked":
            return .highRisk
        case "caution", "warning", "medium", "warn", "review":
            return .caution
        case "safe", "clean", "clear", "low", "ok", "pass":
            return .safe
        default:
            return .caution
        }
    }
}

/// Leak category detected inside screenshot/image pixels via on-device Vision OCR + AI audit.
public enum ComposeImageLeakCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case credential
    case pii
    case financial
    case internalUrl = "internal_url"
    case confidential
    case other

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .credential: return "key.fill"
        case .pii: return "person.text.rectangle.fill"
        case .financial: return "dollarsign.circle.fill"
        case .internalUrl: return "network.badge.shield.half.filled"
        case .confidential: return "lock.doc.fill"
        case .other: return "eye.trianglebadge.exclamationmark"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeImageOcrAiL10n.string("ocr_ai.category.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ComposeImageLeakCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "credential", "credentials", "secret", "token", "api_key", "password", "key":
            return .credential
        case "pii", "personal", "identity", "email", "phone", "id":
            return .pii
        case "financial", "finance", "revenue", "billing", "invoice", "payment", "iban", "card":
            return .financial
        case "internal_url", "internalurl", "url", "staging", "localhost", "endpoint":
            return .internalUrl
        case "confidential", "nda", "internal", "restricted":
            return .confidential
        default:
            return .other
        }
    }
}

/// Target language choice for screenshot OCR translation and Safe-Send cover note generation.
public enum ComposeImageOcrTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto = "auto"
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"

    public var id: String { rawValue }

    public var translationTarget: TranslationTargetLanguage? {
        switch self {
        case .auto: return nil
        case .zhHans: return .zhHans
        case .en: return .en
        case .ja: return .ja
        case .ko: return .ko
        case .de: return .de
        case .fr: return .fr
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        if let target = translationTarget {
            return target.nativeName
        }
        return ComposeImageOcrAiL10n.string("ocr_ai.lang.auto", localeCode: localeCode)
    }

    public func resolvedTarget(
        detectedLanguages: [String],
        composeSubject: String,
        composeBody: String,
        uiLocale: String
    ) -> TranslationTargetLanguage {
        if let translationTarget {
            return translationTarget
        }
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: uiLocale) == .zhHans ? .zhHans : .en
        let hasForeignInOcr = detectedLanguages.contains { code in
            let norm = TranslationTargetLanguage.from(code: code)
            return norm != uiLang
        }
        if hasForeignInOcr {
            return uiLang
        }
        let combinedDraft = "\(composeSubject)\n\(composeBody)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !combinedDraft.isEmpty, let draftLang = detectComposeTargetLanguage(from: combinedDraft) {
            return draftLang == .zhHans ? .en : draftLang
        }
        return uiLang == .zhHans ? .en : .zhHans
    }
}

/// Single reading-order OCR text line extracted locally via Apple Vision.
public struct ComposeImageOcrLine: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let index: Int
    public let text: String
    public let confidence: Float
    public let detectedLanguageTag: String
    public var translatedText: String?
    public var flaggedCategory: ComposeImageLeakCategory?

    public init(
        id: String? = nil,
        index: Int,
        text: String,
        confidence: Float,
        detectedLanguageTag: String,
        translatedText: String? = nil,
        flaggedCategory: ComposeImageLeakCategory? = nil
    ) {
        self.id = id ?? "ocr-line-\(index)"
        self.index = index
        self.text = text
        self.confidence = confidence
        self.detectedLanguageTag = detectedLanguageTag
        self.translatedText = translatedText
        self.flaggedCategory = flaggedCategory
    }
}

/// Single visual leak finding inside an image attachment (with secret tails masked).
public struct ComposeImageVisualLeakFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let category: ComposeImageLeakCategory
    public let severity: ComposeImageLeakSeverity
    public let matchedSnippet: String
    public let lineIndex: Int?
    public let explanation: String
    public let redactionAction: String

    public init(
        id: String? = nil,
        category: ComposeImageLeakCategory,
        severity: ComposeImageLeakSeverity,
        matchedSnippet: String,
        lineIndex: Int? = nil,
        explanation: String,
        redactionAction: String
    ) {
        self.id = id ?? "\(category.rawValue)-\(lineIndex ?? -1)-\(matchedSnippet)"
        self.category = category
        self.severity = severity
        self.matchedSnippet = matchedSnippet
        self.lineIndex = lineIndex
        self.explanation = explanation
        self.redactionAction = redactionAction
    }
}

/// Output of on-device Vision OCR extraction + deterministic secret/PII pre-scan for one image attachment.
public struct ComposeImageOcrScanResult: Codable, Sendable, Equatable {
    public let attachmentId: UUID
    public let filename: String
    public let lines: [ComposeImageOcrLine]
    public let detectedLanguages: [String]
    public let localFindings: [ComposeImageVisualLeakFinding]
    public let scannedAt: Date
    public let isDemoFixture: Bool

    public init(
        attachmentId: UUID,
        filename: String,
        lines: [ComposeImageOcrLine],
        detectedLanguages: [String],
        localFindings: [ComposeImageVisualLeakFinding],
        scannedAt: Date = Date(),
        isDemoFixture: Bool = false
    ) {
        self.attachmentId = attachmentId
        self.filename = filename
        self.lines = lines
        self.detectedLanguages = detectedLanguages
        self.localFindings = localFindings
        self.scannedAt = scannedAt
        self.isDemoFixture = isDemoFixture
    }

    public var highestSeverity: ComposeImageLeakSeverity {
        localFindings.map(\.severity).max() ?? .safe
    }

    public var hasForeignLanguageLines: Bool {
        detectedLanguages.count > 1 || detectedLanguages.contains { code in
            let lower = code.lowercased()
            return lower == "ja" || lower == "ko" || lower == "de" || lower == "fr" || lower == "es"
        }
    }
}

/// AI (or deterministic offline fallback) visual clearance audit report and Safe-Send cover note.
public struct ComposeImageOcrAuditReport: Codable, Sendable, Equatable {
    public let attachmentId: UUID
    public let filename: String
    public let verdict: ComposeImageLeakSeverity
    public let executiveSummary: String
    public let findings: [ComposeImageVisualLeakFinding]
    public let redactionChecklist: [String]
    public let safeCoverNoteSubjectHint: String
    public let safeCoverNoteBody: String
    public let safeCoverNoteBackTranslation: String
    public let targetLanguage: ComposeImageOcrTargetLanguage
    public let isAiGenerated: Bool

    public init(
        attachmentId: UUID,
        filename: String,
        verdict: ComposeImageLeakSeverity,
        executiveSummary: String,
        findings: [ComposeImageVisualLeakFinding],
        redactionChecklist: [String],
        safeCoverNoteSubjectHint: String,
        safeCoverNoteBody: String,
        safeCoverNoteBackTranslation: String,
        targetLanguage: ComposeImageOcrTargetLanguage,
        isAiGenerated: Bool
    ) {
        self.attachmentId = attachmentId
        self.filename = filename
        self.verdict = verdict
        self.executiveSummary = executiveSummary
        self.findings = findings
        self.redactionChecklist = redactionChecklist
        self.safeCoverNoteSubjectHint = safeCoverNoteSubjectHint
        self.safeCoverNoteBody = safeCoverNoteBody
        self.safeCoverNoteBackTranslation = safeCoverNoteBackTranslation
        self.targetLanguage = targetLanguage
        self.isAiGenerated = isAiGenerated
    }
}
