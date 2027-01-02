import Foundation
import PlumeModels

/// Sensitivity classification for an outbound encrypted PDF attachment.
public enum PdfEncryptSensitivityTier: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case contractNda = "contract_nda"
    case financialTax = "financial_tax"
    case hrPayroll = "hr_payroll"
    case boardStrategy = "board_strategy"
    case generalConfidential = "general_confidential"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .contractNda: return "doc.text.magnifyingglass"
        case .financialTax: return "chart.bar.doc.horizontal.fill"
        case .hrPayroll: return "person.crop.rectangle.stack.fill"
        case .boardStrategy: return "building.2.crop.circle.fill"
        case .generalConfidential: return "lock.doc.fill"
        }
    }

    public var recommendedAllowPrinting: Bool {
        switch self {
        case .contractNda: return true
        case .financialTax: return true
        case .hrPayroll: return false
        case .boardStrategy: return false
        case .generalConfidential: return true
        }
    }

    public var recommendedAllowCopying: Bool {
        false
    }

    public var baselineRiskScore: Int {
        switch self {
        case .hrPayroll: return 88
        case .boardStrategy: return 84
        case .financialTax: return 80
        case .contractNda: return 74
        case .generalConfidential: return 62
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposePdfEncryptAiL10n.string("pdf_ai.tier.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> PdfEncryptSensitivityTier {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "contract_nda", "contract", "nda", "legal", "agreement":
            return .contractNda
        case "financial_tax", "financial", "tax", "finance", "invoice", "audit":
            return .financialTax
        case "hr_payroll", "hr", "payroll", "compensation", "salary", "offer":
            return .hrPayroll
        case "board_strategy", "board", "strategy", "ma", "m_and_a", "executive":
            return .boardStrategy
        case "general_confidential", "general", "confidential":
            return .generalConfidential
        default:
            return .generalConfidential
        }
    }
}

/// Out-of-band messaging channel for sharing the PDF passcode separately from the email.
public enum PdfEncryptHandoverChannel: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case sms
    case whatsapp
    case wechat
    case slack
    case signal

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .sms: return "message.fill"
        case .whatsapp: return "phone.bubble.left.fill"
        case .wechat: return "bubble.left.and.bubble.right.fill"
        case .slack: return "number.square.fill"
        case .signal: return "lock.bubble.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposePdfEncryptAiL10n.string("pdf_ai.channel.\(rawValue)", localeCode: localeCode)
    }

    public func expiryHint(localeCode: String) -> String {
        ComposePdfEncryptAiL10n.string("pdf_ai.channel.\(rawValue)_expiry", localeCode: localeCode)
    }
}

/// Tone register for the generated recipient cover-note.
public enum PdfEncryptCoverNoteRegister: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case executive
    case politeBusiness = "polite_business"
    case concise

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposePdfEncryptAiL10n.string("pdf_ai.register.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> PdfEncryptCoverNoteRegister {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "executive", "formal":
            return .executive
        case "concise", "brief", "short":
            return .concise
        default:
            return .politeBusiness
        }
    }
}

/// Target language for bilingual encrypted PDF cover-notes and out-of-band passcode handover messages.
public enum PdfEncryptTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case de = "de"
    case fr = "fr"
    case ko = "ko"
    case es = "es"

    public var id: String { rawValue }

    public var translationTarget: TranslationTargetLanguage {
        switch self {
        case .en: return .en
        case .zhHans: return .zhHans
        case .ja: return .ja
        case .de: return .de
        case .fr: return .fr
        case .ko: return .ko
        case .es: return .es
        }
    }

    public var nativeName: String {
        translationTarget.nativeName
    }

    public var aiLanguageCode: String {
        translationTarget.aiLanguageCode
    }

    public func localizedTitle(localeCode: String) -> String {
        nativeName
    }

    /// Picks a sensible initial target language from draft text or recipient hint,
    /// defaulting to cross-language counterparty output relative to the active UI locale.
    public static func recommended(
        subject: String,
        body: String,
        recipientHint: String?,
        uiLocale: String
    ) -> PdfEncryptTargetLanguage {
        let combined = [subject, body, recipientHint ?? ""]
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !combined.isEmpty {
            if combined.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) {
                return .ja
            }
            if combined.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) {
                return .ko
            }
            if let detected = detectComposeTargetLanguage(from: combined) {
                switch detected {
                case .zhHans: return .zhHans
                case .en: return .en
                case .ja: return .ja
                case .de: return .de
                case .fr: return .fr
                case .ko: return .ko
                case .es: return .es
                }
            }
        }
        return AppLanguage.from(code: uiLocale) == .zhHans ? .en : .zhHans
    }
}

