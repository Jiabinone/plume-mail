import Foundation
import PlumeModels

public enum TempMailMessageClassification: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case verificationOtp = "verification_otp"
    case trialOnboarding = "trial_onboarding"
    case billingAutoRenew = "billing_auto_renew"
    case marketingPromo = "marketing_promo"
    case securityAlert = "security_alert"
    case phishingSuspicious = "phishing_suspicious"
    case supportReply = "support_reply"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .verificationOtp: "key.fill"
        case .trialOnboarding: "sparkles.rectangle.stack"
        case .billingAutoRenew: "creditcard.trianglebadge.exclamationmark"
        case .marketingPromo: "megaphone"
        case .securityAlert: "exclamationmark.shield"
        case .phishingSuspicious: "exclamationmark.triangle.fill"
        case .supportReply: "bubble.left.and.bubble.right"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.class.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> TempMailMessageClassification? {
        guard let raw else { return nil }
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = TempMailMessageClassification(rawValue: norm) {
            return exact
        }
        if norm.contains("otp") || norm.contains("verif") || norm.contains("code") {
            return .verificationOtp
        }
        if norm.contains("phish") || norm.contains("spoof") || norm.contains("scam") {
            return .phishingSuspicious
        }
        if norm.contains("bill") || norm.contains("renew") || norm.contains("invoice") || norm.contains("charge") {
            return .billingAutoRenew
        }
        if norm.contains("trial") || norm.contains("onboard") || norm.contains("welcome") {
            return .trialOnboarding
        }
        if norm.contains("security") || norm.contains("alert") {
            return .securityAlert
        }
        if norm.contains("support") || norm.contains("ticket") {
            return .supportReply
        }
        if norm.contains("market") || norm.contains("promo") || norm.contains("newsletter") {
            return .marketingPromo
        }
        return nil
    }
}

public enum TempMailKeepOrBurnVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case keepForTrial = "keep_for_trial"
    case keepForReceipt = "keep_for_receipt"
    case safeToBurn = "safe_to_burn"
    case burnImmediately = "burn_immediately"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .keepForTrial: "clock.badge.checkmark"
        case .keepForReceipt: "doc.text.fill"
        case .safeToBurn: "flame"
        case .burnImmediately: "flame.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.verdict.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> TempMailKeepOrBurnVerdict? {
        guard let raw else { return nil }
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = TempMailKeepOrBurnVerdict(rawValue: norm) {
            return exact
        }
        if norm.contains("immediately") || norm.contains("danger") || norm.contains("burn_now") {
            return .burnImmediately
        }
        if norm.contains("burn") || norm.contains("dispose") || norm.contains("delete") {
            return .safeToBurn
        }
        if norm.contains("receipt") || norm.contains("invoice") || norm.contains("billing") {
            return .keepForReceipt
        }
        if norm.contains("trial") || norm.contains("keep") {
            return .keepForTrial
        }
        return nil
    }
}

public enum TempMailAliasVerdict: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case keep = "keep"
    case extend = "extend"
    case burnAndReplace = "burn_and_replace"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .keep: "checkmark.shield.fill"
        case .extend: "clock.arrow.circlepath"
        case .burnAndReplace: "flame.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.alias_verdict.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> TempMailAliasVerdict? {
        guard let raw else { return nil }
        let norm = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        if let exact = TempMailAliasVerdict(rawValue: norm) {
            return exact
        }
        if norm.contains("burn") || norm.contains("replace") || norm.contains("delete") {
            return .burnAndReplace
        }
        if norm.contains("extend") || norm.contains("renew") {
            return .extend
        }
        if norm.contains("keep") {
            return .keep
        }
        return nil
    }
}

public enum TempMailDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case original
    case bilingual
    case translated

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.display_mode.\(rawValue)", localeCode: localeCode)
    }
}

public enum TempMailRiskSeverity: String, Codable, Sendable, CaseIterable, Comparable, Equatable {
    case low
    case medium
    case high

    public var rank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        }
    }

    public static func < (lhs: TempMailRiskSeverity, rhs: TempMailRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> TempMailRiskSeverity {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "high", "critical", "severe": return .high
        case "medium", "moderate", "warn", "warning": return .medium
        default: return .low
        }
    }
}

