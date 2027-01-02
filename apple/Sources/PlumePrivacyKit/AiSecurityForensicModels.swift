import Foundation
import PlumeModels

/// Overall AI forensic verdict for an inspected email.
public enum AiForensicVerdict: String, Codable, Sendable, CaseIterable, Hashable {
    case safe
    case caution
    case likelyPhishing = "likely_phishing"
    case highRiskBec = "high_risk_bec"

    public static func parse(_ raw: String?) -> AiForensicVerdict {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "safe", "clean", "verified", "benign":
            return .safe
        case "caution", "suspicious", "warning", "moderate":
            return .caution
        case "likely_phishing", "likelyphishing", "phishing", "credential_phishing", "high_risk_phishing":
            return .likelyPhishing
        case "high_risk_bec", "highriskbec", "bec", "wire_fraud", "invoice_fraud", "high_risk":
            return .highRiskBec
        default:
            if normalized.contains("bec") || normalized.contains("wire") || normalized.contains("invoice") {
                return .highRiskBec
            }
            if normalized.contains("phish") {
                return .likelyPhishing
            }
            if normalized.contains("caution") || normalized.contains("warn") || normalized.contains("suspicious") {
                return .caution
            }
            if normalized.contains("safe") || normalized.contains("clean") {
                return .safe
            }
            return .caution
        }
    }

    public var symbolName: String {
        switch self {
        case .safe:
            return "checkmark.shield.fill"
        case .caution:
            return "shield.lefthalf.filled"
        case .likelyPhishing:
            return "exclamationmark.shield.fill"
        case .highRiskBec:
            return "xmark.shield.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiSecurityForensicL10n.string("ai_sec.verdict.\(rawValue)", localeCode: localeCode)
    }
}

/// Social engineering or technical deception tactic detected inside the email.
public enum AiSocialEngineeringTactic: String, Codable, Sendable, CaseIterable, Hashable {
    case authorityImpersonation = "authority_impersonation"
    case artificialUrgency = "artificial_urgency"
    case linkSpoofing = "link_spoofing"
    case paymentRedirect = "payment_redirect"
    case credentialHarvest = "credential_harvest"
    case attachmentLure = "attachment_lure"
    case domainLookalike = "domain_lookalike"

    public static func parse(_ raw: String?) -> AiSocialEngineeringTactic {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        switch normalized {
        case "authority_impersonation", "authorityimpersonation", "impersonation", "brand_spoof":
            return .authorityImpersonation
        case "artificial_urgency", "artificialurgency", "urgency", "fear_urgency":
            return .artificialUrgency
        case "link_spoofing", "linkspoofing", "mismatched_link", "url_spoofing":
            return .linkSpoofing
        case "payment_redirect", "paymentredirect", "bank_redirect", "wire_change", "invoice_fraud":
            return .paymentRedirect
        case "credential_harvest", "credentialharvest", "login_lure", "account_verification":
            return .credentialHarvest
        case "attachment_lure", "attachmentlure", "malicious_attachment":
            return .attachmentLure
        case "domain_lookalike", "domainlookalike", "punycode", "homograph", "typosquatting":
            return .domainLookalike
        default:
            if normalized.contains("pay") || normalized.contains("bank") || normalized.contains("wire") || normalized.contains("invoice") {
                return .paymentRedirect
            }
            if normalized.contains("link") || normalized.contains("url") || normalized.contains("href") {
                return .linkSpoofing
            }
            if normalized.contains("domain") || normalized.contains("puny") || normalized.contains("lookalike") || normalized.contains("homograph") {
                return .domainLookalike
            }
            if normalized.contains("attach") || normalized.contains("file") || normalized.contains("pdf") {
                return .attachmentLure
            }
            if normalized.contains("urgen") || normalized.contains("time") || normalized.contains("suspend") {
                return .artificialUrgency
            }
            if normalized.contains("cred") || normalized.contains("password") || normalized.contains("login") || normalized.contains("verify") {
                return .credentialHarvest
            }
            return .authorityImpersonation
        }
    }

    public var symbolName: String {
        switch self {
        case .authorityImpersonation:
            return "person.badge.shield.checkmark"
        case .artificialUrgency:
            return "clock.badge.exclamationmark"
        case .linkSpoofing:
            return "link.badge.plus"
        case .paymentRedirect:
            return "creditcard.trianglebadge.exclamationmark"
        case .credentialHarvest:
            return "key.horizontal"
        case .attachmentLure:
            return "doc.badge.ellipsis"
        case .domainLookalike:
            return "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiSecurityForensicL10n.string("ai_sec.tactic.\(rawValue)", localeCode: localeCode)
    }
}

/// A verbatim foreign/suspicious excerpt paired with its UI-locale translation and forensic explanation.
public struct AiForensicEvidenceQuote: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var tactic: AiSocialEngineeringTactic
    public var originalQuote: String
    public var translatedQuote: String
    public var explanation: String

    enum CodingKeys: String, CodingKey {
        case id, tactic, explanation
        case originalQuote = "original_quote"
        case translatedQuote = "translated_quote"
    }