/// Result of deterministic Zero-Leak verification on an email cover-note.
/// Never stores plaintext password material inside `flaggedFragments`.
public struct PdfEncryptZeroLeakCheck: Codable, Sendable, Equatable, Hashable {
    public let passed: Bool
    public let flaggedFragments: [String]
    public let sanitizedCoverNote: String

    public init(passed: Bool, flaggedFragments: [String], sanitizedCoverNote: String) {
        self.passed = passed
        self.flaggedFragments = flaggedFragments
        self.sanitizedCoverNote = sanitizedCoverNote
    }
}

/// Complete AI sensitivity audit, bilingual cover-note, and out-of-band handover template
/// for an encrypted PDF attachment.
public struct PdfEncryptAiHandoverReport: Codable, Sendable, Equatable, Hashable {
    public let attachmentId: UUID
    public let filename: String
    public let sensitivityTier: PdfEncryptSensitivityTier
    public let riskScore: Int
    public let riskSummary: String
    public let recommendedAllowPrinting: Bool
    public let recommendedAllowCopying: Bool
    public let policyRationale: String
    public let targetLanguage: PdfEncryptTargetLanguage
    public let register: PdfEncryptCoverNoteRegister
    public let channel: PdfEncryptHandoverChannel
    public let coverNoteTarget: String
    public let coverNoteBackTranslation: String
    public let handoverTargetTemplate: String
    public let handoverBackTranslation: String
    public let securityChecklist: [String]
    public let usedLiveAi: Bool
    public let glossaryTermsApplied: [String]
    public let zeroLeakCheck: PdfEncryptZeroLeakCheck

    public init(
        attachmentId: UUID,
        filename: String,
        sensitivityTier: PdfEncryptSensitivityTier,
        riskScore: Int,
        riskSummary: String,
        recommendedAllowPrinting: Bool,
        recommendedAllowCopying: Bool,
        policyRationale: String,
        targetLanguage: PdfEncryptTargetLanguage,
        register: PdfEncryptCoverNoteRegister,
        channel: PdfEncryptHandoverChannel,
        coverNoteTarget: String,
        coverNoteBackTranslation: String,
        handoverTargetTemplate: String,
        handoverBackTranslation: String,
        securityChecklist: [String],
        usedLiveAi: Bool,
        glossaryTermsApplied: [String],
        zeroLeakCheck: PdfEncryptZeroLeakCheck
    ) {
        self.attachmentId = attachmentId
        self.filename = filename
        self.sensitivityTier = sensitivityTier
        self.riskScore = min(100, max(0, riskScore))
        self.riskSummary = riskSummary
        self.recommendedAllowPrinting = recommendedAllowPrinting
        self.recommendedAllowCopying = recommendedAllowCopying
        self.policyRationale = policyRationale
        self.targetLanguage = targetLanguage
        self.register = register
        self.channel = channel
        self.coverNoteTarget = coverNoteTarget
        self.coverNoteBackTranslation = coverNoteBackTranslation
        self.handoverTargetTemplate = handoverTargetTemplate
        self.handoverBackTranslation = handoverBackTranslation
        self.securityChecklist = securityChecklist
        self.usedLiveAi = usedLiveAi
        self.glossaryTermsApplied = glossaryTermsApplied
        self.zeroLeakCheck = zeroLeakCheck
    }
}
