import Foundation
import PlumeModels

public enum ContactsAiDrawerTab: String, CaseIterable, Identifiable, Codable, Sendable {
    case network
    case language

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .network: "person.3.sequence.fill"
        case .language: "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContactsAiStrategistL10n.string("contacts_ai.drawer.tab.\(rawValue)", localeCode: localeCode)
    }
}

public enum ContactsAiFormalityLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case executiveFormal = "executive_formal"
    case warmProfessional = "warm_professional"
    case casualPeer = "casual_peer"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactsAiStrategistL10n.string("contacts_ai.formality.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executiveFormal:
            "Executive Formal: deferential salutation, concise executive framing, and formal closing."
        case .warmProfessional:
            "Warm Professional: cordial, collaborative, respectful cross-border business tone."
        case .casualPeer:
            "Casual Peer: approachable, concise peer-level warmth without excessive ceremony."
        }
    }
}

public struct ContactsAiVipRecommendation: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String
    public var email: String
    public var displayName: String
    public var domain: String
    public var confidence: Int
    public var rationale: String
    public var suggestedTag: String

    public init(
        id: String? = nil,
        email: String,
        displayName: String,
        domain: String? = nil,
        confidence: Int,
        rationale: String,
        suggestedTag: String
    ) {
        let normEmail = ContactsDirectoryBuilder.normalizeEmail(email)
        self.id = id ?? normEmail
        self.email = normEmail
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normEmail)
        if let domain, !domain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.domain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        } else {
            self.domain = ContactsDiscoveryEngine.extractDomain(from: normEmail)
        }
        self.confidence = min(100, max(0, confidence))
        self.rationale = rationale.trimmingCharacters(in: .whitespacesAndNewlines)
        self.suggestedTag = suggestedTag.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var effectiveTitle: String {
        displayName.isEmpty ? email : displayName
    }
}

public struct ContactsAiOrgClusterInsight: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String
    public var domain: String
    public var organizationLabel: String
    public var memberCount: Int
    public var roleSummary: String
    public var recommendedAction: String

    public init(
        id: String? = nil,
        domain: String,
        organizationLabel: String,
        memberCount: Int,
        roleSummary: String,
        recommendedAction: String
    ) {
        let normDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.id = id ?? normDomain
        self.domain = normDomain
        self.organizationLabel = organizationLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.memberCount = max(1, memberCount)
        self.roleSummary = roleSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        self.recommendedAction = recommendedAction.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct ContactsAiLanguageProfile: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: String
    public var email: String
    public var displayName: String
    public var domain: String
    public var inferredLanguageCode: String
    public var formality: ContactsAiFormalityLevel
    public var etiquetteNote: String
    public var greetingExample: String

    public init(
        id: String? = nil,
        email: String,
        displayName: String,
        domain: String? = nil,
        inferredLanguageCode: String,
        formality: ContactsAiFormalityLevel,
        etiquetteNote: String,
        greetingExample: String
    ) {
        let normEmail = ContactsDirectoryBuilder.normalizeEmail(email)
        self.id = id ?? (normEmail.isEmpty ? UUID().uuidString : normEmail)
        self.email = normEmail
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normEmail)
        if let domain, !domain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.domain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        } else {
            self.domain = ContactsDiscoveryEngine.extractDomain(from: normEmail)
        }
        self.inferredLanguageCode = inferredLanguageCode.trimmingCharacters(in: .whitespacesAndNewlines)
        self.formality = formality
        self.etiquetteNote = etiquetteNote.trimmingCharacters(in: .whitespacesAndNewlines)
        self.greetingExample = greetingExample.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var effectiveTitle: String {
        if !displayName.isEmpty { return displayName }
        if !email.isEmpty { return email }
        return domain
    }

    public var targetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: inferredLanguageCode)
    }
}

