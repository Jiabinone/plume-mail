import Foundation
import PlumeModels

public enum SignatureAiSeniorityTier: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case executive
    case director
    case manager
    case specialist
    case unknown

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .executive: 0
        case .director: 1
        case .manager: 2
        case .specialist: 3
        case .unknown: 4
        }
    }

    public var systemImage: String {
        switch self {
        case .executive: "crown.fill"
        case .director: "building.2.fill"
        case .manager: "person.2.fill"
        case .specialist: "wrench.and.screwdriver.fill"
        case .unknown: "person.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SignatureHarvesterAiL10n.string("sig_ai.seniority.\(rawValue)", localeCode: localeCode)
    }
}

public enum SignatureAiFormalityLevel: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case formal
    case business
    case casual

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        SignatureHarvesterAiL10n.string("sig_ai.formality.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .formal:
            "Formal / Executive Honorifics: deferential salutation (e.g., Japanese keigo / 様, German Sie, formal Chinese), zero slang."
        case .business:
            "Standard Cross-Border Business: polite, warm, concise professional register."
        case .casual:
            "Approachable Peer: friendly, modern, concise first-name register."
        }
    }
}

public enum SignatureAiIntroPurpose: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case saveContactAndIntro = "save_contact"
    case postMeetingFollowUp = "post_meeting"
    case roleUpdateCongrats = "role_update"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .saveContactAndIntro: "person.crop.circle.badge.plus"
        case .postMeetingFollowUp: "calendar.badge.checkmark"
        case .roleUpdateCongrats: "sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SignatureHarvesterAiL10n.string("sig_ai.purpose.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .saveContactAndIntro:
            "Warm Contact-Saved Note: confirm saving their updated signature details and send a brief, thoughtful introductory greeting."
        case .postMeetingFollowUp:
            "Post-Meeting Follow-Up: thank them for the recent exchange, confirm contact details saved, and propose a clean next touchpoint."
        case .roleUpdateCongrats:
            "Role & Org Congratulations: acknowledge their role/organization update warmly and express excitement for continued collaboration."
        }
    }
}

public enum SignatureAiDeltaKind: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case newTitle = "new_title"
    case roleChanged = "role_changed"
    case companyChanged = "company_changed"
    case newPhone = "new_phone"
    case newHandle = "new_handle"
    case timezoneDiscovered = "timezone_discovered"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .newTitle: "briefcase.fill"
        case .roleChanged: "arrow.triangle.2.circlepath"
        case .companyChanged: "building.2.crop.circle.fill"
        case .newPhone: "phone.badge.plus"
        case .newHandle: "message.badge.filled.fill"
        case .timezoneDiscovered: "clock.badge.checkmark.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SignatureHarvesterAiL10n.string("sig_ai.delta.\(rawValue)", localeCode: localeCode)
    }
}

public struct SignatureAiFieldDelta: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var fieldLabel: String
    public var previousValue: String?
    public var proposedValue: String
    public var kind: SignatureAiDeltaKind

    public init(
        id: String? = nil,
        fieldLabel: String,
        previousValue: String? = nil,
        proposedValue: String,
        kind: SignatureAiDeltaKind
    ) {
        self.id = id ?? "\(kind.rawValue):\(fieldLabel):\(proposedValue)"
        self.fieldLabel = fieldLabel
        let trimmedPrev = previousValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.previousValue = (trimmedPrev?.isEmpty == false) ? trimmedPrev : nil
        self.proposedValue = proposedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        self.kind = kind
    }
}

public struct SignatureAiFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public var preservedTokens: [String]
    public var missingTokens: [String]
    public var unverifiedTokens: [String]
    public var isClean: Bool

    public init(
        preservedTokens: [String] = [],
        missingTokens: [String] = [],
        unverifiedTokens: [String] = [],
        isClean: Bool? = nil
    ) {
        self.preservedTokens = preservedTokens
        self.missingTokens = missingTokens
        self.unverifiedTokens = unverifiedTokens
        self.isClean = isClean ?? (missingTokens.isEmpty && unverifiedTokens.isEmpty)
    }
}