public struct TempMailRiskSignal: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let severity: TempMailRiskSeverity
    public let title: String
    public let explanation: String
    public let evidenceSnippet: String

    public init(
        id: String,
        severity: TempMailRiskSeverity,
        title: String,
        explanation: String,
        evidenceSnippet: String
    ) {
        self.id = id
        self.severity = severity
        self.title = title
        self.explanation = explanation
        self.evidenceSnippet = evidenceSnippet
    }
}

public enum TempMailExtractedActionKind: String, Codable, Sendable, CaseIterable, Equatable {
    case verifyLink = "verify_link"
    case cancelTrial = "cancel_trial"
    case optOut = "opt_out"
    case copyCode = "copy_code"
    case deadline = "deadline"

    public var systemImage: String {
        switch self {
        case .verifyLink: "checkmark.seal"
        case .cancelTrial: "xmark.circle"
        case .optOut: "hand.raised"
        case .copyCode: "key.fill"
        case .deadline: "calendar.badge.clock"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.action_kind.\(rawValue)", localeCode: localeCode)
    }

    public static func parse(_ raw: String?) -> TempMailExtractedActionKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
        if let exact = TempMailExtractedActionKind(rawValue: norm) {
            return exact
        }
        if norm.contains("cancel") { return .cancelTrial }
        if norm.contains("opt") || norm.contains("unsub") { return .optOut }
        if norm.contains("code") || norm.contains("otp") { return .copyCode }
        if norm.contains("dead") || norm.contains("date") || norm.contains("expir") { return .deadline }
        return .verifyLink
    }
}

public struct TempMailExtractedAction: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let kind: TempMailExtractedActionKind
    public let label: String
    public let value: String

    public init(
        id: String,
        kind: TempMailExtractedActionKind,
        label: String,
        value: String
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.value = value
    }
}

public struct TempMailBilingualParagraph: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let original: String
    public let translated: String

    public init(id: Int, original: String, translated: String) {
        self.id = id
        self.original = original
        self.translated = translated
    }
}

public struct TempMailAiDecodeResult: Codable, Sendable, Equatable {
    public let messageId: String
    public let targetLanguage: TranslationTargetLanguage
    public let detectedSourceLanguage: TranslationTargetLanguage
    public let classification: TempMailMessageClassification
    public let trustScore: Int
    public let verdict: TempMailKeepOrBurnVerdict
    public let verdictReason: String
    public let translatedSubject: String
    public let bilingualSummary: String
    public let riskSignals: [TempMailRiskSignal]
    public let extractedActions: [TempMailExtractedAction]
    public let paragraphs: [TempMailBilingualParagraph]
    public let matchedGlossaryTerms: [String]
    public let fromCache: Bool
    public let usedFallback: Bool
    public let latencyMs: Int

    public init(
        messageId: String,
        targetLanguage: TranslationTargetLanguage,
        detectedSourceLanguage: TranslationTargetLanguage,
        classification: TempMailMessageClassification,
        trustScore: Int,
        verdict: TempMailKeepOrBurnVerdict,
        verdictReason: String,
        translatedSubject: String,
        bilingualSummary: String,
        riskSignals: [TempMailRiskSignal],
        extractedActions: [TempMailExtractedAction],
        paragraphs: [TempMailBilingualParagraph],
        matchedGlossaryTerms: [String] = [],
        fromCache: Bool = false,
        usedFallback: Bool = false,
        latencyMs: Int = 0
    ) {
        self.messageId = messageId
        self.targetLanguage = targetLanguage
        self.detectedSourceLanguage = detectedSourceLanguage
        self.classification = classification
        self.trustScore = min(100, max(0, trustScore))
        self.verdict = verdict
        self.verdictReason = verdictReason
        self.translatedSubject = translatedSubject
        self.bilingualSummary = bilingualSummary
        self.riskSignals = riskSignals
        self.extractedActions = extractedActions
        self.paragraphs = paragraphs
        self.matchedGlossaryTerms = matchedGlossaryTerms
        self.fromCache = fromCache
        self.usedFallback = usedFallback
        self.latencyMs = latencyMs
    }

    public func withCacheFlag(_ cached: Bool) -> TempMailAiDecodeResult {
        TempMailAiDecodeResult(
            messageId: messageId,
            targetLanguage: targetLanguage,
            detectedSourceLanguage: detectedSourceLanguage,
            classification: classification,
            trustScore: trustScore,
            verdict: verdict,
            verdictReason: verdictReason,
            translatedSubject: translatedSubject,
            bilingualSummary: bilingualSummary,
            riskSignals: riskSignals,
            extractedActions: extractedActions,
            paragraphs: paragraphs,
            matchedGlossaryTerms: matchedGlossaryTerms,
            fromCache: cached,
            usedFallback: usedFallback,
            latencyMs: latencyMs
        )
    }
}