    public init(
        id: String = UUID().uuidString,
        tactic: AiSocialEngineeringTactic,
        originalQuote: String,
        translatedQuote: String,
        explanation: String
    ) {
        self.id = id
        self.tactic = tactic
        self.originalQuote = originalQuote
        self.translatedQuote = translatedQuote
        self.explanation = explanation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.tactic = try c.decodeIfPresent(AiSocialEngineeringTactic.self, forKey: .tactic) ?? .authorityImpersonation
        self.originalQuote = try c.decodeIfPresent(String.self, forKey: .originalQuote) ?? ""
        self.translatedQuote = try c.decodeIfPresent(String.self, forKey: .translatedQuote) ?? ""
        self.explanation = try c.decodeIfPresent(String.self, forKey: .explanation) ?? ""
    }
}

/// Plain-language translation of a technical email security/header signal.
public struct AiTechnicalSignalExplanation: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var signalLabel: String
    public var severity: SecurityRiskLevel
    public var plainExplanation: String

    enum CodingKeys: String, CodingKey {
        case id, severity
        case signalLabel = "signal_label"
        case plainExplanation = "plain_explanation"
    }

    public init(
        id: String = UUID().uuidString,
        signalLabel: String,
        severity: SecurityRiskLevel,
        plainExplanation: String
    ) {
        self.id = id
        self.signalLabel = signalLabel
        self.severity = severity
        self.plainExplanation = plainExplanation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.signalLabel = try c.decodeIfPresent(String.self, forKey: .signalLabel) ?? ""
        self.severity = try c.decodeIfPresent(SecurityRiskLevel.self, forKey: .severity) ?? .caution
        self.plainExplanation = try c.decodeIfPresent(String.self, forKey: .plainExplanation) ?? ""
    }
}

/// Full structured forensic report displayed in `AiSecurityForensicSheetView`.
public struct AiSecurityForensicReport: Codable, Sendable, Hashable {
    public var verdict: AiForensicVerdict
    public var riskScore: Int
    public var headline: String
    public var executiveSummary: String
    public var detectedLanguage: String
    public var evidenceQuotes: [AiForensicEvidenceQuote]
    public var technicalExplanations: [AiTechnicalSignalExplanation]
    public var verificationChecklist: [String]
    public var outOfBandScript: String
    public var generatedAtTs: Int64
    public var fromCache: Bool
    public var isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case verdict, headline
        case riskScore = "risk_score"
        case executiveSummary = "executive_summary"
        case detectedLanguage = "detected_language"
        case evidenceQuotes = "evidence_quotes"
        case technicalExplanations = "technical_explanations"
        case verificationChecklist = "verification_checklist"
        case outOfBandScript = "out_of_band_script"
        case generatedAtTs = "generated_at_ts"
        case fromCache = "from_cache"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        verdict: AiForensicVerdict,
        riskScore: Int,
        headline: String,
        executiveSummary: String,
        detectedLanguage: String,
        evidenceQuotes: [AiForensicEvidenceQuote],
        technicalExplanations: [AiTechnicalSignalExplanation],
        verificationChecklist: [String],
        outOfBandScript: String,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.verdict = verdict
        self.riskScore = min(100, max(0, riskScore))
        self.headline = headline
        self.executiveSummary = executiveSummary
        self.detectedLanguage = detectedLanguage
        self.evidenceQuotes = evidenceQuotes
        self.technicalExplanations = technicalExplanations
        self.verificationChecklist = verificationChecklist
        self.outOfBandScript = outOfBandScript
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.verdict = try c.decodeIfPresent(AiForensicVerdict.self, forKey: .verdict) ?? .caution
        let rawScore = try c.decodeIfPresent(Int.self, forKey: .riskScore) ?? 50
        self.riskScore = min(100, max(0, rawScore))
        self.headline = try c.decodeIfPresent(String.self, forKey: .headline) ?? ""
        self.executiveSummary = try c.decodeIfPresent(String.self, forKey: .executiveSummary) ?? ""
        self.detectedLanguage = try c.decodeIfPresent(String.self, forKey: .detectedLanguage) ?? ""
        self.evidenceQuotes = try c.decodeIfPresent([AiForensicEvidenceQuote].self, forKey: .evidenceQuotes) ?? []
        self.technicalExplanations = try c.decodeIfPresent([AiTechnicalSignalExplanation].self, forKey: .technicalExplanations) ?? []
        self.verificationChecklist = try c.decodeIfPresent([String].self, forKey: .verificationChecklist) ?? []
        self.outOfBandScript = try c.decodeIfPresent(String.self, forKey: .outOfBandScript) ?? ""
        self.generatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .generatedAtTs) ?? Int64(Date().timeIntervalSince1970)
        self.fromCache = try c.decodeIfPresent(Bool.self, forKey: .fromCache) ?? false
        self.isDemoFallback = try c.decodeIfPresent(Bool.self, forKey: .isDemoFallback) ?? false
    }
}
