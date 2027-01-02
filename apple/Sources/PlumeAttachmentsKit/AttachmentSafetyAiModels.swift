import Foundation
import PlumeModels

/// Semantic color category for a forensic safety verdict, mapped to `PlumePalette` by UI layers.
public enum AttachmentSafetyVerdictTone: String, Codable, Sendable, Equatable {
    case success
    case primary
    case warning
    case danger
}

/// Overall AI forensic verdict combining offline `AttachmentSafetyAnalyzer` signals
/// with sender, subject, MIME, and extracted-content context.
public enum AttachmentForensicVerdict: String, Codable, Sendable, CaseIterable, Identifiable {
    case verifiedClean = "verified_clean"
    case likelyFalsePositive = "likely_false_positive"
    case verifyOutOfBand = "verify_out_of_band"
    case likelyMaliciousLure = "likely_malicious_lure"

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .verifiedClean: "checkmark.seal.fill"
        case .likelyFalsePositive: "checkmark.shield.fill"
        case .verifyOutOfBand: "exclamationmark.triangle.fill"
        case .likelyMaliciousLure: "xmark.shield.fill"
        }
    }

    public var semanticTone: AttachmentSafetyVerdictTone {
        switch self {
        case .verifiedClean: .success
        case .likelyFalsePositive: .primary
        case .verifyOutOfBand: .warning
        case .likelyMaliciousLure: .danger
        }
    }

    public var l10nKey: String {
        "safety_ai.verdict.\(rawValue)"
    }

    public static func from(raw: String?) -> AttachmentForensicVerdict? {
        guard let normalized = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_") else {
            return nil
        }
        return AttachmentForensicVerdict(rawValue: normalized)
    }
}

/// Communication register for the cross-language sender verification draft.
public enum AttachmentVerificationTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case politePartner = "polite_partner"
    case firmSecurity = "firm_security"

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .politePartner: "hand.wave.fill"
        case .firmSecurity: "shield.lefthalf.filled"
        }
    }

    public var l10nKey: String {
        "safety_ai.tone.\(rawValue)"
    }

    public var descriptionL10nKey: String {
        "safety_ai.tone.\(rawValue).desc"
    }
}

/// Tabs inside the 720×580 Bilingual Forensics & Cross-Language Sender Verification Studio.
public enum AttachmentSafetyAiStudioTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case forensics
    case verification
    case escalation

    public var id: String { rawValue }

    public var sfSymbolName: String {
        switch self {
        case .forensics: "shield.lefthalf.filled"
        case .verification: "character.book.closed"
        case .escalation: "exclamationmark.bubble.fill"
        }
    }

    public var l10nKey: String {
        "safety_ai.tab.\(rawValue)"
    }
}

/// Actionable macOS safe-handling step tailored to the attachment's risk profile.
public struct AttachmentSafeHandlingStep: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let detail: String
    public let isRecommended: Bool

    public init(
        id: String,
        title: String,
        detail: String,
        isRecommended: Bool
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.isRecommended = isRecommended
    }
}

/// Cross-language verification reply draft paired with a native back-translation sanity check.
public struct AttachmentSafetyAiDraft: Codable, Sendable, Equatable {
    public var subject: String
    public var targetBody: String
    public var backTranslation: String
    public var targetLanguage: TranslationTargetLanguage

    public init(
        subject: String,
        targetBody: String,
        backTranslation: String,
        targetLanguage: TranslationTargetLanguage
    ) {
        self.subject = subject
        self.targetBody = targetBody
        self.backTranslation = backTranslation
        self.targetLanguage = targetLanguage
    }
}

/// Complete bilingual AI forensic report, macOS handling checklist, sender verification draft,
/// and IT SecOps escalation package.
public struct AttachmentSafetyAiReport: Codable, Sendable, Equatable {
    public let verdict: AttachmentForensicVerdict
    public let confidenceScore: Int
    public let plainLanguageSummary: String
    public let attackVectorBreakdown: [String]
    public let safeHandlingChecklist: [AttachmentSafeHandlingStep]
    public var senderVerificationDraft: AttachmentSafetyAiDraft
    public var itEscalationSubject: String
    public var itEscalationBody: String
    public let usedLiveAi: Bool
    public let generatedAt: Date

    public init(
        verdict: AttachmentForensicVerdict,
        confidenceScore: Int,
        plainLanguageSummary: String,
        attackVectorBreakdown: [String],
        safeHandlingChecklist: [AttachmentSafeHandlingStep],
        senderVerificationDraft: AttachmentSafetyAiDraft,
        itEscalationSubject: String,
        itEscalationBody: String,
        usedLiveAi: Bool,
        generatedAt: Date = Date()
    ) {
        self.verdict = verdict
        self.confidenceScore = min(100, max(0, confidenceScore))
        self.plainLanguageSummary = plainLanguageSummary
        self.attackVectorBreakdown = attackVectorBreakdown
        self.safeHandlingChecklist = safeHandlingChecklist
        self.senderVerificationDraft = senderVerificationDraft
        self.itEscalationSubject = itEscalationSubject
        self.itEscalationBody = itEscalationBody
        self.usedLiveAi = usedLiveAi
        self.generatedAt = generatedAt
    }
}

/// Input bundle fed into `AttachmentSafetyAiEngine`.
public struct AttachmentSafetyAiInput: Sendable, Equatable {
    public let item: IndexedAttachmentItem
    public let safetyReport: AttachmentSafetyReport
    public let extractedTextPreview: String?
    public let targetLanguage: TranslationTargetLanguage
    public let verificationTone: AttachmentVerificationTone

    public init(
        item: IndexedAttachmentItem,
        safetyReport: AttachmentSafetyReport,
        extractedTextPreview: String? = nil,
        targetLanguage: TranslationTargetLanguage = .en,
        verificationTone: AttachmentVerificationTone = .politePartner
    ) {
        self.item = item
        self.safetyReport = safetyReport
        self.extractedTextPreview = extractedTextPreview
        self.targetLanguage = targetLanguage
        self.verificationTone = verificationTone
    }
}

/// Sheet launch descriptor for presenting `AttachmentSafetyAiStudioSheetView`.
public struct AttachmentSafetyAiLaunchTarget: Identifiable, Sendable, Equatable {
    public var id: String { "\(item.id)::\(initialTab.rawValue)" }
    public let item: IndexedAttachmentItem
    public let safetyReport: AttachmentSafetyReport
    public let initialTab: AttachmentSafetyAiStudioTab

    public init(
        item: IndexedAttachmentItem,
        safetyReport: AttachmentSafetyReport,
        initialTab: AttachmentSafetyAiStudioTab = .forensics
    ) {
        self.item = item
        self.safetyReport = safetyReport
        self.initialTab = initialTab
    }
}