public struct TempMailAliasAuditResult: Codable, Sendable, Equatable {
    public let aliasId: String
    public let targetLanguage: TranslationTargetLanguage
    public let trustScore: Int
    public let verdict: TempMailAliasVerdict
    public let executiveBrief: String
    public let leakSuspected: Bool
    public let leakedDomains: [String]
    public let keySignals: [TempMailRiskSignal]
    public let recommendedReplacementNote: String
    public let fromCache: Bool
    public let usedFallback: Bool

    public init(
        aliasId: String,
        targetLanguage: TranslationTargetLanguage,
        trustScore: Int,
        verdict: TempMailAliasVerdict,
        executiveBrief: String,
        leakSuspected: Bool,
        leakedDomains: [String],
        keySignals: [TempMailRiskSignal],
        recommendedReplacementNote: String,
        fromCache: Bool = false,
        usedFallback: Bool = false
    ) {
        self.aliasId = aliasId
        self.targetLanguage = targetLanguage
        self.trustScore = min(100, max(0, trustScore))
        self.verdict = verdict
        self.executiveBrief = executiveBrief
        self.leakSuspected = leakSuspected
        self.leakedDomains = leakedDomains
        self.keySignals = keySignals
        self.recommendedReplacementNote = recommendedReplacementNote
        self.fromCache = fromCache
        self.usedFallback = usedFallback
    }

    public func withCacheFlag(_ cached: Bool) -> TempMailAliasAuditResult {
        TempMailAliasAuditResult(
            aliasId: aliasId,
            targetLanguage: targetLanguage,
            trustScore: trustScore,
            verdict: verdict,
            executiveBrief: executiveBrief,
            leakSuspected: leakSuspected,
            leakedDomains: leakedDomains,
            keySignals: keySignals,
            recommendedReplacementNote: recommendedReplacementNote,
            fromCache: cached,
            usedFallback: usedFallback
        )
    }
}

public enum TempMailOutreachGoal: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case cancelTrial = "cancel_trial"
    case deleteAccount = "delete_account"
    case optOutMarketing = "opt_out_marketing"
    case reportAbuse = "report_abuse"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .cancelTrial: "xmark.circle"
        case .deleteAccount: "person.crop.circle.badge.minus"
        case .optOutMarketing: "bell.slash"
        case .reportAbuse: "exclamationmark.shield"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TempMailAiDecoderL10n.string("tempmail_ai.goal.\(rawValue)", localeCode: localeCode)
    }
}

public struct TempMailOutreachDraft: Codable, Sendable, Equatable {
    public let goal: TempMailOutreachGoal
    public let targetLanguage: TranslationTargetLanguage
    public let recipientAddress: String
    public let subject: String
    public let body: String
    public let backTranslation: String
    public let factGuardWarnings: [String]
    public let fromCache: Bool
    public let usedFallback: Bool

    public init(
        goal: TempMailOutreachGoal,
        targetLanguage: TranslationTargetLanguage,
        recipientAddress: String,
        subject: String,
        body: String,
        backTranslation: String,
        factGuardWarnings: [String] = [],
        fromCache: Bool = false,
        usedFallback: Bool = false
    ) {
        self.goal = goal
        self.targetLanguage = targetLanguage
        self.recipientAddress = recipientAddress
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.factGuardWarnings = factGuardWarnings
        self.fromCache = fromCache
        self.usedFallback = usedFallback
    }

    public func withCacheFlag(_ cached: Bool) -> TempMailOutreachDraft {
        TempMailOutreachDraft(
            goal: goal,
            targetLanguage: targetLanguage,
            recipientAddress: recipientAddress,
            subject: subject,
            body: body,
            backTranslation: backTranslation,
            factGuardWarnings: factGuardWarnings,
            fromCache: cached,
            usedFallback: usedFallback
        )
    }
}

public struct TempMailAiCacheEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public static var ttlSeconds: Int64 { 6 * 3600 }

    public let cachedAtTs: Int64
    public let payload: Payload

    public init(cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970), payload: Payload) {
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        nowTs - cachedAtTs > Self.ttlSeconds
    }
}