public struct SignatureAiEnrichedProfile: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { email }
    public var email: String
    public var nativeDisplayName: String
    public var romanizedDisplayName: String
    public var originalJobTitle: String
    public var localizedTitleZh: String
    public var localizedTitleEn: String
    public var seniorityTier: SignatureAiSeniorityTier
    public var organization: String
    public var translatedDepartment: String
    public var directPhones: [String]
    public var wechatId: String?
    public var otherHandles: [String]
    public var officeLocation: String
    public var inferredTimeZoneId: String
    public var detectedLanguage: TranslationTargetLanguage
    public var recommendedFormality: SignatureAiFormalityLevel
    public var greetingHonorific: String
    public var bilingualSummaryZh: String
    public var bilingualSummaryEn: String
    public var deltas: [SignatureAiFieldDelta]
    public var factGuard: SignatureAiFactGuardReport
    public var reasoningSummary: String
    public var lockedGlossaryTerms: [String]
    public var isDemoFallback: Bool
    public var isHeuristicFallback: Bool
    public var fromCache: Bool
    public var generatedAtTs: Int64

    public init(
        email: String,
        nativeDisplayName: String,
        romanizedDisplayName: String,
        originalJobTitle: String,
        localizedTitleZh: String,
        localizedTitleEn: String,
        seniorityTier: SignatureAiSeniorityTier,
        organization: String,
        translatedDepartment: String = "",
        directPhones: [String] = [],
        wechatId: String? = nil,
        otherHandles: [String] = [],
        officeLocation: String = "",
        inferredTimeZoneId: String = "UTC",
        detectedLanguage: TranslationTargetLanguage = .en,
        recommendedFormality: SignatureAiFormalityLevel = .business,
        greetingHonorific: String = "",
        bilingualSummaryZh: String = "",
        bilingualSummaryEn: String = "",
        deltas: [SignatureAiFieldDelta] = [],
        factGuard: SignatureAiFactGuardReport = SignatureAiFactGuardReport(),
        reasoningSummary: String = "",
        lockedGlossaryTerms: [String] = [],
        isDemoFallback: Bool = false,
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.email = ContactsDirectoryBuilder.normalizeEmail(email)
        self.nativeDisplayName = nativeDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.romanizedDisplayName = romanizedDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.originalJobTitle = originalJobTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        self.localizedTitleZh = localizedTitleZh.trimmingCharacters(in: .whitespacesAndNewlines)
        self.localizedTitleEn = localizedTitleEn.trimmingCharacters(in: .whitespacesAndNewlines)
        self.seniorityTier = seniorityTier
        self.organization = organization.trimmingCharacters(in: .whitespacesAndNewlines)
        self.translatedDepartment = translatedDepartment.trimmingCharacters(in: .whitespacesAndNewlines)
        self.directPhones = directPhones
        let trimmedWx = wechatId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.wechatId = (trimmedWx?.isEmpty == false) ? trimmedWx : nil
        self.otherHandles = otherHandles
        self.officeLocation = officeLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        self.inferredTimeZoneId = inferredTimeZoneId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detectedLanguage = detectedLanguage
        self.recommendedFormality = recommendedFormality
        self.greetingHonorific = greetingHonorific.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bilingualSummaryZh = bilingualSummaryZh.trimmingCharacters(in: .whitespacesAndNewlines)
        self.bilingualSummaryEn = bilingualSummaryEn.trimmingCharacters(in: .whitespacesAndNewlines)
        self.deltas = deltas
        self.factGuard = factGuard
        self.reasoningSummary = reasoningSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        self.lockedGlossaryTerms = lockedGlossaryTerms
        self.isDemoFallback = isDemoFallback
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }

    public func localizedTitle(for localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            return localizedTitleZh.isEmpty ? (originalJobTitle.isEmpty ? localizedTitleEn : originalJobTitle) : localizedTitleZh
        }
        return localizedTitleEn.isEmpty ? (originalJobTitle.isEmpty ? localizedTitleZh : originalJobTitle) : localizedTitleEn
    }

    public func bilingualSummary(for localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            return bilingualSummaryZh.isEmpty ? bilingualSummaryEn : bilingualSummaryZh
        }
        return bilingualSummaryEn.isEmpty ? bilingualSummaryZh : bilingualSummaryEn
    }

    public func liveLocalTimeString(now: Date = Date(), localeCode: String = "en") -> String? {
        guard !inferredTimeZoneId.isEmpty, let tz = TimeZone(identifier: inferredTimeZoneId) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.timeZone = tz
        formatter.locale = Locale(identifier: localeCode)
        formatter.dateFormat = "HH:mm (z)"
        return formatter.string(from: now)
    }

    public var effectiveDisplayName: String {
        if !nativeDisplayName.isEmpty { return nativeDisplayName }
        if !romanizedDisplayName.isEmpty { return romanizedDisplayName }
        return email
    }
}

public struct SignatureAiPortfolioAudit: Codable, Sendable, Equatable {
    public var totalCards: Int
    public var multilingualCount: Int
    public var enrichableCount: Int
    public var seniorityCounts: [SignatureAiSeniorityTier: Int]
    public var detectedLanguages: [TranslationTargetLanguage]
    public var topPriorityEmails: [String]
    public var summaryText: String

    public init(
        totalCards: Int,
        multilingualCount: Int,
        enrichableCount: Int,
        seniorityCounts: [SignatureAiSeniorityTier: Int],
        detectedLanguages: [TranslationTargetLanguage],
        topPriorityEmails: [String],
        summaryText: String
    ) {
        self.totalCards = totalCards
        self.multilingualCount = multilingualCount
        self.enrichableCount = enrichableCount
        self.seniorityCounts = seniorityCounts
        self.detectedLanguages = detectedLanguages
        self.topPriorityEmails = topPriorityEmails
        self.summaryText = summaryText
    }
}

public struct SignatureAiIntroDraft: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var formality: SignatureAiFormalityLevel
    public var purpose: SignatureAiIntroPurpose
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var culturalNotes: [String]
    public var factGuard: SignatureAiFactGuardReport
    public var isDemoFallback: Bool
    public var isHeuristicFallback: Bool
    public var fromCache: Bool
    public var generatedAtTs: Int64

    public init(
        targetLanguage: TranslationTargetLanguage,
        formality: SignatureAiFormalityLevel,
        purpose: SignatureAiIntroPurpose,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        culturalNotes: [String] = [],
        factGuard: SignatureAiFactGuardReport = SignatureAiFactGuardReport(),
        isDemoFallback: Bool = false,
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.formality = formality
        self.purpose = purpose
        self.subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        self.body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        self.backTranslationSubject = backTranslationSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        self.backTranslationBody = backTranslationBody.trimmingCharacters(in: .whitespacesAndNewlines)
        self.culturalNotes = culturalNotes
        self.factGuard = factGuard
        self.isDemoFallback = isDemoFallback
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

public struct SignatureHarvesterAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public var version: Int
    public var cachedAtTs: Int64
    public var payload: Payload

    public init(version: Int, cachedAtTs: Int64, payload: Payload) {
        self.version = version
        self.cachedAtTs = cachedAtTs
        self.payload = payload
    }
}
