import Foundation
import PlumeModels

/// Display mode for the inline Daily Briefing Bilingual Executive Companion.
public enum BriefingBilingualDisplayMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case bilingual = "bilingual"
    case translatedOnly = "translated_only"

    public var id: String { rawValue }

    public func title(localeCode: String) -> String {
        DailyBriefingAiBilingualL10n.string("briefing.bilingual.drawer.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Translated digest row anchored to a source `BriefingItem`.
public struct BriefingTranslatedItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var messageId: String
    public var senderName: String
    public var originalSubject: String
    public var translatedSubject: String
    public var originalSummary: String
    public var translatedSummary: String
    public var urgency: BriefingUrgency

    public init(
        id: String,
        messageId: String,
        senderName: String,
        originalSubject: String,
        translatedSubject: String = "",
        originalSummary: String,
        translatedSummary: String,
        urgency: BriefingUrgency
    ) {
        self.id = id
        self.messageId = messageId
        self.senderName = senderName
        self.originalSubject = originalSubject
        self.translatedSubject = translatedSubject
        self.originalSummary = originalSummary
        self.translatedSummary = translatedSummary
        self.urgency = urgency
    }
}

/// Translated briefing section preserving source `BriefingSectionKind` and item order.
public struct BriefingTranslatedSection: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var kind: BriefingSectionKind
    public var originalTitle: String
    public var translatedTitle: String
    public var items: [BriefingTranslatedItem]

    public init(
        id: String,
        kind: BriefingSectionKind,
        originalTitle: String,
        translatedTitle: String,
        items: [BriefingTranslatedItem]
    ) {
        self.id = id
        self.kind = kind
        self.originalTitle = originalTitle
        self.translatedTitle = translatedTitle
        self.items = items
    }
}

/// Deterministic Fact Guard verifying numbers, currency amounts, dates, and reference IDs across AI outputs.
public struct BriefingFactGuardReport: Codable, Sendable, Equatable {
    public var checkedTokens: [String]
    public var missingTokens: [String]
    public var isClean: Bool

    public var preservedCount: Int {
        max(0, checkedTokens.count - missingTokens.count)
    }

    public init(checkedTokens: [String], missingTokens: [String], isClean: Bool? = nil) {
        self.checkedTokens = checkedTokens
        self.missingTokens = missingTokens
        self.isClean = isClean ?? missingTokens.isEmpty
    }
}

/// Complete translated Daily Briefing payload for a chosen target language.
public struct BriefingBilingualTranslation: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var originalHeadline: String
    public var translatedHeadline: String
    public var sections: [BriefingTranslatedSection]
    public var factGuard: BriefingFactGuardReport
    public var generatedAtTs: Int64
    public var fromCache: Bool
    public var isDemo: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        originalHeadline: String,
        translatedHeadline: String,
        sections: [BriefingTranslatedSection],
        factGuard: BriefingFactGuardReport,
        generatedAtTs: Int64,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.originalHeadline = originalHeadline
        self.translatedHeadline = translatedHeadline
        self.sections = sections
        self.factGuard = factGuard
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// Supported cross-language executive & team handover formats.
public enum BriefingHandoverFormat: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case dailyStandup = "daily_standup"
    case executiveRollup = "executive_rollup"
    case shiftHandover = "shift_handover"
    case clientUpdate = "client_update"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .dailyStandup: "person.3.sequence.fill"
        case .executiveRollup: "chart.bar.doc.horizontal"
        case .shiftHandover: "globe.badge.chevron.backward"
        case .clientUpdate: "envelope.badge.shield.half.filled"
        }
    }

    public func title(localeCode: String) -> String {
        DailyBriefingAiBilingualL10n.string("briefing.bilingual.handover.format.\(rawValue)", localeCode: localeCode)
    }

    public func subtitle(localeCode: String) -> String {
        DailyBriefingAiBilingualL10n.string("briefing.bilingual.handover.format.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .dailyStandup:
            return "Daily Team Standup update structured cleanly into Urgent Blockers, Completed Today, and Next / Pending Actions."
        case .executiveRollup:
            return "Executive Leadership Rollup with a 3-bullet high-signal status summary, key risks, and decisions needed."
        case .shiftHandover:
            return "Cross-Timezone Shift / OOO Handover assigning open items with clear priority, owners/senders, and deadlines."
        case .clientUpdate:
            return "External-safe polite Client Progress Update summarizing confirmed milestones and next steps while stripping internal triage noise."
        }
    }
}

/// Cultural register & voice presets for handover emails.
public enum BriefingHandoverTone: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case executiveCrisp = "executive_crisp"
    case warmTeam = "warm_team"
    case formalBoard = "formal_board"
    case actionBullets = "action_bullets"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .executiveCrisp: "bolt.horizontal"
        case .warmTeam: "hand.wave"
        case .formalBoard: "building.columns"
        case .actionBullets: "checklist"
        }
    }

    public func title(localeCode: String) -> String {
        DailyBriefingAiBilingualL10n.string("briefing.bilingual.handover.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .executiveCrisp:
            return "Crisp, high-signal executive prose with zero fluff."
        case .warmTeam:
            return "Warm, collaborative colleague-friendly tone appropriate for cross-border teams."
        case .formalBoard:
            return "Formal, polished boardroom register suitable for senior stakeholders and clients."
        case .actionBullets:
            return "Action-first scannable bullet points leading with verbs, dates, and numbers."
        }
    }
}