public struct ContactsAiNetworkReport: Codable, Equatable, Sendable {
    public var executiveSummary: String
    public var vipRecommendations: [ContactsAiVipRecommendation]
    public var orgClusters: [ContactsAiOrgClusterInsight]
    public var languageProfiles: [ContactsAiLanguageProfile]
    public var outputLanguage: TranslationTargetLanguage
    public var generatedAt: Int64
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public init(
        executiveSummary: String,
        vipRecommendations: [ContactsAiVipRecommendation],
        orgClusters: [ContactsAiOrgClusterInsight],
        languageProfiles: [ContactsAiLanguageProfile],
        outputLanguage: TranslationTargetLanguage,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.executiveSummary = executiveSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        self.vipRecommendations = vipRecommendations
        self.orgClusters = orgClusters
        self.languageProfiles = languageProfiles
        self.outputLanguage = outputLanguage
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

public struct ContactsAiOutreachTarget: Identifiable, Equatable, Sendable, Hashable {
    public var id: String
    public var title: String
    public var recipients: [String]
    public var domainHint: String?
    public var suggestedLanguage: TranslationTargetLanguage
    public var isGroup: Bool
    public var defaultRole: ContactGroupDefaultRole

    public init(
        id: String,
        title: String,
        recipients: [String],
        domainHint: String? = nil,
        suggestedLanguage: TranslationTargetLanguage = .en,
        isGroup: Bool = false,
        defaultRole: ContactGroupDefaultRole = .to
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.recipients = recipients
        self.domainHint = domainHint?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.suggestedLanguage = suggestedLanguage
        self.isGroup = isGroup
        self.defaultRole = defaultRole
    }

    public var formattedRecipientsLine: String {
        recipients.joined(separator: ", ")
    }
}

public enum ContactsAiOutreachScenario: String, CaseIterable, Identifiable, Codable, Sendable {
    case warmCheckIn = "warm_check_in"
    case bilingualIntro = "bilingual_intro"
    case vipFollowUp = "vip_follow_up"
    case groupAnnouncement = "group_announcement"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .warmCheckIn: "hand.wave.fill"
        case .bilingualIntro: "person.2.wave.2.fill"
        case .vipFollowUp: "crown.fill"
        case .groupAnnouncement: "megaphone.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ContactsAiStrategistL10n.string("contacts_ai.scenario.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ContactsAiStrategistL10n.string("contacts_ai.scenario.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .warmCheckIn:
            "Warm Check-In: reconnect thoughtfully, acknowledge shared context, and propose a low-friction next touchpoint."
        case .bilingualIntro:
            "Bilingual Cross-Border Intro: clearly introduce purpose, mutual value, and culturally appropriate next steps."
        case .vipFollowUp:
            "VIP Follow-Up: high-signal executive follow-up summarizing key priorities, timing, and swift confirmation."
        case .groupAnnouncement:
            "Organization / Group Announcement: crisp structured briefing addressed to multiple stakeholders with clear takeaways."
        }
    }
}

public enum ContactsAiOutreachTone: String, CaseIterable, Identifiable, Codable, Sendable {
    case executiveFormal = "executive_formal"
    case warmProfessional = "warm_professional"
    case conciseDirect = "concise_direct"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ContactsAiStrategistL10n.string("contacts_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executiveFormal:
            "Executive Formal: polished, deferential business register with formal opening and closing."
        case .warmProfessional:
            "Warm Professional: personable, constructive, and culturally attentive business communication."
        case .conciseDirect:
            "Concise & Direct: high-clarity, scannable bullets with minimal fluff while remaining polite."
        }
    }
}

public struct ContactsAiFactGuardReport: Codable, Equatable, Sendable {
    public var preservedTokens: [String]
    public var missingTokens: [String]
    public var isClean: Bool

    public init(
        preservedTokens: [String],
        missingTokens: [String],
        isClean: Bool? = nil
    ) {
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.isClean = isClean ?? missingTokens.isEmpty
    }
}

public struct ContactsAiOutreachDraft: Codable, Equatable, Sendable {
    public var targetLanguage: TranslationTargetLanguage
    public var scenario: ContactsAiOutreachScenario
    public var tone: ContactsAiOutreachTone
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var etiquetteNote: String
    public var factGuard: ContactsAiFactGuardReport
    public var generatedAt: Int64
    public var isDemo: Bool
    public var isHeuristic: Bool
    public var fromCache: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        scenario: ContactsAiOutreachScenario,
        tone: ContactsAiOutreachTone,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        etiquetteNote: String,
        factGuard: ContactsAiFactGuardReport,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970),
        isDemo: Bool = false,
        isHeuristic: Bool = false,
        fromCache: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.scenario = scenario
        self.tone = tone
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.etiquetteNote = etiquetteNote
        self.factGuard = factGuard
        self.generatedAt = generatedAt
        self.isDemo = isDemo
        self.isHeuristic = isHeuristic
        self.fromCache = fromCache
    }
}

public struct ContactsAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public var version: Int
    public var cachedAtTs: Int64
    public var payload: Payload

    public init(version: Int, cachedAtTs: Int64, payload: Payload) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