/// Scope selector controlling whether handled items are included or filtered out.
public enum BriefingHandoverScope: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case allItems = "all_items"
    case remainingOnly = "remaining_only"

    public var id: String { rawValue }

    public func title(localeCode: String) -> String {
        DailyBriefingAiBilingualL10n.string("briefing.bilingual.handover.scope.\(rawValue)", localeCode: localeCode)
    }
}

/// Generated cross-language handover draft with back-translation verification and Fact Guard.
public struct BriefingHandoverDraft: Codable, Sendable, Equatable {
    public var format: BriefingHandoverFormat
    public var tone: BriefingHandoverTone
    public var scope: BriefingHandoverScope
    public var targetLanguage: TranslationTargetLanguage
    public var subject: String
    public var body: String
    public var backTranslation: String
    public var keyCallouts: [String]
    public var factGuard: BriefingFactGuardReport
    public var generatedAtTs: Int64
    public var fromCache: Bool
    public var isDemo: Bool

    public init(
        format: BriefingHandoverFormat,
        tone: BriefingHandoverTone,
        scope: BriefingHandoverScope,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslation: String,
        keyCallouts: [String],
        factGuard: BriefingFactGuardReport,
        generatedAtTs: Int64,
        fromCache: Bool = false,
        isDemo: Bool = false
    ) {
        self.format = format
        self.tone = tone
        self.scope = scope
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslation = backTranslation
        self.keyCallouts = keyCallouts
        self.factGuard = factGuard
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemo = isDemo
    }
}

/// 12-hour TTL SQLite KV cache envelope for bilingual briefing translations and handover drafts.
public struct DailyBriefingAiCacheEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    public static var ttlSeconds: Int64 { 43_200 }

    public var storedAtTs: Int64
    public var payload: Payload

    public init(storedAtTs: Int64, payload: Payload) {
        self.storedAtTs = storedAtTs
        self.payload = payload
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        nowTs - storedAtTs > Self.ttlSeconds
    }
}

/// Single bundled `@State` container mounted in `InboxBriefingSheet`.
public struct DailyBriefingBilingualStudioState: Sendable, Equatable {
    public var isDrawerExpanded: Bool
    public var isTranslating: Bool
    public var targetLanguage: TranslationTargetLanguage
    public var hasUserChosenLanguage: Bool
    public var displayMode: BriefingBilingualDisplayMode
    public var translation: BriefingBilingualTranslation?
    public var translationError: String?
    public var copiedBilingualMarkdown: Bool

    public var showHandoverSheet: Bool
    public var isGeneratingHandover: Bool
    public var handoverFormat: BriefingHandoverFormat
    public var handoverTone: BriefingHandoverTone
    public var handoverScope: BriefingHandoverScope
    public var handoverLanguage: TranslationTargetLanguage
    public var handoverGuidance: String
    public var handoverDraft: BriefingHandoverDraft?
    public var handoverError: String?
    public var copiedHandover: Bool

    public init(
        isDrawerExpanded: Bool = false,
        isTranslating: Bool = false,
        targetLanguage: TranslationTargetLanguage = .en,
        hasUserChosenLanguage: Bool = false,
        displayMode: BriefingBilingualDisplayMode = .bilingual,
        translation: BriefingBilingualTranslation? = nil,
        translationError: String? = nil,
        copiedBilingualMarkdown: Bool = false,
        showHandoverSheet: Bool = false,
        isGeneratingHandover: Bool = false,
        handoverFormat: BriefingHandoverFormat = .dailyStandup,
        handoverTone: BriefingHandoverTone = .executiveCrisp,
        handoverScope: BriefingHandoverScope = .allItems,
        handoverLanguage: TranslationTargetLanguage = .en,
        handoverGuidance: String = "",
        handoverDraft: BriefingHandoverDraft? = nil,
        handoverError: String? = nil,
        copiedHandover: Bool = false
    ) {
        self.isDrawerExpanded = isDrawerExpanded
        self.isTranslating = isTranslating
        self.targetLanguage = targetLanguage
        self.hasUserChosenLanguage = hasUserChosenLanguage
        self.displayMode = displayMode
        self.translation = translation
        self.translationError = translationError
        self.copiedBilingualMarkdown = copiedBilingualMarkdown
        self.showHandoverSheet = showHandoverSheet
        self.isGeneratingHandover = isGeneratingHandover
        self.handoverFormat = handoverFormat
        self.handoverTone = handoverTone
        self.handoverScope = handoverScope
        self.handoverLanguage = handoverLanguage
        self.handoverGuidance = handoverGuidance
        self.handoverDraft = handoverDraft
        self.handoverError = handoverError
        self.copiedHandover = copiedHandover
    }
}
